# iOS 16 on the POCO F4 / Redmi K40S (`munch`)

English · [中文](README.zh.md) · [Українська](README.uk.md)

> **Issues and fixes are welcome.** Found a bug, have a question, or know how something should be fixed? Please
> open an [issue](https://github.com/Akhdaa/hakios-munch/issues). Include your phone model, RAM, region,
> Android/firmware version, and your `reserved-memory` list when reporting boot or hardware issues — leave out
> serial numbers, IMEIs, Wi-Fi names/passwords, `identity.json`, and Bluetooth/MAC addresses.

The stock iOS 16.5 (`20F66`) user space on the **Xiaomi POCO F4 / Redmi K40S** (`munch`, Qualcomm Snapdragon 870 /
**SM8250-AC**, Adreno 650, UFS), running on Apple's open-source Darwin kernel (XNU `xnu-8796.121.2`) with our own
boot loader and drivers.

**By default nothing is flashed (a RAM boot).** The loader goes into RAM through `fastboot boot` from a computer,
iOS runs from RAM for one session, and a reboot brings the phone back to Android with its data untouched; the kit's
`start.bat` starts iOS this way. The system image and optional persistent iOS data (`HFS+`) can also be stored as
Android DSU images (files Android keeps in its own `/data/gsi/dsu` storage, with no repartitioning).

**Optionally, without a computer (experimental, untested on POCO F4):** an untethered `boot_a` dual-boot port from
`hakios-alioth` is included behind `LOADER_BOOTPART=1` ([docs/munch/dualboot.md](docs/munch/dualboot.md)). It has **not** been
tested on POCO F4 hardware yet; the default boot remains strictly RAM-only.

iOS sees the phone as an iPhone X (`iPhone10,3`). **Latest release:
[munch kit 1.6](https://github.com/Akhdaa/hakios-munch/releases/tag/kit-v1.6)**.

## What works

"Works" means seen working on the phone in a RAM or DSU run, not only built. Part-by-part details and measurements:
[docs/munch/status.md](docs/munch/status.md) and [devices/munch/README.md](devices/munch/README.md). Device docs: [docs/munch/](docs/munch/README.md). Every boot argument: [docs/boot-args.md](docs/boot-args.md).

| Area | State | Details |
|---|---|---|
| Boot | works | `fastboot boot`, then the system image uploaded to RAM (about 100 s), or loaded in seconds from Android DSU (`start.bat` Menu 2) |
| Display | works | 120 Hz by default in the kit (`PANEL_HZ=60` for 60 Hz); brightness, Auto-Brightness and Night Shift. The slider does not follow Auto-Brightness, as on `hakios-alioth` |
| Accessibility | works | AssistiveTouch, Control Center, Bold Text, Night Shift, Auto-Brightness and Tap to Wake (on by default; Settings > Accessibility > Touch) |
| Input | works | 10-finger touch screen (`touch_skip_zero=1` on by default for FocalTech replacement-screen zero reports; `touch_skip_zero=0` turns it off), power and volume buttons |
| CPU | works | `cpus=7` default (`#cpus=8` optional preset in `settings.txt`); clocks follow the load (`cpufreq_hwtop=1` optional) |
| GPU | works | Adreno 650 through Mesa (freedreno): OpenGL ES 1/2/3, GLKit, SceneKit, SpriteKit, Core Image. System Check's GPU tab: 83 of 83 pass. `gpu_umem=1` (on by default) puts large client buffers in task memory with 3.5 GB GPU VA space (`SPACE_TABLES=1800`), plus `fb_applayer=0` GPU blending and opt-in `gpu_ledger` / reclaim |
| Metal | works | in installed apps (`metal=1`), with `metal_fd_sync_prog=1`, `metal_split_zs=1` (separate depth/stencil attachments), AIR 1.8 bitcode, `HakiosMetalCA` IOSurface sync, `vm_map` COW guard, and `vtfix`. System Check's Metal tab passes with `metal_plugin=1` in `settings.txt`. The desktop stays on OpenGL ES (`fb_compose=1` optional) |
| Wi-Fi | works | QCA6390; joins a configured network at boot (`wifi_file=1`) or from Settings > Wi-Fi; `wifi_rssi_bounds=1`, `munch_wifi_autojoin=1`, `wifi_mimo=1`, and `wifi_ht_ampdu=3` configurable in `settings.txt` |
| Bluetooth | works | earbuds and speakers pair and play sound (kit takes iOS's audio plug-in from your IPSW). `bt_hid=1` forwards Bluetooth keyboards and mice via `libhakios.bthid.dylib` (turn on AssistiveTouch for the pointer). BD_ADDR validation falls back to a serial hash without reading `/mnt/vendor/persist`. Other devices see the phone as "iPhone" |
| Sound, microphone | works | both speakers (`amp_lead_ms=40` optional in `settings.txt` for TFA9874 wake); Voice Memos records |
| Camera | works | wide and front in Camera.app; ultra-wide is not started. Magnifier opens (`cam_noprimary=1`, `cam_bigout=1` on by default; live picture still in progress) |
| Flashlight | works | from Control Center, with its levels |
| IR blaster | works | `/dev/hakios-ir` (`ir=2` on by default; `ir=0` turns it off), `irtool`, and System Check 1.11 IR tab |
| Haptics | works | Awinic AW86927 (`haptic_cap` software gain cap; `alioth`'s AW8697 `haptic_bst_vo` is not used on POCO F4) |
| Sensors | works | SLPI ambient light, accelerometer/gyroscope (200 Hz), compass, and rotation vector (50 Hz); proximity (`prox=1`) starts its service but finds no sensor in SEE yet |
| Battery | works | level and charging (`munch_charge=1`); optional low-battery shutdown protection (`lowbatt=1`); slow from a computer's port |
| Cellular | partial | X55, one SIM, with iOS's own CommCenter on both RAM boot and DSU keep-data (`dsu_data=1`): LTE icon, signal bars, Settings > Cellular, and mobile data (`munch_cc_kernel_data=1`). Calls and SMS do not work yet. Dual SIM (`munch_dsds=1`) is off by default and untested with this data path. Cold start is recommended |
| Location, Weather | works | X55 GPS feeds Location Services (Maps, compass) on both RAM boot and DSU keep-data (90 s first-boot HFS+ init wait); Weather uses Open-Meteo |
| NFC | partial | NXP SN100 answers and the reader comes up (`nfc=2`); Core NFC reader sessions (`corenfc`); reading real cards not yet verified on this phone |
| Passcode | works | set, change and unlock with a passcode (`MUNCH_PASSCODE=1` image), with persistent `keybag_load`, `no-effaceable-storage` alignment, and lockscreen guard on keep-data boots |
| Auto-Lock | works | follows the Settings timeout; no dimming before the lock |
| Thermal | partial | prime core and GPU slow down when hot; the 105 °C stop is not yet seen |
| Apps, Sileo, Files | works | Offline bundled IPAs (`System Check 1.11`, `Map 2.0`, `LocalSend 1.19.0`), Wi-Fi push (`apps-push.ps1`), `sysapps_rescan=1` on by default (`sysapps_rescan=0` off), Sileo (`JB=1`) with `/var/jb/prep.sh` boot prep (`rc.jb`), `Files -> On My iPhone` on `ramfs`, and Clock alarms (`mobiletimerd`) |
| DSU | works | optional Android DSU system image (`start.bat` Menu 2 auto-enables keep-data on `userdata_gsi` HFS+ when installed with a data area, `CONFIG_HAKIOS_UFS=y` on by default); supports nested `/data/gsi/dsu/dsu` and flat `/data/gsi/dsu` layouts, `libfiemap` split images, cached fastboot cold boot (`dsu-binding.json`), `ANDROID_SERIAL` isolation, `xnuloader` reuse, and console log capture (`logsave`). Requires Magisk/KernelSU root and Android `/data` on `device-mapper`. Tested on POCO F4 by [@SunuWijaya](https://github.com/SunuWijaya) |
| Untethered dual boot | untested | experimental `boot_a` dual-boot port from `hakios-alioth` ([docs/munch/dualboot.md](docs/munch/dualboot.md), `LOADER_BOOTPART=1`); **not tested on POCO F4 hardware** |
| Data across reboots | optional | default RAM boot (Menu 1) keeps everything in RAM; DSU keep-data (Menu 2, `userdata_gsi` HFS+) preserves `/private/var` across reboots without repartitioning |

Companion apps bundled or supported by the kit: [System Check](https://github.com/xiongnemo/ios-system-check),
[Map](https://github.com/xiongnemo/ios-map), and [LocalSend](https://github.com/localsend/localsend) (built by
[ios-alioth-devtools](https://github.com/xiongnemo/ios-alioth-devtools)).

## Metal

iOS's own Metal framework stays; what sits underneath is this port's:

- **The device.** Installed apps get an `MTLDevice` from `/redwood/lib/libhakios.metal.dylib`: command buffers, render
  and compute encoders, buffers, textures, IOSurfaces and drawables. With `metal_plugin=1` Apple's own discovery finds
  the same driver.
- **The shaders.** Metal AIR bitcode is translated into Mesa NIR (`tools/mesa/metal/air`) and compiled for Adreno 650
  by Mesa's `ir3` compiler, with results cached on disk.
- **The GPU work.** Encoders replay into Mesa 25.0.7's Gallium `freedreno` driver (`/redwood/lib/libhakios.air.dylib`),
  drawing in tiles in GMEM and submitting through the kernel's GPU driver.

Key Metal/GPU updates ported from `hakios-alioth` and `hakios-thyme`:

- **`metal_fd_sync_prog=1` (on by default):** waits for GPU idle before draws whose program changes, fixing the A650
  vertex/fragment overlap hang (`metal_fd_sync_prog=0` turns it off).
- **`gpu_hang_forgive=1` (on by default):** resets a hung GPU after about 2 s and lets the app continue drawing.
- **`gpu_umem=1` (on by default):** allocates large GPU buffers (`>= 1 MB`, or `gpu_umem=K` KB) in the app's own task
  memory instead of the kernel's data range, and raises per-client GPU VA space to 3.5 GB (`SPACE_TABLES=1800`).
- **`metal_split_zs=1` (on by default):** supports separate depth and stencil render-pass attachments (`metal_split_zs=0`
  turns it off), alongside AIR 1.8 bitcode records and optional sample `min_lod`.
- **IOSurface sync, layer blending & memory guards:** `HakiosMetalCA` IOSurface synchronization, `fb_applayer=0` GPU
  layer blending, opt-in `gpu_ledger` memory accounting/reclaim, `vm_map` copy-on-write guard, and `vtfix`.

All `metal_*` switches are documented in [docs/boot-args.md](docs/boot-args.md).

## Not yet

- **Compositor on Metal:** the home screen stays on OpenGL ES by default (`fb_compose=1` is available as an option in
  `settings.txt`).
- **Deep sleep:** idle cores wait, with no system suspend yet. `sleep_census=1` logs what keeps the phone awake.
- **USB to a computer as an iPhone:** the paired-USB image (`USB_IPHONE=mux`) froze the phone within minutes; kits are
  built without it.
- **Compute DSP:** `cdsp=1` (off by default); `assemble.sh` includes optional `CDSP=1` support and
  `devices/munch/kit/extract-cdsp.sh` pulls `cdsp.*` and `fastrpc_shell_unsigned_3` read-only from Android, but cDSP
  execution is not yet verified on the phone.
- **Cellular calls, SMS and dual SIM:** mobile data works on one SIM (RAM and DSU keep-data); calls, SMS and
  `munch_dsds=1` are not working or untested yet.
- **Untethered dual boot from `boot_a`:** ported and build-checked, but **not tested on POCO F4 hardware**
  ([docs/munch/dualboot.md](docs/munch/dualboot.md)).
- **AirDrop: not supported.** The QCA6390 firmware has no monitor mode, so Apple's AWDL protocol cannot be built on it.
  Use [LocalSend](https://github.com/localsend/localsend) over Wi-Fi instead.
- **Face ID, Secure Enclave & Apple services:** no Secure Enclave or Face ID hardware support. Experimental opt-in
  Apple ID / App Store userland hooks (`APPLEID=1`, [tools/appleid/README.md](tools/appleid/README.md)) run locally
  with a private per-device `identity.json` (`munch_anisetted`, `munch_nacd`) for testing with a secondary account and
  are not guaranteed across all Apple services; no Apple keys, certificates, or credentials are in this repository.
- **Known visual glitches:** the lock-screen music panel flickers (MediaRemoteUI restarts); a tear line can show
  during fast motion; background work can warm the small cores after the screen locks.

Early reset note: builds before commit `23eb6c1` could reset to Android 6–12 s after kernel start in some boots
(SMMU match registers released by the camera driver). That fix passed 21 consecutive 5-minute boots.

## The phone it is developed on

This port is developed and tested on one phone, and parts of it are still fitted to that phone rather than read from
yours:

| | |
|---|---|
| Model | POCO F4, `22021211RG` (Global), `hwc=GLOBAL` |
| Memory, storage | 8 GB RAM, 256 GB UFS |
| Android on it | HyperOS 4, the Ki project's port (ID) by `@lukzy_kyy` (not Xiaomi's own build for munch) |
| Android kernel reference | [`dumpcode404/xiaomi_sm8250_kernel_e404_fork`](https://github.com/dumpcode404/xiaomi_sm8250_kernel_e404_fork) |
| Modem firmware | `2.5.1.c1-14.1-0324_0657_6488b87c` (Android's baseband version) |
| `reserved-memory` | as in [`prebuilt/device-tree.dtb`](devices/munch/prebuilt/device-tree.dtb): `removed_region@80b00000` (0x5300000 long), then `pil_gpu_region@8681a000`, `pil_slpi_region@88c00000`, `pil_adsp_region@8bb00000`, `cont_splash_region@9c000000` among the others |

What is fitted to this phone so far:

- The device tree handed to the kernel is this phone's (`devices/munch/prebuilt/device-tree.dtb`), with serial number
  and chip ID zeroed, paired with `prebuilt/SILICIUM_UEFI.fd` and `prebuilt/BootShim.bin`.
- Three drivers load firmware at addresses from this phone's `reserved-memory`: `pil_gpu_region` (`0x8681a000`),
  `pil_slpi_region` (`0x88c00000`), and `pil_adsp_region` (`0x8bb00000`). If your firmware places these elsewhere,
  compare yours with `adb shell ls /proc/device-tree/reserved-memory/` (no root needed).
- The display framebuffer sits at `0x9c000000` (`cont_splash_region`; 1080 × 2400, 4320 bytes/row).

## Getting a package you can boot

[Releases](https://github.com/Akhdaa/hakios-munch/releases) has the **munch kit**: prebuilt kernel, userland,
and Mu-Silicium UEFI (one half). The other half is built on your computer from Apple's iOS 16.5 IPSW (6.2 GB) and your
own phone's firmware (root, read only).

### What you need

Linux or Windows with WSL, about 20 GB of free space, an Internet connection, and a rooted POCO F4 with an unlocked
bootloader and USB debugging enabled. Full details: [devices/munch/kit/README.md](devices/munch/kit/README.md#what-you-need).

1. Unzip the kit, connect the phone in Android with USB debugging on, and run `assemble.bat` (Windows with WSL) or
   `bash assemble.sh` (Linux). Shared caches (`~/ipsw`, `~/fw-munch-dontshare`, `~/hakios-cache`) are reused
   automatically across assemblies. Already have the iOS 16.5 IPSW? Drop it on `assemble.bat` or drag it in when asked.
2. Run `start.bat` in the `ios-munch` folder it creates:
   - **Menu 1:** boot strictly in RAM (nothing written to storage).
   - **Menu 2:** boot from Android DSU (auto-enables keep-data when installed with a data area; supports fastboot cold
     boot once `dsu-binding.json` is cached).
   - **Menus 3–6:** DSU status, install, update (run once from Android after rebuilding a newer kit), and remove.
   - **Menus 7–9:** fetch console logs (`logsave_rotate=4` default), edit `settings.txt`, or reset local `identity.json`.
3. To return to Android, hold the side button for two seconds, slide to power off, and start the phone again.

| Folder | What it is |
|---|---|
| `ios-munch/` | Boot package: `start.bat` boots iOS, `get-log.bat` fetches logs, `settings.txt` adds boot options (remove `#` on optional lines to enable them). Holds Apple's files, your phone's firmware, your Wi-Fi password, and private local `identity.json` / `dsu-binding.json`. |
| `munch-backups/` | Optional read-only partition backups as `.img` files (created only if you ask). Can hold your IMEI, addresses, and calibration. |

Keep both folders private.

### From the repository, without a release

1. **Download a dev build.** Sign in to GitHub, open a successful
   [dev run](https://github.com/Akhdaa/hakios-munch/actions/workflows/dev.yml), and download the `munch-dev`
   artifact (`munch-kit-dev-<commit>.zip`, kept for 14 days). Unpack and run `assemble` as above.
2. **Build a kit on your computer.** Install the build packages, `ldid`, 7-Zip with APFS support, and Theos with
   `iPhoneOS16.5.sdk` (see [.github/workflows/dev.yml](.github/workflows/dev.yml)), then run
   `METAL=1 bash devices/munch/kit/build-kit.sh ../kit-out`.
3. **Build each part by hand.** Follow [devices/munch/README.md](devices/munch/README.md#what-you-need).

## What is here

| Path | What |
|---|---|
| `devices/munch/` | Device drivers (display, touch, camera, torch, modem, Wi-Fi, audio, Bluetooth), configuration, UEFI platform sources, host tests, firmware/kit scripts, and experimental dualboot |
| `hakios-metal/` | Metal driver for Adreno through the kernel's GPU driver, with host tests |
| `userland/src/HakiosMetalCA.m` | CoreAnimation plug-in for Metal desktop rendering |
| `drivers/`, `xnuloader/`, `xnu/`, `userland/`, `tools/` | HakiOS common tree with the changes this port needs |

## Not in this repository

- No file of iOS (user space is assembled from your own copy of the iOS 16.5 IPSW).
- No firmware of Qualcomm's or Xiaomi's (pulled read-only from your own phone by `pull-firmware.sh` / `extract-cdsp.sh`).
- No serial numbers, MAC addresses, IMEIs, or sensor/modem calibration (`device-tree.dtb` has serial/chip ID zeroed).
- No keys, no activation data, no credentials, no private `identity.json`, and no DRM circumvention.
- No writes to the phone's storage in the default RAM boot.

Experimental and not tested outside the default RAM/DSU boot: [tools/storage-boot](tools/storage-boot/README.md) (a file on
`/data`), [tools/ufs-boot](tools/ufs-boot/README.md) (a `darwin` partition), and untethered `boot_a` dual boot
([docs/munch/dualboot.md](docs/munch/dualboot.md)).

## Building and running

```sh
make munch_defconfig DEVICE=munch
make kernel JOBS=12
(cd userland && GL=1 REST=1 ./build.sh)
./xl ramdisk userland/system.apfs      # once per loader session
XL_SECS=1800 ./xl run
```

Full boot-argument reference: [docs/boot-args.md](docs/boot-args.md). General HakiOS guides: [docs/](docs/index.md).
From Windows without WSL, `tools/mk-winboot.sh` creates a folder with `boot-ios.bat`.

## Documentation

Documentation of the port: [Telegram](https://t.me/dumpprojectpocof4).

## Credits

[HakiOS](https://github.com/oosexgang/hakios-xnu-kernel) and its team (kernel port, loader, common drivers, user space
and `hakios-metal`), [xiongnemo/hakios-alioth](https://github.com/xiongnemo/hakios-alioth) (Redmi K40 / POCO F3 port),
[SunuWijaya/hakios-xiaomi-munch](https://github.com/SunuWijaya/hakios-xiaomi-munch) (DSU keep-data cellular/location/cDSP
and Apple ID async signing fixes), [printlndarling/hakios-thyme](https://github.com/printlndarling/hakios-thyme) (Metal
IOSurface sync, `vm_map`, `vtfix`, and matched panel rates), [dekefake/hackios-op8pro](https://github.com/dekefake/hackios-op8pro)
(OnePlus 8 Pro port: X55, MHI and Sahara),
[dumpcode404/xiaomi_sm8250_kernel_e404_fork](https://github.com/dumpcode404/xiaomi_sm8250_kernel_e404_fork) (POCO F4
Android kernel reference), [Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium) (UEFI), Mesa (`freedreno`,
`ir3`), Apple's open-source releases (`xnu` and friends), and Qualcomm's/Xiaomi's published Linux kernel sources.

## Licenses

The XNU patch and files derived from it are under the Apple Public Source License 2.0 ([LICENSE.APSL](LICENSE.APSL));
the rest is under MIT ([LICENSE](LICENSE)), as file headers state. Third parties: [NOTICE](NOTICE),
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md), [COMPLIANCE.md](COMPLIANCE.md). What is and is not distributed:
[LEGAL.md](LEGAL.md). None of this is legal advice.

This is an independent research project, **not affiliated with or endorsed by Apple Inc. or Xiaomi**; "Darwin",
"iPhone", "XNU", "Apple" and "POCO" are named only to describe what the code works with. If you believe a file here
infringes anyone's rights, open an issue and it will be removed.
