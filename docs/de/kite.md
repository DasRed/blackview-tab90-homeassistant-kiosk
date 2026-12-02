---
title: Kite-Build
description: Warum das Setup einen eigenen Build von Kite AOS nutzt, welche fünf Fehler die Patches beheben und wie du die APK lokal oder per GitHub Actions baust.
order: 40
slug: kite-build
section: Details
---

[Kite AOS](https://github.com/andrew-malitchuk/kite-aos) ist eine Kiosk-App für Smart-Home-Dashboards. Version 2.3.0
hatte auf dem Tab90 fünf Fehler, die ein Wanddisplay unbrauchbar machen. Die Fixes liegen als Patches im Repo und
sind als Pull Requests beim Kite-Projekt eingereicht. Bis sie in einem offiziellen Release stecken, baut dieses Repo
Kite selbst.

## Die fünf Fixes

| Patch                            | Fehler                                                                 | Fix                                                        |
|----------------------------------|------------------------------------------------------------------------|------------------------------------------------------------|
| `01-mqtt5-will-properties.patch` | Mit MQTT 5 und Last Will ohne `willProperties` schickt Kite nie ein CONNECT, die Verbindung kommt nie zustande. | leere `willProperties` mitgeben |
| `02-renderer-gone-recreate.patch` | Stirbt der Renderer-Prozess der WebView, hängt Kite für immer auf dem Lade-Logo. | WebView verwerfen und neu bauen; der Absturz zählt nicht mehr als Seitenfehler |
| `03-native-crash-relaunch.patch` | Kite startet sich nur nach Java-Abstürzen neu, nicht nach nativen (Mali-GPU-Treiber im GPU-Thread der WebView). | beim nächsten Start `getHistoricalProcessExitReasons` lesen und wie nach einem Java-Absturz neu starten |
| `04-engine-command-queue.patch`  | Nach einem Ausfall von Home Assistant über 20 Sekunden ging der Befehl „fortsetzen“ verloren, die WebView blieb pausiert und das Dashboard eingefroren. | Befehle an die WebView in einer Warteschlange der Reihe nach abarbeiten |
| `05-webview-match-parent.patch`  | Die WebView hängt mit `WRAP_CONTENT` im Layout, Chromium rechnet dann mit Layout-Höhe 0: `100vh` ist 0, Dashboards mit `calc(100vh - …)` fallen auf einen Strich zusammen. | WebView mit `MATCH_PARENT` einhängen |

Wie die Fehler gefunden wurden, steht unter [Hintergrund](background.md).

## Was gebaut wird

[`kite/version.env`](https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/blob/main/kite/version.env) legt
Upstream-Repo, Tag und eigene Version fest:

| Name           | Wert                                           |
|----------------|------------------------------------------------|
| `KITE_REPO`    | `https://github.com/andrew-malitchuk/kite-aos.git` |
| `KITE_TAG`     | `2.3.0`                                        |
| `KITE_VERSION` | `2.3.0-dasred.5`                               |

`tools/build-kite.sh` klont den Tag, wendet die Patches aus `kite/patches/` der Reihe nach an, setzt `versionName`,
baut nur für `arm64-v8a` und erzeugt den Release-Build der Variante `foss`/`mobile`. Heraus kommen
`out/kite-aos-<version>-arm64.apk` und `out/SHA256SUMS`.

## Selbst bauen

Voraussetzungen: JDK 21, `git`, `python3` und ein Android-SDK (`ANDROID_HOME`).

Die Werte zum Signieren liest das Skript aus der Umgebung oder aus `kite.env`, falls vorhanden:

```bash
KITE_KEYSTORE=/pfad/zu/kite-release.p12
KITE_KEY_ALIAS=kite-release
KITE_KEY_PASSWORD=…
```

```bash
export ANDROID_HOME=~/Library/Android/sdk
tools/build-kite.sh
```

Ohne `KITE_KEYSTORE` bleibt die APK unsigniert, gut für einen Probebau. Danach APK und `SHA256SUMS` nach `apk/`
legen, dann nimmt `setup.sh` sie statt des Downloads.

> [!IMPORTANT]
> Updates über ein installiertes Kite gehen nur mit demselben Schlüssel (`adb install -r`, Einstellungen bleiben).
> Mit einem anderen Schlüssel muss Kite erst deinstalliert werden, die Kite-Einstellungen gehen dann verloren.

> [!TIP]
> Der Build braucht viel Speicher. Mit wenig RAM bricht R8 ab, wenn nebenbei andere Gradle- oder Kotlin-Daemons
> laufen. Das Skript baut deshalb ohne Daemon, mit einem Worker und kompiliert Kotlin im selben Prozess. Antwortet
> Maven Central mit 429, versucht es den Build bis zu dreimal.

## Workflow „Build Kite“

[`.github/workflows/build-kite.yml`](https://github.com/DasRed/blackview-tab90-homeassistant-kiosk/blob/main/.github/workflows/build-kite.yml)
baut die APK in drei Fällen:

| Auslöser                                      | Ergebnis                                      |
|-----------------------------------------------|-----------------------------------------------|
| Pull Request mit Änderungen an `kite/` oder am Build-Skript | unsignierte APK als Artefakt, 3 Tage |
| Push auf `main` mit Änderungen an `kite/` oder am Build-Skript | signierte APK als Release `kite-<KITE_VERSION>`; gibt es das Release schon, nur als Artefakt |
| Manuell (Actions → Build Kite → Run workflow) | signiert, wahlweise als Release               |

Zum Signieren braucht das Repo drei Secrets:

| Secret                 | Inhalt                                    |
|------------------------|-------------------------------------------|
| `KITE_KEYSTORE_BASE64` | PKCS12-Keystore, Base64-kodiert           |
| `KITE_KEY_ALIAS`       | Alias des Schlüssels                      |
| `KITE_KEY_PASSWORD`    | Passwort von Keystore und Schlüssel       |

```bash
base64 -i kite-release.p12 | gh secret set KITE_KEYSTORE_BASE64 --repo DasRed/blackview-tab90-homeassistant-kiosk
gh secret set KITE_KEY_ALIAS --repo DasRed/blackview-tab90-homeassistant-kiosk
gh secret set KITE_KEY_PASSWORD --repo DasRed/blackview-tab90-homeassistant-kiosk
```

## Neue Version veröffentlichen

1. Patch in `kite/patches/` ergänzen oder ändern und `KITE_VERSION` in `kite/version.env` hochzählen
   (z. B. `2.3.0-dasred.6`). Im Pull Request baut der Workflow zur Probe.
2. Auf `main` baut der Workflow signiert und veröffentlicht das Release `kite-2.3.0-dasred.6` samt Tag. Ohne neue
   `KITE_VERSION` gibt es kein neues Release, der Build landet dann nur als Artefakt.
3. `setup.sh` lädt die neue Version beim nächsten Lauf. Auf schon eingerichteten Tablets reicht
   `adb install -r apk/kite-aos-<version>-arm64.apk`.

Steckt ein Fix in einem offiziellen Kite-Release, fällt der Patch weg. Sind alle drin, kann `KITE_TAG` auf das neue
Release zeigen und der eigene Build entfallen.
