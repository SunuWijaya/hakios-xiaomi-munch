# Boot-arguments

Made by `tools/boot-args.py --markdown`; CI fails if it is out of date with the source (`tools/boot-args.py --check`).

Every argument that the kernel, the loader or user space of this port reads, and which file reads it. **996 arguments**: 716 read by the kernel, 43 by the loader, 306 by user space (one is read in more than one place).

This is a catalogue of what exists and who reads it, not a manual. What an argument means is in the head of the file that reads it. The stable switches have a symbol in the configuration (`tools/hakios-config.py help SYMBOL`, `docs/configs.md`); the rest are the knobs of bring-up (a driver's steps, pauses, traces, test modes) and can change with the driver. Any of them can be given in a configuration with `CONFIG_BOOTARGS="name=value ..."`, which checks that each name is in this list. What the arguments of the two Metal paths do: [Metal on the Adreno](reference/metal.md#boot-arguments).

Layers: **K** the kernel, **L** the loader, **U** user space (through `sysctl kern.bootargs`).

## Munch feature options

| Argument | Behavior |
|---|---|
| `airplane` | 1 starts iOS in airplane mode with Wi-Fi kept on (the three settings iOS writes, each only when absent; alioth e6aec69). Default 0. |
| `amp_lead_ms` | Hold sound start back N ms (0-200) while TFA9874 amplifiers wake so clicks are not clipped. Default 40 (munch defaults). |
| `appgl_bundle` | The default since 2026-12-23 (appgl_bundle=0 turns it off): an app with our OpenGL ES of its own that looks gl* functions up by name through OpenGLES's bundle (`CFBundleGetBundleWithIdentifier("com.apple.opengles")`, then `CFBundleGetFunctionPointerForName`: media_kit's video output, libmpv, issue #16) gets them: a bundle not found for that identifier is made from OpenGLES.framework's path, and a name it answers NULL for is looked up in OpenGLES's own image (its exports go through our table, as the app's own gl* calls do), then in Mesa (`OSMesaGetProcAddress`: names Apple's OpenGLES never exported, which our OpenGL ES 3.2 and its extensions offer and iOS's 3.0 does not). With appgl_bundle=0, only a log: the first answers of both calls for OpenGLES (`hakios-appgl: APP: OpenGLES's bundle ...` on the console), in apps with our OpenGL ES (`userland/src/inject_appgl.c`). PiliPlus 2.2.1 played video with hardware decoding on with it, for the reporter and here. Ported from xiongnemo/hakios-alioth 51ae2c3a, 450b1d70 and b50f0caf. |
| `bb_state` | 1 publishes IOKit bootstage and BasebandState for the alternate X55 CommCenter bridge. Default 0. |
| `blk_wfe` | 1 enables an event-stream wait in the loader's block mailbox loop. Default 0. |
| `board_pil_cdsp` | Physical base of the cDSP firmware carveout. The munch device tree gives 0x87800000. |
| `board_pil_cdsp_size` | Size of the cDSP firmware carveout in bytes. The munch device tree gives 0x01400000. |
| `bt_hid` | 0 disables Bluetooth HID keyboard/mouse forwarding via libhakios.bthid.dylib; on by default (userland/src/inject.c, src/inject_bthid.c). From xiongnemo/hakios-alioth (Akhdaa munch port, fixed in Akhdaa 06cdd3ef). |
| `bt_hid_test` | 1 injects test Bluetooth keyboard/mouse events when bt_hid is active. From xiongnemo/hakios-alioth (Akhdaa munch port). |
| `bt_idle` | Bluetooth UART worker nap interval in ms while the controller sleeps (IBS). Keep 0 on POCO F4 if QCA6390 fails to acknowledge in-band wake. Default 0 (munch defaults). |
| `bt_rpa` | 1 sets LE random address before LE Create Connection (safe no-op on munch Skywalk H4BC). From xiongnemo/hakios-alioth (Akhdaa munch port). |
| `bt_trace` | 1 logs bluetoothd HCI/SMP traffic (safe no-op on munch Skywalk H4BC). From xiongnemo/hakios-alioth (Akhdaa munch port). |
| `bt_vsc` | 0 disables bluetoothd 0xfd48 vendor command rewrite (safe no-op on munch Skywalk H4BC). From xiongnemo/hakios-alioth (Akhdaa munch port). |
| `ca_metal` | 1 enables the experimental CoreAnimation Metal compositor in backboardd. Default 0. |
| `cam_bigout` | 1–30 scales a matching Photo-format video data output from the smaller NV12 preview every Nth frame. Still photos and movie formats keep their sensor rendering. Default 1 (since 2026-12-17); 0 turns it off. |
| `cam_graphlog` | 1 logs the first two pictures and every hundredth picture at each capture graph output, including destination, size, pixel format and latency. Default 0. |
| `cam_layerlog` | 1 traces preview notifications, image queue slot and size, capture connection, session and covering layers in the app. Default 0. |
| `cam_nofence` | 1 disables fence support in the mediaserverd preview image queue sink for spatial preview layers. Default 0. |
| `cam_noprimary` | On by default (since 2026-12-17): primary capture rect modification is disabled in mediaserverd, giving Magnifier a sized preview without the stitcher. 0 turns it off. |
| `cam_sinklog` | 1 traces the preview sink, image queue payload, enqueue attempts, primary rect and first displayed frame in mediaserverd. Default 0. |
| `cc_d22` | 0 leaves CommCenter's hardware configuration getter alone instead of answering D22/D53g (thyme). Default 1. |
| `cdsp` | Set to 1 to run the six compute DSP checks after root mount. Default off. |
| `cdsp_again` | Set to 1 to retry startup even if a previously running DSP did not acknowledge stop. Default off. |
| `cdsp_cached` | Make process memory and apps_mem heap pages cacheable and inner-shareable. Default off. Call buffers, the log ring and check 6 buffers remain non-cacheable. |
| `cdsp_call_ms` | FastRPC call timeout in milliseconds. Accepts 100–60000, default 5000. |
| `cdsp_calls` | Number of timed INFO round trips in check 4. Accepts 1–1000, default 100. |
| `cdsp_cb_mask` | SMMU stream match mask. Default 0x460. Zero requests an exact match. |
| `cdsp_cb_sid` | SMMU stream ID for the compute context. Default 0x1001. |
| `cdsp_create_in` | Number of FastRPC INIT_CREATE inputs. Default 6. Select 4 for the mainline Linux layout. |
| `cdsp_cx` | CX rail corner requested during bring-up. Default 384. Zero skips the vote. A successful vote lasts until reset. |
| `cdsp_delay` | Delay startup after root mount by 1–600 seconds. Default 0. |
| `cdsp_fd100` | Start apps_std file numbers at 100. Default off starts at 0. |
| `cdsp_initmem_mb` | Initial unsigned process memory in MiB. Accepts 1–16, default 4. |
| `cdsp_ipcc` | Enable cDSP IPCC doorbells. Default off so the audio and sensor DSPs can keep their shared interrupt. |
| `cdsp_listen` | Seconds to listen for QRTR services during link bring-up. Default 1. |
| `cdsp_map_align` | Align DSP mappings to their size rounded up to a power of two, capped at 2 MiB. Default 1 for all mappings. 0 uses 4 KiB placement, 2 aligns only process memory and 3 only apps_mem blocks. |
| `cdsp_msgd` | Enable the unsigned shell’s FARF log. 0 disables it (default), 1 selects filter 0x1f001f, and other values supply a level mask. |
| `cdsp_pause` | Milliseconds to pause after each new step is announced. Default 500. |
| `cdsp_quiet` | Send only summaries to the loader log during the checks. Default off. |
| `cdsp_stage` | Stop after check 1–6 and shut down the DSP. The default runs all six. |
| `cdsp_uri` | Select calc to open and close the locally supplied calculator skel at check 4 and stop. Default opens the HakiOS HVX skel and continues. |
| `cdsp_vadsp32` | Return only the low 32 bits of the apps_mem DSP address. Default off returns the whole address. |
| `cdsp_vapps` | Include the host address in apps_mem heap replies. Default off returns zero. |
| `cdsp_wait` | Seconds to wait for the DSP ready indication. Default 5. |
| `corenfc` | Core NFC service is enabled when nfc=2. Set 0 to disable the service. |
| `corenfc_ndef` | 1 enables Core NFC NDEF reader sessions. Requires nfc=2. Default 0. |
| `cpufreq_hwtop` | 1 caps each CPU group's frequency table at the clock read back from hardware (fixes inflated average MHz reports). Default 1. |
| `ddr_cpu_pct` | Busiest core load in a CPU group that requests full memory bandwidth with demand enabled. Range 10–100 percent. Default 70. |
| `ddr_demand` | 1 adjusts the display-on MC0 and SH0 vote to GPU load, CPU load and input. Requires cpufreq=1, ddr=2 and a running CPU governor. kern.hakios.ddr_demand toggles it and kern.hakios.ddr_vote reports the vote. Default 0. |
| `ddr_hold_ms` | Time a busy sample or display wake holds the full memory vote with demand enabled. Clamped to 250–60000 ms. Default 2000. |
| `ddr_low` | Idle display-on memory vote while demand voting is enabled. Range 1 to one below the full boot vote. Default 1024. |
| `disp_census` | 1 logs frame delivery while the panel sleeps and measures panel wake time. Default 0. |
| `disp_off_ar` | 1 pauses display autorefresh while the panel sleeps. Default 0. |
| `dsu_boot` | 1 loads a plaintext DSU system into RAM for an explicit one-shot boot. Default 0. |
| `dsu_data` | 1 keeps /private/var on DSU HFS+, 2 uses the DSU archive. Requires a verified live DSU map and write plan. Default 0. |
| `dsu_newfs` | 1 permits first-time formatting of a newly claimed DSU HFS+ data area. Default 0. |
| `dt_buttons` | 0 suppresses the loader's buttons and multi-touch nodes on Munch. Default 1. |
| `exec_env` | Comma-separated NAME=VALUE pairs appended to every program's environment. The Munch kernel defaults to CA_FRAME_RATE_POLICY=2,CA_ACCEL_BACKING=0,CA_DISABLE_DETACHED=1; an exec_env on the line replaces the default whole. CA_DISABLE_DETACHED=1 keeps CoreAnimation from giving an app's full-screen CAMetalLayer a display layer of its own. Ported from xiongnemo/hakios-alioth 11a0db48. |
| `fb_compose` | 1 puts a frame of two whole-display layers -- an app's full-screen CAMetalLayer under CoreAnimation's own frame -- into the panel's memory in one pass: each pixel written once, layer 1 blended over layer 0 only where it has something to show, the panel's memory never read back. Includes fb_layers_up=1. On by default in munch defaults (fb_compose=0 turns it off). A line every 5 s reports frames of two layers and what fb_compose did. Ported from xiongnemo/hakios-alioth 19a9ab8f. |
| `fb_layers_up` | 1 stacks CoreAnimation's layers with layer 0 (an app's full-screen CAMetalLayer) at the bottom and each higher layer blended over the ones below; a multi-layer swap is then never scanned out of layer 0 or hidden under an opaque layer 0. Off by default: layer 0 stays on top. Composes such frames on the processors (14-20 ms a frame). Ported from xiongnemo/hakios-alioth 664f1f13. |
| `fpd_hfs` | 0 disables File Provider eligibility for the Munch RAM or HFS+ data volume. Default 1. |
| `fr_min` | Raise UIKit frame-rate request ceilings to at least N fps (e.g. 120). Default 120. |
| `gl_wrap_once` | 1 hashes static CGImage-backed IOSurfaces once instead of every frame. Default 1. |
| `gov_idle_pct` | Set the CPU load threshold for governor idle waits to 10–90%. Omit to keep the built-in threshold. |
| `gov_why` | Report why the CPU governor could not take an idle wait. Set 0 to suppress the report. |
| `gpu_acd` | 0 / 1 (off): an experiment (munch only), the vendor's adaptive clocking (ACD, which stretches the GPU clock when its supply droops): the phone's own per-level `qcom,acd-level` values from munch's device tree (0xa02b5ffd for 305-490 MHz, 0x802b5ffd for 525-670 MHz) sent to the GMU as an ACD table and the feature turned on (as the vendor's driver does; Linux does not for the A650). The always-on processor is not told, so the supply keeps its full margin; refused by the GMU, the GPU goes on without ACD. Ported from xiongnemo/hakios-alioth 6e535556. |
| `gpu_hang_forgive` | 0 (default 1 since 2026-12-24): after the GPU has hung and been brought back (`gpu_recover`, on by default), the app whose work hung it goes on: only the submissions that were lost fail, as on Linux's msm driver. An app is forgiven at most once a minute: one that hangs the GPU again within a minute of being forgiven is refused as before, so that it alone cannot use up the three recoveries a minute (after which the GPU is not brought back for any app). With 0 the app is refused at its first hang, as before: every submission it makes afterwards fails, so its picture stays frozen until it is restarted. Made for Yamanote Rush, whose hang comes at random minutes into play. `kern.hakios.gpu_hangs` still counts every hang (System Check's `gpu.hangs` fails on it). Written 2026-12-23; on alioth's phone 2026-12-24 (Yamanote Rush, `gpu_hang_forgive=1`, 30 min, the game left open): one hang, the GPU back after 28 ms, and the same game process drew for the rest of the run -- 207 gameplay windows of 2 s after it at a median 28.6 frames a second with ~60 ms of GPU time each (refused, it was ~110 empty frames a second with ~0.2 ms); the default build the same day (Yamanote Rush, nothing extra, 30 min, the game left open): three hangs, each brought back in 26-27 ms, and after each the same game process went on drawing (47, 126 and 68 gameplay windows of 2 s, medians 29.0, 29.5 and 30.0 frames a second, nothing refused); the graphics gate on that build: no regression; not yet tried on munch. Ported from xiongnemo/hakios-alioth e3a52813, 87f6eda1, c9b09310 and 704eec99. |
| `gpu_hang_map` | 0 / 1 (off): who waits on whom in a GPU hang: 48 counters of the fixed-function blocks (PC, VFD, HLSQ, VPC, TSE, RAS, LRZ, RB: busy, working, stalled on / starved by their neighbours, plus HLSQ's VS/FS mode-switch wait, the VPC's local memory full waiting for interpolation to end and its WIT full, LRZ busy and stalled on the RB's bary planes, the RB busy and starved of bary planes) set at every start of the core; the hang watch's lines (`gpu_hang_s=`) then also say which of them moved each second (`X>Y`: X stalled on Y, `X<Y`: X starved by Y) and RBBM_STATUS1-3, and under `gpu_perf_s=` each profile line has them too (a baseline). Ported from xiongnemo/hakios-alioth 75c551c6 and 6bd8a481. |
| `gpu_hang_s` | 2: how many seconds the GPU may stand still (the fence, the ring's read pointer and its place in the first-level command buffer unmoved) before the kernel calls it hung and brings it back; 1-120. Whatever N is, once the GPU has stood still for a second the kernel logs a line every second: the status, where it is in the second-level command buffer, and what the shader processors did since the last line (cycles busy, with the ALUs working, stalled on the VPC, stalled on the RB -- their counters 20-23). A diagnostic for Yamanote Rush's hang: ALU cycles going on means a shader still running (a draw that takes seconds), none means a deadlock. A second line gives the counters 12-19 (`gpu_hang_sp=`). Ported from xiongnemo/hakios-alioth 18cd2ab6 and 54f883bd. |
| `gpu_hang_sp` | 4,9,10,12,20,22,24,26: what the shader processors' counters 12-19 count for `gpu_hang_s`'s second line (a6xx `a6xx_sp_perfcounter_select` numbers, 0-127, up to eight, in order): by default cycles stalled on the texture unit, wave context cycles, fragment-stage and vertex-stage wave cycles, and waves waiting, idle, in a long sync and at a join -- what the waves of a hang wait on. Ported from xiongnemo/hakios-alioth 54f883bd. |
| `gpu_hwcg` | 0 / 1 (off): the 3D core's hardware clock gating as Linux sets it for the A650 (a6xx_set_hwcg with the a650_hwcg table: the shader processors' clock stopped, 49 registers, the clock back, RBBM_CLOCK_CNTL 0x8aa8aa82), at every start of the core, munch only. Without it the gating registers keep their reset values (no gating, every clock running). A test road for the Yamanote Rush GPU hang; staging already had the same implementation from hackios-op8pro, aligned with the alioth commit. Ported from xiongnemo/hakios-alioth 504411ab. |
| `gpu_perf_s` | 1-60 (off): a profile of the shader processors: every N s while the GPU has work, one kernel line `adreno: gpu perf:` with the time, the core's speed and the twelve SP counters the hang watch reads since the last line -- cycles busy, with the ALUs working, stalled on the VPC and on the RB, and the eight of `gpu_hang_sp=` (by default stalled on the texture unit, wave context cycles, FS / VS stage wave cycles, waves waiting / idle / in a long sync / at a join). What a GPU-bound app's shaders spend their cycles on. Ported from xiongnemo/hakios-alioth a678260a. |
| `gpu_rail_top` | RPMh level (off): an experiment; the GPU's top speed (munch 670 MHz) at RPMh supply level N instead of the table's (NOM_L1 320 on munch); only upward, at most 416 (TURBO_L1). The margin test for a rare GPU hang: if more supply at the same speed makes it go away, the cause is electrical. Ported from xiongnemo/hakios-alioth 6bd8a481. |
| `gpu_reg` | OFF:VALUE[,OFF:VALUE...] (none): an experiment; up to 8 of the 3D core's registers (OFF in a6xx.xml words, hex or decimal, below 0x10000) written last at every start of the core, each logged with the value it had. Only useful for registers only the kernel writes (e.g. PC_DBG_ECO_CNTL 0x9e00): Mesa writes its own again at every submission. Ported from xiongnemo/hakios-alioth 6bd8a481. |
| `gpu_switch_wait` | 0 (default 1 since 2026-12-23): when one app's GPU work is still running and another app's comes (the kernel has to switch the GPU's page tables, which waits for the GPU to finish what it has), the switch waits as long as the GPU makes progress, and gives up only when the hang watch would call the GPU hung (`gpu_hang_s=`) or after 30 s. With 0 it gives up after 500 ms, as before, and that submission is never given to the GPU: its work is not drawn and the app's waits for it run out. Either way the submissions not given to the GPU are counted in `kern.hakios.gpu_dropped` (System Check reads it). Munch's client address spaces are off by default (`gpu_spaces=1` turns them on). Written 2026-12-23 after System Check's 15-minute `metal.stress` on alioth's phone: 274 s in, with ~500 ms of its work queued, the render server's submission was dropped this way and four stress command buffers failed ('did not finish within two seconds') with no GPU hang; on 2026-12-24 the new way ran the same 900-s stress: it waited twice (about 0.5 s each), dropped nothing, and metal.stress passed (4303 command buffers, none failed); not yet tried on munch. Ported from xiongnemo/hakios-alioth 1bf3a746 and b4aa38dc. |
| `gpugov_pending` | The default since 2026-12-23 (gpugov_pending=0 turns it off): the GPU governor counts outstanding GPU work: a 50 ms look at whose start work was outstanding that is still not done at its end counts as 100 % busy (the idle rule is held while the core's fence has not reached the last submission), and the minute line adds 'gpugov_pending: N looks counted busy with a submission outstanding through them'. 0: as before 2026-12-23. Ported from xiongnemo/hakios-alioth fa9be45a and 7e6666dd. |
| `haptic_bst_ignore` | 1 plays through a boost short circuit flag alone instead of resetting the haptic chip, as Android masks it (alioth eefbb2c). Default 0. |
| `haptic_trim` | Override the Munch AW86927 resonance trim (0–63). Omit for the stock trim. |
| `hfs_fpfs` | 0 disables the HFS+ and RAM sync-root compatibility and the two neutral VFS read replies. Default 1. |
| `hkdrm_rd` | A process name part (off): diagnostic, for naming the packet a GPU hang stops at: every GPU submission of a process whose name contains one of the `NAME`s (Yamanote Rush: `YamanoteRush`) is written to its tmp directory as `hkrd-FENCE.rd` (freedreno's .rd format, as Mesa's cffdump and crashdec read it; FENCE is the kernel's number of the submission, the one its hang report says), the last 64 kept. In it: the submitted command buffers and what they point to (indirect buffers, draw-state groups), what their CP_LOAD_STATE6 packets load from memory (the shaders the GPU was given, texture and sampler descriptors, constants), and since 2026-12-23 the buffers of UBO descriptors given in the packet itself, up to 1024 vec4s each (what a shader reads with an index of its own: URP's urp_ZBins and urp_Tiles); not vertex, index or texture data. When a wait for the GPU runs out after a second or more (the core stuck), the kept files of the 32 fences before the one waited for are written again as `hkrd-FENCE-late.rd`, every range read from memory as it is then: what the GPU reads, beside what it was given (rd-diff.py compares them). Every submission costs a file, so it is slower. Ported from xiongnemo/hakios-alioth 8bd5d7ff, daf70981, c3605519, 083d8bf0 and 96550315. |
| `idle_set` | 1 enables the measured idle polling intervals (glink, wifi, sound, mdm, haptic, net, mic, torch, and bt_idle). Use idle_set=1 bt_idle=0 on POCO F4 to keep QCA6390 Bluetooth awake. Default 1 (munch defaults). |
| `iokit_miss` | 0 suppresses the bounded IOKit missing-provider class census. Default 1. |
| `ir` | IR blaster on QUP0 SE2 (GPIO116, /dev/hakios-ir): 0 off, 1 probe/status only, 2 send frames via SE DMA. |
| `keys_dark_ms` | Poll buttons every 20–100 ms while the panel is blanked. Omit for the normal interval. |
| `lang` | Seed RAM preferences before launchd, for example zh-Hans or zh-Hant. Default is unset. |
| `loader_return_wall` | 1 counts loader_return_after on CNTVCT_EL0, which runs on during system sleep, so a test run that slept still ends on time (alioth 03ba485). Default 0. |
| `logsave` | Capture the console into RAM-backed /private/var/log/hakios on Munch. Set 0 to disable. |
| `logsave_dark_ms` | Poll the console every 200–2000 ms while blanked. Omit for the normal 100 ms interval. |
| `logsave_rotate` | Rotate logs at the requested size in MiB and compress closed segments. Default 16; 0 writes one file per boot. |
| `lowbatt` | 1 enables the clean shutdown when the battery is empty (on by default in munch defaults; lowbatt=0 turns it off): with no charger read, 0 % in two readings in a row or under lowbatt_mv in lowbatt_reads readings in a row; the panel goes off, reboot_kernel(RB_HALT) syncs and unmounts, then PSCI SYSTEM_OFF (SYSTEM_RESET if refused; the loader if both are). Ported from xiongnemo/hakios-alioth 5f4d1356. |
| `lowbatt_force_s` | Seconds after the shutdown began before the data volume is synced and loader_return() is forced; 10-600, default 60. |
| `lowbatt_mv` | Voltage in mV under which a reading counts as low with lowbatt=1; 3000-3800, default 3400. |
| `lowbatt_off` | With lowbatt=1: 1 powers off via PSCI SYSTEM_OFF, 0 returns to the loader so logs stay fetchable over USB. Default 0 (munch defaults). |
| `lowbatt_reads` | Consecutive readings under lowbatt_mv before the shutdown starts; 1-30, default 3. |
| `lowbatt_test` | 1 (or N >= 2 seconds): from 60 s (or N s) after boot every reading counts as 0 % and 100 mV under lowbatt_mv, the charger still read as it is; test only, off by default. |
| `lsd_hrn` | 0 leaves +[LSHRNSupport deviceConfiguredForHRN] as it is (lsd waits for mobileactivationd, the clipboard and identifierForVendor hang); default 1 answers NO at once (alioth b651072). |
| `mad_eap` | 1 makes the 802.1X client's MobileActivation query return an unavailable result immediately. Default 0. |
| `mad_fast` | 0 disables the immediate unactivated identity reply to apsd. Default 1. |
| `metal_draw_mark` | 1 (off): a diagnostic; after every draw the GPU writes a mark of it (freedreno's batch number and the draw's) to one word of the context's control buffer as the draw leaves the render backend (RB_DONE_TS; HAKIOS_FD_DRAW_MARK, tools/mesa/metal/fd6-draw-mark.patch), so the word stops at the last draw that finished. With `hkdrm_rd=NAME` the word is kept in the capture and read again in the late copy while the GPU is stuck: the draw after it is the one the GPU hung in. One event per draw, replayed in every bin. Written 2026-12-23 (patch applied to Mesa 25.0.7 with the whole series, fd6_draw.cc built on the PC); not run on the phone yet. Ported from xiongnemo/hakios-alioth 3f375a7b. |
| `metal_draw_phases` | 1 (off): a diagnostic of where one draw's processor time goes. Every 2 s while command buffers run (with or without metal_stats=1) a `stats: draw phases:` line gives the draws and, in microseconds a draw: the driver's own part before it calls the compiler library (the draw's arguments gathered), the call, and inside the library its phases -- a pipeline's first draw waiting for its shaders' compile, the draw's checks, the binding checks, the framebuffer, the fixed state (viewport, blend, depth/stencil, rasterizer, scissor, shaders), the vertex buffers, the stages' resources with their constant buffers, their shader buffers / images / sampler views / samplers, freedreno's `draw_vbo`, the clears and the rest -- and what the lock and the call itself add. For Yamanote Rush's frame rate: metal_stats=1 says 55-85 us a draw in the library, and 60 frames a second leave about 20 us. Sets HAKIOS_METAL_DRAW_PHASES=1 for the library; about 20 clock reads a draw while on. Ported from xiongnemo/hakios-alioth 5391edcb. |
| `metal_draw_trace` | N seconds (1-86400), or `file` (off): a diagnostic that says one frame's whole draw list on the console as `draw trace:` lines. Made for Yamanote Rush, whose UI hints are drawn nowhere: Unity's UI masks use the stencil, and metal_stats=1's pass shapes say nothing of the draws inside a pass. About N seconds after a Metal process's first command buffer, the next frame -- from one `-presentDrawable:` to the next, or the next 8 command buffers if the process does not present -- is said in encode order: each render pass's attachments (MTLPixelFormat number, sample count, size, load and store actions, clear values, resolve and how), draw count and final depth/stencil store actions; each draw's pipeline (each stage's function name with the hash metal_dump_air=1 puts in its air-NAME-HASH.bc file name), primitive, vertex/index/instance counts, cull and winding, depth/stencil state with reference values, blend and write mask per attachment, scissor and viewport, fragment textures and samplers; compute kernels and grids; blit kinds. A texture is named `#` and six hex digits. A copy goes to drawtrace-PID-K.txt in the process's temporary directory. A file `hk-draw-trace` there records the next frame (looked for once a second, deleted when seen); metal_draw_trace=file is that trigger only. At most 4000 lines a frame. Off, the cost is one test a draw; the present hooks are added only when it is on. Ported from xiongnemo/hakios-alioth 215d0dd4. |
| `metal_draw_trace_procs` | NAME[,NAME...]: limits metal_draw_trace to processes whose name (getprogname) contains one of the NAMEs (as hkdrm_rd=); without it every Metal process traces. Ported from xiongnemo/hakios-alioth 215d0dd4. |
| `metal_drawable_peek` | 1 (off) is a diagnostic: once the GPU has finished a command buffer that drew or blitted into an IOSurface (a drawable), the driver reads that surface back and logs what it holds -- 64 points of a grid: how many are not black, how many have no opacity, and its centre -- at most one peek: line every 2 s a process (the first 4 at once). It tells whether a picture that looks wrong on the screen is already wrong in the surface or is right there. It reads the surface's memory on the completion queue, so it costs time. |
| `metal_ds_blit` | On by default since 2026-12-23 (metal_ds_blit=0 drops the options again, as before): the blit encoder copies the depth and the stencil of depth/stencil textures to and from buffers, an aspect at a time, in Metal's layout -- the depth a 4-byte float per texel (2 bytes for Depth16Unorm), the stencil 1 byte per texel. For Depth32Float_Stencil8 the copy's option says which (MTLBlitOptionDepthFromDepthStencil 1, MTLBlitOptionStencilFromDepthStencil 2; a copy with neither is not made and the console says so once); Depth32Float, Depth16Unorm and Stencil8 have one aspect (a Stencil8 render target is a Depth32Float_Stencil8 underneath and its stencil is copied). Without it the options are dropped and these copies go through the texel read and write, which refuse a depth or stencil texture: nothing is written and the buffer keeps what it had (System Check 47 metal.apple.ds.copy and metal.apple.stencil.masks read back their 0xEE fill). A texture-to-texture copy of these formats was already the GPU's; with metal_gpu_t2t=0 it now copies each aspect through the processor instead of refusing the format. On the phone 2026-12-23 (System Check 49, night4): metal.apple.ds.copy passes with it and fails without (32 of 32 texels wrong); the graphics gate with it had no failure the base did not have. Ported from xiongnemo/hakios-alioth 7a090277 and 99eb5b7d. |
| `metal_ds_real` | The default since 2026-12-23; metal_ds_real=0 brings back the one-sample tile-only texture of 2026-11-17 to 2026-12-23 for a memoryless multisample depth/stencil texture (13.7 MB instead of 55 for a full-screen 4x one); metal_ds_real=1 and metal_tile_depth=0 (its older name) ask for the default. By default such a texture (Apple Maps' 4x Depth32Float_Stencil8, Flutter's clips) is given a real texture of all its samples, as before 2026-11-17. The tile-only one has nowhere to keep its samples -- nor its separate stencil plane -- when freedreno ends the pass's batch partway and the next batch loads it back from one sample; System Check's metal.stencil.levels has two ways that make the driver do that. Colour attachments stay resolved in the tiles. System Check 47 metal.stencil.levels passes with it on. Ported from xiongnemo/hakios-alioth 67d1495c and 7a090277. |
| `metal_fbread_samples` | 0 (default 1 since 2026-12-24): metal_fbread_samples=0 makes a framebuffer fetch (a fragment function reading `[[color(n)]]`) in a pass drawn in tiles read a memoryless multisample colour attachment as one sample again, as before 2026-12-24. Such an attachment, resolved at the store, is a 4x surface over the one-sample resolve texture (resolved in the tiles), and freedreno's descriptor for the read (`patch_fb_read_gmem`) took its sample count from that texture: one sample over 4x data, so every fetch read the wrong texel of the bin. By default it takes the samples the bins hold (`tools/mesa/metal/fd6-fbread-msrtt.patch`, `HAKIOS_FD_FBREAD_SAMPLES`). Apple Maps' satellite view draws in such a pass (1125x2436, 4x, depth/stencil, 3 pipelines that read the framebuffer: `metal_fd_trace=1`), and whole triangles came out with coarse, magnified imagery and the roads as a translucent veil (issue #11). Written 2026-12-24 from `metal_fd_trace=1` on alioth's Maps (batch `gmem_reason 0x26`: depth, stencil, framebuffer read); the patch is in the Metal series and builds; on alioth's phone 2026-12-24 System Check 60's `metal.maps.satellite` (Maps' pass, one scene drawn eight ways) was right in every way with it and wrong with `=0` in the six ways that read the framebuffer at 4x, as before the fix, and Apple Maps' satellite view at 4x came out as it does with every texture made one sample (a test build): roads solid, no coarse triangles; not yet tried on munch. Ported from xiongnemo/hakios-alioth e29dd93e and 0bcf814c. |
| `metal_fd_ccu_once` | 1 (off): `RB_CCU_CNTL` (and the wait for idle before it) written once per pass instead of again at every tile (gallium's `HAKIOS_FD_CCU_ONCE`, same patch as `metal_fd_lrzfb`), as upstream gallium does since 2025-11 and Turnip does. A test road for Yamanote Rush's GPU hang. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 82a88f2b. |
| `metal_fd_lrzfb` | 0-4 (off): The LRZ feedback mask of the GMEM rendering pass's `GRAS_BIN_CONTROL` / `RB_BIN_CONTROL` (gallium's `HAKIOS_FD_LRZFB`, our patch `tools/mesa/metal/fd6-tile-roads.patch`). Gallium writes 2 there, Turnip 3 when it bins in hardware. A test road for Yamanote Rush's GPU hang: one of three places where the two drivers program the A650 differently. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 82a88f2b. |
| `metal_fd_magic` | NAME=VALUE[:NAME=VALUE...] (off): Metal, a test road for a GPU hang; replaces some of the GPU's 'magic' register values in freedreno by name (`PC_POWER_CNTL`, `PC_MODE_CNTL`, `VPC_DBG_ECO_CNTL`, `SP_DBG_ECO_CNTL`, `HLSQ_DBG_ECO_CNTL`, `SP_CHICKEN_BITS`, ... -- values taken from Qualcomm's driver, their meanings mostly unknown; `tools/mesa/metal/fd-hakios-regs.patch`, `HAKIOS_FD_MAGIC`). Each replaced value is written to the console. Wrong values can hang the GPU (the kernel then resets it). Made for Yamanote Rush's hang (a vertex/fragment deadlock in the A650's primitive flow), to try register values without a new build. On alioth's phone 2026-12-24 (Yamanote Rush, 30-50 min each): the replaced value shows on the console; `PC_MODE_CNTL=0xf` (0 hangs in 50 min, then 2 in 17 min with it as the default) and `PC_MODE_CNTL=0x9f` (1 hang in 30 min) did not stop the hang; not yet tried on munch. Ported from xiongnemo/hakios-alioth 2345c96c and 82a88f2b. |
| `metal_fd_mv_track` | 1 (off): `PC_MULTIVIEW_CNTL` written through `CP_REG_WRITE`'s `UNK_EVENT_WRITE` tracker, as Turnip and the Android driver write it (gallium's `HAKIOS_FD_MV_TRACK`, same patch as `metal_fd_lrzfb`). The firmware then sends an event (0x3f) at every program change. A test road for Yamanote Rush's GPU hang. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 82a88f2b. |
| `metal_fd_nonpos_pad` | 1 (off): `VPC_CNTL_0`'s NUMNONPOSVAR one vec4 (4) more when the fragment shader's varyings take an odd number of vec4 slots (gallium's `HAKIOS_FD_NONPOS_PAD`, our patch `tools/mesa/metal/fd6-nonpos-pad.patch`) -- what upstream Turnip does on a7xx gen1/gen2 under the quirk `QCTDD08049535_numnonposvar_alignment`, whose note says varying storage alloc/dealloc goes wrong without it. A test road for Yamanote Rush's GPU hang on the A650 (a vertex <-> fragment deadlock with the VPC's memory full of varyings; its fragment shader reads 26 varying components, 7 vec4 slots); upstream does not set the quirk for a6xx. Costs a little VPC memory a vertex where it applies. On alioth's phone 2026-12-24 (Yamanote Rush, 30 min): did not stop the hang (3 hangs); not yet tried on munch. Ported from xiongnemo/hakios-alioth a1873d68 and 82a88f2b. |
| `metal_fd_regs` | 0xREG=VALUE[:0xREG=VALUE...] (off): Metal, a test road for a GPU hang; writes up to 16 GPU registers (offsets as in Mesa's a6xx.xml) last in every command stream's fixed state (`tools/mesa/metal/fd-hakios-regs.patch`, `HAKIOS_FD_REGS`). Wrong values can hang the GPU (the kernel then resets it). Made for Yamanote Rush's hang (a vertex/fragment deadlock in the A650's primitive flow), to try register values without a new build. On alioth's phone 2026-12-24 (Yamanote Rush): the replaced values show on the console; not yet tried on munch. Ported from xiongnemo/hakios-alioth 2345c96c and 82a88f2b. |
| `metal_fd_sync_prog` | 0 (default 1 since 2026-12-24): `metal_fd_sync_prog=0` drops the wait for idle (`CP_WAIT_FOR_IDLE`) that freedreno puts before every draw whose program changes (`tools/mesa/metal/fd6-syncprog.patch`, `HAKIOS_FD_SYNC_PROG`), as before 2026-12-24. With the wait, two draws with different programs are never on the GPU together. Yamanote Rush's GPU hang is a deadlock between the vertex and fragment sides of the A650 that needs two draws in flight: without the wait it hung 1-5 times in every 30 minutes of play at 670 MHz, with it none (`metal_fd_syncdraw=1`, a wait after every draw, did the same). On alioth's phone 2026-12-24 (Yamanote Rush at 670 MHz): as `metal_fd_sync_prog=1`, 30 min with no hang; on the default build, 60 min with no hang (609 two-second windows of heavy play), frame rate and GPU time the same as without it; graphics gate on the default build: no regression (710 cases), `metal.perf.arrays` (a program switch at every draw) 29.2 -> 35.5 ms, within what earlier boots showed; 2026-12-25, System Check 1.8 (65) `metal.prog.overlap` (a draw of another program writing down, as it starts, how much of a long draw before it had finished): with the wait it never overlapped (6 of 6 tries), with `metal_fd_sync_prog=0` it overlapped 6 of 6 times: FAIL; not yet tried on munch. Ported from xiongnemo/hakios-alioth e84bcca6, c414bb16, d4d96f6d and 9584bf83. |
| `metal_fd_syncdraw` | 1 (off): A diagnostic: a `CP_WAIT_FOR_IDLE` after every draw, so each draw is done before the next starts (gallium's `HAKIOS_FD_SYNCDRAW`, same patch as `metal_fs_switch_label`; Turnip's `TU_DEBUG=syncdraw`). If Yamanote Rush's vertex <-> fragment deadlock needs two draws in flight, it stops with this. Slow: frames take longer. On alioth's phone 2026-12-24 (Yamanote Rush, 30 min at 670 MHz): no hang, where the runs before it hung 1-5 times in 30 min; play-time frame rate and GPU time about the same as without it. Its narrower twin `metal_fd_sync_prog` is now on by default; not yet tried on munch. Ported from xiongnemo/hakios-alioth 2b7fe2e0, e84bcca6 and d4d96f6d. |
| `metal_fp_contract` | 1 (off by default) lets NIR fuse and reassociate Metal's fast-math float operators (nnan, ninf and nsz), leaving them inexact; contraction changes the last bit, so off by default. Part of the translation cache's key. Ported from xiongnemo/hakios-alioth 5080080a. |
| `metal_fs_dbl_max` | vec4, 2-1024 (off: Mesa's rule, the whole register file): a fragment shader runs 128 threads wide only when twice its register footprint fits in N vec4, else 64 wide (ir3's `HAKIOS_IR3_FS_DBL_MAX`, our patch `tools/mesa/metal/ir3-fs-dbl-max.patch`; the value is part of ir3's disk-cache key). Yamanote Rush's scene shader has a 32-vec4 footprint, so at 128 wide one wave needs the A650's whole register file (64); the game's GPU hang is fragment waves that never start. `48`: any fragment shader over 24 vec4 runs single width. `16` is upstream Mesa's own rule since 25.2 for shaders without much 16-bit math ("Prioritize max waves over doubling threadsize for non-fp16 shaders": 128 wide only at a footprint of 8 vec4 or less, measured faster on other Adrenos). A test road for that hang. Ported from xiongnemo/hakios-alioth 3d963420 and 43358eb0. |
| `metal_fs_end_nops` | 1-256 (off): N nops just before every fragment shader's end (ir3's `HAKIOS_IR3_FS_END_NOPS`, our patch `tools/mesa/metal/ir3-fs-end-nops.patch`; the value is part of ir3's disk-cache key). A test road for Yamanote Rush's GPU hang on the A650 (a vertex <-> fragment deadlock): Mesa issue 16389, "[Turnip/A650] Hangs in several games", found that about 30 nops there stopped those hangs (its other workaround, `PC_MODE_CNTL` 0x9f, is a `metal_fd_magic=` value). Costs N instructions at the end of each fragment shader. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 52ed1b6f. |
| `metal_fs_switch_label` | 1-1024 (off; upstream uses 42): Once a fragment shader of N or more instrlen units (16 instructions each) has been drawn with, two `CP_EVENT_WRITE(LABEL)` before every later draw whose program state changes (gallium's `HAKIOS_FD_FS_SWITCH_LABEL`, our patch `tools/mesa/metal/fd6-switch-label.patch`). Upstream merge request !47656, "tu: emit events after long fragment shaders on A650" (open since 2026-12-19): one of the A650's shader processors can keep an earlier fragment shader's instruction cache and constants at a later program switch once a fragment shader of 42 or more units has run; the Android driver puts two LABEL events before the program at every later change. A test road for Yamanote Rush's GPU hang (its YR/Toon fragment shader is ~530 units). On alioth's phone 2026-12-24 with 42 (Yamanote Rush, 30 min): did not stop the hang (5 hangs); not yet tried on munch. Ported from xiongnemo/hakios-alioth 2b7fe2e0 and 82a88f2b. |
| `metal_gmem_ccu` | 0 (default 1 since 2026-12-23): metal_gmem_ccu=0 lets freedreno's bins fill the whole GMEM again, as before 2026-12-23. By default a6xx bins end where the CCU's colour cache begins (tools/mesa/metal/fd6-gmem-ccu.patch, HAKIOS_FD_GMEM_CCU): a bin that filled the GMEM had its last 48 KB under that cache, which the 2D engine writes through when it resolves a format without an event blit (R11G11B10_FLOAT). Yamanote Rush's second 4x scene pass (886x1918, colour only) took 192x384 bins of exactly 1,179,648 bytes, and the last 16 rows of every bin came out as 16x4 blocks of other pixels: the strips of its first seconds, gone once its dynamic resolution reached 673x1458. Turnip keeps its bins below the cache the same way. On the phone (run 051445): Yamanote Rush with it, no strip in 7 shots over its first 17 s. Ported from xiongnemo/hakios-alioth 86e32651. |
| `metal_gpu_times` | The default since 2026-12-23: GPUStartTime / GPUEndTime from the GPU's own clock (its 19.2 MHz always-on counter, through HakiosGPU's kHakiosFenceTimes and rwa_fence_wait_times); metal_gpu_times=0 gives the host's times, as before. While on, every command buffer's work goes to the kernel at its commit (as metal_submit_now=1), so one submission is one command buffer; the driver turns the ticks into mach time with an offset learnt from when buffers are seen done (the smallest gap; learnt again if the GPU's counter starts over). Graphics gate 1222-225802 with it on: metal.gputime passes, metal.stress longest GPU time 70 -> 35 ms, Scene gpu_span p95 16.4 -> 14.5 ms. The GPU's start is kept no earlier than kernelEndTime and its end no later than when the buffer was seen done (Apple's order; the offset's error kept out, since 2026-12-23). Ported from xiongnemo/hakios-alioth 2ffaaa81, 309ab7fa and 7c75ae94. |
| `metal_half_f32` | 1 or 2 (off): a speed switch; a shader's half arithmetic is done in 32 bits, so the converts between half and float vanish where values chain (tools/mesa/metal/air/air_finalize.c half_f32, HAKIOS_AIR_HALF_F32). Unity's shaders mix the two and each change of type is an instruction of its own here (cov): Yamanote Rush's YR/Toon fragment has 589 in 8,487. 1: from where a float was narrowed to half; 2: also from half texture reads and fragment inputs (read as 32 bits). A shader that reads, computes and writes only half stays as it was. Half is a lower bound of precision in Metal, so results may differ in the last bits. Written 2026-12-23 (the PC's ir3_compiler over the game's 67 modules, 2: 37,593 -> 36,297 instructions, YR/Toon 8,487 -> 8,199, e611c23b 1,538 -> 1,343); not run on the phone yet. Ported from xiongnemo/hakios-alioth 99eb5b7d. |
| `metal_honest_caps` | On by default: 0 restores the earlier placeholder device capability answers; default answers NO for capabilities this driver does not implement and reports this process's own memory counts. |
| `metal_ir3_debug` | FLAGS (off): Mesa's `IR3_SHADER_DEBUG` names, comma-separated; sets `IR3_SHADER_DEBUG` for Metal processes, so the shader compiler (ir3) can be run with its test switches -- for example `metal_ir3_debug=nopreamble` (no shader preambles), `nouboopt` (no uniform-buffer lowering), `nocache` (no ir3 disk cache). ir3's disk cache keys on these flags; our own translation cache sits before ir3. A test road for bisecting GPU hangs and wrong pictures, not a fix. Ported from xiongnemo/hakios-alioth a4f1171c. |
| `metal_ir3_no_ei` | 1 (off): No `(ei)` in fragment shaders: their varying storage is released at their end (ir3's `HAKIOS_IR3_NO_EI`, same patch as `metal_vs_end_nops`, part of the disk-cache key) -- ir3's own path when it cannot find the last input early, and upstream calls `(ei)` only a performance hint on a6xx. A test road for Yamanote Rush's vertex <-> fragment deadlock over the VPC's varying storage: if the release at `(ei)` is part of the loop, the hang rate moves. May cost some speed (varying storage held longer). Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 05baf47f. |
| `metal_ir3_stats` | 1 (off): a diagnostic; the shader compiler says every program it gives out -- compiled, or served from its disk cache -- on the console as an `ir3[NAME PID]:` line: stage, name, instruction and nop counts, full and half registers and the footprint in vec4 the thread-size rule uses, branch stack, the thread size it runs at (64 or 128 wide), waves, constlen (ir3's `HAKIOS_IR3_STATS`, our patch `tools/mesa/metal/ir3-stats-line.patch`). Which programs run 128 wide could only be read from an `hkdrm_rd` capture before. Nothing compiled changes. Ported from xiongnemo/hakios-alioth 43358eb0. |
| `metal_link_names` | The default since 2026-12-23; metal_link_names=0 brings back each stage's own numbering, as before 2026-12-23. By default a render pipeline's vertex outputs are linked to its fragment inputs by the name both stages give them (`[[user(...)]]`), as Metal links them (air_metal.c link_varyings_by_name). Without it each stage numbers its own varyings in the order it declares them, so a fragment stage that skips one of the vertex outputs, or reads them in another order, reads the wrong ones. Yamanote Rush: Unity's UI clipped by a RectMask2D (the vertex stage writes COLOR0, TEXCOORD0, TEXCOORD1, TEXCOORD2; the fragment stage reads COLOR0, TEXCOORD0, TEXCOORD2) took the world position for its clip mask and was drawn with alpha 0: the title screen's start button had no label, and the scrolling board and a panel were empty. With metal_link_names=0 the console says each pipeline whose stages disagree (`metal: varyings by name: ...`, the first four, then every power of two); System Check metal.varyings.names. On the phone (as metal_link_names=1): Yamanote Rush's Start Training label and hints came back. Ported from xiongnemo/hakios-alioth 9968b88c and 1f5cda55. |
| `metal_loop_cap` | N turns, 1 = 1024 (off): a diagnostic; every loop of a shader is left after N turns in all (one counter an invocation, so nested loops leave too; HAKIOS_AIR_LOOP_CAP, air_finalize.c). A capped pixel's picture is wrong, but the frame ends instead of hanging the GPU. Made for Yamanote Rush's hang: its reports (RBBM_STATUS 0xe59485 / 0xe594a5) have the shader processors busy and the texture unit, UCHE and memory idle -- a shader turning without touching memory -- and URP's Forward+ light loop, in both YR/Toon variants, ends only on a sane zbin header. A loop whose bound the compiler can prove below N keeps no check. Written 2026-12-23 (the PC's ir3_compiler: YR/Toon 8487 -> 8517 instructions, 2 checks); on the phone 2026-12-23 (run lcap2, Yamanote Rush at a station): the GPU hung anyway, at the same place in the command stream as without it -- the hang is not a shader loop that never ends. Ported from xiongnemo/hakios-alioth 083d8bf0. |
| `metal_max_samples` | 4 (all of 1, 2, 4): a test road; sample counts above N (1 or 2) are answered unsupported by -supportsTextureSampleCount:, so an application that picks the highest count the device says it supports -- Unity's MSAA setting -- asks for fewer. Only the answer changes; a texture of more samples asked without the question is still made. For Yamanote Rush's frame rate: its 4x scene pass (RG11B10F + D32S8, 36 bytes a pixel) fills the tiles 60 times at 886x1918 and costs about 50 ms of GPU time a frame; 2x is about 30 tile loads, 1x about 15. Ported from xiongnemo/hakios-alioth f9f13d8a. |
| `metal_memoryless` | 0 disables the Metal memoryless render-target capability. Default 1. |
| `metal_memoryless_pool` | 1 (off by default): keeps the memory of a memoryless texture that goes and gives it to the next memoryless texture of the same device, shape (format, type, size, levels, samples, usage) and kind (tile-only or not) instead of a new texture from the library -- up to 4 of them and 256 MB, let go of after 2 s unused and all at once under memory pressure; its old contents are discarded first, metal_stats=1 adds a 'stats: memoryless pool:' line. Written 2026-12-22; on alioth's phone 2026-12-24 (Apple Maps, 9 minutes with the standard and the satellite map, metal_stats=1): works as made -- the 'memoryless textures given memory so far' total (a running total of memory handed out, not of memory held, nor of memory the kernel made: Mesa's buffer cache hands most of it out again) went from 132 to 2,724 MB (without the pool, on an earlier build: 2,013 to 86,985 MB in the same 9 minutes, with less drawn), 2,952 textures given kept memory, both maps drawn right. But the kernel's 'HakiosGPU: buffers' lines made as many buffers with it as without (711 against 675 in the 9 minutes, all programs), and Maps' times a buffer did not get better (encode 7.0 against 6.7 ms, GPU 4.6 against 4.9 ms): Mesa's buffer cache was already giving that memory again. Left off: nothing measured gets better; a memoryless texture needs real memory on this GPU anyway (metal_ds_real). Not yet tried on munch. Ported from xiongnemo/hakios-alioth 2b957ce3 and 55baca90. |
| `metal_msaa_ubwc` | The default since 2026-12-23: every Metal multisample texture (colour and depth/stencil) is made without UBWC compression, still tiled; metal_msaa_ubwc=1 makes them compressed again, as before (HAKIOS_METAL_MSAA_UBWC=1, rwa_device.msaa_no_ubwc, PIPE_BIND_CONST_BW). In Yamanote Rush the 4x RG11B10Float scene target came out as noise wherever it went through memory, and right with freedreno's compression off (noubwc). Ported from xiongnemo/hakios-alioth b6a98b14 and 7e6666dd. |
| `metal_nocopy` | On by default: 0 turns off serving -newBufferWithBytesNoCopy: and textures over its buffers or -newTextureWithBytesNoCopy: pages as mirrors filled before and written back after GPU use. |
| `metal_packed16_high` | 1 (off by default) serves Metal's four packed 16-bit formats (40-43) with their colour channels named from the high end, the old comparison table; by default they use Apple's low-end layout (B5G6R5, A1B5G5R5, A4B4G4R4, B5G5R5A1). RWA_PACKED16=0 still declines all four. Ported from xiongnemo/hakios-alioth 65885e8b. |
| `metal_plugin` | On by default since 2026-12-24 for Apple Maps only (`metal_plugin=0` turns it off; `metal_plugin=1` keeps the 2026-12-13 behaviour of giving the device through Apple's own Metal discovery to the applications the allow-list rules allow as well): the kernel's graphics accelerator service ('sgx', IOAcceleratorES) names the port's Metal plug-in (MetalPluginName AliothMetal, MetalPluginClassName AliothMetalPlugin), and MTLCreateSystemDefaultDevice() then opens /System/Library/Extensions/AliothMetal.bundle (a link to /redwood/lib/AliothMetal.bundle) in every process that asks. By default it gives the device only to the programs given it by default -- Apple Maps (`Maps`) -- and to those named in `metal_procs=` or /redwood/etc/metal-procs; the applications keep the device their own library registers, as before. Every other process gets no device. backboardd never: the kernel hides the two names from it and the bundle declines there too, so the compositor stays on OpenGL ES and `ca_metal=1` keeps its own registration (strike counter, hang watchdog). The kernel hides them from SpringBoard as well unless `metal_procs=` names it, so the bundle is not even loaded there. System Check's `metal.services` test looks for that name. Each process that asks says once on the console `aliothmetal-plugin[NAME PID]: allowed` or `declined`, and why. On munch, `metal_driver=hakios` (HakiosMetal) wins when both are asked for. Needs a root built with the Metal driver (METAL=1) and a system image made after 2026-12-13. On alioth's phone 2026-12-24 with `metal_plugin=1 metal_procs=Maps`: Maps drew with the port's driver, its tiles loaded over Wi-Fi without a SIM, and the standard map and the satellite view came out right (issue #11); the default the same day (no `metal_plugin=` or `metal_procs=`, the system image with Maps): 'aliothmetal-plugin[Maps ...]: allowed, Maps is one of the programs given the device by default', the standard map drawn right; the graphics gate on that build: no regression, and System Check's `metal.services` passes for the first time (the accelerator names the plug-in). Not yet tried on munch. Ported from xiongnemo/hakios-alioth 5769f161 and 704eec99. |
| `metal_pred_max` | N NIR instructions (off): a divergent leaf `if` whose arm has more than N instructions is branched over instead of predicated (tools/mesa/metal/ir3-wide-if-branch.patch, HAKIOS_IR3_PRED_MAX, set in Metal processes only). ir3 predicates every such arm, so every wave issues it whatever its condition, where a branch skips it when no fiber of the wave takes it -- the usual case for a condition that changes only from mesh to mesh. Yamanote Rush's YR/Toon fragment shader ran 2,344 of its 8,487 slots that way for every pixel; with 16, 124 (its main path's shortest way 1,361 -> 1,051 slots). The same results either way. Written 2026-12-23 (the PC's ir3_compiler: YR/Toon 8487 -> 8344 instructions); not run on the phone yet. Ported from xiongnemo/hakios-alioth 2e0c4bed. |
| `metal_present_after_gpu` | 1 (off) is a test road: a command buffer's scheduled handlers -- a present is one -- are delivered once the GPU has finished it, not once it is submitted. The GPU's one ring puts a frame before the window server's reading of it, but not before the display's own reading of a surface it was handed straight as a layer (an app's full-screen CAMetalLayer); if a picture is shown before it is finished (torn, half drawn), this should take that away, with presents coming later. |
| `metal_procs` | Program names (default: `Maps` since 2026-12-24): these programs of the system are given the port's Metal device through Metal's own discovery as well (executable names, e.g. `MediaRemoteUI`; also `/redwood/etc/metal-procs`, one a line), in addition to Apple Maps, which is given it by default (`metal_plugin=0`: none of them). App extensions and widgets only when named; SpringBoard only when this boot-arg names it (the kernel reads the boot-arg, not the file); `backboardd` never, even when named. A program named loads the driver and Mesa, and its Core Image, Vision and the like then work on the GPU: name one at a time. On alioth's phone 2026-12-24: `metal_procs=Maps` gave Apple Maps the device; no other program tried. Not yet tried on munch. Ported from xiongnemo/hakios-alioth 5769f161. |
| `metal_ptr_slots` | 1 (off by default): the Metal translator takes a pointer kept in a local (its byte offset kept there, where it points remembered while translating) and arrays of textures (array<texture2d<T>, N> bound as N textures, an element chosen at run time). Since 2026-12-22 also when the local is reached through a function's pointer argument whose offset the call site knows: a struct of device pointers built in a local and passed to a function of the module, where the pointers are read back. Corpus with the phone's switches: 8,588 -> 9,063 translated (144 by the same day's store through a chosen pointer, 331 through a known offset); none lost. Ported from xiongnemo/hakios-alioth 3e3f76d9. |
| `metal_quad_helpers` | On by default: 0 turns off helper invocations for fragment stages that take derivatives (air_finalize.c fs_takes_derivatives). |
| `metal_skip_draws` | PREFIX[,PREFIX...] (off): pipeline label prefixes, at most 8; a space in a label written `_`. A test road: every draw whose render pipeline's label begins with one of them is left out, in any pass (a draw that carries its pass's clears is still drawn all the same: the clears would go with it). The first draw left out of each prefix is said once. Made for Yamanote Rush's GPU hang, which comes in the first command buffer that draws with `YR/CabGlass` (the cab's window, met when the camera enters the cab) and in no buffer without it: metal_skip_draws=YR/CabGlass says whether that pipeline's draw is what hangs. Ported from xiongnemo/hakios-alioth e921e4c3. |
| `metal_split_locals` | On by default since 2026-12-21 (`=0` turns it off): each local array of a shader that is only loaded and stored as 32-bit words through its own element pointers becomes an array of its own (uint[] or uvec4[]), instead of bytes of the one scratch block every local shared; ir3 keeps it in registers (up to 256 bytes) or as constant data, where scratch was private memory for every pixel. Part of the translation cache's key. Ported from xiongnemo/hakios-alioth a5b2ef66 and 11a0db48. |
| `metal_stencil_clamp` | On by default since 2026-12-22; 0 masks again: a stencil reference above 255 is clamped to 255 as Apple's Metal does (259 tests and replaces as 255); =0 masks it to its low byte as before 2026-12-22 (259 became 3). System Check 47 metal.stencil.ref passes on the phone. Ported from xiongnemo/hakios-alioth 67d1495c. |
| `metal_stencil_twoface` | The default since 2026-12-23; metal_stencil_twoface=0 gives the back face a stencil state of its own only when the two faces' descriptors differ, as before 2026-12-23 -- and fd6 gives back faces their own reference only then, so one descriptor drawn with two references tests back faces against the front one. By default the back face's stencil state is enabled whenever the stencil test is, so back-facing triangles test against the draw's back reference (-setStencilFrontReferenceValue:backReferenceValue:), as turnip and the other Metal layers program both faces. System Check metal.stencil.ref and metal.apple.stencil.refs pass with it on. Ported from xiongnemo/hakios-alioth 67d1495c and 7a090277. |
| `metal_tile_unresolve` | 0 (default 1 since 2026-12-23): metal_tile_unresolve=0 brings back the old road, as before 2026-12-23. By default a multisample render pass resolved inside the GPU's tiles writes only the resolve texture; the pass's own multisample texture is not written, and Metal leaves those samples undefined after a resolve-only store (MultisampleResolve). Unity's URP on this device loads them in its next passes, as an immediate-mode GPU keeps them. By default such a texture remembers its resolve texture, and a later pass that loads it (and is not itself resolved in the tiles) first copies the resolve texture back into every sample (a 1-sample to N-sample blit on the GPU), then runs as before. Level 0 and slice 0 only; the console says it once (`metal_tile_unresolve=1: a WxH multisample texture loaded ...`). Yamanote Rush in rain: its opaque pass (4x RG11B10Float) is resolved in the tiles, then its sky pass and its rain pass load the samples, and the rain pass adds the wet-ground reflection. Without this the stale samples carried the previous frame's reflection, which added up frame after frame to inf/NaN: black blots with white glowing edges, and a white haze where the cab, the tracks and the platform should be. On alioth's phone (2026-12-23): Yamanote Rush in rain right with it (run 202104) and wrong without it; System Check metal.msaa.reload. Ported from xiongnemo/hakios-alioth cd5bf14a and 4002c771. |
| `metal_ubo_range` | On by default: 0 turns off copying a constant buffer no further than its shader reads. |
| `metal_ubwc_clear` | 1 (off): a new texture with UBWC compression has its compression flags cleared when it is made, not at its first GPU write. freedreno (25.0.7) already clears the flags of every new compressed texture before the first batch that writes it; a read before any write (sampling it, -getBytes:, a copy from it) decodes whatever flags the memory's earlier owner left. With this switch the driver writes the texture once when it is made -- its first texel set to zero by the GPU's 2D engine -- and freedreno clears the flags for that write. Only textures the GPU reports as compressed; never IOSurface imports. metal_zero_new (on by default) clears every new texture whole, flags too, so this matters with metal_zero_new=0. Ported from xiongnemo/hakios-alioth 7a090277. |
| `metal_vs_end_nops` | 1-256 (off): N nops just before every vertex shader's end (ir3's `HAKIOS_IR3_VS_END_NOPS`, our patch `tools/mesa/metal/ir3-vs-nops-noei.patch`; part of ir3's disk-cache key). Mesa issue 16389 quotes the Qualcomm driver's rule "ensure that VS instruction count is at least 64 by inserting the appropriate # of nops"; in Yamanote Rush's hung frame 13 draws have vertex shaders of 32 instructions or fewer. A test road for its GPU hang; 64 makes every vertex shader at least 64 long. Written 2026-12-24; not run on the phone yet; not yet tried on munch. Ported from xiongnemo/hakios-alioth 05baf47f. |
| `metal_vs_out32` | On by default: 0 leaves vertex stages' 16-bit outputs at 16 bits instead of storing them as 32 bits (air_finalize.c widen_vs_outputs16). |
| `metal_zero_new` | The default since 2026-12-23; metal_zero_new=0 hands new textures and buffers out with whatever their memory holds, as before 2026-12-23. By default they read as zeros before their first write, as Apple's do (measured by metal2vulkan): a texture of -newTextureWithDescriptor: is cleared by the GPU when made (Gallium's clear_texture, or a map for compressed formats), a buffer of -newBufferWithLength: is zeroed by the processor. Not covered: memoryless textures, textures over IOSurfaces or over buffers, no-copy buffers and -newBufferWithBytes:. System Check 47 metal.fresh.contents passes with it on. Ported from xiongnemo/hakios-alioth 67d1495c and 7a090277. |
| `metal_zonly_sysmem` | 1 (off): freedreno renders a Metal render pass that draws into a depth (or depth/stencil) attachment only -- no colour attachment, one sample -- of 1 Mpx or more in system memory instead of in tiles: a shadow map. Yamanote Rush's 4096x2048 shadow pass took 7.35 ms a frame in 33 tiles (each tile replays the draws that reach it, after a binning pass, and writes its depth out) and 2.3 ms where freedreno had put it in system memory itself (`metal_gpu_trace=1`, 2026-12-23). `tools/mesa/metal/fd-zonly-sysmem.patch` (HAKIOS_FDM_ZONLY_SYSMEM); a pass that must stay in tiles stays; `metal_fd_trace=1` logs which. Ported from xiongnemo/hakios-alioth b7e4851d. |
| `munch_cc_trace` | 1 logs which CommCenter XPC requests each client sends and the shape of each answer (class or nil, error code; never a value), for the first few calls of each. Default 0. |
| `munch_cell` | 1 turns on the tested cellular profile in one switch (as alioth's dualsim=1): SIM (one SIM, as on alioth; munch_dsds=1 adds the second), signal, SMS, calls and airplane mode through the X55 and the stock CommCenter (impl2), modem NV writes guarded; an argument also given on the line keeps its own value. Default 0. |
| `munch_dsds` | 1 turns on dual SIM (as alioth's dualsim=1): the CommCenter DSDS shim, dual SIM capability, a stable label per slot and the second SIM's GW session; 2 also logs CommCenter's label probes; default 0, one SIM. |
| `munch_wifi_autojoin` | 1 enables hk_wifijoin to re-associate known networks through wifid. Default 1. |
| `nfc` | 0 disables NFC, 1 runs the NCI handshake, and 2 starts the reader. Default 0 on Munch. |
| `nfc_poll_v` | 1 adds diagnostic NFC-V polling with nfc=2. Default 0. |
| `otg_fast_ms` | Sample USB host faults every 2–100 ms. Omit for the normal 250 ms interval. |
| `prox` | 1 looks up SEE proximity and enables HID proximity if the service is available. Default 1 (munch defaults). |
| `sensor_dark` | 1 samples orientation and light once per second while blanked. Default 0. |
| `state_shaders` | 1 saves compiled shaders and Metal translations inside saved app states. Default 1. |
| `surf_events` | 1 enables MiniIOSurface shared events and listener delivery. Default 0. |
| `sysapps_rescan` | 1 rescans and re-registers /Applications/*.app when the system image changes on a kept data volume; 2 rescans every boot. |
| `tap_to_wake` | 0 seeds the switch off, 1 retains the iOS initial setting. By default Munch seeds the switch on if it has no saved value. |
| `touch_crc0` | 1 accepts complete zero-CRC FT3658U frames. 2 also tries shifted or idle-tail frames. Default 0. |
| `touch_dark_stop` | 1 pauses FT3658U reports while blanked and touch detection is disabled. Default 0. |
| `touch_dummy` | Override the number of SPI dummy bytes in FT3658U report reads. Default 3. |
| `touch_read_ctrl` | Override the FT3658U report read control byte. Default 0xA0. 0x80 reads without CRC. |
| `touch_skip_zero` | 1 (off): replacement screens whose FocalTech part (runtime ID 0x5652, issue #18) gives zeros for an empty report slot where the stock part gives 0xff: such a slot read as finger 0 down at 0, 0 and held there, so a real touch became the second finger and needed two fingers to act. With this a slot at 0, 0 that is not a lift is left out, and a report of zeros from end to end is not believed (no finger put down, none lifted). Found, and fixed in the input path, by @songchiyu (xiongnemo/hakios-alioth issue #18); the same in the touch driver. The touch at the panel's very corner pixel is lost with it. Ported from xiongnemo/hakios-alioth 3123b084. |
| `touch_wake` | 0 disables wake, 1 allows a tap, 2 requires two taps, and 3 follows the iOS setting. Default 3 on Munch. |
| `usb_hsphy` | 1 reads USB HS PHY tuning. 2 also votes on its existing rail. Default 0. |
| `usb_idle_ms` | Poll USB every 5–200 ms while detached. Omit to keep the normal interval. |
| `usb_live` | 1 publishes USB volumes as separate Files locations. Build with LIVEFS=1. Default 0. |
| `usb_syslog` | Stream live kernel messages and report the Wi-Fi IPv4 address over paired USB (usb=3, default off). |
| `usbmsc_quiet` | 1 delays commands after attach and reduces health-check traffic. Default 0. |
| `usbsh_fork` | 0 (default 1 since 2026-12-23): usbsh's TCP port (2323, the computer's way in over usbmux or Wi-Fi) serves every connection in a process of its own, and a peer that has gone no longer holds a write for ever (60 s). With 0 it serves them one after another, as before 2026-12-23: one connection that never ended (a program that did not finish, a hang-up that never arrived) held all the others, and the kernel logged `connection -> 2323 refused (Operation timed out)` for minutes | the old way stopped answering three times in Yamanote Rush runs on 2026-12-23; on alioth the new way answered through a graphics gate and a whole Yamanote Rush run that evening (console, GPU trace, shader modules and draw traces all fetched); not yet tried on munch. Munch's usbsh did not have the TCP listener yet; it is ported here from alioth with the fork fix. Ported from xiongnemo/hakios-alioth 0161029d and 4e9a0493. |
| `var_hfs_new` | 1 permits DSU HFS+ formatting when the first block is empty. The loader injects 2 on a fresh claim. Default 0. |
| `wifi_file` | 1 joins /redwood/fw/network automatically at boot; 0 waits for Settings > Wi-Fi. From xiongnemo/hakios-alioth (Akhdaa munch port). |
| `wifi_ht_ampdu` | HT A-MPDU length factor (1-3: 16, 32, 64 KB; 0 keeps driver default). Default 3. |
| `wifi_leave_quiet` | 1 suppresses link-down when a Wi-Fi leave finds no active link. Default 0. |
| `wifi_mimo` | 1 enables 2-stream Wi-Fi SMPS (MIMO) capability. Default 1. |
| `wifi_ps_dark` | 1 enables station power saving while the panel is blanked. Default 0. |
| `wifi_rssi_bounds` | 1 answers wifid's RSSI_BOUNDS (106) request so auto-join accepts known networks. Default 1. |
| `wifi_rssi_event` | 1 sends APPLE80211_M_RSSI_CHANGED on link-up and every 5 s (keeps status bar Wi-Fi bars accurate). From xiongnemo/hakios-alioth (Akhdaa munch port). |

## GPU and display (207)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `adreno` | K | `hakios.adreno.c` | `CONFIG_ADRENO` |  |
| `adreno_blind` | K | `hakios.adreno.c` | `CONFIG_ADRENO_BLIND` |  |
| `adreno_dirty` | K | `hakios.adreno.c` | `CONFIG_ADRENO_DIRTY` |  |
| `adreno_fine` | K | `hakios.adreno.c` | `CONFIG_ADRENO_FINE` |  |
| `adreno_keep` | K | `hakios.adreno.c` | `CONFIG_ADRENO_KEEP` |  |
| `adreno_only` | K | `hakios.adreno.c` | `CONFIG_ADRENO_ONLY` |  |
| `adreno_pause` | K | `hakios.adreno.c` | `CONFIG_ADRENO_PAUSE` |  |
| `adreno_return` | K | `hakios.adreno.c` | `CONFIG_ADRENO_RETURN` |  |
| `adreno_skip` | K | `hakios.adreno.c` | `CONFIG_ADRENO_SKIP` |  |
| `adreno_speed` | K | `hakios.adreno.c` | `CONFIG_ADRENO_SPEED` |  |
| `adreno_stale_clocks` | K | `hakios.adreno.c` | `CONFIG_ADRENO_STALE_CLOCKS` |  |
| `adreno_stream1` | K | `hakios.adreno.c` | `CONFIG_ADRENO_STREAM1` |  |
| `adreno_watch` | K | `hakios.adreno.c` | `CONFIG_ADRENO_WATCH` |  |
| `appgl_discard` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_DISCARD` |  |
| `appgl_errors` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_ERRORS` |  |
| `appgl_finish` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_FINISH` |  |
| `appgl_fps` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_FPS` |  |
| `appgl_mark` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_MARK` |  |
| `appgl_seed` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_SEED` |  |
| `appgl_sum` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_SUM` |  |
| `appgl_surfaces` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_SURFACES` |  |
| `appgl_wait_ms` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WAIT_MS` |  |
| `appgl_watch` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WATCH` |  |
| `appgl_way` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WAY` |  |
| `appgl_ways` | U | `eagl.c`, `eagl_app.c` | `CONFIG_APPGL_WAYS` |  |
| `bl_auto_pct` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_BL_AUTO_PCT` |  |
| `bl_dim_ms` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_BL_DIM_MS` |  |
| `bl_panel_dim` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_BL_PANEL_DIM` |  |
| `board_pil_gpu` | K | `hakios.adreno.c` | `CONFIG_BOARD_PIL_GPU` |  |
| `board_pil_gpu_size` | K | `hakios.adreno.c` | `CONFIG_BOARD_PIL_GPU_SIZE` |  |
| `ddr_vote` | K | `hakios.cpufreq.c`, `munch_dsi.c` | `CONFIG_DDR_VOTE` |  |
| `disp_census` | K | `munch_dsi.c` | `CONFIG_DISP_CENSUS` |  |
| `disp_off_ar` | K | `munch_dsi.c` | `CONFIG_DISP_OFF_AR` |  |
| `display_probe` | K | `hakios.adreno.c` | `CONFIG_DISPLAY_PROBE` |  |
| `fb_back` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_BACK` |  |
| `fb_backlight` | KU | `MiniIOMobileFramebuffer.cpp`, `inject.c`, `inject_sb.c`, `munch_dsi.c` | `CONFIG_FB_BACKLIGHT` |  |
| `fb_beam` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_BEAM` |  |
| `fb_beat` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_BEAT` |  |
| `fb_bind` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_BIND` |  |
| `fb_ca_hz` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CA_HZ` |  |
| `fb_clear_sync` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CLEAR_SYNC` |  |
| `fb_cmd_sync` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CMD_SYNC` |  |
| `fb_color` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_COLOR` |  |
| `fb_compose` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_COMPOSE` |  |
| `fb_corner` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_CORNER` |  |
| `fb_diff` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_DIFF` |  |
| `fb_direct` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_DIRECT` |  |
| `fb_direct_use` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_DIRECT_USE` |  |
| `fb_filter` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_FILTER` |  |
| `fb_hole` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HOLE` |  |
| `fb_hole_x` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HOLE_X` |  |
| `fb_hole_y` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HOLE_Y` |  |
| `fb_hz` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_HZ` |  |
| `fb_intf` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_INTF` |  |
| `fb_layers_up` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_LAYERS_UP` |  |
| `fb_measure` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_MEASURE` |  |
| `fb_night` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_NIGHT` |  |
| `fb_opaque` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_OPAQUE` |  |
| `fb_present_lead` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_PRESENT_LEAD` |  |
| `fb_present_now` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_PRESENT_NOW` |  |
| `fb_pri` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_PRI` |  |
| `fb_queue` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_QUEUE` |  |
| `fb_rows` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_ROWS` |  |
| `fb_scan` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SCAN` |  |
| `fb_scan_miss` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SCAN_MISS` |  |
| `fb_sleep` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SLEEP` |  |
| `fb_slots` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_SLOTS` |  |
| `fb_slots_more` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_SLOTS_MORE` |  |
| `fb_slots_pa` | KL | `MiniIOMobileFramebuffer.cpp`, `loader.c` | `CONFIG_FB_SLOTS_PA` |  |
| `fb_stats` | K | `MiniIOMobileFramebuffer.cpp`, `hakios.adreno.c` | `CONFIG_FB_STATS` |  |
| `fb_swap_async` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SWAP_ASYNC` |  |
| `fb_swap_early` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SWAP_EARLY` |  |
| `fb_swap_wait` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_SWAP_WAIT` |  |
| `fb_threads` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_THREADS` |  |
| `fb_vsync` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_VSYNC` |  |
| `fb_vsync_dark` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_VSYNC_DARK` |  |
| `fb_vsync_lead` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_VSYNC_LEAD` |  |
| `fb_yuv` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FB_YUV` |  |
| `fbheight` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FBHEIGHT` |  |
| `fbscale` | KU | `MiniIOMobileFramebuffer.cpp`, `inject.c` | `CONFIG_FBSCALE` |  |
| `fbsubtype` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FBSUBTYPE` |  |
| `fbtrace` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_FBTRACE` |  |
| `fbwidth` | KU | `MiniIOMobileFramebuffer.cpp`, `inject_sb.c` | `CONFIG_FBWIDTH` |  |
| `gl_drawn_seed` | KU | `MiniIOSurface.cpp`, `eagl.c`, `eagl_app.c` | `CONFIG_GL_DRAWN_SEED` |  |
| `gl_driver_prio` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GL_DRIVER_PRIO` |  |
| `gl_gpu_trace` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_GPU_TRACE` |  |
| `gl_ir3_threads` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_IR3_THREADS` |  |
| `gl_nodefer` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_NODEFER` |  |
| `gl_restore_sysmem_draws` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_RESTORE_SYSMEM_DRAWS` |  |
| `gl_state_stream` | U | `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_GL_STATE_STREAM` |  |
| `gl_wrap_once` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GL_WRAP_ONCE` |  |
| `glblit` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLBLIT` |  |
| `glcensus` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLCENSUS` |  |
| `glcheck` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLCHECK` |  |
| `glcopy` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLCOPY` |  |
| `glearly` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLEARLY` |  |
| `glenv` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLENV` |  |
| `glfetch` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLFETCH` |  |
| `glframes` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLFRAMES` |  |
| `glgroup` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLGROUP` |  |
| `glnumbers` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLNUMBERS` |  |
| `glplain` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPLAIN` |  |
| `glprecision` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPRECISION` |  |
| `glprobe` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPROBE` |  |
| `glprof` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPROF` |  |
| `glprof_thread` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLPROF_THREAD` |  |
| `glshaders` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHADERS` |  |
| `glshow` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHOW` |  |
| `glshow_part` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHOW_PART` |  |
| `glshow_zoom` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSHOW_ZOOM` |  |
| `glskip` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSKIP` |  |
| `glslow` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSLOW` |  |
| `glsync` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLSYNC` |  |
| `gltargetcopy` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTARGETCOPY` |  |
| `gltrace` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE` |  |
| `gltrace_at` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_AT` |  |
| `gltrace_corners` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_CORNERS` |  |
| `gltrace_draws` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_DRAWS` |  |
| `gltrace_frames` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_FRAMES` |  |
| `gltrace_function` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_FUNCTION` |  |
| `gltrace_lit` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_LIT` |  |
| `gltrace_look` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_LOOK` |  |
| `gltrace_place` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_PLACE` |  |
| `gltrace_shaders` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_SHADERS` |  |
| `gltrace_uniforms` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLTRACE_UNIFORMS` |  |
| `glwait` | U | `eagl.c`, `eagl_app.c` | `CONFIG_GLWAIT` |  |
| `gpu` | K | `hakios.adreno.c` | `CONFIG_GPU` |  |
| `gpu_acd` | K | `hakios.adreno.c` | `CONFIG_GPU_ACD` |  |
| `gpu_anim_floor` | K | `hakios.adreno.c` | `CONFIG_GPU_ANIM_FLOOR` |  |
| `gpu_cached` | K | `hakios.gpu.cpp` | `CONFIG_GPU_CACHED` |  |
| `gpu_dcvs` | K | `hakios.adreno.c` | `CONFIG_GPU_DCVS` |  |
| `gpu_exact` | K | `hakios.adreno.c` | `CONFIG_GPU_EXACT` |  |
| `gpu_fixes` | K | `hakios.adreno.c` | `CONFIG_GPU_FIXES` |  |
| `gpu_hang_forgive` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_FORGIVE` |  |
| `gpu_hang_map` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_MAP` |  |
| `gpu_hang_s` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_S` |  |
| `gpu_hang_sp` | K | `hakios.adreno.c` | `CONFIG_GPU_HANG_SP` |  |
| `gpu_hwcg` | K | `hakios.adreno.c` | `CONFIG_GPU_HWCG` |  |
| `gpu_inval_scan` | K | `hakios.gpu.cpp` | `CONFIG_GPU_INVAL_SCAN` |  |
| `gpu_irq` | K | `hakios.adreno.c` | `CONFIG_GPU_IRQ` |  |
| `gpu_keep` | K | `hakios.gpu.cpp` | `CONFIG_GPU_KEEP` |  |
| `gpu_level` | K | `hakios.adreno.c` | `CONFIG_GPU_LEVEL` |  |
| `gpu_log` | K | `hakios.adreno.c` | `CONFIG_GPU_LOG` |  |
| `gpu_perf_s` | K | `hakios.adreno.c` | `CONFIG_GPU_PERF_S` |  |
| `gpu_push_gpuonly` | K | `hakios.gpu.cpp` | `CONFIG_GPU_PUSH_GPUONLY` |  |
| `gpu_push_ms` | K | `hakios.gpu.cpp` | `CONFIG_GPU_PUSH_MS` |  |
| `gpu_push_write` | K | `hakios.gpu.cpp` | `CONFIG_GPU_PUSH_WRITE` |  |
| `gpu_rail_top` | K | `hakios.adreno.c` | `CONFIG_GPU_RAIL_TOP` |  |
| `gpu_recover` | K | `hakios.gpu.cpp` | `CONFIG_GPU_RECOVER` |  |
| `gpu_reg` | K | `hakios.adreno.c` | `CONFIG_GPU_REG` |  |
| `gpu_ring_switch` | K | `hakios.adreno.c` | `CONFIG_GPU_RING_SWITCH` |  |
| `gpu_sleep` | K | `hakios.gpu.cpp` | `CONFIG_GPU_SLEEP` |  |
| `gpu_sleep_cx` | K | `hakios.adreno.c` | `CONFIG_GPU_SLEEP_CX` |  |
| `gpu_sleep_test` | K | `hakios.adreno.c` | `CONFIG_GPU_SLEEP_TEST` |  |
| `gpu_spaces` | K | `hakios.adreno.c` | `CONFIG_GPU_SPACES` |  |
| `gpu_switch_wait` | K | `hakios.adreno.c` | `CONFIG_GPU_SWITCH_WAIT` |  |
| `gpu_test_hang` | K | `hakios.gpu.cpp` | `CONFIG_GPU_TEST_HANG` |  |
| `gpu_test_nomem` | K | `hakios.gpu.cpp` | `CONFIG_GPU_TEST_NOMEM` |  |
| `gpu_wrap` | K | `hakios.gpu.cpp` | `CONFIG_GPU_WRAP` |  |
| `gpu_wrap_ms` | K | `hakios.gpu.cpp` | `CONFIG_GPU_WRAP_MS` |  |
| `gpugov` | K | `hakios.adreno.c` | `CONFIG_GPUGOV` |  |
| `gpugov_down` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_DOWN` |  |
| `gpugov_down_ms` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_DOWN_MS` |  |
| `gpugov_idle` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_IDLE` |  |
| `gpugov_jump` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_JUMP` |  |
| `gpugov_pending` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_PENDING` |  |
| `gpugov_touch_ms` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_TOUCH_MS` |  |
| `gpugov_up` | K | `hakios.adreno.c` | `CONFIG_GPUGOV_UP` |  |
| `hakios_kver` | K | `MiniIOMobileFramebuffer.cpp`, `hakios.version.c` |  | the loader (from the payload's kernel.ver) |
| `hdb_screen` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_HDB_SCREEN` |  |
| `mdp_clk` | K | `munch_dsi.c` | `CONFIG_MDP_CLK` |  |
| `mesa_cache` | U | `alioth_metal.m`, `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_MESA_CACHE` |  |
| `mesa_cache_files` | U | `alioth_metal.m`, `gl_osmesa.c`, `gl_osmesa_app.c` | `CONFIG_MESA_CACHE_FILES` |  |
| `metal` | KU | `HakiosMetal.m`, `MiniIOMobileFramebuffer.cpp`, `inject_alioth_metal.c`, `inject_sb.c` | `CONFIG_METAL` |  |
| `metal_driver` | KU | `MiniIOMobileFramebuffer.cpp`, `inject_alioth_metal.c` | `CONFIG_METAL_DRIVER` |  |
| `metal_plugin` | KU | `MiniIOMobileFramebuffer.cpp`, `alioth_metal_plugin.m` | `CONFIG_METAL_PLUGIN` |  |
| `metal_procs` | KU | `MiniIOMobileFramebuffer.cpp`, `alioth_metal_plugin.m` | `CONFIG_METAL_PROCS` |  |
| `panel` | K | `munch_dsi.c` | `CONFIG_PANEL` |  |
| `panel_11bit` | K | `munch_dsi.c` | `CONFIG_PANEL_11BIT` |  |
| `panel_bl_curve` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_PANEL_BL_CURVE` |  |
| `panel_bl_nits` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_PANEL_BL_NITS` |  |
| `panel_check` | K | `munch_dsi.c` | `CONFIG_PANEL_CHECK` |  |
| `panel_dcs` | K | `munch_dsi.c` | `CONFIG_PANEL_DCS` |  |
| `panel_hs` | K | `munch_dsi.c` | `CONFIG_PANEL_HS` |  |
| `panel_hz` | K | `hakios.munch_flip.c`, `munch_dsi.c` | `CONFIG_PANEL_HZ` |  |
| `panel_level` | K | `MiniIOMobileFramebuffer.cpp`, `munch_dsi.c` | `CONFIG_PANEL_LEVEL` |  |
| `panel_pause` | K | `munch_dsi.c` | `CONFIG_PANEL_PAUSE` |  |
| `panel_sleep` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_PANEL_SLEEP` |  |
| `panel_te120` | K | `munch_dsi.c` | `CONFIG_PANEL_TE120` |  |
| `rec_mb` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_MB` |  |
| `rec_ring` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_RING` |  |
| `rec_secs` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_SECS` |  |
| `rec_start` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_START` |  |
| `rec_step` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REC_STEP` |  |
| `refresh_idle` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REFRESH_IDLE` |  |
| `refresh_idle_ms` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_REFRESH_IDLE_MS` |  |
| `screen_power` | K | `MiniIOMobileFramebuffer.cpp` | `CONFIG_SCREEN_POWER` |  |
| `surf_clear` | K | `MiniIOSurface.cpp` | `CONFIG_SURF_CLEAR` |  |
| `surf_events` | K | `MiniIOSurface.cpp` | `CONFIG_SURF_EVENTS` |  |
| `surf_wrap` | K | `MiniIOSurface.cpp` | `CONFIG_SURF_WRAP` |  |
| `surftrace` | K | `MiniIOSurface.cpp` | `CONFIG_SURFTRACE` |  |
| `surftrace_of` | K | `MiniIOSurface.cpp` | `CONFIG_SURFTRACE_OF` |  |
| `touch_lat` | KU | `HakiosMetalCA.m`, `MiniIOMobileFramebuffer.cpp`, `eagl.c`, `eagl_app.c`, `hakios.goodix.c`, `hakios.gpu.cpp`, `hakios.input.c`, `hakios.munch_touch.c`, `inject.c`, `inject_sb.c` | `CONFIG_TOUCH_LAT` |  |
| `touch_sync` | K | `MiniIOMobileFramebuffer.cpp`, `hakios.input.c` | `CONFIG_TOUCH_SYNC` |  |
| `var_store` | KLU | `gl_osmesa.c`, `gl_osmesa_app.c`, `gnss_bootargs.h`, `hakios.munch_x55.c`, `hakios.otg.c`, `init.c`, `inject_np.m`, `inject_ui.c`, `loader.c`, `usbmount.c` | `CONFIG_VAR_STORE` |  |
| `vblur` | U | `eagl.c`, `eagl_app.c` | `CONFIG_VBLUR` |  |
| `wifi_ps_dark` | K | `munch_dsi.c` | `CONFIG_WIFI_PS_DARK` |  |

## Security stand-ins (3)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `munch_passcode` | KLU | `MiniAppleKeyStore.cpp`, `init.c`, `inject_sb.c`, `loader.c` | `CONFIG_MUNCH_PASSCODE` |  |
| `privs` | K | `kern_minimac.c` | `CONFIG_PRIVS` |  |
| `sbx` | K | `kern_minimac.c` | `CONFIG_SBX` |  |

## Wi-Fi (56)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `pcie_sid` | K | `hakios.munch_mhi.c`, `hakios.wifi.c` | `CONFIG_PCIE_SID` |  |
| `pcie_sid_mask` | K | `hakios.munch_mhi.c`, `hakios.wifi.c` | `CONFIG_PCIE_SID_MASK` |  |
| `wifi` | KU | `hakios.wifi.c`, `hk_wifijoin.c` | `CONFIG_WIFI` |  |
| `wifi_again` | K | `hakios.wifi.c` | `CONFIG_WIFI_AGAIN` |  |
| `wifi_answers` | K | `hakios.apple80211.c` | `CONFIG_WIFI_ANSWERS` |  |
| `wifi_ask` | K | `hakios.wifi.c` | `CONFIG_WIFI_ASK` |  |
| `wifi_ba` | K | `lx_80211.c` | `CONFIG_WIFI_BA` | implied by wifi=1 |
| `wifi_cal` | K | `hakios.wlfw.c` | `CONFIG_WIFI_CAL` |  |
| `wifi_ce_storm` | K | `lx_bus.c` | `CONFIG_WIFI_CE_STORM` |  |
| `wifi_dirty` | K | `hakios.wifi.c` | `CONFIG_WIFI_DIRTY` |  |
| `wifi_eap_assoc` | K | `hakios.apple80211.c` | `CONFIG_WIFI_EAP_ASSOC` |  |
| `wifi_eap_wait` | K | `lx_80211.c` | `CONFIG_WIFI_EAP_WAIT` |  |
| `wifi_file` | K | `hakios.wifi.c` | `CONFIG_WIFI_FILE` |  |
| `wifi_fine` | K | `hakios.wifi.c` | `CONFIG_WIFI_FINE` |  |
| `wifi_he` | K | `lx_80211.c` | `CONFIG_WIFI_HE` |  |
| `wifi_hold` | K | `lx_bus.c` | `CONFIG_WIFI_HOLD` |  |
| `wifi_ht_ampdu` | K | `lx_80211.c` | `CONFIG_WIFI_HT_AMPDU` |  |
| `wifi_idle` | K | `hakios.munch_mhi.c`, `hakios.wifi.c`, `lx_base.c`, `lx_bus.c` | `CONFIG_WIFI_IDLE` |  |
| `wifi_irq` | K | `lx_bus.c` | `CONFIG_WIFI_IRQ` | implied by wifi=1 |
| `wifi_join` | K | `lx_bus.c` | `CONFIG_WIFI_JOIN` |  |
| `wifi_keep` | K | `hakios.wifi.c` | `CONFIG_WIFI_KEEP` | implied by wifi=1 |
| `wifi_leave_quiet` | K | `hakios.sta.c` | `CONFIG_WIFI_LEAVE_QUIET` |  |
| `wifi_listen` | K | `hakios.wifi.c` | `CONFIG_WIFI_LISTEN` |  |
| `wifi_loud` | K | `hakios.wifi.c` | `CONFIG_WIFI_LOUD` |  |
| `wifi_lx` | K | `hakios.wifi.c`, `lx_bus.c` | `CONFIG_WIFI_LX` | implied by wifi=1 (as 2) |
| `wifi_lx_step` | K | `lx_base.c` | `CONFIG_WIFI_LX_STEP` |  |
| `wifi_mac` | K | `hakios.wifi.c` | `CONFIG_WIFI_MAC` |  |
| `wifi_mimo` | K | `lx_80211.c` | `CONFIG_WIFI_MIMO` |  |
| `wifi_mission` | K | `hakios.wlfw.c` | `CONFIG_WIFI_MISSION` |  |
| `wifi_mon_ms` | K | `lx_base.c` | `CONFIG_WIFI_MON_MS` |  |
| `wifi_new` | K | `hakios.wifi.c` | `CONFIG_WIFI_NEW` |  |
| `wifi_off_wait` | K | `lx_bus.c` | `CONFIG_WIFI_OFF_WAIT` |  |
| `wifi_pause` | K | `hakios.wifi.c` | `CONFIG_WIFI_PAUSE` |  |
| `wifi_predeauth` | K | `lx_80211.c` | `CONFIG_WIFI_PREDEAUTH` |  |
| `wifi_quiet` | K | `lx_bus.c` | `CONFIG_WIFI_QUIET` |  |
| `wifi_radio_read` | K | `hakios.wifi.c` | `CONFIG_WIFI_RADIO_READ` |  |
| `wifi_ready` | K | `hakios.wlfw.c` | `CONFIG_WIFI_READY` |  |
| `wifi_retry` | K | `hakios.sta.c` | `CONFIG_WIFI_RETRY` |  |
| `wifi_return` | K | `hakios.wifi.c` | `CONFIG_WIFI_RETURN` |  |
| `wifi_rssi_bounds` | K | `hakios.apple80211.c` | `CONFIG_WIFI_RSSI_BOUNDS` |  |
| `wifi_rssi_event` | K | `hakios.apple80211.c` | `CONFIG_WIFI_RSSI_EVENT` |  |
| `wifi_rssi_threshold` | K | `hakios.apple80211.c` | `CONFIG_WIFI_RSSI_THRESHOLD` |  |
| `wifi_sae` | K | `hakios.apple80211.c`, `lx_80211.c` | `CONFIG_WIFI_SAE` |  |
| `wifi_scan` | K | `lx_bus.c` | `CONFIG_WIFI_SCAN` |  |
| `wifi_set_root` | K | `hakios.apple80211.c` | `CONFIG_WIFI_SET_ROOT` |  |
| `wifi_settings` | K | `hakios.sta.c` | `CONFIG_WIFI_SETTINGS` |  |
| `wifi_smmu` | K | `hakios.wifi.c` | `CONFIG_WIFI_SMMU` | implied by wifi=1 (as 2) |
| `wifi_station` | K | `lx_bus.c` | `CONFIG_WIFI_STATION` | implied by wifi=1 |
| `wifi_step` | K | `hakios.wifi.c` | `CONFIG_WIFI_STEP` |  |
| `wifi_test_fail` | K | `hakios.sta.c` | `CONFIG_WIFI_TEST_FAIL` |  |
| `wifi_wait` | K | `hakios.wifi.c` | `CONFIG_WIFI_WAIT` |  |
| `wifi_watch` | K | `hakios.wifi.c` | `CONFIG_WIFI_WATCH` |  |
| `wifi_wide` | K | `lx_80211.c` | `CONFIG_WIFI_WIDE` | implied by wifi=1 |
| `wifi_wpa3_refuse` | K | `hakios.apple80211.c` | `CONFIG_WIFI_WPA3_REFUSE` |  |
| `wifi_wpa_strict` | K | `lx_80211.c` | `CONFIG_WIFI_WPA_STRICT` |  |
| `wifi_wq_idle` | K | `hakios.wifi.c`, `lx_base.c` | `CONFIG_WIFI_WQ_IDLE` |  |

## Cellular (54)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `cell_ipv4_guard` | K | `hakios.cell.c` | `CONFIG_CELL_IPV4_GUARD` |  |
| `modem` | K | `hakios.mpss.c` | `CONFIG_MODEM` |  |
| `modem_again` | K | `hakios.mpss.c` | `CONFIG_MODEM_AGAIN` |  |
| `modem_apn` | K | `hakios.mpss.c` | `CONFIG_MODEM_APN` |  |
| `modem_buffer` | K | `hakios.mpss.c` | `CONFIG_MODEM_BUFFER` |  |
| `modem_data_nobind` | K | `hakios.mpss.c` | `CONFIG_MODEM_DATA_NOBIND` |  |
| `modem_data_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_DATA_OFF` |  |
| `modem_data_wait` | K | `hakios.mpss.c` | `CONFIG_MODEM_DATA_WAIT` |  |
| `modem_dpm_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_DPM_OFF` |  |
| `modem_ipa` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA` |  |
| `modem_ipa_bus_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_BUS_OFF` |  |
| `modem_ipa_data_off` | K | `hakios.ipa.c` | `CONFIG_MODEM_IPA_DATA_OFF` |  |
| `modem_ipa_data_trace` | K | `hakios.cell.c`, `hakios.ipa.c` | `CONFIG_MODEM_IPA_DATA_TRACE` |  |
| `modem_ipa_fw` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_FW` |  |
| `modem_ipa_fw_at` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_FW_AT` |  |
| `modem_ipa_gsi_enable` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_GSI_ENABLE` |  |
| `modem_ipa_item` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_ITEM` |  |
| `modem_ipa_no_probe` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_NO_PROBE` |  |
| `modem_ipa_quiet` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_QUIET` |  |
| `modem_ipa_raw` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_RAW` |  |
| `modem_ipa_routes` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_ROUTES` |  |
| `modem_ipa_skip_uc` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_SKIP_UC` |  |
| `modem_ipa_smmu_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_IPA_SMMU_OFF` |  |
| `modem_keep` | K | `hakios.mpss.c` | `CONFIG_MODEM_KEEP` |  |
| `modem_listen` | K | `hakios.mpss.c` | `CONFIG_MODEM_LISTEN` |  |
| `modem_nas_wait` | K | `hakios.mpss.c` | `CONFIG_MODEM_NAS_WAIT` |  |
| `modem_new` | K | `hakios.mpss.c` | `CONFIG_MODEM_NEW` |  |
| `modem_no_ipa_qmi` | K | `hakios.mpss.c` | `CONFIG_MODEM_NO_IPA_QMI` |  |
| `modem_no_nav` | K | `hakios.mpss.c` | `CONFIG_MODEM_NO_NAV` |  |
| `modem_no_tftp` | K | `hakios.mpss.c` | `CONFIG_MODEM_NO_TFTP` |  |
| `modem_online` | K | `hakios.mpss.c` | `CONFIG_MODEM_ONLINE` |  |
| `modem_pause` | K | `hakios.mpss.c` | `CONFIG_MODEM_PAUSE` |  |
| `modem_return` | K | `hakios.mpss.c` | `CONFIG_MODEM_RETURN` |  |
| `modem_rmtfs_delay` | K | `hakios.mpss.c` | `CONFIG_MODEM_RMTFS_DELAY` |  |
| `modem_rmtfs_rw_fake` | K | `hakios.mpss.c` | `CONFIG_MODEM_RMTFS_RW_FAKE` |  |
| `modem_rmtfs_rw_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_RMTFS_RW_OFF` |  |
| `modem_share_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_SHARE_OFF` |  |
| `modem_share_test` | K | `hakios.mpss.c` | `CONFIG_MODEM_SHARE_TEST` |  |
| `modem_sim_probe_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_SIM_PROBE_OFF` |  |
| `modem_sim_switch_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_SIM_SWITCH_OFF` |  |
| `modem_step` | K | `hakios.mpss.c` | `CONFIG_MODEM_STEP` |  |
| `modem_wait` | K | `hakios.mpss.c` | `CONFIG_MODEM_WAIT` |  |
| `modem_wda_off` | K | `hakios.mpss.c` | `CONFIG_MODEM_WDA_OFF` |  |
| `soc_cmd_db` | K | `hakios.mpss.c` | `CONFIG_SOC_CMD_DB` |  |
| `soc_gsi_base` | K | `hakios.ipa.c` | `CONFIG_SOC_GSI_BASE` |  |
| `soc_imem` | K | `hakios.mpss.c` | `CONFIG_SOC_IMEM` |  |
| `soc_ipa_base` | K | `hakios.ipa.c` | `CONFIG_SOC_IPA_BASE` |  |
| `soc_ipa_fw` | K | `hakios.mpss.c` | `CONFIG_SOC_IPA_FW` |  |
| `soc_ipa_stream` | K | `hakios.mpss.c` | `CONFIG_SOC_IPA_STREAM` |  |
| `soc_ipa_stream_uc` | K | `hakios.mpss.c` | `CONFIG_SOC_IPA_STREAM_UC` |  |
| `soc_mpss_mem` | K | `hakios.mpss.c` | `CONFIG_SOC_MPSS_MEM` |  |
| `soc_pas_ipa` | K | `hakios.mpss.c` | `CONFIG_SOC_PAS_IPA` |  |
| `soc_pas_mpss` | K | `hakios.mpss.c` | `CONFIG_SOC_PAS_MPSS` |  |
| `soc_smem` | K | `hakios.mpss.c`, `hakios.socinfo.c` | `CONFIG_SOC_SMEM` |  |

## Audio and battery (60)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `adsp` | K | `hakios.adsp.c` | `CONFIG_ADSP` |  |
| `adsp_again` | K | `hakios.adsp.c` | `CONFIG_ADSP_AGAIN` |  |
| `adsp_apr_wait` | K | `hakios.adsp.c` | `CONFIG_ADSP_APR_WAIT` |  |
| `adsp_keep` | K | `hakios.adsp.c` | `CONFIG_ADSP_KEEP` |  |
| `adsp_listen` | K | `hakios.adsp.c` | `CONFIG_ADSP_LISTEN` |  |
| `adsp_mdt_strict` | K | `hakios.adsp.c` | `CONFIG_ADSP_MDT_STRICT` |  |
| `adsp_new` | K | `hakios.adsp.c` | `CONFIG_ADSP_NEW` |  |
| `adsp_pause` | K | `hakios.adsp.c` | `CONFIG_ADSP_PAUSE` |  |
| `adsp_queue_repair` | K | `hakios.adsp.c` | `CONFIG_ADSP_QUEUE_REPAIR` |  |
| `adsp_return` | K | `hakios.adsp.c` | `CONFIG_ADSP_RETURN` |  |
| `adsp_step` | K | `hakios.adsp.c` | `CONFIG_ADSP_STEP` |  |
| `adsp_wait` | K | `hakios.adsp.c` | `CONFIG_ADSP_WAIT` |  |
| `amp_hold_ms` | K | `hakios.sound.c` | `CONFIG_AMP_HOLD_MS` |  |
| `amp_lead_ms` | K | `hakios.sound.c` | `CONFIG_AMP_LEAD_MS` |  |
| `amp_look_ms` | K | `hakios.sound.c` | `CONFIG_AMP_LOOK_MS` |  |
| `battery` | KL | `hakios.adsp.c`, `hakios.battery.c`, `hakios.munch_battery.c`, `loader.c` | `CONFIG_BATTERY` |  |
| `battery_shared_pa` | K | `hakios.battery.c` |  | the loader (the address of its charger page) |
| `battery_stop` | K | `hakios.battguard.c`, `hakios.munch_battery.c` | `CONFIG_BATTERY_STOP` |  |
| `battery_stop_poll` | K | `hakios.battguard.c` | `CONFIG_BATTERY_STOP_POLL` |  |
| `battery_time` | K | `hakios.battery.cpp` | `CONFIG_BATTERY_TIME` |  |
| `battmgr` | K | `hakios.adsp.c` | `CONFIG_BATTMGR` |  |
| `glink_follow` | K | `hakios.adsp.c` | `CONFIG_GLINK_FOLLOW` |  |
| `glink_idle` | K | `hakios.adsp.c`, `hakios.cdsp.c`, `hakios.munch_slpi.c` | `CONFIG_GLINK_IDLE` |  |
| `mic` | K | `hakios.mic.c` | `CONFIG_MIC` |  |
| `mic_adc` | K | `hakios.mic.c` | `CONFIG_MIC_ADC` |  |
| `mic_dec` | K | `hakios.mic.c` | `CONFIG_MIC_DEC` |  |
| `mic_idle` | K | `hakios.mic.c` | `CONFIG_MIC_IDLE` |  |
| `mic_input` | K | `hakios.mic.c` | `CONFIG_MIC_INPUT` |  |
| `mic_lane` | K | `hakios.mic.c` | `CONFIG_MIC_LANE` |  |
| `mic_main` | K | `hakios.mic.c` | `CONFIG_MIC_MAIN` |  |
| `mic_mport` | K | `hakios.mic.c` | `CONFIG_MIC_MPORT` |  |
| `mic_off1` | K | `hakios.mic.c` | `CONFIG_MIC_OFF1` |  |
| `mic_reset_func` | K | `hakios.mic.c` | `CONFIG_MIC_RESET_FUNC` |  |
| `mic_secs` | K | `hakios.mic.c` | `CONFIG_MIC_SECS` |  |
| `mic_si` | K | `hakios.mic.c` | `CONFIG_MIC_SI` |  |
| `mic_tap` | K | `hakios.mic.c` | `CONFIG_MIC_TAP` |  |
| `mic_test` | K | `hakios.mic.c` | `CONFIG_MIC_TEST` |  |
| `munch_mic_dual` | K | `hakios.mic.c` | `CONFIG_MUNCH_MIC_DUAL` |  |
| `munch_modem_voice` | KU | `hakios.adsp.c`, `hakios.munch_x55.c`, `hakios.sound.c`, `hk_telephony.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_MODEM_VOICE` |  |
| `munch_modem_voice_audio` | K | `hakios.adsp.c`, `hakios.munch_x55.c`, `hakios.sound.c` | `CONFIG_MUNCH_MODEM_VOICE_AUDIO` |  |
| `rec_sound` | K | `hakios.audio.c` | `CONFIG_REC_SOUND` |  |
| `rec_sound_fed` | K | `hakios.audio.c` | `CONFIG_REC_SOUND_FED` |  |
| `rec_sound_mic` | K | `hakios.audio.c` | `CONFIG_REC_SOUND_MIC` |  |
| `root_apfs` | KLU | `hakios.adsp.c`, `hakios.munch_x55.c`, `hakios.otg.c`, `hakios.sound.c`, `init.c`, `inject_ui.c`, `loader.c`, `usbmount.c` | `CONFIG_ROOT_APFS` |  |
| `sound` | K | `hakios.munch_amp.c`, `hakios.sound.c` | `CONFIG_SOUND` |  |
| `sound_below` | K | `hakios.sound.c` | `CONFIG_SOUND_BELOW` |  |
| `sound_bits` | K | `hakios.sound.c` | `CONFIG_SOUND_BITS` |  |
| `sound_feed_wait` | K | `hakios.sound.c` | `CONFIG_SOUND_FEED_WAIT` |  |
| `sound_gain` | K | `hakios.sound.c` | `CONFIG_SOUND_GAIN` |  |
| `sound_guard_as` | K | `hakios.sound.c` | `CONFIG_SOUND_GUARD_AS` |  |
| `sound_idle` | K | `hakios.sound.c` | `CONFIG_SOUND_IDLE` |  |
| `sound_pause` | K | `hakios.sound.c` | `CONFIG_SOUND_PAUSE` |  |
| `sound_rate` | K | `hakios.sound.c` | `CONFIG_SOUND_RATE` |  |
| `sound_reclaim` | K | `hakios.sound.c` | `CONFIG_SOUND_RECLAIM` |  |
| `sound_secs` | K | `hakios.sound.c` | `CONFIG_SOUND_SECS` |  |
| `sound_step_pause_ms` | K | `hakios.sound.c` | `CONFIG_SOUND_STEP_PAUSE_MS` |  |
| `speaker_probe` | K | `hakios.munch_speaker.c`, `hakios.speaker.c` | `CONFIG_SPEAKER_PROBE` |  |
| `virtio_sound` | K | `hakios.virtio_sound.c` | `CONFIG_VIRTIO_SOUND` |  |
| `voice_audio` | K | `hakios.munch_x55.c`, `hakios.sound.c` | `CONFIG_VOICE_AUDIO` |  |
| `voice_mic` | K | `hakios.sound.c` | `CONFIG_VOICE_MIC` |  |

## Cameras (14)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `cam` | KL | `hakios.camera.c`, `loader.c` | `CONFIG_CAM` |  |
| `cam_after` | K | `hakios.camera.c` | `CONFIG_CAM_AFTER` |  |
| `cam_fake` | K | `hakios.camera.c` | `CONFIG_CAM_FAKE` |  |
| `cam_fake_fps` | K | `hakios.camera.c` | `CONFIG_CAM_FAKE_FPS` |  |
| `cam_frames` | K | `hakios.camera.c` | `CONFIG_CAM_FRAMES` |  |
| `cam_gain` | K | `hakios.camera.c` | `CONFIG_CAM_GAIN` |  |
| `cam_imx582` | K | `hakios.camera.c` | `CONFIG_CAM_IMX582` |  |
| `cam_keep_mb` | K | `hakios.camera.c` | `CONFIG_CAM_KEEP_MB` |  |
| `cam_mode` | K | `hakios.camera.c` | `CONFIG_CAM_MODE` |  |
| `cam_pattern` | K | `hakios.camera.c` | `CONFIG_CAM_PATTERN` |  |
| `cam_sensor` | K | `hakios.camera.c` | `CONFIG_CAM_SENSOR` |  |
| `cam_settle` | K | `hakios.camera.c` | `CONFIG_CAM_SETTLE` |  |
| `cam_shutter` | K | `hakios.camera.c` | `CONFIG_CAM_SHUTTER` |  |
| `cam_vblank` | K | `hakios.camera.c` | `CONFIG_CAM_VBLANK` |  |

## Compute DSP (25)

<!-- Ported from xiongnemo/hakios-alioth 3b48dc23 (docs/alioth/boot-args.md), MIT. -->
The six checks cover TrustZone boot, SMP2P/GLINK and FastRPC, unsigned process creation, skel open and timed INFO calls, 128-byte HVX and VTCM, and mapped-buffer add and preview. The driver records each step with `cdsp:`, releases the process and shuts down the DSP.

Use the phone’s matching `cdsp.mdt`, `cdsp.bNN` and `fastrpc_shell_unsigned_3` in the local `fw-cdsp/` cache. Image assembly stages them in `/fw/cdsp` with the project’s `libhakios_hvx_skel.so`. Set `CDSP=1` to include them in the small RAM image too. For `cdsp_uri=calc`, supply `libcalculator_skel.so` in that cache.

On the upstream K40, the first three checks passed on December 10 (ready after 47 ms, CX corner 384, SMMU match register 8 and six INIT_CREATE inputs). With 4 KiB placement both skels failed to open. On December 13 size-aligned mappings let the HVX skel open and all 14 steps pass, including a 1 MiB add matching the CPU. These measurements are from the K40. Hardware verification on munch is pending.

`cdsp_msgd` uses a 64 KiB ring polled every 20 ms. The driver prints at most 25 messages per second and 600 per run, up to 240 characters each.

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `board_pil_cdsp` | K | `hakios.cdsp.c` | `CONFIG_BOARD_PIL_CDSP` |  |
| `board_pil_cdsp_size` | K | `hakios.cdsp.c` | `CONFIG_BOARD_PIL_CDSP_SIZE` |  |
| `cdsp` | K | `hakios.cdsp.c`, `hakios.input.c` | `CONFIG_CDSP` |  |
| `cdsp_again` | K | `hakios.cdsp.c` | `CONFIG_CDSP_AGAIN` |  |
| `cdsp_cached` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CACHED` |  |
| `cdsp_call_ms` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CALL_MS` |  |
| `cdsp_calls` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CALLS` |  |
| `cdsp_cb_mask` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CB_MASK` |  |
| `cdsp_cb_sid` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CB_SID` |  |
| `cdsp_create_in` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CREATE_IN` |  |
| `cdsp_cx` | K | `hakios.cdsp.c` | `CONFIG_CDSP_CX` |  |
| `cdsp_delay` | K | `hakios.cdsp.c` | `CONFIG_CDSP_DELAY` |  |
| `cdsp_fd100` | K | `hakios.cdsp.c` | `CONFIG_CDSP_FD100` |  |
| `cdsp_initmem_mb` | K | `hakios.cdsp.c` | `CONFIG_CDSP_INITMEM_MB` |  |
| `cdsp_ipcc` | K | `hakios.cdsp.c` | `CONFIG_CDSP_IPCC` |  |
| `cdsp_listen` | K | `hakios.cdsp.c` | `CONFIG_CDSP_LISTEN` |  |
| `cdsp_map_align` | K | `hakios.cdsp.c` | `CONFIG_CDSP_MAP_ALIGN` |  |
| `cdsp_msgd` | K | `hakios.cdsp.c` | `CONFIG_CDSP_MSGD` |  |
| `cdsp_pause` | K | `hakios.cdsp.c` | `CONFIG_CDSP_PAUSE` |  |
| `cdsp_quiet` | K | `hakios.cdsp.c` | `CONFIG_CDSP_QUIET` |  |
| `cdsp_stage` | K | `hakios.cdsp.c` | `CONFIG_CDSP_STAGE` |  |
| `cdsp_uri` | K | `hakios.cdsp.c` | `CONFIG_CDSP_URI` |  |
| `cdsp_vadsp32` | K | `hakios.cdsp.c` | `CONFIG_CDSP_VADSP32` |  |
| `cdsp_vapps` | K | `hakios.cdsp.c` | `CONFIG_CDSP_VAPPS` |  |
| `cdsp_wait` | K | `hakios.cdsp.c` | `CONFIG_CDSP_WAIT` |  |

## Touch and buttons (33)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `buttons` | K | `hakios.buttons.c` | `CONFIG_BUTTONS` |  |
| `buttons_steps` | K | `hakios.buttons.c` | `CONFIG_BUTTONS_STEPS` |  |
| `keys_dark_ms` | K | `hakios.buttons.c` | `CONFIG_KEYS_DARK_MS` |  |
| `keys_let_go` | K | `hakios.buttons.c` | `CONFIG_KEYS_LET_GO` |  |
| `loader_leave` | K | `hakios.input.c` | `CONFIG_LOADER_LEAVE` |  |
| `press_power` | K | `hakios.buttons.c` | `CONFIG_PRESS_POWER` |  |
| `press_power_ms` | K | `hakios.buttons.c` | `CONFIG_PRESS_POWER_MS` |  |
| `press_power_n` | K | `hakios.buttons.c` | `CONFIG_PRESS_POWER_N` |  |
| `screen_capture` | KL | `hakios.input.c`, `hakios.munch_flip.c`, `loader.c` | `CONFIG_SCREEN_CAPTURE` |  |
| `syssleep` | K | `(patch)`, `GenericARMPE.cpp`, `hakios.buttons.c`, `hakios.cpufreq.c` | `CONFIG_SYSSLEEP` |  |
| `touch_confirm` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_CONFIRM` |  |
| `touch_crc0` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_CRC0` |  |
| `touch_dark` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_DARK` |  |
| `touch_dark_stop` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_DARK_STOP` |  |
| `touch_dummy` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_DUMMY` |  |
| `touch_edge` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_EDGE` |  |
| `touch_exit` | K | `hakios.input.c` | `CONFIG_TOUCH_EXIT` |  |
| `touch_flip` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_FLIP` |  |
| `touch_ghost` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_GHOST` |  |
| `touch_guard` | K | `hakios.input.c` | `CONFIG_TOUCH_GUARD` |  |
| `touch_lift` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_LIFT` |  |
| `touch_lift_ms` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_LIFT_MS` |  |
| `touch_min_area` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_MIN_AREA` |  |
| `touch_poll_us` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_POLL_US` |  |
| `touch_rate` | K | `hakios.goodix.c` | `CONFIG_TOUCH_RATE` |  |
| `touch_read_ctrl` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_READ_CTRL` |  |
| `touch_skip_zero` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_SKIP_ZERO` |  |
| `touch_spi_hz` | K | `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCH_SPI_HZ` |  |
| `touch_stat` | K | `hakios.munch_touch.c` | `CONFIG_TOUCH_STAT` |  |
| `touch_sync_lead` | K | `hakios.input.c` | `CONFIG_TOUCH_SYNC_LEAD` |  |
| `touch_wake` | KU | `hakios.input.c`, `inject.c` | `CONFIG_TOUCH_WAKE` |  |
| `touchscreen` | K | `hakios.buttons.c`, `hakios.goodix.c`, `hakios.munch_touch.c` | `CONFIG_TOUCHSCREEN` |  |
| `virtio_input` | K | `hakios.virtio_input.c` | `CONFIG_VIRTIO_INPUT` |  |

## NFC and sensors (17)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `corenfc` | U | `corenfc_server.m` | `CONFIG_CORENFC` |  |
| `corenfc_ndef` | U | `corenfc_server.m` | `CONFIG_CORENFC_NDEF` |  |
| `nfc` | KU | `corenfc_server.m`, `hakios.munch_nfc.c` | `CONFIG_NFC` |  |
| `nfc_poll_v` | K | `hakios.munch_nfc.c` | `CONFIG_NFC_POLL_V` |  |
| `orient_heartbeat` | K | `hakios.munch_slpi.c` | `CONFIG_ORIENT_HEARTBEAT` |  |
| `prox` | KU | `hakios.munch_slpi.c`, `inject.c` | `CONFIG_PROX` |  |
| `slpi` | KU | `hakios.munch_slpi.c`, `inject.c` | `CONFIG_SLPI` |  |
| `slpi_again` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_AGAIN` |  |
| `slpi_als_hz` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_ALS_HZ` |  |
| `slpi_keep` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_KEEP` |  |
| `slpi_listen` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_LISTEN` |  |
| `slpi_new` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_NEW` |  |
| `slpi_pause` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_PAUSE` |  |
| `slpi_return` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_RETURN` |  |
| `slpi_rpc_wait` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_RPC_WAIT` |  |
| `slpi_step` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_STEP` |  |
| `slpi_wait` | K | `hakios.munch_slpi.c` | `CONFIG_SLPI_WAIT` |  |

## Storage and APFS (44)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `apfs_cheap` | K | `apfs_vfsops.c` | `CONFIG_APFS_CHEAP` |  |
| `apfs_check` | K | `hakios.apfs_check.c` | `CONFIG_APFS_CHECK` |  |
| `apfs_chunk` | K | `hakios.apfs_check.c` | `CONFIG_APFS_CHUNK` |  |
| `apfs_contents` | K | `hakios.apfs_check.c` | `CONFIG_APFS_CONTENTS` |  |
| `apfs_depth` | K | `hakios.apfs_check.c` | `CONFIG_APFS_DEPTH` |  |
| `apfs_dev` | K | `hakios.apfs_check.c` | `CONFIG_APFS_DEV` |  |
| `apfs_hash` | K | `hakios.apfs_check.c` | `CONFIG_APFS_HASH` |  |
| `apfs_max` | K | `hakios.apfs_check.c` | `CONFIG_APFS_MAX` |  |
| `apfs_meta_cluster` | K | `apfs_vfsops.c` | `CONFIG_APFS_META_CLUSTER` |  |
| `apfs_mnt` | K | `hakios.apfs_check.c` | `CONFIG_APFS_MNT` |  |
| `apfs_par` | K | `apfs_vfsops.c` | `CONFIG_APFS_PAR` |  |
| `apfs_root_c` | K | `apfs_vfsops.c` | `CONFIG_APFS_ROOT_C` |  |
| `apfs_root_v` | K | `apfs_vfsops.c` | `CONFIG_APFS_ROOT_V` |  |
| `apfs_round` | K | `apfs_vfsops.c` | `CONFIG_APFS_ROUND` |  |
| `apfs_skip` | K | `hakios.apfs_check.c` | `CONFIG_APFS_SKIP` |  |
| `apfs_sparse` | K | `hakios.sparse.c` | `CONFIG_APFS_SPARSE` |  |
| `apfs_store_len` | K | `hakios.apfs_check.c` | `CONFIG_APFS_STORE_LEN` |  |
| `apfs_store_note` | K | `hakios.apfs_check.c` | `CONFIG_APFS_STORE_NOTE` |  |
| `apfs_store_seed` | K | `hakios.apfs_check.c` | `CONFIG_APFS_STORE_SEED` |  |
| `apfs_subtree` | K | `hakios.apfs_check.c` | `CONFIG_APFS_SUBTREE` |  |
| `apfs_threads` | K | `hakios.apfs_check.c` | `CONFIG_APFS_THREADS` |  |
| `apfs_ubc_read` | K | `apfs_vfsops.c` | `CONFIG_APFS_UBC_READ` |  |
| `apfs_volume` | K | `hakios.apfs_check.c` | `CONFIG_APFS_VOLUME` |  |
| `apfs_volume_at` | K | `hakios.apfs_check.c` | `CONFIG_APFS_VOLUME_AT` |  |
| `apfs_walkers` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WALKERS` |  |
| `apfs_write_at` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_AT` |  |
| `apfs_write_byte` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_BYTE` |  |
| `apfs_write_len` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_LEN` |  |
| `apfs_write_path` | K | `hakios.apfs_check.c` | `CONFIG_APFS_WRITE_PATH` |  |
| `dsu_data` | KLU | `(patch)`, `hakios.ufs.c`, `init.c`, `ipainstall.m`, `loader.c` | `CONFIG_DSU_DATA` |  |
| `ufs_bench` | K | `hakios.ufs.c` | `CONFIG_UFS_BENCH` |  |
| `ufs_check` | K | `hakios.ufs.c` | `CONFIG_UFS_CHECK` |  |
| `ufs_native` | KLU | `hakios.ufs.c`, `init.c`, `loader.c` | `CONFIG_UFS_NATIVE` |  |
| `ufs_native_bench` | K | `hakios.ufs.c` | `CONFIG_UFS_NATIVE_BENCH` |  |
| `ufs_native_buffer` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_BUFFER` |  |
| `ufs_native_check` | K | `hakios.ufs.c` | `CONFIG_UFS_NATIVE_CHECK` |  |
| `ufs_native_hang` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_HANG` |  |
| `ufs_native_leave` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_LEAVE` |  |
| `ufs_native_slots` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_SLOTS` |  |
| `ufs_native_spin` | K | `hakios.ufshc.c` | `CONFIG_UFS_NATIVE_SPIN` |  |
| `ufs_shared_pa` | K | `hakios.ufs.c` |  | the loader (the address of its block-service page) |
| `ufs_write` | KLU | `hakios.otg.c`, `hakios.ufs.c`, `init.c`, `loader.c` | `CONFIG_UFS_WRITE` |  |
| `var_save_ms` | K | `hakios.ufs.c` | `CONFIG_VAR_SAVE_MS` |  |
| `virtio_blk` | K | `hakios.virtio_blk.c` | `CONFIG_VIRTIO_BLK` |  |

## USB (25)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `hw` | KU | `hakios.otg.c`, `hakios.usb.c`, `init.c`, `inject.c`, `inject_prefs.c`, `inject_sb.c`, `inject_search.m` | `CONFIG_HW` |  |
| `munch_charge_pd` | K | `hakios.munch_battery.c`, `hakios.usbhost.c` | `CONFIG_MUNCH_CHARGE_PD` |  |
| `ntfs_write` | KU | `hakios.fs.c`, `usbmount.c` | `CONFIG_NTFS_WRITE` |  |
| `otg` | KL | `hakios.otg.c`, `hakios.usb.c`, `loader.c` | `CONFIG_OTG` |  |
| `otg_debug` | K | `hakios.usbhost.c` | `CONFIG_OTG_DEBUG` |  |
| `otg_fast_ms` | K | `hakios.otg.c` | `CONFIG_OTG_FAST_MS` |  |
| `otg_ma` | K | `hakios.otg.c` | `CONFIG_OTG_MA` |  |
| `otg_poll_us` | K | `hakios.usbhost.c` | `CONFIG_OTG_POLL_US` |  |
| `otg_pool_pa` | KL | `hakios.usbhost.c`, `loader.c` | `CONFIG_OTG_POOL_PA` |  |
| `otg_step_ms` | K | `hakios.usbhost.c` | `CONFIG_OTG_STEP_MS` |  |
| `otg_verbose` | K | `hakios.otg.c` | `CONFIG_OTG_VERBOSE` |  |
| `otg_xhci` | K | `hakios.otg.c` | `CONFIG_OTG_XHCI` |  |
| `usb` | KL | `(patch)`, `hakios.otg.c`, `hakios.usb.c`, `loader.c` | `CONFIG_USB` |  |
| `usb_gadget` | KL | `hakios.usb.c`, `loader.c` | `CONFIG_USB_GADGET` |  |
| `usb_host` | KL | `hakios.otg.c`, `loader.c` | `CONFIG_USB_HOST` |  |
| `usb_hsphy` | K | `hakios.usbhost.c` | `CONFIG_USB_HSPHY` |  |
| `usb_idle_ms` | K | `hakios.usb.c` | `CONFIG_USB_IDLE_MS` |  |
| `usb_live` | KU | `hakios.usbmsc.c`, `inject_uvfs.m`, `usbmount.c` | `CONFIG_USB_LIVE` |  |
| `usb_name` | K | `hakios.usb.c` | `CONFIG_USB_NAME` |  |
| `usb_pd` | K | `hakios.otg.c` | `CONFIG_USB_PD` |  |
| `usbfree` | K | `hakios.usb.c` |  | the munch loader (UEFI USB stopped for this run) |
| `usbmsc` | KLU | `hakios.fs.c`, `hakios.usbmsc.c`, `loader.c`, `usbmount.c` | `CONFIG_USBMSC` |  |
| `usbmsc_quiet` | K | `hakios.usbmsc.c` | `CONFIG_USBMSC_QUIET` |  |
| `usbmsc_write` | K | `hakios.usbmsc.c` | `CONFIG_USBMSC_WRITE` |  |
| `var_hfs` | KLU | `hakios.munch_x55.c`, `hakios.otg.c`, `init.c`, `inject_ui.c`, `loader.c`, `usbmount.c` | `CONFIG_VAR_HFS` |  |

## Network (4)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `net_idle` | K | `hakios.net.c` | `CONFIG_NET_IDLE` |  |
| `net_names` | K | `hakios.net.c` | `CONFIG_NET_NAMES` |  |
| `net_trace` | K | `hakios.net.c` | `CONFIG_NET_TRACE` |  |
| `virtio_net` | K | `hakios.virtio_net.c` | `CONFIG_VIRTIO_NET` |  |

## Haptics and torch (13)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `haptic` | K | `hakios.haptic.c` | `CONFIG_HAPTIC` |  |
| `haptic_bst_ignore` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_BST_IGNORE` |  |
| `haptic_effect` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_EFFECT` |  |
| `haptic_i2c_fix` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_I2C_FIX` |  |
| `haptic_idle` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_IDLE` |  |
| `haptic_recover` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_RECOVER` |  |
| `haptic_tap_floor` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_TAP_FLOOR` |  |
| `haptic_tap_wave` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_TAP_WAVE` |  |
| `haptic_trim` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_TRIM` |  |
| `haptic_warm` | K | `hakios.haptic.c` | `CONFIG_HAPTIC_WARM` |  |
| `torch` | KL | `hakios.torch.c`, `loader.c` | `CONFIG_TORCH` |  |
| `torch_max_s` | K | `hakios.munch_torch.c`, `hakios.torch.c` | `CONFIG_TORCH_MAX_S` |  |
| `torch_secs` | K | `hakios.munch_torch.c`, `hakios.torch.c` | `CONFIG_TORCH_SECS` |  |

## Chip, thermal and PMIC (13)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `cpufreq` | K | `hakios.cpufreq.c`, `hakios.thermal.c` | `CONFIG_CPUFREQ` |  |
| `pmic` | K | `hakios.pmic.c` | `CONFIG_PMIC` |  |
| `pmic_list` | K | `hakios.pmic.c` | `CONFIG_PMIC_LIST` |  |
| `soc_smem_size` | K | `hakios.socinfo.c` | `CONFIG_SOC_SMEM_SIZE` |  |
| `socinfo` | K | `hakios.socinfo.c` | `CONFIG_SOCINFO` |  |
| `thermal` | K | `hakios.thermal.c` | `CONFIG_THERMAL` |  |
| `thermal_battery_stop` | K | `hakios.thermal.c` | `CONFIG_THERMAL_BATTERY_STOP` |  |
| `thermal_hold` | K | `hakios.thermal.c` | `CONFIG_THERMAL_HOLD` |  |
| `thermal_log` | K | `hakios.thermal.c` | `CONFIG_THERMAL_LOG` |  |
| `thermal_poll` | K | `hakios.thermal.c` | `CONFIG_THERMAL_POLL` |  |
| `thermal_rise_stop` | K | `hakios.thermal.c` | `CONFIG_THERMAL_RISE_STOP` |  |
| `thermal_slow` | K | `hakios.thermal.c` | `CONFIG_THERMAL_SLOW` |  |
| `thermal_stop` | K | `hakios.thermal.c` | `CONFIG_THERMAL_STOP` |  |

## CPU, memory and boot (48)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `applog` | K | `(patch)` | `CONFIG_APPLOG` |  |
| `applog_name` | K | `(patch)` | `CONFIG_APPLOG_NAME` |  |
| `bootcpu` | KL | `loader.c`, `loader_return.c` | `CONFIG_BOOTCPU` |  |
| `clock_floor` | K | `GenericARMPE.cpp` | `CONFIG_CLOCK_FLOOR` |  |
| `cpu0_ram` | KL | `loader.c`, `loader_return.c` | `CONFIG_CPU0_RAM` |  |
| `cpufreq_hwtop` | K | `hakios.cpufreq.c` | `CONFIG_CPUFREQ_HWTOP` |  |
| `cpufreq_prime_mhz` | K | `hakios.cpufreq.c` | `CONFIG_CPUFREQ_PRIME_MHZ` |  |
| `cpugov` | K | `hakios.cpufreq.c` | `CONFIG_CPUGOV` |  |
| `cpuload` | K | `hakios.cpufreq.c` | `CONFIG_CPULOAD` |  |
| `ddr` | K | `hakios.cpufreq.c` | `CONFIG_DDR` |  |
| `ddr_cpu_pct` | K | `hakios.cpufreq.c` | `CONFIG_DDR_CPU_PCT` |  |
| `ddr_demand` | K | `hakios.cpufreq.c` | `CONFIG_DDR_DEMAND` |  |
| `ddr_hold_ms` | K | `hakios.cpufreq.c` | `CONFIG_DDR_HOLD_MS` |  |
| `ddr_low` | K | `hakios.cpufreq.c` | `CONFIG_DDR_LOW` |  |
| `ddr_off` | K | `hakios.cpufreq.c` | `CONFIG_DDR_OFF` |  |
| `ddr_rest` | K | `hakios.cpufreq.c` | `CONFIG_DDR_REST` |  |
| `ddr_sleep_tcs` | K | `hakios.cpufreq.c` | `CONFIG_DDR_SLEEP_TCS` |  |
| `epoch` | K | `GenericARMPE.cpp` |  | xl (the host's clock) |
| `exec_env` | K | `(patch)` | `CONFIG_EXEC_ENV` |  |
| `gov_idle` | K | `hakios.cpufreq.c` | `CONFIG_GOV_IDLE` |  |
| `gov_idle_pct` | K | `hakios.cpufreq.c` | `CONFIG_GOV_IDLE_PCT` |  |
| `gov_why` | K | `hakios.cpufreq.c` | `CONFIG_GOV_WHY` |  |
| `halt_to_loader` | K | `loader_return.c` | `CONFIG_HALT_TO_LOADER` |  |
| `hfs_fpfs` | K | `(patch)`, `ramfs.c` | `CONFIG_HFS_FPFS` |  |
| `hv_wdt_pet` | K | `loader_return.c` |  | the loader, when it has armed the watchdog (the runner also passes it) |
| `iokit_miss` | K | `(patch)` | `CONFIG_IOKIT_MISS` |  |
| `loader_quiesce_irqoff` | K | `loader_return.c` | `CONFIG_LOADER_QUIESCE_IRQOFF` |  |
| `loader_return_after` | KL | `loader.c`, `loader_return.c` |  | xl (XL_SECS) |
| `loader_return_wall` | K | `loader_return.c` | `CONFIG_LOADER_RETURN_WALL` |  |
| `machine_name` | K | `GenericARMPE.cpp` | `CONFIG_MACHINE_NAME` |  |
| `membench` | K | `hakios.cpufreq.c` | `CONFIG_MEMBENCH` |  |
| `munch_modem` | KU | `GenericARMPE.cpp`, `hakios.munch_modem.c`, `hakios.munch_x55.c`, `hk_telephony.m`, `init.c`, `inject_sb.c`, `inject_sms.m`, `munch_cell_settings.m`, `munch_voice_phone.m`, `net_test.m` | `CONFIG_MUNCH_MODEM` |  |
| `psci_probe` | K | `loader_return.c` | `CONFIG_PSCI_PROBE` |  |
| `rd` | KL | `(patch)`, `loader.c` | `CONFIG_RD` |  |
| `regtrace` | K | `(patch)` | `CONFIG_REGTRACE` |  |
| `return_cpu` | K | `loader_return.c` | `CONFIG_RETURN_CPU` |  |
| `return_panic` | K | `loader_return.c` | `CONFIG_RETURN_PANIC` |  |
| `screen_off_mhz` | K | `hakios.cpufreq.c` | `CONFIG_SCREEN_OFF_MHZ` |  |
| `sleep_clock` | K | `hakios.cpufreq.c` | `CONFIG_SLEEP_CLOCK` |  |
| `small_cores` | K | `(patch)` | `CONFIG_SMALL_CORES` |  |
| `small_cores_after` | K | `GenericARMPE.cpp` | `CONFIG_SMALL_CORES_AFTER` |  |
| `systrace` | K | `(patch)`, `user_exception_trace.c` | `CONFIG_SYSTRACE` |  |
| `systrace_name` | K | `(patch)` | `CONFIG_SYSTRACE_NAME` |  |
| `tcp_log` | K | `loader_return.c` | `CONFIG_TCP_LOG` |  |
| `test_hang` | K | `loader_return.c` | `CONFIG_TEST_HANG` |  |
| `usb_syslog` | K | `(patch)` | `CONFIG_USB_SYSLOG` |  |
| `xpcproxy_idversion` | K | `(patch)` | `CONFIG_XPCPROXY_IDVERSION` |  |
| `xpcproxy_strict` | K | `(patch)` | `CONFIG_XPCPROXY_STRICT` |  |

## Debugging (6)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `ustacks` | K | `user_exception_trace.c` | `CONFIG_USTACKS` |  |
| `ustacks_at` | K | `user_exception_trace.c` | `CONFIG_USTACKS_AT` |  |
| `ustacks_count` | K | `user_exception_trace.c` | `CONFIG_USTACKS_COUNT` |  |
| `ustacks_ms` | K | `user_exception_trace.c` | `CONFIG_USTACKS_MS` |  |
| `ustacks_threads` | K | `user_exception_trace.c` | `CONFIG_USTACKS_THREADS` |  |
| `ustacks_tname` | K | `user_exception_trace.c` | `CONFIG_USTACKS_TNAME` |  |

## Loader (17)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `baseband` | KLU | `hakios.munch_x55.c`, `init.c`, `loader.c` | `CONFIG_BASEBAND` |  |
| `blk_wfe` | L | `loader.c` | `CONFIG_BLK_WFE` |  |
| `cpumask` | L | `loader.c` | `CONFIG_CPUMASK` |  |
| `cpus` | L | `loader.c` | `CONFIG_CPUS` |  |
| `dsu_boot` | L | `loader.c` | `CONFIG_DSU_BOOT` |  |
| `dsu_newfs` | L | `loader.c` | `CONFIG_DSU_NEWFS` |  |
| `dt_buttons` | LU | `inject_prefs.c`, `loader.c` | `CONFIG_DT_BUTTONS` |  |
| `dt_serial` | L | `loader.c` | `CONFIG_DT_SERIAL` |  |
| `gamut` | L | `loader.c` | `CONFIG_GAMUT` |  |
| `munch_bb_dt` | L | `loader.c` | `CONFIG_MUNCH_BB_DT` |  |
| `munch_cell` | LU | `gnss_bootargs.h`, `loader.c` | `CONFIG_MUNCH_CELL` |  |
| `munch_modem_impl` | KLU | `hakios.munch_modem.c`, `loader.c`, `munch_commcenter_sms.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_MODEM_IMPL` |  |
| `munch_torch` | KL | `hakios.munch_torch.c`, `loader.c` | `CONFIG_MUNCH_TORCH` |  |
| `serial` | L | `loader.c` | `CONFIG_SERIAL` |  |
| `ufs` | LU | `init.c`, `loader.c` | `CONFIG_UFS` |  |
| `ufs_probe` | LU | `init.c`, `loader.c` | `CONFIG_UFS_PROBE` |  |
| `var_hfs_new` | LU | `init.c`, `loader.c` | `CONFIG_VAR_HFS_NEW` |  |

## User space (357)

| Argument | Layer | Read by | Configuration | Set by |
|---|---|---|---|---|
| `af_fast` | U | `camera_device.c` | `CONFIG_AF_FAST` |  |
| `af_notify` | U | `camera_device.c` | `CONFIG_AF_NOTIFY` |  |
| `af_probe` | U | `camera_device.c` | `CONFIG_AF_PROBE` |  |
| `af_status` | U | `camera_device.c` | `CONFIG_AF_STATUS` |  |
| `airplane` | U | `init.c` | `CONFIG_AIRPLANE` |  |
| `anim_max` | U | `inject_sb.c` | `CONFIG_ANIM_MAX` |  |
| `app_hang_trace` | U | `munch_locationd.m` | `CONFIG_APP_HANG_TRACE` |  |
| `app_images` | U | `inject_ui.c` | `CONFIG_APP_IMAGES` |  |
| `appci` | U | `inject_appgl.c` | `CONFIG_APPCI` |  |
| `appgl` | U | `inject_appgl.c` | `CONFIG_APPGL` |  |
| `appgl_bundle` | U | `inject_appgl.c` | `CONFIG_APPGL_BUNDLE` |  |
| `appgl_lazy` | U | `inject_appgl.c` | `CONFIG_APPGL_LAZY` |  |
| `appgl_media` | U | `init.c` | `CONFIG_APPGL_MEDIA` |  |
| `appmodel` | U | `inject_ui.c` | `CONFIG_APPMODEL` |  |
| `apps_token` | U | `ipainstall.m` | `CONFIG_APPS_TOKEN` |  |
| `at_home` | U | `inject_at.c` | `CONFIG_AT_HOME` |  |
| `autounlock` | U | `inject_sb.c` | `CONFIG_AUTOUNLOCK` |  |
| `bb_state` | K | `hakios.munch_baseband.cpp` | `CONFIG_BB_STATE` |  |
| `bt` | K | `hakios.bt.c` | `CONFIG_BT` |  |
| `bt_again` | K | `hakios.bt.c` | `CONFIG_BT_AGAIN` |  |
| `bt_hid` | U | `inject.c`, `inject_bthid.c` | `CONFIG_BT_HID` |  |
| `bt_hid_test` | U | `inject_bthid.c` | `CONFIG_BT_HID_TEST` |  |
| `bt_idle` | K | `hakios.munch_bt.c` | `CONFIG_BT_IDLE` |  |
| `bt_irq` | K | `hakios.munch_bt.c` | `CONFIG_BT_IRQ` |  |
| `bt_rpa` | U | `inject_bthid.c` | `CONFIG_BT_RPA` |  |
| `bt_trace` | U | `inject_bthid.c` | `CONFIG_BT_TRACE` |  |
| `bt_vsc` | U | `inject_bthid.c` | `CONFIG_BT_VSC` |  |
| `ca_metal` | U | `inject.c` | `CONFIG_CA_METAL` |  |
| `ca_metallib` | U | `inject.c` | `CONFIG_CA_METALLIB` |  |
| `ca_probe` | U | `ca_probe.c` | `CONFIG_CA_PROBE` |  |
| `ca_prof` | U | `HakiosMetalCA.m` | `CONFIG_CA_PROF` |  |
| `ca_vbl` | U | `inject.c` | `CONFIG_CA_VBL` |  |
| `caenv` | U | `inject.c`, `inject_sb.c` | `CONFIG_CAENV` |  |
| `cam_af_sample` | U | `camera_device.c` | `CONFIG_CAM_AF_SAMPLE` |  |
| `cam_bigout` | U | `camera_device.c` | `CONFIG_CAM_BIGOUT` |  |
| `cam_graphlog` | U | `inject_media.c` | `CONFIG_CAM_GRAPHLOG` |  |
| `cam_layerlog` | U | `inject_ui.c` | `CONFIG_CAM_LAYERLOG` |  |
| `cam_nofence` | U | `inject_media.c` | `CONFIG_CAM_NOFENCE` |  |
| `cam_noprimary` | U | `inject_media.c` | `CONFIG_CAM_NOPRIMARY` |  |
| `cam_phy_base` | K | `hakios.munch_camera.c` | `CONFIG_CAM_PHY_BASE` |  |
| `cam_profile` | U | `camera_device.c` | `CONFIG_CAM_PROFILE` |  |
| `cam_rails` | K | `hakios.munch_camera.c` | `CONFIG_CAM_RAILS` |  |
| `cam_rgb` | U | `camera_device.c` | `CONFIG_CAM_RGB` |  |
| `cam_sat` | U | `camera_device.c` | `CONFIG_CAM_SAT` |  |
| `cam_sinklog` | U | `inject_media.c` | `CONFIG_CAM_SINKLOG` |  |
| `cam_tone` | U | `camera_device.c` | `CONFIG_CAM_TONE` |  |
| `cblog` | U | `inject.c` | `CONFIG_CBLOG` |  |
| `cc_d22` | U | `munch_commcenter_dsds.c` | `CONFIG_CC_D22` |  |
| `cc_fade` | U | `inject_sb.c` | `CONFIG_CC_FADE` |  |
| `charge_cp` | K | `hakios.munch_battery.c` | `CONFIG_CHARGE_CP` |  |
| `charge_cp_mw` | K | `hakios.munch_battery.c` | `CONFIG_CHARGE_CP_MW` |  |
| `cpu_suspend` | K | `psci_smp.c` | `CONFIG_CPU_SUSPEND` |  |
| `cpu_suspend_min` | K | `psci_smp.c` | `CONFIG_CPU_SUSPEND_MIN` |  |
| `dl_max` | U | `inject_sb.c` | `CONFIG_DL_MAX` |  |
| `fpd_hfs` | U | `inject_fpd.m` | `CONFIG_FPD_HFS` |  |
| `fr_log` | U | `inject_ui.c` | `CONFIG_FR_LOG` |  |
| `fr_min` | U | `inject_ui.c` | `CONFIG_FR_MIN` |  |
| `fr_min_all` | U | `inject_ui.c` | `CONFIG_FR_MIN_ALL` |  |
| `gl` | U | `inject.c`, `inject_sb.c` | `CONFIG_GL` |  |
| `glcompile` | U | `inject.c` | `CONFIG_GLCOMPILE` |  |
| `glink_irq` | K | `hakios.ipcc.c` | `CONFIG_GLINK_IRQ` |  |
| `glno` | U | `inject.c` | `CONFIG_GLNO` |  |
| `glsb3` | U | `inject.c` | `CONFIG_GLSB3` |  |
| `glyes` | U | `inject.c` | `CONFIG_GLYES` |  |
| `gnss_seed_auth` | K | `hakios.munch_x55.c` | `CONFIG_GNSS_SEED_AUTH` |  |
| `gnss_seed_for` | U | `gnss_feed.m` | `CONFIG_GNSS_SEED_FOR` |  |
| `gnss_still` | U | `gnss_feed.m` | `CONFIG_GNSS_STILL` |  |
| `hkdrm_rd` | U | `hakios.drm.c` | `CONFIG_HKDRM_RD` |  |
| `idle_set` | K | `hakios.idle.h` | `CONFIG_IDLE_SET` |  |
| `ioreport` | K | `MiniIOReport.cpp` | `CONFIG_IOREPORT` |  |
| `ipa_inspect` | U | `ipa_inspect_boot.h` | `CONFIG_IPA_INSPECT` |  |
| `ipa_sign` | U | `ipainstall.m` | `CONFIG_IPA_SIGN` |  |
| `ir` | K | `hakios.munch_ir.c` | `CONFIG_IR` |  |
| `jb` | U | `init.c` | `CONFIG_JB` |  |
| `lang` | U | `init.c` | `CONFIG_LANG` |  |
| `layercheck` | U | `inject_ui.c` | `CONFIG_LAYERCHECK` |  |
| `loc_photos_v2` | U | `loc_enable.m` | `CONFIG_LOC_PHOTOS_V2` |  |
| `loc_poll` | U | `loc_enable.m` | `CONFIG_LOC_POLL` |  |
| `logsave` | U | `logsave.c` | `CONFIG_LOGSAVE` |  |
| `logsave_dark_ms` | U | `logsave.c` | `CONFIG_LOGSAVE_DARK_MS` |  |
| `logsave_rotate` | U | `logsave.c` | `CONFIG_LOGSAVE_ROTATE` |  |
| `lowbatt` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT` |  |
| `lowbatt_force_s` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_FORCE_S` |  |
| `lowbatt_mv` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_MV` |  |
| `lowbatt_off` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_OFF` |  |
| `lowbatt_reads` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_READS` |  |
| `lowbatt_test` | K | `hakios.lowbatt.c` | `CONFIG_LOWBATT_TEST` |  |
| `lsd_hrn` | U | `inject_lsd.m` | `CONFIG_LSD_HRN` |  |
| `m2v_utrace` | U | `HakiosMetalCA.m` | `CONFIG_M2V_UTRACE` |  |
| `mad_eap` | U | `inject_mad.m` | `CONFIG_MAD_EAP` |  |
| `mad_fast` | U | `inject_mad.m` | `CONFIG_MAD_FAST` |  |
| `mdm_idle` | K | `hakios.munch_modem.c`, `hakios.munch_x55.c` | `CONFIG_MDM_IDLE` |  |
| `mdm_irq` | K | `hakios.munch_modem.c` | `CONFIG_MDM_IRQ` |  |
| `metal_air_cache` | U | `alioth_metal.m` | `CONFIG_METAL_AIR_CACHE` |  |
| `metal_air_disk` | U | `alioth_metal.m` | `CONFIG_METAL_AIR_DISK` |  |
| `metal_all` | U | `HakiosMetalCA.m` | `CONFIG_METAL_ALL` |  |
| `metal_apps` | U | `metal_allow.h` | `CONFIG_METAL_APPS` |  |
| `metal_bind_filter` | U | `alioth_metal.m` | `CONFIG_METAL_BIND_FILTER` |  |
| `metal_blit` | U | `HakiosMetalCA.m` | `CONFIG_METAL_BLIT` |  |
| `metal_ca_uber` | U | `HakiosMetalCA.m` | `CONFIG_METAL_CA_UBER` |  |
| `metal_cache` | U | `HakiosMetalCA.m` | `CONFIG_METAL_CACHE` |  |
| `metal_damage` | U | `HakiosMetalCA.m` | `CONFIG_METAL_DAMAGE` |  |
| `metal_defer` | U | `HakiosMetalCA.m` | `CONFIG_METAL_DEFER` |  |
| `metal_draw_lean` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_LEAN` |  |
| `metal_draw_mark` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_MARK` |  |
| `metal_draw_phases` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_PHASES` |  |
| `metal_draw_trace` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_TRACE` |  |
| `metal_draw_trace_procs` | U | `alioth_metal.m` | `CONFIG_METAL_DRAW_TRACE_PROCS` |  |
| `metal_drawable_peek` | U | `alioth_metal.m` | `CONFIG_METAL_DRAWABLE_PEEK` |  |
| `metal_ds_blit` | U | `alioth_metal.m` | `CONFIG_METAL_DS_BLIT` |  |
| `metal_ds_real` | U | `alioth_metal.m` | `CONFIG_METAL_DS_REAL` |  |
| `metal_dump` | U | `HakiosMetalCA.m` | `CONFIG_METAL_DUMP` |  |
| `metal_dump_air` | U | `alioth_metal.m` | `CONFIG_METAL_DUMP_AIR` |  |
| `metal_fbread_samples` | U | `alioth_metal.m` | `CONFIG_METAL_FBREAD_SAMPLES` |  |
| `metal_fd_ccu_once` | U | `alioth_metal.m` | `CONFIG_METAL_FD_CCU_ONCE` |  |
| `metal_fd_debug` | U | `alioth_metal.m` | `CONFIG_METAL_FD_DEBUG` |  |
| `metal_fd_lrzfb` | U | `alioth_metal.m` | `CONFIG_METAL_FD_LRZFB` |  |
| `metal_fd_magic` | U | `alioth_metal.m` | `CONFIG_METAL_FD_MAGIC` |  |
| `metal_fd_mv_track` | U | `alioth_metal.m` | `CONFIG_METAL_FD_MV_TRACK` |  |
| `metal_fd_nonpos_pad` | U | `alioth_metal.m` | `CONFIG_METAL_FD_NONPOS_PAD` |  |
| `metal_fd_regs` | U | `alioth_metal.m` | `CONFIG_METAL_FD_REGS` |  |
| `metal_fd_sync_prog` | U | `alioth_metal.m` | `CONFIG_METAL_FD_SYNC_PROG` |  |
| `metal_fd_syncdraw` | U | `alioth_metal.m` | `CONFIG_METAL_FD_SYNCDRAW` |  |
| `metal_fd_trace` | U | `alioth_metal.m` | `CONFIG_METAL_FD_TRACE` |  |
| `metal_fd_vsc` | U | `alioth_metal.m` | `CONFIG_METAL_FD_VSC` |  |
| `metal_few_hops` | U | `alioth_metal.m` | `CONFIG_METAL_FEW_HOPS` |  |
| `metal_flutter` | U | `metal_allow.h` | `CONFIG_METAL_FLUTTER` |  |
| `metal_fp_contract` | U | `alioth_metal.m` | `CONFIG_METAL_FP_CONTRACT` |  |
| `metal_fps` | U | `HakiosMetalCA.m` | `CONFIG_METAL_FPS` |  |
| `metal_fs_dbl_max` | U | `alioth_metal.m` | `CONFIG_METAL_FS_DBL_MAX` |  |
| `metal_fs_end_nops` | U | `alioth_metal.m` | `CONFIG_METAL_FS_END_NOPS` |  |
| `metal_fs_switch_label` | U | `alioth_metal.m` | `CONFIG_METAL_FS_SWITCH_LABEL` |  |
| `metal_gmem` | U | `HakiosMetalCA.m` | `CONFIG_METAL_GMEM` |  |
| `metal_gmem_ccu` | U | `alioth_metal.m` | `CONFIG_METAL_GMEM_CCU` |  |
| `metal_gmem_draws` | U | `HakiosMetalCA.m` | `CONFIG_METAL_GMEM_DRAWS` |  |
| `metal_gmem_off` | U | `HakiosMetalCA.m` | `CONFIG_METAL_GMEM_OFF` |  |
| `metal_gmem_search` | U | `alioth_metal.m` | `CONFIG_METAL_GMEM_SEARCH` |  |
| `metal_gpu_t2t` | U | `alioth_metal.m` | `CONFIG_METAL_GPU_T2T` |  |
| `metal_gpu_times` | U | `alioth_metal.m` | `CONFIG_METAL_GPU_TIMES` |  |
| `metal_gpu_trace` | U | `alioth_metal.m` | `CONFIG_METAL_GPU_TRACE` |  |
| `metal_half_f32` | U | `alioth_metal.m` | `CONFIG_METAL_HALF_F32` |  |
| `metal_honest_caps` | U | `alioth_metal.m` | `CONFIG_METAL_HONEST_CAPS` |  |
| `metal_index_walk` | U | `alioth_metal.m` | `CONFIG_METAL_INDEX_WALK` |  |
| `metal_ir3_debug` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_DEBUG` |  |
| `metal_ir3_no_ei` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_NO_EI` |  |
| `metal_ir3_stats` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_STATS` |  |
| `metal_ir3_threads` | U | `alioth_metal.m` | `CONFIG_METAL_IR3_THREADS` |  |
| `metal_keep_desc` | U | `alioth_metal.m` | `CONFIG_METAL_KEEP_DESC` |  |
| `metal_lazy_memoryless` | U | `alioth_metal.m` | `CONFIG_METAL_LAZY_MEMORYLESS` |  |
| `metal_link_names` | U | `alioth_metal.m` | `CONFIG_METAL_LINK_NAMES` |  |
| `metal_loop_cap` | U | `alioth_metal.m` | `CONFIG_METAL_LOOP_CAP` |  |
| `metal_luma_boost` | U | `HakiosMetalCA.m` | `CONFIG_METAL_LUMA_BOOST` |  |
| `metal_m2v` | U | `HakiosMetalCA.m` | `CONFIG_METAL_M2V` |  |
| `metal_max_samples` | U | `alioth_metal.m` | `CONFIG_METAL_MAX_SAMPLES` |  |
| `metal_memoryless` | U | `alioth_metal.m` | `CONFIG_METAL_MEMORYLESS` |  |
| `metal_memoryless_pool` | U | `alioth_metal.m` | `CONFIG_METAL_MEMORYLESS_POOL` |  |
| `metal_msaa_clear` | U | `alioth_metal.m` | `CONFIG_METAL_MSAA_CLEAR` |  |
| `metal_msaa_ubwc` | U | `alioth_metal.m` | `CONFIG_METAL_MSAA_UBWC` |  |
| `metal_nocopy` | U | `alioth_metal.m` | `CONFIG_METAL_NOCOPY` |  |
| `metal_nodefer` | U | `alioth_metal.m` | `CONFIG_METAL_NODEFER` |  |
| `metal_out_once` | U | `alioth_metal.m` | `CONFIG_METAL_OUT_ONCE` |  |
| `metal_packed16_high` | U | `alioth_metal.m` | `CONFIG_METAL_PACKED16_HIGH` |  |
| `metal_pred_max` | U | `alioth_metal.m` | `CONFIG_METAL_PRED_MAX` |  |
| `metal_present_after_gpu` | U | `alioth_metal.m` | `CONFIG_METAL_PRESENT_AFTER_GPU` |  |
| `metal_profile` | U | `alioth_metal.m` | `CONFIG_METAL_PROFILE` |  |
| `metal_ptr_slots` | U | `alioth_metal.m` | `CONFIG_METAL_PTR_SLOTS` |  |
| `metal_quad_helpers` | U | `alioth_metal.m` | `CONFIG_METAL_QUAD_HELPERS` |  |
| `metal_run_thread` | U | `alioth_metal.m` | `CONFIG_METAL_RUN_THREAD` |  |
| `metal_skip` | U | `HakiosMetalCA.m` | `CONFIG_METAL_SKIP` |  |
| `metal_skip_draws` | U | `alioth_metal.m` | `CONFIG_METAL_SKIP_DRAWS` |  |
| `metal_spec_control` | U | `HakiosMetalCA.m` | `CONFIG_METAL_SPEC_CONTROL` |  |
| `metal_split_locals` | U | `alioth_metal.m` | `CONFIG_METAL_SPLIT_LOCALS` |  |
| `metal_state_stream` | U | `alioth_metal.m` | `CONFIG_METAL_STATE_STREAM` |  |
| `metal_stats` | U | `alioth_metal.m` | `CONFIG_METAL_STATS` |  |
| `metal_stencil_clamp` | U | `alioth_metal.m` | `CONFIG_METAL_STENCIL_CLAMP` |  |
| `metal_stencil_twoface` | U | `alioth_metal.m` | `CONFIG_METAL_STENCIL_TWOFACE` |  |
| `metal_strict` | U | `alioth_metal.m` | `CONFIG_METAL_STRICT` |  |
| `metal_submit_now` | U | `alioth_metal.m` | `CONFIG_METAL_SUBMIT_NOW` |  |
| `metal_tile_depth` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_DEPTH` |  |
| `metal_tile_resolve` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_RESOLVE` |  |
| `metal_tile_skip` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_SKIP` |  |
| `metal_tile_unresolve` | U | `alioth_metal.m` | `CONFIG_METAL_TILE_UNRESOLVE` |  |
| `metal_trace` | U | `HakiosMetalCA.m` | `CONFIG_METAL_TRACE` |  |
| `metal_ubo_align` | U | `alioth_metal.m` | `CONFIG_METAL_UBO_ALIGN` |  |
| `metal_ubo_range` | U | `alioth_metal.m` | `CONFIG_METAL_UBO_RANGE` |  |
| `metal_ubwc_clear` | U | `alioth_metal.m` | `CONFIG_METAL_UBWC_CLEAR` |  |
| `metal_upload` | U | `alioth_metal.m` | `CONFIG_METAL_UPLOAD` |  |
| `metal_vs_end_nops` | U | `alioth_metal.m` | `CONFIG_METAL_VS_END_NOPS` |  |
| `metal_vs_out32` | U | `alioth_metal.m` | `CONFIG_METAL_VS_OUT32` |  |
| `metal_wait_batch` | U | `alioth_metal.m` | `CONFIG_METAL_WAIT_BATCH` |  |
| `metal_wait_qos` | U | `alioth_metal.m` | `CONFIG_METAL_WAIT_QOS` |  |
| `metal_watch` | U | `inject.c` | `CONFIG_METAL_WATCH` |  |
| `metal_work_lazy` | U | `alioth_metal.m` | `CONFIG_METAL_WORK_LAZY` |  |
| `metal_work_pool` | U | `alioth_metal.m` | `CONFIG_METAL_WORK_POOL` |  |
| `metal_ycbcr` | U | `alioth_metal.m` | `CONFIG_METAL_YCBCR` |  |
| `metal_zero_new` | U | `alioth_metal.m` | `CONFIG_METAL_ZERO_NEW` |  |
| `metal_zonly_sysmem` | U | `alioth_metal.m` | `CONFIG_METAL_ZONLY_SYSMEM` |  |
| `motion_hook` | U | `inject_motion.c` | `CONFIG_MOTION_HOOK` |  |
| `mrui_metal` | U | `inject_alioth_metal.c`, `inject_ui.c`, `metal_allow.h` | `CONFIG_MRUI_METAL` |  |
| `mrui_nobackdrop` | U | `inject_ui.c` | `CONFIG_MRUI_NOBACKDROP` |  |
| `munch_abm_nv_guard` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ABM_NV_GUARD` |  |
| `munch_alt_ims` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ALT_IMS` |  |
| `munch_alt_rtpok` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ALT_RTPOK` |  |
| `munch_alt_vops` | K | `hakios.munch_baseband.cpp` | `CONFIG_MUNCH_ALT_VOPS` |  |
| `munch_apn` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_APN` |  |
| `munch_bt` | K | `hakios.munch_bt.c` | `CONFIG_MUNCH_BT` |  |
| `munch_bt_audio` | U | `init.c` | `CONFIG_MUNCH_BT_AUDIO` |  |
| `munch_bt_rfr` | K | `hakios.munch_bt.c` | `CONFIG_MUNCH_BT_RFR` |  |
| `munch_cam` | K | `hakios.munch_camera.c` | `CONFIG_MUNCH_CAM` |  |
| `munch_cc_actrace` | U | `munch_commcenter_actrace.c` | `CONFIG_MUNCH_CC_ACTRACE` |  |
| `munch_cc_kernel_data` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_CC_KERNEL_DATA` |  |
| `munch_cc_ticket` | U | `munch_commcenter_ticket.c` | `CONFIG_MUNCH_CC_TICKET` |  |
| `munch_cc_trace` | U | `munch_commcenter_trace.m` | `CONFIG_MUNCH_CC_TRACE` |  |
| `munch_cell_page` | U | `munch_cell_settings.m` | `CONFIG_MUNCH_CELL_PAGE` |  |
| `munch_charge` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE` |  |
| `munch_charge_limit` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE_LIMIT` |  |
| `munch_charge_qc` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE_QC` |  |
| `munch_charge_typec` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGE_TYPEC` |  |
| `munch_charger_look` | K | `hakios.munch_battery.c` | `CONFIG_MUNCH_CHARGER_LOOK` |  |
| `munch_commcenter` | KU | `hakios.munch_x55.c`, `init.c`, `munch_cell_settings.m`, `munch_commcenter_sms.m`, `munch_locationd.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_COMMCENTER` |  |
| `munch_dsds` | KU | `hakios.munch_x55.c`, `munch_commcenter_dsds.c` | `CONFIG_MUNCH_DSDS` |  |
| `munch_flip` | K | `hakios.munch_flip.c` | `CONFIG_MUNCH_FLIP` |  |
| `munch_loc_enable` | U | `loc_enable.m` | `CONFIG_MUNCH_LOC_ENABLE` |  |
| `munch_modem_ap2mdm` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_AP2MDM` |  |
| `munch_modem_assist` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_ASSIST` |  |
| `munch_modem_ats` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_ATS` |  |
| `munch_modem_cached` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_CACHED` |  |
| `munch_modem_cold` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_COLD` |  |
| `munch_modem_crash_reason` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_CRASH_REASON` |  |
| `munch_modem_cycle` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_CYCLE` |  |
| `munch_modem_data` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `inject_sms.m`, `munch_cell_settings.m`, `munch_voice_phone.m`, `net_test.m` | `CONFIG_MUNCH_MODEM_DATA` |  |
| `munch_modem_done_cycle` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_DONE_CYCLE` |  |
| `munch_modem_dsd_probe` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_DSD_PROBE` |  |
| `munch_modem_impl2_dump` | K | `hakios.munch_pcie2.c` | `CONFIG_MUNCH_MODEM_IMPL2_DUMP` |  |
| `munch_modem_ipv6` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `net_test.m` | `CONFIG_MUNCH_MODEM_IPV6` |  |
| `munch_modem_keep` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_KEEP` |  |
| `munch_modem_l23_abort` | K | `hakios.munch_pcie2.c` | `CONFIG_MUNCH_MODEM_L23_ABORT` |  |
| `munch_modem_l23_rounds` | K | `hakios.munch_modem.c`, `hakios.munch_pcie2.c` | `CONFIG_MUNCH_MODEM_L23_ROUNDS` |  |
| `munch_modem_live_handoff` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_LIVE_HANDOFF` |  |
| `munch_modem_loc` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_LOC` |  |
| `munch_modem_m3_linux` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_LINUX` |  |
| `munch_modem_m3_ms` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_MS` |  |
| `munch_modem_m3_nowake` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_NOWAKE` |  |
| `munch_modem_m3_retry_ms` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_RETRY_MS` |  |
| `munch_modem_m3_strict` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_STRICT` |  |
| `munch_modem_m3_wait_ms` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_M3_WAIT_MS` |  |
| `munch_modem_manifest` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_MANIFEST` |  |
| `munch_modem_mission_cycle` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_MISSION_CYCLE` |  |
| `munch_modem_msi` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_MSI` |  |
| `munch_modem_online` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_ONLINE` |  |
| `munch_modem_online_prep` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_ONLINE_PREP` |  |
| `munch_modem_opmode` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_OPMODE` |  |
| `munch_modem_phys` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_PHYS` |  |
| `munch_modem_pm_aspm` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_PM_ASPM` |  |
| `munch_modem_pm_legacy` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_PM_LEGACY` |  |
| `munch_modem_qrtr_rehello` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_QRTR_REHELLO` |  |
| `munch_modem_refgen_100` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_REFGEN_100` |  |
| `munch_modem_restart_secs` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_RESTART_SECS` |  |
| `munch_modem_sahara_echo_mode` | K | `hakios.munch_pcie2.c`, `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_SAHARA_ECHO_MODE` |  |
| `munch_modem_sahara_secs` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_SAHARA_SECS` |  |
| `munch_modem_secondary_gw` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_SECONDARY_GW` |  |
| `munch_modem_secs` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_SECS` |  |
| `munch_modem_sim` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `init.c`, `inject_sb.c`, `inject_sms.m`, `munch_cell_settings.m`, `munch_voice_phone.m`, `net_test.m` | `CONFIG_MUNCH_MODEM_SIM` |  |
| `munch_modem_sms` | KU | `hakios.munch_x55.c`, `hk_telephony.m`, `inject_sms.m`, `munch_commcenter_sms.m`, `munch_voice.m`, `munch_voice_phone.m` | `CONFIG_MUNCH_MODEM_SMS` |  |
| `munch_modem_socreset` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_SOCRESET` |  |
| `munch_modem_tbu` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_TBU` |  |
| `munch_modem_telephony` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TELEPHONY` |  |
| `munch_modem_tftp_blk` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TFTP_BLK` |  |
| `munch_modem_tftp_harden` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TFTP_HARDEN` |  |
| `munch_modem_tftp_window` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TFTP_WINDOW` |  |
| `munch_modem_time` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_TIME` |  |
| `munch_modem_warm_retrain` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_WARM_RETRAIN` |  |
| `munch_modem_watch` | K | `hakios.munch_modem.c` | `CONFIG_MUNCH_MODEM_WATCH` |  |
| `munch_modem_xtra` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_XTRA` |  |
| `munch_modem_xtra_msg` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_XTRA_MSG` |  |
| `munch_modem_xtra_part` | K | `hakios.munch_x55.c` | `CONFIG_MUNCH_MODEM_XTRA_PART` |  |
| `munch_torch_ma` | K | `hakios.munch_torch.c` | `CONFIG_MUNCH_TORCH_MA` |  |
| `munch_torch_secs` | K | `hakios.munch_torch.c` | `CONFIG_MUNCH_TORCH_SECS` |  |
| `munch_wifi_autojoin` | U | `hk_wifijoin.c` | `CONFIG_MUNCH_WIFI_AUTOJOIN` |  |
| `munch_wifi_irq` | K | `hakios.munch_mhi.c` | `CONFIG_MUNCH_WIFI_IRQ` |  |
| `notify_ask` | U | `inject_notify.c` | `CONFIG_NOTIFY_ASK` |  |
| `np_probe` | U | `inject_np.m` | `CONFIG_NP_PROBE` |  |
| `pb_store` | U | `inject_pb.m` | `CONFIG_PB_STORE` |  |
| `pcie2_cardsub` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_CARDSUB` |  |
| `pcie2_dsds_probe` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_DSDS_PROBE` |  |
| `pcie2_eetrace` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_EETRACE` |  |
| `pcie2_ims_f0v4` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMS_F0V4` |  |
| `pcie2_ims_v4` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMS_V4` |  |
| `pcie2_imsdcm_ask_family` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMSDCM_ASK_FAMILY` |  |
| `pcie2_imsdcm_keep_ask` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMSDCM_KEEP_ASK` |  |
| `pcie2_imsdcm_nobind` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_IMSDCM_NOBIND` |  |
| `pcie2_keep` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_KEEP` |  |
| `pcie2_no_sms` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_NO_SMS` |  |
| `pcie2_nr` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_NR` |  |
| `pcie2_pdc_cmcc` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PDC_CMCC` |  |
| `pcie2_pdc_keep` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PDC_KEEP` |  |
| `pcie2_perst` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PERST` |  |
| `pcie2_perst_early` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PERST_EARLY` |  |
| `pcie2_pon_late` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_PON_LATE` |  |
| `pcie2_power` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_POWER` |  |
| `pcie2_survey` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_SURVEY` |  |
| `pcie2_uiswitch` | K | `hakios.munch_pcie2.c` | `CONFIG_PCIE2_UISWITCH` |  |
| `pcie_hold` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_HOLD` |  |
| `pcie_mhi_wait` | K | `hakios.munch_mhi.c` | `CONFIG_PCIE_MHI_WAIT` |  |
| `pcie_probe` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_PROBE` |  |
| `pcie_qrtr_wait` | K | `hakios.munch_mhi.c` | `CONFIG_PCIE_QRTR_WAIT` |  |
| `pcie_rddm` | K | `hakios.munch_mhi.c` | `CONFIG_PCIE_RDDM` |  |
| `pcie_slow` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_SLOW` |  |
| `pcie_wait` | K | `hakios.munch_pcie.c` | `CONFIG_PCIE_WAIT` |  |
| `pointer_ctx` | U | `inject.c` | `CONFIG_POINTER_CTX` |  |
| `power_hold` | U | `inject_sb.c` | `CONFIG_POWER_HOLD` |  |
| `prof` | K | `hakios_prof.c` | `CONFIG_PROF` |  |
| `prof_after` | K | `hakios_prof.c` | `CONFIG_PROF_AFTER` |  |
| `prof_name` | K | `hakios_prof.c` | `CONFIG_PROF_NAME` |  |
| `prof_secs` | K | `hakios_prof.c` | `CONFIG_PROF_SECS` |  |
| `prof_us` | K | `hakios_prof.c` | `CONFIG_PROF_US` |  |
| `ramfs_keep_mb` | K | `ramfs.c` | `CONFIG_RAMFS_KEEP_MB` |  |
| `ramfs_mb` | K | `ramfs.c` | `CONFIG_RAMFS_MB` |  |
| `ramfs_physmap` | K | `ramfs.c` | `CONFIG_RAMFS_PHYSMAP` |  |
| `ramfs_swap` | K | `ramfs.c` | `CONFIG_RAMFS_SWAP` |  |
| `return_trace` | K | `hakios.munch_flip.c` | `CONFIG_RETURN_TRACE` |  |
| `sb_delay` | U | `inject_sb.c` |  | xl (XL_SB_DELAY) |
| `sb_reflect` | U | `inject_sb.c` | `CONFIG_SB_REFLECT` |  |
| `search_model` | U | `inject_search.m` | `CONFIG_SEARCH_MODEL` |  |
| `sensor_dark` | U | `inject.c` | `CONFIG_SENSOR_DARK` |  |
| `sleep_census` | K | `hakios.sleep_census.c` | `CONFIG_SLEEP_CENSUS` |  |
| `sleep_census_apss` | K | `hakios.sleep_census.c` | `CONFIG_SLEEP_CENSUS_APSS` |  |
| `sleep_wake_after` | K | `psci_smp.c` | `CONFIG_SLEEP_WAKE_AFTER` |  |
| `sound_amp_strict` | K | `hakios.munch_amp.c` | `CONFIG_SOUND_AMP_STRICT` |  |
| `sound_dump` | K | `hakios.munch_amp.c` | `CONFIG_SOUND_DUMP` |  |
| `state_shaders` | U | `ipainstall.m` | `CONFIG_STATE_SHADERS` |  |
| `switcher_wallpaper` | U | `inject_sb.c` | `CONFIG_SWITCHER_WALLPAPER` |  |
| `sysapps_rescan` | U | `ipainstall.m` | `CONFIG_SYSAPPS_RESCAN` |  |
| `tap_to_wake` | U | `inject_sb.c` | `CONFIG_TAP_TO_WAKE` |  |
| `tel_old` | U | `hk_telephony.m` | `CONFIG_TEL_OLD` |  |
| `torch_idle` | K | `hakios.munch_torch.c` | `CONFIG_TORCH_IDLE` |  |
| `tu_debug` | U | `HakiosMetalCA.m` | `CONFIG_TU_DEBUG` |  |
| `ui_lite` | U | `inject_sb.c` | `CONFIG_UI_LITE` |  |
| `usb_trust_retry` | U | `usbmux.c` | `CONFIG_USB_TRUST_RETRY` |  |
| `usbsh_fork` | U | `usbsh.c` | `CONFIG_USBSH_FORK` |  |
| `var_fix` | U | `init.c` | `CONFIG_VAR_FIX` |  |
| `var_fix_clean` | U | `init.c` | `CONFIG_VAR_FIX_CLEAN` |  |
| `var_hfs_mask` | U | `init.c` | `CONFIG_VAR_HFS_MASK` |  |
| `voice_below` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_BELOW` |  |
| `voice_codec_diag` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_CODEC_DIAG` |  |
| `voice_cvp` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_CVP` |  |
| `voice_qrtr_fwd` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_QRTR_FWD` |  |
| `voice_route` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_ROUTE` |  |
| `voice_route_ios` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_ROUTE_IOS` |  |
| `voice_sat` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_SAT` |  |
| `voice_servreg_fwd` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_SERVREG_FWD` |  |
| `voice_volume` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_VOLUME` |  |
| `voice_vsid` | K | `hakios.munch_x55.c` | `CONFIG_VOICE_VSID` |  |
| `wallpaper_cache` | U | `inject_sb.c` | `CONFIG_WALLPAPER_CACHE` |  |
| `wallpaper_freeze` | U | `inject_sb.c` | `CONFIG_WALLPAPER_FREEZE` |  |
| `wds_apn_local` | K | `hakios.munch_baseband.cpp` | `CONFIG_WDS_APN_LOCAL` |  |
| `weather_standin` | U | `weather_standin.m` | `CONFIG_WEATHER_STANDIN` |  |
