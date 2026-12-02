# blackview-tab90-homeassistant-kiosk

Setup kit that turns a **Blackview Tab90 WiFi** (Unisoc T606, stock Android 15) into a Home Assistant wall panel –
without unlocking the bootloader and without root. One script removes everything a wall panel does not need over ADB,
sets the system up and installs a patched **Kite AOS** as the only home app, controlled from Home Assistant via MQTT.

Documentation: https://www.marco-starker.de/en/projects/blackview-tab90-homeassistant-kiosk/docs
(Deutsch: https://www.marco-starker.de/de/projekte/blackview-tab90-homeassistant-kiosk/doku)

> [!CAUTION]
> Use at your own risk. The script removes system apps for the user. `./setup.sh --restore` brings them back as long
> as the tablet still boots; otherwise only a factory reset helps.

## Quick start

Requires a Mac with Homebrew, a USB data cable and Home Assistant with an MQTT broker. Missing `adb` is installed
through Homebrew.

```bash
git clone https://github.com/DasRed/blackview-tab90-homeassistant-kiosk.git
cd blackview-tab90-homeassistant-kiosk
cp kite.env.example kite.env   # then fill in your values
./setup.sh
```

The script downloads the Kite APK from the [releases](https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/releases),
reads the Home Assistant URL and MQTT data from `kite.env` (copy `kite.env.example`) and guides through seven steps: prerequisites, connect
the tablet, remove apps, install Kite, system settings, set up Kite and a final reboot test. It can be run again at
any time.

Tested with firmware `Tab_90_WiFi_EEA_Q30_V1.0_A15_01_20250311V07`.

## Kite AOS

The setup uses its own build of Kite AOS 2.3.0 with five fixes (`kite/patches/`): MQTT 5 connection, WebView renderer
crashes, restart after native crashes, lost commands after a Home Assistant outage and `vh` units in dashboards. The
fixes are submitted upstream. `tools/build-kite.sh` builds the APK, GitHub Actions publishes it as a release, see the
documentation.

## Credits

- [Kite AOS](https://github.com/andrew-malitchuk/kite-aos) by Andrew Malitchuk (Apache-2.0) – the kiosk app, built
  with the patches from this repository
- [Home Assistant](https://www.home-assistant.io) – dashboard and MQTT integration

## License

The scripts and files in this repository are licensed under [MIT](LICENSE). The Kite APK published as a release is
licensed under Apache-2.0 like Kite AOS itself; the changes are the patches in `kite/patches/`.
