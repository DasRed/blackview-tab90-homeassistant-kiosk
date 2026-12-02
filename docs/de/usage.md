---
title: Verwendung
description: Das Tab90-Wanddisplay aus Home Assistant steuern: MQTT-Entitäten von Kite, Befehle, Helligkeit nach Uhrzeit, Kite verlassen und Geräte sauber umbenennen.
order: 30
slug: verwendung
section: Details
---

Im Alltag ist das Tablet einfach ein Dashboard. Gesteuert wird es aus Home Assistant über MQTT: Kite meldet sich per
MQTT-Discovery als Gerät an, mit Entitäten unter dem Namen aus Schritt 6.

## Entitäten

| Entität                         | Zweck                                             |
|---------------------------------|---------------------------------------------------|
| `number.<name>_brightness`      | Bildschirmhelligkeit                              |
| `number.<name>_volume`          | Lautstärke                                        |
| `switch.<name>_screen`          | Bildschirm an/aus                                 |
| `switch.<name>_screensaver`     | Bildschirmschoner von Kite                        |
| `switch.<name>_fab`             | Kite-Schaltfläche am Rand ein- oder ausblenden    |
| `button.<name>_reload`          | Seite neu laden                                   |
| `button.<name>_navigate_home`   | zurück zur Startseite                             |
| `button.<name>_clear_cache`     | Cache der WebView leeren                          |
| `text.<name>_navigate_to`       | eine andere URL öffnen                            |
| `binary_sensor.<name>_dashboard` | Verbindung zum Dashboard (Überwachung von Kite)  |
| `binary_sensor.<name>_motion`   | Bewegung (nur mit Bewegungserkennung, im Setup aus) |
| `sensor.<name>_current_url`, `_app_version`, `_ip_address`, `_ram_usage`, `_uptime`, `_battery` | Sensoren |

`<name>` ist der Name in Kleinbuchstaben mit Unterstrichen, z. B. `walldisplay_wohnzimmer`.

## Helligkeit nach Uhrzeit

```yaml
automation:
  - alias: Wanddisplay abends dunkler
    triggers:
      - trigger: time
        at: "22:00:00"
    actions:
      - action: number.set_value
        target:
          entity_id: number.walldisplay_wohnzimmer_brightness
        data:
          value: 20
```

## Befehle per MQTT

Kite nimmt Befehle auf `kite-<seriennummer>/command/set` an. Die meisten gibt es auch als Entität, praktisch ist vor
allem `evaluate_js`: Es führt JavaScript in der geöffneten Seite aus.

```yaml
action: mqtt.publish
data:
  topic: kite-<seriennummer>/command/set
  payload: '{"action":"evaluate_js","value":"location.reload()"}'
```

> [!TIP]
> Kite hat im Release-Build keine Remote-Fehlersuche. Um etwas in der Seite nachzumessen, schreib das Ergebnis per
> `evaluate_js` in die URL, etwa `location.replace(location.pathname + '?vh=' + innerHeight)`, und lies es am Sensor
> `current_url` ab.

## Kite verlassen

Die Schaltfläche am Rand öffnet Kites Seitenleiste mit den Einstellungen. Alternativ in Kite unter Resilience die
„Volume-button gesture“ einschalten (mindestens dreimal die Lautstärketaste). Vom Mac aus:

```bash
adb shell am force-stop dev.kite.aos
adb shell am start -a android.settings.SETTINGS
```

Zurück zu Kite:

```bash
adb shell am force-stop com.android.settings
adb shell am start -n dev.kite.aos/presentation.feature.host.source.host.HostActivity
```

> [!IMPORTANT]
> Lass keine Einstellungen-App hinter Kite offen. Stürzt Kite ab, holt Android sonst die Einstellungen nach vorn
> statt Kite neu zu starten.

## Gerät umbenennen oder neu einrichten

Kite bildet die MQTT-Client-ID aus der Seriennummer (`kite-<seriennummer>`) und die IDs der Entitäten daraus
(`kite-<seriennummer>_brightness` …). Richtest du ein Tablet unter neuem Namen neu ein, erkennt Home Assistant es als
altes Gerät, und die Entitäten behalten ihre alten Namen. Deshalb vorher:

1. Home Assistant → **Einstellungen → Geräte & Dienste → MQTT** → Gerät öffnen
2. **⋮ → Löschen**

Home Assistant löscht dabei auch die gespeicherten Discovery-Einträge auf dem Broker. Das klappt nur, solange Kite auf
dem Tablet nicht mehr sendet. Danach `./setup.sh` mit dem neuen Namen.

## Kopfzeile und Seitenleiste ausblenden

Kite zeigt Home Assistant mit Kopfzeile und Seitenleiste. Für ein reines Dashboard eignet sich
[kiosk-mode](https://github.com/NemesisRE/kiosk-mode) aus HACS, z. B. gesteuert über den Benutzernamen des
Wanddisplays.
