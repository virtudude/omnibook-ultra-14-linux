#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Build the source RPM of omnibook-support or omnibook-firmware from this checkout.
#
#   make-srpm.sh NAME [OUTDIR]
set -euo pipefail

NAME=${1:?usage: make-srpm.sh omnibook-support|omnibook-firmware [OUTDIR]}
OUT=${2:-$PWD}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
SPEC=$HERE/$NAME/$NAME.spec
[ -f "$SPEC" ] || { echo "no $SPEC" >&2; exit 2; }
CACHE=${OMNIBOOK_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/omnibook-srpm}
mkdir -p "$OUT" "$CACHE"
OUT=$(cd "$OUT" && pwd)

VERSION=$(sed -n 's/^Version:[[:space:]]*//p' "$SPEC")
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
STAGE=$WORK/$NAME-$VERSION
mkdir -p "$STAGE" "$WORK/SOURCES"

case $NAME in
omnibook-support)
	cp -a "$REPO/ucm2" "$REPO/LICENSES" "$REPO/README.md" "$STAGE/"
	cp -a "$HERE/omnibook-support/files" "$STAGE/"
	commit=$(sed -n 's/^%global[[:space:]]*ath12k_board_commit[[:space:]]*//p' "$SPEC")
	[ -n "$commit" ] || { echo "$SPEC: no ath12k_board_commit" >&2; exit 1; }
	for f in ath12k/WCN7850/hw2.0/board-2.bin LICENSES/LICENSE.QualcommAtheros_ath10k; do
		cached=$CACHE/linux-firmware-$commit-${f//\//-}
		if [ ! -s "$cached" ]; then
			curl -fsSL --retry 3 -o "$cached.part" \
				"https://gitlab.com/kernel-firmware/linux-firmware/-/raw/$commit/$f"
			mv "$cached.part" "$cached"
		fi
		cp "$cached" "$WORK/SOURCES/${f##*/}"
	done
	;;
omnibook-firmware)
	cp -a "$REPO/audioreach-topology" "$REPO/LICENSES" "$STAGE/"
	rm -rf "$STAGE/audioreach-topology/out" "$STAGE/audioreach-topology/tools/__pycache__"
	cp -a "$HERE/omnibook-firmware/omnibook-firmware-extract" "$STAGE/"
	cp -a "$HERE/omnibook-firmware/README.md" "$STAGE/"
	commit=$(sed -n 's/^UPSTREAM_COMMIT=//p' "$REPO/audioreach-topology/build.sh")
	[ -n "$commit" ] || { echo "audioreach-topology/build.sh: no UPSTREAM_COMMIT" >&2; exit 1; }
	tarball=audioreach-topology-$commit.tar.gz
	if [ ! -s "$CACHE/$tarball" ]; then
		curl -fsSL --retry 3 -o "$CACHE/$tarball.part" \
			"https://github.com/Srinivas-Kandagatla/audioreach-topology/archive/$commit.tar.gz"
		mv "$CACHE/$tarball.part" "$CACHE/$tarball"
	fi
	cp "$CACHE/$tarball" "$WORK/SOURCES/"
	;;
*) echo "unknown package $NAME" >&2; exit 2 ;;
esac

tar -C "$WORK" --owner=0 --group=0 --sort=name -czf "$WORK/SOURCES/$NAME-$VERSION.tar.gz" "$NAME-$VERSION"

# Commit count (plus .<date>git<hash> off a clean tag): every build sorts after the
# last without bumping Version. Written into the spec so a rebuilt SRPM keeps it.
G() { GIT_OPTIONAL_LOCKS=0 git -c safe.directory='*' -C "$REPO" "$@"; }
COUNT=$(G rev-list --count HEAD 2> /dev/null) || { echo "$REPO: not a git checkout" >&2; exit 1; }
[ "$(G rev-parse --is-shallow-repository)" = false ] || { echo "$REPO: shallow clone; the release needs full history" >&2; exit 1; }
RELEASE=$COUNT
if ! G describe --exact-match --tags > /dev/null 2>&1 || [ -n "$(G status --porcelain 2> /dev/null)" ]; then
	RELEASE=$COUNT.$(date -u +%Y%m%d%H%M)git$(G rev-parse --short=7 HEAD)
fi
grep -q '^Release:[[:space:]]*1%{?snapinfo}%{?dist}$' "$SPEC" ||
	{ echo "$SPEC: expected 'Release: 1%{?snapinfo}%{?dist}'" >&2; exit 1; }
sed "s/^\(Release:[[:space:]]*\)1%{?snapinfo}/\1$RELEASE/" "$SPEC" > "$WORK/SOURCES/$NAME.spec"

rpmbuild -bs --define "_topdir $WORK/rpmbuild" --define "_sourcedir $WORK/SOURCES" \
	--define "_srcrpmdir $OUT" "$WORK/SOURCES/$NAME.spec"
