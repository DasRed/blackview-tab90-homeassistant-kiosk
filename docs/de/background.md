---
title: Hintergrund
description: Wie das Projekt entstand: gesperrter Bootloader, Werksfirmware statt LineageOS, Kite statt Home-Assistant-App und die Fehlersuche hinter den fünf Kite-Fixes.
order: 60
slug: hintergrund
section: Hintergrund
---

Nach den [Weelikeit F83W](https://www.marco-starker.de/de/projekte/weelike-f83w-homeassistant-kiosk) kamen vier
Blackview Tab90 dazu. Der Plan war derselbe: Bootloader entsperren, schlankes System flashen, Home Assistant als
Startbildschirm. Es kam anders.

## Der Bootloader bleibt zu

Die Eckdaten: Unisoc T606 (`ums9230`), 4 GB RAM, Android 15 mit 64-Bit-Userspace, A/B mit Virtual A/B, Vendor auf
Android 13. Die Entwickleroptionen erlauben das Entsperren (`oem_unlock_allowed=1`), aber `fastboot oem unlock`
antwortet nur mit „Unlock bootloader fail“, ohne Bestätigungsdialog am Tablet. Auch der Unisoc-Weg über den
SPD-Download-Modus und ein signiertes `fastboot` (`ums9230_universal_unlock`) brachte nichts.

**Entscheidung:** Die Werksfirmware bleibt. Statt eines eigenen Images räumt ein Skript das System per ADB auf, ganz
ohne Root. Dabei gilt: so wenig wie möglich. Übrig bleiben nur WebView, Touch, WLAN, Helligkeit und Ein/Aus – Play
Store und Play-Dienste fliegen mit raus. Updates braucht das Wanddisplay nicht, es soll laufen.

## Kite statt Home-Assistant-App

Beim F83W ist die Home-Assistant-App der Startbildschirm. Ohne Root fehlt hier der Wächter, der sie im Vordergrund
hält, und die App lässt sich einfach verlassen. Auf einem Lenovo-Tablet und einem Blackview mit Fully Kiosk zeigte
sich außerdem: Fully wird bei jedem WebView-Update aus dem Play Store beendet und startet nicht wieder.

Die Wahl fiel auf [Kite AOS](https://github.com/andrew-malitchuk/kite-aos): eine Kiosk-App mit MQTT-Anbindung an Home
Assistant, Neustart nach Abstürzen und geplantem Neuladen. Kite wird einziger Startbildschirm, der Blackview-Launcher
fliegt raus. Stürzt Kite ab, startet Android es als Startbildschirm sofort neu.

Zuerst lief Kite mit GeckoView statt der System-WebView, um WebView-Problemen aus dem Weg zu gehen. Auf dem T606
stürzte Gecko aber nativ ab (SIGSEGV in `libxul`), noch am selben Abend ging es zurück zur Android-WebView.

## Fünf Fehler in Kite

Im Dauerbetrieb zeigten sich nacheinander fünf Fehler. Jeder ist als Patch behoben und beim Kite-Projekt eingereicht
(Pull Requests #29, #30, #32, #34 und ein weiterer für die `vh`-Einheiten).

1. **MQTT verbindet nie.** Kite nutzt MQTT 5 mit Last Will. Die MQTT-Bibliothek dereferenziert dabei
   `willProperties` mit `!!`, Kite setzte sie nicht – das CONNECT-Paket wurde nie gebaut, der Socket blieb offen.
2. **Ewiges Lade-Logo.** Der Renderer-Prozess der WebView stirbt auf dem T606 gelegentlich. Kite merkte das, baute
   die WebView aber nicht neu. Jetzt wird sie verworfen und frisch erzeugt.
3. **Kein Neustart nach nativem Absturz.** Mehrmals am Tag stürzt Kite im Mali-GPU-Treiber ab. Kites Neustart griff
   nur bei Java-Abstürzen. Jetzt liest Kite beim nächsten Start den Grund des letzten Endes und startet sich auch nach
   nativen Abstürzen neu.
4. **Eingefrorenes Dashboard.** Eines Morgens stand das Dashboard seit Stunden still. Die Spur: Renderer-Absturz um
   01:24, Kites Verbindungsüberwachung pausiert nach 20 Sekunden die WebView, kurz darauf kommt „fortsetzen und neu
   laden“ – aber Kite hielt Befehle in einem einzigen Zustandswert, „fortsetzen“ wurde vom „neu laden“ überschrieben. Die
   WebView blieb pausiert, auch das geplante Neuladen um 3 Uhr wurde nie fertig. Jetzt laufen die Befehle durch eine
   Warteschlange.
5. **Dashboard als Strich.** Ein neues Dashboard mit `layout-card` zeigte in Kite nur einen dünnen Balken, in Fully
   lief es. WebView-Version (127 gegen 157), Benutzer und kiosk-mode waren es nicht. Nachgemessen per `evaluate_js`:
   `innerHeight` war 870, aber `calc(100vh - 64px)` ergab 0. Kite hängt die WebView mit `WRAP_CONTENT` ein, Chromium
   rechnet dann mit Layout-Höhe 0. Mit `MATCH_PARENT` stimmt `vh` wieder.

## Was sonst noch auffiel

- **Bootschleife beim Neustart.** Zwei Tablets hingen nach einem Neustart in der Boot-Animation. Die Liste der
  entfernten Apps enthielt `com.google.android.sdksandbox`, ohne das der Paketmanager von Android 15 nicht startet.
  Im laufenden Betrieb fällt das nicht auf, erst beim nächsten Start – und dann hilft nur ein Werksreset. Seitdem
  startet das Skript das Tablet am Ende einmal neu und prüft, ob es hochkommt.
- **Einstellungen-App braucht Digital Wellbeing**, sonst stürzt sie ab.
- **Einstellungen vor Kite:** Nach einem Absturz von Kite holte Android eine liegengebliebene Einstellungen-Aufgabe
  nach vorn. Das Skript schließt die Einstellungen am Ende.
- **Gboard-Absturz:** Auf einem Tablet stürzte nach dem Werksreset die Tastatur bei jedem Einblenden ab. `pm clear`
  für Gboard half.

## Was ich mitgenommen habe

Ein gesperrter Bootloader ist kein Ende: Ohne Root kommt man per ADB erstaunlich weit. Ein vollständiger Neustart
gehört zu jedem Test, weil manche Fehler erst beim Booten auftreten. Und Messen schlägt Raten – ein `evaluate_js`, das
Werte in die URL schreibt, war schneller als jede Vermutung.
