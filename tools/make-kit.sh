#!/bin/bash
# tools/make-kit.sh VERSION [SOURCE_REPO]: the munch kit (devices/munch/kit/README.md) as build/kit/munch-kit-VERSION.zip:
#   prebuilt/kernel-munch.bin   hakios-kernel, with the build machine's user name replaced (same length) in its strings
#   prebuilt/userland/          userland/obj's programs, libraries and the Metal plug-in (what build.sh installs)
#   prebuilt/userland-files/    what build.sh compiled for its options (telephony, logsave, Wi-Fi join ...), signed,
#                               at the paths build.sh puts them (userland/obj/kit-files); PREBUILT=1 takes them back
#   prebuilt/silicium/          devices/munch/prebuilt's Mu-Silicium UEFI, boot shim, device tree and ramdisk
#   source/                     SOURCE_REPO (a clone of the published repository, default: this tree) at its HEAD,
#                               by git archive: only committed files
#   assemble.sh/.bat, README.md devices/munch/kit's
# Nothing of Apple's, of the phone's or of this computer's goes in: the kit is checked for fw-* files, IPSW parts, the
# Wi-Fi files, AppleAccount_26A434 and the builder's names before it is zipped, and refused if any is there.
#   KIT_USER=name   the user name to scrub (default: $USER)
set -euo pipefail
cd "$(dirname "$0")/.."
VER=${1:?a version, e.g. 1.0}
SRC=$(realpath "${2:-.}")
WHO=${KIT_USER:-${USER:-$(id -un)}}
NAME=munch-kit-$VER
KIT_OUT_DIR=$(realpath -m "${KIT_OUT_DIR:-build/kit}")
die() { echo "make-kit: $*" >&2; exit 1; }
[[ "$VER" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || die "invalid kit version"
[ -s hakios-kernel ] && [ -f userland/obj/libhakios.gl.dylib ] && [ -f userland/obj/HakiosMetal ] ||
	die "build the kernel and the userland (GL=1) first"
for f in SILICIUM_UEFI.fd BootShim.bin device-tree.dtb; do [ -s devices/munch/prebuilt/$f ] || die "devices/munch/prebuilt/$f is missing"; done
commit=$(git -C "$SRC" rev-parse --verify HEAD) || die "source repository needs a commit"
mkdir -p "$KIT_OUT_DIR"
stage=$(mktemp -d "$KIT_OUT_DIR/.munch-kit.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
OUT=$stage/$NAME
mkdir -p "$OUT/prebuilt/userland" "$OUT/prebuilt/silicium" "$OUT/source"

# (2026-12-23) the dual boot's tail (devices/munch/dualboot: our code alone, the same bytes for every phone), so
# that assemble needs no llvm-objcopy for the untethered start; the package's dualboot.py builds the image with it
bash devices/munch/dualboot/build-tail.sh "$OUT/prebuilt/dualboot-tail.bin" > /dev/null ||
	die "the dual boot's tail did not build"

# the kernel, its build user's name replaced by "build" padded to the same length (paths of panic messages, the version)
python3 - hakios-kernel "$OUT/prebuilt/kernel-munch.bin" "$WHO" <<'EOF'
import sys
src, dst, who = sys.argv[1:]
d = open(src, 'rb').read()
w = who.encode()
r = (b'build' + b'_' * len(w))[:len(w)] if len(w) >= 5 else b'b' * len(w)
d = d.replace(b'/home/' + w + b'/', b'/work/' + r + b'/')
d = d.replace(w + b':xnu', r + b':xnu').replace(w + b'@', r + b'@')
open(dst, 'wb').write(d)
EOF
# the kernel's version as the loader passes it (hakios_kver): the drivers find the SoC in it (-sm8250-); a kit has no
# .config for tools/kernel-version.py to read, so it is kept beside the kernel
python3 tools/kernel-version.py | sed 's/-dirty$//' > "$OUT/prebuilt/kernel-munch.ver"
grep -q -- '-sm8250-' "$OUT/prebuilt/kernel-munch.ver" || die "the kernel version has no -sm8250-: $(cat "$OUT/prebuilt/kernel-munch.ver")"
# userland/obj: the programs and libraries (no objects, no leftovers)
for f in userland/obj/*; do
	case "$f" in *.o|*.a|*.h|*.new|*.d|*.tmp|*/system.manifest|*/system-*|*/kit-files.list) continue;; esac
	[ -f "$f" ] && cp "$f" "$OUT/prebuilt/userland/"
done
cp userland/hello "$OUT/prebuilt/userland/"
# the option programs; a release build has made them with the kit's options (telephony included)
for f in obj/kit-files/root/lib/libhakios.munch-commcenter.dylib obj/kit-files/obj/logsave obj/kit-files/obj/hk_wifijoin obj/kit-files/obj/gnss_feed obj/kit-files/obj/loc_enable; do
	[ -s "userland/$f" ] || die "userland/$f is missing: build userland with MUNCH_COMMCENTER=1 MUNCH_DATA=1 MUNCH_SMS=1 MUNCH_VOICE=1 WIFI_AUTOJOIN=1 WEATHER=1 GNSS=1"
done
mkdir -p "$OUT/prebuilt/userland-files" && cp -R userland/obj/kit-files/. "$OUT/prebuilt/userland-files/"
for f in "$OUT"/prebuilt/userland-files/obj/*; do       # already in prebuilt/userland (build.sh looks there too)
	if cmp -s "$f" "$OUT/prebuilt/userland/${f##*/}"; then rm -f "$f"; fi
done
# Build System Check 1.5 at the revision documented in the kit.
SC=${SYSTEMCHECK_APP:-apps/SystemCheck.app}
SCLIC=${SYSTEMCHECK_LICENSE:-}
if [[ -d "$SC" || -n "$SCLIC" || -n "${SYSTEMCHECK_APP:-}" ]]; then
    [[ -s "$SC/SystemCheck" && -s "$SCLIC" ]] ||
        die "supply SYSTEMCHECK_APP and SYSTEMCHECK_LICENSE from the same System Check build"
else
    rev=00cee9164ef9f350d7f23fd59067f9c147874ee6
    sc_src=$stage/system-check
    git init -q "$sc_src"
    git -C "$sc_src" fetch --quiet --depth 1 https://github.com/xiongnemo/ios-system-check.git "$rev"
    git -C "$sc_src" checkout -q --detach FETCH_HEAD
    source ./xnu-env.sh
    command -v "${LDID:-ldid}" >/dev/null || die "System Check needs ldid"
    SDK="$THEOS/sdks/iPhoneOS16.5.sdk" CC=xnu-clang OUT="$sc_src/build" bash "$sc_src/build.sh"
    SC=$sc_src/build/Payload/SystemCheck.app
    SCLIC=$sc_src/LICENSE
fi
# the host translator for the Metal seed (Mesa, MIT): assembly makes the seed from the user's own IPSW
SEED=xnu-deps/build/mesa-metal/build-seed/src/freedreno/ir3/air_metal_seed
[ -x "$SEED" ] || die "$SEED is missing: bash tools/mk-mesa-metal.sh --seed-tool"
mkdir -p "$OUT/prebuilt/tools" && cp "$SEED" "$OUT/prebuilt/tools/" && cp tools/mesa/metal/LICENSE.Mesa.rst "$OUT/prebuilt/tools/"
mkdir -p "$OUT/prebuilt/apps" && cp -R "$SC" "$OUT/prebuilt/apps/SystemCheck.app" && cp "$SCLIC" "$OUT/prebuilt/apps/SystemCheck.LICENSE"
cp devices/munch/prebuilt/{SILICIUM_UEFI.fd,BootShim.bin,device-tree.dtb} "$OUT/prebuilt/silicium/"
# Mu-Silicium's Android boot header uses this five-byte dummy ramdisk.
printf dummy > "$OUT/prebuilt/silicium/ramdisk"
if [[ -e devices/munch/prebuilt/ramdisk ]]; then
    cmp -s devices/munch/prebuilt/ramdisk "$OUT/prebuilt/silicium/ramdisk" || die "unexpected Silicium ramdisk"
fi
# this phone's own values, read before anything is blanked: the whole kit is searched for them below
ids=$(LC_ALL=C grep -a -o -E 'androidboot\.(serialno|cpuid)=[0-9A-Za-z]+' devices/munch/prebuilt/device-tree.dtb |
	cut -d= -f2 | grep -v -E '^0+$' || true)
[ -f fw-wifi/mac ] && ids="$ids
$(head -1 fw-wifi/mac | tr -d '\r ' | tr 'A-F' 'a-f')
$(head -1 fw-wifi/mac | tr -d '\r ' | tr 'a-f' 'A-F')"
# the device tree is dumped from a phone: the per-phone values in its Android bootargs are blanked in the kit's copy,
# each to as many zeros (the tree's layout stays as it is; neither Silicium nor XNU reads these bootargs)
python3 - "$OUT/prebuilt/silicium/device-tree.dtb" <<'PY'
import re, sys
path = sys.argv[1]
data = bytearray(open(path, 'rb').read())
for key in (b'androidboot.serialno=', b'androidboot.cpuid='):
    for m in re.finditer(re.escape(key) + rb'([0-9A-Za-z]+)', bytes(data)):
        data[m.start(1):m.end(1)] = b'0' * (m.end(1) - m.start(1))
open(path, 'wb').write(data)
PY
git -C "$SRC" archive "$commit" | tar -C "$OUT/source" -xf -
# from the archive: .gitattributes gives the batch file its CRLF there
cp "$OUT"/source/devices/munch/kit/{assemble.sh,assemble.bat,README.md} "$OUT/"
chmod +x "$OUT/assemble.sh"
{
	echo "munch kit $VER, built $(date -u '+%Y-%m-%d %H:%M UTC')"
    echo "source: $commit"
    echo "dualboot-tail.bin: devices/munch/dualboot (the untethered start's tail)"
} > "$OUT/prebuilt/BUILD"
# (and checked: nothing of a phone's left in it)
for dtb in "$OUT/prebuilt/silicium/device-tree.dtb" "$OUT/source/devices/munch/prebuilt/device-tree.dtb"; do
    [[ -s "$dtb" ]] || die "missing device tree in the kit"
    if LC_ALL=C grep -aoE 'androidboot\.(serialno|cpuid)=[0-9A-Za-z]+' "$dtb" | grep -vE '=0+$' > /dev/null; then
        die "refused: a kit device tree contains a phone identifier"
    fi
done
(cd "$OUT" && find prebuilt -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > prebuilt/SHA256SUMS)

# what must not be there
bad=$(cd "$OUT" && find . \( -path '*/fw-*' -o -name '*.ipsw' -o -name '*.im4p' -o -name 'identity.h' -o -name 'network' \
	-o \( -name '*.apfs' \( ! -path './source/userland/rc.jobs.apfs' -o -size +64k \) \) -o -name 'mac' -o -name 'run-payload.bin' -o -name 'xnu-usb.img' -o -name 'efs*' \
	-o -iname '*mdm1m9kefs*' -o -name '*.mbn' -o -name '*.bbfw' -o -name 'Mav17*' -o -name 'munch-voice-*.bin' \
    -o -name 'dyld_shared_cache_arm*' -o -name 'usb-udid' -o -name '*.dmg' -o -name '*.mdt' -o -name '*.tlv' -o -name '*.img' \
    -o -name 'AppleAccount_26A434' \) -print -quit)
[ -z "$bad" ] || die "refused: a forbidden file is in the kit"
# no sapd or its SAP assets: those are built locally at assembly time and never go in the public kit
bad_sap=$(cd "$OUT" && find . \( -name 'sapd-ios' -o -name 'CoreFP' -o -name 'CoreFP.icxs' \
	-o -name 'CommerceKit' -o -name 'CommerceCore' -o -path '*/apple-assets-v2' -o -path '*/apple-assets-v2/*' \) -print -quit)
[ -z "$bad_sap" ] || die "refused: a sapd or SAP file is in the kit"
# grep -q stops at the first match. A read error also refuses the kit.
check_absent() {
    local status=0
    LC_ALL=C grep "$@" || status=$?
    [[ $status == 1 ]] || die "refused: private data found or unreadable kit input"
}
check_absent -rIqiF -e "/home/$WHO" -e "$WHO@" "$OUT"
check_absent -raqF -e "/home/$WHO/" -e "$WHO:xnu" -e "$WHO@" "$OUT"
# nor any of the phone's modem EFS (fw-modem/efs-dump, fw-efs): no file of the kit holds one of its 4 KiB blocks
for efs in fw-modem/efs-dump/efs*.bin fw-efs/efs*.bin; do
	[ -s "$efs" ] || continue
	python3 tools/kit-efs-check.py "$efs" "$OUT" || die "refused: the kit holds a block of $efs"
done
# not a copy taken on trust: every file of the kit, read through, holds none of this phone's values
for v in $ids; do
	[ ${#v} -ge 6 ] || continue
    check_absent -raqF -f - "$OUT" <<< "$v"
done
(cd "$stage" && zip -qry "$NAME.zip" "$NAME")
mv -fT "$stage/$NAME.zip" "$KIT_OUT_DIR/$NAME.zip"
echo "make-kit: $KIT_OUT_DIR/$NAME.zip"
