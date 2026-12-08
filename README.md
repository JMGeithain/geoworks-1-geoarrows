# GeoArrows für GeoWorks 1 – Version 1.2

*English edition: **GeoArrows EN** (`GEOARREN.GEO`), see [readme.txt](readme.txt).*

Denkspiel mit Pfeilen als native 8086-Anwendung für das Ensemble-1.2-Profil
des [PC/GEOS 1 SDK](https://github.com/dnesbitt142/pcgeos-1-sdk-v2)
(GeoWorks 1.28). Vorbild sind die Pfeil-Rätsel fürs iPhone; es ist eine
eigene Umsetzung, Code wurde nicht übernommen.

![Level 30](docs/level30.png)

## Neu in 1.2

- **Größere Felder ab Level 30:** Das Feld wächst weiter, eine Spalte je 4
  und eine Zeile je 6 Level, bis 32 × 24 (ab Level 102). Bei kleinen Zellen
  werden die Pfeilspitzen steiler und die Animation schneller (1 Tick je
  Schritt).
- **Dichtere Füllung ab Level 30:** Nach dem Legen wachsen Pfeile am Schwanz
  in freie Nachbarfelder hinein (bis 40 Felder lang), danach schließen Pfeile
  aus zwei Feldern oder nur einer Spitze die Lücken, dann wachsen die
  Schwänze noch einmal. Ein Feld darf nur dann zum neuen Schwanz werden, wenn
  kein später gelegter Pfeil (und nicht der Pfeil selbst) mit der Spitze
  darauf zielt – so bleibt jedes Level lösbar. Füllung im Emulator: 78–97 %
  (vorher etwa 70 %), Pfeile im Mittel 8–10 Felder mit 4–5 Haken bei
  32 × 24.
- **Tipp:** Knopf **Tipp**, Menü **Spiel ▸ Tipp** oder Taste **T** färbt einen
  Pfeil grün, der gerade frei hinausfliegen kann. Beliebig oft nutzbar.
- Intern: Feldnummern und Pool als Wörter (bis 768 Felder), höchstens 250
  Pfeile.

![Level 102](docs/level102.png)

## Neu in 1.1

- **Ab Level 30 schwerer:** Die Pfeile werden länger (Mindestlänge 4 bis 8,
  Höchstlänge 12 bis 20 Felder), biegen öfter ab (Abbiegechance 5/10 bis
  7/10 statt 2/5) und zeigen tiefer ins Feld: Vor der Spitze müssen beim
  Legen 3 bis 6 Felder frei sein, so dass später gelegte Pfeile ihnen im Weg
  stehen. Im Mittel (Emulator): Level 20–29 Länge 4,6 und 1,1 Haken je Pfeil,
  Level 300–999 Länge 8,1 und 3,6 Haken. Level 1–29 bleiben unverändert.
- **Englische Ausgabe „GeoArrows EN“** (`GEOARREN.GEO`, Token `GARE`,
  Geode-Name `geoarren`, Spielstand `STATE\GEOARREN.SAV`): Menüs, Knöpfe,
  Anzeige, Info-Fenster und Hilfe auf Englisch. Beide Ausgaben können
  nebeneinander installiert sein.

![Level 90](docs/level90.png)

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
| **T** | Tipp: ein freier Pfeil wird grün |

Native GeoWorks-Menüs:

- **Spiel**: Neu starten, Tipp, Raster ein/aus, Info über GeoArrows, Verlassen F3
- **Level**: Erstes Level, Voriges Level, Nächstes Level, Höchstes Level
- **Hilfe ▸ Hilfe zu GeoArrows**: echtes Hilfefenster (Text in
  `tools/help_de.txt` bzw. `tools/help_en.txt`), schließt mit Esc

Darunter eine Knopfleiste mit **Neu starten**, **Tipp** und **Nächstes Level**. Rechts
stehen Level, Herzen, verbleibende Pfeile und ein Fortschrittsbalken.

## Level und Spielstand

Level 1 hat 5 × 4 Felder; das Feld wächst bis 16 × 12 (ab Level 25) und ab
Level 30 weiter bis 32 × 24 (ab Level 102), die Pfeile werden länger; ab Level 30 steigt die Schwierigkeit weiter (siehe
oben). Jedes Level entsteht aus einem festen Startwert, ein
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

Das Ergebnis liegt unter `out/GEOARROW.GEO` (deutsch) und
`out/en/GEOARREN.GEO` (englisch). Beide entstehen aus derselben Quelle;
`app/lang.inc` ist für die deutsche Ausgabe leer, `build.sh` schreibt für die
englische `%define LANG_EN 1` hinein. Aufbau wie bei Net 1.3:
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

Geprüft werden Level 1–40, 50, 60, 75, 90, 102, 120, 200, 500 und 999 (alle Pfeile zusammenhängend,
lösbar, im Emulator vollständig geleert), das Anstoßen (Herz weg, Feld
unverändert), das Verlieren nach drei Fehlern und die Zeichnung. Am Ende
steht eine Tabelle zur Schwierigkeit (Länge, Haken, frei beim Start, Runden).

## Installation ohne Bauen

GeoWorks beenden, `GEOARROW.GEO` (bzw. `GEOARREN.GEO`) nach `GEOWORKS\WORLD` kopieren, GeoWorks
starten und im GeoManager **GeoArrows** bzw. **GeoArrows EN** doppelklicken.

## Stand

Version 1.2 (Build `20261209-GARR4`). Version 1.0 (Build GARR2) ist in
GeoWorks 1.28 geprüft (Level 2, 13 und 16 gespielt). Die großen, dichten
Level ab 30, der Tipp und die englische Ausgabe sind im 8086-Emulator
geprüft (Level 1–40, 50, 60, 75, 90, 102, 120, 200, 500 und 999 vollständig
geleert; Tipp zeigt immer einen freien Pfeil), in GeoWorks 1.28 noch nicht.
Das Erzeugen eines 32 × 24-Levels braucht etwa 18 Mio. 8086-Befehle.
Annahmen im Code:

- Die Animation zeichnet Bild für Bild mit einem eigenen GState
  (`MSG_VIS_VUP_CREATE_GSTATE`, wie das Neuzeichnen in Net) und wartet
  dazwischen mit `TimerSleep` (2 Ticks).
- Der Spielstand liegt wie bei Net und Schnecke in beschreibbaren Variablen
  im Code-Segment.

## Lizenz

Apache-Lizenz 2.0, Copyright 2026 Johannes Möller.
