---
title: Overview
description: Setup script that turns a Blackview Tab90 on stock Android 15 into a Home Assistant wall panel with Kite AOS and MQTT, without unlocking or root.
order: 0
section: Getting started
---

The **Blackview Tab90 WiFi** is a cheap tablet with a Unisoc T606, 1280 × 800 pixels and Android 15. This kit turns
it into a Home Assistant wall panel: one script cleans up the tablet over ADB, sets it up and installs **Kite AOS**
as the only home app. Afterwards the tablet shows your dashboard in full screen and Home Assistant controls it over
MQTT – brightness, screen on/off, reload, switching pages.

Unlike the [Weelikeit F83W](https://www.marco-starker.de/en/projects/weelike-f83w-homeassistant-kiosk) there is no
custom system image: the Tab90's bootloader cannot be unlocked. The stock firmware stays, everything works without
root. Why, and which bugs were found and fixed along the way, is told under [Background](background.md).

## What the setup does

- **Removes 118 apps**, among them Play Store, Play services, Google apps, Blackview apps, the OTA updater and
  factory tests. What stays is the WebView, the keyboard and what Android needs to run.
- **Kite AOS as the only home app**, using the system WebView. If Kite crashes, Android restarts it right away
  because there is no other launcher left.
- **Own Kite build** with five fixes: MQTT connection, WebView renderer crashes, restart after native crashes, lost
  commands after a Home Assistant outage and `vh` units in dashboards. Details under [Kite build](kite.md).
- **Screen stays on while powered**, no lock screen, no animations, no banners, gesture navigation
- **Home Assistant via MQTT discovery**: brightness, volume, screen, reload, URL and sensors show up as a device in
  Home Assistant.
- **Reboot test at the end:** the script reboots the tablet and checks that it comes up cleanly.

## Compatibility

| What           | Tested with                                               |
|----------------|-----------------------------------------------------------|
| Device         | Blackview Tab90 WiFi, Unisoc T606 (`ums9230`), 4 GB RAM   |
| Firmware       | `Tab_90_WiFi_EEA_Q30_V1.0_A15_01_20250311V07`, Android 15 |
| Kite AOS       | 2.3.0 with own patches (`2.3.0-dasred.5`)                 |
| Computer       | Mac with `adb` (Homebrew)                                 |
| Home Assistant | with an MQTT broker (e.g. the Mosquitto app)              |

The script checks device and firmware and asks before it continues on anything else.

> [!CAUTION]
> Use at your own risk. The script removes system apps for the user. As long as the tablet boots,
> `./setup.sh --restore` brings them back. If it hangs while booting, only a factory reset helps, see
> [Troubleshooting](troubleshooting.md#tablet-hangs-in-the-boot-animation).

## Status

In use on several tablets in the house as of December 2026. The Kite fixes are submitted as pull requests to the
Kite project. Until they are part of an official release, the setup uses its own build from the
[releases](https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/releases).

## Credits

- [Kite AOS](https://github.com/andrew-malitchuk/kite-aos) by Andrew Malitchuk (Apache-2.0): the kiosk app, built
  with the patches from this repo
- [Home Assistant](https://www.home-assistant.io): dashboard and MQTT integration
