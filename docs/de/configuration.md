---
title: Konfiguration
description: Was setup.sh am Blackview Tab90 ändert: entfernte Apps, Systemeinstellungen, Rechte und Startbildschirm für Kite und die Kite-Konfiguration für Home Assistant.
order: 20
slug: konfiguration
section: Details
---

Das Setup ändert nichts an der System-Partition, alles läuft über `adb` ohne Root. Diese Seite erklärt, was das
Skript einstellt.

## Entfernte Apps

[`src/removed-apps.txt`](https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/blob/main/src/removed-apps.txt)
listet 118 Pakete, die das Skript mit `pm uninstall -k --user 0` entfernt. Die APKs bleiben auf der gesperrten
System-Partition, sie sind nur für den Benutzer weg.

| Gruppe                     | Beispiele                                                                 |
|----------------------------|---------------------------------------------------------------------------|
| Google-Apps                | Play Store, Chrome, YouTube, Maps, Gmail, Assistant, Fotos                |
| Google-Dienste             | Play-Dienste, Services Framework, Einrichtungsassistent, Werbedienste, Telemetrie |
| Blackview                  | App-Updater, App-Sperre, Systemmanager, Designs, Wetter, Telemetrie       |
| Firmware und Werkstests    | OTA-Updater, Engineer Mode, Kamera- und GPS-Tests                         |
| AOSP/Unisoc                | Kamera, Galerie, Uhr, Rechner, Radio, Bildschirmschoner, Druckdienste     |

Bewusst **nicht** in der Liste, weil sie gebraucht werden:

| Paket                                   | Grund                                                        |
|-----------------------------------------|--------------------------------------------------------------|
| `com.google.android.webview`            | WebView für das Dashboard                                    |
| `com.google.android.sdksandbox`         | ohne sie stürzt der Systemprozess bei jedem Start ab (Bootschleife) |
| `com.google.android.inputmethod.latin`  | Tastatur für Anmeldung und WLAN-Passwort                     |
| `com.google.android.apps.wellbeing`     | ohne Digital Wellbeing stürzt die Einstellungen-App ab       |
| `com.google.android.documentsui`        | Dateiauswahl für den Import der Kite-Konfiguration           |
| Kern-Module, Telefonie, `com.unisoc.*`  | Berechtigungen, Installation, Systemdienste                  |

Den **Blackview-Launcher** entfernt das Skript erst in Schritt 5, wenn Kite Startbildschirm ist. Läge er noch unter
Kite, käme er nach einem Absturz von Kite nach vorn. Ohne ihn startet Android Kite als einzigen Startbildschirm neu.

Den **Play Store** entfernt das Skript absichtlich: Jedes WebView-Update aus dem Store beendet die Kiosk-App, Fully
Kiosk etwa startete danach nicht wieder. Ohne Store bleiben Tablet und WebView auf dem getesteten Stand.

## Systemeinstellungen

| Einstellung                                  | Wert     | Wirkung                                       |
|----------------------------------------------|----------|-----------------------------------------------|
| `stay_on_while_plugged_in`                   | `7`      | Display bleibt an, solange Strom anliegt      |
| `screen_off_timeout`                         | Maximum  | kein Ausschalten nach Zeit                    |
| `screen_brightness_mode`                     | `0`      | keine automatische Helligkeit                 |
| Bildschirmschoner                            | aus      | auch nicht am Dock oder im Ruhezustand        |
| Sperrbildschirm                              | aus      | `locksettings set-disabled true`              |
| `heads_up_notifications_enabled`             | `0`      | keine Banner über dem Dashboard               |
| Animationen (Fenster, Übergänge, Dauer)      | `0`      | keine Animationen                             |
| `low_power`                                  | `0`      | kein Energiesparmodus                         |
| Navigation                                   | Gesten   | Kite blendet die Leisten im Vollbild aus      |
| `show_first_crash_dialog`, `hide_error_dialogs` | `0`, `1` | keine Absturzdialoge auf dem Wanddisplay   |

## Kite: Rechte und Startbildschirm

- **Berechtigungen** aus dem Einrichtungsassistenten vorab: Kamera, Mikrofon, Benachrichtigungen
- **Sonderrechte:** Einblenden über anderen Apps (Rückkehr zum Kiosk, Start nach dem Booten), Systemeinstellungen
  ändern (Helligkeit), exakte Alarme (tägliches Neuladen, Neustart nach Absturz), Ausführen im Hintergrund
- **Akku:** von der Akkuoptimierung ausgenommen, Standby-Bucket `active`
- **Geräteadministrator:** damit Kite den Bildschirm per MQTT ausschalten kann. Kite ist **kein** Geräteeigentümer.
- **Startbildschirm:** Kite bekommt die Rolle `HOME`, der Blackview-Launcher wird entfernt.

Kite sperrt das Tablet über Vollbild, Auto-Rückkehr und die Rolle als einziger Startbildschirm, nicht über den
Lock-Task-Modus von Android.

## Kite-Konfiguration

Das Skript schreibt je Tablet eine `kite-config.json` im Export-Format von Kite und legt sie zum Import aufs Tablet:

| Feld                  | Wert                                   |
|-----------------------|----------------------------------------|
| `dashboardUrl`        | `DASHBOARD_URL` aus `kite.env`         |
| `webEngine`           | `AndroidWebView`                       |
| `isAutoReturnEnabled` | `true`                                 |
| `mqttIp`, `mqttPort`, `mqttUsername` | aus `kite.env`          |
| `mqttClientId`        | `kite-<seriennummer>`                  |
| `mqttFriendlyName`    | Name des Displays aus Schritt 6        |
| `isMqttEnabled`       | `true`                                 |
| `isMotionEnabled`     | `false`                                |

Nicht im Import und deshalb von Hand: das MQTT-Passwort und die Resilience-Einstellungen („Scheduled reload“ um 3 Uhr).

> [!NOTE]
> Bewegungserkennung und Kamera-Streaming sind aus. Kites Streaming wäre ein MJPEG-Server auf Port 8080 ohne Passwort,
> im ganzen Netz sichtbar.

## Dateien im Repo

| Datei                        | Inhalt                                                       |
|------------------------------|--------------------------------------------------------------|
| `setup.sh`                   | das Setup-Skript                                             |
| `src/removed-apps.txt`       | entfernte Apps                                               |
| `kite.env.example`           | Vorlage für `kite.env`                                       |
| `kite/version.env`           | Kite-Version, Upstream-Repo und Tag                          |
| `kite/patches/*.patch`       | die fünf Fixes an Kite                                       |
| `tools/build-kite.sh`        | baut die Kite-APK, siehe [Kite-Build](kite.md)               |
