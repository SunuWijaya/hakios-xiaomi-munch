#!/usr/bin/env bash
# Make sure a local sapd build (sapd-ios + Apple SAP assets) is cached for munch kit assembly.
# Nothing fetched or built here is committed or put in the public kit.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SAPD_DIR=${SAPD_DIR:-$HOME/hakios-build/sapd}

if [ -x "$SAPD_DIR/sapd-ios" ] && [ -f "$SAPD_DIR/sap-cache/apple-assets-v2/CoreFP" ]; then
	echo "sapd already cached at $SAPD_DIR"
	exit 0
fi

if ! bash "${SAPD_SETUP_SCRIPT:-$ROOT/tools/appleid/setup.sh}" --sapd-only --bootstrap; then
	echo "ensure-sapd: could not build sapd $SAPD_DIR (needs network and Linux host build packages: llvm, build-essential, patch, pkg-config, libplist-dev, libssl-dev, xz-utils; set APPLEID=0 to assemble without Apple ID and sapd)" >&2
	exit 1
fi
echo "sapd ready at $SAPD_DIR"
