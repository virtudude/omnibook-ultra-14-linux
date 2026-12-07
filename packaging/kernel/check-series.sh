#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Check kernel/ without a full build: apply it to release.conf's base, configure
# it like the package, and build the device trees and every file it touches.
#
#   check-series.sh [WORKDIR]
set -euo pipefail

REPO=$(cd "$(dirname "$0")/../.." && pwd)
WORK=${1:-$(mktemp -d)}
CACHE=${OMNIBOOK_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/omnibook-srpm}
. "$REPO/packaging/kernel/release.conf"
mkdir -p "$WORK" "$CACHE"
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }

NVR=${FEDORA_KERNEL#kernel-}
VERSION=${NVR%%-*}
RELEASE=${NVR#*-}
SRPM=$CACHE/$FEDORA_KERNEL.src.rpm
if [ ! -s "$SRPM" ]; then
	curl -fL --retry 3 -o "$SRPM.part" \
		"https://kojipkgs.fedoraproject.org/packages/kernel/$VERSION/$RELEASE/src/$FEDORA_KERNEL.src.rpm"
	mv "$SRPM.part" "$SRPM"
fi

cd "$WORK"
rpm2cpio "$SRPM" | cpio -idm --quiet '*linux-*.tar.xz'
mkdir -p linux
tar -xf linux-*.tar.xz -C linux --strip-components=1
cd linux
G() { git -c user.name=check -c user.email=check@localhost "$@"; }
G init -q
G add -A
G commit -qm base
G tag base
G am -q --empty=drop "$REPO"/kernel/[0-9]*.patch
echo "Applied $(G rev-list --count base..HEAD) commits"

make -s ARCH=arm64 defconfig
scripts/kconfig/merge_config.sh -m -O . .config "$REPO/kernel/omnibook.config" > /dev/null
make -s ARCH=arm64 olddefconfig
# Every option of omnibook.config must survive olddefconfig
missing=0
while read -r line; do
	grep -qxF "$line" .config || { echo "not in .config: $line"; missing=1; }
done < <(grep -E '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set)' "$REPO/kernel/omnibook.config")
[ $missing = 0 ]

JOBS=${JOBS:-$(nproc)}
make -s ARCH=arm64 -j"$JOBS" qcom/glymur-hp-omnibook-ultra-kg0xxx.dtb
mapfile -t objs < <(G diff --name-only base HEAD -- '*.c' |
	while read -r f; do [ -f "$f" ] && echo "${f%.c}.o"; done)
make -s ARCH=arm64 -j"$JOBS" prepare
make -s ARCH=arm64 -j"$JOBS" -k "${objs[@]}"
echo "OK: series applies, config holds, device tree and ${#objs[@]} touched files build"
