#!/bin/bash
# tools/mk-nacd-deps.sh: fetch and cross-build munch_nacd's static dependencies into
# xnu-deps/build/nacd (NACD_DEPS=): Unicorn 2.1.1 aarch64 with strict-W^X mprotect
# patches (arm64 non-PAC iOS) and the MIT iOSStore NAC subset (core/emu/assets/sap).
# Ported from the AppleID fork build_deps.sh sections 4 and 5. Idempotent; pass
# NACD_REBUILD=1 to rebuild. Needs cmake, ninja, llvm-ar, llvm-ranlib, Apple cctools
# libtool (from xnu-deps/host/bin / Theos), git, python3, the xnu-deps host compilers
# and the Theos iPhoneOS16.5 SDK.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
D=${NACD_DEPS:-$ROOT/xnu-deps/build/nacd}
SDK=${THEOS:-$HOME/theos}/sdks/iPhoneOS16.5.sdk
HOST_BIN="$ROOT/xnu-deps/host/bin"
HOST_CC="$HOST_BIN/xnu-clang"
HOST_CXX="$HOST_BIN/xnu-clang++"
IOS_MIN=16.5
# Theos cctools libtool (linked by xnu-deps/setup.sh) must come before GNU libtool.
if [ -d "$HOST_BIN" ]; then
	PATH="$HOST_BIN:$PATH"
	export PATH
fi

UNICORN_URL="https://github.com/unicorn-engine/unicorn.git"
UNICORN_SHA="d568885d64c89db5b9a722f0c1bef05aa92f84ca"
IOSSTORE_URL="https://github.com/WindySha/iOSStore.git"
IOSSTORE_SHA="9883225cbacb7af257477d009eaa2ef1dda2abba"

die() { echo "mk-nacd-deps.sh: $*" >&2; exit 1; }

LIB_U="$D/prefix/lib/libunicorn_arm64.a"
LIB_I="$D/prefix/lib/libipa_nac_ios.a"
if [ "${NACD_REBUILD:-0}" = 1 ]; then
	rm -f "$LIB_U" "$LIB_I"
	rm -rf "$D/obj/ipa_nac"
fi
if [ -f "$LIB_U" ] && [ -f "$LIB_I" ] && [ "${NACD_REBUILD:-0}" != 1 ]; then
	echo "mk-nacd-deps.sh: already built: $LIB_U $LIB_I"
	exit 0
fi

for tool in git cmake ninja llvm-ar llvm-ranlib python3; do
	command -v "$tool" >/dev/null 2>&1 || die "$tool not found on PATH"
done
command -v libtool >/dev/null 2>&1 || die "Apple cctools libtool not found (run xnu-deps/setup.sh; needs $HOST_BIN/libtool)"
if libtool --version 2>&1 | grep -qi 'GNU libtool'; then
	die "found GNU libtool instead of Apple cctools libtool (run xnu-deps/setup.sh so $HOST_BIN/libtool exists)"
fi
[ -x "$HOST_CC" ] || die "host compiler $HOST_CC is missing (run xnu-deps/setup.sh)"
[ -x "$HOST_CXX" ] || die "host compiler $HOST_CXX is missing (run xnu-deps/setup.sh)"
[ -d "$SDK" ] || die "iPhoneOS16.5 SDK not found at $SDK (set THEOS)"
export XNU_SDK_VERSION="$IOS_MIN"
AR=$(command -v llvm-ar)
RANLIB=$(command -v llvm-ranlib)
JOBS=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
mkdir -p "$D/src" "$D/prefix/lib" "$D/prefix/include" "$D/obj/ipa_nac" "$D/build"

fetch_git_sha() {
	local dst="$1" url="$2" sha="$3" label="$4"
	if [ -d "$dst/.git" ] && [ "$(git -C "$dst" rev-parse HEAD 2>/dev/null || true)" = "$sha" ]; then
		echo "==> $label already at $(printf '%.12s' "$sha")"
		return 0
	fi
	echo "==> Fetching $label ($sha)..."
	rm -rf "$dst"
	mkdir -p "$dst"
	git -C "$dst" init -q
	git -C "$dst" remote add origin "$url"
	git -C "$dst" fetch -q --depth 1 origin "$sha"
	git -C "$dst" checkout -q --detach FETCH_HEAD
	[ "$(git -C "$dst" rev-parse HEAD)" = "$sha" ] || die "$label did not check out $sha"
}
fetch_git_sha "$D/src/unicorn" "$UNICORN_URL" "$UNICORN_SHA" "Unicorn"
fetch_git_sha "$D/src/iOSStore" "$IOSSTORE_URL" "$IOSSTORE_SHA" "iOSStore"

# 4. Build Unicorn 2.1.1 (aarch64 target only, pure arm64 non-PAC iOS strict W^X)
# Combine the static archives into libunicorn_arm64.a with llvm-ar rcs.
if [ ! -f "$LIB_U" ] || [ ! -f "$D/prefix/include/unicorn/unicorn.h" ]; then
	echo "==> Building Unicorn 2.1.1 aarch64 (arm64 iOS W^X)..."
	python3 - "$ROOT" "$D" "$SDK" "$JOBS" "$HOST_CC" "$AR" "$RANLIB" <<'PY'
import os, shutil, stat, subprocess, sys, tempfile
from pathlib import Path

root = Path(sys.argv[1])
d = Path(sys.argv[2])
sdk = sys.argv[3]
jobs = sys.argv[4]
host_cc = sys.argv[5]
ar = sys.argv[6]
ranlib = sys.argv[7]
ios_min = "16.5"
prefix = d / "prefix"
build_root = d / "build"
build_root.mkdir(parents=True, exist_ok=True)
src_orig = d / "src" / "unicorn"

def replace_once(path: Path, old: str, new: str, label: str) -> None:
    text = path.read_text(encoding="utf-8")
    n = text.count(old)
    if n != 1:
        raise SystemExit(f"Unicorn patch mismatch ({label}) in {path}: found {n}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")

with tempfile.TemporaryDirectory(prefix="unicorn-ios-arm64-", dir=str(build_root)) as td:
    work = Path(td)
    src = work / "src"
    bld = work / "bld"
    shutil.copytree(src_orig, src, ignore=shutil.ignore_patterns(".git"))

    # Strict W^X mprotect(RW <-> RX) patches for iOS arm64 (no MAP_JIT / SPRR)
    replace_once(
        src / "qemu/include/qemu/osdep.h",
        "#if defined(__APPLE__) && defined(HAVE_PTHREAD_JIT_PROTECT) && (defined(__arm__) || defined(__aarch64__))\n"
        "#define USE_MAP_JIT\n"
        "#endif",
        "#if 0 /* iOS arm64 strict W^X */\n"
        "#define USE_MAP_JIT\n"
        "#endif",
        "osdep.h USE_MAP_JIT",
    )
    ta = src / "qemu/accel/tcg/translate-all.c"
    replace_once(ta, "#define DEFAULT_CODE_GEN_BUFFER_SIZE_1 (1 * GiB)",
                 "#define DEFAULT_CODE_GEN_BUFFER_SIZE_1 (32 * MiB)", "code_gen_buf_size")
    replace_once(ta,
                 "    int prot = PROT_WRITE | PROT_READ | PROT_EXEC;\n"
                 "    int flags = MAP_PRIVATE | MAP_ANONYMOUS;",
                 "    int prot = PROT_WRITE | PROT_READ;\n"
                 "    int flags = MAP_PRIVATE | MAP_ANONYMOUS;", "alloc prot")
    replace_once(ta,
                 "#ifdef HAVE_PTHREAD_JIT_PROTECT\n"
                 "    tb_exec_unlock(cpu->uc);\n"
                 "#endif",
                 "    tb_exec_unlock(cpu->uc);", "tb_gen_code unlock")
    replace_once(ta,
                 "#if defined(__APPLE__) && defined(HAVE_PTHREAD_JIT_PROTECT) && defined(HAVE_SPRR) && (defined(__arm__) || defined(__aarch64__))\n"
                 "static bool tb_exec_is_locked(struct uc_struct *uc)\n"
                 "{\n"
                 "    return uc->current_executable;\n"
                 "}\n"
                 "\n"
                 "static void tb_exec_change(struct uc_struct *uc, bool executable)\n"
                 "{\n"
                 "    assert(uc->current_executable == thread_executable());\n"
                 "    if (uc->current_executable != executable) {\n"
                 "        jit_write_protect(executable);\n"
                 "        uc->current_executable = executable;\n"
                 "        assert(\n"
                 "            executable == thread_executable()\n"
                 "        );\n"
                 "    }\n"
                 "}\n"
                 "#else /* not needed on non-Darwin platforms */",
                 "#if defined(__APPLE__) && (defined(__arm__) || defined(__aarch64__))\n"
                 "static bool tb_exec_is_locked(struct uc_struct *uc)\n"
                 "{\n"
                 "    return uc->current_executable;\n"
                 "}\n"
                 "\n"
                 "static void tb_exec_change(struct uc_struct *uc, bool executable)\n"
                 "{\n"
                 "    if (!uc || !uc->tcg_ctx || !uc->tcg_ctx->initial_buffer || !uc->tcg_ctx->initial_buffer_size) {\n"
                 "        return;\n"
                 "    }\n"
                 "    if (uc->current_executable != executable) {\n"
                 "        int prot = executable ? (PROT_READ | PROT_EXEC) : (PROT_READ | PROT_WRITE);\n"
                 "        if (mprotect(uc->tcg_ctx->initial_buffer, uc->tcg_ctx->initial_buffer_size, prot) == 0) {\n"
                 "            uc->current_executable = executable;\n"
                 "        }\n"
                 "    }\n"
                 "}\n"
                 "#else /* not needed on non-Darwin platforms */",
                 "tb_exec_change")
    replace_once(
        src / "qemu/accel/tcg/cpu-exec.c",
        "    /* See if we can patch the calling TB. */\n"
        "    if (last_tb) {\n"
        "        tb_add_jump(last_tb, tb_exit, tb);\n"
        "    }",
        "    /* See if we can patch the calling TB. */\n"
        "    if (last_tb) {\n"
        "        tb_exec_unlock(cpu->uc);\n"
        "        tb_add_jump(last_tb, tb_exit, tb);\n"
        "    }",
        "cpu-exec.c tb_add_jump unlock",
    )

    wrapper = work / "ios-arm64-clang"
    wrapper.write_text(
        "#!/bin/bash\n"
        "set -eu\n"
        "out=()\n"
        "skip=0\n"
        "for a in \"$@\"; do\n"
        "  if [ \"$skip\" = 1 ]; then skip=0; continue; fi\n"
        "  case \"$a\" in\n"
        "    -m64|-mcx16) continue ;;\n"
        "    -arch) skip=1; continue ;;\n"
        "  esac\n"
        "  out+=(\"$a\")\n"
        "done\n"
        "exec \"$NACD_HOST_CC\" -target arm64-apple-ios${NACD_IOS_MIN} -isysroot \"$IOS_SDK\" \"${out[@]}\"\n",
        encoding="utf-8",
    )
    wrapper.chmod(wrapper.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    env = dict(os.environ, IOS_SDK=sdk, NACD_HOST_CC=host_cc, NACD_IOS_MIN=ios_min,
               XNU_SDK_VERSION=ios_min)
    subprocess.run([
        "cmake", "-S", str(src), "-B", str(bld), "-G", "Ninja",
        "-DCMAKE_BUILD_TYPE=Release",
        "-DCMAKE_SYSTEM_NAME=Darwin",
        f"-DCMAKE_C_COMPILER={wrapper}",
        f"-DCMAKE_AR={ar}",
        f"-DCMAKE_RANLIB={ranlib}",
        "-DBUILD_SHARED_LIBS=OFF",
        "-DUNICORN_BUILD_TESTS=OFF",
        "-DUNICORN_INSTALL=OFF",
        "-DUNICORN_ARCH=aarch64",
    ], env=env, check=True)

    cfg_h = bld / "config-host.h"
    cfg_txt = cfg_h.read_text(encoding="utf-8")
    if "HOST_AARCH64" not in cfg_txt:
        cfg_h.write_text(cfg_txt + "\n#define HOST_AARCH64 1\n", encoding="utf-8")

    subprocess.run(["cmake", "--build", str(bld), "--parallel", jobs], env=env, check=True)

    archives = [
        bld / "libunicorn-static.a",
        bld / "libunicorn-common.a",
        bld / "libaarch64-softmmu.a",
    ]
    for archive in archives:
        if not archive.is_file():
            raise SystemExit(f"Unicorn archive missing after build: {archive}")
    merge = work / "merge"
    merge.mkdir()
    objs = []
    for i, archive in enumerate(archives):
        sub = merge / f"a{i}"
        sub.mkdir()
        subprocess.run([ar, "x", str(archive)], cwd=str(sub), check=True)
        for member in sorted(sub.iterdir()):
            if member.is_file():
                renamed = sub / f"a{i}_{member.name}"
                member.rename(renamed)
                objs.append(str(renamed))
    if not objs:
        raise SystemExit("no objects extracted from Unicorn archives")
    out_lib = prefix / "lib" / "libunicorn_arm64.a"
    out_lib.parent.mkdir(parents=True, exist_ok=True)
    if out_lib.exists():
        out_lib.unlink()
    subprocess.run([ar, "rcs", str(out_lib), *objs], check=True)
    inc_dst = prefix / "include" / "unicorn"
    if inc_dst.exists():
        shutil.rmtree(inc_dst)
    shutil.copytree(src / "include" / "unicorn", inc_dst)
    print(f"Built {out_lib} ({len(objs)} objects)")
PY
else
	echo "==> Unicorn already built: $LIB_U"
fi

# 5. Build iOSStore MIT NAC subset (core + emu + assets + sap, pure arm64 non-PAC iOS)
if [ ! -f "$LIB_I" ]; then
	echo "==> Building iOSStore NAC subset (arm64 iOS)..."
	IPA_CPP="$D/src/iOSStore/app/src/main/cpp"
	[ -d "$IPA_CPP" ] || die "iOSStore cpp directory missing: $IPA_CPP"
	CXXFLAGS=(-target arm64-apple-ios16.5 -isysroot "$SDK" -std=c++20 -O2 -fPIC
		-I"$IPA_CPP" -isystem "$D/prefix/include")
	IPA_SRCS=(
		core/bytes.cpp
		core/compress.cpp
		core/crypto.cpp
		core/crypto_aes.cpp
		core/crypto_p256.cpp
		core/crypto_rsa.cpp
		core/der.cpp
		core/error.cpp
		core/fmt.cpp
		core/fs.cpp
		core/http.cpp
		core/io.cpp
		core/json.cpp
		core/log.cpp
		core/operation.cpp
		core/strings.cpp
		core/timeutil.cpp
		core/url.cpp
		core/zip.cpp
		emu/unicorn_engine.cpp
		assets/apfs.cpp
		assets/decmpfs.cpp
		assets/dyld_cache.cpp
		assets/dyld_export.cpp
		assets/lzbitmap.cpp
		assets/lzfse.cpp
		assets/sap_aea.cpp
		assets/sap_archive.cpp
		assets/sap_remote.cpp
		assets/sap_system_os.cpp
		sap/arm64_compat.cpp
		sap/machfixups.cpp
		sap/machimage.cpp
		sap/sap_images.cpp
		sap/sap_machine.cpp
		sap/sap_prelinked.cpp
		sap/sap_shims.cpp
		sap/sap_util.cpp
	)
	OBJS=()
	pids=()
	running=0
	wait_one() {
		local pid="${pids[0]}"
		pids=("${pids[@]:1}")
		running=$((running - 1))
		wait "$pid" || die "iOSStore compile failed"
	}
	for rel in "${IPA_SRCS[@]}"; do
		flat="${rel//\//_}"
		obj="$D/obj/ipa_nac/${flat%.cpp}.o"
		OBJS+=("$obj")
		if [ ! -f "$obj" ]; then
			[ -f "$IPA_CPP/$rel" ] || die "missing iOSStore source: $IPA_CPP/$rel"
			XNU_SDK_VERSION=16.5 "$HOST_CXX" "${CXXFLAGS[@]}" -c "$IPA_CPP/$rel" -o "$obj" &
			pids+=("$!")
			running=$((running + 1))
			if [ "$running" -ge "$JOBS" ]; then wait_one; fi
		fi
	done
	while [ "${#pids[@]}" -gt 0 ]; do wait_one; done
	rm -f "$LIB_I"
	"$AR" rcs "$LIB_I" "${OBJS[@]}"
	echo "Built $LIB_I"
else
	echo "==> iOSStore already built: $LIB_I"
fi

[ -f "$LIB_U" ] || die "missing $LIB_U"
[ -f "$LIB_I" ] || die "missing $LIB_I"
echo "mk-nacd-deps.sh: $LIB_U"
echo "mk-nacd-deps.sh: $LIB_I"
echo "mk-nacd-deps.sh: headers $D/prefix/include/unicorn"
