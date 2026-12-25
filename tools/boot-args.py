#!/usr/bin/env python3
# Ported from xiongnemo/hakios-alioth 3b48dc23 (docs/alioth/boot-args.md), MIT.
# USB catalogue coverage for xiongnemo/hakios-alioth 1102b85, 36890cd and bdcb463.
"""The catalogue of every boot-argument that the kernel, the loader and user space read.

usage: tools/boot-args.py [--markdown | --lst | --symbols | --check] [--root DIR]

  (none)      the catalogue, as text, grouped by driver
  --markdown  the catalogue as docs/boot-args.md has it
  --lst       the names, as configs/boot-args.lst has them (what tools/hakios-config.py checks CONFIG_BOOTARGS against)
  --symbols   a CONFIG_ symbol for each argument that has none in the table of tools/hakios-config.py, as configs/symbols.tsv has them
              (name, kind, argument, group, layers, files, one-line meaning where the source has a documentation line for it)
  --check     exit 1 if docs/boot-args.md, configs/boot-args.lst or configs/symbols.tsv is out of date with the source (CI runs this)

Why it exists. The kernel of this port is configured on its command line, and every driver reads its own
arguments: 194 in the kernel's files, 14 in the loader, 26 in user space. A handful of them are stable switches
that tools/hakios-config.py describes (CONFIG_GPU, CONFIG_WIFI ...). The rest are the knobs of bring-up: a driver's
steps, pauses, traces, test modes. Nobody can keep a hand-written list of two hundred of them true, so this finds
them in the source: a name that a driver reads is in the catalogue, one that nobody reads is not, and the check
fails the build when the two files disagree with the code. It says WHICH driver reads an argument and WHERE; what
an argument means is in the head of that file, and for the stable ones in tools/hakios-config.py (`help SYMBOL`).

What is looked for:
  the kernel   PE_parse_boot_argn("name" ...) and PE_parse_boot_arg_str("name" ...), in xnu/files/ and in the lines
               xnu/hakios.patch adds to Apple's files
  the loader   starts_with(c, "name=...") on the payload's command line, in xnuloader/
  user space   a name given to strstr()/strncmp() on sysctl kern.bootargs, in userland/src/ (seen: sb_delay=, touch_lat=1,
               ca_vbl=1 ...), or to the Metal plug-in's helper hm_boot_arg_set("metal_m2v=1")
"""
import argparse
import collections
import glob
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

KERNEL = re.compile(r'PE_parse_boot_arg(?:n|_str)?\(\s*"([A-Za-z0-9_.\-]+)"')
# XNU's TUNABLE(type, variable, "boot-arg name", default) reads the argument at start-up, in the files of the display and GPU
# drivers (C++) and in the sandbox stand-in: static TUNABLE(uint32_t, gOnTheBeat, "fb_beat", 1). Also TUNABLE_WRITEABLE and
# TUNABLE_STR. (TUNABLE_DT, whose third argument is a device-tree path with slashes, does not match.)
STRING = re.compile(r'PE_parse_boot_arg_str\(\s*"([A-Za-z0-9_.\-]+)"')     # an argument read as text
TUNABLE = re.compile(r'\bTUNABLE\w*\(\s*[^,()]+,\s*[^,()]+,\s*"([A-Za-z0-9_.\-]+)"')
# Three drivers read their options through a small function that is given the name as a string, and the name is the
# literal at the call: option("modem_again") in hakios.mpss.c and hakios.adsp.c (a static function in each), and for
# Wi-Fi hakios_wifi_option("wifi_keep") with lx_os_option("wifi_irq") of the Linux layer in wifi/lx/src, which calls it.
# The idle preset also reads named arguments through hakios_idle_arg("bt_idle", ...).
# A scan for PE_parse_boot_argn("...") alone misses all of them (about forty names), so these are scanned too.
WRAPPED = re.compile(r'\b(?:hakios_wifi_option|lx_os_option|hakios_idle_arg)\(\s*"([a-z][a-z0-9_]*)"')
OPTION_DEF = re.compile(r'^option\(const char \*name\)', re.M)
OPTION_CALL = re.compile(r'\boption\(\s*"([a-z][a-z0-9_]*)"')
# ... and user space has its own: boot_arg("var_store") in init.c (a static function that reads sysctl kern.bootargs),
# and boot_arg_on("search_model", false) in inject_search.m.
BOOT_ARG_DEF = re.compile(r'^boot_arg(?:_on)?\(const char \*name(?:, bool otherwise)?\)', re.M)
BOOT_ARG_CALL = re.compile(r'\bboot_arg(?:_on)?\(\s*"([a-z][a-z0-9_]*)"')
LOADER = re.compile(r'(?:starts_with\((?:c|cmd|p|a|s)|dsu_token\(pi\.cmdline), "([a-z][a-z0-9_.]*)=')
# user space reads sysctl kern.bootargs into a buffer called arguments, args or argument, and looks in it with strstr:
# strstr(arguments, "gltrace_at="), strstr(args, "touch_lat=1"): the name is what stands before the =
USER = re.compile(r'(?:strstr|boot_arg_number(?:_default)?)\(\s*(?:arguments|args|argument|boot)\s*,\s*"([a-z][a-z0-9_]*)=')
# usbmount's boot_value parser and metal_allow.h's metal_allow_arg take the whole boot string and a bare key.
BOOT_VALUE = re.compile(r'\b(?:boot_value|metal_allow_arg|boot_arg_uint)\(\s*(?:args,\s*)?"([a-z][a-z0-9_]*)"')
# ... and the Metal plug-in has a helper that is given the whole word: hm_boot_arg_set("metal_m2v=1") in HakiosMetalCA.m
HM_ARG = re.compile(r'\b(?:hm_boot_arg_set|boot_word)\(\s*"([a-z][a-z0-9_]*)=')
# Based on xiongnemo/hakios-alioth 1da2607e (userland/src/inject_media.c).
# The media method table's final initializer is an optional whole-word boot argument.
MEDIA_GATE = re.compile(r',\s*"([a-z][a-z0-9_]*)=[01]"\s*\},')      # only_with "x=1", or off_with "x=0"
WORD_ARG = re.compile(r'\b(?:has_boot_arg|boot_arg|boot_word)\(\s*(?:arguments|args),\s*"([a-z][a-z0-9_]*)=')
# alioth_metal.m's helper for a switch that is on unless the boot-args say NAME=0: bootarg_off(args, "metal_split_locals")
BOOTARG_OFF = re.compile(r'\bbootarg_off\(\s*(?:arguments|args)\s*,\s*"([a-z][a-z0-9_]*)"')

# the group an argument is listed under: by the file that reads it (the first match decides)
GROUPS = [
    ("GPU and display", r"hakios\.(adreno|gpu)\.|MiniIO(Surface|MobileFramebuffer)|munch_dsi\.c|gl_osmesa|eagl(?:_app)?\.c"),
    ("Security stand-ins", r"kern_minimac|miniamfi|MiniAppleKeyStore"),
    ("Wi-Fi", r"hakios\.(wifi|wlfw|lx|sta|apple80211)\.|^lx_[a-z0-9]+\.c$"),     # wifi/lx/src/lx_*.c: the Linux layer
    ("Cellular", r"hakios\.(mpss|ipa|cell|nas|qmi)\."),
    ("Audio and battery", r"hakios\.(adsp|audio|sound|speaker|mic|virtio_sound|battery|battguard)\."),
    ("Cameras", r"hakios\.camera\."),
    ("Compute DSP", r"hakios\.cdsp\."),
    ("Touch and buttons", r"hakios\.(goodix|input|buttons|virtio_input|munch_touch)\."),
    ("NFC and sensors", r"hakios\.munch_(nfc|slpi)\.|corenfc_server\.m"),
    ("Storage and APFS", r"hakios\.(ufs|ufshc|virtio_blk|sparse|apfs_check)\.|apfs_vfsops\."),
    ("USB", r"hakios\.(otg|usb|usbhost|usbhid|usbmsc|fs|exfat)\.|^usbmount\.c$"),
    ("Network", r"hakios\.(net|virtio_net)\."),
    ("Haptics and torch", r"hakios\.(haptic|torch)\."),
    ("Chip, thermal and PMIC", r"hakios\.(socinfo|thermal|pmic)\."),
    ("Version", r"hakios\.version\."),
    ("CPU, memory and boot", r"hakios\.cpufreq\.|GenericARMPE|loader_return|\(patch\)"),
    ("Debugging", r"user_exception_trace"),
    ("Loader", r"loader\.c"),
    ("User space", r"."),
]

# who SETS an argument when it is not the person: verified in the loader's command-line assembly and in xl
SET_BY = {
    "usbfree": "the munch loader (UEFI USB stopped for this run)",
    "ufs_shared_pa": "the loader (the address of its block-service page)",
    "battery_shared_pa": "the loader (the address of its charger page)",
    "hakios_kver": "the loader (from the payload's kernel.ver)",
    "hv_wdt_pet": "the loader, when it has armed the watchdog (the runner also passes it)",
    "epoch": "xl (the host's clock)",
    "loader_return_after": "xl (XL_SECS)",
    "sb_delay": "xl (XL_SB_DELAY)",
    # wifi=1 is "all of it, by itself": hakios_wifi_option() answers these as if they were given (wifi_lx=2 wifi_smmu=2
    # wifi_station=1 wifi_keep=1 wifi_irq=1 wifi_ba=1 wifi_wide=1) unless they are given otherwise
    "wifi_lx": "implied by wifi=1 (as 2)",
    "wifi_smmu": "implied by wifi=1 (as 2)",
    "wifi_station": "implied by wifi=1",
    "wifi_keep": "implied by wifi=1",
    "wifi_irq": "implied by wifi=1",
    "wifi_ba": "implied by wifi=1",
    "wifi_wide": "implied by wifi=1",
}


def tracked(root):
    result = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--",
                             "drivers", "devices", "socs", "xnu", "xnuloader", "userland/src", "wifi/lx/src",
                             "tools/mesa/hakios-drm"],
                            cwd=root, capture_output=True)
    files = {os.fsdecode(p) for p in result.stdout.split(b"\0") if p}
    if not files:
        # An exported source tree has no index of its own. Limit discovery to source directories.
        for top in ("drivers", "wifi/lx/src", "xnuloader", "xnu/files", "userland/src"):
            for dirpath, _, names in os.walk(os.path.join(root, top)):
                files.update(os.path.relpath(os.path.join(dirpath, name), root) for name in names)
        files.update(os.path.relpath(p, root) for p in glob.iglob(os.path.join(root, "xnu", "**", "*.patch"), recursive=True))
    # ... and the drivers of the SoC and device repositories checked out here (socs/*/drivers/, devices/*/drivers/, their
    # SoC layers): repositories of their own, which this one ignores, whose drivers read arguments all the same
    for top in ("socs", "devices"):
        for dirpath, _, names in os.walk(os.path.join(root, top)):
            rel = os.path.relpath(dirpath, root)
            if "/drivers" in "/" + rel.replace(os.sep, "/"):
                files.update(os.path.join(rel, n).replace(os.sep, "/") for n in names)
    return sorted(files)


def scan(root, keep=None):
    """{name: {"kernel": {files}, "loader": {files}, "user": {files}, "str": {files}}} found in the tracked source.
    `keep`, if given, is filled with {file name: text} of every source file read (the descriptions are taken from it)."""
    found = collections.defaultdict(lambda: {"kernel": set(), "loader": set(), "user": set(), "str": set()})
    for f in tracked(root):
        if not f.endswith((".c", ".cpp", ".m", ".h", ".patch")):
            continue
        try:
            text = open(os.path.join(root, f), encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        base = os.path.basename(f)
        if keep is not None and f != "xnu/hakios.patch":
            keep[base] = text
        if f.startswith("xnu/") and f.endswith(".patch"):
            text = "\n".join(l[1:] for l in text.splitlines() if l.startswith("+") and not l.startswith("+++"))
            base = "(patch)"
        # the kernel's side: where the drivers are kept (xnu/files/ until they moved to drivers/<subsystem>/) and the Linux layer
        if f.startswith(("xnu/", "drivers/", "wifi/lx/src/")) or ("/drivers/" in f and f.startswith(("socs/", "devices/"))):
            for m in KERNEL.finditer(text):
                found[m.group(1)]["kernel"].add(base)
            for m in STRING.finditer(text):
                found[m.group(1)]["str"].add(base)
            for m in WRAPPED.finditer(text):
                found[m.group(1)]["kernel"].add(base)
            for m in TUNABLE.finditer(text):
                found[m.group(1)]["kernel"].add(base)
            if OPTION_DEF.search(text):             # a file that has its own option(name): its callers name arguments
                for m in OPTION_CALL.finditer(text):
                    found[m.group(1)]["kernel"].add(base)
        if f.startswith("xnuloader/") and f.endswith(".c"):
            for m in LOADER.finditer(text):
                found[m.group(1)]["loader"].add(base)
        if f.startswith(("userland/src/", "tools/mesa/hakios-drm/")):
            for m in (*USER.finditer(text), *BOOT_VALUE.finditer(text), *WORD_ARG.finditer(text),
                      *BOOTARG_OFF.finditer(text)):
                found[m.group(1)]["user"].add(base)
            if base == "inject_media.c":
                for m in MEDIA_GATE.finditer(text):
                    found[m.group(1)]["user"].add(base)
            for m in HM_ARG.finditer(text):
                found[m.group(1)]["user"].add(base)
            if BOOT_ARG_DEF.search(text):
                for m in BOOT_ARG_CALL.finditer(text):
                    found[m.group(1)]["user"].add(base)
    return found


def group_of(files):
    for group, pattern in GROUPS:
        if any(re.search(pattern, f) for f in sorted(files)):
            return group
    return "User space"


def symbols(root):
    """{boot-arg: CONFIG_SYMBOL} of the table in tools/hakios-config.py."""
    out = {}
    path = os.path.join(root, "tools", "hakios-config.py")
    if os.path.isfile(path):
        for line in open(path, encoding="utf-8"):
            m = re.match(r'\s+\("([A-Z0-9_]+)", "(?:bool|int|hex|str)", "([a-z0-9_]+)"', line)
            if m:
                out[m.group(2)] = "CONFIG_" + m.group(1)
    return out


# ---- symbols: one CONFIG_ symbol for each argument the table of tools/hakios-config.py does not already have -----------------

# arguments that the loader or the runner sets, not the person (SET_BY, except the ones wifi=1 implies): no symbol
def given_by_tools(name):
    why = SET_BY.get(name, "")
    return bool(why) and not why.startswith("implied")


# arguments whose value is an address or a window: 0x... (a decimal one would be a mistake)
HEX_NAME = re.compile(r"(_pa|_base|_buffer|_addr|_mem)$|^soc_(?!ipa_fw|pas_|ipa_stream)")

COMMENT_LINE = re.compile(r"^\s*(?:/\*+|\*+/?|//+)\s?(.*)$")


def _clean(text):
    return re.sub(r"\s+", " ", text).strip(" */-:;,")


def _sentence(text, limit=150):
    text = _clean(text)
    m = re.search(r"(?<=[a-z0-9\)])\.(?:\s|$)", text)
    if m and m.start() > 30:
        text = text[:m.start()]
    if len(text) > limit:
        text = text[:limit].rsplit(" ", 1)[0]
    return text


# a description that ends like this was cut in the middle of a sentence: it is not used
UNFINISHED = re.compile(r"(,|\band|\bor|\bwhich is what|\bthe|\bof|\bto|\bwith|\bin|\bfor|\bis|\bas|\ba|\bby|\bwhere|\bthat|\bnot|\bit|\(\w*)$")

MUNCH_FEATURE_ARGS = {
    "wifi_file": "1 joins /redwood/fw/network automatically at boot; 0 waits for Settings > Wi-Fi. From xiongnemo/hakios-alioth (Akhdaa munch port).",
    "wifi_rssi_event": "1 sends APPLE80211_M_RSSI_CHANGED on link-up and every 5 s (keeps status bar Wi-Fi bars accurate). From xiongnemo/hakios-alioth (Akhdaa munch port).",
    "wifi_rssi_bounds": "1 answers wifid's RSSI_BOUNDS (106) request so auto-join accepts known networks. Default 1.",
    "munch_wifi_autojoin": "1 enables hk_wifijoin to re-associate known networks through wifid. Default 1.",
    "wifi_mimo": "1 enables 2-stream Wi-Fi SMPS (MIMO) capability. Default 1.",
    "wifi_ht_ampdu": "HT A-MPDU length factor (1-3: 16, 32, 64 KB; 0 keeps driver default). Default 3.",
    "bt_hid": "0 disables Bluetooth HID keyboard/mouse forwarding via libhakios.bthid.dylib; on by default (userland/src/inject.c, src/inject_bthid.c). From xiongnemo/hakios-alioth (Akhdaa munch port, fixed in Akhdaa 06cdd3ef).",
    "bt_vsc": "0 disables bluetoothd 0xfd48 vendor command rewrite (safe no-op on munch Skywalk H4BC). From xiongnemo/hakios-alioth (Akhdaa munch port).",
    "bt_rpa": "1 sets LE random address before LE Create Connection (safe no-op on munch Skywalk H4BC). From xiongnemo/hakios-alioth (Akhdaa munch port).",
    "bt_trace": "1 logs bluetoothd HCI/SMP traffic (safe no-op on munch Skywalk H4BC). From xiongnemo/hakios-alioth (Akhdaa munch port).",
    "bt_hid_test": "1 injects test Bluetooth keyboard/mouse events when bt_hid is active. From xiongnemo/hakios-alioth (Akhdaa munch port).",
    "appgl_bundle": "The default since 2026-12-23 (appgl_bundle=0 turns it off): an app with our OpenGL ES of its own that looks gl* functions up by name through OpenGLES's bundle (`CFBundleGetBundleWithIdentifier(\"com.apple.opengles\")`, then `CFBundleGetFunctionPointerForName`: media_kit's video output, libmpv, issue #16) gets them: a bundle not found for that identifier is made from OpenGLES.framework's path, and a name it answers NULL for is looked up in OpenGLES's own image (its exports go through our table, as the app's own gl* calls do), then in Mesa (`OSMesaGetProcAddress`: names Apple's OpenGLES never exported, which our OpenGL ES 3.2 and its extensions offer and iOS's 3.0 does not). With appgl_bundle=0, only a log: the first answers of both calls for OpenGLES (`hakios-appgl: APP: OpenGLES's bundle ...` on the console), in apps with our OpenGL ES (`userland/src/inject_appgl.c`). PiliPlus 2.2.1 played video with hardware decoding on with it, for the reporter and here. Ported from xiongnemo/hakios-alioth 51ae2c3a, 450b1d70 and b50f0caf.",
    "board_pil_cdsp": "Physical base of the cDSP firmware carveout. The munch device tree gives 0x87800000.",
    "board_pil_cdsp_size": "Size of the cDSP firmware carveout in bytes. The munch device tree gives 0x01400000.",
    "cdsp": "Set to 1 to run the six compute DSP checks after root mount. Default off.",
    "cdsp_again": "Set to 1 to retry startup even if a previously running DSP did not acknowledge stop. Default off.",
    "cdsp_cached": "Make process memory and apps_mem heap pages cacheable and inner-shareable. Default off. Call buffers, the log ring and check 6 buffers remain non-cacheable.",
    "cdsp_call_ms": "FastRPC call timeout in milliseconds. Accepts 100–60000, default 5000.",
    "cdsp_calls": "Number of timed INFO round trips in check 4. Accepts 1–1000, default 100.",
    "cdsp_cb_mask": "SMMU stream match mask. Default 0x460. Zero requests an exact match.",
    "cdsp_cb_sid": "SMMU stream ID for the compute context. Default 0x1001.",
    "cdsp_create_in": "Number of FastRPC INIT_CREATE inputs. Default 6. Select 4 for the mainline Linux layout.",
    "cdsp_cx": "CX rail corner requested during bring-up. Default 384. Zero skips the vote. A successful vote lasts until reset.",
    "cdsp_delay": "Delay startup after root mount by 1–600 seconds. Default 0.",
    "cdsp_fd100": "Start apps_std file numbers at 100. Default off starts at 0.",
    "cdsp_initmem_mb": "Initial unsigned process memory in MiB. Accepts 1–16, default 4.",
    "cdsp_ipcc": "Enable cDSP IPCC doorbells. Default off so the audio and sensor DSPs can keep their shared interrupt.",
    "cdsp_listen": "Seconds to listen for QRTR services during link bring-up. Default 1.",
    "cdsp_map_align": "Align DSP mappings to their size rounded up to a power of two, capped at 2 MiB. Default 1 for all mappings. 0 uses 4 KiB placement, 2 aligns only process memory and 3 only apps_mem blocks.",
    "cdsp_msgd": "Enable the unsigned shell’s FARF log. 0 disables it (default), 1 selects filter 0x1f001f, and other values supply a level mask.",
    "cdsp_pause": "Milliseconds to pause after each new step is announced. Default 500.",
    "cdsp_quiet": "Send only summaries to the loader log during the checks. Default off.",
    "cdsp_stage": "Stop after check 1–6 and shut down the DSP. The default runs all six.",
    "cdsp_uri": "Select calc to open and close the locally supplied calculator skel at check 4 and stop. Default opens the HakiOS HVX skel and continues.",
    "cdsp_vadsp32": "Return only the low 32 bits of the apps_mem DSP address. Default off returns the whole address.",
    "cdsp_vapps": "Include the host address in apps_mem heap replies. Default off returns zero.",
    "cdsp_wait": "Seconds to wait for the DSP ready indication. Default 5.",
    "bb_state": "1 publishes IOKit bootstage and BasebandState for the alternate X55 CommCenter bridge. Default 0.",
    "blk_wfe": "1 enables an event-stream wait in the loader's block mailbox loop. Default 0.",
    # Based on xiongnemo/hakios-alioth d6b3900f (docs/alioth/boot-args.md).
    "cam_bigout": "1–30 scales a matching Photo-format video data output from the smaller NV12 preview every Nth frame. Still photos and movie formats keep their sensor rendering. Default 1 (since 2026-12-17); 0 turns it off.",
    "cam_graphlog": "1 logs the first two pictures and every hundredth picture at each capture graph output, including destination, size, pixel format and latency. Default 0.",
    "cam_layerlog": "1 traces preview notifications, image queue slot and size, capture connection, session and covering layers in the app. Default 0.",
    "cam_nofence": "1 disables fence support in the mediaserverd preview image queue sink for spatial preview layers. Default 0.",
    "cam_noprimary": "On by default (since 2026-12-17): primary capture rect modification is disabled in mediaserverd, giving Magnifier a sized preview without the stitcher. 0 turns it off.",
    "cam_sinklog": "1 traces the preview sink, image queue payload, enqueue attempts, primary rect and first displayed frame in mediaserverd. Default 0.",
    "ca_metal": "1 enables the experimental CoreAnimation Metal compositor in backboardd. Default 0.",
    "fb_layers_up": "1 stacks CoreAnimation's layers with layer 0 (an app's full-screen CAMetalLayer) at the bottom and each higher layer blended over the ones below; a multi-layer swap is then never scanned out of layer 0 or hidden under an opaque layer 0. Off by default: layer 0 stays on top. Composes such frames on the processors (14-20 ms a frame). Ported from xiongnemo/hakios-alioth 664f1f13.",
    "fb_compose": "1 puts a frame of two whole-display layers -- an app's full-screen CAMetalLayer under CoreAnimation's own frame -- into the panel's memory in one pass: each pixel written once, layer 1 blended over layer 0 only where it has something to show, the panel's memory never read back. Includes fb_layers_up=1. On by default in munch defaults (fb_compose=0 turns it off). A line every 5 s reports frames of two layers and what fb_compose did. Ported from xiongnemo/hakios-alioth 19a9ab8f.",
    "cc_d22": "0 leaves CommCenter's hardware configuration getter alone instead of answering D22/D53g (thyme). Default 1.",
    "munch_cell": "1 turns on the tested cellular profile in one switch (as alioth's dualsim=1): SIM (one SIM, as on alioth; munch_dsds=1 adds the second), signal, SMS, calls and airplane mode through the X55 and the stock CommCenter (impl2), modem NV writes guarded; an argument also given on the line keeps its own value. Default 0.",
    "munch_dsds": "1 turns on dual SIM (as alioth's dualsim=1): the CommCenter DSDS shim, dual SIM capability, a stable label per slot and the second SIM's GW session; 2 also logs CommCenter's label probes; default 0, one SIM.",
    "munch_cc_trace": "1 logs which CommCenter XPC requests each client sends and the shape of each answer (class or nil, error code; never a value), for the first few calls of each. Default 0.",
    "airplane": "1 starts iOS in airplane mode with Wi-Fi kept on (the three settings iOS writes, each only when absent; alioth e6aec69). Default 0.",
    "haptic_bst_ignore": "1 plays through a boost short circuit flag alone instead of resetting the haptic chip, as Android masks it (alioth eefbb2c). Default 0.",
    "usbsh_fork": "0 (default 1 since 2026-12-23): usbsh's TCP port (2323, the computer's way in over usbmux or Wi-Fi) serves every connection in a process of its own, and a peer that has gone no longer holds a write for ever (60 s). With 0 it serves them one after another, as before 2026-12-23: one connection that never ended (a program that did not finish, a hang-up that never arrived) held all the others, and the kernel logged `connection -> 2323 refused (Operation timed out)` for minutes | the old way stopped answering three times in Yamanote Rush runs on 2026-12-23; on alioth the new way answered through a graphics gate and a whole Yamanote Rush run that evening (console, GPU trace, shader modules and draw traces all fetched); not yet tried on munch. Munch's usbsh did not have the TCP listener yet; it is ported here from alioth with the fork fix. Ported from xiongnemo/hakios-alioth 0161029d and 4e9a0493.",
    "lowbatt": "1 enables the clean shutdown when the battery is empty (on by default in munch defaults; lowbatt=0 turns it off): with no charger read, 0 % in two readings in a row or under lowbatt_mv in lowbatt_reads readings in a row; the panel goes off, reboot_kernel(RB_HALT) syncs and unmounts, then PSCI SYSTEM_OFF (SYSTEM_RESET if refused; the loader if both are). Ported from xiongnemo/hakios-alioth 5f4d1356.",
    "lowbatt_mv": "Voltage in mV under which a reading counts as low with lowbatt=1; 3000-3800, default 3400.",
    "lowbatt_reads": "Consecutive readings under lowbatt_mv before the shutdown starts; 1-30, default 3.",
    "lowbatt_force_s": "Seconds after the shutdown began before the data volume is synced and loader_return() is forced; 10-600, default 60.",
    "lowbatt_off": "With lowbatt=1: 1 powers off via PSCI SYSTEM_OFF, 0 returns to the loader so logs stay fetchable over USB. Default 0 (munch defaults).",
    "lowbatt_test": "1 (or N >= 2 seconds): from 60 s (or N s) after boot every reading counts as 0 % and 100 mV under lowbatt_mv, the charger still read as it is; test only, off by default.",
    "idle_set": "1 enables the measured idle polling intervals (glink, wifi, sound, mdm, haptic, net, mic, torch, and bt_idle). Use idle_set=1 bt_idle=0 on POCO F4 to keep QCA6390 Bluetooth awake. Default 1 (munch defaults).",
    "bt_idle": "Bluetooth UART worker nap interval in ms while the controller sleeps (IBS). Keep 0 on POCO F4 if QCA6390 fails to acknowledge in-band wake. Default 0 (munch defaults).",
    "amp_lead_ms": "Hold sound start back N ms (0-200) while TFA9874 amplifiers wake so clicks are not clipped. Default 40 (munch defaults).",
    "cpufreq_hwtop": "1 caps each CPU group's frequency table at the clock read back from hardware (fixes inflated average MHz reports). Default 1.",
    "fr_min": "Raise UIKit frame-rate request ceilings to at least N fps (e.g. 120). Default 120.",
    "gl_wrap_once": "1 hashes static CGImage-backed IOSurfaces once instead of every frame. Default 1.",
    "cam_pieces": "Splits ISP frame rendering into 1-64 worker jobs. Default 32.",
    "cam_gather": "1 processes only preview cells selected for output (2 down to quarter crop width). Default 1.",
    "cam_stats": "Sample every Nth Bayer cell (1-32) along each axis for camera statistics. Default 8.",
    "state_shaders": "1 saves compiled shaders and Metal translations inside saved app states. Default 1.",
    "loader_return_wall": "1 counts loader_return_after on CNTVCT_EL0, which runs on during system sleep, so a test run that slept still ends on time (alioth 03ba485). Default 0.",
    "lsd_hrn": "0 leaves +[LSHRNSupport deviceConfiguredForHRN] as it is (lsd waits for mobileactivationd, the clipboard and identifierForVendor hang); default 1 answers NO at once (alioth b651072).",
    "corenfc": "Core NFC service is enabled when nfc=2. Set 0 to disable the service.",
    "corenfc_ndef": "1 enables Core NFC NDEF reader sessions. Requires nfc=2. Default 0.",
    # Based on xiongnemo/hakios-alioth ea642d49 (docs/alioth/boot-args.md).
    "ddr_demand": "1 adjusts the display-on MC0 and SH0 vote to GPU load, CPU load and input. Requires cpufreq=1, ddr=2 and a running CPU governor. kern.hakios.ddr_demand toggles it and kern.hakios.ddr_vote reports the vote. Default 0.",
    "ddr_low": "Idle display-on memory vote while demand voting is enabled. Range 1 to one below the full boot vote. Default 1024.",
    "ddr_hold_ms": "Time a busy sample or display wake holds the full memory vote with demand enabled. Clamped to 250–60000 ms. Default 2000.",
    "ddr_cpu_pct": "Busiest core load in a CPU group that requests full memory bandwidth with demand enabled. Range 10–100 percent. Default 70.",
    "disp_census": "1 logs frame delivery while the panel sleeps and measures panel wake time. Default 0.",
    "disp_off_ar": "1 pauses display autorefresh while the panel sleeps. Default 0.",
    "dsu_boot": "1 loads a plaintext DSU system into RAM for an explicit one-shot boot. Default 0.",
    "dsu_data": "1 keeps /private/var on DSU HFS+, 2 uses the DSU archive. Requires a verified live DSU map and write plan. Default 0.",
    "dsu_newfs": "1 permits first-time formatting of a newly claimed DSU HFS+ data area. Default 0.",
    "var_hfs_new": "1 permits DSU HFS+ formatting when the first block is empty. The loader injects 2 on a fresh claim. Default 0.",
    "sysapps_rescan": "1 rescans and re-registers /Applications/*.app when the system image changes on a kept data volume; 2 rescans every boot.",
    "ir": "IR blaster on QUP0 SE2 (GPIO116, /dev/hakios-ir): 0 off, 1 probe/status only, 2 send frames via SE DMA.",
    "dt_buttons": "0 suppresses the loader's buttons and multi-touch nodes on Munch. Default 1.",
    "fpd_hfs": "0 disables File Provider eligibility for the Munch RAM or HFS+ data volume. Default 1.",
    "gov_idle_pct": "Set the CPU load threshold for governor idle waits to 10–90%. Omit to keep the built-in threshold.",
    "gov_why": "Report why the CPU governor could not take an idle wait. Set 0 to suppress the report.",
    "haptic_trim": "Override the Munch AW86927 resonance trim (0–63). Omit for the stock trim.",
    "hfs_fpfs": "0 disables the HFS+ and RAM sync-root compatibility and the two neutral VFS read replies. Default 1.",
    "iokit_miss": "0 suppresses the bounded IOKit missing-provider class census. Default 1.",
    "keys_dark_ms": "Poll buttons every 20–100 ms while the panel is blanked. Omit for the normal interval.",
    "lang": "Seed RAM preferences before launchd, for example zh-Hans or zh-Hant. Default is unset.",
    "logsave": "Capture the console into RAM-backed /private/var/log/hakios on Munch. Set 0 to disable.",
    "logsave_dark_ms": "Poll the console every 200–2000 ms while blanked. Omit for the normal 100 ms interval.",
    "logsave_rotate": "Rotate logs at the requested size in MiB and compress closed segments. Default 16; 0 writes one file per boot.",
    "mad_eap": "1 makes the 802.1X client's MobileActivation query return an unavailable result immediately. Default 0.",
    "mad_fast": "0 disables the immediate unactivated identity reply to apsd. Default 1.",
    "metal_memoryless": "0 disables the Metal memoryless render-target capability. Default 1.",
    "gpu_hwcg": "0 / 1 (off): the 3D core's hardware clock gating as Linux sets it for the A650 (a6xx_set_hwcg with the a650_hwcg table: the shader processors' clock stopped, 49 registers, the clock back, RBBM_CLOCK_CNTL 0x8aa8aa82), at every start of the core, munch only. Without it the gating registers keep their reset values (no gating, every clock running). A test road for the Yamanote Rush GPU hang; staging already had the same implementation from hackios-op8pro, aligned with the alioth commit. Ported from xiongnemo/hakios-alioth 504411ab.",
    "gpu_perf_s": "1-60 (off): a profile of the shader processors: every N s while the GPU has work, one kernel line `adreno: gpu perf:` with the time, the core's speed and the twelve SP counters the hang watch reads since the last line -- cycles busy, with the ALUs working, stalled on the VPC and on the RB, and the eight of `gpu_hang_sp=` (by default stalled on the texture unit, wave context cycles, FS / VS stage wave cycles, waves waiting / idle / in a long sync / at a join). What a GPU-bound app's shaders spend their cycles on. Ported from xiongnemo/hakios-alioth a678260a.",
    "gpu_hang_s": "2: how many seconds the GPU may stand still (the fence, the ring's read pointer and its place in the first-level command buffer unmoved) before the kernel calls it hung and brings it back; 1-120. Whatever N is, once the GPU has stood still for a second the kernel logs a line every second: the status, where it is in the second-level command buffer, and what the shader processors did since the last line (cycles busy, with the ALUs working, stalled on the VPC, stalled on the RB -- their counters 20-23). A diagnostic for Yamanote Rush's hang: ALU cycles going on means a shader still running (a draw that takes seconds), none means a deadlock. A second line gives the counters 12-19 (`gpu_hang_sp=`). Ported from xiongnemo/hakios-alioth 18cd2ab6 and 54f883bd.",
    "gpu_hang_sp": "4,9,10,12,20,22,24,26: what the shader processors' counters 12-19 count for `gpu_hang_s`'s second line (a6xx `a6xx_sp_perfcounter_select` numbers, 0-127, up to eight, in order): by default cycles stalled on the texture unit, wave context cycles, fragment-stage and vertex-stage wave cycles, and waves waiting, idle, in a long sync and at a join -- what the waves of a hang wait on. Ported from xiongnemo/hakios-alioth 54f883bd.",
    "gpu_switch_wait": "0 (default 1 since 2026-12-23): when one app's GPU work is still running and another app's comes (the kernel has to switch the GPU's page tables, which waits for the GPU to finish what it has), the switch waits as long as the GPU makes progress, and gives up only when the hang watch would call the GPU hung (`gpu_hang_s=`) or after 30 s. With 0 it gives up after 500 ms, as before, and that submission is never given to the GPU: its work is not drawn and the app's waits for it run out. Either way the submissions not given to the GPU are counted in `kern.hakios.gpu_dropped` (System Check reads it). Munch's client address spaces are off by default (`gpu_spaces=1` turns them on). Written 2026-12-23 after System Check's 15-minute `metal.stress` on alioth's phone: 274 s in, with ~500 ms of its work queued, the render server's submission was dropped this way and four stress command buffers failed ('did not finish within two seconds') with no GPU hang; on 2026-12-24 the new way ran the same 900-s stress: it waited twice (about 0.5 s each), dropped nothing, and metal.stress passed (4303 command buffers, none failed); not yet tried on munch. Ported from xiongnemo/hakios-alioth 1bf3a746 and b4aa38dc.",
    "gpu_hang_forgive": "0 (default 1 since 2026-12-24): after the GPU has hung and been brought back (`gpu_recover`, on by default), the app whose work hung it goes on: only the submissions that were lost fail, as on Linux's msm driver. An app is forgiven at most once a minute: one that hangs the GPU again within a minute of being forgiven is refused as before, so that it alone cannot use up the three recoveries a minute (after which the GPU is not brought back for any app). With 0 the app is refused at its first hang, as before: every submission it makes afterwards fails, so its picture stays frozen until it is restarted. Made for Yamanote Rush, whose hang comes at random minutes into play. `kern.hakios.gpu_hangs` still counts every hang (System Check's `gpu.hangs` fails on it). Written 2026-12-23; on alioth's phone 2026-12-24 (Yamanote Rush, `gpu_hang_forgive=1`, 30 min, the game left open): one hang, the GPU back after 28 ms, and the same game process drew for the rest of the run -- 207 gameplay windows of 2 s after it at a median 28.6 frames a second with ~60 ms of GPU time each (refused, it was ~110 empty frames a second with ~0.2 ms); the default build the same day (Yamanote Rush, nothing extra, 30 min, the game left open): three hangs, each brought back in 26-27 ms, and after each the same game process went on drawing (47, 126 and 68 gameplay windows of 2 s, medians 29.0, 29.5 and 30.0 frames a second, nothing refused); the graphics gate on that build: no regression; not yet tried on munch. Ported from xiongnemo/hakios-alioth e3a52813, 87f6eda1, c9b09310 and 704eec99.",
    "gpu_hang_map": "0 / 1 (off): who waits on whom in a GPU hang: 48 counters of the fixed-function blocks (PC, VFD, HLSQ, VPC, TSE, RAS, LRZ, RB: busy, working, stalled on / starved by their neighbours, plus HLSQ's VS/FS mode-switch wait, the VPC's local memory full waiting for interpolation to end and its WIT full, LRZ busy and stalled on the RB's bary planes, the RB busy and starved of bary planes) set at every start of the core; the hang watch's lines (`gpu_hang_s=`) then also say which of them moved each second (`X>Y`: X stalled on Y, `X<Y`: X starved by Y) and RBBM_STATUS1-3, and under `gpu_perf_s=` each profile line has them too (a baseline). Ported from xiongnemo/hakios-alioth 75c551c6 and 6bd8a481.",
    "gpu_reg": "OFF:VALUE[,OFF:VALUE...] (none): an experiment; up to 8 of the 3D core's registers (OFF in a6xx.xml words, hex or decimal, below 0x10000) written last at every start of the core, each logged with the value it had. Only useful for registers only the kernel writes (e.g. PC_DBG_ECO_CNTL 0x9e00): Mesa writes its own again at every submission. Ported from xiongnemo/hakios-alioth 6bd8a481.",
    "gpu_rail_top": "RPMh level (off): an experiment; the GPU's top speed (munch 670 MHz) at RPMh supply level N instead of the table's (NOM_L1 320 on munch); only upward, at most 416 (TURBO_L1). The margin test for a rare GPU hang: if more supply at the same speed makes it go away, the cause is electrical. Ported from xiongnemo/hakios-alioth 6bd8a481.",
    "gpu_acd": "0 / 1 (off): an experiment (munch only), the vendor's adaptive clocking (ACD, which stretches the GPU clock when its supply droops): the phone's own per-level `qcom,acd-level` values from munch's device tree (0xa02b5ffd for 305-490 MHz, 0x802b5ffd for 525-670 MHz) sent to the GMU as an ACD table and the feature turned on (as the vendor's driver does; Linux does not for the A650). The always-on processor is not told, so the supply keeps its full margin; refused by the GMU, the GPU goes on without ACD. Ported from xiongnemo/hakios-alioth 6e535556.",
    "gpugov_pending": "The default since 2026-12-23 (gpugov_pending=0 turns it off): the GPU governor counts outstanding GPU work: a 50 ms look at whose start work was outstanding that is still not done at its end counts as 100 % busy (the idle rule is held while the core's fence has not reached the last submission), and the minute line adds 'gpugov_pending: N looks counted busy with a submission outstanding through them'. 0: as before 2026-12-23. Ported from xiongnemo/hakios-alioth fa9be45a and 7e6666dd.",
    "metal_plugin": "On by default since 2026-12-24 for Apple Maps only (`metal_plugin=0` turns it off; `metal_plugin=1` keeps the 2026-12-13 behaviour of giving the device through Apple's own Metal discovery to the applications the allow-list rules allow as well): the kernel's graphics accelerator service ('sgx', IOAcceleratorES) names the port's Metal plug-in (MetalPluginName AliothMetal, MetalPluginClassName AliothMetalPlugin), and MTLCreateSystemDefaultDevice() then opens /System/Library/Extensions/AliothMetal.bundle (a link to /redwood/lib/AliothMetal.bundle) in every process that asks. By default it gives the device only to the programs given it by default -- Apple Maps (`Maps`) -- and to those named in `metal_procs=` or /redwood/etc/metal-procs; the applications keep the device their own library registers, as before. Every other process gets no device. backboardd never: the kernel hides the two names from it and the bundle declines there too, so the compositor stays on OpenGL ES and `ca_metal=1` keeps its own registration (strike counter, hang watchdog). The kernel hides them from SpringBoard as well unless `metal_procs=` names it, so the bundle is not even loaded there. System Check's `metal.services` test looks for that name. Each process that asks says once on the console `aliothmetal-plugin[NAME PID]: allowed` or `declined`, and why. On munch, `metal_driver=hakios` (HakiosMetal) wins when both are asked for. Needs a root built with the Metal driver (METAL=1) and a system image made after 2026-12-13. On alioth's phone 2026-12-24 with `metal_plugin=1 metal_procs=Maps`: Maps drew with the port's driver, its tiles loaded over Wi-Fi without a SIM, and the standard map and the satellite view came out right (issue #11); the default the same day (no `metal_plugin=` or `metal_procs=`, the system image with Maps): 'aliothmetal-plugin[Maps ...]: allowed, Maps is one of the programs given the device by default', the standard map drawn right; the graphics gate on that build: no regression, and System Check's `metal.services` passes for the first time (the accelerator names the plug-in). Not yet tried on munch. Ported from xiongnemo/hakios-alioth 5769f161 and 704eec99.",
    "metal_procs": "Program names (default: `Maps` since 2026-12-24): these programs of the system are given the port's Metal device through Metal's own discovery as well (executable names, e.g. `MediaRemoteUI`; also `/redwood/etc/metal-procs`, one a line), in addition to Apple Maps, which is given it by default (`metal_plugin=0`: none of them). App extensions and widgets only when named; SpringBoard only when this boot-arg names it (the kernel reads the boot-arg, not the file); `backboardd` never, even when named. A program named loads the driver and Mesa, and its Core Image, Vision and the like then work on the GPU: name one at a time. On alioth's phone 2026-12-24: `metal_procs=Maps` gave Apple Maps the device; no other program tried. Not yet tried on munch. Ported from xiongnemo/hakios-alioth 5769f161.",
    "metal_fbread_samples": "0 (default 1 since 2026-12-24): metal_fbread_samples=0 makes a framebuffer fetch (a fragment function reading `[[color(n)]]`) in a pass drawn in tiles read a memoryless multisample colour attachment as one sample again, as before 2026-12-24. Such an attachment, resolved at the store, is a 4x surface over the one-sample resolve texture (resolved in the tiles), and freedreno's descriptor for the read (`patch_fb_read_gmem`) took its sample count from that texture: one sample over 4x data, so every fetch read the wrong texel of the bin. By default it takes the samples the bins hold (`tools/mesa/metal/fd6-fbread-msrtt.patch`, `HAKIOS_FD_FBREAD_SAMPLES`). Apple Maps' satellite view draws in such a pass (1125x2436, 4x, depth/stencil, 3 pipelines that read the framebuffer: `metal_fd_trace=1`), and whole triangles came out with coarse, magnified imagery and the roads as a translucent veil (issue #11). Written 2026-12-24 from `metal_fd_trace=1` on alioth's Maps (batch `gmem_reason 0x26`: depth, stencil, framebuffer read); the patch is in the Metal series and builds; on alioth's phone 2026-12-24 System Check 60's `metal.maps.satellite` (Maps' pass, one scene drawn eight ways) was right in every way with it and wrong with `=0` in the six ways that read the framebuffer at 4x, as before the fix, and Apple Maps' satellite view at 4x came out as it does with every texture made one sample (a test build): roads solid, no coarse triangles; not yet tried on munch. Ported from xiongnemo/hakios-alioth e29dd93e and 0bcf814c.",
    "metal_memoryless_pool": "1 (off by default): keeps the memory of a memoryless texture that goes and gives it to the next memoryless texture of the same device, shape (format, type, size, levels, samples, usage) and kind (tile-only or not) instead of a new texture from the library -- up to 4 of them and 256 MB, let go of after 2 s unused and all at once under memory pressure; its old contents are discarded first, metal_stats=1 adds a 'stats: memoryless pool:' line. Written 2026-12-22; on alioth's phone 2026-12-24 (Apple Maps, 9 minutes with the standard and the satellite map, metal_stats=1): works as made -- the 'memoryless textures given memory so far' total (a running total of memory handed out, not of memory held, nor of memory the kernel made: Mesa's buffer cache hands most of it out again) went from 132 to 2,724 MB (without the pool, on an earlier build: 2,013 to 86,985 MB in the same 9 minutes, with less drawn), 2,952 textures given kept memory, both maps drawn right. But the kernel's 'HakiosGPU: buffers' lines made as many buffers with it as without (711 against 675 in the 9 minutes, all programs), and Maps' times a buffer did not get better (encode 7.0 against 6.7 ms, GPU 4.6 against 4.9 ms): Mesa's buffer cache was already giving that memory again. Left off: nothing measured gets better; a memoryless texture needs real memory on this GPU anyway (metal_ds_real). Not yet tried on munch. Ported from xiongnemo/hakios-alioth 2b957ce3 and 55baca90.",
    "metal_draw_trace": "N seconds (1-86400), or `file` (off): a diagnostic that says one frame's whole draw list on the console as `draw trace:` lines. Made for Yamanote Rush, whose UI hints are drawn nowhere: Unity's UI masks use the stencil, and metal_stats=1's pass shapes say nothing of the draws inside a pass. About N seconds after a Metal process's first command buffer, the next frame -- from one `-presentDrawable:` to the next, or the next 8 command buffers if the process does not present -- is said in encode order: each render pass's attachments (MTLPixelFormat number, sample count, size, load and store actions, clear values, resolve and how), draw count and final depth/stencil store actions; each draw's pipeline (each stage's function name with the hash metal_dump_air=1 puts in its air-NAME-HASH.bc file name), primitive, vertex/index/instance counts, cull and winding, depth/stencil state with reference values, blend and write mask per attachment, scissor and viewport, fragment textures and samplers; compute kernels and grids; blit kinds. A texture is named `#` and six hex digits. A copy goes to drawtrace-PID-K.txt in the process's temporary directory. A file `hk-draw-trace` there records the next frame (looked for once a second, deleted when seen); metal_draw_trace=file is that trigger only. At most 4000 lines a frame. Off, the cost is one test a draw; the present hooks are added only when it is on. Ported from xiongnemo/hakios-alioth 215d0dd4.",
    "metal_draw_trace_procs": "NAME[,NAME...]: limits metal_draw_trace to processes whose name (getprogname) contains one of the NAMEs (as hkdrm_rd=); without it every Metal process traces. Ported from xiongnemo/hakios-alioth 215d0dd4.",
    "metal_fd_ccu_once": "1 (off): `RB_CCU_CNTL` (and the wait for idle before it) written once per pass instead of again at every tile (gallium's `HAKIOS_FD_CCU_ONCE`, same patch as `metal_fd_lrzfb`), as upstream gallium does since 2025-11 and Turnip does. A test road for Yamanote Rush's GPU hang. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 82a88f2b.",
    "metal_fd_lrzfb": "0-4 (off): The LRZ feedback mask of the GMEM rendering pass's `GRAS_BIN_CONTROL` / `RB_BIN_CONTROL` (gallium's `HAKIOS_FD_LRZFB`, our patch `tools/mesa/metal/fd6-tile-roads.patch`). Gallium writes 2 there, Turnip 3 when it bins in hardware. A test road for Yamanote Rush's GPU hang: one of three places where the two drivers program the A650 differently. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 82a88f2b.",
    "metal_fd_magic": "NAME=VALUE[:NAME=VALUE...] (off): Metal, a test road for a GPU hang; replaces some of the GPU's 'magic' register values in freedreno by name (`PC_POWER_CNTL`, `PC_MODE_CNTL`, `VPC_DBG_ECO_CNTL`, `SP_DBG_ECO_CNTL`, `HLSQ_DBG_ECO_CNTL`, `SP_CHICKEN_BITS`, ... -- values taken from Qualcomm's driver, their meanings mostly unknown; `tools/mesa/metal/fd-hakios-regs.patch`, `HAKIOS_FD_MAGIC`). Each replaced value is written to the console. Wrong values can hang the GPU (the kernel then resets it). Made for Yamanote Rush's hang (a vertex/fragment deadlock in the A650's primitive flow), to try register values without a new build. On alioth's phone 2026-12-24 (Yamanote Rush, 30-50 min each): the replaced value shows on the console; `PC_MODE_CNTL=0xf` (0 hangs in 50 min, then 2 in 17 min with it as the default) and `PC_MODE_CNTL=0x9f` (1 hang in 30 min) did not stop the hang; not yet tried on munch. Ported from xiongnemo/hakios-alioth 2345c96c and 82a88f2b.",
    "metal_fd_mv_track": "1 (off): `PC_MULTIVIEW_CNTL` written through `CP_REG_WRITE`'s `UNK_EVENT_WRITE` tracker, as Turnip and the Android driver write it (gallium's `HAKIOS_FD_MV_TRACK`, same patch as `metal_fd_lrzfb`). The firmware then sends an event (0x3f) at every program change. A test road for Yamanote Rush's GPU hang. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 82a88f2b.",
    "metal_fd_nonpos_pad": "1 (off): `VPC_CNTL_0`'s NUMNONPOSVAR one vec4 (4) more when the fragment shader's varyings take an odd number of vec4 slots (gallium's `HAKIOS_FD_NONPOS_PAD`, our patch `tools/mesa/metal/fd6-nonpos-pad.patch`) -- what upstream Turnip does on a7xx gen1/gen2 under the quirk `QCTDD08049535_numnonposvar_alignment`, whose note says varying storage alloc/dealloc goes wrong without it. A test road for Yamanote Rush's GPU hang on the A650 (a vertex <-> fragment deadlock with the VPC's memory full of varyings; its fragment shader reads 26 varying components, 7 vec4 slots); upstream does not set the quirk for a6xx. Costs a little VPC memory a vertex where it applies. On alioth's phone 2026-12-24 (Yamanote Rush, 30 min): did not stop the hang (3 hangs); not yet tried on munch. Ported from xiongnemo/hakios-alioth a1873d68 and 82a88f2b.",
    "metal_fd_syncdraw": "1 (off): A diagnostic: a `CP_WAIT_FOR_IDLE` after every draw, so each draw is done before the next starts (gallium's `HAKIOS_FD_SYNCDRAW`, same patch as `metal_fs_switch_label`; Turnip's `TU_DEBUG=syncdraw`). If Yamanote Rush's vertex <-> fragment deadlock needs two draws in flight, it stops with this. Slow: frames take longer. On alioth's phone 2026-12-24 (Yamanote Rush, 30 min at 670 MHz): no hang, where the runs before it hung 1-5 times in 30 min; play-time frame rate and GPU time about the same as without it. Its narrower twin `metal_fd_sync_prog` is now on by default; not yet tried on munch. Ported from xiongnemo/hakios-alioth 2b7fe2e0, e84bcca6 and d4d96f6d.",
    "metal_fd_sync_prog": "0 (default 1 since 2026-12-24): `metal_fd_sync_prog=0` drops the wait for idle (`CP_WAIT_FOR_IDLE`) that freedreno puts before every draw whose program changes (`tools/mesa/metal/fd6-syncprog.patch`, `HAKIOS_FD_SYNC_PROG`), as before 2026-12-24. With the wait, two draws with different programs are never on the GPU together. Yamanote Rush's GPU hang is a deadlock between the vertex and fragment sides of the A650 that needs two draws in flight: without the wait it hung 1-5 times in every 30 minutes of play at 670 MHz, with it none (`metal_fd_syncdraw=1`, a wait after every draw, did the same). On alioth's phone 2026-12-24 (Yamanote Rush at 670 MHz): as `metal_fd_sync_prog=1`, 30 min with no hang; on the default build, 60 min with no hang (609 two-second windows of heavy play), frame rate and GPU time the same as without it; graphics gate on the default build: no regression (710 cases), `metal.perf.arrays` (a program switch at every draw) 29.2 -> 35.5 ms, within what earlier boots showed; 2026-12-25, System Check 1.8 (65) `metal.prog.overlap` (a draw of another program writing down, as it starts, how much of a long draw before it had finished): with the wait it never overlapped (6 of 6 tries), with `metal_fd_sync_prog=0` it overlapped 6 of 6 times: FAIL; not yet tried on munch. Ported from xiongnemo/hakios-alioth e84bcca6, c414bb16, d4d96f6d and 9584bf83.",
    "metal_fd_regs": "0xREG=VALUE[:0xREG=VALUE...] (off): Metal, a test road for a GPU hang; writes up to 16 GPU registers (offsets as in Mesa's a6xx.xml) last in every command stream's fixed state (`tools/mesa/metal/fd-hakios-regs.patch`, `HAKIOS_FD_REGS`). Wrong values can hang the GPU (the kernel then resets it). Made for Yamanote Rush's hang (a vertex/fragment deadlock in the A650's primitive flow), to try register values without a new build. On alioth's phone 2026-12-24 (Yamanote Rush): the replaced values show on the console; not yet tried on munch. Ported from xiongnemo/hakios-alioth 2345c96c and 82a88f2b.",
    "metal_fs_end_nops": "1-256 (off): N nops just before every fragment shader's end (ir3's `HAKIOS_IR3_FS_END_NOPS`, our patch `tools/mesa/metal/ir3-fs-end-nops.patch`; the value is part of ir3's disk-cache key). A test road for Yamanote Rush's GPU hang on the A650 (a vertex <-> fragment deadlock): Mesa issue 16389, \"[Turnip/A650] Hangs in several games\", found that about 30 nops there stopped those hangs (its other workaround, `PC_MODE_CNTL` 0x9f, is a `metal_fd_magic=` value). Costs N instructions at the end of each fragment shader. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 52ed1b6f.",
    "metal_fs_switch_label": "1-1024 (off; upstream uses 42): Once a fragment shader of N or more instrlen units (16 instructions each) has been drawn with, two `CP_EVENT_WRITE(LABEL)` before every later draw whose program state changes (gallium's `HAKIOS_FD_FS_SWITCH_LABEL`, our patch `tools/mesa/metal/fd6-switch-label.patch`). Upstream merge request !47656, \"tu: emit events after long fragment shaders on A650\" (open since 2026-12-19): one of the A650's shader processors can keep an earlier fragment shader's instruction cache and constants at a later program switch once a fragment shader of 42 or more units has run; the Android driver puts two LABEL events before the program at every later change. A test road for Yamanote Rush's GPU hang (its YR/Toon fragment shader is ~530 units). On alioth's phone 2026-12-24 with 42 (Yamanote Rush, 30 min): did not stop the hang (5 hangs); not yet tried on munch. Ported from xiongnemo/hakios-alioth 2b7fe2e0 and 82a88f2b.",
    "metal_ir3_no_ei": "1 (off): No `(ei)` in fragment shaders: their varying storage is released at their end (ir3's `HAKIOS_IR3_NO_EI`, same patch as `metal_vs_end_nops`, part of the disk-cache key) -- ir3's own path when it cannot find the last input early, and upstream calls `(ei)` only a performance hint on a6xx. A test road for Yamanote Rush's vertex <-> fragment deadlock over the VPC's varying storage: if the release at `(ei)` is part of the loop, the hang rate moves. May cost some speed (varying storage held longer). Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 05baf47f.",
    "metal_ir3_debug": "FLAGS (off): Mesa's `IR3_SHADER_DEBUG` names, comma-separated; sets `IR3_SHADER_DEBUG` for Metal processes, so the shader compiler (ir3) can be run with its test switches -- for example `metal_ir3_debug=nopreamble` (no shader preambles), `nouboopt` (no uniform-buffer lowering), `nocache` (no ir3 disk cache). ir3's disk cache keys on these flags; our own translation cache sits before ir3. A test road for bisecting GPU hangs and wrong pictures, not a fix. Ported from xiongnemo/hakios-alioth a4f1171c.",
    "metal_drawable_peek": "1 (off) is a diagnostic: once the GPU has finished a command buffer that drew or blitted into an IOSurface (a drawable), the driver reads that surface back and logs what it holds -- 64 points of a grid: how many are not black, how many have no opacity, and its centre -- at most one peek: line every 2 s a process (the first 4 at once). It tells whether a picture that looks wrong on the screen is already wrong in the surface or is right there. It reads the surface's memory on the completion queue, so it costs time.",
    "metal_present_after_gpu": "1 (off) is a test road: a command buffer's scheduled handlers -- a present is one -- are delivered once the GPU has finished it, not once it is submitted. The GPU's one ring puts a frame before the window server's reading of it, but not before the display's own reading of a surface it was handed straight as a layer (an app's full-screen CAMetalLayer); if a picture is shown before it is finished (torn, half drawn), this should take that away, with presents coming later.",
    "metal_packed16_high": "1 (off by default) serves Metal's four packed 16-bit formats (40-43) with their colour channels named from the high end, the old comparison table; by default they use Apple's low-end layout (B5G6R5, A1B5G5R5, A4B4G4R4, B5G5R5A1). RWA_PACKED16=0 still declines all four. Ported from xiongnemo/hakios-alioth 65885e8b.",
    "metal_split_locals": "On by default since 2026-12-21 (`=0` turns it off): each local array of a shader that is only loaded and stored as 32-bit words through its own element pointers becomes an array of its own (uint[] or uvec4[]), instead of bytes of the one scratch block every local shared; ir3 keeps it in registers (up to 256 bytes) or as constant data, where scratch was private memory for every pixel. Part of the translation cache's key. Ported from xiongnemo/hakios-alioth a5b2ef66 and 11a0db48.",
    "metal_fp_contract": "1 (off by default) lets NIR fuse and reassociate Metal's fast-math float operators (nnan, ninf and nsz), leaving them inexact; contraction changes the last bit, so off by default. Part of the translation cache's key. Ported from xiongnemo/hakios-alioth 5080080a.",
    "metal_ptr_slots": "1 (off by default): the Metal translator takes a pointer kept in a local (its byte offset kept there, where it points remembered while translating) and arrays of textures (array<texture2d<T>, N> bound as N textures, an element chosen at run time). Since 2026-12-22 also when the local is reached through a function's pointer argument whose offset the call site knows: a struct of device pointers built in a local and passed to a function of the module, where the pointers are read back. Corpus with the phone's switches: 8,588 -> 9,063 translated (144 by the same day's store through a chosen pointer, 331 through a known offset); none lost. Ported from xiongnemo/hakios-alioth 3e3f76d9.",
    "hkdrm_rd": "A process name part (off): diagnostic, for naming the packet a GPU hang stops at: every GPU submission of a process whose name contains one of the `NAME`s (Yamanote Rush: `YamanoteRush`) is written to its tmp directory as `hkrd-FENCE.rd` (freedreno's .rd format, as Mesa's cffdump and crashdec read it; FENCE is the kernel's number of the submission, the one its hang report says), the last 64 kept. In it: the submitted command buffers and what they point to (indirect buffers, draw-state groups), what their CP_LOAD_STATE6 packets load from memory (the shaders the GPU was given, texture and sampler descriptors, constants), and since 2026-12-23 the buffers of UBO descriptors given in the packet itself, up to 1024 vec4s each (what a shader reads with an index of its own: URP's urp_ZBins and urp_Tiles); not vertex, index or texture data. When a wait for the GPU runs out after a second or more (the core stuck), the kept files of the 32 fences before the one waited for are written again as `hkrd-FENCE-late.rd`, every range read from memory as it is then: what the GPU reads, beside what it was given (rd-diff.py compares them). Every submission costs a file, so it is slower. Ported from xiongnemo/hakios-alioth 8bd5d7ff, daf70981, c3605519, 083d8bf0 and 96550315.",
    "metal_gpu_times": "The default since 2026-12-23: GPUStartTime / GPUEndTime from the GPU's own clock (its 19.2 MHz always-on counter, through HakiosGPU's kHakiosFenceTimes and rwa_fence_wait_times); metal_gpu_times=0 gives the host's times, as before. While on, every command buffer's work goes to the kernel at its commit (as metal_submit_now=1), so one submission is one command buffer; the driver turns the ticks into mach time with an offset learnt from when buffers are seen done (the smallest gap; learnt again if the GPU's counter starts over). Graphics gate 1222-225802 with it on: metal.gputime passes, metal.stress longest GPU time 70 -> 35 ms, Scene gpu_span p95 16.4 -> 14.5 ms. The GPU's start is kept no earlier than kernelEndTime and its end no later than when the buffer was seen done (Apple's order; the offset's error kept out, since 2026-12-23). Ported from xiongnemo/hakios-alioth 2ffaaa81, 309ab7fa and 7c75ae94.",
    "metal_ds_real": "The default since 2026-12-23; metal_ds_real=0 brings back the one-sample tile-only texture of 2026-11-17 to 2026-12-23 for a memoryless multisample depth/stencil texture (13.7 MB instead of 55 for a full-screen 4x one); metal_ds_real=1 and metal_tile_depth=0 (its older name) ask for the default. By default such a texture (Apple Maps' 4x Depth32Float_Stencil8, Flutter's clips) is given a real texture of all its samples, as before 2026-11-17. The tile-only one has nowhere to keep its samples -- nor its separate stencil plane -- when freedreno ends the pass's batch partway and the next batch loads it back from one sample; System Check's metal.stencil.levels has two ways that make the driver do that. Colour attachments stay resolved in the tiles. System Check 47 metal.stencil.levels passes with it on. Ported from xiongnemo/hakios-alioth 67d1495c and 7a090277.",
    "metal_zero_new": "The default since 2026-12-23; metal_zero_new=0 hands new textures and buffers out with whatever their memory holds, as before 2026-12-23. By default they read as zeros before their first write, as Apple's do (measured by metal2vulkan): a texture of -newTextureWithDescriptor: is cleared by the GPU when made (Gallium's clear_texture, or a map for compressed formats), a buffer of -newBufferWithLength: is zeroed by the processor. Not covered: memoryless textures, textures over IOSurfaces or over buffers, no-copy buffers and -newBufferWithBytes:. System Check 47 metal.fresh.contents passes with it on. Ported from xiongnemo/hakios-alioth 67d1495c and 7a090277.",
    "metal_stencil_clamp": "On by default since 2026-12-22; 0 masks again: a stencil reference above 255 is clamped to 255 as Apple's Metal does (259 tests and replaces as 255); =0 masks it to its low byte as before 2026-12-22 (259 became 3). System Check 47 metal.stencil.ref passes on the phone. Ported from xiongnemo/hakios-alioth 67d1495c.",
    "metal_stencil_twoface": "The default since 2026-12-23; metal_stencil_twoface=0 gives the back face a stencil state of its own only when the two faces' descriptors differ, as before 2026-12-23 -- and fd6 gives back faces their own reference only then, so one descriptor drawn with two references tests back faces against the front one. By default the back face's stencil state is enabled whenever the stencil test is, so back-facing triangles test against the draw's back reference (-setStencilFrontReferenceValue:backReferenceValue:), as turnip and the other Metal layers program both faces. System Check metal.stencil.ref and metal.apple.stencil.refs pass with it on. Ported from xiongnemo/hakios-alioth 67d1495c and 7a090277.",
    "metal_ds_blit": "On by default since 2026-12-23 (metal_ds_blit=0 drops the options again, as before): the blit encoder copies the depth and the stencil of depth/stencil textures to and from buffers, an aspect at a time, in Metal's layout -- the depth a 4-byte float per texel (2 bytes for Depth16Unorm), the stencil 1 byte per texel. For Depth32Float_Stencil8 the copy's option says which (MTLBlitOptionDepthFromDepthStencil 1, MTLBlitOptionStencilFromDepthStencil 2; a copy with neither is not made and the console says so once); Depth32Float, Depth16Unorm and Stencil8 have one aspect (a Stencil8 render target is a Depth32Float_Stencil8 underneath and its stencil is copied). Without it the options are dropped and these copies go through the texel read and write, which refuse a depth or stencil texture: nothing is written and the buffer keeps what it had (System Check 47 metal.apple.ds.copy and metal.apple.stencil.masks read back their 0xEE fill). A texture-to-texture copy of these formats was already the GPU's; with metal_gpu_t2t=0 it now copies each aspect through the processor instead of refusing the format. On the phone 2026-12-23 (System Check 49, night4): metal.apple.ds.copy passes with it and fails without (32 of 32 texels wrong); the graphics gate with it had no failure the base did not have. Ported from xiongnemo/hakios-alioth 7a090277 and 99eb5b7d.",
    "metal_half_f32": "1 or 2 (off): a speed switch; a shader's half arithmetic is done in 32 bits, so the converts between half and float vanish where values chain (tools/mesa/metal/air/air_finalize.c half_f32, HAKIOS_AIR_HALF_F32). Unity's shaders mix the two and each change of type is an instruction of its own here (cov): Yamanote Rush's YR/Toon fragment has 589 in 8,487. 1: from where a float was narrowed to half; 2: also from half texture reads and fragment inputs (read as 32 bits). A shader that reads, computes and writes only half stays as it was. Half is a lower bound of precision in Metal, so results may differ in the last bits. Written 2026-12-23 (the PC's ir3_compiler over the game's 67 modules, 2: 37,593 -> 36,297 instructions, YR/Toon 8,487 -> 8,199, e611c23b 1,538 -> 1,343); not run on the phone yet. Ported from xiongnemo/hakios-alioth 99eb5b7d.",
    "metal_gmem_ccu": "0 (default 1 since 2026-12-23): metal_gmem_ccu=0 lets freedreno's bins fill the whole GMEM again, as before 2026-12-23. By default a6xx bins end where the CCU's colour cache begins (tools/mesa/metal/fd6-gmem-ccu.patch, HAKIOS_FD_GMEM_CCU): a bin that filled the GMEM had its last 48 KB under that cache, which the 2D engine writes through when it resolves a format without an event blit (R11G11B10_FLOAT). Yamanote Rush's second 4x scene pass (886x1918, colour only) took 192x384 bins of exactly 1,179,648 bytes, and the last 16 rows of every bin came out as 16x4 blocks of other pixels: the strips of its first seconds, gone once its dynamic resolution reached 673x1458. Turnip keeps its bins below the cache the same way. On the phone (run 051445): Yamanote Rush with it, no strip in 7 shots over its first 17 s. Ported from xiongnemo/hakios-alioth 86e32651.",
    "metal_loop_cap": "N turns, 1 = 1024 (off): a diagnostic; every loop of a shader is left after N turns in all (one counter an invocation, so nested loops leave too; HAKIOS_AIR_LOOP_CAP, air_finalize.c). A capped pixel's picture is wrong, but the frame ends instead of hanging the GPU. Made for Yamanote Rush's hang: its reports (RBBM_STATUS 0xe59485 / 0xe594a5) have the shader processors busy and the texture unit, UCHE and memory idle -- a shader turning without touching memory -- and URP's Forward+ light loop, in both YR/Toon variants, ends only on a sane zbin header. A loop whose bound the compiler can prove below N keeps no check. Written 2026-12-23 (the PC's ir3_compiler: YR/Toon 8487 -> 8517 instructions, 2 checks); on the phone 2026-12-23 (run lcap2, Yamanote Rush at a station): the GPU hung anyway, at the same place in the command stream as without it -- the hang is not a shader loop that never ends. Ported from xiongnemo/hakios-alioth 083d8bf0.",
    "metal_zonly_sysmem": "1 (off): freedreno renders a Metal render pass that draws into a depth (or depth/stencil) attachment only -- no colour attachment, one sample -- of 1 Mpx or more in system memory instead of in tiles: a shadow map. Yamanote Rush's 4096x2048 shadow pass took 7.35 ms a frame in 33 tiles (each tile replays the draws that reach it, after a binning pass, and writes its depth out) and 2.3 ms where freedreno had put it in system memory itself (`metal_gpu_trace=1`, 2026-12-23). `tools/mesa/metal/fd-zonly-sysmem.patch` (HAKIOS_FDM_ZONLY_SYSMEM); a pass that must stay in tiles stays; `metal_fd_trace=1` logs which. Ported from xiongnemo/hakios-alioth b7e4851d.",
    "metal_skip_draws": "PREFIX[,PREFIX...] (off): pipeline label prefixes, at most 8; a space in a label written `_`. A test road: every draw whose render pipeline's label begins with one of them is left out, in any pass (a draw that carries its pass's clears is still drawn all the same: the clears would go with it). The first draw left out of each prefix is said once. Made for Yamanote Rush's GPU hang, which comes in the first command buffer that draws with `YR/CabGlass` (the cab's window, met when the camera enters the cab) and in no buffer without it: metal_skip_draws=YR/CabGlass says whether that pipeline's draw is what hangs. Ported from xiongnemo/hakios-alioth e921e4c3.",
    "metal_draw_mark": "1 (off): a diagnostic; after every draw the GPU writes a mark of it (freedreno's batch number and the draw's) to one word of the context's control buffer as the draw leaves the render backend (RB_DONE_TS; HAKIOS_FD_DRAW_MARK, tools/mesa/metal/fd6-draw-mark.patch), so the word stops at the last draw that finished. With `hkdrm_rd=NAME` the word is kept in the capture and read again in the late copy while the GPU is stuck: the draw after it is the one the GPU hung in. One event per draw, replayed in every bin. Written 2026-12-23 (patch applied to Mesa 25.0.7 with the whole series, fd6_draw.cc built on the PC); not run on the phone yet. Ported from xiongnemo/hakios-alioth 3f375a7b.",
    "metal_pred_max": "N NIR instructions (off): a divergent leaf `if` whose arm has more than N instructions is branched over instead of predicated (tools/mesa/metal/ir3-wide-if-branch.patch, HAKIOS_IR3_PRED_MAX, set in Metal processes only). ir3 predicates every such arm, so every wave issues it whatever its condition, where a branch skips it when no fiber of the wave takes it -- the usual case for a condition that changes only from mesh to mesh. Yamanote Rush's YR/Toon fragment shader ran 2,344 of its 8,487 slots that way for every pixel; with 16, 124 (its main path's shortest way 1,361 -> 1,051 slots). The same results either way. Written 2026-12-23 (the PC's ir3_compiler: YR/Toon 8487 -> 8344 instructions); not run on the phone yet. Ported from xiongnemo/hakios-alioth 2e0c4bed.",
    "metal_fs_dbl_max": "vec4, 2-1024 (off: Mesa's rule, the whole register file): a fragment shader runs 128 threads wide only when twice its register footprint fits in N vec4, else 64 wide (ir3's `HAKIOS_IR3_FS_DBL_MAX`, our patch `tools/mesa/metal/ir3-fs-dbl-max.patch`; the value is part of ir3's disk-cache key). Yamanote Rush's scene shader has a 32-vec4 footprint, so at 128 wide one wave needs the A650's whole register file (64); the game's GPU hang is fragment waves that never start. `48`: any fragment shader over 24 vec4 runs single width. `16` is upstream Mesa's own rule since 25.2 for shaders without much 16-bit math (\"Prioritize max waves over doubling threadsize for non-fp16 shaders\": 128 wide only at a footprint of 8 vec4 or less, measured faster on other Adrenos). A test road for that hang. Ported from xiongnemo/hakios-alioth 3d963420 and 43358eb0.",
    "metal_ir3_stats": "1 (off): a diagnostic; the shader compiler says every program it gives out -- compiled, or served from its disk cache -- on the console as an `ir3[NAME PID]:` line: stage, name, instruction and nop counts, full and half registers and the footprint in vec4 the thread-size rule uses, branch stack, the thread size it runs at (64 or 128 wide), waves, constlen (ir3's `HAKIOS_IR3_STATS`, our patch `tools/mesa/metal/ir3-stats-line.patch`). Which programs run 128 wide could only be read from an `hkdrm_rd` capture before. Nothing compiled changes. Ported from xiongnemo/hakios-alioth 43358eb0.",
    "metal_vs_end_nops": "1-256 (off): N nops just before every vertex shader's end (ir3's `HAKIOS_IR3_VS_END_NOPS`, our patch `tools/mesa/metal/ir3-vs-nops-noei.patch`; part of ir3's disk-cache key). Mesa issue 16389 quotes the Qualcomm driver's rule \"ensure that VS instruction count is at least 64 by inserting the appropriate # of nops\"; in Yamanote Rush's hung frame 13 draws have vertex shaders of 32 instructions or fewer. A test road for its GPU hang; 64 makes every vertex shader at least 64 long. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 05baf47f.",
    "metal_max_samples": "4 (all of 1, 2, 4): a test road; sample counts above N (1 or 2) are answered unsupported by -supportsTextureSampleCount:, so an application that picks the highest count the device says it supports -- Unity's MSAA setting -- asks for fewer. Only the answer changes; a texture of more samples asked without the question is still made. For Yamanote Rush's frame rate: its 4x scene pass (RG11B10F + D32S8, 36 bytes a pixel) fills the tiles 60 times at 886x1918 and costs about 50 ms of GPU time a frame; 2x is about 30 tile loads, 1x about 15. Ported from xiongnemo/hakios-alioth f9f13d8a.",
    "metal_draw_phases": "1 (off): a diagnostic of where one draw's processor time goes. Every 2 s while command buffers run (with or without metal_stats=1) a `stats: draw phases:` line gives the draws and, in microseconds a draw: the driver's own part before it calls the compiler library (the draw's arguments gathered), the call, and inside the library its phases -- a pipeline's first draw waiting for its shaders' compile, the draw's checks, the binding checks, the framebuffer, the fixed state (viewport, blend, depth/stencil, rasterizer, scissor, shaders), the vertex buffers, the stages' resources with their constant buffers, their shader buffers / images / sampler views / samplers, freedreno's `draw_vbo`, the clears and the rest -- and what the lock and the call itself add. For Yamanote Rush's frame rate: metal_stats=1 says 55-85 us a draw in the library, and 60 frames a second leave about 20 us. Sets HAKIOS_METAL_DRAW_PHASES=1 for the library; about 20 clock reads a draw while on. Ported from xiongnemo/hakios-alioth 5391edcb.",
    "metal_ubwc_clear": "1 (off): a new texture with UBWC compression has its compression flags cleared when it is made, not at its first GPU write. freedreno (25.0.7) already clears the flags of every new compressed texture before the first batch that writes it; a read before any write (sampling it, -getBytes:, a copy from it) decodes whatever flags the memory's earlier owner left. With this switch the driver writes the texture once when it is made -- its first texel set to zero by the GPU's 2D engine -- and freedreno clears the flags for that write. Only textures the GPU reports as compressed; never IOSurface imports. metal_zero_new (on by default) clears every new texture whole, flags too, so this matters with metal_zero_new=0. Ported from xiongnemo/hakios-alioth 7a090277.",
    "metal_tile_unresolve": "0 (default 1 since 2026-12-23): metal_tile_unresolve=0 brings back the old road, as before 2026-12-23. By default a multisample render pass resolved inside the GPU's tiles writes only the resolve texture; the pass's own multisample texture is not written, and Metal leaves those samples undefined after a resolve-only store (MultisampleResolve). Unity's URP on this device loads them in its next passes, as an immediate-mode GPU keeps them. By default such a texture remembers its resolve texture, and a later pass that loads it (and is not itself resolved in the tiles) first copies the resolve texture back into every sample (a 1-sample to N-sample blit on the GPU), then runs as before. Level 0 and slice 0 only; the console says it once (`metal_tile_unresolve=1: a WxH multisample texture loaded ...`). Yamanote Rush in rain: its opaque pass (4x RG11B10Float) is resolved in the tiles, then its sky pass and its rain pass load the samples, and the rain pass adds the wet-ground reflection. Without this the stale samples carried the previous frame's reflection, which added up frame after frame to inf/NaN: black blots with white glowing edges, and a white haze where the cab, the tracks and the platform should be. On alioth's phone (2026-12-23): Yamanote Rush in rain right with it (run 202104) and wrong without it; System Check metal.msaa.reload. Ported from xiongnemo/hakios-alioth cd5bf14a and 4002c771.",
    "metal_link_names": "The default since 2026-12-23; metal_link_names=0 brings back each stage's own numbering, as before 2026-12-23. By default a render pipeline's vertex outputs are linked to its fragment inputs by the name both stages give them (`[[user(...)]]`), as Metal links them (air_metal.c link_varyings_by_name). Without it each stage numbers its own varyings in the order it declares them, so a fragment stage that skips one of the vertex outputs, or reads them in another order, reads the wrong ones. Yamanote Rush: Unity's UI clipped by a RectMask2D (the vertex stage writes COLOR0, TEXCOORD0, TEXCOORD1, TEXCOORD2; the fragment stage reads COLOR0, TEXCOORD0, TEXCOORD2) took the world position for its clip mask and was drawn with alpha 0: the title screen's start button had no label, and the scrolling board and a panel were empty. With metal_link_names=0 the console says each pipeline whose stages disagree (`metal: varyings by name: ...`, the first four, then every power of two); System Check metal.varyings.names. On the phone (as metal_link_names=1): Yamanote Rush's Start Training label and hints came back. Ported from xiongnemo/hakios-alioth 9968b88c and 1f5cda55.",
    "metal_msaa_ubwc": "The default since 2026-12-23: every Metal multisample texture (colour and depth/stencil) is made without UBWC compression, still tiled; metal_msaa_ubwc=1 makes them compressed again, as before (HAKIOS_METAL_MSAA_UBWC=1, rwa_device.msaa_no_ubwc, PIPE_BIND_CONST_BW). In Yamanote Rush the 4x RG11B10Float scene target came out as noise wherever it went through memory, and right with freedreno's compression off (noubwc). Ported from xiongnemo/hakios-alioth b6a98b14 and 7e6666dd.",
    "metal_honest_caps": "On by default: 0 restores the earlier placeholder device capability answers; default answers NO for capabilities this driver does not implement and reports this process's own memory counts.",
    "metal_nocopy": "On by default: 0 turns off serving -newBufferWithBytesNoCopy: and textures over its buffers or -newTextureWithBytesNoCopy: pages as mirrors filled before and written back after GPU use.",
    "metal_quad_helpers": "On by default: 0 turns off helper invocations for fragment stages that take derivatives (air_finalize.c fs_takes_derivatives).",
    "metal_ubo_range": "On by default: 0 turns off copying a constant buffer no further than its shader reads.",
    "metal_vs_out32": "On by default: 0 leaves vertex stages' 16-bit outputs at 16 bits instead of storing them as 32 bits (air_finalize.c widen_vs_outputs16).",
    "exec_env": "Comma-separated NAME=VALUE pairs appended to every program's environment. The Munch kernel defaults to CA_FRAME_RATE_POLICY=2,CA_ACCEL_BACKING=0,CA_DISABLE_DETACHED=1; an exec_env on the line replaces the default whole. CA_DISABLE_DETACHED=1 keeps CoreAnimation from giving an app's full-screen CAMetalLayer a display layer of its own. Ported from xiongnemo/hakios-alioth 11a0db48.",
    "nfc": "0 disables NFC, 1 runs the NCI handshake, and 2 starts the reader. Default 0 on Munch.",
    "nfc_poll_v": "1 adds diagnostic NFC-V polling with nfc=2. Default 0.",
    "otg_fast_ms": "Sample USB host faults every 2–100 ms. Omit for the normal 250 ms interval.",
    "prox": "1 looks up SEE proximity and enables HID proximity if the service is available. Default 1 (munch defaults).",
    "sensor_dark": "1 samples orientation and light once per second while blanked. Default 0.",
    "surf_events": "1 enables MiniIOSurface shared events and listener delivery. Default 0.",
    "tap_to_wake": "0 seeds the switch off, 1 retains the iOS initial setting. By default Munch seeds the switch on if it has no saved value.",
    "touch_crc0": "1 accepts complete zero-CRC FT3658U frames. 2 also tries shifted or idle-tail frames. Default 0.",
    "touch_dark_stop": "1 pauses FT3658U reports while blanked and touch detection is disabled. Default 0.",
    "touch_dummy": "Override the number of SPI dummy bytes in FT3658U report reads. Default 3.",
    "touch_read_ctrl": "Override the FT3658U report read control byte. Default 0xA0. 0x80 reads without CRC.",
    "touch_skip_zero": "1 (off): replacement screens whose FocalTech part (runtime ID 0x5652, issue #18) gives zeros for an empty report slot where the stock part gives 0xff: such a slot read as finger 0 down at 0, 0 and held there, so a real touch became the second finger and needed two fingers to act. With this a slot at 0, 0 that is not a lift is left out, and a report of zeros from end to end is not believed (no finger put down, none lifted). Found, and fixed in the input path, by @songchiyu (xiongnemo/hakios-alioth issue #18); the same in the touch driver. The touch at the panel's very corner pixel is lost with it. Ported from xiongnemo/hakios-alioth 3123b084.",
    "touch_wake": "0 disables wake, 1 allows a tap, 2 requires two taps, and 3 follows the iOS setting. Default 3 on Munch.",
    "usb_hsphy": "1 reads USB HS PHY tuning. 2 also votes on its existing rail. Default 0.",
    "usb_idle_ms": "Poll USB every 5–200 ms while detached. Omit to keep the normal interval.",
    "usb_syslog": "Stream live kernel messages and report the Wi-Fi IPv4 address over paired USB (usb=3, default off).",
    "usb_live": "1 publishes USB volumes as separate Files locations. Build with LIVEFS=1. Default 0.",
    "usbmsc_quiet": "1 delays commands after attach and reduces health-check traffic. Default 0.",
    "wifi_leave_quiet": "1 suppresses link-down when a Wi-Fi leave finds no active link. Default 0.",
    "wifi_ps_dark": "1 enables station power saving while the panel is blanked. Default 0.",
}


def describe(name, files, texts):
    """The one-line meaning of an argument, when a file that reads it has a documentation line for it: a comment that starts
    with `name=value` (or just the name) and then, after two spaces or a colon or a dash, says what it does. "" if not."""
    if name in MUNCH_FEATURE_ARGS:
        return MUNCH_FEATURE_ARGS[name]
    pattern = re.compile(r"^(?:boot-?args?[:\s]+)?(?:the )?" + re.escape(name) + r"(?:=[^\s:]*)?(?:\s{2,}|\s*:\s+|\s+--?\s+)(?:[-:]\s*)?"
                         r"([A-Za-z(].{9,})$", re.I)
    for f in sorted(files):
        lines = texts.get(f, "").splitlines()
        for i, line in enumerate(lines):
            m = COMMENT_LINE.match(line)
            hit = pattern.match(m.group(1).strip()) if m else None
            if not hit:
                continue
            text = hit.group(1)
            if i + 1 < len(lines) and len(_clean(text)) < 90 and not _clean(text).endswith("."):
                nxt = COMMENT_LINE.match(lines[i + 1])
                if nxt and nxt.group(1).strip() and not re.match(r"^[a-z0-9_]+(=|\s{2,})", nxt.group(1).strip()):
                    text += " " + nxt.group(1)
            text = _sentence(text)
            if len(text) >= 15 and not UNFINISHED.search(text) and text.count("(") == text.count(")") and not re.match(r"(and|or|then|but)", text):
                return text
    return ""


def sym_name(arg):
    return re.sub(r"[^A-Z0-9]", "_", arg.upper())


def symbol_rows(found, texts, curated):
    """[(NAME, kind, arg, group, layers, files, description)] for every argument without a symbol of its own in the table of
    tools/hakios-config.py. kind is "arg": y (= 1), a number, or a quoted string; "hex" for an address."""
    rows = []
    for arg, d in sorted(found.items()):
        if arg in curated or given_by_tools(arg):
            continue
        files = sorted(d["kernel"] | d["loader"] | d["user"])
        kind = "hex" if HEX_NAME.search(arg) else "arg"
        rows.append((sym_name(arg), kind, arg, group_of(d["kernel"] | d["loader"] | d["user"]), layers(d), ",".join(files),
                     describe(arg, d["kernel"] | d["loader"] | d["user"], texts)))
    return rows


def tsv(rows):
    return "".join("\t".join(r) + "\n" for r in rows)


def layers(d):
    return "".join(letter for key, letter in (("kernel", "k"), ("loader", "l"), ("user", "u")) if d[key])


def lst(found):
    return "".join("%s\t%s\n" % (name, layers(d)) for name, d in sorted(found.items()))


def markdown(found, config):
    groups = collections.defaultdict(list)
    for name, d in found.items():
        groups[group_of(d["kernel"] | d["loader"] | d["user"])].append((name, d))
    lines = [
        "# Boot-arguments",
        "",
        "Made by `tools/boot-args.py --markdown`; CI fails if it is out of date with the source (`tools/boot-args.py --check`).",
        "",
        "Every argument that the kernel, the loader or user space of this port reads, and which file reads it. **%d arguments**: "
        "%d read by the kernel, %d by the loader, %d by user space (one is read in more than one place)." % (
            len(found), sum(1 for d in found.values() if d["kernel"]), sum(1 for d in found.values() if d["loader"]),
            sum(1 for d in found.values() if d["user"])),
        "",
        "This is a catalogue of what exists and who reads it, not a manual. What an argument means is in the head of the file "
        "that reads it. The stable switches have a symbol in the configuration (`tools/hakios-config.py help SYMBOL`, "
        "`docs/configs.md`); the rest are the knobs of bring-up (a driver's steps, pauses, traces, test modes) and can change "
        "with the driver. Any of them can be given in a configuration with `CONFIG_BOOTARGS=\"name=value ...\"`, which checks "
        "that each name is in this list. What the arguments of the two Metal paths do: "
        "[Metal on the Adreno](reference/metal.md#boot-arguments).",
        "",
        "Layers: **K** the kernel, **L** the loader, **U** user space (through `sysctl kern.bootargs`).",
        "",
        "## Munch feature options",
        "",
        "| Argument | Behavior |",
        "|---|---|",
    ]
    lines += ["| `%s` | %s |" % (name, desc) for name, desc in sorted(MUNCH_FEATURE_ARGS.items()) if name in found]
    lines.append("")
    for group in [g for g, _ in GROUPS if g in groups]:
        rows = sorted(groups[group])
        lines += ["## %s (%d)" % (group, len(rows)), ""]
        if group == "Compute DSP":
            lines += [
                "<!-- Ported from xiongnemo/hakios-alioth 3b48dc23 (docs/alioth/boot-args.md), MIT. -->",
                "The six checks cover TrustZone boot, SMP2P/GLINK and FastRPC, unsigned process creation, "
                "skel open and timed INFO calls, 128-byte HVX and VTCM, and mapped-buffer add and preview. "
                "The driver records each step with `cdsp:`, releases the process and shuts down the DSP.",
                "",
                "Use the phone’s matching `cdsp.mdt`, `cdsp.bNN` and `fastrpc_shell_unsigned_3` in the local "
                "`fw-cdsp/` cache. Image assembly stages them in `/fw/cdsp` with the project’s "
                "`libhakios_hvx_skel.so`. Set `CDSP=1` to include them in the small RAM image too. "
                "For `cdsp_uri=calc`, supply `libcalculator_skel.so` in that cache.",
                "",
                "On the upstream K40, the first three checks passed on December 10 (ready after 47 ms, CX corner 384, "
                "SMMU match register 8 and six INIT_CREATE inputs). With 4 KiB placement both skels failed to open. On December 13 size-aligned "
                "mappings let the HVX skel open and all 14 steps pass, including a 1 MiB add matching the CPU. "
                "These measurements are from the K40. Hardware verification on munch is pending.",
                "",
                "`cdsp_msgd` uses a 64 KiB ring polled every 20 ms. The driver prints at most 25 messages per second "
                "and 600 per run, up to 240 characters each.",
                "",
            ]
        lines += ["| Argument | Layer | Read by | Configuration | Set by |", "|---|---|---|---|---|"]
        for name, d in rows:
            files = sorted(d["kernel"] | d["loader"] | d["user"])
            lines.append("| `%s` | %s | %s | %s | %s |" % (
                name, "".join(x.upper() for x in layers(d)), ", ".join("`%s`" % f for f in files),
                "`%s`" % config[name] if name in config else "", SET_BY.get(name, "")))
        lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    what = ap.add_mutually_exclusive_group()
    what.add_argument("--markdown", action="store_true")
    what.add_argument("--lst", action="store_true")
    what.add_argument("--symbols", action="store_true")
    what.add_argument("--check", action="store_true")
    ap.add_argument("--root", default=ROOT)
    args = ap.parse_args()
    root = os.path.abspath(args.root)
    texts = {}
    found = scan(root, keep=texts)
    config = symbols(root)
    rows = symbol_rows(found, texts, set(config))
    for row in rows:
        config[row[2]] = "CONFIG_" + row[0]

    if args.markdown:
        sys.stdout.write(markdown(found, config))
    elif args.symbols:
        sys.stdout.write(tsv(rows))
    elif args.lst:
        sys.stdout.write(lst(found))
    elif args.check:
        bad = 0
        for rel, want in (("docs/boot-args.md", markdown(found, config)), ("configs/boot-args.lst", lst(found)),
                          ("configs/symbols.tsv", tsv(rows))):
            path = os.path.join(root, rel)
            have = open(path, encoding="utf-8", newline="").read().replace("\r\n", "\n") if os.path.isfile(path) else None
            if have != want:
                bad += 1
                print("boot-args: %s is %s: run  tools/boot-args.py --%s > %s" % (
                    rel, "missing" if have is None else "out of date with the source", "markdown" if rel.endswith(".md") else "symbols" if rel.endswith(".tsv") else "lst", rel))
        unknown = sorted(a for a in config if a not in found)
        for a in unknown:
            bad += 1
            print("boot-args: the configuration table names %s, which no driver reads" % a)
        if not bad:
            print("boot-args: %d arguments; docs/boot-args.md and configs/boot-args.lst are current; every configuration symbol "
                  "is an argument that is read" % len(found))
        sys.exit(1 if bad else 0)
    else:
        by = collections.defaultdict(list)
        for name, d in found.items():
            by[group_of(d["kernel"] | d["loader"] | d["user"])].append((name, d))
        for group in [g for g, _ in GROUPS if g in by]:
            print("%s (%d)" % (group, len(by[group])))
            for name, d in sorted(by[group]):
                print("  %-26s %-3s %s" % (name, layers(d).upper(), ", ".join(sorted(d["kernel"] | d["loader"] | d["user"]))))


if __name__ == "__main__":
    main()
