# Geometrie-Validierung

Automatisierte Prüfung der **generierten Welt** auf Maßstabsfehler, falsche
Pivots, blockierte Fahrbahnen, unzulässige Überlappungen, fehlende Collider und
blockierte Spawns. Läuft headless, ohne GPU, ohne Viewport-Inspektion.

```bash
# Standardlauf (25 Kacheln um den Alexanderplatz, ~6 s)
godot --headless --path . --script res://tests/validate_world.gd

# mit Messwerten aller Prüfungen
godot --headless --path . --script res://tests/validate_world.gd -- --verbose

# JSON-Report für CI oder Auswertung
godot --headless --path . --script res://tests/validate_world.gd -- --json=build/world.json

# grösserer Bereich: 9x9 statt 5x5 Kacheln (~20 s)
godot --headless --path . --script res://tests/validate_world.gd -- --chunks=4

# kleiner Zwischenlauf (3x3 Kacheln, ~2 s)
godot --headless --path . --script res://tests/validate_world.gd -- --chunks=1
```

**Alle Schalter hinter `--`.** Was davor steht, geht an die Engine und kommt in
`OS.get_cmdline_user_args()` nicht an — der Lauf wäre dann still ohne den
gewünschten Schalter.

Exit-Code **1** bei mindestens einem `ERROR`, sonst **0**.

## Aufbau

| Datei | Aufgabe |
| --- | --- |
| `scripts/validation/validation_config.gd` | Alle Schwellenwerte und Kategorie-Profile |
| `scripts/validation/validation_report.gd` | Befunde: `severity`/`category`/`node_path`/`position`/`message`/`metrics`, Text- und JSON-Ausgabe |
| `scripts/validation/asset_validator.gd` | AABB, Sollmaße, Basis/Spiegelung, Pivot-Bodenkontakt |
| `scripts/validation/layout_validator.gd` | Fahrbahn-Korridore, Überlappungen, Höhensprünge, Freiraum |
| `scripts/validation/physics_validator.gd` | Fehlende Collider, Collider-vs-Mesh, Spawn-Freiraum, Boden-Raycast |
| `tests/validate_world.gd` | Runner: baut die Testkarte, führt alle Prüfungen aus |
| `tests/test_validation_suite.gd` | Selbsttest: findet der Validator absichtliche Fehler? |
| `.github/workflows/validate-world.yml` | CI: Welt-Validierung + Selbsttest |

Die Prüflogik liegt vollständig unter `scripts/validation/` und `tests/`; kein
Produktionsskript enthält Validierungscode.

## Drei Prüfebenen

1. **Assets und Maße** — kombinierte Welt-AABB aller sichtbaren Meshes gegen
   Kategorie-Profile; `basis.determinant()`, Einzelachsen-Skalierung, Pivot.
2. **Layout** — reine Daten (`WorldBuilder.get_parcels()`, `StreetGrid`):
   Fahrbahn-Korridore, paarweise Überlappung, Höhenübergänge.
3. **Physik** — echte Welt: `PhysicsDirectSpaceState3D.collide_shape()` an
   Spawn-Punkten, Raycast nach Boden, Collider-Größe gegen Mesh-Größe.

Die Trennung ist Absicht: Ebene 1 und 2 finden Fehler, bevor eine Szene
existiert; Ebene 3 findet die, die nur in der gebauten Welt auftreten (ein
Gebäude ohne Collider ist in den Daten perfekt).

## Ergebnis (2026-12-01)

```
  asset        ERROR   0   WARN   0   INFO  25
  layout       ERROR   0   WARN   0   INFO  77
  physics      ERROR   0   WARN   0   INFO  29
  runtime      ERROR   0   WARN   0   INFO   1
  world        ERROR   0   WARN   0   INFO  25
  GESAMT       ERROR   0   WARN   0   INFO 157
ERGEBNIS: OK — 0 ERROR, 0 WARN, 157 INFO
```

81 Kacheln (9x9): ebenfalls 0 ERROR / 0 WARN, 489 INFO, 20 s Bauzeit.

### Was der Lauf bei 25 Kacheln gefunden hat

Der 2x2-Ausschnitt war zu klein — beide Funde lagen ausserhalb und waren
vorher unsichtbar:

1. **11 Gebäude quer über einer Hauptfahrbahn.** `footprint_is_free()` tastete
   nur acht Randpunkte ab. Die Gebäude sind 41–71 m tief, die Hauptachsen
   liegen bei krummen Koordinaten (Mollstr. `z = -30`) und das Lot-Raster auf
   Vielfachen von 110 — eine 66 m tiefe Fassade kann eine Fahrbahn
   vollständig überspannen, ohne einen Randpunkt zu treffen. Extremfall: ein
   Haus von `z = -75.6` bis `-9.7` bei einer Fahrbahn von `-37.5` bis `-22.5`.
   Ein feineres 4-m-Raster fand sie, kostete aber 6,3 ms pro Haus und trieb
   den Bake-Sync-Test in den Timeout. **Behoben durch exakten Rechteck-Schnitt**
   (`_crosses_major_street()`): Straßen sind achsenparallel und die Grundrisse
   stehen mit `yaw = 0`, damit ist „überdeckt das Haus die Fahrbahn?" ein
   Intervallvergleich je Achse — lückenlos und mit 1,1 ms pro Haus sechsmal
   schneller als das Raster. `tools/build_chunks.py` zieht identisch nach,
   sonst driften GLB und Laufzeit.
2. **Harte 1,2-m-Kante an der Spree.** Das Ufer ist eine Kaimauer (`WATER_Y =
   -1.2`), keine Rampe — 94 solcher Kanten entlang des Flusses. Die Prüfung
   wertet Übergänge zwischen Landniveau (0), Wasser (-1,2) und Brückendeck
   (1,6) jetzt als baulich und nicht als Fehler.

Beide Regeln haben einen Gegentest: `test_still_rejects_non_water_jump` prüft,
dass die Ufer-Ausnahme die Höhenprüfung nicht abschaltet, und
`test_no_building_crosses_a_major_street` prüft gegen das echte Straßennetz
inklusive `from`/`to`.

Laufzeit 1,2 s. Selbsttest: 12/12 Tests, 80 Asserts.

## Selbsttest — warum er der wichtigere Job ist

Ein Validator, der nie etwas findet, ist wertlos, und einer, der alles meldet,
auch. `tests/test_validation_suite.gd` prüft **beides**:

* 40 m breites „Fahrzeug" → ERROR
* Fahrzeug 5 m über dem Boden → ERROR
* negativ skalierter Knoten → erkannt
* Gebäude mitten auf der Fahrbahn → ERROR
* 2-m-Höhensprung → ERROR
* **korrektes Fahrzeug → kein Befund** (die eigentliche Gegenprobe)

Der letzte Test hätte die 16 Fehlalarme aus der Profil-Kalibrierung verhindert
(siehe unten).

## Schwellenwerte anpassen

Alle Zahlen stehen in **`scripts/validation/validation_config.gd`** — eine
Stelle, nicht drei Validatoren.

| Konstante | Standard | Bedeutung |
| --- | --- | --- |
| `SCALE_FACTOR_MIN` / `_MAX` | 0.25 / 4.0 | Ab diesem Faktor gilt eine Abmessung als falsch skaliert (ERROR) |
| `AXIS_SCALE_MIN` / `_MAX` | 0.001 / 100.0 | Entartete bzw. absurde Einzelachsen-Skalierung |
| `MAX_PIVOT_OFFSET` | 0.35 m | Erlaubte Abweichung der Unterkante von y = 0 (WARN) |
| `PIVOT_OFFSET_ERROR` | 1.5 m | Darüber ERROR |
| `ROAD_MARGIN` | 0.5 m | Sicherheitsabstand Gebäude ↔ Fahrbahn |
| `BUILDING_OVERLAP_TOLERANCE` | 0.2 m | Zulässige Durchdringung zweier Gebäude |
| `HEIGHT_JUMP` | 0.2 m | Stufe, ab der ein Höhenübergang gemeldet wird (WARN) |
| `HEIGHT_JUMP_ERROR` | 1.0 m | Darüber ERROR |
| `COLLIDER_RATIO_MIN` / `_MAX` | 0.25 / 4.0 | Plausibles Verhältnis Collider ↔ Mesh |
| `SPAWN_CLEARANCE` | 1.2 m | Freiraum-Radius an Spawn-Punkten |
| `GROUND_TOLERANCE` | 0.6 m | Erlaubte Abweichung Spawn ↔ Boden |

**Kategorie-Profile** (`PROFILES`) definieren `nominal`/`min`/`max` je Achse.
Sie sind an der echten Parzellenverteilung kalibriert, nicht geschätzt:

```
Messung 2026-12-01, 177 Parzellen aus 25 Kacheln:
  Breite x   28.7 .. 43.9 m   (p50 28.7)
  Tiefe  z   38.6 .. 70.9 m   (p50 54.4)
  Hoehe  y   10.7 .. 23.5 m   (p50 17.1)
```

## Was bewusst NICHT gemeldet wird

Ein Bericht ist nur brauchbar, wenn seine Warnungen stimmen. Diese Dinge sehen
nach einem Befund aus, sind aber keiner:

* **Bodenpflaster ohne eigenen Collider** — die Kollision baut
  `ChunkCollision._add_ground()` als eigene `GroundBody`-Knoten unter demselben
  Parent. Bewusst getrennt, weil eine durchgehende 250×250-Platte die
  U-Bahn-Zugänge zudeckte (gemessen: Spieler lief über den Graben statt die
  Rampe hinunter). Der Validator erkennt Geschwister-Collider.
* **Gedrehte Gebäude-Overlaps** — die AABB einer gedrehten Box ist grösser als
  die Box. Das ist für eine Kollisionsprüfung die richtige Richtung (lieber
  Fehlalarm als übersehene Wand), wird aber nur über
  `BUILDING_OVERLAP_TOLERANCE` gemeldet.
* **Dekor ohne Collider** — Laternen, Bäume und Poller sind über die
  Namensfilter (`Lamps`, `Trees`, `Bollards`, `Markings`) ausgenommen.
  Performance-Absicht, kein Fehler.

## Eigene Fehler beim Bau der Prüfung

Dokumentiert, weil sie zeigen, wo die Grenzen solcher Prüfungen liegen:

* **`pos - Vector3.DOWN * 5` ist `pos + UP * 5`** — der Boden-Raycast lief nach
  oben und traf nie Boden. Der Validator meldete „kein Boden unter
  player_spawn" für eine Stelle, an der der Boden nachweislich bei y = 0 lag.
  Ein Vorzeichenfehler im Prüfcode erzeugt einen perfekten Fehlalarm.
* **`parcel_aabb()` nahm `center` als Dictionary an** — es ist ein `Vector3`.
  Dadurch lag jede Parzelle bei (0, 0), und der Fahrbahn-Test meldete 31
  Konflikte an derselben Stelle statt an den echten Gebäuden.
* **Höhenlinien mehrerer Kacheln verkettet** — das Ende von Kachel (1,0) liegt
  bei x = 498, der Anfang von Kachel (0,1) bei x = 2. Der gemeldete „Sprung von
  1,22 m" war die Distanz zwischen zwei Orten, kein Höhenunterschied. Jede
  Kante wird jetzt einzeln geprüft.
* **16 Fehlalarme durch eine willkürliche Klassengrenze** — der Versuch, die
  Parzellen in `building_small`/`building_large` zu trennen, legte die Grenze
  mitten in ein Kontinuum. `building_block` beschreibt die eine Familie, die die
  Karte tatsächlich baut.
* **`--script` startet kein Autoload** — `root` hat in einem reinen `SceneTree`
  null Kinder. Produktionsskripte wie `chunk_generator.gd` referenzieren
  `WorldBuilder` aber zur Compile-Zeit; ohne registrierten Singleton scheitert
  schon das Laden. Die Autoloads werden deshalb in `_initialize()`
  installiert — vor dem Kompilieren der Hauptskripte. `_init()` ist zu spät.
  Aus demselben Grund wird `ChunkGenerator` per `load()` geholt und nicht über
  den Klassennamen.

## CI

`.github/workflows/validate-world.yml` hat zwei Jobs:

1. **`validate-world`** — baut die Karte, validiert sie, schreibt den Bericht in
   die Job-Zusammenfassung und als Artefakt. Rot bei jedem ERROR.
2. **`selftest`** — führt `tests/test_validation_suite.gd` aus. Ohne diesen Job
   könnte die Welt-Validierung dauerhaft grün sein und nichts messen.

Der Workflow installiert Godot 4.7.2 von den offiziellen Releases und cached
`.godot`. Er braucht keine GPU: der `--headless`-Lauf nutzt den
Dummy-Renderer, und alle Prüfungen arbeiten auf AABBs und
`PhysicsDirectSpaceState3D` — beides funktioniert ohne Zeichnen.

**Grenze der Aussage:** Der Job kann keine Bildfehler finden (falsche Farben,
Z-Fighting, falsche Texturzuordnung). Dafür braucht es einen Viewport. Was er
findet, ist alles, was sich in Zahlen ausdrücken lässt.
