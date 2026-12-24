# Munch kernel host tests

Based on xiongnemo/hakios-alioth 90a291f `devices/redmi-k40/hosttests`, with its PSCI and GIC models from the upstream HakiOS workbench. The suite compiles the actual kernel source against a small fake kernel. EPSS, the GIC, the PSCI firmware, the SPMI observer, and time are modeled in memory.

```sh
bash devices/munch/hosttests/run.sh --worktree
bash devices/munch/hosttests/run.sh --worktree psci_sleep_test
bash devices/munch/hosttests/run.sh --worktree --mutations
```

Without `--worktree`, the runner reads the kernel sources from `HEAD`. Use `--rev REV` to select another commit. The runner needs Bash, Git, a C and C++ compiler, and `timeout`. Mutation checks also use Python 3. It builds in a temporary directory and applies AddressSanitizer and UndefinedBehaviorSanitizer when available. `CC` and `CXX` select the compilers. `HOSTTESTS_VERBOSE=1` prints simulated kernel messages as they arrive. `HOSTTESTS_SECONDS` sets the timeout for each scenario.

| Test | Coverage |
| --- | --- |
| `psci_sleep_test` | CPU_OFF and the sleep token, keeping shared interrupts enabled, bounded wait for secondaries, late refusal, virtual timer cadence, power-key and VBUS wake, wake deadline, test timer, missing key reads, loader stop, watchdog timing, and the SYSTEM_OFF / SYSTEM_RESET calls. |
| `gic_v3_irq_test` | Per-core shutdown and CPU_ON reinitialization, priority masking, SPI bounds, extended interrupt IDs, distributor mapping and SGI affinity. |
| `buttons_test` | PM8150 PON and GPIO6 plus PM8150B USB input through the SPMI observer. Checks short and sustained read failures, debounce after recovery, a completed wake press, and read-only wake-source polling. |
| `cpufreq_sleep_test` | Opt-in through `syssleep=1` with `cpufreq=1`, CPU-frequency vote save and restore for shared and per-core EPSS registers, and the lowest permitted Munch row. |
| `lowbatt_test` | `drivers/power/hakios.lowbatt.c`: `lowbatt=1` (off by default). Readings handed in as the battery drivers hand them (SOC, mV, battery seen, charger 1 / 0 / -1 not read): off without the boot-arg, 0 % in 2 readings in a row, voltage under `lowbatt_mv` in `lowbatt_reads` readings, charger there or not read starts both counts again, single bad or failed voltage reads ignored, missing battery ignored, starts once; the shutdown thread puts the panel off then asks `reboot_kernel(RB_HALT)`; the guard waits `lowbatt_force_s`, syncs the data volume and calls `loader_return()`; `lowbatt_off=0` ends in the loader; `lowbatt_test=1` / `=N` pretends low readings from 60 s / N s with the charger still as read. In `psci_sleep_test`: `psci_smp_system_off()` / `_reset()` ask for 0x84000008 / 0x84000009 and return refusals. |
| `battery_time_test` | Default off, unplugged and charging estimates, reset on charger or clock change, warm-up, minimum current, unavailable data, bounds, and the microamp averaging fix. |
| `fb_compose_test` | `xnu/files/iokit/Kernel/MiniFBCompose.h`: `fb_compose=1` (12-21), included by `xnu/files/iokit/Kernel/MiniIOMobileFramebuffer.cpp`. **Two whole-display layers in one pass** (CoreAnimation's frame, layer 1, over an app's CAMetalLayer, layer 0) give exactly the pixels of the two passes of `fb_layers_up=1` -- layer 0 scaled onto the panel, then layer 1 scaled and blended over every pixel (`pixel_over()`), written out plainly here from the same arithmetic -- at the phone's sizes (1125 x 2436 on 1080 x 2400, bilinear and nearest neighbour) with the AssistiveTouch dot, the home bar and one-pixel specks at the edges, and at smaller sizes scaled down, up and not at all with random overlays and an opaque band; every pixel is written (the output is poisoned first). **What a row of layer 1 has to show** (`fbc_scan_row()`): its first and last pixel with any alpha, and opaque exactly when every alpha is 255, for 20000 random rows of 1 to 1200 pixels (colour under alpha 0 too). **Which panel columns take them** (`fbc_reach()`): exactly, nearest neighbour; at most one more on each side, bilinear (a column whose second sample weighs 0: harmless). Bilinear, a speck in the next source row alone is blended in the panel row between; an empty layer 1 leaves every row layer 0's alone; an opaque one gives rows of layer 1 alone, with layer 0 not read at all. |

The mutation runner changes one line in a scratch copy and expects at least one scenario to fail. A live RAM boot is needed to verify the IOKit sleep callbacks, calendar updates, actual PSCI firmware, PMIC and interrupt timing.

The DDR demand test runs the full frequency driver against modeled EPSS, command database and RPMh registers. It exercises idle, CPU, GPU, touch, sleep, wake, runtime control and failed votes. Run `bash devices/munch/hosttests/run.sh --worktree ddr_demand_test` and repeat with `--mutations`. Based on xiongnemo/hakios-alioth 29f29481, itself after lingchenma/hackios-xnu-kernel-umi 32ca205 (devices/redmi-k40/hosttests/README.md).
