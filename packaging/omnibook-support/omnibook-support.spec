Name:           omnibook-support
Version:        0.1.0
Release:        1%{?snapinfo}%{?dist}
Summary:        Configuration for the HP OmniBook Ultra 14-kg0xxx (Snapdragon X2 Elite)
License:        GPL-2.0-only AND BSD-3-Clause
URL:            https://github.com/virtudude/omnibook-ultra-14-linux
Source0:        %{name}-%{version}.tar.gz
BuildArch:      noarch
BuildRequires:  systemd-rpm-macros

Requires:       alsa-ucm
Requires:       fastrpc-services
Requires:       grubby
Requires:       systemd-udev
Recommends:     omnibook-firmware

%description
Everything the HP OmniBook Ultra 14-kg0xxx (board 8F03) needs on top of a
kernel with its patches, except HP's firmware:

- ALSA UCM for the speakers (with speaker protection) and microphones;
- the GRUB device tree and kernel command line options (omnibook-boot-setup,
  run on first install and once on the first boot of a new installation;
  removing the package leaves them in place);
- the dnf repository with this board's kernel, ahead of Fedora's;
- a kernel-install hook that gives every kernel this board's device tree;
- the adsprpcd settings that load HP's speaker modules into the audio DSP;
- the FastRPC machine config for the compute DSP (NPU);
- GPU firmware in the initramfs.

HP's firmware is not included; omnibook-firmware-extract (omnibook-firmware)
installs it from HP's driver pack.

%prep
%autosetup

%build

%install
mkdir -p %{buildroot}%{_datadir}/alsa
cp -a ucm2 %{buildroot}%{_datadir}/alsa/
install -Dm755 files/omnibook-boot-setup %{buildroot}%{_sbindir}/omnibook-boot-setup
install -Dm755 files/95-omnibook-dtb.install \
	%{buildroot}%{_prefix}/lib/kernel/install.d/95-omnibook-dtb.install
install -Dm755 files/adsprpcd-audiopd %{buildroot}%{_libexecdir}/%{name}/adsprpcd-audiopd
install -Dm644 files/50-omnibook-speaker-protection.conf \
	%{buildroot}%{_unitdir}/adsprpcd_audiopd.service.d/50-omnibook-speaker-protection.conf
install -Dm644 files/hp-omnibook-ultra-14-kg0xxx.yaml \
	%{buildroot}%{_datadir}/hexagon-dsp/conf.d/hp-omnibook-ultra-14-kg0xxx.yaml
install -Dm644 files/90-omnibook.conf \
	%{buildroot}%{_prefix}/lib/dracut/dracut.conf.d/90-omnibook.conf
install -Dm644 files/omnibook-boot-setup.service %{buildroot}%{_unitdir}/omnibook-boot-setup.service
install -Dm644 files/80-omnibook.preset %{buildroot}%{_presetdir}/80-omnibook.preset
install -Dm644 files/omnibook-ultra-14.repo \
	%{buildroot}%{_sysconfdir}/yum.repos.d/_copr:copr.fedorainfracloud.org:virtudude:omnibook-ultra-14.repo
mkdir -p %{buildroot}%{_sharedstatedir}/%{name}

%post
%systemd_post omnibook-boot-setup.service
# First install only: on upgrades, leave boot options the user may have changed
if [ $1 -eq 1 ]; then
	%{_sbindir}/omnibook-boot-setup || :
fi

%preun
%systemd_preun omnibook-boot-setup.service


%files
%license LICENSES/GPL-2.0.txt LICENSES/BSD-3-Clause.txt
%doc README.md
%{_sbindir}/omnibook-boot-setup
%{_prefix}/lib/kernel/install.d/95-omnibook-dtb.install
%dir %{_unitdir}/adsprpcd_audiopd.service.d
%{_unitdir}/adsprpcd_audiopd.service.d/50-omnibook-speaker-protection.conf
%{_libexecdir}/%{name}
%dir %{_datadir}/hexagon-dsp
%dir %{_datadir}/hexagon-dsp/conf.d
%{_datadir}/hexagon-dsp/conf.d/hp-omnibook-ultra-14-kg0xxx.yaml
%{_prefix}/lib/dracut/dracut.conf.d/90-omnibook.conf
%{_unitdir}/omnibook-boot-setup.service
%{_presetdir}/80-omnibook.preset
%config(noreplace) %{_sysconfdir}/yum.repos.d/_copr:copr.fedorainfracloud.org:virtudude:omnibook-ultra-14.repo
%dir %{_sharedstatedir}/%{name}
%ghost %{_sharedstatedir}/%{name}/boot-setup-done
%dir %{_datadir}/alsa/ucm2/Qualcomm/glymur/hp-8f03
%{_datadir}/alsa/ucm2/Qualcomm/glymur/hp-8f03/*.conf
%{_datadir}/alsa/ucm2/conf.d/glymur/HP-HPOmniBookUltraLaptop14_kg0xxx-ConfigID-8F03.conf
%{_datadir}/alsa/ucm2/codecs/qcom-lpass/wsa-macro/Wsa*VISense*Seq.conf
%{_datadir}/alsa/ucm2/codecs/wsa884x/four-speakers/SpeakerProtection*Seq.conf

%changelog
* Sat Dec 05 2026 omnibook-ultra-14-linux - 0.1.0-1
- First package
