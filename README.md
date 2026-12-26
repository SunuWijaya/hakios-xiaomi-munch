# HakiOS for the POCO F4 (`munch`)

HakiOS on the **Xiaomi POCO F4** (`munch`, also sold as the Redmi K40S): Qualcomm Snapdragon 870 (**SM8250-AC**),
Adreno 650, UFS. Apple's open-source Darwin kernel (XNU, xnu-8796.121.2) with an iOS 16.5 user space, built on
[HakiOS](https://github.com/oosexgang/hakios-xnu-kernel).

**By default nothing is flashed (a RAM boot).** The loader goes into RAM through `fastboot boot` from a computer, iOS
runs from RAM for one session, and a reboot brings the phone back to its own Android with its data untouched; the
kit's `start.bat` starts iOS this way. The system image can also be kept on the phone itself, as an Android DSU image
-- a file Android keeps in its own storage, with no repartitioning.

**Optionally, without a computer** (untethered: ported from alioth, where it was tried on 2026-12-23, not yet tried
on the POCO F4): with the system image as an Android DSU image, Android's own boot image in `boot_a` gets a small
tail, the UEFI, the loader and the iOS bundle added ([dual boot](docs/munch-dualboot.md)). Every start is still
Android, and alioth's [iOS Boot](https://github.com/xiongnemo/alioth-boot-switch) app restarts the phone into iOS
once; iOS still runs from RAM. `boot_a` is the one partition written, once, when the app installs it; the app (or
`fastboot flash boot_a` of the backup) writes the original back.

iOS sees the phone as an iPhone X (`iPhone10,3`). This is a research bench with known defects, not a daily system.

**Latest release: [munch kit 1.4.1](https://github.com/Akhdaa/hakios-xiaomi-munch/releases/tag/kit-v1.4.1)**.
How to use it: [The kit](#the-kit-the-easy-way).

`main` holds the port: HakiOS's tree with the device under `devices/munch/` and the changes the port needed in the
common tree.

## The kit (the easy way)

[Releases](https://github.com/Akhdaa/hakios-xiaomi-munch/releases) has the **munch kit**, the prebuilt kernel, our userland and a
Mu-Silicium build, half of a bootable package. The other half is made on your computer, from the iOS 16.5 IPSW (from
Apple's servers, 6.2 GB) and your own phone's firmware (root, read only).

1. Unzip the kit, connect the phone in Android with USB debugging on, and run `assemble.bat` (Windows with WSL) or
   `bash assemble.sh` (Linux). It first asks about a partition backup, sensors, cellular, System Check, Sileo and
   Wi-Fi. Already have the iOS 16.5 IPSW? Drop it on `assemble.bat`, or drag it into the window when asked.
2. Run `start.bat` in the `ios-munch` folder it makes. With Sileo in the package it asks at each boot whether to
   use it.
3. To go back to Android, slide to power off (hold the side button for two seconds) and start the phone again.

| Folder | What it is |
|---|---|
| `ios-munch/` | The package: `start.bat` boots iOS, `get-log.bat` saves the log, `settings.txt` adds boot options (its last lines list optional ones: remove the `#` to turn one on). It holds Apple's files, your phone's firmware and your Wi-Fi password. |
| `munch-backups/` | The backup of your phone's partitions as `.img` files, made only if you ask for it. They are read from the phone and never written back by the kit. They can hold your IMEI, addresses and calibration. |

Keep both to yourself. Details: [devices/munch/kit/README.md](devices/munch/kit/README.md).

Experimental and not tested, outside the default RAM boot: booting the system from storage instead of RAM,
[tools/storage-boot](tools/storage-boot/README.md) (a file on `/data`), [tools/ufs-boot](tools/ufs-boot/README.md)
(HakiOS's base design, a `darwin` partition), and untethered `boot_a` dual boot
([docs/munch-dualboot.md](docs/munch-dualboot.md), `LOADER_BOOTPART=1`, untested on POCO F4).

### What you need

Kit assembly needs Linux or Windows with WSL, about 20 GB of free space, and a rooted POCO F4 with an unlocked bootloader.
The [kit guide](devices/munch/kit/README.md#what-you-need) lists the requirements and assembly steps.

### From the repository, without a release

1. **Download a dev build.** Sign in to GitHub, open the successful [dev run](https://github.com/Akhdaa/hakios-xiaomi-munch/actions/workflows/dev.yml)
   for the commit you want, and download the artifact `munch-dev`. It holds `munch-kit-dev-<commit>.zip`, with the
   seven-character commit ID in its name. Unpack both zips and follow the kit instructions above. Artifacts last 14 days.
2. **Build a kit on your computer.** In a clean checkout on Linux or WSL, install the Linux build packages, ldid, 7-Zip
   with APFS support, and Theos with its Linux toolchain and iPhoneOS16.5.sdk. The [dev workflow](.github/workflows/dev.yml)
   has the setup commands. Run `METAL=1 bash devices/munch/kit/build-kit.sh ../kit-out`. The script fetches the public
   build inputs and leaves `munch-kit-<version>.zip` in `../kit-out/`. A phone is needed only at assembly time.
3. **Build each part by hand.** Follow the kernel, loader and userland steps in the [munch build guide](devices/munch/README.md#what-you-need).

## What works

"Works" means seen working on the phone in a RAM run, not only built. Details and measurements, part by part:
[devices/munch/README.md](devices/munch/README.md), [docs/munch/status.md](docs/munch/status.md) and
[docs/munch/README.md](docs/munch/README.md).

| Part | State | In short |
|---|---|---|
| Boot | works | `fastboot boot`, then the system image to RAM (about 100 s) |
| Starting without a computer | ported, not tried on munch | The dual boot from `boot_a` ([docs/munch-dualboot.md](docs/munch-dualboot.md)): the image is built on a PC from the phone's own `boot_a` (`devices/munch/tools/mkdualboot.py`, or the kit's `dualboot.bat`; it holds Apple's files, so it is never published). Tried on alioth on 2026-12-23 with alioth's [iOS Boot](https://github.com/xiongnemo/alioth-boot-switch) app 0.4 (a plain restart gave Android; the app's "start iOS" brought iOS up without a computer; shutting down in iOS gave Android again), and the kit's dual-boot image as a dry run on alioth's phone (it reads the phone, builds and checks the image, writes nothing); not yet installed with iOS Boot from a kit-made image, and on munch only the host tests have run |
| Display | works | 120 Hz by default in the kit (`PANEL_HZ=60` for 60 Hz); brightness, Auto-Brightness and Night Shift. The slider does not follow Auto-Brightness, as on hakios-alioth |
| Touch, buttons | works | 10 fingers; power and volume |
| CPU | works | all 8 cores; the clocks follow the load (`cpufreq_hwtop=1` optional in `settings.txt`) |
| GPU | works | Adreno 650 through Mesa (OpenGL ES), 305 to 670 MHz; `gpu_umem=1` (on by default) puts large client buffers in task memory with 3.5 GB GPU VA space (`SPACE_TABLES=1800`). System Check's GPU tab: 83 of 83 pass |
| Metal | works | in installed apps (`metal=1`), with `metal_fd_sync_prog=1` on by default (program-switch idle wait for the A650 GPU hang). Apple's own Metal discovery finds the driver by default since 2026-12-24, for Apple Maps only (`metal_plugin=0` turns it off; `metal_plugin=1` gives it to the allowed apps as well; tested on alioth's phone, not yet on munch). System Check's Metal tab: everything passes except 3 skipped with `metal_plugin=1` in `settings.txt`; on alioth's default build since 2026-12-24 `metal.services` passes too (the accelerator names the port's Metal plug-in; not yet tried on munch). The desktop stays on OpenGL ES (`fb_compose=1` optional) |
| Wi-Fi | works | QCA6390; joins a configured network at boot (`wifi_file=1`) or from Settings > Wi-Fi; see [docs/munch/wifi-settings.md](docs/munch/wifi-settings.md) (`wifi_rssi_bounds=1`, `munch_wifi_autojoin=1`, `wifi_mimo=1`, `wifi_ht_ampdu=3` configurable in `settings.txt`) |
| Bluetooth | works | earbuds and speakers pair and play sound (kit takes iOS's audio plug-in from your IPSW); `bt_hid=1` forwards Bluetooth keyboards/mice via `libhakios.bthid.dylib` (AssistiveTouch for pointer). Other devices see the phone as "iPhone" |
| Sound, microphone | works | both speakers (`amp_lead_ms=40` optional in `settings.txt` for TFA9874 wake); Voice Memos records |
| Camera | works | wide and front in Camera.app; the ultra-wide is not started. Magnifier opens (`cam_noprimary=1`, `cam_bigout=1` on by default; live picture still in progress) |
| Flashlight | works | from Control Center, with its levels |
| Haptics | works | Awinic AW86927 (`haptic_cap` software gain cap; `alioth`'s AW8697 `haptic_bst_vo` is not used on POCO F4) |
| Sensors | works | light, motion, gyroscope, compass and rotation; proximity (`prox=1`) starts its service but finds no sensor in SEE yet |
| Battery | works | level and charging (`munch_charge=1`); optional low-battery shutdown protection (`lowbatt=1`); slow from a computer's port |
| Auto-Lock | works | follows the Settings timeout; no dimming before the lock |
| Thermal | partial | the prime core and the GPU slow down when hot; the stop at 105 °C is not yet seen |
| Cellular | partial | X55, one SIM, with iOS's own CommCenter: the LTE icon and signal bars, Settings > Cellular, and mobile data (the kernel runs the data session beside CommCenter, `munch_cc_kernel_data=1`). Calls and SMS do not work yet. Dual SIM (`munch_dsds=1`) is off by default and not tested with this data path. The modem needs a cold start (power the phone fully off first) and its first start still fails now and then |
| Location | works | the X55's GPS feeds Location Services (Maps, the compass's position) |
| Weather | works | the forecast from Open-Meteo in the Weather app and its widget |
| IPA Installer | works | installs an app from a file picked with Choose File |
| Sileo | works | with the `JB=1` image (Procursus bootstrap); `start.bat` asks at each boot whether to use it |
| DSU | experimental | optional system image on Android's DSU storage (`start.bat`); requires Android `/data` on `device-mapper` (not tried here; keep-data also needs `CONFIG_HAKIOS_UFS=y`) |
| Deep sleep | no | idle cores wait; no system suspend. `sleep_census=1` logs what keeps the phone awake |
| USB to a computer as an iPhone | no | the paired-USB image (`USB_IPHONE=mux`) froze the phone within minutes; kits are built without it |
| Compute DSP | not tried | `cdsp=1` (off by default) needs the cDSP firmware pulled from Android; the driver builds |
| Passcode | works | set, change and unlock with a passcode (`MUNCH_PASSCODE=1` image) |
| NFC | partial | NXP SN100 answers and the reader comes up (`nfc=2`); Core NFC reader sessions for apps (`corenfc`); reading cards and tags not yet tried on this phone |
| Tap to Wake | works | on by default; Settings > Accessibility > Touch > Tap to Wake |
| Apple ID, Face ID | enabled (default `APPLEID=1`); kit/device validation pending | Apple ID, iCloud and App Store sign-in are enabled by default in the munch Apple ID layer (`APPLEID=0` opts out), with a locally built `sapd` (burner account recommended; the first kit assembly needs a network connection to build `sapd`); the open-source on-device NAC signer `munch_nacd` (`127.0.0.1:19836`) supplies `X-MMe-Nas-Qualify` for the Settings Apple ID sign-in path, so an external macOS relay is not required, though it still needs RAM-boot confirmation on the phone; not yet validated end to end on the phone. Face ID and the Secure Enclave are still absent. FairPlay `cryptid=1` App Store apps need a per-account 16-byte credential imported over localhost (`munch_fpdec`); no Apple binaries, SAP assets or credentials are in the repository or kit zip (the `AppleAccount_26A434` image is fetched on the user's own device on first NAC sign) |
| Data across reboots | no, by design | everything lives in RAM |

### Games

Yamanote Rush (App Store), a Metal game, on the Metal driver adapted from alioth (tried on alioth's phone on
2026-12-23; not yet tried on the POCO F4): its shaders are translated from Apple's format and compiled by Mesa's
freedreno ir3 for the Adreno 650. On alioth it starts, drives and finishes a run (the driver's log at the end of a run
is drawn over the blurred scene), drawn right with the 2026-12-23 fixes (in alioth since 2026-12-23, on by default;
runs in rain too, which needed `metal_tile_unresolve`), and its vibration works: the rails rumble under the train as
they should. The GPU hang that stopped it after a few minutes is fixed (2026-12-24, on by default; tried on alioth's
phone, not yet on munch). Not there yet: 17 to 29 frames a second (the aim is 60); once, a frame at a run's start
showed bands of an older frame near the top. How Metal works on this port and what is missing: [Metal](#metal).

Known problems: the music panel on the lock screen flickers (MediaRemoteUI crashes and is started again); a tear
line can show while things move fast; about five minutes after the screen locks, iOS's background work keeps the
small cores busy and the phone warm while the screen stays off.

Early reset: a system before commit 23eb6c1 could reset to Android about 6 to 12 seconds after the kernel started, in
some boots only. The likely cause is the camera giving back SMMU match registers that another driver (the sound or the
sensors' DSP) had taken since. With the fix 21 boots on 30 November, watched for 5 minutes each, all stayed up, some of
them in the very order in which an earlier one had reset.

## What is here

| Path | What |
|---|---|
| `devices/munch/` | the device: drivers (display, touch, camera, torch, modem, Wi-Fi, audio, Bluetooth), configuration, UEFI platform sources, firmware script |
| `hakios-metal/` | the Metal driver for the Adreno, through the kernel's GPU driver, with its host tests |
| `userland/src/HakiosMetalCA.m` | the CoreAnimation plug-in that puts the desktop on Metal |
| `docs/munch/` | device documentation: [index](docs/munch/README.md), [status](docs/munch/status.md), [Wi-Fi settings](docs/munch/wifi-settings.md), and [dual boot](docs/munch-dualboot.md) |
| `drivers/`, `xnuloader/`, `xnu/`, `userland/`, `tools/` | HakiOS's common tree with the changes this port needed |

## Metal

iOS's own Metal framework stays; what is under it is this port's:

- **The device.** Installed apps get an `MTLDevice` from the port's driver (`/redwood/lib/libhakios.metal.dylib`):
  command buffers, render and compute encoders, buffers, textures, IOSurfaces and drawables. The system's own programs
  stay on OpenGL ES unless `ca_metal=1` (off by default), except Apple Maps: since 2026-12-24 the kernel's accelerator
  names the port's Metal plug-in by default (`metal_plugin=0` turns it off; `metal_plugin=1` gives the device through
  Apple's own discovery to the applications the rules allow as well), and the plug-in gives the device to Apple Maps
  (`Maps`) and the system programs named in `metal_procs=`. The desktop stays on OpenGL ES.
- **The shaders.** An app's Metal shaders come as Apple's AIR (LLVM bitcode). The port translates AIR into Mesa's NIR
  (`tools/mesa/metal/air`), and Mesa's ir3 compiler -- the one Linux uses for Adreno GPUs -- compiles that for the
  Adreno 650. Translations are kept in a cache on disk.
- **The GPU work.** What the encoders record is replayed into Mesa 25.0.7's Gallium freedreno driver
  (`/redwood/lib/libhakios.air.dylib`), which writes the Adreno's command streams; the kernel's GPU driver runs them.
  freedreno draws in tiles in the GPU's own memory (GMEM), as Adreno GPUs are made to.

Tested on the POCO F4 (before 2026-12-24): installed apps draw with Metal (`metal=1`); System Check's Metal tab passes
everything except 3 skipped with `metal_plugin=1` in `settings.txt`, and without it the Metal service test fails
because Apple's own Metal discovery does not find the driver. The desktop stays on OpenGL ES. On alioth (the K40 port
this driver is adapted from) Map draws with Metal at about 60 fps, SceneKit, SpriteKit, Core Image and Flutter run on
it, and System Check's Metal tab passed 125 of its 130 tests on a 2026-12-23 test build (4 skipped); the one that
failed, `metal.services`, passes on the default build since 2026-12-24 (the accelerator names the port's Metal
plug-in). On alioth's default build of 2026-12-24 Maps is in the system image (the accelerator names the Metal plug-in
by default, for Apple Maps only), its map tiles load over Wi-Fi without a SIM and the standard map and satellite view
draw right; not yet tried on munch. Yamanote Rush plays (Games, above).
The Metal boot arguments (`metal_*`) are listed in
[docs/boot-args.md](docs/boot-args.md#munch-feature-options).

A GPU hang that stopped Yamanote Rush after 3 to 11 minutes is fixed (2026-12-24, on by default). The GPU's counters
showed vertex and fragment work each waiting for the other while draws of two different programs were on the GPU at
once; the driver now waits for the GPU to go idle before a draw whose program changes (`metal_fd_sync_prog`; `=0` turns
it off). On alioth's phone the game then played 60 minutes without a hang; with `metal_fd_sync_prog=0` it hung 5 times
in 30 minutes (2026-12-25). System Check 1.9's `metal.prog.overlap` checks for the overlap itself: it passes with the
wait and fails without it. Should the GPU hang anyway, the kernel resets it after about 2 seconds and the app goes on
drawing (`gpu_hang_forgive`, on by default). Not yet tried on munch.

Not there yet (measured on alioth, the same driver):

- **Speed in heavy 3D.** Yamanote Rush runs at 17 to 29 frames a second, held back by the GPU: its scene, drawn with
  4x multisampling, takes about 44 ms a frame because its 2.7 million triangles are processed again for every tile;
  sorting them into tiles (binning) and the shadow pass take about 7 ms each.
- **The compositor on Metal** is off by default (below).

## Not here, by design

- No file of iOS. The user space is laid out from an iPhone X IPSW (iOS 16.5, 20F66) you get yourself.
- No firmware of Qualcomm's or Xiaomi's. It comes off your own phone (`devices/munch/pull-firmware.sh`).
- No serial numbers, MAC addresses, IMEI, or sensor and modem calibration. The Mu-Silicium build and the device tree
  under `devices/munch/prebuilt/` are here, as in hakios-alioth; the tree's serial number and chip ID are zeroed.
- No keys, no activation. Apple ID, iCloud and App Store sign-in are enabled by default through the Apple ID layer
  described above (`APPLEID=0` opts out; kit/device validation pending). Its `sapd`
  and Apple SAP assets are fetched and built locally on your own computer on first assembly and are
  never in this repository or the kit zip; FairPlay `cryptid=1` apps need a per-account 16-byte
  credential imported over localhost, with the open-source GPL-3.0-or-later decryptor `munch_fpdec`.
  The open-source on-device NAC signer `munch_nacd` (`127.0.0.1:19836`) covers the Settings Apple ID
  sign-in path without an external macOS relay; its `AppleAccount_26A434` image is fetched and
  extracted on the user's own device at first sign and is never in this repository or kit zip.
  No Apple binaries, SAP assets or credentials are in the repository or kit zip.
- No writes to the phone's storage: no `fastboot flash`, no partition written (except the opt-in dual boot from
  `boot_a`, never done automatically: [docs/munch-dualboot.md](docs/munch-dualboot.md)). The modem's file systems, once
  cellular gets that far, are to be served read only.

## The phone it is developed on

This port is developed and tested on one phone, and parts of it are still fitted to that phone rather than read from
yours:

| | |
|---|---|
| Model | POCO F4, `22021211RG` (Global), `hwc=GLOBAL` |
| Memory, storage | 8 GB RAM, 256 GB UFS |
| Android on it | HyperOS 4, the Ki project's port (ID) by `@lukzy_kyy` (not Xiaomi's own build for munch) |
| Modem firmware | `2.5.1.c1-14.1-0324_0657_6488b87c` (Android's baseband version) |
| `reserved-memory` | as in [`prebuilt/device-tree.dtb`](devices/munch/prebuilt/device-tree.dtb): `removed_region@80b00000` (0x5300000 long), then `pil_gpu_region@8681a000`, `pil_slpi_region@88c00000`, `pil_adsp_region@8bb00000`, `cont_splash_region@9c000000` among the others |

What is fitted to this phone so far:

- The device tree the boot stage hands the kernel is this phone's (`devices/munch/prebuilt/device-tree.dtb`), not
  your phone's. With it are the Mu-Silicium build it boots (`prebuilt/SILICIUM_UEFI.fd`, `prebuilt/BootShim.bin`).
- Three drivers put their firmware at addresses taken from this phone's `reserved-memory`: the GPU's zap shader
  (`pil_gpu_region`, `0x8681a000`), the sensor DSP (`pil_slpi_region`, `0x88c00000`) and the audio DSP
  (`pil_adsp_region`, `0x8bb00000`). Firmware can move these regions: if the kernel stops early or a part does not
  start on your phone, compare yours. Taking them from your own phone is planned.
- The display: Silicium's framebuffer at `0x9c000000` (`cont_splash_region`; 1080 x 2400, 4320 bytes a row).

To compare yours, in Android: `adb shell ls /proc/device-tree/reserved-memory/` lists the regions with their
addresses (no root needed); with root, `adb shell su -c 'cat /sys/firmware/fdt' > fdt.bin` gives the whole tree
(`dtc -I dtb -O dts fdt.bin`). Don't share that file as it is: its `/chosen` node has your phone's serial number.

**If you try it on your own phone and something goes wrong, please
[open an issue](https://github.com/Akhdaa/hakios-xiaomi-munch/issues).** Say which phone it is (model, RAM, region,
ROM and firmware version) and what happened, and attach your `reserved-memory` list. Leave out anything personal:
the serial number, IMEI, Wi-Fi names and passwords, Bluetooth and MAC addresses.

This section follows [xiongnemo/hakios-alioth](https://github.com/xiongnemo/hakios-alioth)'s.

## Building and running

What you need and the full steps: [devices/munch/README.md](devices/munch/README.md#what-you-need). In short:

```sh
make munch_defconfig DEVICE=munch
make kernel JOBS=12
(cd userland && GL=1 REST=1 ./build.sh)
./xl ramdisk userland/system.apfs      # once per loader session
XL_SECS=1800 ./xl run
```

Every kernel argument: [docs/boot-args.md](docs/boot-args.md). From Windows without WSL, `tools/mk-winboot.sh`
makes a folder with `boot-ios.bat`. HakiOS's general guides: [docs/](docs/index.md).

## Credits

[HakiOS](https://github.com/oosexgang/hakios-xnu-kernel) and its team (the kernel port, loader, common drivers,
user space and hakios-metal), [xiongnemo/hakios-alioth](https://github.com/xiongnemo/hakios-alioth) (the POCO F3 / K40
port: GPU, Metal, display, camera and dual-boot code this port is adapted from),
[dekefake/hackios-op8pro](https://github.com/dekefake/hackios-op8pro) (the OnePlus 8 Pro port: X55, MHI and Sahara),
[dumpcode404/xiaomi_sm8250_kernel_e404_fork](https://github.com/dumpcode404/xiaomi_sm8250_kernel_e404_fork) (POCO F4
Android kernel reference),
[Mu-Silicium](https://github.com/Project-Silicium/Mu-Silicium) (UEFI), Mesa
(freedreno, ir3), Apple's open-source releases (xnu and friends), and Qualcomm's and Xiaomi's published Linux
kernel sources for the hardware details. The untethered start's layout in `boot_a` follows Project-Aloha's
[DualBootKernelPatcher](https://github.com/Project-Aloha/DualBootKernelPatcher) (MIT; the tail, the packer and the
checks here are our own code).

Touch on a replacement screen with a FocalTech part: [@songchiyu](https://github.com/songchiyu), who found
that such a part's empty report slots are zeros, read as a finger held at 0, 0, and fixed it in the input path
(`touch_skip_zero`, [issue #18](https://github.com/xiongnemo/hakios-alioth/issues/18)).

## Licenses

The XNU patch and the files derived from it are under the Apple Public Source License 2.0 ([LICENSE.APSL](LICENSE.APSL)),
the rest under MIT ([LICENSE](LICENSE)), as the file headers say. Third parties: [NOTICE](NOTICE),
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md), [COMPLIANCE.md](COMPLIANCE.md). What is and is not distributed:
[LEGAL.md](LEGAL.md). None of this is legal advice.

This is an independent research project, **not affiliated with or endorsed by Apple Inc. or Xiaomi**; "Darwin",
"iPhone", "XNU", "Apple" and "POCO" are named only to describe what the code works with. If you believe a file here
infringes anyone's rights, open an issue and it will be removed.
