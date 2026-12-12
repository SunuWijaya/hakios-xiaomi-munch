# Apple ID and App Store (`APPLEID=1` + `sapd`) on POCO F4 (munch)

This guide covers building and booting the opt-in `APPLEID=1` userland layer together with the on-device FairPlay SAP (Mescal) signer (`sapd`) on POCO F4 (`munch`, iOS 16.5, RAM-only).

## Components

| Component | Source / License | Role |
| --- | --- | --- |
| `userland/src/appleid/munch_*16.m` | Ported from `buhuo666/xiaomi-pad5-nabu-ipad-os` (MIT) | iOS 16.5 hooks for `akd`, `accountsd`, `AppStore`, `appstored`, `amsaccountsd`, `amsengagementd`, `apsd`, `cloudd`, and Keychain |
| `userland/src/munch_anisetted.mm` | Ported from `GIT-LINCC/nx789j-hakios-ios26` (MPL-2.0) | On-device Anisette daemon (`127.0.0.1:6969`, built over `mbedTLS` + `apple-auth`, `MUNCH_FAIRPLAY=1` by default) |
| `userland/src/appleid/inject_fairplay.c` | MIT, from `oosexgang/hakios-xnu-kernel` | `libhakios.fairplay.dylib` stand-in inside `fairplayd.H2` so FairPlay MIG calls fail fast instead of hanging App Store bootstrap |
| `tools/sapd/` | MIT, from `oosexgang/hakios-xnu-kernel` (builds against `ipatool` MIT + `Unicorn` GPL-2.0) | Cross-build script for `sapd-ios` (`127.0.0.1:8099/sign`) using `ipatool` v2.7.0 + Unicorn 2.1.4 + Apple's SAP assets |

No prebuilt `sapd` binaries, Apple SAP assets, credentials, EFS, or system images are stored in this repository. Build them locally on your Linux/WSL host.

## Prerequisites (Linux / WSL Ubuntu)

- Existing munch build environment (`xnu-deps/host/bin`, `$HOME/theos/sdks/iPhoneOS16.5.sdk`, `$HOME/theos/toolchain/linux/iphone/bin/ld`, `ldid`).
- For `tools/sapd/build-ios.sh`: Go 1.25+, CMake, Ninja, `pkg-config`, and `/usr/bin/clang`, `clang++`, `llvm-ar`, `llvm-ranlib`, `llvm-install-name-tool`.
- Internet access on the first build to fetch `mbedTLS`, `apple-auth`, `ipatool` v2.7.0, Unicorn 2.1.4, and Apple's SAP assets.

## Step 1: Build Apple ID static dependencies (once)

From the repository root:

```sh
bash tools/mk-appleid-deps.sh
```

This builds `mbedTLS` 3.6.2 and `apple-auth` 0.1.3 (with `tools/appleid/apple-auth-store-v1-md.patch`) into `xnu-deps/build/appleid/`.

## Step 2: Build `sapd-ios` and fetch SAP assets (once)

Ensure `/usr/bin` comes before the Theos toolchain directory in `PATH` so host `gcc` uses Linux `/usr/bin/ld` while `ldid` is still found:

```sh
export PATH="$HOME/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$HOME/theos/toolchain/linux/iphone/bin"
export SDK="$HOME/theos/sdks/iPhoneOS16.5.sdk"
export LD64="$HOME/theos/toolchain/linux/iphone/bin/ld"

tools/sapd/build-ios.sh "$HOME/hakios-build/sapd"
```

Verify the output:

```sh
file "$HOME/hakios-build/sapd/sapd-ios"
# Mach-O 64-bit arm64 executable
ls -lh "$HOME/hakios-build/sapd/sap-cache/apple-assets-v2"
# CommerceCore  CommerceKit  CoreFP  CoreFP.icxs
```

Keep `$HOME/hakios-build/sapd` outside the git repository.

## Step 3: Build userland with `APPLEID=1`

```sh
export PATH="$PWD/xnu-deps/host/bin:$HOME/theos/toolchain/linux/iphone/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
cd userland

env HAKIOS_DEVICE=munch \
    GL=1 REST=1 METAL=1 \
    APPLEID=1 \
    bash build.sh
```

What `userland/build.sh` does automatically when `APPLEID=1`:

1. Auto-detects `SAPD_DIR="$HOME/hakios-build/sapd"` if present (pass `SAPD_DIR=` to build without `sapd`, or `SAPD_DIR=/custom/path` to override).
2. Places `/usr/local/sapd` and `/usr/local/sapd-home/Library/Caches/ipatool/sap/apple-assets-v2/*` into `system.apfs` and tracks `obj/system-sapd` so `system.apfs` rebuilds automatically when `sapd` is added or updated.
3. Compiles `munch_anisetted` with `-DMUNCH_FAIRPLAY=1` (override with `MUNCH_FAIRPLAY=0`) and installs `org.munch.anisetted.plist`, `org.munch.sapd.plist`, and `libhakios.fairplay.dylib` (`fairplayd.H2`) into the RAM disk (`root.apfs`).

For private RAM test images with X55 cellular enabled, add your cellular flags and `MUNCH_EFS=1` (never share or commit `MUNCH_EFS=1` images).

## Verifying on the phone (RAM-only)

1. Boot the generated `system.apfs` and `run-payload.bin` into RAM via `fastboot boot` (never flash partitions).
2. Both `org.munch.anisetted` and `org.munch.sapd` start automatically via `launchd` and log to `/dev/console`.
3. Connect to Wi-Fi (or LTE) and open the App Store.
4. Check the console log for:
   - `[redwood_anisetted] listening on 127.0.0.1:6969` and `provisioned OK`
   - `sapd: listening on 127.0.0.1:8099` and `sapd: signer ready`
   - `hakios: fairplayd: SERVING com.apple.fairplayd`
   - `sign(... bytes) -> signature ... bytes`

### Manual checks over SSH (optional)

```sh
curl -s http://127.0.0.1:8099/sign                 # expects: POST only
curl -s http://127.0.0.1:6969/v1/fairplay/status   # FairPlay endpoint status
```

To run `sapd` manually in the foreground:

```sh
launchctl unload /System/Library/LaunchDaemons/org.munch.sapd.plist 2>/dev/null || killall sapd 2>/dev/null
/usr/local/sapd
```

## Notes

- Use a secondary/burner Apple ID for testing rather than your primary account.
- If `sapd` logs `warning: initial signer setup failed (will retry on first request)` before Wi-Fi connects, that is expected; the first `/sign` request retries the SAP handshake automatically.
- If Apple returns HTTP `429` after repeated App Store restarts, wait ~15 minutes for the rate limit to clear.
