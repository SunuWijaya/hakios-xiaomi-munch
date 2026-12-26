# munch kit: iOS 16.5 on the POCO F4

Built by the maintainer from [Akhdaa/hakios-xiaomi-munch](https://github.com/Akhdaa/hakios-xiaomi-munch). It is half
of a bootable package; `assemble.bat` (Windows) or `assemble.sh` (Linux) makes the other half on your computer.
Modelled on [xiongnemo/hakios-alioth](https://github.com/xiongnemo/hakios-alioth)'s kit for the Redmi K40.

| Here | |
|---|---|
| `prebuilt/kernel-munch.bin` | The XNU kernel with this phone's drivers (no firmware in it) |
| `prebuilt/userland/` | Our programs and libraries for iOS (including the open-source Apple ID layer, `munch_nacd` and `munch_fpdec`), Mesa's OSMesa, the Metal plug-in |
| `prebuilt/apps/` | System Check 1.5, built from [xiongnemo/ios-system-check](https://github.com/xiongnemo/ios-system-check) 00cee91 (MIT, its licence beside it) |
| `prebuilt/silicium/` | Mu-Silicium's UEFI for munch (`SILICIUM_UEFI.fd`), its boot shim and device tree |
| `prebuilt/dualboot-tail.bin` | The dual boot's tail (`devices/munch/dualboot`): the same bytes for every phone, for the package's `dualboot.py` |
| `prebuilt/BUILD`, `SHA256SUMS` | What it was built from |
| `source/` | The repository at that commit: the scripts that assemble the package, and the source of everything above |
| `assemble.bat`, `assemble.sh` | Make the package |

## What you need

- A POCO F4 (`munch`) with its bootloader unlocked, USB debugging on, and **root** in Android (Magisk, KernelSU): the
  audio and sensor DSPs' firmware, the sensors' calibration and the modem's EFS are readable by root only. Nothing on
  the phone is written.
- Windows 10 or 11 with WSL (`wsl --install` in an administrator PowerShell), or Linux.
- About 20 GB of free space and an Internet connection.

## Apple ID and FairPlay

The kit's `prebuilt/userland/` carries the open-source Apple ID layer (enabled by default), the
on-device NAC signer `munch_nacd` and the FairPlay decryptor `munch_fpdec`: `libhakios.anisette16.dylib`,
`munch_anisetted`, `munch_nacd`, `munch_fpdec` and the other Apple ID hooks, built from the kit's
source. Source builds and kits also stage `apple-auth-LICENSE` (MIT), `mbedtls-LICENSE` (Apache-2.0),
`fpdec-LICENSE` (GPL-3.0-or-later) and `nacd-LICENSE` (GPL-3.0-or-later; plus `unicorn-LICENSE`
and `iosstore-LICENSE` when the fetched dependencies carry them) under `/redwood/share/appleid/`.
No `sapd-ios`, Apple SAP assets (`CommerceKit`, `CommerceCore`, `CoreFP`, `CoreFP.icxs`),
credentials or `AppleAccount_26A434` image are in the kit zip.

`munch_nacd` (GPL-3.0-or-later, source in `source/userland/src/nacd/`) listens only on loopback
`127.0.0.1:19836` (`/health`, `/absinthe-sign`) with state directory `/private/var/nabu_auth/nacd`
for the Settings Apple ID sign-in path. On the first sign after a boot it downloads and extracts
Apple's `AppleAccount_26A434` image (~55 MB) from Apple's restore archive, verifies its SHA-256,
and caches it under the state directory for that boot; nothing of it is in the kit zip. A RAM
reboot loses the cache, so the first sign-in after each boot needs network access. If
`/private/var/nabu_auth/nac_signer.conf` is present, the external macOS relay remains the first
choice; otherwise no external relay is needed.

When `assemble.bat` or `assemble.sh` runs with Apple ID on (the default), its first run calls
`source/tools/appleid/ensure-sapd.sh`, which builds and fetches `sapd` locally into
`~/hakios-build/sapd` (`setup.sh --sapd-only --bootstrap`: needs network access, and `sudo`/`apt`
on Linux/WSL for missing host packages such as `llvm`, `build-essential`, `patch`, `pkg-config`,
`libplist-dev`, `libssl-dev`, `xz-utils`, plus Go/CMake/Ninja, the Theos iPhoneOS 16.5 SDK and
toolchain linker, and `ldid` when missing). It is cached afterwards and staged into your own
`system.apfs` as `/usr/local/sapd` and the SAP asset cache; nothing is added to the kit zip.

- `APPLEID=0` opts out: no Apple ID libraries, daemons, `sapd` or `munch_fpdec` are staged, and
  `SAPD_DIR` is ignored.
- `SAPD_DIR=/path` reuses an existing local `sapd` build (only with Apple ID on).
- `SAPD_DIR=` skips `sapd` staging entirely.
- `MUNCH_FAIRPLAY` is compile-time for source builds; the kit's prebuilt binaries already include
  FairPlay, so it does not change prebuilt kit assembly.

On Windows, environment switches are read inside WSL: `assemble.bat` does not forward Windows environment
variables, so set them in a WSL shell (for example `APPLEID=0 bash /path/to/kit/assemble.sh` or
`wsl -e env APPLEID=0 bash /path/to/kit/assemble.sh`) rather than with Windows `set`.

After boot, the FairPlay decryptor is `/redwood/bin/munch_fpdec` (log `/var/log/munch_fpdec.log`);
`/redwood/...` is munch's existing root-image path prefix (an inherited name, not a device-codename
dependency), and the upstream source filenames `src/fpdec/redwood_fpdec.c`/`.h` and `.rw_fpdec_*`
marker names are kept. App Store apps with `cryptid=1` need a per-account 16-byte FairPlay credential
imported over the loopback listener
(`POST http://127.0.0.1:6969/v1/fairplay/import?selector=<user8>:<key8>`,
`POST http://127.0.0.1:6969/v1/fairplay/forget`; see `source/tools/appleid/README.md`). The selector
and credential are account secrets: never commit, log or share them. A RAM boot forgets imported
credentials and decrypted apps. Use a burner Apple ID.

## Making the package

Run `assemble.bat` on Windows or `bash assemble.sh` on Linux. Assembly asks about backup, sensors, cellular,
System Check, Sileo, language, other boot arguments and Wi-Fi before any downloads. A kit unpacked beside an older `munch-kit-*`
reuses that kit's IPSW, IPSW extraction and firmware (and its Wi-Fi network) instead of downloading or pulling them
again. Already have the iOS 16.5 IPSW (`iPhone10,3,iPhone10,6_16.5_20F66_Restore.ipsw`, 6.2 GB)? Drop it on
`assemble.bat`, or drag it into the window when assembly asks for it (Enter alone downloads it from Apple); on Linux,
`IPSW=FILE bash assemble.sh`. Connect the phone in Android and allow root if a backup or firmware pull is
needed. Then assembly

1. optionally backs up the firmware partitions as images, then pulls the missing firmware groups from Android over read-only adb
2. downloads and unpacks the iOS 16.5 IPSW for the iPhone X (`iPhone10,3`, 20F66), or uses the one you gave (dropped, dragged in, or `IPSW=FILE`)
3. builds the boot image from the IPSW's device tree, the loader and the kit's prebuilt Mu-Silicium UEFI. Nothing is compiled from EDK2.
4. builds the system image, root disk and payload, and writes `ios-munch/` with `start.bat`, `get-log.bat`, adb and fastboot.

Then run `start.bat` in `ios-munch/` with the phone in Android or fastboot and press Enter: it boots iOS in RAM (with
Sileo in the package it asks first whether to boot with it). Its menu also boots with the system image from Android's
DSU slot and installs, updates or removes that DSU (Magisk root; see `DSU.md`), fetches the phone's whole console log
over Wi-Fi (`fetch-phone-log.bat`) and opens `settings.txt` (`settings.bat`): boot arguments added at every start. A reboot brings Android back. `get-log.bat` saves the log, with the Wi-Fi MAC address, serial number
and app session token blanked out. The five-finger hold that ended a test run is off (`touch_exit=1` turns it on).

The assembled RAM image includes the paired USB log service. For a RAM boot with the Windows Apple USB driver,
add `usb=3 usb_syslog=1 usb_gadget=3 usb_host=0` to the assembled package's `settings.txt`. The live reader and its Windows prerequisites are described
in `README-package.txt`. The USB feature defaults to off.

**Keep `ios-munch/` to yourself**: it holds Apple's files, the vendor's firmware and your Wi-Fi password.

The panel runs at 120 Hz; `PANEL_HZ=60` before `assemble.sh` selects 60 Hz.

System Check, sensors and cellular default to on. Backup, Sileo and a new saved Wi-Fi network are optional.
Preset choices with `BACKUP=1/0`, `SENSORS=1/0`, `CELLULAR=1/0`, `SYSTEM_CHECK=1/0`, `JB=1/0` and `SSID=...` with
`PSK=...`. By default, assembly reuses a saved network or asks for one and sets `wifi_file=1`.
An empty name at the prompt or `WIFI_SETUP=settings` omits the saved network and sets `wifi_file=0`.
Choose a network in Settings > Wi-Fi. Settings selections last for the RAM boot.
Wi-Fi setup follows xiongnemo/hakios-alioth c0bdf94 and 86b5b99.
The kit sets `wifi_rssi_event=1` to refresh the status-bar Wi-Fi bars at link-up and every five seconds while connected.
Set `WIFI_RSSI_EVENT=0` during assembly to use the kernel's original RSSI delivery.

- `SENSORS=1` enables the sensor DSP for ambient light, motion, automatic rotation and the compass. If the
  files need to be pulled, assembly reads the sensor calibration from the phone's persist partition in read-only
  mode. The calibration stays on your computer. Set `PERSIST_IMG=FILE` to read it from an existing ext4 persist
  image instead. `SENSORS=0` skips reading persist and pulling SLPI firmware, and leaves both out of the package.
  Ambient-light readings, Auto-Brightness, motion, automatic rotation and compass readings are unavailable.
  The manual brightness slider still works.
- The boot line holds only what the loader and iOS read, the panel rate and this phone's Wi-Fi address: the kernel's
  fixed settings (CPU governor, touch, sound, GPU, panel, Bluetooth, charging and alioth's daily set) are the munch
  kernel's own defaults, as alioth's are. A `KEY=0` in `settings.txt` still turns one off.
- `CELLULAR=1` boots with `munch_cell=1`: one SIM (as on alioth; `munch_dsds=1` in settings.txt asks for both, not tested with
  the kernel's data path), signal and mobile data through the X55. iOS's own CommCenter handles the SIM, the signal, the status bar and
  Settings > Cellular (`munch_commcenter=1`), and the kernel runs the LTE data session beside it
  (`munch_cc_kernel_data=1`), as the maintainer's tested line does; calls and SMS do not work yet. Settings' Cellular Data
  switch is handed to the kernel's session (not yet checked on the phone in the kit). Without your carrier's bundle in the
  system, Settings may show no APN page (not checked). `munch_commcenter=0` in settings.txt goes back to the kit 1.3 line. The X55's GPS feeds
  Location Services (Maps, the compass's position) from the same modem. The X55 restarts before it registers without its own
  EFS, so assembly reads the phone's `mdm1m9kefs1`-`3` partitions with root, read only, into `source/fw-efs`; the
  RAM boot hands that copy to the modem and drops the modem's writes to it. The copy holds your IMEI: it never
  leaves your computer, and the package that holds it is private. The baseband firmware CommCenter expects (Mav17)
  comes from the IPSW. `CELLULAR=0` leaves all of it out.

Assembly checks GPU, audio, Wi-Fi, Bluetooth, camera, haptic, sensors and modem separately. It logs each
complete group it skips. `FW_PULL=1` refreshes every enabled group. `FW_FROM=DIR` reuses another
assembly's firmware source tree, with an adb fallback for missing sensor files when sensors are on.

Assembly tries to stage the Bluetooth audio plug-in from your iOS 16.5 IPSW for A2DP. For it,
a fresh extraction keeps the disk images (about 7.2 GB), and `SYSIMAGE_FROM` can supply a retained `rootfs.dmg`.
Assembly continues without Bluetooth audio if the plug-in cannot be staged. Set `BT_AUDIO=0` to skip it.

### Apps installed at boot

Put unencrypted `.ipa` files in `ios-munch/apps/`. At the next RAM boot, the Windows launcher finds the phone on
the computer's local network and sends the IPAs in size order. Connect the phone and computer to the same Wi-Fi
network and leave the boot window open until it reports the result. If Windows shows a firewall prompt, allow
access on the private network. The computer opens the connection to the phone on TCP port 48620.

Assembly fetches the System Check and Map release IPAs and LocalSend 1.19.0 when available.
`SYSTEM_CHECK=1` includes the System Check IPA for screen, GPU, camera and sensor tests. `SYSTEM_CHECK=0`
omits the kit's IPA. System Check installs over Wi-Fi like the other apps. Apps reinstall on each RAM boot and their data is lost at reboot. The read-only DSU boot (`boot-ios.ps1 -Dsu`) also uses RAM for app installs.
Use the on-device IPA Installer for keep-data sessions.

LocalSend is built from the [LocalSend source](https://github.com/localsend/localsend) and distributed under
Apache-2.0. Its licence is in `apps/LocalSend-LICENSE.txt`.

### Partition backup

`munch-backups/` is the backup of your phone's partitions: a copy of each as it is now, kept on your computer in case
you need it later. It is optional, the kit only reads the phone to make it, and nothing in the kit writes it back.

`BACKUP=1` saves `.img` files for modem, DSP and Bluetooth (both slots where present), `modemst1`,
`modemst2`, `fsg` and, with `SENSORS=1`, `persist`. GPU, Wi-Fi, camera and vibration firmware are files
in `vendor` inside `super`. They are excluded from the partition backup and read individually in the firmware pull.

Assembly skips existing images that match the phone's size and a freshly computed SHA-256. It checks the
phone's hash before and after each replacement, and stops before pulling firmware if verification fails.
**Keep `munch-backups/` private.** It sits beside the package and can contain your IMEI, addresses and
calibration. On a Windows drive under WSL, restrict access to your account with Windows permissions.

## Known limits

- Only the POCO F4 (`munch`). Another phone is refused before anything is done to it.
- Tested on HyperOS `OS4.0.24.0` firmware. The memory regions XBL leaves can move between firmware versions; if the
  kernel stops early on another version, say which one in an issue.
- A boot that resets back to Android in its first seconds has not been seen since kit 1.2 (the likely cause, in the camera's SMMU code, is
  fixed). If it happens, say so in an issue with what you were doing.
- Cellular (`CELLULAR=1`) carries mobile data and GPS only: no calls or SMS yet, and mobile data stays on until
  Airplane Mode. The modem needs a cold start (power the phone
  fully off first) and its first start still fails now and then.
- iOS runs from RAM: settings and data are gone after a reboot.

## Starting without a computer (optional)

With the DSU installed, iOS can also start from the phone alone ([the dual boot](../../../docs/munch-dualboot.md)):
`boot_a` keeps Android's own boot image and gets a small tail, the UEFI with the port's loader, and an iOS bundle -- the
package's `run-payload.bin` with `settings.txt` and the read-only DSU boot (`dsu_boot=1`, data in RAM) -- in its free
space. Every start is still Android; the [iOS Boot app](https://github.com/xiongnemo/alioth-boot-switch/releases) (0.4
or newer) restarts into iOS once; shutting down or restarting iOS gives Android again. Tried on alioth on the phone
(2026-12-23) with its keep-data bundle; this port is for munch's read-only DSU boot and is not yet tried on the POCO F4.

assemble also builds the dual-boot loader (`LOADER_BOOTPART=1`, the same iPhone identity) into `dualboot/`, with the
UEFI, the tail (`prebuilt/dualboot-tail.bin`), `mkdualboot.py` and `check.py`. Then:

1. `dualboot.bat make` (macOS / Linux `python3 dualboot.py make`; it runs in WSL with the package's adb.exe) checks root,
   slot a and the DSU (that it holds this package's system image, by SHA-256), backs up `boot_a` once to
   `/sdcard/Documents/iOSBoot/boot_a-original.img` exactly as the app does, builds `dualboot\boot_a-dualboot.img` from
   that backup, checks it with `check.py`, and puts it beside the backup. `--args "k=v ..."` adds kernel arguments;
   `--dry-run` writes nothing to the phone.
2. In the app: **Install the dual boot** (it checks that the image was built from its backup and that `boot_a` is still
   that backup, writes and reads back), then **Start iOS**.

Undo: the app's **Restore boot_a**, or `fastboot flash boot_a dualboot\boot_a-original.img`. Only `boot_a` is ever
written. After a new package: `update-dsu.bat`, `dualboot.bat make` again, Install. The loader keeps no log of an
untethered start: when iOS does not come up, `start-keep-data.bat` (from the PC) shows why.

## Maintainer build from a tag or commit

From the maintainer checkout, run
`tools/kit-from-ref.sh REF /absolute/path/to/new-worktree /absolute/path/to/prepare-inputs`.
The executable input setup script runs in the new detached worktree. Use the
same external inputs as the release build: the iOS 16.5 SDK and extracted IPSW,
Mesa dependencies, System Check app and its license, and the kit's dummy
ramdisk. Build project objects in this worktree. The input setup script can
call the selected revision's tools to prepare these dependencies.

The wrapper uses `git describe --tags --always --long` for the zip name and
kernel suffix. It configures munch, builds the kernel, Metal seed tool and
userland, verifies the tracked source still matches the requested commit, then
runs `tools/make-kit.sh` against that same worktree. `build-kit.sh` runs
`tools/mk-appleid-deps.sh` and `tools/mk-nacd-deps.sh` (idempotent) in both fresh and
`KIT_PREPARED_REF` worktrees, so the input setup script does not need to prepare apple-auth/mbedTLS
or the Unicorn/iOSStore NAC deps itself; the prepared environment still needs `cmake`, `ninja` and
the `xnu-deps` host toolchain for them. For an older revision
without a packager, the wrapper uses the invoking checkout's copy or
`KIT_PACKAGER=/absolute/path/to/make-kit.sh`. Its usual input checks, file list
and source archive apply. The zip stays in the new worktree under `build/kit/`.

## Signed checksums

A release's `SHA256SUMS` can carry an OpenSSH signature, `SHA256SUMS.sig` (`tools/sign-kit.sh KEY SHA256SUMS`,
namespace `munch-kit`). Check a download with `tools/sign-kit.sh --verify SHA256SUMS`, or on Windows with the
`ssh-keygen` it ships: `ssh-keygen -Y verify -f allowed_signers -I munch-kit -n munch-kit -s SHA256SUMS.sig < SHA256SUMS`.
The maintainer's public key is the one line of `devices/munch/kit/allowed_signers`; the private key is never in the
repository or a kit.
