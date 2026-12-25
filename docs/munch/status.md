# POCO F4 (`munch`) status

Current state of HakiOS on the Xiaomi POCO F4 / Redmi K40S (`munch`, SM8250-AC, Adreno 650, UFS).
For individual boot arguments, see [../boot-args.md](../boot-args.md).

## Defaults and ported features

| Subsystem | State | Notes |
|---|---|---|
| Boot (default) | works | Strictly RAM-only via `fastboot boot` (`start.bat` option `1`). Nothing is flashed |
| Display / compositor | works | 120 Hz default (`PANEL_HZ=60` optional); `fb_compose=1` available in `settings.txt` |
| GPU (OpenGL ES) | works | Adreno 650 via Mesa freedreno; `gpu_umem=1` on by default with 3.5 GB GPU VA (`SPACE_TABLES=1800`) |
| Metal | works | `metal=1`, `metal_fd_sync_prog=1` on by default (fixes A650 program-overlap GPU hang), `gpu_hang_forgive=1`; Apple Maps discovery via `metal_plugin=1` |
| Wi-Fi | works | QCA6390; see [wifi-settings.md](wifi-settings.md) for `wifi_rssi_bounds`, `munch_wifi_autojoin`, `wifi_mimo`, `wifi_ht_ampdu` |
| Bluetooth | works | Audio plug-in from user IPSW; `bt_hid=1` forwards keyboards/mice (`libhakios.bthid.dylib`, fixed `CFDictionaryRef` in `send_bthid`) |
| Audio / mic | works | Dual TFA9874 speakers (`amp_lead_ms=40` optional in `settings.txt` for wake delay); Voice Memos records |
| Haptics | works | Awinic AW86927 (`haptic_cap` software gain cap `1..0x80`); `alioth`'s AW8697 `haptic_bst_vo` is not used on POCO F4 |
| Camera / Magnifier | works | Wide and front cameras work; `cam_noprimary=1` and `cam_bigout=1` on by default; `cam_pieces=32`, `cam_gather=1`, `cam_stats=8` available |
| Sensors | works | Light, motion, gyro, compass and rotation via SLPI; proximity service starts (`prox=1`) but finds no SEE sensor yet |
| Battery / power | works | Level and charging (`munch_charge=1`); optional `lowbatt=1` shutdown guard; `idle_set=1 bt_idle=0` keeps QCA6390 awake |
| Cellular / GPS | partial | X55 single SIM LTE icon, signal, data (`munch_cc_kernel_data=1`), and GPS; calls, SMS, and `munch_dsds=1` pending |
| NFC | partial | NXP SN100 NCI reader (`nfc=2`) and Core NFC service start; physical card read pending |
| Apple ID / Face ID | enabled by default; validation pending | default-on munch Apple ID / iCloud / App Store layer (`APPLEID=1`, opt-out `APPLEID=0`) with locally built `sapd`, locally fetched Apple SAP assets (never committed or shipped in the kit zip) and the GPL-3.0-or-later FairPlay decryptor `munch_fpdec` (per-account credential imported over localhost); kit/device validation pending, so not yet seen working on the phone. Face ID/Secure Enclave not available |
| USB shell | works | `usbsh_fork=1` on by default for non-blocking TCP `-l PORT` connections (`usbsh_fork=0` restores sequential mode) |
| DSU | experimental | Optional Android DSU system image (`start.bat`); requires Android `/data` on `device-mapper` (not tried here; keep-data also needs `CONFIG_HAKIOS_UFS=y`) |
| Dual boot (`boot_a`) | untested | Experimental port from `hakios-alioth` ([../munch-dualboot.md](../munch-dualboot.md), `LOADER_BOOTPART=1`); **not tested on POCO F4 hardware** |

## Differences from `hakios-alioth`

1. **Haptics chip:** POCO F4 uses Awinic AW86927 (`0x9270`), not Redmi K40's AW8697. Only the software gain cap (`haptic_cap`) applies; AW8697 boost tuning (`haptic_bst_vo`) is excluded.
2. **Bluetooth transport:** `munch` uses the Skywalk H4BC transport in `hakios.munch_bt.c` and already answers `0xfd48` in kernel space.
3. **Android kernel reference:** hardware details for POCO F4 are cross-checked against `dumpcode404/xiaomi_sm8250_kernel_e404_fork`.
4. **Device tree / reserved-memory:** `devices/munch/prebuilt/device-tree.dtb` has serial and chip ID zeroed.

## Known gaps

1. Deep system suspend is not implemented yet (`sleep_census=1` reports active wake blockers).
2. Paired-USB iPhone mode (`USB_IPHONE=mux`) freezes the phone and is disabled in kits.
3. AirDrop/AWDL is unsupported on QCA6390 (no monitor mode); use LocalSend over Wi-Fi instead.
4. Lock-screen media panel flicker (MediaRemoteUI) and occasional fast-motion tearing.
5. `cdsp=1` builds but has not been tested on POCO F4 hardware yet.
