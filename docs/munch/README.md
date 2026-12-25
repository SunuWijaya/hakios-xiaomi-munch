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

## Infrared (IR blaster)

POCO F4 (`munch`) shares `xiaomi-sm8250-common.dtsi`'s `ir-spi-led` hardware with Redmi K40 (`alioth`): QUP0 SE2 (`0x988000`, 19.2 MHz, GPIO115-118 with MOSI on GPIO116, dummy regulator, SMMU stream `0x5a3`). `devices/munch/drivers/input/hakios.munch_ir.c` exposes `/dev/hakios-ir` (`bsd/sys/hakios.ir.h`) and `userland/src/irtool.c` sends remote frames and Flipper `.ir` files.

1. `ir=0`: off (no node, no registers touched).
2. `ir=1`: probe and status only (`SEND` returns `EPERM`).
3. `ir=2` (default in `munch_defaults`): send frames via QUP0 SE2 DMA; pins, clock vote, and SMMU slot are restored after every frame and in `hakios_ir_quiesce()`.

Ported from `xiongnemo/hakios-alioth` `4856a66c`, `a6b2f32f`, and `25bbc46c` (MIT). Verified with `python3 devices/munch/hosttests/ir_test.py`; hardware test on POCO F4 pending.
