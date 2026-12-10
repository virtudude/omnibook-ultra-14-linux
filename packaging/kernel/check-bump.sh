#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Fail if the kernel changed since the last v* tag without an OMNIBOOK_BUILD bump:
# the release would skip it, because COPR already has that kernel NVR.
set -euo pipefail
cd "$(dirname "$0")/../.."

last=$(git describe --tags --abbrev=0 --match 'v*' HEAD^ 2> /dev/null) || exit 0
git diff --quiet "$last" HEAD -- packaging/kernel/release.conf || exit 0
if ! git diff --quiet "$last" HEAD -- 'kernel/*.patch' kernel/omnibook.config \
	packaging/kernel/prepare-srpm.sh 'packaging/kernel/*.json'; then
	echo "The kernel changed since $last: bump OMNIBOOK_BUILD in packaging/kernel/release.conf" >&2
	exit 1
fi
