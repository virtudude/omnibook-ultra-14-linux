# Packaging

Fedora packages for the HP OmniBook Ultra 14-kg0xxx, and how they're built and released.

| Path | What |
|---|---|
| `kernel/prepare-srpm.sh` | Turns a Fedora kernel build plus `kernel/` into a kernel source RPM |
| `kernel/release.conf` | The Fedora kernel build the series is based on, and the build number on top of it |
| `kernel/check-series.sh` | A quick check of the series without a full kernel build |
| `kernel/glymur-hp-omnibook-ultra-kg0xxx.json` | This laptop's SMBIOS hardware IDs, for the DTB-loader kernel |
| `omnibook-support/` | UCM, boot setup, kernel-install hook, adsprpcd and FastRPC config, CPU boost rule, Wi-Fi board data, COPR repo file |
| `omnibook-firmware/` | `omnibook-firmware-extract`, which installs HP's firmware from the user's copy of the driver pack |
| `make-srpm.sh` | Source RPMs of the two packages above |
| `build-local.sh` | Builds everything in a rootless Fedora 45 container |
| `copr/setup.sh` | Creates the COPR project, once |
| `container/Containerfile` | The build container |

## The kernel package

`prepare-srpm.sh` downloads the Fedora kernel source RPM named in `release.conf` from Koji and changes it in four ways:

1. `kernel/[0-9]*.patch` are applied with `git am` to Fedora's tree (the upstream tarball plus `patch-*-redhat.patch`), and the result becomes `linux-kernel-test.patch`, which Fedora's spec applies last.
2. `kernel/omnibook.config` is merged into the `kernel-aarch64*-fedora.config` files. Fedora's `kernel-local` would apply it to every architecture, where its config checks fail.
3. The DTB-loader kernel (`kernel-uki-dtbloader`) gets this laptop's device tree and hardware IDs. Fedora's covers X1, SC8180X and SC8280X laptops only. Fedora's aarch64 Live ISOs boot this kernel, so it picks the right device tree with no GRUB setup.
4. The release gets `.omnibookN`, and the build is the base kernel only: no debug kernels, debuginfo, tools, perf or selftests.

The series must apply to the Fedora build's upstream tag with plain `git am`; `prepare-srpm.sh` fails otherwise.

## Building locally

Needs podman. Nothing runs as root.

```
packaging/build-local.sh kernel kernel-7.4.0-0.rc5.40.fc46 1   # a few hours; JOBS and MEMORY bound it
packaging/build-local.sh support
packaging/build-local.sh repo                                  # createrepo over packaging/out/RPMS
image/build-iso.sh -v workstation                              # a Live ISO from packaging/out/RPMS
image/build-iso.sh -v kde                                      # (each variant takes ~1 hour)
```

`packaging/out/RPMS` can then be installed directly (`sudo dnf install packaging/out/RPMS/kernel-*.rpm ...`).

## Releasing

1. Once: run `copr/setup.sh` and add the contents of `~/.config/copr` as the `COPR_CONFIG` secret on GitHub. The COPR API token expires every 180 days.
2. Push a tag such as `v7.4.0-1`. `.github/workflows/release.yml` builds the source RPMs, builds them in COPR (the kernel takes a few hours there), then builds the Workstation (GNOME) and KDE Live ISOs from the COPR repository and attaches them to a draft release, each split into 1900 MiB parts because GitHub limits assets to 2 GiB. Join one ISO's parts with `cat NAME.iso.part* > NAME.iso` and check it against `NAME.iso.sha256`.

`.github/workflows/check.yml` runs `check-series.sh` and builds and installs the support packages on every push.

## Rebasing

1. Pick a newer Fedora kernel build from <https://kojipkgs.fedoraproject.org/packages/kernel/>, preferably a tagged rc or release (`0.rcN.M.fc46`, `X.Y.Z-300.fc45`) over a git snapshot.
2. Rebase `kernel/` onto its upstream tag and update the table in `kernel/README.md`. Drop patches that are upstream.
3. Set `FEDORA_KERNEL` in `kernel/release.conf` and reset `OMNIBOOK_BUILD` to 1.
4. `packaging/kernel/check-series.sh`, then a local or COPR build, then test on the laptop.

New Kconfig options from the series need a value in `kernel/omnibook.config`, or Fedora's config check fails the build with "Found unset config items".

## Secure Boot

Not supported: the kernels are unsigned.
