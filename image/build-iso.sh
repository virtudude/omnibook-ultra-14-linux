#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Build a Fedora Workstation or KDE Live ISO with this board's packages.
#
#   build-iso.sh [-v workstation|kde] [-r REPO [-k KEYURL]] [-o OUTDIR] [--direct]
#
# REPO is a directory with repodata (default packaging/out/RPMS) or an rpm-md
# URL. --direct runs kiwi as root here instead of in a privileged podman
# container bounded by MEMORY (default 6g).
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO_ROOT=$(cd "$HERE/.." && pwd)
RPMS=$REPO_ROOT/packaging/out/RPMS
VARIANT=workstation
KEYURL=
OUT=$HERE/out
DIRECT=
MEMORY=${MEMORY:-6g}
# Fedora's kiwi descriptions, f45 branch, pinned
DESC_URL=https://forge.fedoraproject.org/releng/fedora-kiwi-descriptions.git
DESC_REF=daf359394913068f4fc18a8b7aafc404caeb8257
DESC_BRANCH=f45
ARGS="mem_sleep_default=s2idle"

while [ $# -gt 0 ]; do
	case $1 in
	-v) VARIANT=${2:?$1 needs a value}; shift 2 ;;
	-r) RPMS=${2:?$1 needs a value}; shift 2 ;;
	-k) KEYURL=${2:?$1 needs a value}; shift 2 ;;
	-o) OUT=${2:?$1 needs a value}; shift 2 ;;
	--direct) DIRECT=1; shift ;;
	*) sed -n '3,9p' "$0" >&2; exit 2 ;;
	esac
done

case $VARIANT in
# kiwi-build names the volume Fedora-<profile minus -Live>-Live-45, which must
# fit ISO 9660's 32 characters: hence WS, not Workstation
workstation) PROFILE=OmniBook-WS-Live LABEL=Workstation ;;
kde) PROFILE=OmniBook-KDE-Live LABEL=KDE ;;
*) echo "unknown variant $VARIANT: workstation or kde" >&2; exit 2 ;;
esac

mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
WORK=$OUT/work
mkdir -p "$WORK"

# One copy per variant, so both can build at once
DESC=$WORK/desc-$VARIANT
if [ ! -d "$WORK/desc.git" ]; then
	git clone -q --bare --branch "$DESC_BRANCH" "$DESC_URL" "$WORK/desc.git"
fi
git -C "$WORK/desc.git" cat-file -e "$DESC_REF^{commit}" 2> /dev/null ||
	git -C "$WORK/desc.git" fetch -q origin "$DESC_BRANCH"
[ ! -d "$DESC" ] || git -C "$WORK/desc.git" worktree remove --force "$DESC"
git -C "$WORK/desc.git" worktree prune
git -C "$WORK/desc.git" worktree add -q --detach "$DESC" "$DESC_REF"

case $RPMS in
http://* | https://*)
	REPO_SOURCE=$RPMS GPGCHECK=true
	REPO_MOUNT=()
	if [ -z "$KEYURL" ]; then
		case $RPMS in
		https://download.copr.fedorainfracloud.org/results/*/*/*) KEYURL=${RPMS%/}; KEYURL=${KEYURL%/*}/pubkey.gpg ;;
		*) echo "-k KEYURL is needed for $RPMS" >&2; exit 1 ;;
		esac
	fi
	SIGNING="<signing key=\"$KEYURL\"/>"
	;;
*)
	RPMS=$(cd "$RPMS" && pwd)
	[ -d "$RPMS/repodata" ] || { echo "$RPMS has no repodata; run packaging/build-local.sh repo" >&2; exit 1; }
	ls "$RPMS"/kernel-uki-dtbloader-*.rpm > /dev/null 2>&1 ||
		{ echo "$RPMS has no kernel-uki-dtbloader; build the kernel first" >&2; exit 1; }
	if [ -n "$DIRECT" ]; then
		REPO_SOURCE=dir://$RPMS
		REPO_MOUNT=()
	else
		REPO_SOURCE=dir:///omnibook-rpms
		REPO_MOUNT=(-v "$RPMS:/omnibook-rpms:ro")
	fi
	GPGCHECK=false SIGNING=
	;;
esac

sed -e "s|@OMNIBOOK_REPO@|$REPO_SOURCE|" -e "s|@GPGCHECK@|$GPGCHECK|" -e "s|@SIGNING@|$SIGNING|" \
	"$HERE/kiwi/omnibook.xml" > "$DESC/teams/omnibook.xml"
python3 - "$DESC" "$ARGS" <<'EOF'
import re, sys
desc, args = sys.argv[1], sys.argv[2]

p = f"{desc}/Fedora.kiwi"
s = open(p).read()
anchor = '\t<include from="this://./teams/workstation.xml"/>\n'
assert s.count(anchor) == 1, "Fedora.kiwi: no workstation include"
s = s.replace(anchor, anchor + '\t<include from="this://./teams/omnibook.xml"/>\n')
open(p, "w").write(s)

p = f"{desc}/components/liveinstall.xml"
s = open(p).read()
m = re.search(r'<preferences profiles="LiveInstall" arch="aarch64">.*?</preferences>', s, re.S)
assert m, "liveinstall.xml: no aarch64 preferences"
block = m.group(0)
new = block.replace('kernelcmdline="quiet rhgb"', f'kernelcmdline="quiet rhgb {args}"')
new = new.replace('publisher="Fedora Project"', 'publisher="omnibook-ultra-14-linux"')
assert new.count(args) == 1 and "omnibook" in new, "liveinstall.xml: unexpected aarch64 type"
open(p, "w").write(s.replace(block, new))

# kernel-install ran in the build root: its entries carry the build host's paths and root UUID
p = f"{desc}/config.sh"
s = open(p).read()
tail = "\nexit 0\n"
assert s.endswith(tail), "config.sh: no final exit 0"
s = s[:-len(tail)] + """
if [[ "$kiwi_profiles" == *"OmniBook"* ]]; then
	rm -f /boot/loader/entries/*.conf
fi
""" + tail
open(p, "w").write(s)

# kiwi 11.1.31 dropped --color-output, which only colours the log
p = f"{desc}/kiwi-build"
s = open(p).read()
s = s.replace(" --color-output", "")
open(p, "w").write(s)
EOF

BUILD="./kiwi-build --kiwi-file=Fedora.kiwi --image-type=iso --image-profile=$PROFILE --output-dir"
# kiwi refuses to reuse a build root, so each run gets its own directory. Old
# ones belong to the container's root: "podman unshare rm -rf image/out/work/run-*".
RUN=run-$VARIANT-$(date +%Y%m%d%H%M%S)
if [ -n "$DIRECT" ]; then
	[ "$(id -u)" = 0 ] || { echo "--direct needs root" >&2; exit 1; }
	(cd "$DESC" && $BUILD "$WORK/$RUN")
else
	# kiwi copies SELinux labels through /var/tmp, which overlayfs refuses
	mkdir -p "$WORK/tmp"
	# Not :z, which would relabel the image root of another build running in $WORK
	podman run --rm --privileged --security-opt label=disable \
		--memory "$MEMORY" --memory-swap "$MEMORY" \
		-v "$WORK:/work" -v "$WORK/tmp:/var/tmp" "${REPO_MOUNT[@]}" -w "/work/desc-$VARIANT" \
		registry.fedoraproject.org/fedora:45 bash -euo pipefail -c "
			dnf -y -q install kiwi kiwi-systemdeps distribution-gpg-keys > /dev/null
			$BUILD /work/$RUN"
fi

# kiwi-build puts the result in OUTPUT-build
ISO=$(find "$WORK/$RUN-build" -maxdepth 1 -name '*.iso' 2> /dev/null | head -1 || true)
[ -n "$ISO" ] || { echo "kiwi made no ISO in $WORK/$RUN-build" >&2; exit 1; }
NAME=OmniBook-$LABEL-Live-$(date +%Y%m%d).aarch64.iso
mv "$ISO" "$OUT/$NAME"
(cd "$OUT" && sha256sum "$NAME" > "$NAME.sha256")
echo "Built $OUT/$NAME ($(du -h "$OUT/$NAME" | cut -f1))"
