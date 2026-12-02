#!/bin/bash
# NTFS for the kernel (bsd/ntfs, 2026-12-02): a USB disk's NTFS volume in the Files app (usbmount), read only as macOS
# mounts it (read and write only with ntfs_write=1 -- the driver's own rule, a "nobrowse" mount, see usbmount.c).
# Apple's sources are not kept here, as XNU's and HFS's are not: they are fetched from Apple's own release, ntfs-168
# (its kext, kext/; BSD-3 or GPLv2 at the user's choice, as each file says), and what this port changes in them is
# ntfs/ntfs.patch; the glue of its own (bsd/dev/hakios.fs.c: the kext's start at boot) is in overlays/xnu/files.
#
#   ntfs/ntfs.sh put TREE      the kext's files into TREE's bsd/ntfs, and ntfs.patch over them (prepare.py does this)
#   ntfs/ntfs.sh export TREE   ntfs.patch again from TREE
#
# env: NTFS_URL  where to fetch from (default Apple's repository on GitHub; a clone that has the tag will do)
#      NTFS_SRC  where the release is kept once fetched (default xnu-src/ntfs-168 beside the kernel tree)
set -e
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TAG=ntfs-168
BASE=44c9135d4b5095196f5cd1fa5db2bdd11fefa35c
URL=${NTFS_URL:-https://github.com/apple-oss-distributions/ntfs.git}
SRC=${NTFS_SRC:-$HERE/../../../xnu-src/$TAG}
CMD=$1 TREE=$2
[ -n "$CMD" ] && [ -d "$TREE" ] || { echo "usage: ntfs/ntfs.sh put|export TREE" >&2; exit 1; }

if [ ! -d "$SRC/kext" ]; then
	rm -rf "$SRC"
	git init -q "$SRC"
	git -C "$SRC" remote add origin "$URL"
	git -C "$SRC" fetch -q --depth 1 origin "refs/tags/$TAG:refs/tags/$TAG"
	git -C "$SRC" checkout -q "$TAG"
fi
[ "$(git -C "$SRC" rev-parse HEAD)" = "$BASE" ] || { echo "ntfs.sh: $SRC is not $TAG ($BASE)" >&2; exit 1; }
FILES=$(cd "$SRC/kext" && ls *.c *.h)

case "$CMD" in
put)
	mkdir -p "$TREE/bsd/ntfs"
	for f in $FILES; do cp "$SRC/kext/$f" "$TREE/bsd/ntfs/$f"; done
	[ -s "$HERE/ntfs.patch" ] && git -C "$TREE" apply --whitespace=nowarn "$HERE/ntfs.patch"
	echo "ntfs.sh: $TAG: $(echo $FILES | wc -w) files, $(grep -c '^+++ ' "$HERE/ntfs.patch" || true) changed"
	;;
export)
	: > "$HERE/ntfs.patch.new"
	for f in $FILES; do
		diff -u --label "a/bsd/ntfs/$f" --label "b/bsd/ntfs/$f" "$SRC/kext/$f" "$TREE/bsd/ntfs/$f" \
		    >> "$HERE/ntfs.patch.new" || true
	done
	mv "$HERE/ntfs.patch.new" "$HERE/ntfs.patch"
	;;
*)
	echo "usage: ntfs/ntfs.sh put|export TREE" >&2; exit 1 ;;
esac
