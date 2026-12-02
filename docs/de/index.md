---
title: Überblick
description: Setup-Skript, das ein Blackview Tab90 mit Werks-Android 15 ohne Root zum Home-Assistant-Wanddisplay mit Kite AOS und MQTT-Anbindung macht.
order: 0
section: Einstieg
---

Das **Blackview Tab90 WiFi** ist ein günstiges Tablet mit Unisoc T606, 1280 × 800 Pixeln und Android 15. Mit diesem Kit wird
es zum Wanddisplay für Home Assistant: Ein Skript räumt das Tablet per ADB auf, stellt es ein und installiert
**Kite AOS** als einzigen Startbildschirm. Danach zeigt das Tablet im Vollbild dein Dashboard und lässt sich aus
Home Assistant per MQTT steuern – Helligkeit, Bildschirm an/aus, Neuladen, Seite wechseln.

Anders als beim [Weelikeit F83W](https://www.marco-starker.de/de/projekte/weelike-f83w-homeassistant-kiosk) gibt
es hier kein eigenes System-Image: Der Bootloader des Tab90 lässt sich nicht entsperren. Die Werksfirmware bleibt
drauf, alles läuft ohne Root. Warum das so ist und welche Fehler unterwegs gefunden und behoben wurden, steht unter
[Hintergrund](background.md).

## Was das Setup macht

- **118 Apps entfernt**, darunter Play Store, Play-Dienste, Google-Apps, Blackview-Apps, OTA-Updater und
  Werkstests. Übrig bleiben WebView, Tastatur und das, was Android zum Laufen braucht.
- **Kite AOS als einziger Startbildschirm**, mit der System-WebView. Stürzt Kite ab, startet Android es sofort
  neu, weil es keinen anderen Launcher mehr gibt.
- **Eigener Kite-Build** mit fünf Fixes: MQTT-Verbindung, Absturz des WebView-Renderers, Neustart nach nativem
  Absturz, verlorene Befehle nach einem Ausfall von Home Assistant und `vh`-Einheiten im Dashboard. Details unter
  [Kite-Build](kite.md).
- **Display bleibt am Netzteil an**, kein Sperrbildschirm, keine Animationen, keine Banner, Gestennavigation
- **Home Assistant per MQTT-Discovery**: Helligkeit, Lautstärke, Bildschirm, Neuladen, URL und Sensoren
  erscheinen als Gerät in Home Assistant.
- **Neustart-Test am Ende:** Das Skript startet das Tablet neu und prüft, ob es sauber hochkommt.

## Kompatibilität

| Was           | Getestet mit                                              |
|---------------|-----------------------------------------------------------|
| Gerät         | Blackview Tab90 WiFi, Unisoc T606 (`ums9230`), 4 GB RAM   |
| Firmware      | `Tab_90_WiFi_EEA_Q30_V1.0_A15_01_20250311V07`, Android 15 |
| Kite AOS      | 2.3.0 mit eigenen Patches (`2.3.0-dasred.5`)              |
| Rechner       | Mac mit `adb` (Homebrew)                                  |
| Home Assistant | mit MQTT-Broker (z. B. die Mosquitto-App)                |

Das Skript prüft Gerät und Firmware und fragt nach, bevor es auf einem anderen Stand weitermacht.

> [!CAUTION]
> Auf eigenes Risiko. Das Skript entfernt System-Apps für den Benutzer. Solange das Tablet startet, holt
> `./setup.sh --restore` sie zurück. Hängt es beim Start, hilft nur noch ein Werksreset, siehe
> [Fehlerbehebung](troubleshooting.md#tablet-hängt-in-der-boot-animation).

## Status

Im Einsatz an mehreren Tablets im Haus, Stand Dezember 2026. Die Fixes an Kite sind als Pull Requests beim
Kite-Projekt eingereicht. Solange sie nicht in einem offiziellen Release stecken, nutzt das Setup den eigenen Build
aus den [Releases](https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/releases).

## Credits

- [Kite AOS](https://github.com/andrew-malitchuk/kite-aos) von Andrew Malitchuk (Apache-2.0): die Kiosk-App,
  mit den Patches aus diesem Repo gebaut
- [Home Assistant](https://www.home-assistant.io): Dashboard und MQTT-Integration
