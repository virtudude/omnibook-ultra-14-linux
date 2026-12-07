#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Create the COPR project the release workflow builds into. Run once, with
# copr-cli configured (~/.config/copr from https://copr.fedorainfracloud.org/api/).
#
#   setup.sh [OWNER/PROJECT]
#
# The project name is also in packaging/omnibook-support/files/omnibook-ultra-14.repo
# and .github/workflows/release.yml; change all three together.
set -euo pipefail

PROJECT=${1:-virtudude/omnibook-ultra-14}

copr-cli create "$PROJECT" \
	--chroot fedora-45-aarch64 \
	--description "Kernel and support packages for the HP OmniBook Ultra 14-kg0xxx (Snapdragon X2 Elite, board 8F03): Fedora's kernel with this laptop's patches, ALSA UCM, boot setup and HP's firmware extractor. Source: https://github.com/virtudude/omnibook-ultra-14-linux" \
	--instructions "dnf copr enable ${PROJECT} && dnf install kernel omnibook-support omnibook-firmware && omnibook-firmware-extract --download. Secure Boot must be off: the kernel is unsigned." \
	--repo-priority 10 \
	--appstream off

echo "Created $PROJECT. Add the contents of ~/.config/copr as the COPR_CONFIG secret on GitHub."
