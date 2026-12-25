# POCO F4 (`munch`) documentation

Device-specific documentation for running iOS 16.5 (`20F66`) on the Xiaomi POCO F4 / Redmi K40S (`munch`, SM8250-AC).

| Document | Contents |
|---|---|
| [status.md](status.md) | Subsystem status, verified defaults, and known hardware differences from `alioth` |
| [wifi-settings.md](wifi-settings.md) | Boot-time Wi-Fi join vs Settings, `wifi_rssi_bounds`, `munch_wifi_autojoin`, `wifi_mimo`, `wifi_ht_ampdu` |
| [../munch-dualboot.md](../munch-dualboot.md) | Experimental untethered `boot_a` dual boot (**untested on POCO F4**; default boot is RAM-only) |
| [../boot-args.md](../boot-args.md) | Complete boot-argument reference grouped by feature |
| [../porting/munch-dsu.md](../porting/munch-dsu.md) | DSU system image and optional HFS+ data area notes |
| [../porting/munch-x55-power.md](../porting/munch-x55-power.md) | SDX55 modem power notes |
| [../../devices/munch/README.md](../../devices/munch/README.md) | Manual build guide and hardware notes |
| [../../devices/munch/kit/README.md](../../devices/munch/kit/README.md) | Bootable kit assembly guide |

## Loader idle reset

When left idle in the USB loader with no command, no transfer progress, and no
kernel running for 10 minutes, `xnuloader` triggers a cold reset back to
Android. Running `fastboot oem idle-reset MIN` adjusts the timeout for the
current loader session (`1` to `240` minutes, or `0` to disable).
