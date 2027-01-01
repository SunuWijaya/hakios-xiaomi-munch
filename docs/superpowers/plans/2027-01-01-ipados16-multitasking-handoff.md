# Handoff: iPadOS 16.5 Multitasking UI on Hakios16 (`munch`)

## Repo & Branch State
- **Remote:** `https://github.com/SunuWijaya/hakios-xiaomi-munch.git`
- **Branch:** `Ipados` (tracking `origin/Ipados`; merged from `origin/munch`)
- **Head commit:** `ea60cc1` plus local fixes for switcher controller selection, larger status bar text, and quarter-screen Slide Over window sizing
  - `2777406` — *Add opt-in iPadOS 16.5 multitasking UI for SpringBoard (20F66)*
  - `6b12c6b` — *Regenerate boot-args catalogue for ipad_* flags*
  - `f025071` — *Scope Pad idiom override to Medusa overlay selection*
  - `ea60cc1` — *Use iPadOS switcher modifiers for Split View and Slide Over*
- **Plan file:** `docs/superpowers/plans/2027-01-01-ipados16-multitasking-plan.md`

## Design Decision
- Uses the **existing iPhone X (`iPhone10,3`, `20F66`) IPSW** — no iPadOS IPSW is needed because SpringBoard, SpringBoardHome, and UIKitCore already contain the Medusa, Floating Dock, and iPad Status Bar classes.
- Does **not** spoof global `DeviceClass` / `ProductType` (Settings still reports iPhone X; `D22` audio tunings, Camera, telephony, and iPhone-only apps remain untouched). `-[UIDevice userInterfaceIdiom]` is overridden **only inside SpringBoard and only for specific multitasking call sites** (`SBFullScreenSwitcherSceneLiveContentOverlay configureWithWorkspaceEntity:...` for the Medusa-decorated scene controller; `SBMainSwitcherControllerCoordinator _loadContentViewControllerIfNecessaryForWindowScene:` for the iPadOS switcher root modifier), and `-[SBAppSwitcherSettings switcherStyle]` reports grid style so the switcher controller is `SBGridSwitcherViewController`; all other SpringBoard callers and apps still see the iPhone idiom.
- Implemented as a SpringBoard-only dylib (`/redwood/lib/libhakios.ipad.dylib`) loaded via `dlopen()` from `inject_sb.c` only when at least one `ipad_*` boot-arg is nonzero (avoids growing `inject.conf` past 4095 bytes).

## Key Files
- `userland/src/inject_sb_ipad.c` — hooks with strict unslid `20F66` address verification (skips cleanly on mismatch):
  - **Status Bar:** `+[_UIStatusBarVisualProvider_iOS visualProviderSubclassForScreen:visualProviderInfo:]` (`0x189ab487c`) chains through the stock Pad override to `_UIStatusBarVisualProvider_RoundedPad` on rounded displays, with forced-cellular/no-cell variants for modes `2`/`3`. Top padding hooks on `_UIStatusBarVisualProvider_Pad` / `_RoundedPad` `+height` and `+baselineOffset` (`0x189aa81c0`, `0x189aa81f8`, `0x189aab758`, `0x189aab768`) add `ipad_status_pad` points (default `12` when status bar enabled). Status text fonts are enlarged 1.35× via `fontWithSize:` by hooking `_UIStatusBarVisualProvider_Pad` `normalFont` (`0x189aa8250`), `expandedFont` (`0x189aa82c4`), `pillFont` (`0x189aa8338`), `pillSmallFont` (`0x189aa83ac`), `expandedPillFont` (`0x189aa8420`) and `_UIStatusBarVisualProvider_RoundedPad` `pillFont` (`0x189aab78c`) / `pillSmallFont` (`0x189aab800`); `clockFont` derives from `normalFont` so it scales automatically.
  - **Floating Dock:** `+[SBFloatingDockController isFloatingDockSupported]` (`0x1c4a0b7e4`), `-[SBIconController isFloatingDockSupportedForIconManager:]` (`0x1c4bfbb00`), plus optional `SBIconListGridLayoutConfiguration` bottom insets (`0x1c44d964c`, `0x1c4631f90`).
  - **Medusa (Split View & Slide Over):** `-[SBPlatformController medusaCapabilities]` (`0x1c4a11efc`, returns `2`), `-[SBPlatformController isRoundCornerPad]` (`0x1c4be4a48`), `-[SBMainWorkspace isMedusaEnabled]` (`0x1c4a11e60`, returns `YES`), `-[SBAppSwitcherSettings switcherStyle]` (`0x1c4a759b4`, returns grid `2` when raw style is `0` so `_loadContentViewControllerIfNecessaryForWindowScene:` picks `SBGridSwitcherViewController` instead of the deck fallback), and `-[UIDevice userInterfaceIdiom]` (`0x188e7797c`) returning `Pad`/`1` only when called from the overlay configure return address (`0x1c4c20fbc`) or the switcher controller return addresses (`0x1c4e01890` for `SBiPadOSPlatformSwitcherModifier` vs fullscreen root modifier, `0x1c4e01af0` for grid vs deck switcher style, `0x1c4f49e38` for `effectiveSwitcherStyle` grid vs deck modifier class), otherwise forwarding to the original iPhone idiom. `-[SBDisplayItemLayoutAttributesCalculator frameForFloatingAppLayoutInInterfaceOrientation:floatingConfiguration:bounds:]` (`0x1c4cebfdc`) halves the floating/Slide Over frame width and height around its center (~quarter-screen area). Debug logs distinguish `Pad (switcher root)`, `Pad (switcher style)`, `Pad (effective switcher style)`, and `Pad (overlay configure)`.
  - **Home Screen Rotation:** `-[SpringBoard homeScreenRotationStyle]` (`0x1c4a0b640`, returns `2`), `-[SpringBoard homeScreenRotationStyleWantsUIKitRotation]` (`0x1c4a0b620`).
  - **iPhone-only App Guard:** `SBApplication` (`isMedusaCapable` `0x1c4aa4e30`, `supportsMultiWindowLayoutsForSwitcherWindowManagementStyle:displayIdentity:` `0x1c4d39948`) and `SBApplicationInfo` (`wantsFullScreen` `0x1c4a12010`, `supportsMultiwindow` `0x1c4b89f18`). Universal iPad apps explicitly report Medusa-capable / multiwindow support; protected apps (`Preferences`, `mobilephone`, `camera`, `mobiletimer`, `springboard`, `calculator`) and `UIRequiresFullScreen` apps stay full-screen; iPhone-only apps with `AllowSlideOver` report Medusa-capable. Optional overrides in `/var/mobile/Library/Preferences/com.hakios.ipadui.plist` (`ForceFullScreen`, `AllowSplitView`, `AllowSlideOver`, `DockBottomInsetPortrait`, `DockBottomInsetLandscape`, `StatusBarTopPadding`).
- `userland/src/inject_sb.c` — skips `status_bar_fallback_is_split()` when `ipad_status != 0` and loads `libhakios.ipad.dylib` when enabled.
- `userland/build.sh` — compiles `obj/libhakios.ipad.dylib` and copies it to `root/lib/` (`tools/make-kit.sh` packages `userland/obj/*` automatically).
- `docs/boot-args.md`, `configs/boot-args.lst`, `configs/symbols.tsv` — regenerated via `tools/boot-args.py`.

## Boot-Args (all default `0`)
`ipad_ui`, `ipad_status` (`0|1|2|3`), `ipad_status_pad` (extra status bar top padding in points; default `12` when `ipad_status` is enabled, `0..40`), `ipad_dock`, `ipad_medusa`, `ipad_rotate`, `ipad_dock_inset_p`, `ipad_dock_inset_l`, `ipad_debug`.

## Verification Done
- Confirmed all unslid addresses and `medusaCapabilities = 2` via `ipsw class-dump` / `ipsw dyld disass -q` on WSL `~/ipsw/sysimage-20F66/20F66__iPhone10,3_6/dyld_shared_cache_arm64`.
- `inject_sb_ipad.c` compiled cleanly for `arm64-apple-ios16.5` (`-Wall -Wextra -Werror`) and linked with `ld64.lld` (70 KB Mach-O arm64 dylib).
- `inject_sb.c` compiled cleanly (4 pre-existing `object_getClass` warnings).
- Local CI checks passed: `tools/boot-args.py --check`, `tools/boot-args-test.py`, `tools/docs-check.py`, `bash -n userland/build.sh`, plus clang/gcc syntax checks with stub headers and `git diff --check`.
- Follow-up fixes (not yet device-tested; `inject_sb_ipad.c` syntax-checked with clang/gcc stub headers): callsite-scoped UIDevice Pad idiom for Medusa overlay controller selection (avoids iPad-only SpringBoard poster snapshot crash), explicit universal-app multiwindow/Medusa overrides, status bar RoundedPad selection with configurable top padding and 1.35× font scaling, `switcherStyle` grid selection to avoid a deck-controller + iPad-root hybrid, and quarter-screen Slide Over floating frame sizing.

## Open Items / Next Steps
1. **Confirm GitHub CI** on `ea60cc1` plus the latest fixes (`gh` CLI was not installed locally; `provenance-check.py` / `scrub-check.sh` could not run inside WSL against the Windows worktree `.git` path).
2. **Build kit** via GitHub **Actions → `kit` → Run workflow → `Ipados`**.
3. **Boot on Poco F4 (`munch`)** with `ipad_ui=1 ipad_debug=1` in `settings.txt` (optionally add `fbwidth=1080 fbheight=2400 fbscale=2` for `540×1200` pt Split View panes).
4. **Test & collect log** via `fetch-phone-log.bat` (while iOS is running, same Wi-Fi, before reboot) or `get-log.bat -Usb`:
   - Check `hakios: ipad:` status line (`status=ok(1,pad=12.0)`, `dock=ok`, `medusa=ok`, `rotate=ok`, `iphone_guard=ok`), plus `hakios: ipad: status bar visual provider -> _UIStatusBarVisualProvider_RoundedPad`, `hakios: ipad: switcherStyle 0 -> 2 (grid)`, and `UIDevice userInterfaceIdiom -> Pad (switcher root)` / `Pad (overlay configure)` when `ipad_debug=1`.
   - Check Split View / Slide Over in universal apps (Safari, Notes, Files, Mail) via the top-center **`•••`** menu, Floating Dock drag, and App Switcher.
   - Verify Settings still shows **iPhone X**, and Phone/Camera/iPhone-only apps stay full-screen with accurate touch.
5. **Expected follow-up tuning from real logs:** tune `ipad_status_pad` (or `StatusBarTopPadding`) if the clock/battery still touch the top edge or sit too low, Floating Dock bottom insets / item count in portrait, `SBMedusaSettings` / 3-dot hit area, Slide Over window scale if a different size than half-width/half-height is preferred, and verifying whether any non-code UI assets are missing from the iPhone X IPSW.
