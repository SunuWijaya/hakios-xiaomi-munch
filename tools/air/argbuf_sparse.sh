#!/bin/bash
# (2026-12-30) tools/air/argbuf_sparse.ll -- a Metal argument buffer whose four declared members sit at ids 0, 1, 2
# and 5 (a gap, as Google Maps' argument buffer descriptors have), through the host air_metal_test, checked:
#   - rwa_module_argbufs accepts the set (it used to refuse any id at or past the declared member count), reports
#     encodedLength 8 * (highest id + 1) = 48 and alignment 8, and the members' ids, kinds, flat indexes and names;
#   - rwa_argbuf_encode_buffer records the member at id 5 in a 48-byte destination and refuses id 6 (undeclared).
#   bash tools/air/argbuf_sparse.sh   env: AIR_METAL_TEST (an air_metal_test built with tools/mesa/metal/*.patch;
#                                    default build/mesa-host/build/.../air_metal_test), LLVM_AS
set -u
ROOT=$(cd "$(dirname "$(readlink -f "$0")")/../.." && pwd)
TEST=${AIR_METAL_TEST:-$ROOT/build/mesa-host/build/src/gallium/drivers/freedreno/air_metal_test}
LLVM_AS=${LLVM_AS:-$(command -v /usr/lib/llvm-20/bin/llvm-as /usr/lib/llvm-19/bin/llvm-as llvm-as 2>/dev/null | head -1)}
[ -x "$TEST" ] || { echo "argbuf_sparse.sh: no $TEST"; exit 2; }
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
"$LLVM_AS" -o "$WORK/argbuf_sparse.bc" "$ROOT/tools/air/argbuf_sparse.ll" || exit 2
"$TEST" --argbuf-sparse "$WORK/argbuf_sparse.bc"
