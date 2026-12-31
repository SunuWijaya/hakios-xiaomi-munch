# Plan: Port iPadOS 16.5 Split View & Slide Over, Status Bar, and Dock to Hakios16 (Poco F4 / `munch`)

> [!IMPORTANT]
> **Branch:** `ipados16-multitasking-plan` (branched from `04da82b7` — *Initial mobile hotspot bringup*).
>
> **Core Constraint:** The system boots an **iPhone X (`iPhone10,3`, `d22ap`) iOS 16.5 (`20F66`)** IPSW and reports itself as an iPhone X in Settings. All three features must be enabled **without changing global device identity** and **without breaking iPhone-only apps**.

---

## 1. Architecture & Guiding Decisions

### Why NOT Spoof Global Device Identity to iPad
Modifying [mkidentity.py](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/xnuloader/mkidentity.py), `identity_root`/`identity_product` in [loader.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/xnuloader/loader.c#L4048-L4195), or `MGCopyAnswer("DeviceClass")` / `"ProductType"` globally would break:
- **Settings & identity:** Device model, `iPhone10,3` dyld shared cache assumptions, and activation/lockdown identity.
- **Hardware subsystems:** Audio tunings (`Library/Audio/Tunings/D22/` in [select-system.py](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/sysimage/select-system.py#L140)), telephony (`CommCenter` / `munch_modem`), and Camera.
- **iPhone-only apps:** Apps compiled with `UIDeviceFamily = [1]` break when `UIDevice.userInterfaceIdiom` globally flips to `.pad` or when forced into iPad-only storyboards/safe areas.

### Chosen Strategy: Boot-Arg-Gated, SpringBoard-Scoped Feature Port
iOS 16.5 and iPadOS 16.5 share the core frameworks (`SpringBoard`, `SpringBoardHome`, `UIKitCore`, `FrontBoard`) for Medusa, Floating Dock, and the iPad Status Bar inside the `20F66` dyld shared cache. Most differences are gated by capability methods rather than absent binaries.

```mermaid
flowchart TD
    BootArgs["Kernel boot-args (ipad_ui / ipad_status / ipad_dock / ipad_medusa / ipad_debug)"]
    SBInit["hakios_springboard_init() in userland/src/inject_sb.c"]
    Gate{"ipad_ui or subsystem flag set?"}
    Stock["Stock iPhone X UI (zero change)"]
    Lib["dlopen('/redwood/lib/libhakios.ipad.dylib')"]
    Status["Status Bar Provider (_UIStatusBarVisualProvider_Pad* + munch hooks)"]
    Dock["Floating Dock (SBFloatingDockController + icon grid margins)"]
    Medusa["Medusa (Split View & Slide Over + 3-dot menu + snapshots)"]
    Compat["iPhone-Only App Guard (UIDeviceFamily / full-screen / Slide Over rules)"]

    BootArgs --> SBInit --> Gate
    Gate -- "No (default)" --> Stock
    Gate -- "Yes" --> Lib
    Lib --> Status
    Lib --> Dock
    Lib --> Medusa
    Lib --> Compat
```

**Why a separate `libhakios.ipad.dylib` loaded via `dlopen`?**
- Mirrors the existing `munch_passcode=1` pattern in [inject_sb.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject_sb.c#L2846-L2849) (`dlopen("/redwood/lib/libhakios.munch-passcode.dylib", ...)`).
- Avoids consuming the 4095-byte limit on `root/etc/inject.conf` enforced in [build.sh](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/build.sh#L1130-L1132).
- Keeps all non-SpringBoard processes completely clean (zero risk to iPhone-only apps at launch time).
- Allows instant rollback by omitting the boot-arg (no reflash or rebuild required).

---

## 2. Display Geometry Plan for Poco F4 (`munch`, `1080×2400`)

[MiniIOMobileFramebuffer.cpp](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/xnu/files/iokit/Kernel/MiniIOMobileFramebuffer.cpp#L126-L142) already supports runtime display scaling via `fbwidth`, `fbheight`, `fbscale`, and `fbsubtype` (overriding `/chosen/display-scale`, `/product/artwork-scale-factor`, and `/product/artwork-device-subtype`).

| Mode | Pixels | Scale | Logical Size (pt) | Landscape Split View (per pane) | Notes |
|---|---|---|---|---|---|
| Current default | `1125×2436` | `3x` | `375×812` | `~400×375` (very tight) | Matches `iPhone10,3`; portrait Split View is impractical |
| Native 3x | `1080×2400` | `3x` | `360×800` | `~395×360` (very tight) | Zero horizontal resampling on panel |
| **Scaled 2x (Recommended baseline)** | `1080×2400` | `2x` | **`540×1200`** | **`~595×540`** | Much closer to iPad compact/split widths; crisp 1:1 panel pixels |
| Optional wide 2x | `1125×2436` | `2x` | `562×1218` | `~604×562` | Matches iPhone X aspect; slight downscale to `1080×2400` |

> [!NOTE]
> Test `fbscale=2` early for any `PosterBoard` wallpaper or status bar side effects (see the `fbsubtype` note in [MiniIOMobileFramebuffer.cpp](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/xnu/files/iokit/Kernel/MiniIOMobileFramebuffer.cpp#L265-L270)). Do **not** set `fbsubtype` to an iPad value unless verified safe with `PosterBoard` and `Settings`.

---

## 3. Phased Execution Plan

### Phase 0 — Discovery & `20F66` Shared-Cache Survey
**Goal:** Confirm exact class/selector names, unslid addresses, and asset availability in the iOS 16.5 `20F66` (`iPhone10,3`) shared cache before writing hooks.

1. **Map exact `20F66` addresses** (following the verified unslid-address convention of `replace_method()` in [inject_sb.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject_sb.c#L238-L259)) using `ipsw dyld` and/or runtime reflection (`sb_reflect=1` pattern):
   - **Platform / Medusa capabilities:** `SBPlatformController` (`isMedusaCapable`, `supportsMedusa`, `hasFloatingDock`, `isRoundCornerPad`, etc.), `SBMainDisplayPolicyAggregator` (`_allowsCapabilityMedusa*`), `SBApplication` (`_isMedusaCapable`, `isClassic`, `wantsFullScreen`).
   - **Floating Dock:** `SBFloatingDockController`, `SBFloatingDockBehaviorAssertion`, `SBIconController`, `SBIconListGridLayout` / root folder layout metrics.
   - **Status Bar:** `_UIStatusBarVisualProvider_Pad`, `_UIStatusBarVisualProvider_Pad_ForcedNoLeading`, `_UIStatusBarVisualProvider_Split1080` / `_Split1125`, and the visual-provider selector used by `UIStatusBar_Modern` / `_UIStatusBar`.
   - **Home Screen rotation:** `SpringBoard` / `SBIconController` rotation policy methods (required for landscape Split View & Dock ergonomics).
2. **Audit IPSW resources** against [select-system.py](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/sysimage/select-system.py):
   - Confirm whether Medusa 3-dot glyphs, Split View grabber/divider assets, and Floating Dock blur/separator assets already exist in the extracted `iPhone10,3` rootfs (SF Symbols are already preserved via `BIG_CATALOGS`).
   - Note any missing image/string keys; plan to draw/supply minimal stand-ins in code rather than mixing iPadOS IPSW binaries into the iPhone shared cache.
3. **Document baseline memory budget** on `munch` (~4 GB RAM shared by XNU, GPU, and userland) before enabling simultaneous foreground scenes.

**Exit criteria:** Complete table of verified `20F66` selectors + unslid addresses + method type encodings, plus confirmation of any missing UI resources.

---

### Phase 1 — Infrastructure & Feature-Flagged Scaffold
**Goal:** Add a clean, zero-regression module that loads only when opted in.

1. **Create `userland/src/inject_sb_ipad.c`** (or `.m` if ObjC block/ARC ergonomics help; pure C + `objc_msgSend` matches [inject_sb.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject_sb.c) and keeps size minimal).
2. **Define runtime boot-args** (all default to `0`):
   - `ipad_ui=1`: master switch enabling status bar + dock + Medusa + compatibility guard.
   - `ipad_status=0|1`: override Status Bar independently.
   - `ipad_dock=0|1`: override Floating Dock independently.
   - `ipad_medusa=0|1`: override Split View & Slide Over independently.
   - `ipad_debug=1`: verbose console logging for hooked addresses, screen metrics, gesture hits, and app `UIDeviceFamily` classification.
3. **Wire into [userland/build.sh](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/build.sh) & [inject_sb.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject_sb.c)**:
   - Compile `obj/libhakios.ipad.dylib` (install name `/redwood/lib/libhakios.ipad.dylib`) and copy to `root/lib/`.
   - In `hakios_springboard_init()`, parse boot-args and call `dlopen("/redwood/lib/libhakios.ipad.dylib", RTLD_NOW)` only if any `ipad_*` flag is enabled.
   - Verify `root/etc/inject.conf` size stays safely under 4095 bytes.
4. **Shared hook helper:** Mirror `replace_method()` / `replace_method_of_kind()` with strict unslid-address validation (log and skip on mismatch, never blindly patch).
5. **Optional per-app override plist:** Support reading `/var/mobile/Library/Preferences/com.hakios.ipadui.plist` (missing file = safe defaults) for per-app opt-in/opt-out of Split View / Slide Over and status bar offsets.

**Exit criteria:** Clean build; `ipad_ui=0` boots identically to `04da82b7`; `ipad_ui=1 ipad_debug=1` loads cleanly and logs screen dimensions and target class discovery.

---

### Phase 2 — iPadOS 16.5 Status Bar Port (`ipad_status=1`)
**Goal:** Replace the iPhone X notch/split status bar with a compact, single-row iPadOS 16.5 status bar (left: time + optional date; right: cellular/Wi-Fi/battery) adapted to `munch`'s centered punch-hole camera.

1. **Coordinate with existing hook:** In [inject_sb.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject_sb.c#L1728-L1779), `status_bar_fallback_is_split()` currently replaces `_UIStatusBarVisualProvider_Fallback` with `_UIStatusBarVisualProvider_Split1080` or `_Split1125`. When `ipad_status=1`:
   - Bypass the split-notch replacement (or swap target to `_UIStatusBarVisualProvider_Pad` / `_Pad_ForcedNoLeading`).
   - Hook provider selection so `UIStatusBar_Modern` / `_UIStatusBar` resolves to the iPad visual provider.
2. **Layout adaptation for `munch`:**
   - Add safe-area/padding adjustment around the centered punch-hole so center icons and the Medusa 3-dot menu button never overlap the camera cutout.
   - Hide weekday/date in narrow portrait mode (prevent truncation/collision with right-side indicators); show full time + date in landscape or wide `fbscale=2` mode.
   - Tune status bar height to preserve vertical space for Split View panes.
3. **Preserve existing `munch` status items:**
   - Keep `SBStatusBarStateAggregator` hooks (`update_signal_item`, `update_service_item`) and `_UIStatusBarCellularSignalView setSignalMode:` untouched in [inject_sb.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject_sb.c#L430-L690).
   - Keep `_UIBatteryView` percentage/bolt hooks intact.
   - Keep top-left (Notification Center) and top-right (Control Center) pull-down gesture zones cleanly separated from the center Medusa 3-dot button.
4. **In-app status bar safety:** Confirm full-screen iPhone-only apps report accurate `statusBarFrame` and `safeAreaInsets.top` with no clipped navigation bars or double padding.

**Exit criteria:** Time, Wi-Fi, cellular bars/carrier, and battery % render accurately in both portrait and landscape; NC/CC gestures work; no overlap with punch-hole or app nav bars.

---

### Phase 3 — iPadOS 16.5 Floating Dock Port (`ipad_dock=1`)
**Goal:** Enable SpringBoard's native `SBFloatingDockController` (pinned icons + divider + recent/suggested apps + swipe-up in-app reveal).

1. **Enable dock capability flags** in `SBPlatformController`, `SBIconController`, and `SBFloatingDockController` using verified `20F66` addresses.
2. **Tune layout geometry for `munch` (`20:9`):**
   - Adjust maximum visible pinned/recent items (e.g., fewer recents in portrait, up to 3 in landscape) so icons never clip off screen edges.
   - Scale icon size, inter-item spacing, corner radius, and bottom margin above the home indicator.
   - Adjust `SBIconListGridLayout` / root folder bottom insets so the bottom row of home-screen icons and page dots never overlap the floating dock.
3. **Home screen rotation:** Enable portrait ↔ landscape home screen rotation when `ipad_dock=1` (and verify icon grid reflows cleanly without overlapping widgets or cutting off labels).
4. **In-app dock reveal gesture:** Verify the two-stage bottom swipe gesture:
   - Short/slow swipe up inside an app → reveals Floating Dock (required for Drag & Drop into Split View/Slide Over).
   - Longer/faster swipe up → returns Home or opens App Switcher.
5. **Interactions & persistence:** Verify launching apps, dragging icons to/from the dock, jiggle/edit mode, folders, and pinned dock persistence across resprings.

**Exit criteria:** Floating Dock displays cleanly on Home Screen and over running apps in both orientations; pinned + recents work without clipping; home indicator and grid layout do not collide.

---

### Phase 4 — iPadOS 16.5 Split View & Slide Over / Medusa Port (`ipad_medusa=1`)
**Goal:** Enable SpringBoard's native Split View (50/50 and 1/3–2/3), Slide Over (floating overlay + stash/peek), and 3-dot Multitasking Menu. Keep **Stage Manager (`Chamois`) explicitly disabled** (excessive RAM/GPU overhead and poor fit on a 6.67" display).

1. **Enable Medusa capabilities:**
   - Patch verified `SBPlatformController` / `SBMainDisplayPolicyAggregator` / `SBFluidSwitcher*` capability checks.
   - Tune `SBMedusaSettings` / layout constants (divider hit area width, corner radius, Slide Over card width/scale, safe-area inset around top cutout).
2. **Enable all multitasking entry points:**
   - **Top 3-dot Multitasking Menu:** Full Screen / Split View / Slide Over switcher buttons inside `SBMedusaDecoratedDeviceApplicationSceneViewController` (or equivalent `20F66` class). Verify tap target is generous and does not conflict with status bar or NC/CC pulls.
   - **Dock Drag & Drop:** Dragging an app icon from Floating Dock to left/right edge (Split View) or center (Slide Over) — verify drag session hitboxes work reliably with `munch`'s touch stream (`/dev/hakios-touch` in [inject.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject.c)).
   - **App Switcher pairing:** Dragging one app card onto another in the switcher to form a Split View pair, plus dismissing/swapping panes.
   - *(Bonus verification)* External keyboard shortcuts if `bt_hid=1` is active.
3. **Snapshots & compositor performance:**
   - Confirm `snapshot_output_format()` in [inject_sb.c](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/userland/src/inject_sb.c#L354-L364) handles resized Split View / Slide Over snapshots fast enough (PNG/JPEG, never ASTC) to avoid watchdog kills.
   - Profile dual-scene rendering on Adreno 650 (`metal=1` and OpenGL ES fallback) using `ca_frames=1`; watch for `IOSurface` memory pressure and Jetsam events under ~4 GB RAM.

**Exit criteria:** Users can launch, resize, swap, and dismiss Split View (50/50 & 1/3–2/3) and Slide Over (including edge stash/peek) via both the 3-dot menu and Floating Dock drag-and-drop without compositor hangs or watchdog kills.

---

### Phase 5 — iPhone-Only App Compatibility Layer (Critical)
**Goal:** Guarantee that every iPhone-only app behaves identically to stock iPhone X — never stretched, squished, letterboxed in a broken 1x/2x bezel, or crashed by an unexpected iPad idiom/size.

1. **Classify apps inside SpringBoard** using `SBApplication` / `FBSApplicationInfo` (`Info.plist` keys: `UIDeviceFamily`, `UIRequiresFullScreen`, `UISupportedInterfaceOrientations`) plus optional user overrides from `/var/mobile/Library/Preferences/com.hakios.ipadui.plist`:

| App Category | Examples | Default Behavior | Split View | Slide Over | Spoof Idiom? |
|---|---|---|---|---|---|
| Universal / Multitasking-ready | Safari, Notes, Files, Mail, Messages | Native adaptive layout | Yes | Yes | No |
| iPhone-only (`UIDeviceFamily = [1]`) | Instagram, Calculator, Banking, 3rd-party IPAs | Native full-screen iPhone scene (no iPad 1x/2x black bezel) | No (opt-in override only) | Optional (width ≈ iPhone X!) | **Never** |
| Portrait-locked / Full-screen games | Games, Media players | Native full-screen, honors app orientation | No | No | **Never** |
| Protected system / hardware apps | **Settings**, **Phone**, **Camera**, **Clock** | Native iPhone X layout & identity | Block (allow only after testing) | Block for Camera/Phone | **Never** |

2. **Eliminate broken iPad compatibility framing:**
   - When an iPhone-only app runs full-screen under Medusa, suppress iPad's scaled 1x/2x zoom window chrome so the app occupies the full `munch` screen cleanly with its native iPhone X scene size.
   - If an iPhone-only app is opened while SpringBoard is in landscape and only supports portrait, cleanly rotate the display or keep it upright rather than stretching it sideways.
3. **Optional safe Slide Over mode for iPhone-only apps:**
   - Because Slide Over width (`~320–375` pt) closely matches an iPhone X's portrait width, allow user opt-in per app via plist while defaulting untested apps to full-screen.
4. **Touch & safe-area integrity:**
   - Verify touch coordinate mapping (`convertPoint:`) in Slide Over and Split View under `fbscale=2` and `fbwidth=1080` so taps never drift from visual buttons.
   - Confirm `Settings` → General → About still displays **iPhone X**.

**Exit criteria:** Settings reports iPhone X; Phone, Camera (`cam_bigout=1`), Calculator, and tested 3rd-party iPhone-only IPAs launch cleanly full-screen with accurate touch and no crashes/bezels; universal apps run in Split View and Slide Over.

---

### Phase 6 — Packaging, Asset & Memory Hardening
1. **Verify `userland/build.sh` packaging:** Confirm `libhakios.ipad.dylib` is copied in both RAM-only and `DSU=1` builds, and verify `root/etc/inject.conf` stays below 4095 bytes.
2. **Verify `sysimage/select-system.py`:** Add only minimal missing resource paths (if Phase 0 found any) while keeping the RAM image within `munch`'s budget.
3. **Stress-test memory & thermals:** Run two heavy universal apps side-by-side (e.g., Safari + Files, Maps + Notes), check kernel/Jetsam logs via `usb_syslog=1`, and ensure SpringBoard recovers cleanly from low-memory kills.
4. **Boot-arg documentation:** Update [docs/boot-args.md](file:///C:/Users/patpa/.gemini/antigravity/worktrees/Hakios16/radiant_bolt_beams_02h05/docs/boot-args.md) with `ipad_ui`, `ipad_status`, `ipad_dock`, `ipad_medusa`, and `ipad_debug`.

---

### Phase 7 — Verification Matrix & Rollback

| Test Case | Flag State | Pass Condition |
|---|---|---|
| Baseline regression | `ipad_ui=0` | Identical to `04da82b7` (Wi-Fi, hotspot, cellular icon, battery, Settings = iPhone X, Camera, Audio, Touch) |
| Status Bar standalone | `ipad_status=1` | iPad bar renders; cellular/carrier/battery hooks intact; NC/CC pulls work; no punch-hole overlap |
| Floating Dock standalone | `ipad_dock=1` | Dock visible on Home & inside apps; recents + pinned fit in portrait & landscape; grid inset clean |
| Medusa standalone | `ipad_medusa=1` | 3-dot menu, Split View, Slide Over functional (no hangs) |
| Combined stack | `ipad_ui=1` (with `fbscale=2`) | All 3 features interoperate smoothly across portrait ↔ landscape |
| iPhone-only apps | `ipad_ui=1` | Settings shows iPhone X; Phone, Camera, Calculator, 2+ 3rd-party IPAs, 1 landscape game work cleanly |
| Passcode & Lock Screen | `ipad_ui=1 munch_passcode=1` | Lock screen, passcode unlock, and wake/sleep do not break dock/status/medusa state |
| Stability & Memory | `ipad_ui=1 ca_frames=1` | 10+ app switches, 2 heavy apps side-by-side, orientation toggles, no compositor hang/watchdog abort |
| Rollback | Remove `ipad_ui=1` | Stock iPhone X UI restored immediately with zero storage changes |

---

## 4. Key Open Questions Before Starting Phase 0/1
1. **Default display scale:** Do you want to target `fbscale=2` (`540×1200` pt — best for Split View usability) or keep `3x` (`360×800` / `375×812` pt — sharper stock iPhone proportions)?
2. **iPhone-only apps in Slide Over:** Should iPhone-only apps default to **strict full-screen only** (safest), or allow **Slide Over** by default with an opt-out list?
3. **Home screen rotation:** Enable portrait ↔ landscape rotation automatically with `ipad_dock=1` / `ipad_ui=1`?
4. **Execution approach:** Should Phase 1 live inside a standalone repo library (`userland/src/inject_sb_ipad.c` → `/redwood/lib/libhakios.ipad.dylib`, zero jailbreak dependency), or as a `/var/jb` ElleKit tweak? *(Recommended: standalone `libhakios.ipad.dylib` loaded from `inject_sb.c` so it works on non-`JB=1` images too.)*
