---
title: Fehlerbehebung
description: Was tun, wenn das Tab90 in der Boot-Animation hängt, die Tastatur sofort verschwindet, das Dashboard leer bleibt oder Kite nicht im Vordergrund ist.
order: 50
slug: fehlerbehebung
section: Details
---

## Werkzeuge

Die meisten Fragen beantworten diese Befehle, alle nur lesend:

| Befehl                                                         | Zeigt                                              |
|----------------------------------------------------------------|----------------------------------------------------|
| `adb logcat -d -b crash`                                       | Abstürze (Java und Systemprozess)                  |
| `adb shell dumpsys dropbox --print SYSTEM_TOMBSTONE`           | native Abstürze mit Stacktrace                     |
| `adb shell dumpsys activity exit-info dev.kite.aos`            | warum Kite zuletzt beendet wurde                   |
| `adb shell dumpsys activity services dev.kite.aos`             | `SandboxedProcessService` = WebView läuft          |
| `adb shell dumpsys input_method`                               | wann die Tastatur ein- und ausgeblendet wurde      |
| `adb exec-out screencap -p > screen.png`                       | Bildschirmfoto                                     |

Kites eigene Logzeilen verwirft das Tablet schnell. Die HA-Historie der Kite-Entitäten (`dashboard`, `uptime`,
`current_url`) ist oft aufschlussreicher.

## Tablet hängt in der Boot-Animation

Bleibt das Tablet nach einem Neustart im Blackview-Logo stehen, stürzt meist der Systemprozess bei jedem Start ab.
`adb` funktioniert in diesem Zustand oft noch:

```bash
adb logcat -d -b crash | grep -A4 "FATAL EXCEPTION IN SYSTEM PROCESS"
```

Bekannter Fall: Fehlt `com.google.android.sdksandbox`, bricht der Paketmanager mit
`There should exactly one sdk sandbox package; found 0` ab. Ohne Paketmanager gibt es weder `pm` noch
`cmd package`, und ohne Root kommt niemand an `/data/system`. `./setup.sh --restore` hilft dann nicht mehr, nur ein
Werksreset:

1. `adb reboot recovery` oder Tablet aus und **Lauter + Ein/Aus** gedrückt halten
2. **Wipe data/factory reset**, danach **Reboot system now**
3. das Paket aus `src/removed-apps.txt` streichen und `./setup.sh` neu starten

Der Neustart-Test in Schritt 7 fängt solche Fälle ab, bevor das Tablet an die Wand kommt.

## Tastatur geht auf und sofort wieder zu

Dann stürzt meist Gboard ab, nicht Kite. In `adb shell dumpsys input_method` zeigt Gboards „CrashDataStore“ die
Abstürze (`signal: 11`), danach steht Gboard im „Crash Recovery“-Modus. Geholfen hat, Gboards Daten zu löschen:

```bash
adb shell pm clear com.google.android.inputmethod.latin
```

Beobachtet auf einem Tablet nach dem Werksreset: Gboard stürzte nativ im AdServices-Teil des Frameworks ab. Die
AdServices-Pakete zurückzuholen half nicht, `pm clear` schon.

## Dashboard bleibt leer oder ist nur ein schmaler Balken

Sieht ein Dashboard in Kite wie ein dünner Strich aus, im Browser oder in Fully aber richtig, nutzt es vermutlich
`vh`-Einheiten (etwa ein `layout-card`-Grid mit `height: calc(100vh - …)`). Vor Fix 5 war `100vh` in Kite 0. Prüf
mit `adb shell dumpsys package dev.kite.aos | grep versionName`, ob mindestens `2.3.0-dasred.5` installiert ist.

Bleibt das Dashboard ganz weiß oder hängt auf dem Lade-Logo, ist meist der Renderer der WebView abgestürzt. Mit
Fix 2 baut Kite die WebView dann neu. Hilft das nicht: `button.<name>_reload` oder `button.<name>_clear_cache`.

## Kite stürzt ab

Auf dem T606 stürzt Kite mehrmals täglich nativ ab, im Mali-GPU-Treiber (`libGLES_mali.so`) des GPU-Threads der
WebView. Weil Kite der einzige Startbildschirm ist, startet Android es sofort neu, und Fix 3 startet es auch nach
nativen Abstürzen. Was zuletzt passiert ist:

```bash
adb shell dumpsys activity exit-info dev.kite.aos | head -40
```

## Eine andere App ist vorne

- **Einstellungen nach einem Absturz:** Lag eine Einstellungen-Aufgabe unter Kite, holt Android sie nach vorn. Das
  Skript schließt die Einstellungen deshalb am Ende. Von Hand: `adb shell am force-stop com.android.settings`.
- **Blackview-Launcher:** Steht er noch da, war Kite beim Setup nicht Startbildschirm. `./setup.sh` noch einmal
  laufen lassen.
- **Fully Kiosk oder ein anderer Launcher:** als Geräteadministrator deaktivieren und deinstallieren, siehe
  [Installation](installation.md#umstieg-von-fully-kiosk).

## Einstellungen-App stürzt ab

Meldet das Skript in Schritt 3 einen Absturz der Einstellungen-App, wird ein entferntes Paket gebraucht.
Digital Wellbeing (`com.google.android.apps.wellbeing`) ist so ein Fall, das Skript holt es selbst zurück. Bei anderen
Paketen: `./setup.sh --restore`, das Paket aus der Liste streichen, neu einrichten.

## Kite verbindet sich nicht mit MQTT

- Passwort in Kite unter Einstellungen → MQTT eingetragen?
- Erreicht das Tablet den Broker? Interne Namen lösen nur über einen DNS im Heimnetz auf.
- Das offizielle Kite 2.3.0 verbindet sich mit MQTT 5 und Last Will nie, erst mit Fix 1. Läuft der eigene Build?
