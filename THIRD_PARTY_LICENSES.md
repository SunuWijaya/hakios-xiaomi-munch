# Third-party licenses

Every third-party component HakiOS redistributes or fetches at build time, with its origin,
license, and status. Where "origin uncertain" or "to verify" is written, the item is **not**
asserted to be cleared for redistribution; treat it as pending review (see `COMPLIANCE.md`).

This supersedes the summary in `NOTICE`, which stays as the short, canonical list.

## Redistributed in this repository

| Component | Path | Origin | License | Notes |
|---|---|---|---|---|
| XNU modifications | `xnu/hakios.patch`, `xnu/files/`, `drivers/` | derivative of Apple XNU | APSL 2.0 (`LICENSE.APSL`) | base tag `xnu-8796.121.2`, fetched by `xnu/apply.sh` |
| libdeflate | `xnu/files/bsd/miscfs/apfs/libdeflate/` | Eric Biggers | MIT | see its `COPYING` |
| libzbitmap | `xnu/files/bsd/miscfs/apfs/libzbitmap/`, `xnu-deps/build/lzbitmap/` | Corellium LLC (port of eafer/libzbitmap) | GPL-2.0+ OR MIT | used under MIT |
| LinuxKPI / Linux headers | `wifi/lx/include/linux/`, `wifi/lx/include/net/` | Linux / FreeBSD LinuxKPI | GPL-2.0 (Linux) / BSD-2-Clause (FreeBSD) | small compatibility headers; see each file's notice |
| Linux DRM shim | `tools/mesa/hakios-drm/`, `xf86drm.h` | Linux / X.Org | MIT | build-time shim for Mesa |
| Mesa patches | `tools/mesa/*.patch` (`turnip-darwin.patch` among them) | changes to Mesa, HakiOS | MIT (Mesa's terms for the files they change) | patches only; Mesa itself is fetched |
| AdrenoMetal patch | `tools/m2v/adrenometal-ios16.patch` | changes to UniXNU/AdrenoMetal, HakiOS | MIT, Copyright (c) 2026 NativeMetal contributors | patch only; the source is fetched. `tools/m2v/ios16-compat.h` is our own, MIT |
| metal2vulkan patch | `tools/m2v/metal2vulkan-hakios.patch` | changes to steelbrain/metal2vulkan, HakiOS | GPL-2.0-or-later OR LGPL-3.0-or-later, as the code it changes; **not MIT** | patch only, and its context lines are their code. The file carries no notice of its own: **to verify** that this is enough |
| The window server's Metal plug-in | `userland/src/HakiosMetalCA.m` | begun from vcvkk's `userland/src/HakiosMetal.m` (github.com/vcvkk/darwin-redwood, branch hakios-workspace, at eb9fdf5), with this tree's changes | **to verify**: that repository states no license (read 2026-11-04); this tree's changes are MIT | not in `prebuilt/` |
| AIR / Metal-library tooling | `tools/mesa/air/` | HakiOS (Darwin on redwood contributors) | MIT | our own; LLVM bitcode layout is a published format |
| mkbootimg.py | `devices/redwood/prebuilt/mkbootimg.py` | Android Open Source Project | Apache-2.0 | |
| Mu-Silicium / Project Mu derived files | `devices/redwood/uefi/` | Project Silicium, Microsoft, contributors | BSD-2-Clause-Patent; some GPL-2.0+ OR MIT | derived parts keep upstream license |
| Qualcomm/Xiaomi UEFI driver binaries | `devices/redwood/uefi/files/Binaries/` | Qualcomm / Xiaomi (from device `xbl.img`) | vendor's — **to verify** | needed only to rebuild UEFI; removable, re-extract with UEFIReader |
| FocalTech touch firmware header | `drivers/input/hakios.focaltech_fw.h` | FocalTech (device firmware blob) | vendor's — **to verify** | candidate to move to pull-from-device |
| Apple host headers (build only) | `xnu-deps/hostinc/mach-o/`, `.../mach/` | Apple (open-source cctools/xnu headers) | APSL 2.0 | host-side Mach-O headers for the cross build |
| Redmi K90 port's IR tool and code tables | `userland/src/irtool.c`, `ir_codes.h`, `ir_ac.h`, `ir_db.h`, `ir_flipper.h` | OOSEX GANG (github.com/iola1999/hackios-xnu-userland, branch k90-port), via xiongnemo/hakios-alioth 4856a66c; `ir_db.h` carries codes from IRext and Flipper-IRDB | MIT (OOSEX GANG; IRext: MIT, Copyright (c) 2019 IRext); Flipper-IRDB codes: CC0-1.0 | ported to `/dev/hakios-ir`; each file keeps its copyright line |
| Pre-built kernel & user space | `prebuilt/` | built from this repo | APSL 2.0 / MIT (as source) | reproducible from source here |
| Apple ID iOS 16.5 hooks | `userland/src/appleid/munch_*16.m`, `nabu_common_auth_policy.h` | [buhuo666/xiaomi-pad5-nabu-ipad-os](https://github.com/buhuo666/xiaomi-pad5-nabu-ipad-os) | MIT | see `userland/src/appleid/LICENSE.nabu` |
| On-device Anisette daemon (`munch_anisetted`) | `userland/src/munch_anisetted.mm`, `userland/src/redwood_anisette_util.h`, `tools/appleid/apple-auth-store-v1-md.patch` | [GIT-LINCC/nx789j-hakios-ios26](https://github.com/GIT-LINCC/nx789j-hakios-ios26) (`redwood_anisetted`) | MPL-2.0; the FairPlay watcher/import/forget portions are GPL-3.0-or-later (row below) | adapted for munch; built by default for munch (`APPLEID=1`); statically links apple-auth v0.1.3 (MIT) and mbedTLS v3.6.2 (Apache-2.0); source builds and public kits stage `apple-auth-LICENSE` and `mbedtls-LICENSE` under `/redwood/share/appleid/` |
| FairPlay decryptor (`fpdec`, installed as `/redwood/bin/munch_fpdec`) | `userland/src/fpdec/` (`redwood_fpdec.c`, `redwood_fpdec.h`, `adhoc_sign.h`, `LICENSE`) | [tiann/iDroid](https://github.com/tiann/iDroid) PR #4065 (`guest-store`, by CHENG6633 / dgscyg), via the AppleID fork (`q-Mony/iauth`, branch `AppleID`) | GPL-3.0-or-later (`userland/src/fpdec/LICENSE`, staged as `/redwood/share/appleid/fpdec-LICENSE`) | vendored source built locally into `/redwood/bin/munch_fpdec` (log `/var/log/munch_fpdec.log`); upstream source filenames and `.rw_fpdec_*` names kept; the repository carries **source only**, while source builds and public kits compile it locally and ship its license text plus the GPL source archive; no `sapd-ios`, Apple SAP assets or credentials redistributed |
| FairPlay watcher, import/forget API and `installd` hooks | `userland/src/fairplay_api.h`, FairPlay portions of `userland/src/munch_anisetted.mm`, `installd` hook portions of `userland/src/appleid/munch_compat16.m` | same as above: [tiann/iDroid](https://github.com/tiann/iDroid) PR #4065 (`guest-store`) via `q-Mony/iauth` AppleID fork | GPL-3.0-or-later | adapted for munch (iOS 16.5 arm64, plain POSIX loopback sockets, no `NSURLSession`); the repository carries GPL source only, while images and public kits built from it stage the license texts above and include the GPL source in the kit's `source/` archive; no Apple SAP assets or credentials here |
| On-device NAC signer (`munch_nacd`) | `userland/src/nacd/` (`munch_nacd.mm`, `LICENSE`) | adapted for munch from the AppleID fork (`q-Mony/iauth`, `dev.idroid.ext.appleauth`) `src/idroid_nacd.mm`, itself from [tiann/iDroid](https://github.com/tiann/iDroid) | GPL-3.0-or-later (`userland/src/nacd/LICENSE`, staged as `/redwood/share/appleid/nacd-LICENSE`) | vendored source built locally into `/redwood/sbin/munch_nacd` (loopback Absinthe/NAC signer on `127.0.0.1:19836`, log `/var/log/munch_nacd.log`); the repository carries its GPL source and source builds/public kits compile it locally (kit `source/` archive carries the matching source with the binary); statically links Unicorn 2.1.1 (GPL-2.0) and iOSStore (MIT), both fetched and built locally by `tools/mk-nacd-deps.sh`; no AppleAccount binary is in the repository or kit zip |
| FairPlay stand-in and `sapd` build wrapper | `userland/src/appleid/inject_fairplay.c`, `tools/sapd/` | [oosexgang/hakios-xnu-kernel](https://github.com/oosexgang/hakios-xnu-kernel) | MIT | wrapper & build script only; `sapd-ios` is built locally into `~/hakios-build/sapd` on first kit assembly (or by hand), never shipped in the repository or the public kit zip; no prebuilt binaries or Apple files |

## Fetched at build time, never committed

| Component | Fetched by | Origin | License |
|---|---|---|---|
| Darwin userland 16.5 IPSW (user space of the system image) | `sysimage/unpack.sh` | Apple | Apple's — user supplies, user's own copy |
| iPhoneOS 16.5 SDK | `xnu-deps/setup.sh` (github.com/theos/sdks), or `tools/appleid/setup.sh --bootstrap` (sparse checkout) | Apple (headers) via theos | Apple's / theos |
| iOSToolchain linker (cctools `ld64`, `--bootstrap`) | `tools/appleid/setup.sh --bootstrap` (`L1ghtmann/llvm-project` release `test-210562a`) | L1ghtmann / LLVM contributors | its own license; fetched locally on the host, never committed |
| Procursus `ldid` (`--bootstrap`, commit `af86971`) | `tools/appleid/setup.sh --bootstrap` (`ProcursusTeam/ldid`) | Procursus team | its own license (see its `COPYING`); built locally on the host, never committed |
| Apple open sources (AvailabilityVersions, libdispatch, libpthread, cctools, bootstrap_cmds) | `xnu-deps/setup.sh` | Apple | APSL 2.0 |
| MacOSX13.3 SDK (Kernel.framework DriverKit headers only) | `xnu-deps/setup.sh` | Apple via joseluisq/macosx-sdks | Apple's |
| lzfse | `xnuloader/mkidentity.sh` (when no decoder present) | Apple, github.com/lzfse/lzfse | BSD-3-Clause |
| ath11k (Wi-Fi driver) | `tools/mk-ath11k.sh` | Linux | BSD-3-Clause-Clear |
| Mesa (GL=1 images) | `tools/mk-mesa.sh` | Mesa project | MIT and others |
| Turnip, Mesa's Vulkan driver (TURNIP=1) | `tools/mk-turnip.sh`, in `tools/mk-mesa.sh`'s tree | Mesa project, 25.0.7 | MIT and others |
| hakios-metal (METAL_PLUGIN=ca) | `hakios-metal/` in this tree, `userland/build.sh` | [oosexgang/hakios-metal](https://github.com/oosexgang/hakios-metal) | MIT |
| AdrenoMetal's frontend and bridge (M2V=1) | `tools/mk-m2v.sh`, pinned at `243d63c` | [UniXNU/AdrenoMetal](https://github.com/UniXNU/AdrenoMetal) | MIT, Copyright (c) 2026 NativeMetal contributors |
| metal2vulkan (M2V=1) | `tools/mk-m2v.sh`, pinned at `624bab3`, with AdrenoMetal's 30 patches | [steelbrain/metal2vulkan](https://github.com/steelbrain/metal2vulkan) | `GPL-2.0-or-later OR LGPL-3.0-or-later`, the user's choice (its `LICENSE`) |
| Rust crates of that build (M2V=1) | `cargo`, by `tools/mk-m2v.sh`; `xnu-deps/build/m2v/bridge/Cargo.lock` | crates.io: ash, libc, libloading, sha2 and their dependencies, 34 packages | those read: MIT OR Apache-2.0 (22), MIT (3), ISC (1), Unlicense OR MIT (1); the 7 not found in the local registry (proc-macro2, quote, serde, serde_derive, syn, unicode-ident, windows-link): **to verify** |
| Rust's standard library (M2V=1) | the Rust 1.98 toolchain, target `aarch64-apple-ios` | the Rust project | MIT OR Apache-2.0 |
| QuartzCore's `default.metallib` for the window server's Metal | `tools/ca-metallib.py`, from your own Mac or a later system's IPSW (`CA_QC_METALLIB=`) | Apple | Apple's: user supplies; the result stays on your machine and is never committed |
| Procursus / Sileo packages | `tools/mk-jb.sh` | Procursus team | their own licenses |
| Phone firmware (GPU, Wi-Fi, DSP, modem, haptics, cameras) | `devices/redwood/pull-firmware.sh` | Qualcomm / Xiaomi | vendor's — user's own device |
| apple-auth (APPLEID=1) | `tools/mk-appleid-deps.sh` (v0.1.3) | apple-auth contributors | MIT (license text staged as `apple-auth-LICENSE` under `/redwood/share/appleid/`) |
| mbedTLS (APPLEID=1) | `tools/mk-appleid-deps.sh` (v3.6.2) | Mbed TLS / TrustedFirmware | Apache-2.0 (license text staged as `mbedtls-LICENSE` under `/redwood/share/appleid/`) |
| Unicorn 2.1.1 (used by `munch_nacd`) | `tools/mk-nacd-deps.sh` (pinned `d568885d64c89db5b9a722f0c1bef05aa92f84ca`) | [unicorn-engine/unicorn](https://github.com/unicorn-engine/unicorn) | GPL-2.0 (statically linked into `munch_nacd`; source fetched and built locally into `xnu-deps/build/nacd`, never committed; `munch_nacd` in source builds and public kits is built from this open source, unlike `sapd-ios`; license text staged as `unicorn-LICENSE` when the fetched tree has `COPYING`) |
| iOSStore (used by `munch_nacd`) | `tools/mk-nacd-deps.sh` (pinned `9883225cbacb7af257477d009eaa2ef1dda2abba`) | [WindySha/iOSStore](https://github.com/WindySha/iOSStore) | MIT (core/emu/assets/sap subset fetched and built locally for NAC emulation into `xnu-deps/build/nacd`, never committed; license text staged as `iosstore-LICENSE` when present) |
| AppleAccount_26A434 (used by `munch_nacd` on device) | fetched on the device by `munch_nacd` on first sign via iOSStore from Apple's pinned macOS 27.0.1 (26A434) restore archive (HTTP Range) | Apple | Apple's — extracted on the user's device with SHA-256 (`3ce4f8ab…bbd145`, 4,771,992 bytes) verification into `/private/var/nabu_auth/nacd/AppleAccount_26A434`, never in the repository or the kit zip |
| ipatool (`internal/sap`, used by `sapd`) | `tools/sapd/build-ios.sh` run locally by `tools/appleid/ensure-sapd.sh` / `setup.sh` on first munch kit assembly (`github.com/majd/ipatool/v2@v2.7.0`) | Majd Alfhaily / ipatool contributors | MIT |
| Unicorn CPU emulator (used by `sapd`) | `tools/sapd/build-ios.sh` run locally by `tools/appleid/ensure-sapd.sh` / `setup.sh` (v2.1.4) | [unicorn-engine/unicorn](https://github.com/unicorn-engine/unicorn) | GPL-2.0 (statically linked into `sapd-ios`; build locally only, never redistributed here or in the kit zip) |
| Apple SAP assets (`CommerceKit`, `CommerceCore`, `CoreFP`, `CoreFP.icxs`) | `tools/appleid/ensure-sapd.sh` -> `tools/appleid/setup.sh --sapd-only --bootstrap` -> `tools/sapd/build-ios.sh` via `ipatool` | Apple (`swcdn.apple.com`) | Apple's — fetched locally into `~/hakios-build/sapd` on the build host, never committed, never distributed in the repository or the public kit zip |

## FairPlay decryptor source under `GPL-3.0-or-later`

`userland/src/fpdec/` and the FairPlay portions of `userland/src/munch_anisetted.mm`, `userland/src/fairplay_api.h` and
`userland/src/appleid/munch_compat16.m` are GPL-3.0-or-later. This repository carries their **source only**: it tracks no
`munch_fpdec` or `munch_anisetted` binary, and neither the repository nor the public kit zip carries `sapd-ios`, Apple SAP
assets (`CoreFP`, `CoreFP.icxs`, `CommerceKit`, `CommerceCore`) or FairPlay credentials. Source builds and public kit builds
compile those sources locally into `munch_fpdec` and `munch_anisetted` (statically linking apple-auth MIT and mbedTLS
Apache-2.0); the resulting images and public kits stage `fpdec-LICENSE`, `apple-auth-LICENSE`, `mbedtls-LICENSE` and
`LICENSE.nabu` under `/redwood/share/appleid/`, and the kit's `source/` archive carries the source at the matching commit.
Apple's SAP assets and `sapd` are fetched and built locally by `tools/appleid/ensure-sapd.sh` (via `setup.sh --sapd-only
--bootstrap` and `tools/sapd/build-ios.sh`) on the user's machine, and staged only into that user's own system image.
Whoever distributes a binary built from the GPL-3.0-or-later sources takes on that license's obligations for it.

## NAC signer source under `GPL-3.0-or-later`

`userland/src/nacd/` (`munch_nacd.mm`, `LICENSE`) is GPL-3.0-or-later, adapted for munch from the AppleID fork's
`src/idroid_nacd.mm` (`q-Mony/iauth`, from `tiann/iDroid`). Source builds and public kits compile it locally into
`/redwood/sbin/munch_nacd` (statically linking Unicorn 2.1.1 GPL-2.0 and iOSStore MIT, both fetched by
`tools/mk-nacd-deps.sh`), stage `nacd-LICENSE` (and `unicorn-LICENSE`/`iosstore-LICENSE` when the fetched trees provide
their license texts) under `/redwood/share/appleid/`, and keep the corresponding source in this repository and the kit's
`source/` archive. `munch_nacd` in a kit is therefore built from this open source, unlike `sapd-ios`. `AppleAccount_26A434`
is never bundled: `munch_nacd` fetches and extracts Apple's macOS 27.0.1 binary on the user's own device at first sign,
verifies its SHA-256, and caches it under `/private/var/nabu_auth/nacd/`.

## A binary built with `M2V=1`: to verify

`userland/build.sh TURNIP=1 M2V=1` links `libadreno_metal_bridge.a`, which holds the metal2vulkan runtime (`GPL-2.0-or-later OR
LGPL-3.0-or-later`), statically into the Metal plug-in (`HakiosMetal`) and into `m2v_test`, beside AdrenoMetal's frontend (MIT), the plug-in's
own code and hakios-metal. Whoever distributes such a binary takes on that license's obligations for it, whichever of the two is chosen: under
the LGPL, among others, a recipient's ability to relink against a changed library; under the GPL, the whole binary's source under compatible
terms. What exactly that requires here, and whether the parts in the row above marked **to verify** allow it, is **to verify**, and has not
been settled. Until it is, no such binary is distributed: nothing of it is in `prebuilt/` (`prebuilt/userland` has no `HakiosMetal`), and you
fetch and build it yourself, on your machine. `libvulkan_freedreno.dylib` (Turnip) is a separate library, loaded at run time, under Mesa's terms.

## How to rebuild the inventory

- Tracked non-text/binary files: `git ls-files -z | xargs -0 file --mime-type | grep -v text/`
- License mentions in tracked files: `git grep -li "SPDX-License-Identifier\|GPL\|BSD\|MIT\|APSL\|copyright"`

If a component's origin is uncertain, it is marked **to verify** above and must be treated as not
yet cleared for redistribution until confirmed with its owner.
