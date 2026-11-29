# Xiaomi POCO F4 (munch, SM8250-AC) for HakiOS

A device package for the kernel in [`oosexgang/hakios-xnu-kernel`](https://github.com/oosexgang/hakios-xnu-kernel), branch `common`
(xnu-12377, Darwin 26 and 27): `board.dts` says what the phone has and where, `soc.dtsi` where its Snapdragon 870's blocks are.
Nothing of the kernel is copied here.

| | |
| --- | --- |
| Device | Xiaomi POCO F4, `munch` (Redmi K40S), 1080 x 2400 command-mode panel |
| SoC | SM8250-AC, `soc.dtsi`; Adreno 650, UFS |
| State | **A first draft of the data. It has never run on a phone.** |

## What was checked, and when (29 November 2026, `common` at `62e09f8`)

| What | Result |
| --- | --- |
| `tools/device.py add` and `tools/boards.py check` | pass (2 boards, 2 SoCs) |
| `tools/boards.py compare munch --dts ...` against the tree the values started from | each value "as in the tree", "not in the tree" or listed below as corrected |
| `tools/boards.py gen`, then `arch/arm64/boot/build.sh` | the loader builds and carries the `munch` platform (placeholder identity: no IPSW was used) |
| UEFI, loader on the phone, kernel, Darwin | **not done** |
| Any driver on the phone | **not done** |

## Where the values come from

The tree `tools/boards.py new` read is the one carried by the reference port,
[Akhdaa/hakios-xiaomi-munch](https://github.com/Akhdaa/hakios-xiaomi-munch) (`devices/munch/prebuilt/device-tree.dtb`):
another person's phone, with its `/chosen` node removed before use. It is a UEFI-side tree, so it lists the panels of a whole
reference board instead of the one this phone has. Every value is therefore to be compared with **your** phone
(`adb shell cat /sys/firmware/fdt`, then `tools/boards.py compare munch --dts phone.dts`; that file stays out of git).

| Section | Source |
| --- | --- |
| `soc.dtsi` blocks (GIC, RSC, SMEM, SMMU, SPMI, TSENS, UFS, EPSS ...) | the tree; the SMEM, RSC, SMMU and IPCC addresses also match the reference's `soc.args` |
| `clocks { }` offsets | `dispcc-mdss-ahb-cbcr` 0x2080 and `dispcc-mdss-gdscr` 0x3000 read from Linux's `dispcc-sm8250.c`; `gcc-disp-ahb-cbcr` 0x0b00c from the table of clocks in Linux's `gcc-sm8250.c`, not yet checked against the vendor's `gcc-kona.c` |
| `touch { }` | tree (engine 0x990000, GPIO 39 and 33); clocks from `tools/qupclocks.py` on Linux's `gcc-sm8250.c`; pins and the two supplies from the reference's `hakios.munch_touch.c` |
| `haptic { }` | the reference's `hakios.haptic.c` (serial engine 15, GPIO 44/45, reset 130, interrupt 129; calibration 0x3e is that phone's motor); reset and interrupt agree with the tree |
| `backlight { }` | the reference's `hakios.munch_panel.c`: DCS 0x51, two bytes, high byte first, 1 to 2047 |
| `uefi { }`, `loader { }` | the reference's `devices/munch/uefi/image.conf` (FD at 0x9FC00000, 0x300000) and its framebuffer at 0x9c000000 |
| `thermal { }`, `rtc { }` | the lowest rows of the reference's frequency tables as floors (a placeholder); the PM8150's RTC at 0x060 |

## Corrections to what the tool wrote

- Power key: the tool took the PMXPRAIRIE's power-on block (`0x808`), which belongs to the modem's PMIC. It is the PM8150's: `0x008`.
- Backlight: the tool took the first of 45 panels in the tree (a WQHD one). The values are the reference's for this phone.
- CPU frequency: the tree and the reference both say EPSS (`qcom,cpufreq-hw-epss`, three groups at 0x18591000), so `cpufreq { }` keeps the EPSS
  default. `common`'s `Documentation/chipsets.md` lists the SM8250 under the older OSM block; do not follow that for this phone.

## Guesses, to be settled on the phone

- `platform { io-base io-size }` (0x00100000, 0x3ff00000): chosen to cover the peripherals the package uses; the reference does not use them.
- `touch { bus-pins }`: the order MISO, MOSI, clock, chip select is the template's.
- `thermal { floor-mhz }`, `haptic { f0-calibration }`: placeholders, see above.
- `features` is empty on purpose: list a feature only once its driver has been seen to work here.

## What `common` does not have for this phone

The package is only the data. These need driver code, moved from the reference port: the Adreno 650 (`common`'s `adreno.c` handles the
A660 family), the audio DSP and TFA9874 speakers, the battery gauge and charger, the PM8150L flashlight, the QCA6390 Wi-Fi on PCIe,
the sensor DSP, the camera and the X55 modem. `adsp { }` is left commented out for that reason.

## What a boot needs besides this package

The phone's own UEFI build (Mu-Silicium for munch, with the drivers extracted from your phone), the firmware pulled from your phone,
and an IPSW of your own. None of them is here, and none ever should be. `BUILDING.md` has the commands.

## Credits

[HakiOS](https://github.com/oosexgang/hakios-xnu-kernel) for the kernel and the package format;
[Akhdaa/hakios-xiaomi-munch](https://github.com/Akhdaa/hakios-xiaomi-munch) for the munch values and the driver notes they were taken from;
Linux's clock drivers for the offsets. No licence file is added: choose one before others reuse this.
