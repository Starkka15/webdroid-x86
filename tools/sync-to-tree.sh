#!/bin/bash
# Copies this layer into a BlissOS checkout as vendor/lunacy (a copy, not a symlink: the build's
# file finder doesn't follow links out of the tree). Run in WSL.
#   tools/sync-to-tree.sh [bliss tree]      # default /mnt/bliss/src
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
TREE=${1:-/mnt/bliss/src}
# HERE comes from the script's own path: run it in place, never from a copy elsewhere.
[ -f "$HERE/AndroidProducts.mk" ] && [ -f "$HERE/lunacy.mk" ] || { echo "sync-to-tree: $HERE isn't the lunacy-rom layer (run tools/sync-to-tree.sh from the repo)" >&2; exit 1; }
[ -f "$TREE/build/envsetup.sh" ] || { echo "sync-to-tree: $TREE isn't an Android tree" >&2; exit 1; }
mkdir -p "$TREE/vendor/lunacy"
rsync -a --delete --exclude .git --exclude tools "$HERE/" "$TREE/vendor/lunacy/"
echo "vendor/lunacy updated from $HERE"
