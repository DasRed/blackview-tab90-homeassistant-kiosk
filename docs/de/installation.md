---
title: Installation
description: Blackview Tab90 mit setup.sh einrichten, mit Voraussetzungen, kite.env, den sieben Schritten bis zum Neustart-Test und dem Umstieg von Fully Kiosk.
order: 10
slug: installation
section: Einstieg
---

Alles läuft über ein Skript: `setup.sh`. Es führt Schritt für Schritt durch, wartet auf Eingaben am Tablet und lässt
sich jederzeit neu starten. Erledigte Schritte erkennt es und macht trotzdem alles noch einmal sauber. Die Ausgaben
des Skripts sind auf Englisch.

## Voraussetzungen

- **Mac** mit Homebrew. Fehlt `adb`, installiert das Skript `android-platform-tools`.
- **USB-Datenkabel**: Reine Ladekabel reichen nicht.
- **Tablet am Netzteil** oder mindestens 30 % Akku
- **Home Assistant mit MQTT-Broker** und einem MQTT-Benutzer für die Wanddisplays
- ein **Home-Assistant-Benutzer** für das Wanddisplay

## Herunterladen und starten

```bash
git clone https://github.com/DasRed/blackview-tab90-homeassistant-kiosk.git
cd blackview-tab90-homeassistant-kiosk
cp kite.env.example kite.env
./setup.sh
```

Vor dem ersten Lauf trägst du in `kite.env` deine Werte ein, siehe unten.

Die Kite-APK liegt nicht im Repository. Beim ersten Start lädt das Skript sie aus dem
[Release](https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/releases) `kite-<version>` nach `apk/` und
prüft die Prüfsumme. Liegt dort schon eine passende APK samt `SHA256SUMS`, etwa aus einem eigenen
[Build](kite.md#selbst-bauen), nimmt es diese.

## kite.env

`kite.env` enthält die Adresse von Home Assistant und die MQTT-Daten. Die Datei gilt für alle Tablets, ist von Git
ausgenommen und wird von keinem Skript geschrieben. Fehlt sie oder fehlen `DASHBOARD_URL` bzw. `MQTT_HOST`, bricht
`setup.sh` mit einem Hinweis ab. Als Vorlage dient `kite.env.example`:

| Name            | Standard                       | Beschreibung                                         |
|-----------------|--------------------------------|------------------------------------------------------|
| `DASHBOARD_URL` | `http://homeassistant.local:8123` | Startseite in Kite, ohne Pfad startet das Standard-Dashboard des Benutzers |
| `MQTT_HOST`     | `homeassistant.local`          | Host oder IP des MQTT-Brokers                        |
| `MQTT_PORT`     | `1883`                         | Port des Brokers                                     |
| `MQTT_USER`     | leer                           | MQTT-Benutzer                                        |

Optional stehen dort auch die Werte zum Signieren für den [Kite-Build](kite.md#selbst-bauen).

> [!NOTE]
> Das MQTT-Passwort landet nie in einer Datei. Du trägst es in Schritt 6 direkt in Kite ein.

## Die sieben Schritte

| Schritt | Was passiert                                                   | Deine Aufgabe                                      |
|---------|----------------------------------------------------------------|----------------------------------------------------|
| 1       | `adb` prüfen, Kite-APK laden und prüfen, `kite.env` lesen       | –                                                  |
| 2       | Tablet erkennen und prüfen (Gerät, Firmware, Akku, Konten)      | Entwickleroptionen und USB-Debugging an, Abfrage bestätigen |
| 3       | 118 Apps entfernen, selbst installierte Apps anbieten           | Frage zu zusätzlichen Apps beantworten             |
| 4       | Kite installieren                                              | –                                                  |
| 5       | System einstellen, Kite als Startbildschirm, Blackview-Launcher entfernen | –                                       |
| 6       | Kite-Konfiguration aufs Tablet legen                           | in Kite importieren, MQTT-Passwort, Resilience, bei Home Assistant anmelden |
| 7       | Neustart-Test                                                  | warten                                             |

### Schritt 2: Tablet vorbereiten

Auf dem Tablet im Werkszustand:

1. Einrichtung bis zum Startbildschirm durchklicken, das Google-Konto überspringen.
2. **Einstellungen → Über das Tablet** → 7-mal auf **Build-Nummer** tippen.
3. **Einstellungen → System → Entwickleroptionen** → **USB-Debugging** einschalten.
4. Tablet per Datenkabel an den Mac anschließen und „USB-Debugging zulassen?“ bestätigen.

> [!IMPORTANT]
> Es darf nur ein Android-Gerät am Mac hängen, sonst bricht das Skript ab. Ist ein Google-Konto angemeldet, empfiehlt
> das Skript vorher einen Werksreset.

### Schritt 6: Kite einrichten

Das Skript legt `Download/kite-config.json` aufs Tablet und startet Kite. Dort:

1. Im Einrichtungsassistenten sind die Berechtigungen schon erteilt → **Weiter**, Dashboard-URL bestätigen →
   **Fertig**.
2. Einstellungen öffnen (Schaltfläche am Rand) → **Konfiguration importieren** → `Download/kite-config.json`.
3. **Einstellungen → MQTT**: Passwort eintragen.
4. **Einstellungen → Resilience**: „Scheduled reload“ an, Stunde 3.
5. Im Dashboard mit dem Wanddisplay-Benutzer bei Home Assistant anmelden und das Dashboard wählen.

Danach im Skript mit Enter weiter. Es prüft, ob Kite mit der System-WebView läuft, und löscht die
Konfigurationsdatei wieder vom Tablet.

Den Namen des Displays fragt das Skript vorher ab. Er wird zum Gerätenamen in Home Assistant und damit zum Präfix der
Entitäten, z. B. `Walldisplay Wohnzimmer` → `number.walldisplay_wohnzimmer_brightness`.
Kite erlaubt nur `A-Z a-z 0-9 _ - .` und Leerzeichen; Umlaute schreibt das Skript um.

### Schritt 7: Neustart-Test

Manche fehlenden Systempakete fallen erst beim nächsten Start auf. Das Skript startet das Tablet deshalb einmal neu,
wartet auf den Systemstart und auf Kite. Kommt das Tablet nicht hoch, zeigt es den Absturz des Systemprozesses und
bricht ab, siehe [Fehlerbehebung](troubleshooting.md#tablet-hängt-in-der-boot-animation).

## Umstieg von Fully Kiosk

Läuft auf dem Tablet bisher Fully Kiosk:

1. In Fully die Kiosk-Sperre ausschalten.
2. **Einstellungen → Sicherheit → Geräteadministrator-Apps** → Fully deaktivieren. Sonst lässt es sich nicht
   deinstallieren und bleibt als zweiter Launcher stehen.
3. `./setup.sh` starten und in Schritt 3 die Frage nach den zusätzlich installierten Apps mit `y` beantworten.

Die Fully-Integration in Home Assistant entfernst du danach selbst.

## Protokolle

Jeder Lauf schreibt ein Protokoll nach `logs/setup-<datum>.log`. Dazu kommen die Geräte-Eigenschaften (`getprop`)
und die Kite-Konfiguration je Tablet.

## Rückgängig machen

```bash
./setup.sh --restore
```

holt die entfernten System-Apps zurück und macht den Blackview-Launcher wieder zum Startbildschirm. Das geht nur,
solange das Tablet noch startet. Sonst hilft ein Werksreset: Tablet aus, **Lauter + Ein/Aus** → Recovery →
**Wipe data/factory reset**.
