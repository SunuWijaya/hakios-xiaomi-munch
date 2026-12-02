#!/bin/bash
# FAT12/16/32 for the kernel (bsd/msdosfs, 2026-12-02): a USB disk's FAT volume in the Files app (usbmount). Apple's
# sources are not kept here, as XNU's and HFS's are not: they are fetched from Apple's own release, msdosfs-788.100.31
# (its kext, msdosfs.kextproj/msdosfs.kmodproj), and what this port changes in them is msdosfs/msdosfs.patch.
#
#   msdosfs/msdosfs.sh put TREE      the kext's files into TREE's bsd/msdosfs, and msdosfs.patch over them
#                                    (prepare.py does this once)
#   msdosfs/msdosfs.sh export TREE   msdosfs.patch again from TREE
#
# env: MSDOSFS_URL  where to fetch from (default Apple's repository on GitHub; a clone that has the tag will do)
#      MSDOSFS_SRC  where the release is kept once fetched (default xnu-src/msdosfs-788.100.31 beside the kernel tree)
set -e
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TAG=msdosfs-788.100.31
BASE=8aac438d87dc696cf424f0c0f46e874e7d85b9f0
URL=${MSDOSFS_URL:-https://github.com/apple-oss-distributions/msdosfs.git}
SRC=${MSDOSFS_SRC:-$HERE/../../../xnu-src/$TAG}
KEXT=msdosfs.kextproj/msdosfs.kmodproj
FILES="bootsect.h bpb.h denode.h direntry.h fat.h msdosfs_kdebug.h msdosfsmount.h
	msdosfs_conv.c msdosfs_denode.c msdosfs_fat.c msdosfs_lookup.c msdosfs_vfsops.c msdosfs_vnops.c"
CMD=$1 TREE=$2
[ -n "$CMD" ] && [ -d "$TREE" ] || { echo "usage: msdosfs/msdosfs.sh put|export TREE" >&2; exit 1; }

if [ ! -d "$SRC/$KEXT" ]; then
	rm -rf "$SRC"
	git init -q "$SRC"
	git -C "$SRC" remote add origin "$URL"
	git -C "$SRC" fetch -q --depth 1 origin "refs/tags/$TAG:refs/tags/$TAG"
	git -C "$SRC" checkout -q "$TAG"
fi
[ "$(git -C "$SRC" rev-parse HEAD)" = "$BASE" ] || { echo "msdosfs.sh: $SRC is not $TAG ($BASE)" >&2; exit 1; }

case "$CMD" in
put)
	mkdir -p "$TREE/bsd/msdosfs"
	for f in $FILES; do cp "$SRC/$KEXT/$f" "$TREE/bsd/msdosfs/$f"; done
	[ -s "$HERE/msdosfs.patch" ] && git -C "$TREE" apply --whitespace=nowarn "$HERE/msdosfs.patch"
	echo "msdosfs.sh: $TAG: $(echo $FILES | wc -w) files, $(grep -c '^+++ ' "$HERE/msdosfs.patch" || true) changed"
	;;
export)
	: > "$HERE/msdosfs.patch.new"
	for f in $FILES; do
		diff -u --label "a/bsd/msdosfs/$f" --label "b/bsd/msdosfs/$f" "$SRC/$KEXT/$f" "$TREE/bsd/msdosfs/$f" \
		    >> "$HERE/msdosfs.patch.new" || true
	done
	mv "$HERE/msdosfs.patch.new" "$HERE/msdosfs.patch"
	;;
*)
	echo "usage: msdosfs/msdosfs.sh put|export TREE" >&2; exit 1 ;;
esac
