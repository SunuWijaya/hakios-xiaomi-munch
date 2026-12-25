#!/usr/bin/env bash
# Build local Apple ID (mbedTLS + apple-auth) and sapd (ipatool + Unicorn + Apple SAP assets)
# dependencies on Linux/WSL. Nothing fetched or built here is committed. --bootstrap may use sudo apt-get
# for missing host packages.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
LOCAL_OPT=${LOCAL_OPT:-"$HOME/.local/opt"}
LOCAL_BIN=${LOCAL_BIN:-"$HOME/.local/bin"}
THEOS_DIR=${THEOS:-"$HOME/theos"}
SDK=${SDK:-"$THEOS_DIR/sdks/iPhoneOS16.5.sdk"}
LD64=${LD64:-"$THEOS_DIR/toolchain/linux/iphone/bin/ld"}
SAPD_DIR=${SAPD_DIR:-"$HOME/hakios-build/sapd"}
GO_VER=${GO_VER:-1.27.5}
CMAKE_VER=${CMAKE_VER:-3.31.6}
NINJA_VER=${NINJA_VER:-1.12.1}
REBUILD=0
SAPD_ONLY=0
BOOTSTRAP=0

usage() {
	cat <<EOF
Usage: bash tools/appleid/setup.sh [--rebuild] [--sapd-only] [--bootstrap] [--help]

Prepares the local host build dependencies for APPLEID=1 and sapd:
  1. Installs Go >= 1.25, CMake, Ninja, and a pkg-config shim into ~/.local if missing (Linux x86_64).
  2. Runs tools/mk-appleid-deps.sh (mbedTLS + apple-auth), skipped with --sapd-only.
  3. Runs tools/sapd/build-ios.sh into \$SAPD_DIR (default: $HOME/hakios-build/sapd).

Options:
  --rebuild     Rebuild appleid deps and sapd-ios even if outputs already exist
                (with --sapd-only, only sapd-ios is rebuilt).
  --sapd-only   Skip the apple-auth/mbedTLS static deps step and only build sapd-ios + SAP assets.
  --bootstrap   Install missing host build packages with apt (llvm, build-essential, patch, pkg-config,
                libplist-dev, libssl-dev, xz-utils, plus curl/git/python3/clang if absent), download/install
                missing Go, CMake, Ninja, the pinned Theos iPhoneOS16.5 SDK, iOSToolchain linker, and ldid
                into ~/.local and ~/theos (Linux x86_64), then check host tools, SDK, and LD64.
  --help        Show this message.

Environment overrides:
  THEOS, SDK, LD64, SAPD_DIR, GO_VER, CMAKE_VER, NINJA_VER, JOBS
EOF
}

for arg in "$@"; do
	case "$arg" in
		--rebuild) REBUILD=1 ;;
		--sapd-only) SAPD_ONLY=1 ;;
		--bootstrap) BOOTSTRAP=1 ;;
		-h|--help) usage; exit 0 ;;
		*) echo "setup.sh: unknown option: $arg" >&2; usage >&2; exit 2 ;;
	esac
done

mkdir -p "$LOCAL_OPT" "$LOCAL_BIN"
# Keep /usr/bin before Theos so host gcc finds Linux /usr/bin/ld while ldid is still on PATH.
export PATH="$LOCAL_BIN:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$THEOS_DIR/toolchain/linux/iphone/bin"

need_host_tool() {
	command -v "$1" >/dev/null 2>&1 || {
		echo "setup.sh: missing required tool '$1' on PATH" >&2
		exit 1
	}
}

# Our minimal pkg-config shim: match the marker line or the old unmarked shim content.
pkg_config_shim() {
	[ -f "$1" ] && grep -qF -e 'hakios pkg-config shim' -e '--version) echo 0.29.2' "$1" 2>/dev/null
}

add_apt_pkg() {
	local p
	for p in "${apt_packages[@]+"${apt_packages[@]}"}"; do
		[ "$p" = "$1" ] && return 0
	done
	apt_packages+=("$1")
}

install_apt_packages() {
	local pkgs=("$@")
	local hint="sudo apt-get update -qq && sudo apt-get install -y ${pkgs[*]}"
	echo "setup.sh: installing missing host packages with apt: ${pkgs[*]} (sudo may ask for your password)"
	if ! command -v apt-get >/dev/null 2>&1; then
		echo "setup.sh: apt-get is not available to install: ${pkgs[*]}" >&2
		echo "setup.sh: on Debian/Ubuntu run: $hint" >&2
		exit 1
	fi
	local apt=(apt-get)
	if [ "$(id -u)" != 0 ]; then
		if ! command -v sudo >/dev/null 2>&1; then
			echo "setup.sh: missing host packages: ${pkgs[*]} (root or sudo needed to install them)" >&2
			echo "setup.sh: run: $hint" >&2
			exit 1
		fi
		apt=(sudo apt-get)
	fi
	if ! { "${apt[@]}" update -qq && "${apt[@]}" install -y -qq "${pkgs[@]}" >/dev/null; }; then
		echo "setup.sh: apt-get could not install: ${pkgs[*]}" >&2
		echo "setup.sh: install them manually: $hint" >&2
		exit 1
	fi
}

bootstrap_apt_prereqs() {
	# A minimal pkg-config shim left by an earlier non-bootstrap run would shadow the real one and
	# make the ldid build fail on plist/plist.h: remove it before checking for pkg-config.
	if pkg_config_shim "$LOCAL_BIN/pkg-config"; then
		echo "setup.sh: removing the old pkg-config shim at $LOCAL_BIN/pkg-config"
		rm -f "$LOCAL_BIN/pkg-config"
	fi
	apt_packages=()
	command -v curl >/dev/null 2>&1 || add_apt_pkg curl
	command -v tar >/dev/null 2>&1 || add_apt_pkg tar
	command -v python3 >/dev/null 2>&1 || add_apt_pkg python3
	command -v clang >/dev/null 2>&1 || add_apt_pkg clang
	command -v clang++ >/dev/null 2>&1 || add_apt_pkg clang
	command -v git >/dev/null 2>&1 || add_apt_pkg git
	for t in llvm-ar llvm-ranlib llvm-install-name-tool; do
		command -v "$t" >/dev/null 2>&1 || add_apt_pkg llvm
	done
	command -v patch >/dev/null 2>&1 || add_apt_pkg patch
	if ! command -v make >/dev/null 2>&1 || ! command -v g++ >/dev/null 2>&1; then
		add_apt_pkg build-essential
	fi
	command -v xz >/dev/null 2>&1 || add_apt_pkg xz-utils
	if ! command -v pkg-config >/dev/null 2>&1; then
		# Real pkg-config (not the stub) is needed for libplist and libcrypto.
		add_apt_pkg pkg-config
		add_apt_pkg libplist-dev
		add_apt_pkg libssl-dev
	else
		pkg-config --exists libplist-2.0 2>/dev/null || add_apt_pkg libplist-dev
		pkg-config --exists libcrypto 2>/dev/null || add_apt_pkg libssl-dev
	fi
	if [ "${#apt_packages[@]}" -gt 0 ]; then
		install_apt_packages "${apt_packages[@]}"
	fi
}

verify_bootstrap_prereqs() {
	local t
	local missing=()
	for t in curl tar python3 clang clang++ llvm-ar llvm-ranlib llvm-install-name-tool git make g++ patch xz pkg-config; do
		command -v "$t" >/dev/null 2>&1 || missing+=("$t")
	done
	if [ "${#missing[@]}" -gt 0 ]; then
		echo "setup.sh: missing required host tools after bootstrap: ${missing[*]}" >&2
		echo "setup.sh: install them with: sudo apt-get install -y clang llvm build-essential patch pkg-config libplist-dev libssl-dev xz-utils curl git python3" >&2
		exit 1
	fi
	pkg-config --exists libplist-2.0 2>/dev/null || {
		echo "setup.sh: pkg-config cannot find libplist-2.0; install libplist-dev" >&2
		exit 1
	}
	pkg-config --exists libcrypto 2>/dev/null || {
		echo "setup.sh: pkg-config cannot find libcrypto; install libssl-dev" >&2
		exit 1
	}
}

ARCH=$(uname -m)

if [ "$BOOTSTRAP" = 0 ]; then
	for t in curl tar patch python3 clang clang++ llvm-ar llvm-ranlib llvm-install-name-tool ldid; do
		need_host_tool "$t"
	done
	[ -d "$SDK/System/Library/Frameworks" ] || { echo "setup.sh: missing iPhoneOS 16.5 SDK at $SDK" >&2; exit 1; }
	[ -x "$LD64" ] || { echo "setup.sh: missing cctools ld64 at $LD64" >&2; exit 1; }
else
	bootstrap_apt_prereqs
	verify_bootstrap_prereqs
fi

if [ "$SAPD_ONLY" = 1 ]; then STEPS=2; else STEPS=3; fi

go_ok() {
	command -v go >/dev/null 2>&1 || return 1
	local ver
	ver=$(go version 2>/dev/null | sed -n 's/.*go\([0-9]*\)\.\([0-9]*\).*/\1 \2/p')
	[ -n "$ver" ] || return 1
	local maj=${ver%% *} min=${ver#* }
	[ "$maj" -gt 1 ] || { [ "$maj" -eq 1 ] && [ "$min" -ge 25 ]; }
}

if ! go_ok; then
	[ "$ARCH" = x86_64 ] || { echo "setup.sh: install Go >= 1.25 for $ARCH manually" >&2; exit 1; }
	echo "[1/$STEPS] Installing Go $GO_VER into $LOCAL_OPT/go..."
	tmp=$(mktemp /tmp/go.XXXXXX.tar.gz)
	curl -fL "https://go.dev/dl/go${GO_VER}.linux-amd64.tar.gz" -o "$tmp"
	rm -rf "$LOCAL_OPT/go"
	tar -C "$LOCAL_OPT" -xzf "$tmp"
	rm -f "$tmp"
	ln -sf "$LOCAL_OPT/go/bin/go" "$LOCAL_BIN/go"
	ln -sf "$LOCAL_OPT/go/bin/gofmt" "$LOCAL_BIN/gofmt"
fi

if ! command -v cmake >/dev/null 2>&1; then
	[ "$ARCH" = x86_64 ] || { echo "setup.sh: install CMake for $ARCH manually" >&2; exit 1; }
	echo "[1/$STEPS] Installing CMake $CMAKE_VER into $LOCAL_OPT/cmake..."
	tmp=$(mktemp /tmp/cmake.XXXXXX.tar.gz)
	curl -fL "https://github.com/Kitware/CMake/releases/download/v${CMAKE_VER}/cmake-${CMAKE_VER}-linux-x86_64.tar.gz" -o "$tmp"
	rm -rf "$LOCAL_OPT/cmake"
	mkdir -p "$LOCAL_OPT/cmake"
	tar -C "$LOCAL_OPT/cmake" --strip-components=1 -xzf "$tmp"
	rm -f "$tmp"
	ln -sf "$LOCAL_OPT/cmake/bin/cmake" "$LOCAL_BIN/cmake"
fi

if ! command -v ninja >/dev/null 2>&1; then
	[ "$ARCH" = x86_64 ] || { echo "setup.sh: install Ninja for $ARCH manually" >&2; exit 1; }
	echo "[1/$STEPS] Installing Ninja $NINJA_VER into $LOCAL_OPT/ninja..."
	tmp=$(mktemp /tmp/ninja.XXXXXX.zip)
	curl -fL "https://github.com/ninja-build/ninja/releases/download/v${NINJA_VER}/ninja-linux.zip" -o "$tmp"
	rm -rf "$LOCAL_OPT/ninja"
	mkdir -p "$LOCAL_OPT/ninja"
	python3 -m zipfile -e "$tmp" "$LOCAL_OPT/ninja"
	chmod +x "$LOCAL_OPT/ninja/ninja"
	rm -f "$tmp"
	ln -sf "$LOCAL_OPT/ninja/ninja" "$LOCAL_BIN/ninja"
fi

if ! command -v pkg-config >/dev/null 2>&1 && ! command -v pkgconf >/dev/null 2>&1; then
	if [ "$BOOTSTRAP" = 1 ]; then
		echo "setup.sh: pkg-config is still missing after bootstrap; install pkg-config" >&2
		exit 1
	fi
	echo "[1/$STEPS] Installing minimal pkg-config shim into $LOCAL_BIN/pkg-config..."
	cat > "$LOCAL_BIN/pkg-config" <<'EOF'
#!/bin/sh
# hakios pkg-config shim
case "$1" in
    --version) echo 0.29.2; exit 0 ;;
esac
exit 1
EOF
	chmod +x "$LOCAL_BIN/pkg-config"
fi

if [ "$BOOTSTRAP" = 1 ]; then
	# Pinned toolchain inputs, same as .github/workflows/kit.yml and dev.yml.
	if [ ! -d "$SDK/System/Library/Frameworks" ]; then
		echo "Bootstrapping Theos iPhoneOS16.5 SDK into $THEOS_DIR/sdks/iPhoneOS16.5.sdk..."
		mkdir -p "$THEOS_DIR/sdks"
		if [ ! -d "$THEOS_DIR/sdk-src/.git" ]; then
			rm -rf "$THEOS_DIR/sdk-src"
			git clone --quiet --filter=blob:none --sparse --depth 1 https://github.com/theos/sdks "$THEOS_DIR/sdk-src" ||
				{ echo "setup.sh: failed to clone theos/sdks (network needed for --bootstrap)" >&2; exit 1; }
		fi
		git -C "$THEOS_DIR/sdk-src" sparse-checkout set iPhoneOS16.5.sdk ||
			{ echo "setup.sh: failed to check out iPhoneOS16.5.sdk from theos/sdks" >&2; exit 1; }
		rm -rf "$THEOS_DIR/sdks/iPhoneOS16.5.sdk"
		ln -s ../sdk-src/iPhoneOS16.5.sdk "$THEOS_DIR/sdks/iPhoneOS16.5.sdk"
	fi

	if [ ! -x "$LD64" ]; then
		[ "$ARCH" = x86_64 ] || { echo "setup.sh: install the iOS toolchain (cctools ld64) for $ARCH manually at $LD64" >&2; exit 1; }
		echo "Bootstrapping iOSToolchain (cctools ld64) into $THEOS_DIR/toolchain/linux/iphone..."
		tc_cache="${XDG_CACHE_HOME:-$HOME/.cache}/hakios-downloads"
		mkdir -p "$tc_cache"
		tc_tar="$tc_cache/iOSToolchain-x86_64.tar.xz"
		if [ ! -s "$tc_tar" ]; then
			tc_part=$(mktemp "$tc_cache/iOSToolchain.XXXXXX") || exit 1
			curl -fL --retry 5 --retry-all-errors -o "$tc_part" \
				https://github.com/L1ghtmann/llvm-project/releases/download/test-210562a/iOSToolchain-x86_64.tar.xz ||
				{ rm -f "$tc_part"; echo "setup.sh: failed to download the iOSToolchain (network needed for --bootstrap)" >&2; exit 1; }
			mv -f "$tc_part" "$tc_tar"
		fi
		tc_tmp=$(mktemp -d "${TMPDIR:-/tmp}/hakios-toolchain.XXXXXX") || exit 1
		tar -xJf "$tc_tar" -C "$tc_tmp" ||
			{ rm -rf "$tc_tmp"; echo "setup.sh: failed to extract $tc_tar" >&2; exit 1; }
		linker=$(find "$tc_tmp" -path '*/bin/ld' -print -quit)
		if [ -z "$linker" ] || [ ! -x "$linker" ]; then
			rm -rf "$tc_tmp"
			echo "setup.sh: iOSToolchain archive has no bin/ld" >&2
			exit 1
		fi
		rm -rf "$THEOS_DIR/toolchain/linux/iphone"
		mkdir -p "$THEOS_DIR/toolchain/linux/iphone"
		mv "$(dirname "$(dirname "$linker")")"/* "$THEOS_DIR/toolchain/linux/iphone/" ||
			{ rm -rf "$tc_tmp"; echo "setup.sh: failed to install the iOSToolchain into $THEOS_DIR/toolchain/linux/iphone" >&2; exit 1; }
		rm -rf "$tc_tmp"
	fi

	if ! command -v ldid >/dev/null 2>&1; then
		echo "Bootstrapping ldid into $LOCAL_BIN/ldid..."
		ldid_src="$LOCAL_OPT/ldid-src"
		ldid_commit=af86971ae72ec3ed3d0a699107c4e882324c941b
		if [ ! -d "$ldid_src/.git" ]; then
			rm -rf "$ldid_src"
			mkdir -p "$ldid_src"
			git -C "$ldid_src" init -q || { echo "setup.sh: failed to initialize $ldid_src" >&2; exit 1; }
		fi
		if ! git -C "$ldid_src" cat-file -e "${ldid_commit}^{commit}" 2>/dev/null; then
			git -C "$ldid_src" fetch --depth 1 https://github.com/ProcursusTeam/ldid.git "$ldid_commit" ||
				{ echo "setup.sh: failed to fetch ProcursusTeam/ldid (network needed for --bootstrap)" >&2; exit 1; }
		fi
		git -C "$ldid_src" checkout -q --detach "$ldid_commit" ||
			{ echo "setup.sh: failed to check out ldid $ldid_commit" >&2; exit 1; }
		make -C "$ldid_src" -j"$(nproc)" ||
			{ echo "setup.sh: failed to build ldid (needs make, g++, pkg-config libplist-2.0 and libcrypto)" >&2; exit 1; }
		install -m 755 "$ldid_src/ldid" "$LOCAL_BIN/ldid" ||
			{ echo "setup.sh: failed to install ldid into $LOCAL_BIN" >&2; exit 1; }
	fi

	for t in ldid; do
		need_host_tool "$t"
	done
	[ -d "$SDK/System/Library/Frameworks" ] || { echo "setup.sh: missing iPhoneOS 16.5 SDK at $SDK" >&2; exit 1; }
	[ -x "$LD64" ] || { echo "setup.sh: missing cctools ld64 at $LD64" >&2; exit 1; }
fi

echo "[1/$STEPS] Host tools ready: $(go version | cut -d' ' -f3), $(cmake --version | head -n1), ninja $(ninja --version)"

AID="$ROOT/xnu-deps/build/appleid"
if [ "$SAPD_ONLY" = 0 ]; then
	if [ "$REBUILD" = 1 ] || [ ! -f "$AID/prefix/lib/libapple_auth.a" ]; then
		echo "[2/$STEPS] Building Apple ID static dependencies (mbedTLS + apple-auth)..."
		(cd "$ROOT" && bash tools/mk-appleid-deps.sh)
	else
		echo "[2/$STEPS] Apple ID static dependencies already present at $AID (use --rebuild to force)"
	fi
	sapd_step=3
else
	sapd_step=2
fi

if [ "$REBUILD" = 1 ] || [ ! -x "$SAPD_DIR/sapd-ios" ] || [ ! -f "$SAPD_DIR/sap-cache/apple-assets-v2/CoreFP" ]; then
	echo "[$sapd_step/$STEPS] Building sapd-ios and fetching Apple SAP assets into $SAPD_DIR..."
	rm -rf "$SAPD_DIR"
	SDK="$SDK" LD64="$LD64" "$ROOT/tools/sapd/build-ios.sh" "$SAPD_DIR"
else
	echo "[$sapd_step/$STEPS] sapd-ios and SAP assets already present at $SAPD_DIR (use --rebuild to force)"
fi

echo ""
echo "Setup complete:"
if [ "$SAPD_ONLY" = 0 ]; then
	echo "  apple-auth : $AID/prefix/lib/libapple_auth.a"
fi
echo "  sapd-ios   : $SAPD_DIR/sapd-ios"
echo "  sap-cache  : $SAPD_DIR/sap-cache/apple-assets-v2"
echo ""
echo "Next, build userland with APPLEID=1 (SAPD_DIR is auto-detected from $SAPD_DIR):"
echo "  cd \"$ROOT/userland\" && env HAKIOS_DEVICE=munch GL=1 REST=1 METAL=1 APPLEID=1 bash build.sh"
