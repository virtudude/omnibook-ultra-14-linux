# omnibook-firmware

`omnibook-firmware-extract` installs the firmware the HP OmniBook Ultra 14-kg0xxx needs from HP's Qualcomm driver pack. HP's files can't be redistributed, so this package holds only the extractor.

```
sudo omnibook-firmware-extract --download    # fetch SoftPaq sp174082 from HP and install from it
sudo omnibook-firmware-extract sp174082.exe  # or use your own copy (or a directory it was unpacked to)
sudo omnibook-firmware-extract --remove      # delete what it installed
```

Reboot afterwards. On a Live ISO, it starts the audio and compute DSPs instead, so no reboot is needed.

| From the driver pack | Installed to |
|---|---|
| `qcsubsys_ext_adsp8480_fix_listen_WHQL`: `qcadsp8480.mbn`, `adsp_dtbs.elf`, `adspr.jsn`, `adsps.jsn`, `adspua.jsn` | `/usr/lib/firmware/qcom/glymur/hp/omnibook-ultra-14-kg0xxx/` |
| `qcnspmcdm8480`: `qccdsp8480.mbn`, `cdsp_dtbs.elf` | same |
| `qcdx8480_5000`: `qcvss8480.mbn` | same |
| `qcnspmcdm8480/CDSP`: the compute DSP shells and libraries | `/usr/share/hexagon-dsp/glymur/HP/OmniBook-Ultra-14-kg0xxx/dsp/cdsp/` |
| `qcsubsys_ext_adsp8480_fix_listen_WHQL/ADSP`: `spv5_module.so.1`, `msppv5_module.so.1`, `SAPlusCmnModule.so.1` | `/usr/lib/dsp/adsp/` |
| `qcacsp_crd8480_KS_Position_WHQL/acdb_cal.acdb`, built into the speaker topology | `/usr/lib/firmware/qcom/glymur/GLYMUR-HP-OmniBook-Ultra-14-kg0xxx-tplg.bin` |

The DSP firmware also goes into the initramfs (`/etc/dracut.conf.d/90-omnibook-hp-firmware.conf`), and the extractor rebuilds it. The files are listed in `/var/lib/omnibook-firmware/manifest`; they aren't owned by the package, so run `omnibook-firmware-extract --remove` before removing it.

Only SoftPaq sp174082 (sha256 `98fe80a7588e1c3cc4a460726c9907e28a1fd6e5f18669d9187554804002c7dd`) is tested. Other packs install with a warning.
