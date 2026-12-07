%global upstream_commit b94d118dff5f334b8633338268ccf148a482b1d2

Name:           omnibook-firmware
Version:        0.1.0
Release:        1%{?snapinfo}%{?dist}
Summary:        Installs HP's firmware for the HP OmniBook Ultra 14-kg0xxx
License:        GPL-2.0-only AND BSD-3-Clause
URL:            https://github.com/virtudude/omnibook-ultra-14-linux
Source0:        %{name}-%{version}.tar.gz
Source1:        https://github.com/Srinivas-Kandagatla/audioreach-topology/archive/%{upstream_commit}.tar.gz#/audioreach-topology-%{upstream_commit}.tar.gz
BuildArch:      noarch

Requires:       /usr/bin/7z
Requires:       alsa-topology-utils
Requires:       curl
Requires:       dracut
Requires:       m4
Requires:       python3

%description
omnibook-firmware-extract installs the firmware the HP OmniBook Ultra 14-kg0xxx
needs from HP's Qualcomm driver pack, which can't be redistributed: the audio
and compute DSP firmware, the video decoder firmware, the compute DSP
libraries for the NPU, and HP's speaker modules for the audio DSP. It also
builds the speaker topology from HP's tuning data (ACDB).

Run "omnibook-firmware-extract --download" to fetch the driver pack from HP,
or pass your own copy of SoftPaq sp174082.

%prep
%autosetup
mkdir upstream
tar -xzf %{SOURCE1} -C upstream --strip-components=1

%build

%install
install -Dm755 omnibook-firmware-extract %{buildroot}%{_sbindir}/omnibook-firmware-extract
mkdir -p %{buildroot}%{_datadir}/%{name}
cp -a audioreach-topology %{buildroot}%{_datadir}/%{name}/
cp -a upstream %{buildroot}%{_datadir}/%{name}/audioreach-topology-upstream
mkdir -p %{buildroot}%{_sharedstatedir}/%{name} %{buildroot}%{_localstatedir}/cache/%{name}

%files
%license LICENSES/GPL-2.0.txt LICENSES/BSD-3-Clause.txt
%doc README.md
%{_sbindir}/omnibook-firmware-extract
%{_datadir}/%{name}
%dir %{_sharedstatedir}/%{name}
%dir %{_localstatedir}/cache/%{name}

%changelog
* Sat Dec 05 2026 omnibook-ultra-14-linux - 0.1.0-1
- First package
