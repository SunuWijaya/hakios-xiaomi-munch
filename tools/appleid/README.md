# Apple ID and App Store (`APPLEID=1` + local `sapd`) on POCO F4 (munch)

This guide covers the Apple ID, iCloud and App Store layer on POCO F4 (`munch`, iOS 16.5, RAM-only),
its FairPlay credential import/forget endpoints, the on-device NAC (Absinthe) signer `munch_nacd`,
and the on-device FairPlay SAP (Mescal) signer (`sapd`). For munch builds and kit assembly the layer
is **on by default** (`APPLEID=1`).

## Components

| Component | Source / License | Role |
| --- | --- | --- |
| `userland/src/appleid/munch_*16.m` | Ported from `buhuo666/xiaomi-pad5-nabu-ipad-os` (MIT) | iOS 16.5 hooks for `akd`, `accountsd`, `AppStore`, `appstored`, `amsaccountsd`, `amsengagementd`, `apsd`, `cloudd`, and Keychain |
| `userland/src/munch_anisetted.mm` | Ported from `GIT-LINCC/nx789j-hakios-ios26` (MPL-2.0); FairPlay watcher/import/forget portions are GPL-3.0-or-later from tiann/iDroid PR #4065 via the AppleID fork | On-device Anisette daemon (`127.0.0.1:6969`, built over `mbedTLS` + `apple-auth`, `MUNCH_FAIRPLAY=1` by default); also carries the FairPlay credential store, `/v1/fairplay/{status,import,forget,scan,decrypt}` HTTP API, watcher and `/var/log/munch_fpdec.log` summary log (helpers in `fairplay_api.h`) |
| `userland/src/fpdec/` (`redwood_fpdec.c`, `redwood_fpdec.h`, `adhoc_sign.h`, `LICENSE`) | GPL-3.0-or-later, from [tiann/iDroid](https://github.com/tiann/iDroid) PR #4065 (`guest-store`) via the AppleID fork (`q-Mony/iauth`) | Offline FairPlay `cryptid=1` decryptor CLI, installed as `/redwood/bin/munch_fpdec` (its scan/decrypt summaries are written to `/var/log/munch_fpdec.log` by `munch_anisetted`) |
| `userland/src/fairplay_api.h`, `installd` hook portions of `userland/src/appleid/munch_compat16.m` | GPL-3.0-or-later, from tiann/iDroid PR #4065 via the AppleID fork | `fairplay_api.h`: loopback FairPlay query/sanitizer/JSON helpers; `munch_compat16.m`: `installd` `validateSinfWithError:` / `finalizeInstallationWithError:` hooks (plain POSIX sockets, never `NSURLSession`) |
| `userland/src/nacd/` (`munch_nacd.mm`, `LICENSE`) | GPL-3.0-or-later, adapted for munch from the AppleID fork (`q-Mony/iauth`) `src/idroid_nacd.mm`, from [tiann/iDroid](https://github.com/tiann/iDroid) | On-device Absinthe/NAC signer `/redwood/sbin/munch_nacd` on loopback `127.0.0.1:19836` (`/health`, `/absinthe-healthz`, `/absinthe-sign`, `/absinthe`; log `/var/log/munch_nacd.log`); uses Unicorn 2.1.1 (GPL-2.0) + iOSStore (MIT) and fetches/extracts Apple's `AppleAccount_26A434` (~55 MB) on first sign into `/private/var/nabu_auth/nacd` |
| `userland/src/appleid/inject_fairplay.c` | MIT, from `oosexgang/hakios-xnu-kernel` | `libhakios.fairplay.dylib` stand-in inside `fairplayd.H2` so FairPlay MIG calls fail fast instead of hanging App Store bootstrap |
| `tools/sapd/` | MIT, from `oosexgang/hakios-xnu-kernel` (builds against `ipatool` MIT + `Unicorn` GPL-2.0) | Cross-build script for `sapd-ios` (`127.0.0.1:8099/sign`) using `ipatool` v2.7.0 + Unicorn 2.1.4 + Apple's SAP assets |

No prebuilt `sapd` binaries, Apple SAP assets, `AppleAccount_26A434` images, credentials, EFS, or
system images are stored in this repository or in the public kit zip. Build them locally on your
Linux/WSL host (and `munch_nacd` fetches its AppleAccount image on the device itself).

**Naming:** the installed decryptor is `/redwood/bin/munch_fpdec`; `munch_anisetted` writes its scan summaries to
`/var/log/munch_fpdec.log`. `/redwood/...` is munch's existing root-image path prefix (an inherited
name, not a device-codename dependency); the upstream source filenames
`userland/src/fpdec/redwood_fpdec.c` / `.h` and the `.rw_fpdec_*` marker/request names are kept as-is.

## Default flow (kit assembly)

`assemble.bat` (Windows/WSL) or `bash assemble.sh` (Linux) enables the Apple ID layer by default
(`APPLEID=1`) and stages `sapd` into `system.apfs` when a local build is available:

1. On the first assembly with no cached build, `assemble.sh` calls `tools/appleid/ensure-sapd.sh`,
   which checks `${SAPD_DIR:-$HOME/hakios-build/sapd}` for an executable `sapd-ios` and
   `sap-cache/apple-assets-v2/CoreFP`. If either is missing, it runs
   `tools/appleid/setup.sh --sapd-only --bootstrap`.
2. `setup.sh --sapd-only --bootstrap` needs network access and, on Debian/Ubuntu, `sudo`/`apt` when
   host packages are missing. It apt-installs missing `llvm`, `build-essential`, `patch`,
   `pkg-config`, `libplist-dev`, `libssl-dev`, `xz-utils` (plus `curl`, `git`, `python3`, `clang` if
   absent), installs Go, CMake and Ninja into `~/.local/opt` with symlinks in `~/.local/bin` (and a
   `pkg-config` shim into `~/.local/bin` when needed), removes its old `pkg-config` shim, checks
   `pkg-config --exists libplist-2.0` and `libcrypto`, sparse-fetches `theos/sdks`
   `iPhoneOS16.5.sdk`, downloads the iOSToolchain `test-210562a` linker, and builds Procursus `ldid`
   `af86971ae72ec3ed3d0a699107c4e882324c941b` into `~/.local/bin/ldid` when missing. It then runs
   `tools/sapd/build-ios.sh` into `~/hakios-build/sapd`.
3. The result is cached in `~/hakios-build/sapd`; later assemblies reuse it without downloading or
   building again, and nothing is copied into the kit directory or the kit zip. Delete
   `~/hakios-build/sapd` (or pass `--rebuild` to `tools/appleid/setup.sh`) to refresh it.

Environment switches for assembly and `userland/build.sh`:

- `APPLEID=0` opts out of the whole Apple ID layer: no Apple ID dylibs, injection entries,
  `anisetted`/`sapd` launch daemons, `sapd` or `munch_fpdec` are staged. `SAPD_DIR` is cleared and
  ignored when `APPLEID=0`.
- `SAPD_DIR=/path` reuses an existing local `sapd` build (only honored when `APPLEID=1`).
- `SAPD_DIR=` (explicitly empty) skips `sapd` staging even with `APPLEID=1` (advanced/troubleshooting:
  the Apple ID layer is staged without the SAP signer).
- `MUNCH_FAIRPLAY` is compile-time for source builds: `userland/build.sh` passes
  `-DMUNCH_FAIRPLAY=${MUNCH_FAIRPLAY:-1}` when compiling `munch_anisetted`; `MUNCH_FAIRPLAY=0` leaves
  out the FairPlay HTTP endpoints and watcher while the rest of Apple ID still works. Prebuilt kit
  binaries are already built with FairPlay enabled and `PREBUILT=1` does not recompile anything, so
  `MUNCH_FAIRPLAY` has no effect on prebuilt kit assembly (the `APPLEID`/`SAPD_DIR` environment still
  controls staging).

On Windows, switches for `assemble.bat` must be set inside WSL, not with Windows `set`: `assemble.bat` does
not forward Windows environment variables into WSL. For example run
`wsl -e env APPLEID=0 bash /path/to/kit/assemble.sh`, or open a WSL shell and run
`APPLEID=0 bash assemble.sh`.

## Building a kit (`build-kit.sh`)

On a Linux/WSL builder with the Theos SDK and build packages:

```sh
METAL=1 bash devices/munch/kit/build-kit.sh ../kit-out test
```

`build-kit.sh` builds the Apple ID layer (`APPLEID=1 MUNCH_FAIRPLAY=1`) without running the test suite:
it runs `tools/mk-appleid-deps.sh` (mbedTLS + `apple-auth`; idempotent, for both fresh and
`KIT_PREPARED_REF` builds) and `tools/mk-nacd-deps.sh` (Unicorn 2.1.1 + iOSStore for `munch_nacd`,
into `xnu-deps/build/nacd`), compiles the userland including `munch_anisetted`, `/redwood/sbin/munch_nacd`
and `/redwood/bin/munch_fpdec`, and leaves `prebuilt/userland/` with `libhakios.anisette16.dylib`,
`munch_anisetted`, `munch_nacd`, `munch_fpdec` and the `apple-auth-LICENSE` / `mbedtls-LICENSE` /
`nacd-LICENSE` texts (plus `unicorn-LICENSE` / `iosstore-LICENSE` when the fetched trees carry
them). It never fetches or builds `sapd`,
and `tools/make-kit.sh` refuses to package `sapd-ios`, `apple-assets-v2`, `CoreFP*`, `CommerceKit`,
`CommerceCore` or `AppleAccount_26A434`; the kit zip therefore contains no SAP assets, `sapd` or
AppleAccount image. `sapd` is built locally by the
kit's `ensure-sapd.sh`/`assemble.sh` on first assembly, or manually with the steps below.

## Prerequisites for a manual source build (Linux / WSL Ubuntu)

- Existing munch build environment (`xnu-deps/host/bin`, `$HOME/theos/sdks/iPhoneOS16.5.sdk`,
  `$HOME/theos/toolchain/linux/iphone/bin/ld`, `ldid`), or let `tools/appleid/setup.sh --bootstrap`
  install the missing pieces.
- For `tools/sapd/build-ios.sh`: Go 1.25+, CMake, Ninja, `pkg-config`, and `/usr/bin/clang`,
  `clang++`, `llvm-ar`, `llvm-ranlib`, `llvm-install-name-tool`.
- Internet access on the first build to fetch `mbedTLS`, `apple-auth`, `ipatool` v2.7.0, Unicorn
  2.1.4, and Apple's SAP assets.

## Quick setup (recommended)

Run the one-shot setup script from the repository root. It installs Go, CMake, Ninja into `~/.local/opt`
with symlinks in `~/.local/bin`, and a `pkg-config` shim into `~/.local/bin` if missing (no `sudo`), runs
`tools/mk-appleid-deps.sh`, and builds `sapd-ios` + Apple SAP assets into `$HOME/hakios-build/sapd`:

```sh
bash tools/appleid/setup.sh
```

Pass `--sapd-only --bootstrap` to build only `sapd`/SAP assets and bootstrap missing host tools and
the pinned Theos SDK/toolchain/`ldid` (what `ensure-sapd.sh` runs on first kit assembly). Pass
`--rebuild` to force a clean rebuild of both `apple-auth` and `sapd-ios`.

## Manual steps

### Step 1: Build Apple ID static dependencies (once)

From the repository root:

```sh
bash tools/mk-appleid-deps.sh
```

This builds `mbedTLS` 3.6.2 and `apple-auth` 0.1.3 (with `tools/appleid/apple-auth-store-v1-md.patch`) into `xnu-deps/build/appleid/`.

### Step 1b: Build NAC signer static dependencies (once)

From the repository root:

```sh
bash tools/mk-nacd-deps.sh
```

This fetches pinned Unicorn 2.1.1 (`d568885d64c89db5b9a722f0c1bef05aa92f84ca`) and iOSStore
(`9883225cbacb7af257477d009eaa2ef1dda2abba`) into `xnu-deps/build/nacd/src/` and builds
`libunicorn_arm64.a` (strict-W^X mprotect patches for arm64 iOS) and `libipa_nac_ios.a` under
`xnu-deps/build/nacd/prefix/lib/`. It is idempotent; pass `NACD_REBUILD=1` to rebuild. It needs
`cmake`, `ninja`, `llvm-ar`, `llvm-ranlib`, Apple cctools `libtool` (from `xnu-deps/host/bin` or Theos), `git`, `python3`, the `xnu-deps/host/bin` compilers and the Theos SDK.
The script prepends `xnu-deps/host/bin` to `PATH` so the Theos/cctools `libtool` is used instead of a GNU `libtool`; run `xnu-deps/setup.sh` first if `xnu-deps/host/bin/libtool` or `xnu-clang++` is missing.

### Step 2: Build `sapd-ios` and fetch SAP assets (once)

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

### Step 3: Build userland with Apple ID

For munch `APPLEID` defaults to `1`; pass `APPLEID=0` to leave it out:

```sh
export PATH="$PWD/xnu-deps/host/bin:$HOME/theos/toolchain/linux/iphone/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
cd userland

env HAKIOS_DEVICE=munch \
    GL=1 REST=1 METAL=1 \
    bash build.sh
```

What `userland/build.sh` does automatically when `APPLEID=1`:

1. Auto-detects `SAPD_DIR="$HOME/hakios-build/sapd"` if present (pass `SAPD_DIR=` to build without
   `sapd`, or `SAPD_DIR=/custom/path` to override; `APPLEID=0` ignores `SAPD_DIR`).
2. Builds and installs the open-source Apple ID layer: `libhakios.*16.dylib`, `munch_anisetted`,
   `munch_fpdec` at `/redwood/bin/munch_fpdec` (the `fpdec-LICENSE`, `apple-auth-LICENSE` and
   `mbedtls-LICENSE` texts are staged under `/redwood/share/appleid/`), `munch_nacd` at
   `/redwood/sbin/munch_nacd` with `org.munch.nacd.plist` and `nacd-LICENSE`
   (`unicorn-LICENSE`/`iosstore-LICENSE` when the fetched trees carry their license text),
   `libhakios.fairplay.dylib`, and
   `org.munch.anisetted.plist` (and `org.munch.sapd.plist` when `sapd` is staged). `munch_anisetted`
   carries the FairPlay import/forget/scan/decrypt HTTP API (helpers in `fairplay_api.h`) and writes
   `/var/log/munch_fpdec.log`; `munch_compat16` carries the `installd` hooks; `munch_fpdec` is the
   decryptor CLI; `munch_nacd` is the local NAC signer (`127.0.0.1:19836`). A source build needs
   `xnu-deps/build/nacd` from `tools/mk-nacd-deps.sh`.
3. Compiles `munch_anisetted` with `-DMUNCH_FAIRPLAY=${MUNCH_FAIRPLAY:-1}` (override with
   `MUNCH_FAIRPLAY=0` for source builds).
4. Places `/usr/local/sapd` and
   `/usr/local/sapd-home/Library/Caches/ipatool/sap/apple-assets-v2/*` into `system.apfs` when
   `SAPD_DIR` holds `sapd-ios` and `sap-cache/apple-assets-v2`, and tracks `obj/system-sapd` so
   `system.apfs` rebuilds automatically when `sapd` is added or updated.
5. With `PREBUILT=1` (kit assembly), copies the kit's prebuilt Apple ID/FairPlay/NAC binaries
   (`munch_anisetted`, `munch_nacd`, `nacd-LICENSE`, ...) instead of invoking `xnu-clang++` or
   requiring `xnu-deps/build/appleid` or `xnu-deps/build/nacd`.

## On-device NAC signer (`munch_nacd`)

`munch_nacd` is a loopback-only Absinthe/NAC signing daemon for munch (`127.0.0.1:19836`) that
replaces the external macOS relay for Settings Apple ID sign-in. The Apple ID hook in
`userland/src/appleid/munch_appleaccount16.m` posts raw request bytes to `POST /absinthe-sign`
and sends the returned raw signature base64-encoded as `X-MMe-Nas-Qualify`.

- **Endpoints (loopback `127.0.0.1:19836` only):** `GET /health` (JSON status) and
  `GET /absinthe-healthz` (alias); `POST /absinthe-sign` and `POST /absinthe` accept raw request
  bytes (Content-Length aware, no JSON framing) and return HTTP 200 `application/octet-stream`
  raw signature, 503 JSON on failure, 404 elsewhere. CLI: `--port`, `--state-dir`, `--test-once`,
  `--fetch-only` (defaults: port `19836`, state dir `/private/var/nabu_auth/nacd`).
- **State dir and identity:** `/private/var/nabu_auth/nacd`. Identity loading tries
  `<state-dir>/identity.json` (`device_id`, `hardware_hex`) first, then falls back to the munch
  launcher's `/private/var/nabu_auth/adi/state.json` (`device_id`, `hw_hex` treated as
  `hardware_hex`). Synthetic serial/MLB/Wi-Fi MAC/ECID/boot UUID values are derived with
  `seed = hardware_hex + ":" + device_id + ":nac-arm64-v1"`; missing files use the built-in
  defaults. Identities and request/response bytes are never logged.
- **Dependencies:** `tools/mk-nacd-deps.sh` fetches pinned Unicorn 2.1.1 and iOSStore into
  `xnu-deps/build/nacd/src/` and builds `libunicorn_arm64.a` + `libipa_nac_ios.a`; `build-kit.sh`
  runs it before `userland/build.sh` (fresh and prepared worktrees alike), and the result is cached
  in `xnu-deps/build/nacd`. `userland/build.sh` links those archives into `/redwood/sbin/munch_nacd`
  and installs `org.munch.nacd.plist`.
- **First sign and network:** on first use `munch_nacd` downloads and extracts Apple's
  `AppleAccount_26A434` macOS 27.0.1 binary (~55 MB) over HTTP Range via iOSStore from Apple's
  pinned restore archive, verifies SHA-256
  `3ce4f8abcfadbd1728983b7f55b23098ef2ac14a3ea6f821d43e47dd79bbd145` (4,771,992 bytes), and caches
  it at `/private/var/nabu_auth/nacd/AppleAccount_26A434`. It is never bundled in the repository
  or kit zip. A RAM-only boot loses the cache each reboot, so the first sign after every boot
  needs network access (the client allows up to ~120 s for receive; connect/send timeout ~5 s,
  with a ~5 s dead-until backoff if `munch_nacd` is unreachable).
- **External relay still first:** if `/private/var/nabu_auth/nac_signer.conf` (or
  `/private/var/tmp/nabu_nac_signer.conf`) exists, the framed-JSON external `nac_signer.conf`
  relay remains the first choice unchanged; no external macOS relay is required when it is absent.
- **Logs and troubleshooting:** `munch_nacd` writes `/var/log/munch_nacd.log` (backup
  `/var/log/munch_nacd.log.1`); launchd logs to `/dev/console`. Check `curl -s
  http://127.0.0.1:19836/health` (expect `"ok":true` and `signer` `munch_nacd ...`; inspect
  `appleaccount_cached`/`engine_ready`/`session_ready`). In the console, expect `munch_nacd`
  start/ready lines and `NABU AA16 hardware-signing nacd=1 bytes=...` (or `nacd=0` on failure,
  with no signature bytes logged). Use a burner Apple ID for testing.

For private RAM test images with X55 cellular enabled, add your cellular flags and `MUNCH_EFS=1` (never share or commit `MUNCH_EFS=1` images).

## Verifying on the phone (RAM-only)

1. Boot the generated `system.apfs` and `run-payload.bin` into RAM via `fastboot boot` (never flash partitions).
2. `org.munch.anisetted`, `org.munch.nacd` and `org.munch.sapd` (when staged) start automatically via `launchd` and log to `/dev/console`; `munch_nacd` also logs to `/var/log/munch_nacd.log`.
3. Connect to Wi-Fi (or LTE) and open the App Store (or Settings Apple ID sign-in).
4. Check the console log for:
   - `[redwood_anisetted] listening on 127.0.0.1:6969` and `provisioned OK`
   - `munch_nacd` start/ready lines and `NABU AA16 hardware-signing nacd=1 bytes=...` after a sign-in request
   - `sapd: listening on 127.0.0.1:8099` and `sapd: signer ready`
   - `hakios: fairplayd: SERVING com.apple.fairplayd`
   - `sign(... bytes) -> signature ... bytes`

### Manual checks over SSH (optional)

```sh
curl -s http://127.0.0.1:19836/health                 # munch_nacd: ok, signer, appleaccount_cached/engine_ready/session_ready
curl -s http://127.0.0.1:8099/sign                 # expects: POST only
curl -s http://127.0.0.1:6969/v1/fairplay/status   # FairPlay endpoint status (watcher_active, fpdec_bin_present, cred_count)
```

### FairPlay credential import and forget (loopback)

Apps downloaded from the App Store with `cryptid=1` need a per-account 16-byte FairPlay credential
imported into the running system. The endpoints live only on the `127.0.0.1:6969` listener:

```sh
# Status: watcher_active, fpdec_bin_present, cred_count (selector list)
curl -s http://127.0.0.1:6969/v1/fairplay/status

# Import: body is raw 16 bytes, 32 hex characters, or an FPSENR1/FPSENR2 model file (max 8192 bytes);
# selector is <user8>:<key8> (8 hex digits each; placeholder shown, never use a real one in a shell log)
curl -s -X POST --data-binary @cred.bin \
  'http://127.0.0.1:6969/v1/fairplay/import?selector=<user8>:<key8>'

# Same, skipping the immediate decrypt scan after import
curl -s -X POST --data-binary @cred.bin \
  'http://127.0.0.1:6969/v1/fairplay/import?selector=<user8>:<key8>&scan=0'

# Scan already-downloaded apps with the imported credential
curl -s -X POST http://127.0.0.1:6969/v1/fairplay/scan

# Forget all imported credentials and disarm the watcher
curl -s -X POST http://127.0.0.1:6969/v1/fairplay/forget
```

`import` returns `{"import":...,"scan":...}` when the import succeeded and a scan ran (or
`{"import":...}` with `&scan=0` or a failed import); a non-`ok` import does not trigger a scan.
`forget` removes the credential files and the `.rw_fpdec_armed` marker.

**Secrets:** the selector and the credential are account-bound secrets. Never commit, log, paste or
share them (or `cred.bin`), and keep credential files out of git. On device the credential directory
`/private/var/hakios/fairplay` is mode 0700 with files mode 0600; the daemon never logs credential
bytes or selectors. A RAM-only boot forgets imported credentials and decrypted apps, so import again
after each boot. Obtaining the 16-byte credential is a separate, external step (for example from your
own Apple account on hardware with a Secure Enclave); it cannot be generated on munch.

To run `sapd` manually in the foreground:

```sh
launchctl unload /System/Library/LaunchDaemons/org.munch.sapd.plist 2>/dev/null || killall sapd 2>/dev/null
/usr/local/sapd
```

## Notes

- Use a secondary/burner Apple ID for testing rather than your primary account.
- If `sapd` logs `warning: initial signer setup failed (will retry on first request)` before Wi-Fi connects, that is expected; the first `/sign` request retries the SAP handshake automatically.
- If Apple returns HTTP `429` after repeated App Store restarts, wait ~15 minutes for the rate limit to clear.
- `ensure-sapd.sh` needs network access and Linux host build packages; `assemble.sh` with `APPLEID=0`
  (or `SAPD_DIR=`) assembles without `sapd`.
