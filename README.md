# Nocturne

macOS-Menüleisten-App, die das MacBook bei zugeklapptem Deckel wach hält, damit
Hintergrundaufgaben weiterlaufen.

- **Wach bei geschlossenem Deckel** – solange der Modus aktiv ist.
- **Display und Tastaturbeleuchtung aus** – beim Zuklappen wird das Display sofort schlafen gelegt.
- **Überhitzungsschutz** – alle 2 Sekunden wird die Temperatur geprüft. Über dem
  eingestellten Grenzwert (Standard 85 °C) oder bei kritischem Thermal-State wird
  der Modus beendet und der Mac sofort schlafen gelegt.
- **Einstellbare Dauer** – 30 Minuten bis 8 Stunden, eigene Dauer oder unbegrenzt.
  Nach Ablauf geht der Mac bei geschlossenem Deckel in den Ruhezustand; bei offenem
  Deckel gelten wieder die normalen Energieeinstellungen.

## Bauen und starten

Voraussetzung: Xcode bzw. Swift-Toolchain, macOS 14+, Apple Silicon.

```bash
./Scripts/build-app.sh
open build/Nocturne.app
```

Für den Dauereinsatz `build/Nocturne.app` nach `/Applications` kopieren und bei
Bedarf unter *Systemeinstellungen → Allgemein → Anmeldeobjekte* eintragen.

## Funktionsweise

Den Ruhezustand beim Zuklappen verhindert nur `pmset -a disablesleep 1`, und das
braucht root. Beim ersten Aktivieren fragt Nocturne deshalb einmalig das
Admin-Passwort ab und legt `/etc/sudoers.d/nocturne` an. Die Regel erlaubt dem
eigenen Benutzer genau zwei Befehle ohne Passwort:

```
/usr/bin/pmset -a disablesleep 0
/usr/bin/pmset -a disablesleep 1
```

So kann der Überhitzungsschutz die Sperre auch bei geschlossenem Deckel ohne
Passwortabfrage lösen. Entfernen: `sudo rm /etc/sudoers.d/nocturne`.

Die Temperatur kommt aus den IOHID-Sensoren von Apple Silicon (private, aber
etablierte Schnittstelle); gewertet wird der heißeste Sensor.

Die Sperre wird beim Beenden der App, bei SIGTERM/SIGINT und nach einem Absturz
beim nächsten Start wieder aufgehoben. Sollte sie doch einmal hängen bleiben:

```bash
sudo pmset -a disablesleep 0
```

Diagnose der Sensoren: `build/Nocturne.app/Contents/MacOS/Nocturne --diagnose`
