# GeoArrows für GeoWorks 1 – Version 1.0

Denkspiel mit Pfeilen als native 8086-Anwendung für das Ensemble-1.2-Profil
des [PC/GEOS 1 SDK](https://github.com/dnesbitt142/pcgeos-1-sdk-v2)
(GeoWorks 1.28). Vorbild sind die Pfeil-Rätsel fürs iPhone; es ist eine
eigene Umsetzung, Code wurde nicht übernommen.

![Level 30](docs/level30.png)

## Spielregeln

Das Spielfeld ist voller Pfeile. Jeder Pfeil ist eine geknickte Linie mit
einer Spitze. Angeklickt gleitet er mit der Spitze voran seinen eigenen Weg
entlang und verlässt das Spielfeld geradeaus in Richtung seiner Spitze.
Liegt in dieser Richtung ein anderer Pfeil, stößt er an, leuchtet rot auf,
gleitet zurück und kostet eines der drei Herzen. Ziel: alle Pfeile vom
Spielfeld schicken. Jedes Level ist lösbar, es kommt nur auf die Reihenfolge
an.

## Bedienung

| Eingabe | Wirkung |
|---|---|
| linke Maustaste auf einen Pfeil | Pfeil losschicken |
| Klick nach Erfolg / ohne Herzen | nächstes Level / Level neu |
| Pfeiltasten | roten Auswahlrahmen zeigen bzw. bewegen |
| Leertaste oder Eingabe | Pfeil im Rahmen losschicken |
| **R** | Level neu starten |
| **N** / **P** | nächstes (wenn freigeschaltet) / voriges Level |
| **G** | Raster (Punkte auf leeren Feldern) ein/aus |

Native GeoWorks-Menüs:

- **Spiel**: Neu starten, Raster ein/aus, Info über GeoArrows, Verlassen F3
- **Level**: Erstes Level, Voriges Level, Nächstes Level, Höchstes Level
- **Hilfe ▸ Hilfe zu GeoArrows**: echtes Hilfefenster (Text in
  `tools/help_de.txt`), schließt mit Esc

Darunter eine Knopfleiste mit **Neu starten** und **Nächstes Level**. Rechts
stehen Level, Herzen, verbleibende Pfeile und ein Fortschrittsbalken.

## Level und Spielstand

Level 1 hat 5 × 4 Felder; das Feld wächst bis 16 × 12 (ab Level 25), die
Pfeile werden länger. Jedes Level entsteht aus einem festen Startwert, ein
Neustart bringt also dieselben Pfeile zurück. Ein gelöstes Level schaltet
das nächste frei (bis Level 999). Der Spielstand (höchstes freigeschaltetes
und aktuelles Level) steht in `GEOWORKS\STATE\GEOARROW.SAV`; die
Datei-Routinen stammen aus Schnecke.

Der Generator legt die Pfeile in umgekehrter Lösungsreihenfolge: Ein neuer
Pfeil bleibt nur, wenn die Gerade von seiner Spitze bis zum Rand frei von
allen schon liegenden Pfeilen (und von ihm selbst) ist. Damit lässt sich
jedes Level vollständig leeren.

## Bauen

Voraussetzung ist eine eingerichtete `pcgeos-1-sdk-v2`-Umgebung. Unter Linux
oder WSL:

```sh
SDK=~/pcgeos-1-sdk-v2 sh build.sh
```

Das Ergebnis liegt unter `out/GEOARROW.GEO`. Aufbau wie bei Net 1.3:
`app/geoarrows.nasm` enthält Spiel und Zeichnung (VisContent-Klasse),
`tools/postbuild.pl` baut Menüs, Knopfleiste, Hilfefenster, Info-Fenster und
Icon ein. Das Icon entsteht mit `tools/make_icon.py` als
`icon/icon_geoarrows.pcx`.

Tests im 8086-Emulator (Python mit `unicorn` und `pillow`):

```sh
printf '[map symbols ga.map]\n%%include "geoarrows.nasm"\n' > t.nasm
nasm -f bin -I $SDK/tools/ensemble12/ -I app/ t.nasm -o ga.bin
python3 tests/run_tests.py ga.bin ga.map .
```

Geprüft werden Level 1–40, 60, 120 und 999 (alle Pfeile zusammenhängend,
lösbar, im Emulator vollständig geleert), das Anstoßen (Herz weg, Feld
unverändert), das Verlieren nach drei Fehlern und die Zeichnung.

## Installation ohne Bauen

GeoWorks beenden, `GEOARROW.GEO` nach `GEOWORKS\WORLD` kopieren, GeoWorks
starten und im GeoManager **GeoArrows** doppelklicken.

## Stand

Version 1.0 (Build `20261208-GARR2`), in GeoWorks 1.28 geprüft (Level 2, 13
und 16 gespielt, Anzeige rechts mit Abstand zum Fensterrand) und im
8086-Emulator. Annahmen im Code:

- Die Animation zeichnet Bild für Bild mit einem eigenen GState
  (`MSG_VIS_VUP_CREATE_GSTATE`, wie das Neuzeichnen in Net) und wartet
  dazwischen mit `TimerSleep` (2 Ticks).
- Der Spielstand liegt wie bei Net und Schnecke in beschreibbaren Variablen
  im Code-Segment.

## Lizenz

Apache-Lizenz 2.0, Copyright 2026 Johannes Möller.
