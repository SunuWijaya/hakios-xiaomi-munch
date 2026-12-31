# Boot-arguments

Made by `tools/boot-args.py --markdown`; CI fails if it is out of date with the source (`tools/boot-args.py --check`).

Every argument that the kernel, the loader or user space of this port reads, and which file reads it. **985 arguments**: 722 read by the kernel, 43 by the loader, 288 by user space (one is read in more than one place).

## Defaults on POCO F4 (`munch`)

The kernel applies `munch_defaults` (`pexpert/gen/bootargs.c`) whenever a key is absent from the command line, matching `xiongnemo/hakios-alioth`'s settled daily set (`cpus=7`, `munch_bt=4`, `panel_hz=120 fb_hz=120 fb_back=1`, `idle_set=1 bt_idle=0 amp_lead_ms=40`, `ir=2`). Any key set in `settings.txt` overrides the package command line at boot without rebuilding.

Layers: **K** the kernel, **L** the loader, **U** user space (through `sysctl kern.bootargs`). Metal reference: [Metal on the Adreno](reference/metal.md#boot-arguments).

## Fewer wakeups, idle and power

| Boot-arg | Default | What it does |
|---|---|---|
| `idle_set` | 1 (munch_defaults) | 1 enables the measured idle polling intervals (glink, wifi, sound, mdm, haptic, net, mic, torch, and bt_idle). Use idle_set=1 bt_idle=0 on POCO F4 to keep QCA6390 Bluetooth awake. |
| `bt_idle` | 0 (munch_defaults) | Bluetooth UART worker nap interval in ms while the controller sleeps (IBS). Keep 0 on POCO F4 if QCA6390 fails to acknowledge in-band wake. |
| `gov_idle` | 100 (munch_defaults) | CPU governor idle look interval in ms while cores rest at the lowest OPP. |
| `gov_idle_pct` | 30 | CPU load threshold (10-90%) below which the governor may take idle waits. |
| `gov_why` | 1 | Report why the CPU governor could not take an idle wait. Set 0 to suppress the report. |
| `cpufreq_hwtop` | 1 | 1 caps each CPU group's frequency table at the clock read back from hardware (fixes inflated average MHz reports). |
| `thermal_hold` | 5 | Seconds (0-60) to hold a thermal limit before stepping back up. |
| `sleep_clock` | 1 (with syssleep=1) | 0 keeps CPU clocks unchanged during system sleep. |
| `sleep_census` | 0 | 1 logs which drivers keep the phone awake while the screen is off. |
| `lowbatt` | 1 | 1 enables clean shutdown when battery voltage/SoC runs critically low without a charger. |
| `lowbatt_off` | 0 | With lowbatt=1: 1 powers off via PSCI SYSTEM_OFF, 0 returns to the loader so logs stay fetchable over USB. |
| `lowbatt_mv` | 3400 | Voltage threshold in mV for low-battery shutdown. |
| `lowbatt_reads` | 3 | Consecutive low-voltage readings required before shutdown. |
| `lowbatt_force_s` | 60 | Maximum seconds to wait for clean shutdown before forcing halt. |
| `lowbatt_test` | 0 | With lowbatt=1: simulates low battery after 60 s (or N s if N >= 2). |
| `ddr_demand` | 0 | 1 adjusts display-on MC0/SH0 memory votes to GPU/CPU load and touch input (requires cpufreq=1 and ddr=2). |
| `ddr_low` | 1024 | Idle display-on memory vote while ddr_demand=1. |
| `ddr_hold_ms` | 2000 | Minimum hold time (250-60000 ms) for full memory vote while ddr_demand=1. |
| `ddr_cpu_pct` | 70 | Busiest core load (10-100%) that requests full memory bandwidth while ddr_demand=1. |
| `keys_dark_ms` | 20 | Poll side/volume buttons every 20-100 ms while the panel is blanked. |
| `logsave_dark_ms` | 100 | Poll console logs every 200-2000 ms while the panel is blanked. |
| `sensor_dark` | 0 | 1 samples orientation and light once per second while blanked. |
| `wifi_ps_dark` | 0 | 1 enables Wi-Fi station power save while the panel is blanked. |
| `touch_dark_stop` | 0 | 1 pauses FT3658U reads while blanked and touch detection is disabled. |
| `usb_idle_ms` | 1 | Poll device-side USB every 5-200 ms while detached. |
| `blk_wfe` | 0 | 1 uses WFE in the loader's block mailbox loop. |

## Display, refresh rate and touch

| Boot-arg | Default | What it does |
|---|---|---|
| `panel_hz` | 120 (kit) | Hardware OLED panel refresh rate (0, 60, 90, 120 Hz). Keep matched with fb_hz. |
| `fb_hz` | 120 (kit) | CoreAnimation / software VSync rate (60, 90, 120 Hz). Keep matched with panel_hz. |
| `fb_back` | 1 (90/120 Hz kit) | 1 reserves an EFI RAM back-buffer for tear-free CPU-composited flips on TE (munch-specific; 0 uses single buffer). |
| `fb_direct` | 1 | 1 scans out matching CoreAnimation IOSurfaces directly. |
| `fb_compose` | 1 | 1 blends two whole-display layers in a single CPU pass. |
| `fb_layers_up` | 0 | Raise the framebuffer's maximum composited layer count. |
| `fr_min` | 120 | Raise UIKit frame-rate request ceilings to at least N fps (e.g. 120). |
| `disp_census` | 0 | 1 logs frame delivery while the panel sleeps and measures wake time. |
| `disp_off_ar` | 0 | 1 pauses display autorefresh while the panel sleeps. |
| `dt_buttons` | 1 | 0 suppresses the loader's buttons and multi-touch nodes on Munch. |
| `tap_to_wake` | 1 | 0 seeds Tap to Wake off, 1 retains iOS default. |
| `touch_wake` | 3 | 0 disables wake, 1 single tap, 2 double tap, 3 follows iOS Tap to Wake setting. |
| `touch_crc0` | 0 | 1 accepts complete zero-CRC FT3658U frames; 2 also accepts shifted/idle-tail frames. |
| `touch_skip_zero` | 0 | 1 ignores empty all-zero touch slots on replacement screens. |
| `touch_dummy` | 3 | Override SPI dummy byte count in FT3658U report reads. |
| `touch_read_ctrl` | 0xA0 | Override FT3658U report read control byte (0x80 reads without CRC). |
| `ipad_ui` | 0 | 1 loads `libhakios.ipad.dylib` in SpringBoard for iPadOS 16.5 Status Bar, Floating Dock, Medusa (Split View & Slide Over), Home Screen rotation, and iPhone-only app guard without changing global device identity. |
| `ipad_status` | `ipad_ui` | Status bar provider override: 0 off, 1 `_UIStatusBarVisualProvider_Pad`, 2 `_Pad_ForcedCellular`, 3 `_Pad_ForcedNoCell`. Skips `Split1080`/`Split1125` fallback when nonzero. |
| `ipad_dock` | `ipad_ui` | 1 enables `SBFloatingDockController` Floating Dock. |
| `ipad_medusa` | `ipad_ui` | 1 enables Medusa (`medusaCapabilities = 2`) with iPhone-only compatibility guard (`UIDeviceFamily = [1]` and protected apps stay full-screen). |
| `ipad_rotate` | `ipad_ui \|\| ipad_dock` | 1 enables Home Screen UIKit rotation (style 2). |
| `ipad_dock_inset_p` | 0 | Override portrait Home Screen bottom layout inset (points, 1–200) to avoid Floating Dock overlap. |
| `ipad_dock_inset_l` | 0 | Override landscape Home Screen bottom layout inset (points, 1–200). |
| `ipad_debug` | 0 | 1 logs hooked `20F66` addresses and app `UIDeviceFamily` classifications. |

## GPU and Metal

| Boot-arg | Default | What it does |
|---|---|---|
| `gpu_opp` | 1 | 1 enables full Adreno A650 OPP frequency table (305-670 MHz). |
| `gpu_acd` | 0 | 1 enables Adreno ACD (Adaptive Clock Distribution). |
| `gpu_hwcg` | 0 | 1 enables A650 hardware clock gating registers (test road). |
| `gpu_rail_top` | 0 | 1 caps/votes GPU rail at its top corner. |
| `gpugov_pending` | 1 | 0 restores the old GPU governor idle rule (ignores in-flight GPU work). |
| `gpu_hang_forgive` | 1 | 0 refuses an app permanently after its first GPU hang; 1 lets it continue after reset (once per minute). |
| `gpu_hang_s` | 2 | Seconds (1-120) before the hang watchdog resets a stalled GPU. |
| `gpu_switch_wait` | 1 | 0 restores the 500 ms cap when switching GPU page tables between active apps. |
| `gl_wrap_once` | 1 | 1 hashes static CGImage-backed IOSurfaces once instead of every frame. |
| `appgl_bundle` | 1 | 0 disables fallback OpenGLES bundle/symbol lookup for app GL. |
| `ca_metal` | 0 | 1 enables the experimental CoreAnimation Metal compositor in backboardd. |
| `ca_frames` | 0 | Log CoreAnimation Metal frame statistics. |
| `ca_metal_watchdog` | 0 | Watchdog for stalled CoreAnimation Metal frames. |
| `ca_metal_ycbcr` | 0 | Enable YCbCr Metal texture handling in CoreAnimation. |
| `metal_plugin` | Maps only | Metal discovery plug-in: on for Apple Maps by default; 1 enables all allowed apps, 0 disables. |
| `metal_procs` | (list) | Override process allowlist for the Metal plug-in. |
| `metal_fp_contract` | 0 | 1 enables floating-point contraction in Metal shaders. |
| `metal_memoryless` | 1 | 0 disables the Metal memoryless render-target capability. |
| `metal_memoryless_pool` | 0 | 1 pools memoryless Metal textures across passes. |
| `metal_tile_unresolve` | 1 | 0 disables tile unresolve for multisample Metal textures. |
| `metal_pred_max` | 0 | Max NIR instructions for predicating divergent if-arms (0 = Mesa default; e.g. 16 branches wider arms). |
| `metal_zonly_sysmem` | 0 | 1 renders large depth-only shadow passes in sysmem instead of tiles. |
| `metal_fs_dbl_max` | 0 | Max vec4 register footprint (2-1024) for 128-thread fragment waves. |
| `metal_ir3_stats` | 0 | 1 prints per-shader ir3 compile/cache statistics to the console. |
| `metal_draw_mark` | 0 | 1 writes per-draw progress marks for GPU hang captures. |
| `metal_fncache_keep` | 0 | Keep compiled Metal function cache entries longer. |
| `gpu_umem` | 1 | 1 (or K KB when K > 1) allocates large GPU buffers in the program's own task memory instead of the kernel data range; 0 disables. |

## Wi-Fi and Cellular

| Boot-arg | Default | What it does |
|---|---|---|
| `wifi_file` | 1 | 1 joins /redwood/fw/network automatically at boot; 0 waits for Settings > Wi-Fi. |
| `wifi_rssi_event` | 1 | 1 sends APPLE80211_M_RSSI_CHANGED on link-up and every 5 s (keeps status bar Wi-Fi bars accurate). |
| `wifi_rssi_bounds` | 1 | 1 answers wifid's RSSI_BOUNDS (106) request so auto-join accepts known networks. |
| `munch_wifi_autojoin` | 1 | 1 enables hk_wifijoin to re-associate known networks through wifid. |
| `wifi_leave_quiet` | 0 | 1 suppresses link-down when a Wi-Fi leave finds no active link. |
| `wifi_he` | 1 | 0 disables Wi-Fi 6 (HE) capability advertisement on Munch. |
| `wifi_answers` | 1 | 0 refuses optional wifid SET_PROPERTY (383) and COUNTRY_CODE (51) requests. |
| `wifi_off_wait` | 300 | Milliseconds (1-10000) to wait for firmware reply on Wi-Fi off. |
| `wifi_mimo` | 1 | 1 enables 2-stream Wi-Fi SMPS (MIMO) capability. |
| `wifi_ht_ampdu` | 3 | HT A-MPDU length factor (1-3: 16, 32, 64 KB; 0 keeps driver default). |
| `wifi_irq` | 0 | 1 uses Wi-Fi radio interrupts instead of 100 ms ring polling. |
| `munch_wifi_irq` | 0 | 2 enables MHI IRQ vectors 0-2 to wake the QRTR poller. |
| `munch_cell` | 0 (kit: 1) | 1 turns on the tested cellular profile (SIM, signal, SMS, calls, airplane mode, NV guard) on the X55. |
| `munch_dsds` | 0 | 1 enables dual SIM (DSDS shim and second slot); 2 also logs label probes. |
| `munch_cc_trace` | 0 | 1 logs CommCenter XPC request names and reply shapes (never values). |
| `airplane` | 0 | 1 starts iOS in airplane mode with Wi-Fi kept on. |
| `bb_state` | 0 | 1 publishes IOKit bootstage and BasebandState for the alternate X55 CommCenter bridge. |
| `cc_d22` | 1 | 0 leaves CommCenter's hardware configuration getter alone instead of answering D22/D53g. |

## Camera and Compute DSP

| Boot-arg | Default | What it does |
|---|---|---|
| `cam_noprimary` | 1 | 0 re-enables primary capture rect modification in mediaserverd. |
| `cam_bigout` | 1 | 1-30 scales matching Photo-format video data output from preview every Nth frame; 0 turns off. |
| `cam_graphlog` | 0 | 1 logs capture graph output destinations, sizes, pixel formats and latency. |
| `cam_layerlog` | 0 | 1 traces preview layer notifications, image queue slots and sizes. |
| `cam_nofence` | 0 | 1 disables fence support in the mediaserverd preview image queue sink. |
| `cam_sinklog` | 0 | 1 traces preview sink enqueue attempts, primary rect and first displayed frame. |
| `cdsp` | 0 | 1 runs the six compute DSP checks after root mount. |
| `board_pil_cdsp` | 0x87800000 | Physical base of the cDSP firmware carveout. |
| `board_pil_cdsp_size` | 0x01400000 | Size of the cDSP firmware carveout in bytes. |
| `cdsp_again` | 0 | 1 retries startup even if a previously running DSP did not acknowledge stop. |
| `cdsp_cached` | 0 | 1 makes process memory and apps_mem heap pages cacheable and inner-shareable. |
| `cdsp_call_ms` | 5000 | FastRPC call timeout in milliseconds (100-60000). |
| `cdsp_calls` | 100 | Number of timed INFO round trips in check 4 (1-1000). |
| `cdsp_cb_mask` | 0x460 | SMMU stream match mask (0 requests exact match). |
| `cdsp_cb_sid` | 0x1001 | SMMU stream ID for the compute context. |
| `cdsp_create_in` | 6 | Number of FastRPC INIT_CREATE inputs (4 for mainline Linux layout). |
| `cdsp_cx` | 384 | CX rail corner requested during bring-up (0 skips the vote). |
| `cdsp_delay` | 0 | Delay startup after root mount by 1-600 seconds. |
| `cdsp_fd100` | 0 | 1 starts apps_std file numbers at 100 instead of 0. |
| `cdsp_initmem_mb` | 4 | Initial unsigned process memory in MiB (1-16). |
| `cdsp_ipcc` | 0 | 1 enables cDSP IPCC doorbells. |
| `cdsp_listen` | 1 | Seconds to listen for QRTR services during link bring-up. |
| `cdsp_map_align` | 1 | Align DSP mappings (0: 4 KiB, 1: all, 2: process memory, 3: apps_mem). |
| `cdsp_msgd` | 0 | Enable unsigned shell FARF log (1 uses 0x1f001f, or custom mask). |
| `cdsp_pause` | 500 | Milliseconds to pause after each new step is announced. |
| `cdsp_quiet` | 0 | 1 sends only summaries to the loader log during checks. |
| `cdsp_stage` | 6 | Stop after check 1-6 and shut down the DSP. |
| `cdsp_uri` | hvx | Select calc to test calculator skel at check 4 and stop. |
| `cdsp_vadsp32` | 0 | 1 returns only low 32 bits of apps_mem DSP address. |
| `cdsp_vapps` | 0 | 1 includes host address in apps_mem heap replies. |
| `cdsp_wait` | 5 | Seconds to wait for the DSP ready indication. |

## Audio, Haptics, NFC and Sensors

| Boot-arg | Default | What it does |
|---|---|---|
| `amp_lead_ms` | 40 (munch_defaults) | Hold sound start back N ms (0-200) while TFA9874 amplifiers wake so clicks are not clipped. |
| `haptic_bst_ignore` | 0 | 1 plays through a boost short-circuit flag alone instead of resetting the haptic chip. |
| `haptic_trim` | stock | Override the Munch AW86927 resonance trim (0-63). |
| `haptic_cap` | stock (0x80) | Software cap for AW86927 service gain (1-0x80, clamped to stock). Alioth haptic_bst_vo is AW8697-only and not used on POCO F4. |
| `bt_rpa` | 0 | 1 sets LE random address before LE Create Connection (safe no-op on munch Skywalk H4BC). |
| `bt_trace` | 0 | 1 logs bluetoothd HCI/SMP traffic (safe no-op on munch Skywalk H4BC). |
| `bt_hid_test` | 0 | 1 injects test Bluetooth keyboard/mouse events when bt_hid is active. |
| `nfc` | 0 (kit: 2) | 0 disables NFC, 1 runs NCI handshake, 2 starts the reader. |
| `corenfc` | 1 (with nfc=2) | 0 disables the Core NFC service. |
| `corenfc_ndef` | 0 | 1 enables Core NFC NDEF reader sessions (requires nfc=2). |
| `nfc_poll_v` | 0 | 1 adds diagnostic NFC-V polling with nfc=2. |
| `prox` | 1 | 1 enables SEE proximity and HID proximity if available. |
| `ir` | 2 | IR blaster on QUP0 SE2 (GPIO116, /dev/hakios-ir): 0 off, 1 probe/status only, 2 send frames via SE DMA. |

## Storage, DSU and USB

| Boot-arg | Default | What it does |
|---|---|---|
| `dsu_boot` | 0 | 1 loads a plaintext DSU system into RAM for an explicit one-shot boot. |
| `dsu_data` | 0 | 1 keeps /private/var on DSU HFS+, 2 uses the DSU archive (requires verified DSU map). |
| `dsu_newfs` | 0 | 1 permits first-time formatting of a newly claimed DSU HFS+ data area. |
| `var_hfs_new` | 0 | 1 permits DSU HFS+ formatting when the first block is empty. |
| `sysapps_rescan` | 0 | 1 rescans and re-registers /Applications/*.app when the system image changes on a kept data volume; 2 rescans every boot. |
| `fpd_hfs` | 1 | 0 disables File Provider eligibility for the Munch RAM or HFS+ data volume. |
| `hfs_fpfs` | 1 | 0 disables HFS+ and RAM sync-root compatibility and neutral VFS read replies. |
| `usb_hsphy` | 0 | 1 reads USB HS PHY tuning; 2 also votes on its existing rail. |
| `usb_live` | 0 | 1 publishes USB volumes as separate Files locations (build with LIVEFS=1). |
| `usb_syslog` | 0 | Stream live kernel messages and report Wi-Fi IPv4 over paired USB (usb=3). |
| `usbmsc_quiet` | 0 | 1 delays commands after attach and reduces health-check traffic. |
| `otg_fast_ms` | 250 | Sample USB host faults every 2-100 ms. |

## System and Diagnostics

| Boot-arg | Default | What it does |
|---|---|---|
| `lang` | (unset) | Seed RAM preferences before launchd (e.g. zh-Hans, zh-Hant). |
| `logsave` | 1 | 0 disables capturing the console into RAM-backed /private/var/log/hakios. |
| `logsave_rotate` | 4 | Rotate logs at N MiB and compress closed segments (0: one file per boot). |
| `loader_return_wall` | 0 | 1 counts loader_return_after on CNTVCT_EL0 so sleep still counts toward the deadline. |
| `lsd_hrn` | 1 | 0 leaves +[LSHRNSupport deviceConfiguredForHRN] unpatched. |
| `mad_eap` | 0 | 1 makes the 802.1X client's MobileActivation query return unavailable immediately. |
| `mad_fast` | 1 | 0 disables the immediate unactivated identity reply to apsd. |
| `iokit_miss` | 1 | 0 suppresses the bounded IOKit missing-provider class census. |
| `surf_events` | 0 | 1 enables MiniIOSurface shared events and listener delivery. |
| `state_shaders` | 1 | 1 saves compiled shaders and Metal translations inside saved app states. |

## Complete source catalogue

### GPU and display (211)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `adreno` | K | `hakios.adreno.c` | `CONFIG_ADRENO` |  |  |
| `adreno_blind` | K | `hakios.adreno.c` | `CONFIG_ADRENO_BLIND` |  |  |
| `adreno_dirty` | K | `hakios.adreno.c` | `CONFIG_ADRENO_DIRTY` |  |  |
| `adreno_fine` | K | `hakios.adreno.c` | `CONFIG_ADRENO_FINE` |  | the newest step waits like that before every single access |
| `adreno_keep` | K | `hakios.adreno.c` | `CONFIG_ADRENO_KEEP` |  |  |
| `adreno_only` | K | `hakios.adreno.c` | `CONFIG_ADRENO_ONLY` |  | step K alone (what steps 6 to 10 need, they check for themselves: within one session of the loader, power and clocks stay as an earlier run left them) |
| `adreno_pause` | K | `hakios.adreno.c` | `CONFIG_ADRENO_PAUSE` |  | how long the newest step waits after announcing a group of accesses (default 2200) |
| `adreno_return` | K | `hakios.adreno.c` | `CONFIG_ADRENO_RETURN` |  | when all is over, go back to the loader instead of starting the system |
| `adreno_skip` | K | `hakios.adreno.c` | `CONFIG_ADRENO_SKIP` |  | leave out the steps whose bits are set (bit 2 = step 2) |
| `adreno_speed` | K | `hakios.adreno.c` | `CONFIG_ADRENO_SPEED` |  | step 17 asks the GMU for the 3D core's Nth speed: 1 315 MHz, 2 450 MHz, 3 550 MHz (the default: the most this phone's GPU is rated for) |
| `adreno_stale_clocks` | K | `hakios.adreno.c` | `CONFIG_ADRENO_STALE_CLOCKS` |  | Check clocks before warm GPU teardown (default 0) |
| `adreno_stream1` | K | `hakios.adreno.c` | `CONFIG_ADRENO_STREAM1` |  | step 18 leaves the core's second stream out (0) or gives it an empty context of its own (2): what the SMMU then records shows what the core |
| `adreno_watch` | K | `hakios.adreno.c` | `CONFIG_ADRENO_WATCH` |  | after the last step, say once a second for S seconds (default 20) that the machine is still alive, and what was written last |
| `appgl_discard` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_DISCARD` |  | all of it passed on. |
| `appgl_errors` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_ERRORS` |  | the first 60 errors logged, with the call (the application no longer gets them) |
| `appgl_finish` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_FINISH` |  |  |
| `appgl_fps` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_FPS` |  |  |
| `appgl_mark` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_MARK` |  | a square 8 pixels further on in every frame, cleared into the copy -- a picture that stands still |
| `appgl_seed` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_SEED` |  |  |
| `appgl_sum` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_SUM` |  | once a second what the frame holds (a sum over a sparse sample), to tell a frame that does |
| `appgl_surfaces` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_SURFACES` |  |  |
| `appgl_wait_ms` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WAIT_MS` |  |  |
| `appgl_watch` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WATCH` |  |  |
| `appgl_way` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WAY` |  |  |
| `appgl_ways` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WAYS` |  |  |
| `bl_auto_pct` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_BL_AUTO_PCT` |  |  |
| `bl_dim_ms` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_BL_DIM_MS` |  |  |
| `bl_panel_dim` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_BL_PANEL_DIM` |  |  |
| `board_pil_gpu` | K | `hakios.adreno.c` | `CONFIG_BOARD_PIL_GPU` |  |  |
| `board_pil_gpu_size` | K | `hakios.adreno.c` | `CONFIG_BOARD_PIL_GPU_SIZE` |  |  |
| `ddr_vote` | K | `hakios.cpufreq.c`, `munch_dsi.c` | `CONFIG_DDR_VOTE` |  | MC0 and SH0 bandwidth vote for the CPU and 400 MHz MDP paths (default 16383, 0 skips) |
| `disp_census` | K | `munch_dsi.c` | `CONFIG_DISP_CENSUS` |  | 1 logs frame delivery while the panel sleeps and measures wake time. |
| `disp_off_ar` | K | `munch_dsi.c` | `CONFIG_DISP_OFF_AR` |  | 1 pauses display autorefresh while the panel sleeps. |
| `display_probe` | K | `hakios.adreno.c` | `CONFIG_DISPLAY_PROBE` |  | before any step: read what the firmware left the display controller doing (display_probe() below; two clocks are turned on, nothing else written) |
| `fb_applayer` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_APPLAYER` |  |  |
| `fb_back` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_BACK` |  | 1 reserves an EFI RAM back-buffer for tear-free CPU-composited flips on TE (munch-specific; 0 uses single buffer). |
| `fb_backlight` | KU | `MiniIOMobileFramebuffer.cpp`, `inject.c`, `inject_sb.c`, `munch_dsi.c` | `CONFIG_FB_BACKLIGHT` |  |  |
| `fb_beam` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_BEAM` |  | frames written to the panel's memory whenever their beat comes, as before |
| `fb_beat` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_BEAT` |  |  |
| `fb_bind` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_BIND` |  | bind the first three helpers to XNU CPUs 1-3 when they are online |
| `fb_ca_hz` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CA_HZ` |  | the refresh rate told to CoreAnimation (IOMFBDisplayRefresh) when it is not to be fb_hz's |
| `fb_clear_sync` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CLEAR_SYNC` |  | compose a cleared layer on black before publishing the remaining layers (default 0) |
| `fb_cmd_sync` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CMD_SYNC` |  | stage single-buffer Munch composition and wait for a command-mode copy window (default 0) |
| `fb_color` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_COLOR` |  | iOS color transforms on Munch. If the PCC probe fails, use composition. fb_color=2 forces composition. |
| `fb_compose` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_COMPOSE` |  | 1 blends two whole-display layers in a single CPU pass. |
| `fb_corner` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CORNER` |  |  |
| `fb_diff` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_DIFF` |  | which pixels of the panel each frame changed (it costs: the panel's memory is slow to read) |
| `fb_direct` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_DIRECT` |  | 1 scans out matching CoreAnimation IOSurfaces directly. |
| `fb_direct_use` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_DIRECT_USE` |  |  |
| `fb_filter` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_FILTER` |  | the picture is scaled to the panel nearest neighbour, as it once was |
| `fb_hole` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HOLE` |  |  |
| `fb_hole_x` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HOLE_X` |  |  |
| `fb_hole_y` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HOLE_Y` |  |  |
| `fb_hz` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HZ` |  | CoreAnimation / software VSync rate (60, 90, 120 Hz). Keep matched with panel_hz. |
| `fb_intf` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_INTF` |  | the registers of the display interface the panel is on, for a port |
| `fb_layers_up` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_LAYERS_UP` |  | Raise the framebuffer's maximum composited layer count. |
| `fb_measure` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_MEASURE` |  | how often the panel is really refreshed |
| `fb_night` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_NIGHT` |  | percent of the stage-9 transform, blended with identity in s31.32 |
| `fb_opaque` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_OPAQUE` |  | skip lower layers when a full-screen BGRA top layer samples as opaque |
| `fb_present_lead` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_PRESENT_LEAD` |  |  |
| `fb_present_now` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_PRESENT_NOW` |  |  |
| `fb_pri` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_PRI` |  |  |
| `fb_queue` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_QUEUE` |  |  |
| `fb_rows` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_ROWS` |  | take 48-row chunks dynamically when the job does not use beam timing |
| `fb_scan` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SCAN` |  |  |
| `fb_scan_miss` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SCAN_MISS` |  | log command-mode copy misses and flip timeouts every five seconds of swaps (default 0) |
| `fb_sleep` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SLEEP` |  |  |
| `fb_slots` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_SLOTS` |  |  |
| `fb_slots_more` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_SLOTS_MORE` |  |  |
| `fb_slots_pa` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_SLOTS_PA` |  |  |
| `fb_stats` | K | `MiniIOMobileFramebuffer.cpp`, `hakios.adreno.c` | `CONFIG_FB_STATS` |  | the pacing of the panel, every five seconds in which frames came, as a scanSay line ("fb: ...") |
| `fb_swap_async` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SWAP_ASYNC` |  |  |
| `fb_swap_early` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SWAP_EARLY` |  |  |
| `fb_swap_wait` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SWAP_WAIT` |  |  |
| `fb_threads` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_THREADS` |  |  |
| `fb_vsync` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_VSYNC` |  |  |
| `fb_vsync_dark` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_VSYNC_DARK` |  |  |
| `fb_vsync_lead` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_VSYNC_LEAD` |  |  |
| `fb_yuv` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_YUV` |  | composite 420f and 420v video beneath the other swap layers (default 0) |
| `fbheight` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FBHEIGHT` |  |  |
| `fbscale` | KU | `MiniIOMobileFramebuffer.cpp`, `inject.c` | `CONFIG_FBSCALE` |  | the same 375 x 812 points drawn at two pixels a point instead of three |
| `fbsubtype` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FBSUBTYPE` |  |  |
| `fbtrace` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FBTRACE` |  | log the first N calls of every selector (default 3) |
| `fbwidth` | KU | `MiniIOMobileFramebuffer.cpp`, `inject_sb.c` | `CONFIG_FBWIDTH` |  |  |
| `gl_drawn_seed` | KU | `MiniIOSurface.cpp`, `eagl.c`, `eagl_app.c` | `CONFIG_GL_DRAWN_SEED` |  |  |
| `gl_driver_prio` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GL_DRIVER_PRIO` |  |  |
| `gl_gpu_trace` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_GPU_TRACE` |  | freedreno's GPU timestamps around every render pass of the processes whose name has NAME in it (1: every one) -- Mesa's u_trace "print", only |
| `gl_ir3_threads` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_IR3_THREADS` |  |  |
| `gl_nodefer` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_NODEFER` |  |  |
| `gl_restore_sysmem_draws` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_RESTORE_SYSMEM_DRAWS` |  |  |
| `gl_state_stream` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_STATE_STREAM` |  |  |
| `gl_wrap_once` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GL_WRAP_ONCE` |  | 1 hashes static CGImage-backed IOSurfaces once instead of every frame. |
| `glblit` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLBLIT` |  | the surface's memory, as before |
| `glcensus` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLCENSUS` |  |  |
| `glcheck` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLCHECK` |  |  |
| `glcopy` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLCOPY` |  |  |
| `glearly` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLEARLY` |  |  |
| `glenv` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLENV` |  |  |
| `glfetch` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLFETCH` |  |  |
| `glframes` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLFRAMES` |  |  |
| `glgroup` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLGROUP` |  |  |
| `glnumbers` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLNUMBERS` |  |  |
| `glplain` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPLAIN` |  | leave such draws as they are; 2: also those without a texture; 3: the two with a colour matrix drawn plainly too |
| `glprecision` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPRECISION` |  | as the shaders say. |
| `glprobe` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPROBE` |  |  |
| `glprof` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPROF` |  |  |
| `glprof_thread` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPROF_THREAD` |  |  |
| `glshaders` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHADERS` |  |  |
| `glshow` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHOW` |  | the first texture of that size there is (names are handed out afresh every run) |
| `glshow_part` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHOW_PART` |  |  |
| `glshow_zoom` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHOW_ZOOM` |  |  |
| `glskip` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSKIP` |  | the draws of those programs are left out of the picture, which says what in it is their work |
| `glslow` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSLOW` |  |  |
| `glsync` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSYNC` |  |  |
| `gltargetcopy` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTARGETCOPY` |  | copy render targets back with glReadPixels, but keep source surfaces shared |
| `gltrace` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE` |  |  |
| `gltrace_at` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_AT` |  |  |
| `gltrace_corners` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_CORNERS` |  |  |
| `gltrace_draws` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_DRAWS` |  |  |
| `gltrace_frames` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_FRAMES` |  |  |
| `gltrace_function` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_FUNCTION` |  |  |
| `gltrace_lit` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_LIT` |  |  |
| `gltrace_look` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_LOOK` |  | the pixel a listed draw has left in the middle of itself (the matrix is CoreAnimation's, the last it gave) |
| `gltrace_place` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_PLACE` |  | a line about a draw, if any of its first corners is inside the rectangle (or the rectangle inside them) |
| `gltrace_shaders` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_SHADERS` |  | the text of the shaders the program of a traced draw is made of, the first time that program draws |
| `gltrace_uniforms` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_UNIFORMS` |  | what the program of a traced draw was given, by the names its shaders use (coord_arg, texmat0, ...) |
| `glwait` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLWAIT` |  |  |
| `gpu` | K | `hakios.adreno.c` | `CONFIG_GPU` |  |  |
| `gpu_acd` | K | `hakios.adreno.c` | `CONFIG_GPU_ACD` |  | 1 enables Adreno ACD (Adaptive Clock Distribution). |
| `gpu_anim_floor` | K | `hakios.adreno.c` | `CONFIG_GPU_ANIM_FLOOR` |  | the lowest speed of the 3D core while the UI animates, munch only (0, the default: none) |
| `gpu_cached` | K | `hakios.gpu.cpp` | `CONFIG_GPU_CACHED` |  |  |
| `gpu_dcvs` | K | `hakios.adreno.c` | `CONFIG_GPU_DCVS` |  |  |
| `gpu_exact` | K | `hakios.adreno.c` | `CONFIG_GPU_EXACT` |  |  |
| `gpu_fixes` | K | `hakios.adreno.c` | `CONFIG_GPU_FIXES` |  |  |
| `gpu_hang_forgive` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_FORGIVE` |  | 0 refuses an app permanently after its first GPU hang; 1 lets it continue after reset (once per minute). |
| `gpu_hang_map` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_MAP` |  |  |
| `gpu_hang_s` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_S` |  | Seconds (1-120) before the hang watchdog resets a stalled GPU. |
| `gpu_hang_sp` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_SP` |  |  |
| `gpu_hwcg` | K | `hakios.adreno.c` | `CONFIG_GPU_HWCG` |  | 1 enables A650 hardware clock gating registers (test road). |
| `gpu_inval_scan` | K | `hakios.gpu.cpp` | `CONFIG_GPU_INVAL_SCAN` |  |  |
| `gpu_irq` | K | `hakios.adreno.c` | `CONFIG_GPU_IRQ` |  |  |
| `gpu_keep` | K | `hakios.gpu.cpp` | `CONFIG_GPU_KEEP` |  |  |
| `gpu_ledger` | K | `hakios.gpu.cpp` | `CONFIG_GPU_LEDGER` |  |  |
| `gpu_level` | K | `hakios.adreno.c` | `CONFIG_GPU_LEVEL` |  |  |
| `gpu_log` | K | `hakios.adreno.c` | `CONFIG_GPU_LOG` |  |  |
| `gpu_opp` | K | `hakios.adreno.c` | `CONFIG_GPU_OPP` |  | 1 enables full Adreno A650 OPP frequency table (305-670 MHz). |
| `gpu_perf_s` | K | `hakios.adreno.c` | `CONFIG_GPU_PERF_S` |  |  |
| `gpu_push_gpuonly` | K | `hakios.gpu.cpp` | `CONFIG_GPU_PUSH_GPUONLY` |  |  |
| `gpu_push_ms` | K | `hakios.gpu.cpp` | `CONFIG_GPU_PUSH_MS` |  |  |
| `gpu_push_write` | K | `hakios.gpu.cpp` | `CONFIG_GPU_PUSH_WRITE` |  | naming a surface for writing is no reason by itself |
| `gpu_rail_top` | K | `hakios.adreno.c` | `CONFIG_GPU_RAIL_TOP` |  | 1 caps/votes GPU rail at its top corner. |
| `gpu_recover` | K | `hakios.gpu.cpp` | `CONFIG_GPU_RECOVER` |  |  |
| `gpu_reg` | K | `hakios.adreno.c` | `CONFIG_GPU_REG` |  |  |
| `gpu_ring_switch` | K | `hakios.adreno.c` | `CONFIG_GPU_RING_SWITCH` |  |  |
| `gpu_sleep` | K | `hakios.gpu.cpp` | `CONFIG_GPU_SLEEP` |  |  |
| `gpu_sleep_cx` | K | `hakios.adreno.c` | `CONFIG_GPU_SLEEP_CX` |  |  |
| `gpu_sleep_test` | K | `hakios.adreno.c` | `CONFIG_GPU_SLEEP_TEST` |  |  |
| `gpu_spaces` | K | `hakios.adreno.c` | `CONFIG_GPU_SPACES` |  |  |
| `gpu_switch_wait` | K | `hakios.adreno.c` | `CONFIG_GPU_SWITCH_WAIT` |  | 0 restores the 500 ms cap when switching GPU page tables between active apps. |
| `gpu_test_hang` | K | `hakios.gpu.cpp` | `CONFIG_GPU_TEST_HANG` |  |  |
| `gpu_test_nomem` | K | `hakios.gpu.cpp` | `CONFIG_GPU_TEST_NOMEM` |  |  |
| `gpu_umem` | K | `hakios.gpu.cpp` | `CONFIG_GPU_UMEM` |  | 1 (or K KB when K > 1) allocates large GPU buffers in the program's own task memory instead of the kernel data range; 0 disables. |
| `gpu_wrap` | K | `hakios.gpu.cpp` | `CONFIG_GPU_WRAP` |  |  |
| `gpu_wrap_ms` | K | `hakios.gpu.cpp` | `CONFIG_GPU_WRAP_MS` |  |  |
| `gpugov` | K | `hakios.adreno.c` | `CONFIG_GPUGOV` |  |  |
| `gpugov_down` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_DOWN` |  |  |
| `gpugov_down_ms` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_DOWN_MS` |  |  |
| `gpugov_idle` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_IDLE` |  |  |
| `gpugov_jump` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_JUMP` |  |  |
| `gpugov_pending` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_PENDING` |  | 0 restores the old GPU governor idle rule (ignores in-flight GPU work). |
| `gpugov_touch_ms` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_TOUCH_MS` |  |  |
| `gpugov_up` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_UP` |  |  |
| `hakios_kver` | K | `MiniIOMobileFramebuffer.cpp`, `hakios.version.c` |  | the loader (from the payload's kernel.ver) |  |
| `hdb_screen` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_HDB_SCREEN` |  | allow a root-only RAM snapshot of the latched scan-out source (default 0) |
| `mdp_clk` | K | `munch_dsi.c` | `CONFIG_MDP_CLK` |  | MDP MHz at panel_hz=120 (default 400 after an MMCX vote, 0 keeps the inherited setting) |
| `mesa_cache` | U | `alioth_metal.m`, `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_MESA_CACHE` |  |  |
| `mesa_cache_files` | U | `alioth_metal.m`, `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_MESA_CACHE_FILES` |  |  |
| `metal` | KU | `HakiosMetal.m`, `MiniIOMobileFramebuffer.cpp`, `inject_alioth_metal.c`, `inject_sb.c` | `CONFIG_METAL` |  | only the program metal_test (components/metal/src/metal_test.m): the safe level, for seeing what Metal does with the device |
| `metal_driver` | KU | `MiniIOMobileFramebuffer.cpp`, `inject_alioth_metal.c` | `CONFIG_METAL_DRIVER` |  | Select Alioth app Metal by default or the Hakios accelerator plug-in explicitly |
| `metal_plugin` | KU | `MiniIOMobileFramebuffer.cpp`, `alioth_metal_plugin.m` | `CONFIG_METAL_PLUGIN` |  | Metal discovery plug-in: on for Apple Maps by default; 1 enables all allowed apps, 0 disables. |
| `metal_procs` | KU | `MiniIOMobileFramebuffer.cpp`, `alioth_metal_plugin.m` | `CONFIG_METAL_PROCS` |  | Override process allowlist for the Metal plug-in. |
| `panel` | K | `munch_dsi.c` | `CONFIG_PANEL` |  | inspect the bus clocks and the DSI host registers without writing them |
| `panel_11bit` | K | `munch_dsi.c` | `CONFIG_PANEL_11BIT` |  |  |
| `panel_bl_curve` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_PANEL_BL_CURVE` |  |  |
| `panel_bl_nits` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_PANEL_BL_NITS` |  |  |
| `panel_check` | K | `munch_dsi.c` | `CONFIG_PANEL_CHECK` |  | Skip the 120 Hz clock dump and TE/frame measurement (enabled by default at 120 Hz) |
| `panel_dcs` | K | `munch_dsi.c` | `CONFIG_PANEL_DCS` |  | disable all DCS writes. panel=1 still permits the read-only probe. |
| `panel_hs` | K | `munch_dsi.c` | `CONFIG_PANEL_HS` |  | Send brightness writes in high-speed mode |
| `panel_hz` | K | `hakios.munch_flip.c`, `munch_dsi.c` | `CONFIG_PANEL_HZ` |  | Hardware OLED panel refresh rate (0, 60, 90, 120 Hz). Keep matched with fb_hz. |
| `panel_level` | K | `MiniIOMobileFramebuffer.cpp`, `munch_dsi.c` | `CONFIG_PANEL_LEVEL` |  |  |
| `panel_pause` | K | `munch_dsi.c` | `CONFIG_PANEL_PAUSE` |  | Pause DPU tear check, auto-refresh and DSI during fb_sleep (default 0) |
| `panel_sleep` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_PANEL_SLEEP` |  |  |
| `panel_te120` | K | `munch_dsi.c` | `CONFIG_PANEL_TE120` |  | the tear count at 120 Hz (default 64; 56 = Xiaomi's 7 ms transfer) |
| `rec_mb` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_MB` |  |  |
| `rec_ring` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_RING` |  |  |
| `rec_secs` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_SECS` |  |  |
| `rec_start` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_START` |  |  |
| `rec_step` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_STEP` |  |  |
| `refresh_idle` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REFRESH_IDLE` |  |  |
| `refresh_idle_ms` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REFRESH_IDLE_MS` |  |  |
| `screen_power` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_SCREEN_POWER` |  | Coordinate CPU, GPU and DDR transitions with the Munch panel |
| `surf_clear` | K | `MiniIOSurface.cpp` | `CONFIG_SURF_CLEAR` |  | kept memory is given out as it is (to see what the clearing costs; a surface is then not all zeroes) |
| `surf_events` | K | `MiniIOSurface.cpp` | `CONFIG_SURF_EVENTS` |  | 1 enables MiniIOSurface shared events and listener delivery. |
| `surf_wrap` | K | `MiniIOSurface.cpp` | `CONFIG_SURF_WRAP` |  |  |
| `surftrace` | K | `MiniIOSurface.cpp` | `CONFIG_SURFTRACE` |  | log the first N surfaces created (default 24) |
| `surftrace_of` | K | `MiniIOSurface.cpp` | `CONFIG_SURFTRACE_OF` |  |  |
| `touch_lat` | KU | `HakiosMetalCA.m`, `MiniIOMobileFramebuffer.cpp`, `eagl.c`, `eagl_app.c`, `hakios.goodix.c`, `hakios.gpu.cpp`, `hakios.input.c`, `hakios.munch_touch.c`, `inject.c`, `inject_sb.c` | `CONFIG_TOUCH_LAT` |  | a line for every wait of a program's for the GPU that took a millisecond or more ("tl: f KIND US at US"), for telling apart what holds a frame up |
| `touch_sync` | K | `MiniIOMobileFramebuffer.cpp`, `hakios.input.c` | `CONFIG_TOUCH_SYNC` |  |  |
| `var_store` | KLU | `gl_osmesa.c`, `gl_osmesa_app.c`, `gnss_bootargs.h`, `hakios.munch_x55.c`, `hakios.otg.c`, `init.c`, `inject_np.m`, `inject_ui.c`, `loader.c`, `usbmount.c` | `CONFIG_VAR_STORE` |  |  |
| `vblur` | U | `eagl.c`, `eagl_app.c` | `CONFIG_VBLUR` |  |  |
| `wifi_ps_dark` | K | `munch_dsi.c` | `CONFIG_WIFI_PS_DARK` |  | 1 enables Wi-Fi station power save while the panel is blanked. |

### Security stand-ins (3)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `munch_passcode` | KLU | `GenericARMPE.cpp`, `MiniAppleKeyStore.cpp`, `init.c`, `inject_sb.c`, `loader.c` | `CONFIG_MUNCH_PASSCODE` |  | Enable the session-only keybag on the Munch RAM loader |
| `privs` | K | `kern_minimac.c` | `CONFIG_PRIVS` |  |  |
| `sbx` | K | `kern_minimac.c` | `CONFIG_SBX` |  |  |

### Wi-Fi (56)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `pcie_sid` | K | `hakios.munch_mhi.c`, `hakios.wifi.c` | `CONFIG_PCIE_SID` |  |  |
| `pcie_sid_mask` | K | `hakios.munch_mhi.c`, `hakios.wifi.c` | `CONFIG_PCIE_SID_MASK` |  |  |
| `wifi` | KU | `hakios.wifi.c`, `hk_wifijoin.c` | `CONFIG_WIFI` |  | the whole of it on a thread of its own, so that the system starts meanwhile (the firmware's calibration alone takes seven seconds) |
| `wifi_again` | K | `hakios.wifi.c` | `CONFIG_WIFI_AGAIN` |  | start the DSP although the one before it was shut down without having acknowledged a stop: THAT HAS RESET THE PHONE, twice of two |
| `wifi_answers` | K | `hakios.apple80211.c` | `CONFIG_WIFI_ANSWERS` |  | 0 refuses optional wifid SET_PROPERTY (383) and COUNTRY_CODE (51) requests. |
| `wifi_ask` | K | `hakios.wifi.c` | `CONFIG_WIFI_ASK` |  | step 14 also asks that service a question (its capabilities) and writes down the beginning of an answer |
| `wifi_ba` | K | `lx_80211.c` | `CONFIG_WIFI_BA` | implied by wifi=1 |  |
| `wifi_cal` | K | `hakios.wlfw.c` | `CONFIG_WIFI_CAL` |  |  |
| `wifi_ce_storm` | K | `lx_bus.c` | `CONFIG_WIFI_CE_STORM` |  |  |
| `wifi_dirty` | K | `hakios.wifi.c` | `CONFIG_WIFI_DIRTY` |  |  |
| `wifi_eap_assoc` | K | `hakios.apple80211.c` | `CONFIG_WIFI_EAP_ASSOC` |  |  |
| `wifi_eap_wait` | K | `lx_80211.c` | `CONFIG_WIFI_EAP_WAIT` |  |  |
| `wifi_file` | K | `hakios.wifi.c` | `CONFIG_WIFI_FILE` |  | 1 joins /redwood/fw/network automatically at boot; 0 waits for Settings > Wi-Fi. |
| `wifi_fine` | K | `hakios.wifi.c` | `CONFIG_WIFI_FINE` |  | such a step waits like that before every single write and call |
| `wifi_he` | K | `lx_80211.c` | `CONFIG_WIFI_HE` |  | 0 disables Wi-Fi 6 (HE) capability advertisement on Munch. |
| `wifi_hold` | K | `lx_bus.c` | `CONFIG_WIFI_HOLD` |  |  |
| `wifi_ht_ampdu` | K | `lx_80211.c` | `CONFIG_WIFI_HT_AMPDU` |  | HT A-MPDU length factor (1-3: 16, 32, 64 KB; 0 keeps driver default). |
| `wifi_idle` | K | `hakios.munch_mhi.c`, `hakios.wifi.c`, `lx_base.c`, `lx_bus.c` | `CONFIG_WIFI_IDLE` |  |  |
| `wifi_irq` | K | `lx_bus.c` | `CONFIG_WIFI_IRQ` | implied by wifi=1 | 1 uses Wi-Fi radio interrupts instead of 100 ms ring polling. |
| `wifi_join` | K | `lx_bus.c` | `CONFIG_WIFI_JOIN` |  |  |
| `wifi_keep` | K | `hakios.wifi.c` | `CONFIG_WIFI_KEEP` | implied by wifi=1 | when the steps are over the DSP and the link stay up while the system runs, for whoever uses sys/hakios.qrtr.h; stopped when the run ends |
| `wifi_leave_quiet` | K | `hakios.sta.c` | `CONFIG_WIFI_LEAVE_QUIET` |  | 1 suppresses link-down when a Wi-Fi leave finds no active link. |
| `wifi_listen` | K | `hakios.wifi.c` | `CONFIG_WIFI_LISTEN` |  | how long step 14 waits for the Wi-Fi firmware's service (default 3) |
| `wifi_loud` | K | `hakios.wifi.c` | `CONFIG_WIFI_LOUD` |  |  |
| `wifi_lx` | K | `hakios.wifi.c`, `lx_bus.c` | `CONFIG_WIFI_LX` | implied by wifi=1 (as 2) |  |
| `wifi_lx_step` | K | `lx_base.c` | `CONFIG_WIFI_LX_STEP` |  |  |
| `wifi_mac` | K | `hakios.wifi.c` | `CONFIG_WIFI_MAC` |  | the radio's own address for the driver (hakios_wifi_radio_address() below; xl takes it from a file that is not in the repository) |
| `wifi_mimo` | K | `lx_80211.c` | `CONFIG_WIFI_MIMO` |  | 1 enables 2-stream Wi-Fi SMPS (MIMO) capability. |
| `wifi_mission` | K | `hakios.wlfw.c` | `CONFIG_WIFI_MISSION` |  |  |
| `wifi_mon_ms` | K | `lx_base.c` | `CONFIG_WIFI_MON_MS` |  |  |
| `wifi_new` | K | `hakios.wifi.c` | `CONFIG_WIFI_NEW` |  | steps K and later have not been seen to work (default: the last one) |
| `wifi_off_wait` | K | `lx_bus.c` | `CONFIG_WIFI_OFF_WAIT` |  | Milliseconds (1-10000) to wait for firmware reply on Wi-Fi off. |
| `wifi_pause` | K | `hakios.wifi.c` | `CONFIG_WIFI_PAUSE` |  |  |
| `wifi_predeauth` | K | `lx_80211.c` | `CONFIG_WIFI_PREDEAUTH` |  |  |
| `wifi_quiet` | K | `lx_bus.c` | `CONFIG_WIFI_QUIET` |  |  |
| `wifi_radio_read` | K | `hakios.wifi.c` | `CONFIG_WIFI_RADIO_READ` |  | step 16 does read (2: whatever mode the firmware is in) |
| `wifi_ready` | K | `hakios.wlfw.c` | `CONFIG_WIFI_READY` |  |  |
| `wifi_retry` | K | `hakios.sta.c` | `CONFIG_WIFI_RETRY` |  |  |
| `wifi_return` | K | `hakios.wifi.c` | `CONFIG_WIFI_RETURN` |  | when all is over, go back to the loader instead of starting the system |
| `wifi_rssi_bounds` | K | `hakios.apple80211.c` | `CONFIG_WIFI_RSSI_BOUNDS` |  | 1 answers wifid's RSSI_BOUNDS (106) request so auto-join accepts known networks. |
| `wifi_rssi_event` | K | `hakios.apple80211.c` | `CONFIG_WIFI_RSSI_EVENT` |  | 1 sends APPLE80211_M_RSSI_CHANGED on link-up and every 5 s (keeps status bar Wi-Fi bars accurate). |
| `wifi_rssi_threshold` | K | `hakios.apple80211.c` | `CONFIG_WIFI_RSSI_THRESHOLD` |  |  |
| `wifi_sae` | K | `hakios.apple80211.c`, `lx_80211.c` | `CONFIG_WIFI_SAE` |  |  |
| `wifi_scan` | K | `lx_bus.c` | `CONFIG_WIFI_SCAN` |  |  |
| `wifi_set_root` | K | `hakios.apple80211.c` | `CONFIG_WIFI_SET_ROOT` |  |  |
| `wifi_settings` | K | `hakios.sta.c` | `CONFIG_WIFI_SETTINGS` |  | keep successful Settings selections in RAM and use complete scans (Munch default; 0: legacy) |
| `wifi_smmu` | K | `hakios.wifi.c` | `CONFIG_WIFI_SMMU` | implied by wifi=1 (as 2) | before any step: read what the boot chain has set up in the SMMU for the radio's stream (smmu_look() below; nothing is written) |
| `wifi_station` | K | `lx_bus.c` | `CONFIG_WIFI_STATION` | implied by wifi=1 |  |
| `wifi_step` | K | `hakios.wifi.c` | `CONFIG_WIFI_STEP` |  |  |
| `wifi_test_fail` | K | `hakios.sta.c` | `CONFIG_WIFI_TEST_FAIL` |  |  |
| `wifi_wait` | K | `hakios.wifi.c` | `CONFIG_WIFI_WAIT` |  | how long step 11 watches for the DSP to say that it is up (default 10) |
| `wifi_watch` | K | `hakios.wifi.c` | `CONFIG_WIFI_WATCH` |  |  |
| `wifi_wide` | K | `lx_80211.c` | `CONFIG_WIFI_WIDE` | implied by wifi=1 |  |
| `wifi_wpa3_refuse` | K | `hakios.apple80211.c` | `CONFIG_WIFI_WPA3_REFUSE` |  |  |
| `wifi_wpa_strict` | K | `lx_80211.c` | `CONFIG_WIFI_WPA_STRICT` |  |  |
| `wifi_wq_idle` | K | `hakios.wifi.c`, `lx_base.c` | `CONFIG_WIFI_WQ_IDLE` |  |  |

### Cellular (54)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `cell_ipv4_guard` | K | `hakios.cell.c` | `CONFIG_CELL_IPV4_GUARD` |  | route only IPv4 unicast, validate local DHCP, and refresh changed leases (upstream 41e9deb0 and 95e2d6d2) |
| `modem` | K | `hakios.mpss.c` | `CONFIG_MODEM` |  |  |
| `modem_again` | K | `hakios.mpss.c` | `CONFIG_MODEM_AGAIN` |  |  |
| `modem_apn` | K | `hakios.mpss.c` | `CONFIG_MODEM_APN` |  | a session to that APN instead of the default profile |
| `modem_buffer` | K | `hakios.mpss.c` | `CONFIG_MODEM_BUFFER` |  |  |
| `modem_data_nobind` | K | `hakios.mpss.c` | `CONFIG_MODEM_DATA_NOBIND` |  |  |
| `modem_data_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_DATA_OFF` |  |  |
| `modem_data_wait` | K | `hakios.mpss.c` | `CONFIG_MODEM_DATA_WAIT` |  |  |
| `modem_dpm_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_DPM_OFF` |  |  |
| `modem_ipa` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA` |  |  |
| `modem_ipa_bus_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_BUS_OFF` |  |  |
| `modem_ipa_data_off` | K | `hakios.ipa.c` | `CONFIG_MODEM_IPA_DATA_OFF` |  | none of this. modem_ipa_data_trace=1: a line per packet. |
| `modem_ipa_data_trace` | K | `hakios.cell.c`, `hakios.ipa.c` | `CONFIG_MODEM_IPA_DATA_TRACE` |  |  |
| `modem_ipa_fw` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_FW` |  |  |
| `modem_ipa_fw_at` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_FW_AT` |  |  |
| `modem_ipa_gsi_enable` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_GSI_ENABLE` |  |  |
| `modem_ipa_item` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_ITEM` |  |  |
| `modem_ipa_no_probe` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_NO_PROBE` |  |  |
| `modem_ipa_quiet` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_QUIET` |  |  |
| `modem_ipa_raw` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_RAW` |  |  |
| `modem_ipa_routes` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_ROUTES` |  |  |
| `modem_ipa_skip_uc` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_SKIP_UC` |  |  |
| `modem_ipa_smmu_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_SMMU_OFF` |  |  |
| `modem_keep` | K | `hakios.mpss.c` | `CONFIG_MODEM_KEEP` |  |  |
| `modem_listen` | K | `hakios.mpss.c` | `CONFIG_MODEM_LISTEN` |  |  |
| `modem_nas_wait` | K | `hakios.mpss.c` | `CONFIG_MODEM_NAS_WAIT` |  |  |
| `modem_new` | K | `hakios.mpss.c` | `CONFIG_MODEM_NEW` |  |  |
| `modem_no_ipa_qmi` | K | `hakios.mpss.c` | `CONFIG_MODEM_NO_IPA_QMI` |  |  |
| `modem_no_nav` | K | `hakios.mpss.c` | `CONFIG_MODEM_NO_NAV` |  |  |
| `modem_no_tftp` | K | `hakios.mpss.c` | `CONFIG_MODEM_NO_TFTP` |  |  |
| `modem_online` | K | `hakios.mpss.c` | `CONFIG_MODEM_ONLINE` |  |  |
| `modem_pause` | K | `hakios.mpss.c` | `CONFIG_MODEM_PAUSE` |  |  |
| `modem_return` | K | `hakios.mpss.c` | `CONFIG_MODEM_RETURN` |  |  |
| `modem_rmtfs_delay` | K | `hakios.mpss.c` | `CONFIG_MODEM_RMTFS_DELAY` |  |  |
| `modem_rmtfs_rw_fake` | K | `hakios.mpss.c` | `CONFIG_MODEM_RMTFS_RW_FAKE` |  |  |
| `modem_rmtfs_rw_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_RMTFS_RW_OFF` |  |  |
| `modem_share_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_SHARE_OFF` |  |  |
| `modem_share_test` | K | `hakios.mpss.c` | `CONFIG_MODEM_SHARE_TEST` |  |  |
| `modem_sim_probe_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_SIM_PROBE_OFF` |  |  |
| `modem_sim_switch_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_SIM_SWITCH_OFF` |  |  |
| `modem_step` | K | `hakios.mpss.c` | `CONFIG_MODEM_STEP` |  | the steps once the root is there, then back to the loader if modem_return=1 says so |
| `modem_wait` | K | `hakios.mpss.c` | `CONFIG_MODEM_WAIT` |  |  |
| `modem_wda_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_WDA_OFF` |  |  |
| `soc_cmd_db` | K | `hakios.mpss.c` | `CONFIG_SOC_CMD_DB` |  |  |
| `soc_gsi_base` | K | `hakios.ipa.c` | `CONFIG_SOC_GSI_BASE` |  |  |
| `soc_imem` | K | `hakios.mpss.c` | `CONFIG_SOC_IMEM` |  |  |
| `soc_ipa_base` | K | `hakios.ipa.c` | `CONFIG_SOC_IPA_BASE` |  |  |
| `soc_ipa_fw` | K | `hakios.mpss.c` | `CONFIG_SOC_IPA_FW` |  |  |
| `soc_ipa_stream` | K | `hakios.mpss.c` | `CONFIG_SOC_IPA_STREAM` |  |  |
| `soc_ipa_stream_uc` | K | `hakios.mpss.c` | `CONFIG_SOC_IPA_STREAM_UC` |  |  |
| `soc_mpss_mem` | K | `hakios.mpss.c` | `CONFIG_SOC_MPSS_MEM` |  |  |
| `soc_pas_ipa` | K | `hakios.mpss.c` | `CONFIG_SOC_PAS_IPA` |  |  |
| `soc_pas_mpss` | K | `hakios.mpss.c` | `CONFIG_SOC_PAS_MPSS` |  |  |
| `soc_smem` | K | `hakios.mpss.c`, `hakios.socinfo.c` | `CONFIG_SOC_SMEM` |  | where SMEM is (also the modem driver's argument; 0x80900000 on the reference phone) |

### Audio and battery (60)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `adsp` | K | `hakios.adsp.c` | `CONFIG_ADSP` |  |  |
| `adsp_again` | K | `hakios.adsp.c` | `CONFIG_ADSP_AGAIN` |  |  |
| `adsp_apr_wait` | K | `hakios.adsp.c` | `CONFIG_ADSP_APR_WAIT` |  |  |
| `adsp_keep` | K | `hakios.adsp.c` | `CONFIG_ADSP_KEEP` |  |  |
| `adsp_listen` | K | `hakios.adsp.c` | `CONFIG_ADSP_LISTEN` |  |  |
| `adsp_mdt_strict` | K | `hakios.adsp.c` | `CONFIG_ADSP_MDT_STRICT` |  |  |
| `adsp_new` | K | `hakios.adsp.c` | `CONFIG_ADSP_NEW` |  |  |
| `adsp_pause` | K | `hakios.adsp.c` | `CONFIG_ADSP_PAUSE` |  |  |
| `adsp_queue_repair` | K | `hakios.adsp.c` | `CONFIG_ADSP_QUEUE_REPAIR` |  | Repair data padding on an inherited 16 KiB host GLINK queue |
| `adsp_return` | K | `hakios.adsp.c` | `CONFIG_ADSP_RETURN` |  |  |
| `adsp_step` | K | `hakios.adsp.c` | `CONFIG_ADSP_STEP` |  |  |
| `adsp_wait` | K | `hakios.adsp.c` | `CONFIG_ADSP_WAIT` |  |  |
| `amp_hold_ms` | K | `hakios.sound.c` | `CONFIG_AMP_HOLD_MS` |  |  |
| `amp_lead_ms` | K | `hakios.sound.c` | `CONFIG_AMP_LEAD_MS` |  | Hold sound start back N ms (0-200) while TFA9874 amplifiers wake so clicks are not clipped. |
| `amp_look_ms` | K | `hakios.sound.c` | `CONFIG_AMP_LOOK_MS` |  |  |
| `battery` | KL | `hakios.adsp.c`, `hakios.battery.c`, `hakios.munch_battery.c`, `loader.c` | `CONFIG_BATTERY` |  |  |
| `battery_shared_pa` | K | `hakios.battery.c` |  | the loader (the address of its charger page) |  |
| `battery_stop` | K | `hakios.battguard.c`, `hakios.munch_battery.c` | `CONFIG_BATTERY_STOP` |  | stop at this charge or below (0: never, the default; 1 to 99) |
| `battery_stop_poll` | K | `hakios.battguard.c` | `CONFIG_BATTERY_STOP_POLL` |  | how often to look (5 to 600; 20) |
| `battery_time` | K | `hakios.battery.cpp` | `CONFIG_BATTERY_TIME` |  |  |
| `battmgr` | K | `hakios.adsp.c` | `CONFIG_BATTMGR` |  | every property once, for the log (which number is which on this phone's firmware) |
| `glink_follow` | K | `hakios.adsp.c` | `CONFIG_GLINK_FOLLOW` |  | Fast polls after DSP traffic and unwaited APR sends, with glink_idle enabled |
| `glink_idle` | K | `hakios.adsp.c`, `hakios.cdsp.c`, `hakios.munch_slpi.c` | `CONFIG_GLINK_IDLE` |  | after LINK_QUIET looks in a row that found nothing -- no ring of the DSP's, no change in its |
| `mic` | K | `hakios.mic.c` | `CONFIG_MIC` |  | a look: the votes and the two clocks asked for, then -- only if all four were given -- the registers of the TX and VA macros, of the TX SoundWire |
| `mic_adc` | K | `hakios.mic.c` | `CONFIG_MIC_ADC` |  |  |
| `mic_dec` | K | `hakios.mic.c` | `CONFIG_MIC_DEC` |  |  |
| `mic_idle` | K | `hakios.mic.c` | `CONFIG_MIC_IDLE` |  |  |
| `mic_input` | K | `hakios.mic.c` | `CONFIG_MIC_INPUT` |  |  |
| `mic_lane` | K | `hakios.mic.c` | `CONFIG_MIC_LANE` |  |  |
| `mic_main` | K | `hakios.mic.c` | `CONFIG_MIC_MAIN` |  |  |
| `mic_mport` | K | `hakios.mic.c` | `CONFIG_MIC_MPORT` |  |  |
| `mic_off1` | K | `hakios.mic.c` | `CONFIG_MIC_OFF1` |  |  |
| `mic_reset_func` | K | `hakios.mic.c` | `CONFIG_MIC_RESET_FUNC` |  |  |
| `mic_secs` | K | `hakios.mic.c` | `CONFIG_MIC_SECS` |  |  |
| `mic_si` | K | `hakios.mic.c` | `CONFIG_MIC_SI` |  |  |
| `mic_tap` | K | `hakios.mic.c` | `CONFIG_MIC_TAP` |  |  |
| `mic_test` | K | `hakios.mic.c` | `CONFIG_MIC_TEST` |  |  |
| `munch_mic_dual` | K | `hakios.mic.c` | `CONFIG_MUNCH_MIC_DUAL` |  | Selects the WCD938x two-channel handset route for mic=3/4 capture (default 0) |
| `munch_modem_voice` | KU | `hakios.adsp.c`, `hakios.munch_x55.c`, `hakios.sound.c`, `hk_telephony.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_MODEM_VOICE` |  | Enable CS and IMS call control for CallKit on the RAM SMS profile |
| `munch_modem_voice_audio` | K | `hakios.adsp.c`, `hakios.munch_x55.c`, `hakios.sound.c` | `CONFIG_MUNCH_MODEM_VOICE_AUDIO` |  | Add the ADSP satellite and loudspeaker path to call control |
| `rec_sound` | K | `hakios.audio.c` | `CONFIG_REC_SOUND` |  |  |
| `rec_sound_fed` | K | `hakios.audio.c` | `CONFIG_REC_SOUND_FED` |  |  |
| `rec_sound_mic` | K | `hakios.audio.c` | `CONFIG_REC_SOUND_MIC` |  |  |
| `root_apfs` | KLU | `hakios.adsp.c`, `hakios.munch_x55.c`, `hakios.otg.c`, `hakios.sound.c`, `init.c`, `inject_ui.c`, `loader.c`, `usbmount.c` | `CONFIG_ROOT_APFS` |  | the root is to be the Darwin root volume on /dev/DEV -- the phone's flash, read only |
| `sound` | K | `hakios.munch_amp.c`, `hakios.sound.c` | `CONFIG_SOUND` |  | the port: the TDM pins to the interface, the interface's bit clock, the group, the port, started; whether the bit clock and the frame sync then |
| `sound_below` | K | `hakios.sound.c` | `CONFIG_SOUND_BELOW` |  |  |
| `sound_bits` | K | `hakios.sound.c` | `CONFIG_SOUND_BITS` |  |  |
| `sound_feed_wait` | K | `hakios.sound.c` | `CONFIG_SOUND_FEED_WAIT` |  |  |
| `sound_gain` | K | `hakios.sound.c` | `CONFIG_SOUND_GAIN` |  |  |
| `sound_guard_as` | K | `hakios.sound.c` | `CONFIG_SOUND_GUARD_AS` |  |  |
| `sound_idle` | K | `hakios.sound.c` | `CONFIG_SOUND_IDLE` |  |  |
| `sound_pause` | K | `hakios.sound.c` | `CONFIG_SOUND_PAUSE` |  |  |
| `sound_rate` | K | `hakios.sound.c` | `CONFIG_SOUND_RATE` |  |  |
| `sound_reclaim` | K | `hakios.sound.c` | `CONFIG_SOUND_RECLAIM` |  | Take over an exact, exclusive translated audio stream |
| `sound_secs` | K | `hakios.sound.c` | `CONFIG_SOUND_SECS` |  |  |
| `sound_step_pause_ms` | K | `hakios.sound.c` | `CONFIG_SOUND_STEP_PAUSE_MS` |  |  |
| `speaker_probe` | K | `hakios.munch_speaker.c`, `hakios.speaker.c` | `CONFIG_SPEAKER_PROBE` |  | reads the pins and nothing else |
| `virtio_sound` | K | `hakios.virtio_sound.c` | `CONFIG_VIRTIO_SOUND` |  |  |
| `voice_audio` | K | `hakios.munch_x55.c`, `hakios.sound.c` | `CONFIG_VOICE_AUDIO` |  | X55 call audio stages: 1 mailbox, 2 passive MVM/CVS, 3 two-way audio |
| `voice_mic` | K | `hakios.sound.c` | `CONFIG_VOICE_MIC` |  | Claim the physical TX port for voice_audio=3 |

### Cameras (14)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `cam` | KL | `hakios.camera.c`, `loader.c` | `CONFIG_CAM` |  | a look, reading only: the camera's clocks and power domain as they are, the pins, the PM8008i's reset pin, and if it is out of reset the PM8008i |
| `cam_after` | K | `hakios.camera.c` | `CONFIG_CAM_AFTER` |  |  |
| `cam_fake` | K | `hakios.camera.c` | `CONFIG_CAM_FAKE` |  |  |
| `cam_fake_fps` | K | `hakios.camera.c` | `CONFIG_CAM_FAKE_FPS` |  |  |
| `cam_frames` | K | `hakios.camera.c` | `CONFIG_CAM_FRAMES` |  |  |
| `cam_gain` | K | `hakios.camera.c` | `CONFIG_CAM_GAIN` |  |  |
| `cam_imx582` | K | `hakios.camera.c` | `CONFIG_CAM_IMX582` |  | Select the Munch IMX582 rear sensor at 4000x3000 with cam=5 |
| `cam_keep_mb` | K | `hakios.camera.c` | `CONFIG_CAM_KEEP_MB` |  |  |
| `cam_mode` | K | `hakios.camera.c` | `CONFIG_CAM_MODE` |  |  |
| `cam_pattern` | K | `hakios.camera.c` | `CONFIG_CAM_PATTERN` |  |  |
| `cam_sensor` | K | `hakios.camera.c` | `CONFIG_CAM_SENSOR` |  |  |
| `cam_settle` | K | `hakios.camera.c` | `CONFIG_CAM_SETTLE` |  |  |
| `cam_shutter` | K | `hakios.camera.c` | `CONFIG_CAM_SHUTTER` |  |  |
| `cam_vblank` | K | `hakios.camera.c` | `CONFIG_CAM_VBLANK` |  |  |

### Compute DSP (25)

<!-- Ported from xiongnemo/hakios-alioth 3b48dc23 (docs/alioth/boot-args.md), MIT. -->
The six checks cover TrustZone boot, SMP2P/GLINK and FastRPC, unsigned process creation, skel open and timed INFO calls, 128-byte HVX and VTCM, and mapped-buffer add and preview. The driver records each step with `cdsp:`, releases the process and shuts down the DSP.

Use the phone's matching `cdsp.mdt`, `cdsp.bNN` and `fastrpc_shell_unsigned_3` in the local `fw-cdsp/` cache. Image assembly stages them in `/fw/cdsp` with the project's `libhakios_hvx_skel.so`. Set `CDSP=1` to include them in the small RAM image too. For `cdsp_uri=calc`, supply `libcalculator_skel.so` in that cache.

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `board_pil_cdsp` | K | `hakios.cdsp.c` | `CONFIG_BOARD_PIL_CDSP` |  | Physical base of the cDSP firmware carveout. |
| `board_pil_cdsp_size` | K | `hakios.cdsp.c` | `CONFIG_BOARD_PIL_CDSP_SIZE` |  | Size of the cDSP firmware carveout in bytes. |
| `cdsp` | K | `hakios.cdsp.c`, `hakios.input.c` | `CONFIG_CDSP` |  | 1 runs the six compute DSP checks after root mount. |
| `cdsp_again` | K | `hakios.cdsp.c` | `CONFIG_CDSP_AGAIN` |  | 1 retries startup even if a previously running DSP did not acknowledge stop. |
| `cdsp_cached` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CACHED` |  | 1 makes process memory and apps_mem heap pages cacheable and inner-shareable. |
| `cdsp_call_ms` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CALL_MS` |  | FastRPC call timeout in milliseconds (100-60000). |
| `cdsp_calls` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CALLS` |  | Number of timed INFO round trips in check 4 (1-1000). |
| `cdsp_cb_mask` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CB_MASK` |  | SMMU stream match mask (0 requests exact match). |
| `cdsp_cb_sid` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CB_SID` |  | SMMU stream ID for the compute context. |
| `cdsp_create_in` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CREATE_IN` |  | Number of FastRPC INIT_CREATE inputs (4 for mainline Linux layout). |
| `cdsp_cx` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CX` |  | CX rail corner requested during bring-up (0 skips the vote). |
| `cdsp_delay` | K | `hakios.cdsp.c` | `CONFIG_CDSP_DELAY` |  | Delay startup after root mount by 1-600 seconds. |
| `cdsp_fd100` | K | `hakios.cdsp.c` | `CONFIG_CDSP_FD100` |  | 1 starts apps_std file numbers at 100 instead of 0. |
| `cdsp_initmem_mb` | K | `hakios.cdsp.c` | `CONFIG_CDSP_INITMEM_MB` |  | Initial unsigned process memory in MiB (1-16). |
| `cdsp_ipcc` | K | `hakios.cdsp.c` | `CONFIG_CDSP_IPCC` |  | 1 enables cDSP IPCC doorbells. |
| `cdsp_listen` | K | `hakios.cdsp.c` | `CONFIG_CDSP_LISTEN` |  | Seconds to listen for QRTR services during link bring-up. |
| `cdsp_map_align` | K | `hakios.cdsp.c` | `CONFIG_CDSP_MAP_ALIGN` |  | Align DSP mappings (0: 4 KiB, 1: all, 2: process memory, 3: apps_mem). |
| `cdsp_msgd` | K | `hakios.cdsp.c` | `CONFIG_CDSP_MSGD` |  | Enable unsigned shell FARF log (1 uses 0x1f001f, or custom mask). |
| `cdsp_pause` | K | `hakios.cdsp.c` | `CONFIG_CDSP_PAUSE` |  | Milliseconds to pause after each new step is announced. |
| `cdsp_quiet` | K | `hakios.cdsp.c` | `CONFIG_CDSP_QUIET` |  | 1 sends only summaries to the loader log during checks. |
| `cdsp_stage` | K | `hakios.cdsp.c` | `CONFIG_CDSP_STAGE` |  | Stop after check 1-6 and shut down the DSP. |
| `cdsp_uri` | K | `hakios.cdsp.c` | `CONFIG_CDSP_URI` |  | Select calc to test calculator skel at check 4 and stop. |
| `cdsp_vadsp32` | K | `hakios.cdsp.c` | `CONFIG_CDSP_VADSP32` |  | 1 returns only low 32 bits of apps_mem DSP address. |
| `cdsp_vapps` | K | `hakios.cdsp.c` | `CONFIG_CDSP_VAPPS` |  | 1 includes host address in apps_mem heap replies. |
| `cdsp_wait` | K | `hakios.cdsp.c` | `CONFIG_CDSP_WAIT` |  | Seconds to wait for the DSP ready indication. |

### Touch and buttons (33)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `buttons` | K | `hakios.buttons.c` | `CONFIG_BUTTONS` |  |  |
| `buttons_steps` | K | `hakios.buttons.c` | `CONFIG_BUTTONS_STEPS` |  |  |
| `keys_dark_ms` | K | `hakios.buttons.c` | `CONFIG_KEYS_DARK_MS` |  | Poll side/volume buttons every 20-100 ms while the panel is blanked. |
| `keys_let_go` | K | `hakios.buttons.c` | `CONFIG_KEYS_LET_GO` |  |  |
| `loader_leave` | K | `hakios.input.c` | `CONFIG_LOADER_LEAVE` |  | Let root write 1 to kern.hakios.leave to return to the loader (default off) |
| `press_power` | K | `hakios.buttons.c` | `CONFIG_PRESS_POWER` |  | a short press of the power key that many seconds after boot, and another ten seconds later, given to Darwin as the key's own are (hakios_touch_post): |
| `press_power_ms` | K | `hakios.buttons.c` | `CONFIG_PRESS_POWER_MS` |  |  |
| `press_power_n` | K | `hakios.buttons.c` | `CONFIG_PRESS_POWER_N` |  |  |
| `screen_capture` | KL | `hakios.input.c`, `hakios.munch_flip.c`, `loader.c` | `CONFIG_SCREEN_CAPTURE` |  | Enable read-only /dev/hakios-screen for root on Munch (default off) |
| `syssleep` | K | `(patch)`, `GenericARMPE.cpp`, `hakios.buttons.c`, `hakios.cpufreq.c` | `CONFIG_SYSSLEEP` |  |  |
| `touch_confirm` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_CONFIRM` |  | Require 2 to 5 agreeing reports with touch_ghost=1 |
| `touch_crc0` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_CRC0` |  | 1 accepts complete zero-CRC FT3658U frames; 2 also accepts shifted/idle-tail frames. |
| `touch_dark` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_DARK` |  | Use at least 50 ms between screen-off polls when the latch is enabled |
| `touch_dark_stop` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_DARK_STOP` |  | 1 pauses FT3658U reads while blanked and touch detection is disabled. |
| `touch_dummy` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_DUMMY` |  | Override SPI dummy byte count in FT3658U report reads. |
| `touch_edge` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_EDGE` |  | Latch falling edges in TLMM between polls |
| `touch_exit` | K | `hakios.input.c` | `CONFIG_TOUCH_EXIT` |  |  |
| `touch_flip` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_FLIP` |  |  |
| `touch_ghost` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_GHOST` |  | Enable FT3658U ghost filtering, IRQ-driven idle reads, and charger noise suppression |
| `touch_guard` | K | `hakios.input.c` | `CONFIG_TOUCH_GUARD` |  |  |
| `touch_lift` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_LIFT` |  |  |
| `touch_lift_ms` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_LIFT_MS` |  |  |
| `touch_min_area` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_MIN_AREA` |  | Require contact area of at least 0 to 15 with touch_ghost=1 |
| `touch_poll_us` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_POLL_US` |  |  |
| `touch_rate` | K | `hakios.goodix.c` | `CONFIG_TOUCH_RATE` |  | the chip reports twice as often (Xiaomi's game mode; 240 otherwise) |
| `touch_read_ctrl` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_READ_CTRL` |  | Override FT3658U report read control byte (0x80 reads without CRC). |
| `touch_skip_zero` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_SKIP_ZERO` |  | 1 ignores empty all-zero touch slots on replacement screens. |
| `touch_spi_hz` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_SPI_HZ` |  | the bus at N Hz (Android's device tree gives the chip 5 MHz) |
| `touch_stat` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_STAT` |  | Print cumulative touch statistics every N seconds, 60 by default |
| `touch_sync_lead` | K | `hakios.input.c` | `CONFIG_TOUCH_SYNC_LEAD` |  |  |
| `touch_wake` | KU | `hakios.input.c`, `inject.c` | `CONFIG_TOUCH_WAKE` |  | 0 disables wake, 1 single tap, 2 double tap, 3 follows iOS Tap to Wake setting. |
| `touchscreen` | K | `hakios.buttons.c`, `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCHSCREEN` |  |  |
| `virtio_input` | K | `hakios.virtio_input.c` | `CONFIG_VIRTIO_INPUT` |  |  |

### NFC and sensors (17)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `corenfc` | U | `corenfc_server.m` | `CONFIG_CORENFC` |  | 0 disables the Core NFC service. |
| `corenfc_ndef` | U | `corenfc_server.m` | `CONFIG_CORENFC_NDEF` |  | 1 enables Core NFC NDEF reader sessions (requires nfc=2). |
| `nfc` | KU | `corenfc_server.m`, `hakios.munch_nfc.c` | `CONFIG_NFC` |  | 0 disables NFC, 1 runs NCI handshake, 2 starts the reader. |
| `nfc_poll_v` | K | `hakios.munch_nfc.c` | `CONFIG_NFC_POLL_V` |  | 1 adds diagnostic NFC-V polling with nfc=2. |
| `orient_heartbeat` | K | `hakios.munch_slpi.c` | `CONFIG_ORIENT_HEARTBEAT` |  | the 2-second accelerometer heartbeat above (it keeps the 50 Hz stream on without an app lease and latches orientation unknown after a gap) |
| `prox` | K | `hakios.munch_slpi.c` | `CONFIG_PROX` |  | 1 enables SEE proximity and HID proximity if available. |
| `slpi` | KU | `hakios.munch_slpi.c`, `inject.c` | `CONFIG_SLPI` |  | the ramps followed; cblog=1: and every message of CoreBrightness's written out, at all levels |
| `slpi_again` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_AGAIN` |  |  |
| `slpi_als_hz` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_ALS_HZ` |  |  |
| `slpi_keep` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_KEEP` |  |  |
| `slpi_listen` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_LISTEN` |  |  |
| `slpi_new` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_NEW` |  |  |
| `slpi_pause` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_PAUSE` |  |  |
| `slpi_return` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_RETURN` |  |  |
| `slpi_rpc_wait` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_RPC_WAIT` |  | how long the step looks on (8 s), counting the DSP's calls and services |
| `slpi_step` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_STEP` |  |  |
| `slpi_wait` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_WAIT` |  |  |

### Storage and APFS (44)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `apfs_cheap` | K | `apfs_vfsops.c` | `CONFIG_APFS_CHEAP` |  |  |
| `apfs_check` | K | `hakios.apfs_check.c` | `CONFIG_APFS_CHECK` |  | walk the whole volume and print only the totals |
| `apfs_chunk` | K | `hakios.apfs_check.c` | `CONFIG_APFS_CHUNK` |  |  |
| `apfs_contents` | K | `hakios.apfs_check.c` | `CONFIG_APFS_CONTENTS` |  | no file is read at all, only looked up and stat'ed -- how long the walk itself takes, the directories and the inodes |
| `apfs_depth` | K | `hakios.apfs_check.c` | `CONFIG_APFS_DEPTH` |  | go no deeper than N levels below where the walk starts (1 = only the entries of that directory; 0 = no limit) |
| `apfs_dev` | K | `hakios.apfs_check.c` | `CONFIG_APFS_DEV` |  | the device to mount for modes 1 to 3 and 6 (default rvblk0) |
| `apfs_hash` | K | `hakios.apfs_check.c` | `CONFIG_APFS_HASH` |  |  |
| `apfs_max` | K | `hakios.apfs_check.c` | `CONFIG_APFS_MAX` |  | stop after N entries (and say how memory stood on the way): for finding out what a walk that never comes back runs into |
| `apfs_meta_cluster` | K | `apfs_vfsops.c` | `CONFIG_APFS_META_CLUSTER` |  |  |
| `apfs_mnt` | K | `hakios.apfs_check.c` | `CONFIG_APFS_MNT` |  | where to mount it for mode 6 (default /private/var/apfs-check) |
| `apfs_par` | K | `apfs_vfsops.c` | `CONFIG_APFS_PAR` |  | at most N threads on one request, the caller's included (default: four, or the processors if fewer -- see apfs_pool_start(); 1 turns the helpers off) |
| `apfs_root_c` | K | `apfs_vfsops.c` | `CONFIG_APFS_ROOT_C` |  |  |
| `apfs_root_v` | K | `apfs_vfsops.c` | `CONFIG_APFS_ROOT_V` |  |  |
| `apfs_round` | K | `apfs_vfsops.c` | `CONFIG_APFS_ROUND` |  |  |
| `apfs_skip` | K | `hakios.apfs_check.c` | `CONFIG_APFS_SKIP` |  | directories not to go into, as paths inside the volume, comma separated |
| `apfs_sparse` | K | `hakios.sparse.c` | `CONFIG_APFS_SPARSE` |  |  |
| `apfs_store_len` | K | `hakios.apfs_check.c` | `CONFIG_APFS_STORE_LEN` |  | how many bytes of payload (default 40000) |
| `apfs_store_note` | K | `hakios.apfs_check.c` | `CONFIG_APFS_STORE_NOTE` |  | the writer's own number, kept in the header (default 0) |
| `apfs_store_seed` | K | `hakios.apfs_check.c` | `CONFIG_APFS_STORE_SEED` |  | which pattern (default 1); a different seed is a different payload |
| `apfs_subtree` | K | `hakios.apfs_check.c` | `CONFIG_APFS_SUBTREE` |  | walk only that part of the volume |
| `apfs_threads` | K | `hakios.apfs_check.c` | `CONFIG_APFS_THREADS` |  | how many, for mode 5 (default 4) |
| `apfs_ubc_read` | K | `apfs_vfsops.c` | `CONFIG_APFS_UBC_READ` |  |  |
| `apfs_volume` | K | `hakios.apfs_check.c` | `CONFIG_APFS_VOLUME` |  | a volume for user space in an ordinary boot |
| `apfs_volume_at` | K | `hakios.apfs_check.c` | `CONFIG_APFS_VOLUME_AT` |  |  |
| `apfs_walkers` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WALKERS` |  | one of N walkers; a subdirectory is left on the shared stack (par_push) |
| `apfs_write_at` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_AT` |  | where in the file (default 0) |
| `apfs_write_byte` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_BYTE` |  | what to fill them with (default 0xa5) |
| `apfs_write_len` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_LEN` |  | how many bytes (default 4096, at most APFS_WRITE_MAX) |
| `apfs_write_path` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_PATH` |  | the file in it, by path from the volume's root |
| `dsu_data` | KLU | `(patch)`, `gnss_bootargs.h`, `gnss_feed.m`, `hakios.munch_x55.c`, `hakios.ufs.c`, `init.c`, `ipainstall.m`, `loader.c`, `loc_enable.m`, `logsave.c` | `CONFIG_DSU_DATA` |  | 1 keeps /private/var on DSU HFS+, 2 uses the DSU archive (requires verified DSU map). |
| `ufs_bench` | K | `hakios.ufs.c` | `CONFIG_UFS_BENCH` |  | what one request through the loader costs, by size |
| `ufs_check` | K | `hakios.ufs.c` | `CONFIG_UFS_CHECK` |  |  |
| `ufs_native` | KLU | `hakios.ufs.c`, `init.c`, `loader.c` | `CONFIG_UFS_NATIVE` |  | through this kernel's own driver instead, its own transfer list in the controller for the run, if all is as expected; 2: only look; 3: a dry run -- |
| `ufs_native_bench` | K | `hakios.ufs.c` | `CONFIG_UFS_NATIVE_BENCH` |  |  |
| `ufs_native_buffer` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_BUFFER` |  |  |
| `ufs_native_check` | K | `hakios.ufs.c` | `CONFIG_UFS_NATIVE_CHECK` |  | what this kernel's own driver reads is what the loader reads, byte for byte |
| `ufs_native_hang` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_HANG` |  |  |
| `ufs_native_leave` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_LEAVE` |  |  |
| `ufs_native_slots` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_SLOTS` |  |  |
| `ufs_native_spin` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_SPIN` |  |  |
| `ufs_shared_pa` | K | `hakios.ufs.c` |  | the loader (the address of its block-service page) |  |
| `ufs_write` | KLU | `hakios.otg.c`, `hakios.ufs.c`, `init.c`, `loader.c` | `CONFIG_UFS_WRITE` |  |  |
| `var_save_ms` | K | `hakios.ufs.c` | `CONFIG_VAR_SAVE_MS` |  |  |
| `virtio_blk` | K | `hakios.virtio_blk.c` | `CONFIG_VIRTIO_BLK` |  |  |

### USB (25)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `hw` | KU | `hakios.otg.c`, `hakios.usb.c`, `init.c`, `inject.c`, `inject_prefs.c`, `inject_sb.c`, `inject_search.m` | `CONFIG_HW` |  |  |
| `munch_charge_pd` | K | `hakios.munch_battery.c`, `hakios.usbhost.c` | `CONFIG_MUNCH_CHARGE_PD` |  | Enable fixed USB PD up to 18 W on munch (default 0, requires munch_charge_typec=1) |
| `ntfs_write` | KU | `hakios.fs.c`, `usbmount.c` | `CONFIG_NTFS_WRITE` |  |  |
| `otg` | KL | `hakios.otg.c`, `hakios.usb.c`, `loader.c` | `CONFIG_OTG` |  | a look, reading only: the PM8150B's Type-C port (peripheral 0x15), its OTG boost (DCDC, 0x11) and its |
| `otg_debug` | K | `hakios.usbhost.c` | `CONFIG_OTG_DEBUG` |  |  |
| `otg_fast_ms` | K | `hakios.otg.c` | `CONFIG_OTG_FAST_MS` |  | Sample USB host faults every 2-100 ms. |
| `otg_ma` | K | `hakios.otg.c` | `CONFIG_OTG_MA` |  | Sets the boost ceiling from 500 to 2000 mA in 500 mA steps |
| `otg_poll_us` | K | `hakios.usbhost.c` | `CONFIG_OTG_POLL_US` |  |  |
| `otg_pool_pa` | KL | `hakios.usbhost.c`, `loader.c` | `CONFIG_OTG_POOL_PA` |  |  |
| `otg_step_ms` | K | `hakios.usbhost.c` | `CONFIG_OTG_STEP_MS` |  |  |
| `otg_verbose` | K | `hakios.otg.c` | `CONFIG_OTG_VERBOSE` |  |  |
| `otg_xhci` | K | `hakios.otg.c` | `CONFIG_OTG_XHCI` |  |  |
| `usb` | KL | `(patch)`, `hakios.otg.c`, `hakios.usb.c`, `loader.c` | `CONFIG_USB` |  | Select the SM8250 USB mode (0 off, 1 read-only, 2 CDC ACM, 3 iPhone usbmux) |
| `usb_gadget` | KL | `hakios.usb.c`, `loader.c` | `CONFIG_USB_GADGET` |  |  |
| `usb_host` | KL | `hakios.otg.c`, `loader.c` | `CONFIG_USB_HOST` |  |  |
| `usb_hsphy` | K | `hakios.usbhost.c` | `CONFIG_USB_HSPHY` |  | 1 reads USB HS PHY tuning; 2 also votes on its existing rail. |
| `usb_idle_ms` | K | `hakios.usb.c` | `CONFIG_USB_IDLE_MS` |  | Poll device-side USB every 5-200 ms while detached. |
| `usb_live` | KU | `hakios.usbmsc.c`, `inject_uvfs.m`, `usbmount.c` | `CONFIG_USB_LIVE` |  | 1 publishes USB volumes as separate Files locations (build with LIVEFS=1). |
| `usb_name` | K | `hakios.usb.c` | `CONFIG_USB_NAME` |  | CDC product string, with underscores standing for spaces |
| `usb_pd` | K | `hakios.otg.c` | `CONFIG_USB_PD` |  | Set to 1 for fixed 5 V and USB host data role with a powered hub (usb=2/3, usbfree=1) |
| `usbfree` | K | `hakios.usb.c` |  | the munch loader (UEFI USB stopped for this run) | set by the loader after arranging to stop its UEFI USB protocol |
| `usbmsc` | KLU | `hakios.fs.c`, `hakios.usbmsc.c`, `loader.c`, `usbmount.c` | `CONFIG_USBMSC` |  |  |
| `usbmsc_quiet` | K | `hakios.usbmsc.c` | `CONFIG_USBMSC_QUIET` |  | 1 delays commands after attach and reduces health-check traffic. |
| `usbmsc_write` | K | `hakios.usbmsc.c` | `CONFIG_USBMSC_WRITE` |  |  |
| `var_hfs` | KLU | `hakios.munch_x55.c`, `hakios.otg.c`, `init.c`, `inject_ui.c`, `loader.c`, `usbmount.c` | `CONFIG_VAR_HFS` |  |  |

### Network (4)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `net_idle` | K | `hakios.net.c` | `CONFIG_NET_IDLE` |  |  |
| `net_names` | K | `hakios.net.c` | `CONFIG_NET_NAMES` |  | a line for every name asked of a DNS server and for every TCP connection begun from here -- which is how to see what a system that has just been |
| `net_trace` | K | `hakios.net.c` | `CONFIG_NET_TRACE` |  | a line in the log for each of the first N frames, either way |
| `virtio_net` | K | `hakios.virtio_net.c` | `CONFIG_VIRTIO_NET` |  |  |

### Haptics and torch (14)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `haptic` | K | `hakios.haptic.c` | `CONFIG_HAPTIC` |  | a look, reading only: the pins, and whether the chip answers (its ID and registers, against what Android leaves in them) |
| `haptic_bst_ignore` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_BST_IGNORE` |  | 1 plays through a boost short-circuit flag alone instead of resetting the haptic chip. |
| `haptic_cap` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_CAP` |  | Software cap for AW86927 service gain (1-0x80, clamped to stock). Alioth haptic_bst_vo is AW8697-only and not used on POCO F4. |
| `haptic_effect` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_EFFECT` |  |  |
| `haptic_i2c_fix` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_I2C_FIX` |  |  |
| `haptic_idle` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_IDLE` |  |  |
| `haptic_recover` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_RECOVER` |  | Reinitialize the Munch AW86927 after an isolated boost short in service, with a lower gain cap |
| `haptic_tap_floor` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_TAP_FLOOR` |  | Sets the minimum service gain to P percent of the stock cap (1..100, 0: five eighths) |
| `haptic_tap_wave` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_TAP_WAVE` |  | Selects a short RAM waveform (1..10, default 1) |
| `haptic_trim` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_TRIM` |  | Override the Munch AW86927 resonance trim (0-63). |
| `haptic_warm` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_WARM` |  | Plays waveform 11 once at low gain before serving requests (default off) |
| `torch` | KL | `hakios.torch.c`, `loader.c` | `CONFIG_TORCH` |  | a look, reading only: the arbiter's channel for the module and who may write through it, the module's type, its registers, the PMIC's temperature |
| `torch_max_s` | K | `hakios.munch_torch.c`, `hakios.torch.c` | `CONFIG_TORCH_MAX_S` |  |  |
| `torch_secs` | K | `hakios.munch_torch.c`, `hakios.torch.c` | `CONFIG_TORCH_SECS` |  |  |

### Chip, thermal and PMIC (13)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `cpufreq` | K | `hakios.cpufreq.c`, `hakios.thermal.c` | `CONFIG_CPUFREQ` |  |  |
| `pmic` | K | `hakios.pmic.c` | `CONFIG_PMIC` |  | do it (once, from a thread of its own) |
| `pmic_list` | K | `hakios.pmic.c` | `CONFIG_PMIC_LIST` |  | only the clock, not the inventory of every block |
| `soc_smem_size` | K | `hakios.socinfo.c` | `CONFIG_SOC_SMEM_SIZE` |  |  |
| `socinfo` | K | `hakios.socinfo.c` | `CONFIG_SOCINFO` |  |  |
| `thermal` | K | `hakios.thermal.c` | `CONFIG_THERMAL` |  | read the sensors and apply caps (implicit with cpufreq on Munch) |
| `thermal_battery_stop` | K | `hakios.thermal.c` | `CONFIG_THERMAL_BATTERY_STOP` |  | Return at N degrees Celsius from a fresh Munch fuel-gauge sample (default 0) |
| `thermal_hold` | K | `hakios.thermal.c` | `CONFIG_THERMAL_HOLD` |  | Seconds (0-60) to hold a thermal limit before stepping back up. |
| `thermal_log` | K | `hakios.thermal.c` | `CONFIG_THERMAL_LOG` |  | a summary line this often (0: only on a rise; 60) |
| `thermal_poll` | K | `hakios.thermal.c` | `CONFIG_THERMAL_POLL` |  | how often (200 to 60000; 250 on Munch, 2000 otherwise) |
| `thermal_rise_stop` | K | `hakios.thermal.c` | `CONFIG_THERMAL_RISE_STOP` |  | Off (default), strict sustained-rise return, or staged cooling on Munch |
| `thermal_slow` | K | `hakios.thermal.c` | `CONFIG_THERMAL_SLOW` |  | slow the prime core from this temperature (0: never; 90) |
| `thermal_stop` | K | `hakios.thermal.c` | `CONFIG_THERMAL_STOP` |  | stop the run at this temperature (0: never; 105) |

### CPU, memory and boot (48)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `applog` | K | `(patch)` | `CONFIG_APPLOG` |  |  |
| `applog_name` | K | `(patch)` | `CONFIG_APPLOG_NAME` |  |  |
| `bootcpu` | KL | `loader.c`, `loader_return.c` | `CONFIG_BOOTCPU` |  |  |
| `clock_floor` | K | `GenericARMPE.cpp` | `CONFIG_CLOCK_FLOOR` |  |  |
| `cpu0_ram` | KL | `loader.c`, `loader_return.c` | `CONFIG_CPU0_RAM` |  | Inherit the loader's untimed Munch APSS watchdog lease (default 0) |
| `cpufreq_hwtop` | K | `hakios.cpufreq.c` | `CONFIG_CPUFREQ_HWTOP` |  | 1 caps each CPU group's frequency table at the clock read back from hardware (fixes inflated average MHz reports). |
| `cpufreq_prime_mhz` | K | `hakios.cpufreq.c` | `CONFIG_CPUFREQ_PRIME_MHZ` |  |  |
| `cpugov` | K | `hakios.cpufreq.c` | `CONFIG_CPUGOV` |  |  |
| `cpuload` | K | `hakios.cpufreq.c` | `CONFIG_CPULOAD` |  | every MS milliseconds, how busy each of our cores was meanwhile, in percent, to the loader's log (tools/frames.py shows it per gesture) |
| `ddr` | K | `hakios.cpufreq.c` | `CONFIG_DDR` |  | the memory's bus clock managers ("BCM") in the command database the boot loader left, with what is needed to vote for bandwidth on them -- only read |
| `ddr_cpu_pct` | K | `hakios.cpufreq.c` | `CONFIG_DDR_CPU_PCT` |  | Busiest core load (10-100%) that requests full memory bandwidth while ddr_demand=1. |
| `ddr_demand` | K | `hakios.cpufreq.c` | `CONFIG_DDR_DEMAND` |  | 1 adjusts display-on MC0/SH0 memory votes to GPU/CPU load and touch input (requires cpufreq=1 and ddr=2). |
| `ddr_hold_ms` | K | `hakios.cpufreq.c` | `CONFIG_DDR_HOLD_MS` |  | Minimum hold time (250-60000 ms) for full memory vote while ddr_demand=1. |
| `ddr_low` | K | `hakios.cpufreq.c` | `CONFIG_DDR_LOW` |  | Idle display-on memory vote while ddr_demand=1. |
| `ddr_off` | K | `hakios.cpufreq.c` | `CONFIG_DDR_OFF` |  | Display-off MC0/SH0 vote after panel sleep |
| `ddr_rest` | K | `hakios.cpufreq.c` | `CONFIG_DDR_REST` |  |  |
| `ddr_sleep_tcs` | K | `hakios.cpufreq.c` | `CONFIG_DDR_SLEEP_TCS` |  | Arm Munch APPS RSC sleep/wake votes after panel sleep (default 0) |
| `epoch` | K | `GenericARMPE.cpp` |  | xl (the host's clock) |  |
| `exec_env` | K | `(patch)` | `CONFIG_EXEC_ENV` |  |  |
| `gov_idle` | K | `hakios.cpufreq.c` | `CONFIG_GOV_IDLE` |  | CPU governor idle look interval in ms while cores rest at the lowest OPP. |
| `gov_idle_pct` | K | `hakios.cpufreq.c` | `CONFIG_GOV_IDLE_PCT` |  | CPU load threshold (10-90%) below which the governor may take idle waits. |
| `gov_why` | K | `hakios.cpufreq.c` | `CONFIG_GOV_WHY` |  | Report why the CPU governor could not take an idle wait. Set 0 to suppress the report. |
| `halt_to_loader` | K | `loader_return.c` | `CONFIG_HALT_TO_LOADER` |  |  |
| `hfs_fpfs` | K | `(patch)`, `ramfs.c` | `CONFIG_HFS_FPFS` |  | 0 disables HFS+ and RAM sync-root compatibility and neutral VFS read replies. |
| `hv_wdt_pet` | K | `loader_return.c` |  | the loader, when it has armed the watchdog (the runner also passes it) |  |
| `iokit_miss` | K | `(patch)` | `CONFIG_IOKIT_MISS` |  | 0 suppresses the bounded IOKit missing-provider class census. |
| `loader_quiesce_irqoff` | K | `loader_return.c` | `CONFIG_LOADER_QUIESCE_IRQOFF` |  | Mask interrupts before driver quiesce, including on single-core boots (default 0) |
| `loader_return_after` | KL | `loader.c`, `loader_return.c` |  | xl (XL_SECS) | hand control back to the loader after that long, whatever the kernel is doing |
| `loader_return_wall` | K | `loader_return.c` | `CONFIG_LOADER_RETURN_WALL` |  | 1 counts loader_return_after on CNTVCT_EL0 so sleep still counts toward the deadline. |
| `machine_name` | K | `GenericARMPE.cpp` | `CONFIG_MACHINE_NAME` |  |  |
| `membench` | K | `hakios.cpufreq.c` | `CONFIG_MEMBENCH` |  |  |
| `munch_modem` | KU | `GenericARMPE.cpp`, `hakios.munch_modem.c`, `hakios.munch_x55.c`, `hk_telephony.m`, `init.c`, `inject_sb.c`, `inject_sms.m`, `munch_cell_settings.m`, `munch_voice_phone.m`, `net_test.m` | `CONFIG_MUNCH_MODEM` |  | exercise the eSoC status handshake without bringing up PCIe |
| `psci_probe` | K | `loader_return.c` | `CONFIG_PSCI_PROBE` |  |  |
| `rd` | KL | `(patch)`, `loader.c` | `CONFIG_RD` |  |  |
| `regtrace` | K | `(patch)` | `CONFIG_REGTRACE` |  |  |
| `return_cpu` | K | `loader_return.c` | `CONFIG_RETURN_CPU` |  |  |
| `return_panic` | K | `loader_return.c` | `CONFIG_RETURN_PANIC` |  |  |
| `screen_off_mhz` | K | `hakios.cpufreq.c` | `CONFIG_SCREEN_OFF_MHZ` |  | Maximum CPU frequency while the display is off (subject to the allowed rows) |
| `sleep_clock` | K | `hakios.cpufreq.c` | `CONFIG_SLEEP_CLOCK` |  | 0 keeps CPU clocks unchanged during system sleep. |
| `small_cores` | K | `(patch)` | `CONFIG_SMALL_CORES` |  |  |
| `small_cores_after` | K | `GenericARMPE.cpp` | `CONFIG_SMALL_CORES_AFTER` |  |  |
| `systrace` | K | `(patch)`, `user_exception_trace.c` | `CONFIG_SYSTRACE` |  |  |
| `systrace_name` | K | `(patch)` | `CONFIG_SYSTRACE_NAME` |  |  |
| `tcp_log` | K | `loader_return.c` | `CONFIG_TCP_LOG` |  |  |
| `test_hang` | K | `loader_return.c` | `CONFIG_TEST_HANG` |  |  |
| `usb_syslog` | K | `(patch)` | `CONFIG_USB_SYSLOG` |  | Stream live kernel messages and report Wi-Fi IPv4 over paired USB (usb=3). |
| `xpcproxy_idversion` | K | `(patch)` | `CONFIG_XPCPROXY_IDVERSION` |  |  |
| `xpcproxy_strict` | K | `(patch)` | `CONFIG_XPCPROXY_STRICT` |  |  |

### Debugging (6)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `ustacks` | K | `user_exception_trace.c` | `CONFIG_USTACKS` |  |  |
| `ustacks_at` | K | `user_exception_trace.c` | `CONFIG_USTACKS_AT` |  |  |
| `ustacks_count` | K | `user_exception_trace.c` | `CONFIG_USTACKS_COUNT` |  |  |
| `ustacks_ms` | K | `user_exception_trace.c` | `CONFIG_USTACKS_MS` |  |  |
| `ustacks_threads` | K | `user_exception_trace.c` | `CONFIG_USTACKS_THREADS` |  |  |
| `ustacks_tname` | K | `user_exception_trace.c` | `CONFIG_USTACKS_TNAME` |  |  |

### Loader (17)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `baseband` | KLU | `hakios.munch_x55.c`, `init.c`, `loader.c` | `CONFIG_BASEBAND` |  |  |
| `blk_wfe` | L | `loader.c` | `CONFIG_BLK_WFE` |  | 1 uses WFE in the loader's block mailbox loop. |
| `cpumask` | L | `loader.c` | `CONFIG_CPUMASK` |  |  |
| `cpus` | L | `loader.c` | `CONFIG_CPUS` |  |  |
| `dsu_boot` | L | `loader.c` | `CONFIG_DSU_BOOT` |  | 1 loads a plaintext DSU system into RAM for an explicit one-shot boot. |
| `dsu_newfs` | L | `loader.c` | `CONFIG_DSU_NEWFS` |  | 1 permits first-time formatting of a newly claimed DSU HFS+ data area. |
| `dt_buttons` | LU | `inject_prefs.c`, `loader.c` | `CONFIG_DT_BUTTONS` |  | 0 suppresses the loader's buttons and multi-touch nodes on Munch. |
| `dt_serial` | L | `loader.c` | `CONFIG_DT_SERIAL` |  |  |
| `gamut` | L | `loader.c` | `CONFIG_GAMUT` |  |  |
| `munch_bb_dt` | L | `loader.c` | `CONFIG_MUNCH_BB_DT` |  | Also publish the impl2 Mav17 baseband node under arm-io |
| `munch_cell` | LU | `gnss_bootargs.h`, `loader.c` | `CONFIG_MUNCH_CELL` |  | 1 turns on the tested cellular profile (SIM, signal, SMS, calls, airplane mode, NV guard) on the X55. |
| `munch_modem_impl` | KLU | `hakios.munch_modem.c`, `loader.c`, `munch_commcenter_sms.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_MODEM_IMPL` |  | Use the complete alternate X55 host with munch_modem=7 |
| `munch_torch` | KL | `hakios.munch_torch.c`, `loader.c` | `CONFIG_MUNCH_TORCH` |  | a look: the module's type, subtype and status, its channel at the arbiter and whether it is ours |
| `serial` | L | `loader.c` | `CONFIG_SERIAL` |  |  |
| `ufs` | LU | `init.c`, `loader.c` | `CONFIG_UFS` |  |  |
| `ufs_probe` | LU | `init.c`, `loader.c` | `CONFIG_UFS_PROBE` |  |  |
| `var_hfs_new` | LU | `init.c`, `loader.c` | `CONFIG_VAR_HFS_NEW` |  | 1 permits DSU HFS+ formatting when the first block is empty. |

### User space (341)

| Argument | Layer | Read by | Configuration | Set by | Summary |
|---|---|---|---|---|---|
| `af_fast` | U | `camera_device.c` | `CONFIG_AF_FAST` |  | Measure each sweep point once and fit a parabola (default off) |
| `af_notify` | U | `camera_device.c` | `CONFIG_AF_NOTIFY` |  | Post AFOperationCompleted on the capture stream (default off) |
| `af_probe` | U | `camera_device.c` | `CONFIG_AF_PROBE` |  | Log CMCapture focus metadata lookups on iOS 16.5 20F66 (default off) |
| `af_status` | U | `camera_device.c` | `CONFIG_AF_STATUS` |  | Report tap focus progress, and with 2 include stability and lens position (default off) |
| `airplane` | U | `init.c` | `CONFIG_AIRPLANE` |  | 1 starts iOS in airplane mode with Wi-Fi kept on. |
| `anim_max` | U | `inject_sb.c` | `CONFIG_ANIM_MAX` |  |  |
| `app_hang_trace` | U | `munch_locationd.m` | `CONFIG_APP_HANG_TRACE` |  |  |
| `app_images` | U | `inject_ui.c` | `CONFIG_APP_IMAGES` |  |  |
| `appci` | U | `inject_appgl.c` | `CONFIG_APPCI` |  | Keep the app backend out of Core Image |
| `appgl` | U | `inject_appgl.c` | `CONFIG_APPGL` |  | Disable the app OpenGL ES backend |
| `appgl_bundle` | U | `inject_ui.c` | `CONFIG_APPGL_BUNDLE` |  | 0 disables fallback OpenGLES bundle/symbol lookup for app GL. |
| `appgl_lazy` | U | `inject_appgl.c` | `CONFIG_APPGL_LAZY` |  | Load on the first EAGLContext in apps without a direct OpenGLES dependency |
| `appgl_media` | U | `init.c` | `CONFIG_APPGL_MEDIA` |  | Enable the Core Image and Core Video bridges for eligible apps |
| `appmodel` | U | `inject_ui.c` | `CONFIG_APPMODEL` |  |  |
| `apps_token` | U | `ipainstall.m` | `CONFIG_APPS_TOKEN` |  |  |
| `at_home` | U | `inject_at.c` | `CONFIG_AT_HOME` |  | Route AssistiveTouch Home to /dev/hakios-touch (default 1; 0 disables the fallback) |
| `autounlock` | U | `inject_sb.c` | `CONFIG_AUTOUNLOCK` |  |  |
| `bb_state` | K | `hakios.munch_baseband.cpp` | `CONFIG_BB_STATE` |  | 1 publishes IOKit bootstage and BasebandState for the alternate X55 CommCenter bridge. |
| `bt` | K | `hakios.bt.c` | `CONFIG_BT` |  |  |
| `bt_again` | K | `hakios.bt.c` | `CONFIG_BT_AGAIN` |  | the second look this many seconds later (0: no second look; 30) |
| `bt_hid_test` | U | `inject_bthid.c` | `CONFIG_BT_HID_TEST` |  | 1 injects test Bluetooth keyboard/mouse events when bt_hid is active. |
| `bt_idle` | K | `hakios.munch_bt.c` | `CONFIG_BT_IDLE` |  | Bluetooth UART worker nap interval in ms while the controller sleeps (IBS). Keep 0 on POCO F4 if QCA6390 fails to acknowledge in-band wake. |
| `bt_irq` | K | `hakios.munch_bt.c` | `CONFIG_BT_IRQ` |  |  |
| `bt_rpa` | U | `inject_bthid.c` | `CONFIG_BT_RPA` |  | 1 sets LE random address before LE Create Connection (safe no-op on munch Skywalk H4BC). |
| `bt_trace` | U | `inject_bthid.c` | `CONFIG_BT_TRACE` |  | 1 logs bluetoothd HCI/SMP traffic (safe no-op on munch Skywalk H4BC). |
| `ca_frames` | U | `inject.c` | `CONFIG_CA_FRAMES` |  | Log CoreAnimation Metal frame statistics. |
| `ca_metal` | U | `inject.c` | `CONFIG_CA_METAL` |  | 1 enables the experimental CoreAnimation Metal compositor in backboardd. |
| `ca_metal_watchdog` | U | `inject.c` | `CONFIG_CA_METAL_WATCHDOG` |  | Watchdog for stalled CoreAnimation Metal frames. |
| `ca_metal_ycbcr` | U | `inject.c` | `CONFIG_CA_METAL_YCBCR` |  | Enable YCbCr Metal texture handling in CoreAnimation. |
| `ca_metallib` | U | `inject.c` | `CONFIG_CA_METALLIB` |  |  |
| `ca_probe` | U | `ca_probe.c` | `CONFIG_CA_PROBE` |  |  |
| `ca_prof` | U | `HakiosMetalCA.m` | `CONFIG_CA_PROF` |  |  |
| `ca_vbl` | U | `inject.c` | `CONFIG_CA_VBL` |  | CoreAnimation's frame clock from the display driver's refresh notifications |
| `caenv` | U | `inject.c`, `inject_sb.c` | `CONFIG_CAENV` |  | CoreAnimation's switches here as in the window server (inject.c), set before QuartzCore reads them |
| `cam_af_sample` | U | `camera_device.c` | `CONFIG_CAM_AF_SAMPLE` |  | Measure settled focus every third frame and skip locked focus |
| `cam_bigout` | U | `camera_device.c` | `CONFIG_CAM_BIGOUT` |  | 1-30 scales matching Photo-format video data output from preview every Nth frame; 0 turns off. |
| `cam_graphlog` | U | `inject_media.c` | `CONFIG_CAM_GRAPHLOG` |  | 1 logs capture graph output destinations, sizes, pixel formats and latency. |
| `cam_layerlog` | U | `inject_ui.c` | `CONFIG_CAM_LAYERLOG` |  | 1 traces preview layer notifications, image queue slots and sizes. |
| `cam_nofence` | U | `inject_media.c` | `CONFIG_CAM_NOFENCE` |  | 1 disables fence support in the mediaserverd preview image queue sink. |
| `cam_noprimary` | U | `inject_media.c` | `CONFIG_CAM_NOPRIMARY` |  | 0 re-enables primary capture rect modification in mediaserverd. |
| `cam_phy_base` | K | `hakios.munch_camera.c` | `CONFIG_CAM_PHY_BASE` |  |  |
| `cam_profile` | U | `camera_device.c` | `CONFIG_CAM_PROFILE` |  | Report per-stage timing for camera frames |
| `cam_rails` | K | `hakios.munch_camera.c` | `CONFIG_CAM_RAILS` |  |  |
| `cam_rgb` | U | `camera_device.c` | `CONFIG_CAM_RGB` |  | Enable the RGB run renderer and the live preview and QoS comparisons |
| `cam_sat` | U | `camera_device.c` | `CONFIG_CAM_SAT` |  | Adjust linear sRGB saturation (1–300 percent, default 100) |
| `cam_sinklog` | U | `inject_media.c` | `CONFIG_CAM_SINKLOG` |  | 1 traces preview sink enqueue attempts, primary rect and first displayed frame. |
| `cam_tone` | U | `camera_device.c` | `CONFIG_CAM_TONE` |  | Blend a contrast curve into sRGB gamma (0–100, default 0) |
| `cblog` | U | `inject.c` | `CONFIG_CBLOG` |  | CoreBrightness's own words on the console |
| `cc_d22` | U | `munch_commcenter_dsds.c` | `CONFIG_CC_D22` |  | 0 leaves CommCenter's hardware configuration getter alone instead of answering D22/D53g. |
| `cc_fade` | U | `inject_sb.c` | `CONFIG_CC_FADE` |  |  |
| `charge_cp` | K | `hakios.munch_battery.c` | `CONFIG_CHARGE_CP` |  | Enable the master pump over USB PD PPS on munch |
| `charge_cp_mw` | K | `hakios.munch_battery.c` | `CONFIG_CHARGE_CP_MW` |  | Set the PPS cap in decimal mW. Clamp below 5000 and refuse above 20000 |
| `cpu_suspend` | K | `psci_smp.c` | `CONFIG_CPU_SUSPEND` |  | a power-down state comes back at the reset vector -- LowResetVectorBase, which finds this core's |
| `cpu_suspend_min` | K | `psci_smp.c` | `CONFIG_CPU_SUSPEND_MIN` |  |  |
| `dl_max` | U | `inject_sb.c` | `CONFIG_DL_MAX` |  |  |
| `fpd_hfs` | U | `inject_fpd.m` | `CONFIG_FPD_HFS` |  | 0 disables File Provider eligibility for the Munch RAM or HFS+ data volume. |
| `fr_log` | U | `inject_ui.c` | `CONFIG_FR_LOG` |  |  |
| `fr_min` | U | `inject_ui.c` | `CONFIG_FR_MIN` |  | Raise UIKit frame-rate request ceilings to at least N fps (e.g. 120). |
| `fr_min_all` | U | `inject_ui.c` | `CONFIG_FR_MIN_ALL` |  | the applications' own too). After a home-screen swipe the page settles at 30 Hz for 0.25-1.5 s (logs/040002-catriple.log |
| `gl` | U | `inject.c`, `inject_sb.c` | `CONFIG_GL` |  | not even with a GPU; gl=1: also without one, by Mesa's software driver (slow; for working on eagl.c in QEMU) |
| `glcompile` | U | `inject.c` | `CONFIG_GLCOMPILE` |  |  |
| `glink_irq` | K | `hakios.ipcc.c` | `CONFIG_GLINK_IRQ` |  |  |
| `glno` | U | `inject.c` | `CONFIG_GLNO` |  |  |
| `glsb3` | U | `inject.c` | `CONFIG_GLSB3` |  |  |
| `glyes` | U | `inject.c` | `CONFIG_GLYES` |  | the renderer is made to answer that it has those functions after all |
| `gnss_seed_auth` | K | `hakios.munch_x55.c` | `CONFIG_GNSS_SEED_AUTH` |  |  |
| `gnss_seed_for` | U | `gnss_feed.m` | `CONFIG_GNSS_SEED_FOR` |  | Caps Wi-Fi updates at N seconds (default 120), or 20 s after the first accepted seed |
| `gnss_still` | U | `gnss_feed.m` | `CONFIG_GNSS_STILL` |  | Caps delivery to one fix every N seconds while stationary |
| `idle_set` | K | `hakios.idle.h` | `CONFIG_IDLE_SET` |  | 1 enables the measured idle polling intervals (glink, wifi, sound, mdm, haptic, net, mic, torch, and bt_idle). Use idle_set=1 bt_idle=0 on POCO F4 to keep QCA6390 Bluetooth awake. |
| `ioreport` | K | `MiniIOReport.cpp` | `CONFIG_IOREPORT` |  |  |
| `ipa_inspect` | U | `ipa_inspect_boot.h` | `CONFIG_IPA_INSPECT` |  | Show an IPA compatibility report before installation (RAM-only, default 0) |
| `ipa_sign` | U | `ipainstall.m` | `CONFIG_IPA_SIGN` |  |  |
| `ir` | K | `hakios.munch_ir.c` | `CONFIG_IR` |  | IR blaster on QUP0 SE2 (GPIO116, /dev/hakios-ir): 0 off, 1 probe/status only, 2 send frames via SE DMA. |
| `jb` | U | `init.c` | `CONFIG_JB` |  | an image with the prefix boots without it (the kit's start.bat asks at each boot) |
| `lang` | U | `init.c` | `CONFIG_LANG` |  | Seed RAM preferences before launchd (e.g. zh-Hans, zh-Hant). |
| `layercheck` | U | `inject_ui.c` | `CONFIG_LAYERCHECK` |  |  |
| `loc_photos_v2` | U | `loc_enable.m` | `CONFIG_LOC_PHOTOS_V2` |  |  |
| `loc_poll` | U | `loc_enable.m` | `CONFIG_LOC_POLL` |  |  |
| `logsave` | U | `logsave.c` | `CONFIG_LOGSAVE` |  | 0 disables capturing the console into RAM-backed /private/var/log/hakios. |
| `logsave_dark_ms` | U | `logsave.c` | `CONFIG_LOGSAVE_DARK_MS` |  | Poll console logs every 200-2000 ms while the panel is blanked. |
| `logsave_rotate` | U | `logsave.c` | `CONFIG_LOGSAVE_ROTATE` |  | Rotate logs at N MiB and compress closed segments (0: one file per boot). |
| `lowbatt` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT` |  | 1 enables clean shutdown when battery voltage/SoC runs critically low without a charger. |
| `lowbatt_force_s` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_FORCE_S` |  | Maximum seconds to wait for clean shutdown before forcing halt. |
| `lowbatt_mv` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_MV` |  | Voltage threshold in mV for low-battery shutdown. |
| `lowbatt_off` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_OFF` |  | With lowbatt=1: 1 powers off via PSCI SYSTEM_OFF, 0 returns to the loader so logs stay fetchable over USB. |
| `lowbatt_reads` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_READS` |  | Consecutive low-voltage readings required before shutdown. |
| `lowbatt_test` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_TEST` |  | With lowbatt=1: simulates low battery after 60 s (or N s if N >= 2). |
| `lsd_hrn` | U | `inject_lsd.m` | `CONFIG_LSD_HRN` |  | 0 leaves +[LSHRNSupport deviceConfiguredForHRN] unpatched. |
| `m2v_utrace` | U | `HakiosMetalCA.m` | `CONFIG_M2V_UTRACE` |  | Turnip's GPU trace of every render pass (u_trace) into a file, printed during the run |
| `mad_eap` | U | `inject_mad.m` | `CONFIG_MAD_EAP` |  | 1 makes the 802.1X client's MobileActivation query return unavailable immediately. |
| `mad_fast` | U | `inject_mad.m` | `CONFIG_MAD_FAST` |  | 0 disables the immediate unactivated identity reply to apsd. |
| `mdm_idle` | K | `hakios.munch_modem.c`, `hakios.munch_x55.c` | `CONFIG_MDM_IDLE` |  |  |
| `mdm_irq` | K | `hakios.munch_modem.c` | `CONFIG_MDM_IRQ` |  | Wake the X55 mission on PCIe2 MSI when mdm_idle is enabled |
| `metal_air_cache` | U | `alioth_metal.m` | `CONFIG_METAL_AIR_CACHE` |  |  |
| `metal_air_disk` | U | `alioth_metal.m` | `CONFIG_METAL_AIR_DISK` |  |  |
| `metal_all` | U | `HakiosMetalCA.m` | `CONFIG_METAL_ALL` |  |  |
| `metal_apps` | U | `metal_allow.h` | `CONFIG_METAL_APPS` |  | Allow all installed apps by default |
| `metal_bind_filter` | U | `alioth_metal.m` | `CONFIG_METAL_BIND_FILTER` |  |  |
| `metal_blit` | U | `HakiosMetalCA.m` | `CONFIG_METAL_BLIT` |  |  |
| `metal_ca_uber` | U | `HakiosMetalCA.m` | `CONFIG_METAL_CA_UBER` |  |  |
| `metal_cache` | U | `HakiosMetalCA.m` | `CONFIG_METAL_CACHE` |  |  |
| `metal_damage` | U | `HakiosMetalCA.m` | `CONFIG_METAL_DAMAGE` |  | every commit copy of a surface target whole (the stalefix run's), not only its damage |
| `metal_defer` | U | `HakiosMetalCA.m` | `CONFIG_METAL_DEFER` |  | this queue's command buffers recorded by a thread of hakios-metal's own (deferred recording), so that the window server's render thread does not wait |
| `metal_draw_lean` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_LEAN` |  |  |
| `metal_draw_mark` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_MARK` |  | 1 writes per-draw progress marks for GPU hang captures. |
| `metal_draw_phases` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_PHASES` |  |  |
| `metal_drawable_peek` | U | `alioth_metal.m` | `CONFIG_METAL_DRAWABLE_PEEK` |  |  |
| `metal_dump` | U | `HakiosMetalCA.m` | `CONFIG_METAL_DUMP` |  |  |
| `metal_dump_air` | U | `alioth_metal.m` | `CONFIG_METAL_DUMP_AIR` |  |  |
| `metal_fbfetch_sysmem` | U | `alioth_metal.m` | `CONFIG_METAL_FBFETCH_SYSMEM` |  |  |
| `metal_fd_ccu_once` | U | `alioth_metal.m` | `CONFIG_METAL_FD_CCU_ONCE` |  |  |
| `metal_fd_debug` | U | `alioth_metal.m` | `CONFIG_METAL_FD_DEBUG` |  |  |
| `metal_fd_lrzfb` | U | `alioth_metal.m` | `CONFIG_METAL_FD_LRZFB` |  |  |
| `metal_fd_mv_track` | U | `alioth_metal.m` | `CONFIG_METAL_FD_MV_TRACK` |  |  |
| `metal_fd_nonpos_pad` | U | `alioth_metal.m` | `CONFIG_METAL_FD_NONPOS_PAD` |  |  |
| `metal_fd_syncdraw` | U | `alioth_metal.m` | `CONFIG_METAL_FD_SYNCDRAW` |  |  |
| `metal_fd_trace` | U | `alioth_metal.m` | `CONFIG_METAL_FD_TRACE` |  |  |
| `metal_fd_vsc` | U | `alioth_metal.m` | `CONFIG_METAL_FD_VSC` |  |  |
| `metal_few_hops` | U | `alioth_metal.m` | `CONFIG_METAL_FEW_HOPS` |  | fewer queue hops: a commit puts no block on the run queue while its drain is running anyway |
| `metal_flutter` | U | `metal_allow.h` | `CONFIG_METAL_FLUTTER` |  | Allow apps with an embedded Flutter framework outside the allow-list |
| `metal_fncache_keep` | U | `alioth_metal.m` | `CONFIG_METAL_FNCACHE_KEEP` |  | Keep compiled Metal function cache entries longer. |
| `metal_fp_contract` | U | `alioth_metal.m` | `CONFIG_METAL_FP_CONTRACT` |  | 1 enables floating-point contraction in Metal shaders. |
| `metal_fps` | U | `HakiosMetalCA.m` | `CONFIG_METAL_FPS` |  | once per attachment 1 texture a Tbds draw meets (at most 24), what hm_ca_att1_note saw of it and the load |
| `metal_fs_dbl_max` | U | `alioth_metal.m` | `CONFIG_METAL_FS_DBL_MAX` |  | Max vec4 register footprint (2-1024) for 128-thread fragment waves. |
| `metal_fs_end_nops` | U | `alioth_metal.m` | `CONFIG_METAL_FS_END_NOPS` |  |  |
| `metal_fs_switch_label` | U | `alioth_metal.m` | `CONFIG_METAL_FS_SWITCH_LABEL` |  |  |
| `metal_gmem` | U | `HakiosMetalCA.m` | `CONFIG_METAL_GMEM` |  |  |
| `metal_gmem_draws` | U | `HakiosMetalCA.m` | `CONFIG_METAL_GMEM_DRAWS` |  | GMEM for a pass whose like had at least N draws in the frame before (hakios_metal_cb_set_gmem_min_draws), sysmem for the rest; 56 when not given, 0 |
| `metal_gmem_off` | U | `HakiosMetalCA.m` | `CONFIG_METAL_GMEM_OFF` |  |  |
| `metal_gmem_search` | U | `alioth_metal.m` | `CONFIG_METAL_GMEM_SEARCH` |  |  |
| `metal_gpu_t2t` | U | `alioth_metal.m` | `CONFIG_METAL_GPU_T2T` |  |  |
| `metal_gpu_times` | U | `alioth_metal.m` | `CONFIG_METAL_GPU_TIMES` |  |  |
| `metal_gpu_trace` | U | `alioth_metal.m` | `CONFIG_METAL_GPU_TRACE` |  |  |
| `metal_half_f32` | U | `alioth_metal.m` | `CONFIG_METAL_HALF_F32` |  |  |
| `metal_index_walk` | U | `alioth_metal.m` | `CONFIG_METAL_INDEX_WALK` |  |  |
| `metal_ir3_debug` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_DEBUG` |  |  |
| `metal_ir3_no_ei` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_NO_EI` |  |  |
| `metal_ir3_stats` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_STATS` |  | 1 prints per-shader ir3 compile/cache statistics to the console. |
| `metal_ir3_threads` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_THREADS` |  |  |
| `metal_keep_desc` | U | `alioth_metal.m` | `CONFIG_METAL_KEEP_DESC` |  |  |
| `metal_lazy_memoryless` | U | `alioth_metal.m` | `CONFIG_METAL_LAZY_MEMORYLESS` |  |  |
| `metal_loop_cap` | U | `alioth_metal.m` | `CONFIG_METAL_LOOP_CAP` |  |  |
| `metal_luma_boost` | U | `HakiosMetalCA.m` | `CONFIG_METAL_LUMA_BOOST` |  |  |
| `metal_m2v` | U | `HakiosMetalCA.m` | `CONFIG_METAL_M2V` |  |  |
| `metal_max_samples` | U | `alioth_metal.m` | `CONFIG_METAL_MAX_SAMPLES` |  |  |
| `metal_memoryless` | U | `alioth_metal.m` | `CONFIG_METAL_MEMORYLESS` |  | 0 disables the Metal memoryless render-target capability. |
| `metal_memoryless_pool` | U | `alioth_metal.m` | `CONFIG_METAL_MEMORYLESS_POOL` |  | 1 pools memoryless Metal textures across passes. |
| `metal_mixed_sizes` | U | `alioth_metal.m` | `CONFIG_METAL_MIXED_SIZES` |  |  |
| `metal_msaa_clear` | U | `alioth_metal.m` | `CONFIG_METAL_MSAA_CLEAR` |  |  |
| `metal_msaa_ubwc` | U | `alioth_metal.m` | `CONFIG_METAL_MSAA_UBWC` |  |  |
| `metal_nodefer` | U | `alioth_metal.m` | `CONFIG_METAL_NODEFER` |  |  |
| `metal_out_once` | U | `alioth_metal.m` | `CONFIG_METAL_OUT_ONCE` |  | Copies shader outputs out once when the shader stores them on multiple paths |
| `metal_packed16_high` | U | `alioth_metal.m` | `CONFIG_METAL_PACKED16_HIGH` |  |  |
| `metal_pred_max` | U | `alioth_metal.m` | `CONFIG_METAL_PRED_MAX` |  | Max NIR instructions for predicating divergent if-arms (0 = Mesa default; e.g. 16 branches wider arms). |
| `metal_present_after_gpu` | U | `alioth_metal.m` | `CONFIG_METAL_PRESENT_AFTER_GPU` |  |  |
| `metal_profile` | U | `alioth_metal.m` | `CONFIG_METAL_PROFILE` |  | is refused by the kernel: the GPU cannot take such memory (alioth_drawable.m says which answer that is) |
| `metal_ptr_slots` | U | `alioth_metal.m` | `CONFIG_METAL_PTR_SLOTS` |  | Translates pointers kept in locals and arrays of texture handles |
| `metal_run_thread` | U | `alioth_metal.m` | `CONFIG_METAL_RUN_THREAD` |  |  |
| `metal_skip` | U | `HakiosMetalCA.m` | `CONFIG_METAL_SKIP` |  |  |
| `metal_skip_draws` | U | `alioth_metal.m` | `CONFIG_METAL_SKIP_DRAWS` |  |  |
| `metal_spec_control` | U | `HakiosMetalCA.m` | `CONFIG_METAL_SPEC_CONTROL` |  | analyze the shader to specialize only on its control bytes |
| `metal_state_stream` | U | `alioth_metal.m` | `CONFIG_METAL_STATE_STREAM` |  | freedreno streams a draw's state groups out of the submit's own BOs -- no BO reference and release per group, no table lookup for a BO it just |
| `metal_stats` | U | `alioth_metal.m` | `CONFIG_METAL_STATS` |  |  |
| `metal_strict` | U | `alioth_metal.m` | `CONFIG_METAL_STRICT` |  |  |
| `metal_submit_now` | U | `alioth_metal.m` | `CONFIG_METAL_SUBMIT_NOW` |  | a command buffer's work sent to the kernel at its commit: rwa_fence_peek right after rwa_flush |
| `metal_tile_depth` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_DEPTH` |  |  |
| `metal_tile_resolve` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_RESOLVE` |  |  |
| `metal_tile_skip` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_SKIP` |  |  |
| `metal_tile_unresolve` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_UNRESOLVE` |  | 0 disables tile unresolve for multisample Metal textures. |
| `metal_trace` | U | `HakiosMetalCA.m` | `CONFIG_METAL_TRACE` |  |  |
| `metal_ubo_align` | U | `alioth_metal.m` | `CONFIG_METAL_UBO_ALIGN` |  |  |
| `metal_ubwc_clear` | U | `alioth_metal.m` | `CONFIG_METAL_UBWC_CLEAR` |  |  |
| `metal_upload` | U | `alioth_metal.m` | `CONFIG_METAL_UPLOAD` |  |  |
| `metal_vs_end_nops` | U | `alioth_metal.m` | `CONFIG_METAL_VS_END_NOPS` |  |  |
| `metal_wait_batch` | U | `alioth_metal.m` | `CONFIG_METAL_WAIT_BATCH` |  | the wait queue waits once for the newest fence of the buffers flushed so far and completes those |
| `metal_wait_qos` | U | `alioth_metal.m` | `CONFIG_METAL_WAIT_QOS` |  |  |
| `metal_watch` | U | `inject.c` | `CONFIG_METAL_WATCH` |  |  |
| `metal_work_lazy` | U | `alioth_metal.m` | `CONFIG_METAL_WORK_LAZY` |  |  |
| `metal_work_pool` | U | `alioth_metal.m` | `CONFIG_METAL_WORK_POOL` |  |  |
| `metal_ycbcr` | U | `alioth_metal.m` | `CONFIG_METAL_YCBCR` |  |  |
| `metal_zonly_sysmem` | U | `alioth_metal.m` | `CONFIG_METAL_ZONLY_SYSMEM` |  | 1 renders large depth-only shadow passes in sysmem instead of tiles. |
| `motion_hook` | U | `inject_motion.c` | `CONFIG_MOTION_HOOK` |  | CoreMotion left as it is (to tell what is ours from what is not) |
| `mrui_metal` | U | `inject_alioth_metal.c`, `inject_ui.c`, `metal_allow.h` | `CONFIG_MRUI_METAL` |  | Enable the experimental MediaRemoteUI Metal path (default off) |
| `mrui_nobackdrop` | U | `inject_ui.c` | `CONFIG_MRUI_NOBACKDROP` |  | Show Now Playing without the Metal cover backdrop (Munch RAM default) |
| `munch_abm_nv_guard` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ABM_NV_GUARD` |  | Block explicit QMI profile and nonvolatile management requests on impl2 |
| `munch_alt_ims` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ALT_IMS` |  |  |
| `munch_alt_rtpok` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ALT_RTPOK` |  |  |
| `munch_alt_vops` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ALT_VOPS` |  |  |
| `munch_apn` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_APN` |  |  |
| `munch_bt` | K | `hakios.munch_bt.c` | `CONFIG_MUNCH_BT` |  |  |
| `munch_bt_audio` | U | `init.c` | `CONFIG_MUNCH_BT_AUDIO` |  | Exposes the staged Bluetooth HAL to CoreAudio on RAM boots |
| `munch_bt_rfr` | K | `hakios.munch_bt.c` | `CONFIG_MUNCH_BT_RFR` |  | Enables UART RX flow control for the iOS bridge |
| `munch_cam` | K | `hakios.munch_camera.c` | `CONFIG_MUNCH_CAM` |  | read IDs from the three Camera.app sensors |
| `munch_cc_actrace` | U | `munch_commcenter_actrace.c` | `CONFIG_MUNCH_CC_ACTRACE` |  |  |
| `munch_cc_kernel_data` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_CC_KERNEL_DATA` |  |  |
| `munch_cc_ticket` | U | `munch_commcenter_ticket.c` | `CONFIG_MUNCH_CC_TICKET` |  |  |
| `munch_cc_trace` | U | `munch_commcenter_trace.m` | `CONFIG_MUNCH_CC_TRACE` |  | 1 logs CommCenter XPC request names and reply shapes (never values). |
| `munch_cell_page` | U | `munch_cell_settings.m` | `CONFIG_MUNCH_CELL_PAGE` |  | Use the X55 Cellular Data page with kernel telephony |
| `munch_charge` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE` |  |  |
| `munch_charge_limit` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE_LIMIT` |  |  |
| `munch_charge_qc` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE_QC` |  | Enable QC2/QC3 up to 9 V on munch (default 0, requires munch_charge_typec=1) |
| `munch_charge_typec` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE_TYPEC` |  | Enable Type-C input current and JEITA charge limits on munch (default 0) |
| `munch_charger_look` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGER_LOOK` |  |  |
| `munch_commcenter` | KU | `hakios.munch_x55.c`, `init.c`, `munch_cell_settings.m`, `munch_commcenter_sms.m`, `munch_locationd.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_COMMCENTER` |  | Publish the 20F66 native CommCenter bridge on the RAM SIM profile |
| `munch_dsds` | KU | `hakios.munch_x55.c`, `munch_commcenter_dsds.c` | `CONFIG_MUNCH_DSDS` |  | 1 enables dual SIM (DSDS shim and second slot); 2 also logs label probes. |
| `munch_flip` | K | `hakios.munch_flip.c` | `CONFIG_MUNCH_FLIP` |  |  |
| `munch_fp` | K | `hakios.munch_fp.c` | `CONFIG_MUNCH_FP` |  |  |
| `munch_loc_enable` | U | `loc_enable.m` | `CONFIG_MUNCH_LOC_ENABLE` |  | Leaves Location Services' switch as iOS has it (default 1: on, as alioth) |
| `munch_modem_ap2mdm` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_AP2MDM` |  |  |
| `munch_modem_assist` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_ASSIST` |  | Enables XTRA and UTC injection with munch_modem_loc |
| `munch_modem_ats` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_ATS` |  |  |
| `munch_modem_cached` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_CACHED` |  |  |
| `munch_modem_cold` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_COLD` |  | Skip the pre-link GPIO shutdown handshake (2: run91's plain 2 mA AP2MDM handshake) |
| `munch_modem_crash_reason` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_CRASH_REASON` |  | Read bounded Sahara reset diagnostics and the masked modem SMEM crash reason |
| `munch_modem_cycle` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_CYCLE` |  | Legacy alias for the mission PCIe cycle setting |
| `munch_modem_data` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `inject_sms.m`, `munch_cell_settings.m`, `munch_voice_phone.m`, `net_test.m` | `CONFIG_MUNCH_MODEM_DATA` |  |  |
| `munch_modem_done_cycle` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_DONE_CYCLE` |  | Opt in to the immediate Sahara DONE cycle (default 0) |
| `munch_modem_dsd_probe` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_DSD_PROBE` |  | Skip DSD client bind and status probes for the two GW subscriptions |
| `munch_modem_impl2_dump` | K | `hakios.munch_pcie2.c` | `CONFIG_MUNCH_MODEM_IMPL2_DUMP` |  | Answer X55 Sahara crash dumps with bounded RAM diagnostics and restart the image list (impl=2, default 1) |
| `munch_modem_ipv6` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `net_test.m` | `CONFIG_MUNCH_MODEM_IPV6` |  | Select an IPv6 PDN on IP_HW0 when modem data is enabled |
| `munch_modem_keep` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_KEEP` |  |  |
| `munch_modem_l23_abort` | K | `hakios.munch_pcie2.c` | `CONFIG_MUNCH_MODEM_L23_ABORT` |  | Abort mission PM, keeping the link, when PME_Turn_Off gets no L23 ready (0: old PERST cycle) |
| `munch_modem_l23_rounds` | K | `hakios.munch_modem.c`, `hakios.munch_pcie2.c` | `CONFIG_MUNCH_MODEM_L23_ROUNDS` |  | Number of PME requests during mission PM (1..15) |
| `munch_modem_live_handoff` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_LIVE_HANDOFF` |  | Keep the live AMSS link with the legacy SIM profile L0 vote |
| `munch_modem_loc` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_LOC` |  |  |
| `munch_modem_m3_linux` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_LINUX` |  |  |
| `munch_modem_m3_ms` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_MS` |  | Delay M3 by this many milliseconds after AMSS (default 0) |
| `munch_modem_m3_nowake` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_NOWAKE` |  | Release wake when requesting M3 |
| `munch_modem_m3_retry_ms` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_RETRY_MS` |  |  |
| `munch_modem_m3_strict` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_STRICT` |  | Require M3 before PCIe suspend (default 0 with wake held) |
| `munch_modem_m3_wait_ms` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_WAIT_MS` |  | Wait for the M3 transition. |
| `munch_modem_manifest` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_MANIFEST` |  |  |
| `munch_modem_mission_cycle` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_MISSION_CYCLE` |  |  |
| `munch_modem_msi` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_MSI` |  |  |
| `munch_modem_online` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_ONLINE` |  |  |
| `munch_modem_online_prep` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_ONLINE_PREP` |  |  |
| `munch_modem_opmode` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_OPMODE` |  |  |
| `munch_modem_phys` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_PHYS` |  | the boot ROM is given the copy's physical address instead of the one our SMMU context shows it at |
| `munch_modem_pm_aspm` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_PM_ASPM` |  | Enable supported RC2 L1/L1SS and endpoint CLKREQ on mission resume |
| `munch_modem_pm_legacy` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_PM_LEGACY` |  | Use the previous PCIe mission cycle when set to 1 |
| `munch_modem_qrtr_rehello` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_QRTR_REHELLO` |  | Reply to each X55 node again after its QRTR BYE. |
| `munch_modem_refgen_100` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_REFGEN_100` |  | Use Android's 100 MHz reference generator on mission resume |
| `munch_modem_restart_secs` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_RESTART_SECS` |  | Accept a post-Sahara restart within this many seconds |
| `munch_modem_sahara_echo_mode` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_SAHARA_ECHO_MODE` |  | Echo modes 1 and 3 on continuation HELLO (default 0 selects image transfer) |
| `munch_modem_sahara_secs` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_SAHARA_SECS` |  |  |
| `munch_modem_secondary_gw` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_SECONDARY_GW` |  | The second SIM's GW session alone (munch_dsds=1 sets it); 0 with munch_dsds=1 leaves it off |
| `munch_modem_secs` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_SECS` |  |  |
| `munch_modem_sim` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `init.c`, `inject_sb.c`, `inject_sms.m`, `munch_cell_settings.m`, `munch_voice_phone.m`, `net_test.m` | `CONFIG_MUNCH_MODEM_SIM` |  | Run SIM and signal on the X55 for the RAM boot session (2: the bridge only, stock CommCenter alone) |
| `munch_modem_sms` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `inject_sms.m`, `munch_commcenter_sms.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_MODEM_SMS` |  | Enable WMS for the Messages bridge on the RAM SIM/data profile |
| `munch_modem_socreset` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_SOCRESET` |  | a fresh boot ROM first. Android warm-resets the X55 through its PMIC's power-on block before the boot loader goes over BHI; that block's channel at |
| `munch_modem_tbu` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_TBU` |  |  |
| `munch_modem_telephony` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TELEPHONY` |  |  |
| `munch_modem_tftp_blk` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TFTP_BLK` |  |  |
| `munch_modem_tftp_harden` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TFTP_HARDEN` |  | Reclaim stalled TFTP slots under load |
| `munch_modem_tftp_window` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TFTP_WINDOW` |  |  |
| `munch_modem_time` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TIME` |  | Skips both calendar and network UTC injection when assistance is enabled |
| `munch_modem_warm_retrain` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_WARM_RETRAIN` |  | the warm retrain first, as before |
| `munch_modem_watch` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_WATCH` |  |  |
| `munch_modem_xtra` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_XTRA` |  | Skips predicted orbit upload when assistance is enabled |
| `munch_modem_xtra_msg` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_XTRA_MSG` |  | Forces LOC orbit message 0x35 (0xa7 also supported) |
| `munch_modem_xtra_part` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_XTRA_PART` |  | Sets the size of each orbit part (64–1024 bytes) |
| `munch_torch_ma` | K | `hakios.munch_torch.c` | `CONFIG_MUNCH_TORCH_MA` |  |  |
| `munch_torch_secs` | K | `hakios.munch_torch.c` | `CONFIG_MUNCH_TORCH_SECS` |  |  |
| `munch_wifi_autojoin` | U | `hk_wifijoin.c` | `CONFIG_MUNCH_WIFI_AUTOJOIN` |  | 1 enables hk_wifijoin to re-associate known networks through wifid. |
| `munch_wifi_irq` | K | `hakios.munch_mhi.c` | `CONFIG_MUNCH_WIFI_IRQ` |  | 2 enables MHI IRQ vectors 0-2 to wake the QRTR poller. |
| `notify_ask` | U | `inject_notify.c` | `CONFIG_NOTIFY_ASK` |  | Restore native notification authorization prompts (default 0) |
| `np_probe` | U | `inject_np.m` | `CONFIG_NP_PROBE` |  |  |
| `pb_store` | U | `inject_pb.m` | `CONFIG_PB_STORE` |  |  |
| `pcie2_cardsub` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_CARDSUB` |  |  |
| `pcie2_dsds_probe` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_DSDS_PROBE` |  | Read both subscriptions on separate NAS clients |
| `pcie2_eetrace` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_EETRACE` |  | sample BHI_EXECENV and BHI_STATUS every millisecond for the first 500 ms after the doorbell, logging every change |
| `pcie2_ims_f0v4` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMS_F0V4` |  | the accepted leg f0 itself (APN "ims", profile 2, mux 4, 0x32 = 0xff) runs family 4 first instead of 6; the captured |
| `pcie2_ims_v4` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMS_V4` |  |  |
| `pcie2_imsdcm_ask_family` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMSDCM_ASK_FAMILY` |  |  |
| `pcie2_imsdcm_keep_ask` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMSDCM_KEEP_ASK` |  |  |
| `pcie2_imsdcm_nobind` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMSDCM_NOBIND` |  | run 205643's stack asked the daemon (0x20) without ever sending its bind (0x21), so the bound/ready gates |
| `pcie2_keep` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_KEEP` |  | leave the endpoint's PERST alone |
| `pcie2_no_sms` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_NO_SMS` |  |  |
| `pcie2_nr` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_NR` |  |  |
| `pcie2_pdc_cmcc` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PDC_CMCC` |  |  |
| `pcie2_pdc_keep` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PDC_KEEP` |  | the CMCC selection stays for the whole boot |
| `pcie2_perst` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PERST` |  |  |
| `pcie2_perst_early` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PERST_EARLY` |  |  |
| `pcie2_pon_late` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PON_LATE` |  |  |
| `pcie2_power` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_POWER` |  |  |
| `pcie2_survey` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_SURVEY` |  |  |
| `pcie2_uiswitch` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_UISWITCH` |  |  |
| `pcie_hold` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_HOLD` |  |  |
| `pcie_mhi_wait` | K | `hakios.munch_mhi.c` | `CONFIG_PCIE_MHI_WAIT` |  |  |
| `pcie_probe` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_PROBE` |  |  |
| `pcie_qrtr_wait` | K | `hakios.munch_mhi.c` | `CONFIG_PCIE_QRTR_WAIT` |  |  |
| `pcie_rddm` | K | `hakios.munch_mhi.c` | `CONFIG_PCIE_RDDM` |  |  |
| `pcie_slow` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_SLOW` |  |  |
| `pcie_wait` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_WAIT` |  |  |
| `pointer_ctx` | U | `inject.c` | `CONFIG_POINTER_CTX` |  |  |
| `power_hold` | U | `inject_sb.c` | `CONFIG_POWER_HOLD` |  |  |
| `prof` | K | `hakios_prof.c` | `CONFIG_PROF` |  |  |
| `prof_after` | K | `hakios_prof.c` | `CONFIG_PROF_AFTER` |  |  |
| `prof_name` | K | `hakios_prof.c` | `CONFIG_PROF_NAME` |  |  |
| `prof_secs` | K | `hakios_prof.c` | `CONFIG_PROF_SECS` |  |  |
| `prof_us` | K | `hakios_prof.c` | `CONFIG_PROF_US` |  |  |
| `ramfs_keep_mb` | K | `ramfs.c` | `CONFIG_RAMFS_KEEP_MB` |  |  |
| `ramfs_mb` | K | `ramfs.c` | `CONFIG_RAMFS_MB` |  |  |
| `ramfs_physmap` | K | `ramfs.c` | `CONFIG_RAMFS_PHYSMAP` |  |  |
| `ramfs_swap` | K | `ramfs.c` | `CONFIG_RAMFS_SWAP` |  |  |
| `return_trace` | K | `hakios.munch_flip.c` | `CONFIG_RETURN_TRACE` |  | on the way back to the loader (loader_return.c), whether INTF_1 still sends frames after each step |
| `sb_delay` | U | `inject_sb.c` |  | xl (XL_SB_DELAY) |  |
| `sb_reflect` | U | `inject_sb.c` | `CONFIG_SB_REFLECT` |  | Print startup status-bar method diagnostics (default 0) |
| `search_model` | U | `inject_search.m` | `CONFIG_SEARCH_MODEL` |  | Return a file error when a canned Spotlight model is missing (default on for Munch, off elsewhere) |
| `sensor_dark` | U | `inject.c` | `CONFIG_SENSOR_DARK` |  | 1 samples orientation and light once per second while blanked. |
| `sleep_census` | K | `hakios.sleep_census.c` | `CONFIG_SLEEP_CENSUS` |  | 1 logs which drivers keep the phone awake while the screen is off. |
| `sleep_census_apss` | K | `hakios.sleep_census.c` | `CONFIG_SLEEP_CENSUS_APSS` |  | on the phone (12-13) the first look's read here took a bus error (SError) and panicked; - the application processors' RPMh voter, DRV 2 of apps_rsc |
| `sleep_wake_after` | K | `psci_smp.c` | `CONFIG_SLEEP_WAKE_AFTER` |  |  |
| `sound_amp_strict` | K | `hakios.munch_amp.c` | `CONFIG_SOUND_AMP_STRICT` |  |  |
| `sound_dump` | K | `hakios.munch_amp.c` | `CONFIG_SOUND_DUMP` |  |  |
| `state_shaders` | U | `ipainstall.m` | `CONFIG_STATE_SHADERS` |  | 1 saves compiled shaders and Metal translations inside saved app states. |
| `switcher_wallpaper` | U | `inject_sb.c` | `CONFIG_SWITCHER_WALLPAPER` |  |  |
| `sysapps_rescan` | U | `ipainstall.m` | `CONFIG_SYSAPPS_RESCAN` |  | 1 rescans and re-registers /Applications/*.app when the system image changes on a kept data volume; 2 rescans every boot. |
| `tap_to_wake` | U | `inject_sb.c` | `CONFIG_TAP_TO_WAKE` |  | 0 seeds Tap to Wake off, 1 retains iOS default. |
| `tel_old` | U | `hk_telephony.m` | `CONFIG_TEL_OLD` |  |  |
| `torch_idle` | K | `hakios.munch_torch.c` | `CONFIG_TORCH_IDLE` |  |  |
| `tu_debug` | U | `HakiosMetalCA.m` | `CONFIG_TU_DEBUG` |  | Turnip's TU_DEBUG in the window server (sysmem, gmem, forcebin, ...) |
| `ui_lite` | U | `inject_sb.c` | `CONFIG_UI_LITE` |  | the system's own "Reduce Transparency" and "Reduce Motion" (Settings, Accessibility), for this |
| `usb_trust_retry` | U | `usbmux.c` | `CONFIG_USB_TRUST_RETRY` |  |  |
| `var_fix` | U | `init.c` | `CONFIG_VAR_FIX` |  | the ACL is put back in place, the data kept |
| `var_fix_clean` | U | `init.c` | `CONFIG_VAR_FIX_CLEAN` |  | each directory named .broken-* directly in those two folders is removed with all it holds -- before var_fix, so that this boot's own moves stay to be |
| `var_hfs_mask` | U | `init.c` | `CONFIG_VAR_HFS_MASK` |  |  |
| `voice_below` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_BELOW` |  | Minimum call attenuation in eighths of a dB (96 through 768) |
| `voice_codec_diag` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_CODEC_DIAG` |  | Subscribe to numeric QMI VOICE speech codec diagnostics |
| `voice_cvp` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_CVP` |  | CVP media-format API. Stage 3 requires the stereo mixer in API 2 |
| `voice_qrtr_fwd` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_QRTR_FWD` |  | Forward services and QRTR datagrams between X55 and ADSP. |
| `voice_route` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_ROUTE` |  | Initial output for voice_audio=3: receiver (0) or speaker (1) |
| `voice_route_ios` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_ROUTE_IOS` |  | Enable the receiver HAL route and InCallService Speaker toggle |
| `voice_sat` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_SAT` |  | Enable the ADSP mhi_sat link and the X55 offload event ring |
| `voice_servreg_fwd` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_SERVREG_FWD` |  | Forward only QRTR service registry (64) between X55 and ADSP. |
| `voice_volume` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_VOLUME` |  | Call downlink volume from 0 through 100 |
| `voice_vsid` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_VSID` |  | Override the passive session ID. Zero follows the active line |
| `wallpaper_cache` | U | `inject_sb.c` | `CONFIG_WALLPAPER_CACHE` |  | the window that shows the wallpaper rasterized by the window server (CALayer's shouldRasterize), drawn from one texture instead of composed again |
| `wallpaper_freeze` | U | `inject_sb.c` | `CONFIG_WALLPAPER_FREEZE` |  | the wallpaper as one still picture |
| `wds_apn_local` | K | `hakios.munch_baseband.cpp` | `CONFIG_WDS_APN_LOCAL` |  |  |
| `weather_standin` | U | `weather_standin.m` | `CONFIG_WEATHER_STANDIN` |  |  |
