#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Build a source RPM of a Fedora kernel build (from Koji) with kernel/ applied.
#
#   prepare-srpm.sh [-o OUTDIR] [-c CACHEDIR] [-n BUILDNUM] FEDORA_KERNEL_NVR
#
# e.g. FEDORA_KERNEL_NVR=kernel-7.4.0-0.rc5.40.fc46
set -euo pipefail

usage() { sed -n '3,7p' "$0" >&2; exit 2; }

REPO=$(cd "$(dirname "$0")/../.." && pwd)
OUT=$PWD
CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/omnibook-srpm
BUILDNUM=1
while getopts o:c:n:h opt; do
	case $opt in
	o) OUT=$OPTARG ;;
	c) CACHE=$OPTARG ;;
	n) BUILDNUM=$OPTARG ;;
	*) usage ;;
	esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || usage

NVR=${1#kernel-}
NVR=${NVR%.src.rpm}
VERSION=${NVR%%-*}
RELEASE=${NVR#*-}
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && -n $RELEASE && $RELEASE != "$NVR" ]] ||
	{ echo "not a kernel NVR: $1" >&2; exit 2; }
[[ $BUILDNUM =~ ^[0-9]+$ ]] || { echo "BUILDNUM must be a number" >&2; exit 2; }

for tool in rpmbuild rpm2cpio cpio git curl xz; do
	command -v "$tool" > /dev/null || { echo "missing: $tool" >&2; exit 1; }
done

mkdir -p "$OUT" "$CACHE"
OUT=$(cd "$OUT" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK" || :' EXIT

SRPM_NAME=kernel-$VERSION-$RELEASE.src.rpm
if [ ! -s "$CACHE/$SRPM_NAME" ]; then
	echo "Downloading $SRPM_NAME"
	curl -fL --retry 3 -o "$CACHE/$SRPM_NAME.part" \
		"https://kojipkgs.fedoraproject.org/packages/kernel/$VERSION/$RELEASE/src/$SRPM_NAME"
	mv "$CACHE/$SRPM_NAME.part" "$CACHE/$SRPM_NAME"
fi

SOURCES=$WORK/SOURCES
mkdir -p "$SOURCES"
(cd "$SOURCES" && rpm2cpio "$CACHE/$SRPM_NAME" | cpio -idm --quiet)
SPEC=$SOURCES/kernel.spec
TARBALL=$(cd "$SOURCES" && ls linux-*.tar.xz)
REDHAT_PATCH=$(cd "$SOURCES" && ls patch-*-redhat.patch)

# Fedora's tree, then the series on top, as one diff
echo "Applying kernel/ to $TARBALL + $REDHAT_PATCH"
TREE=$WORK/tree
mkdir -p "$TREE"
tar -xf "$SOURCES/$TARBALL" -C "$TREE" --strip-components=1
# No background gc: it still writes to .git while the EXIT trap removes it
G() { git -C "$TREE" -c gc.auto=0 -c maintenance.auto=false -c user.name=omnibook -c user.email=omnibook@localhost "$@"; }
G init -q
G add -A
G commit -qm upstream
G apply --index --whitespace=nowarn "$SOURCES/$REDHAT_PATCH"
G commit -qm fedora
G tag fedora
G am -q --empty=drop "$REPO"/kernel/[0-9]*.patch ||
	{ echo "kernel/ does not apply to $NVR; rebase the series" >&2; exit 1; }
# Plain a/ b/ diff whatever the user's git config says: rpm applies it with -p1
G diff --no-color --no-ext-diff --src-prefix=a/ --dst-prefix=b/ fedora HEAD > "$SOURCES/linux-kernel-test.patch"
echo "  $(G rev-list --count fedora..HEAD) commits, $(wc -c < "$SOURCES/linux-kernel-test.patch") bytes"

# Not kernel-local: that applies to every architecture, and Fedora's config checks reject it there
OPTS=$(grep -E '^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set)' "$REPO/kernel/omnibook.config")
CONFIGS=$(cd "$SOURCES" && ls kernel-aarch64*-fedora.config)
[ -n "$CONFIGS" ] || { echo "no kernel-aarch64*-fedora.config in $SRPM_NAME" >&2; exit 1; }
for cfg in $CONFIGS; do
	while read -r line; do
		sym=$(sed -E 's/^# (CONFIG_[A-Za-z0-9_]+) is not set$/\1/; s/=.*//' <<< "$line")
		sed -i -E "/^($sym=|# $sym is not set$)/d" "$SOURCES/$cfg"
		echo "$line" >> "$SOURCES/$cfg"
	done <<< "$OPTS"
done
echo "  omnibook.config merged into $(wc -w <<< "$CONFIGS") aarch64 configs"

# kernel-uki-dtbloader, which Fedora's aarch64 Live ISOs boot, picks its DTB by SMBIOS hardware ID
cp "$REPO/packaging/kernel/glymur-hp-omnibook-ultra-kg0xxx.json" "$SOURCES/"
spec_edit() { # pattern replacement: the pattern must match exactly one line
	[ "$(grep -c -- "$1" "$SPEC")" = 1 ] || { echo "kernel.spec: expected one line matching '$1'" >&2; exit 1; }
	sed -i "s|$1|$2|" "$SPEC"
}
spec_edit '^Source3001: kernel-local$' 'Source3001: kernel-local\nSource9000: glymur-hp-omnibook-ultra-kg0xxx.json'
spec_edit 'for i in x1 sc8?80x; do$' 'for i in x1 sc8?80x glymur-hp-omnibook-ultra-kg0xxx; do'
spec_edit '--hwids=/usr/share/stubble/hwids ' '--hwids=$OmnibookHwids '
spec_edit 'DevicetreeAuto=""$' 'OmnibookHwids=$(mktemp -d)\n\tcp /usr/share/stubble/hwids/*.json %{SOURCE9000} $OmnibookHwids/\n\tDevicetreeAuto=""'

RG() { GIT_OPTIONAL_LOCKS=0 git -c safe.directory='*' -C "$REPO" "$@"; }
REPO_REV=$(RG rev-parse --short=12 HEAD 2> /dev/null || echo unknown)
[ -z "$(RG status --porcelain 2> /dev/null)" ] || REPO_REV="$REPO_REV, with uncommitted changes"
grep -q '^# define buildid .local$' "$SPEC" ||
	{ echo "kernel.spec has no '# define buildid .local' line" >&2; exit 1; }
sed -i "s/^# define buildid .local\$/%define buildid .omnibook$BUILDNUM/" "$SPEC"
sed -i '1i\
# OmniBook build: the base kernel only\
%define _with_baseonly 1\
%define _without_debuginfo 1\
' "$SPEC"
CHANGELOG_DATE=$(LC_ALL=C date -u '+%a %b %d %Y')
sed -i "/^%changelog\$/a\\
* $CHANGELOG_DATE omnibook-ultra-14-linux - $VERSION-${RELEASE%.fc*}.omnibook$BUILDNUM\\
- Rebuild of $NVR with the HP OmniBook Ultra 14 patches ($REPO_REV)\\
" "$SPEC"

rpmbuild -bs --define "_topdir $WORK/rpmbuild" --define "_sourcedir $SOURCES" \
	--define "_specdir $SOURCES" --define "_srcrpmdir $OUT" "$SPEC" | sed 's/^Wrote: /Wrote /'
