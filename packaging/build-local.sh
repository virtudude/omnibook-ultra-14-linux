#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Build the packages locally in a rootless Fedora 45 container.
#
#   build-local.sh srpm   FEDORA_KERNEL_NVR [BUILDNUM]  kernel source RPM only
#   build-local.sh kernel FEDORA_KERNEL_NVR [BUILDNUM]  kernel source and binary RPMs
#   build-local.sh support                              omnibook-support and omnibook-firmware
#   build-local.sh repo                                 createrepo over everything built
#
# Output goes to $OUT (default packaging/out). JOBS (default 8) and MEMORY
# (default 12g) bound the kernel build, which otherwise takes every CPU.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
OUT=${OUT:-$HERE/out}
JOBS=${JOBS:-8}
MEMORY=${MEMORY:-12g}
IMAGE=omnibook-builder
CACHE=${OMNIBOOK_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/omnibook-srpm}

usage() { sed -n '3,11p' "$0" >&2; exit 2; }
[ $# -ge 1 ] || usage

mkdir -p "$OUT/SRPMS" "$OUT/RPMS" "$CACHE"
podman build -q -t "$IMAGE" "$HERE/container" > /dev/null

run() {
	# Not :z, which would relabel the whole checkout, ISO build roots included
	podman run --rm --security-opt label=disable --memory "$MEMORY" --memory-swap "$MEMORY" \
		-v "$REPO:/src:ro" -v "$OUT:/out" -v "$CACHE:/cache" \
		-e JOBS="$JOBS" -e OMNIBOOK_CACHE=/cache -w /src "$IMAGE" bash -euo pipefail -c "$1"
}

case $1 in
srpm | kernel)
	[ $# -ge 2 ] || usage
	nvr=$2 buildnum=${3:-1}
	run "packaging/kernel/prepare-srpm.sh -o /out/SRPMS -c /cache -n $buildnum $nvr"
	[ "$1" = kernel ] || exit 0
	v=${nvr#kernel-}
	srpm=$(cd "$OUT/SRPMS" && ls -t kernel-"${v%%.fc*}".omnibook"$buildnum".*.src.rpm | head -1)
	echo "Building $srpm (-j$JOBS, $MEMORY)"
	run "dnf -y -q builddep /out/SRPMS/$srpm >/dev/null &&
	     rpmbuild --rebuild --define '_topdir /tmp/rpmbuild' \
	              --define \"_smp_build_ncpus \$JOBS\" /out/SRPMS/$srpm &&
	     cp -v /tmp/rpmbuild/RPMS/*/*.rpm /out/RPMS/"
	;;
support)
	for spec in "$HERE"/omnibook-support/omnibook-support.spec "$HERE"/omnibook-firmware/omnibook-firmware.spec; do
		name=$(basename "$spec" .spec)
		run "packaging/make-srpm.sh $name /out/SRPMS &&
		     srpm=\$(ls -t /out/SRPMS/$name-*.src.rpm | head -1) &&
		     dnf -y -q builddep \$srpm >/dev/null &&
		     rpmbuild --rebuild --define '_topdir /tmp/rpmbuild' \$srpm &&
		     cp -v /tmp/rpmbuild/RPMS/*/*.rpm /out/RPMS/"
	done
	;;
repo)
	run "createrepo_c -q /out/RPMS && echo /out/RPMS indexed"
	;;
*) usage ;;
esac
