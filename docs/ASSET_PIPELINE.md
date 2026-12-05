# Asset-Pipeline

## Zwei Wege, dieselbe Stadt

```
                 ┌───────────────────────────────┐
                 │  WorldBuilder (GDScript)      │  <- single source of truth
                 │  Parzellen, Straßen, Spree    │
                 └───────────┬───────────────────┘
                             │ identische Zufallsfolge
        ┌────────────────────┴─────────────────────┐
        │                                          │
┌───────▼─────────────┐                  ┌─────────▼──────────────┐
│ tools/build_chunks.py│                  │ ChunkGenerator (Runtime)│
│  -> chunk_X_Y.glb    │                  │  -> MultiMesh direkt    │
└─────────────────────┘                  └────────────────────────┘
        │                                          │
        └──── ChunkStreamer.load_threaded_request ─┘
```

* **Gebacked** (`worlds/chunks/*.glb`): Laden im Worker-Thread, kein
  Main-Thread-Hitch. Datei pro **250-m**-Kachel (Massstab 1:1) ≈ 15–30 KB.
* **Prozedural** (`chunk_generator.gd`): immer verfügbar, 0 Byte Assets,
  identisches Layout. Greift, wenn kein GLB vorhanden ist oder das Laden
  fehlschlägt (Selbstheilung).

## Blender-Schritt — läuft ohne Blender-Binary (bpy-Wheel)

Es gibt zwei gleichwertige Aufrufwege. Der zweite ist der, der in dieser
Umgebung tatsächlich verifiziert wurde (kein Blender-Paket, kein Display):

```bash
# A) klassisch, wenn Blender installiert ist
blender -b -P tools/blender_export.py -- --mode all --out assets

# B) über das pip-Modul bpy (Blender 4.5 LTS), headless, ohne X11/GPU
tools/blender/run_bpy.sh tools/blender_export.py -- --mode all --out assets
```

`tools/blender/run_bpy.sh` legt ein venv unter `build/bpy/venv` an, installiert
`bpy==4.5.9` und baut die fehlenden X11-/GL-Stubs (`tools/blender/make_stubs.py`,
iterativ über `undefined symbol`-Meldungen, mit `--version-script` für die
`V_0.5.0`-Versionierung von `libxkbcommon`). Ergebnis: `import bpy` läuft auf
einem nackten Debian ohne Mesa und ohne X11-Clientlibs.

### Renderings als Sichtprüfung (statt Godot-Screenshot)

In Umgebungen ohne GPU kann Godot kein Fenster/Framebuffer erzeugen. Blender
rendert stattdessen mit **Cycles auf der CPU** — und zwar die *echten*
gebackenen Assets, nicht Nachbauten:

```bash
tools/blender/run_bpy.sh tools/render_shots.py  -- --out docs/shots          # Motivserie
tools/blender/run_bpy.sh tools/render_world.py  -- --focus 4,4 --radius 2    # echte Chunks
tools/blender/run_bpy.sh tools/render_world.py  -- --check                   # nur Statistik
```

| Datei | Inhalt |
|---|---|
| `docs/shots/world_aerial.png` | 5×5 echte Chunks (750 × 750 m) aus `worlds/chunks/*.glb` |
| `docs/shots/city_shot.png` | Chunk-Motiv: Blockrand, Fenster, Spree, Brücke |
| `docs/shots/hero_shot.png` | Fernsehturm-Silhouette |
| `docs/shots/props_shot.png` | Straßen-Props (Crate/Bin/Barrel/Chair/Bike/Sign) |
| `docs/shots/gibs_shot.png` | Gib-Meshes mit Stumpf-Kappen und Knochenzapfen |
| `docs/shots/vehicles_shot.png` | Taxi/Polizei/BVG/Civilian-Skins |
| `docs/shots/gore_mask.png` | gebackene Blut-Splatter-Maske (Port von `blood_splat.gdshader`) |

`render_world.py --check` importiert die GLBs und prüft Geometrie, Dreiecks-
und Materialzahl sowie die Bounding-Box — das ist ein belastbarer Ersatz für
„sieht das im Spiel richtig aus", weil exakt dieselben Dateien geladen werden,
die auch `ChunkStreamer` streamt.

`tools/gore_mask.py` portiert die Fragment-Mathematik aus
`shaders/blood_splat.gdshader` (gleiche Hashes, gleiches FBM, gleiche
smoothstep-Kanten) nach NumPy und schreibt eine PNG. Damit ist die prozedurale
Maske ohne GPU prüfbar und kann als vorberechnete Albedo für Low-End-Pfade
dienen.

Erzeugt: Straßen-Props (`props/*.glb`), Fernsehturm-Hero (`hero/`),
Fern-Skyline (`skyline/`), Gib-Meshes mit Stumpf-Kappen (`gibs/`),
Fahrzeug-Skins (`vehicles/`), und importiert LoD2/OSM zu Chunk-Meshes
(`--mode import-lod2 --lod2 <datei>`).

Regeln in diesem Skript, die nicht verhandelbar sind:
* Apply All Transforms vor jedem Export,
* Origin auf Basis-Mittelpunkt (`set_origin_to_base`),
* keine Finger-/Zehen-Bones im Ragdoll-Skelett (`reduce_ragdoll_skeleton`),
* Gib-Meshes heißen exakt wie die Knochen in `HumanoidActor.BONE_LAYOUT`.

## LoD2 (echte Berliner Gebaeudefootprints)

`tools/lod2_convert.py` liest CityGML und schreibt GeoJSON, das
`tools/build_chunks.py --lod2` direkt in die Chunks backt. Netzabruf ist in
dieser Umgebung nicht moeglich (alle Geodaten-Hosts antworten `000`), die
Pipeline ist aber vollstaendig und gegen synthetische Daten getestet.

### Praxis-Falle: Praefixe sind nicht standardisiert

Die erste Fassung akzeptierte nur `<bldg:Building gml:id="...">`. Gegen
realistische Varianten getestet, fand sie **in 5 von 5 Faellen nichts** — und
zwar still, ohne Fehlermeldung. Gefunden und behoben:

| Variante | Vorher | Jetzt |
|---|---|---|
| `<bldg:Building>` ohne `gml:id` | 0 Gebaeude | 1, ID `auto_00000` |
| `<BLDG:Building>` (Grossschreibung) | 1, Hoehe 0.0 | 1, Hoehe korrekt |
| `<kons:Building>` (CityGRID) | 0 | 1 |
| `<bldg:bldg:Building>` (Doppelpraefix) | 0 | 1 |
| `<con:Building>` | 0 | 1 |

Der Regex erlaubt jetzt beliebig viele Praefixe (``(?:[A-Za-z_][\w.-]*:)*``),
das `gml:id` ist optional.

### Hoehenquelle wird ausgewiesen

Jedes Gebaeude traegt `height_source`:

* `measured` — `<bldg:measuredHeight>` vorhanden,
* `derived` — Differenz oberster/unterster Ring (Dach minus Sohle),
* `default` — 15 m, wenn nur Waende ohne Dachflaeche vorliegen.

Vorher wurde in diesem Fall Hoehe **0** geschrieben. Ein Gebaeude mit Hoehe 0
backt sich als flache Platte und sieht wie ein Datenfehler aus. Der Default ist
als solcher gekennzeichnet, damit man ihn in den Daten wiedererkennt.

### End-to-End verifiziert (synthetische Daten)

Mit einer CityGML-Datei im `kons:`-Format (20 Gebaeude, nur Ringe, kein
`measuredHeight`) wurde die ganze Kette geprueft:

```
tools/lod2_convert.py --in /tmp/e2e/berlin_lod2.gml --out /tmp/e2e/lod2.geojson
python3 tools/build_chunks.py --out /tmp/e2e/chunks --lod2 /tmp/e2e/lod2.geojson
```

Ergebnis: `chunk_5_5.glb` enthaelt **genau die 20 LoD2-Gebaeude** (alle als
`beton`, weil der Konverter noch keinen Stil ableitet), die abgeleiteten Hoehen
15/18/21/24 m liegen unveraendert in den GLB-Positionen, die uebrigen 99 Chunks
bleiben prozedural.

Dabei ist ein **Statistik-Fehler** aufgefallen: der Bake zaehlte
`get_parcels()` (prozedural) statt `parcels_for_chunk()` (LoD2). Bei aktivem
LoD2 meldete er 763 Gebaeude, geschrieben wurden aber 783. Behoben und die
Ausgabe weist jetzt zusaetzlich aus, wie viele Chunks echte LoD2-Daten tragen.

### Performance (gemessen, nicht geschaetzt)

Synthetische Datei mit 5 000 Gebaeuden (3.4 MB, je Wand- und Dachring):
0.14 s Parsezeit = **34 900 Gebaeude/s**. Hochrechnung auf die ~450 000
Gebaeude einer Berliner LoD2-Auslieferung: **~13 s** reine Parserzeit,
~306 MB XML. Der Engpass ist der Download, nicht der Parser.

## Texturen

Umgesetzt (nicht mehr nur Plan): `tools/blender_bake_textures.py` backt fünf
prozedurale CC0-Kacheln à 512² mit Cycles-CPU plus daraus abgeleitete
Normalmaps (Sobel auf der Hoehenkarte) nach `assets/textures/`:

| Material | Kachelgroesse | Roughness | Motiv |
|---|---|---|---|
| altbau | 12.0 m | 0.86 | Putz, koernig (Noise 40/90), vereinzelte Risse in Zonen |
| klinker | 2.4 m | 0.82 | Ziegelverband 240 x 86 mm, Fuge 8 mm |
| plattenbau | 10.8 m | 0.90 | WBS70-Fassadenplatten 3.6 x 2.8 m (3 Platten/Kachel), Waschbeton-Korn, Regenlaeufer |
| beton | 3.6 m | 0.88 | Sichtbeton mit Schalungsfugen und Poren |
| asphalt | 9.6 m | 0.72 | Splitt, Flickstellen |

`manifest.json` daneben ist die einzige Wahrheit fuer Kachelgroesse und
Roughness — Baker (`tools/build_chunks.py`) und Runtime lesen dieselben Werte.

Aufruf:

```
tools/blender/run_bpy.sh tools/blender_bake_textures.py -- --out assets/textures --size 512
tools/blender/run_bpy.sh tools/blender_bake_textures.py -- --only plattenbau
```

Ein `--only`-Lauf ergaenzt das Manifest, statt es zu ueberschreiben.

### Warum die Texturen extern liegen

`tools/build_chunks.py` bettet die PNGs **nicht** in die 100 Chunk-GLBs ein,
sondern kopiert sie einmal nach `worlds/chunks/` und referenziert sie per
`images[].uri`. Mit Einbettung lag dieselbe 512er-Kachel in jedem GLB:

* eingebettet (Testlauf 3x3): 813 KB pro Chunk -> ~80 MB fuer 100 Chunks,
* extern (100 Chunks): 19.7 KB pro Chunk, 1.9 MB GLBs + 2.7 MB Texturen = 5.7 MB.

Zusaetzlich dekodiert Godot jede Kachel dann einmal statt 100-mal.
`--embed-textures` stellt das alte Verhalten fuer Einzeldateien wieder her,
`--no-textures` backt reine Farbfaktoren (funktioniert ohne Blender).

### Tangentialraum

Boxen und Bodenplatte bekommen `TEXCOORD_0` (UVs in Metern / `tile_meters`,
also physisch korrekt) **und** einen echten `TANGENT`-Accessor. Ohne TANGENT
muss der Loader Tangenten raten, was bei achsenparallelen Boxen sichtbar
falsch aussehen kann; Oberflaechennormale und Tangente sind hier pro Flaeche
konstant, weil alle Fassaden achsenparallel sind.

### Kachel-Wiederholung: was gemessen wurde

Prozedurale Bake-Texturen sind **nicht** periodisch. Sichtbar wird das nicht an
der Kachelkante selbst, sondern an den niederfrequenten Strukturen: liegt die
groesste Struktur in der Groessenordnung der Kachel, wiederholt sie sich an
jeder Fassade im selben Rhythmus (im Render als "Tapete" erkennbar).

Messung ueber den Anteil niederfrequenter Energie (16x16-Downsample gegen
Gesamtstandardabweichung) vor und nach der Korrektur:

| Material | vorher | nachher |
|---|---|---|
| altbau | 97 % (ein Fleck pro Kachel) | 94 %, aber Gesamtkontrast nur noch 0.017 — Struktur liegt bei 15-40 cm |
| plattenbau | 68 % | 47 % |
| asphalt | 66 % | 23 % |
| klinker | 28 % | 28 % (gerastert, unveraendert) |
| beton | 24 % | 24 % (gerastert, unveraendert) |

Konkrete Regeln, die daraus folgen und im Skript als Kommentar stehen:

* **Kein Noise-ADD.** `ShaderNodeMixRGB` mit blend_type `ADD` clampt bei 1.0;
  drei addierte Oktaven ergaben eine komplett flache weisse Flaeche
  (gemessen: std = 0.0000). Oktaven werden per MULTIPLY gemischt.
* **Groesste Struktur <= 1/4 Kachel.** Altbau deshalb Noise-Scale 40/90 auf
  12-m-Kachel, nicht Scale 2 (das war ein einziger Fleck).
* **Riss-Masken muessen fein sein.** Eine Maske mit Scale 1.3 ist pro Kachel
  eine einzige Flaeche und erzeugt genau den Tonsprung, den sie verhindern
  soll; jetzt Scale 5.
* **Normalmap-Sobel muss wrappen.** Mit geclampten Randpixeln ist die
  Normalmap am Kachelrand flach — im Render ein hartes Raster. `(x-1) % w`
  statt `max(x-1, 0)`.
* **Verworfen:** nachtraegliches "seamless"-Blenden der Albedo (Offset +
  weiche Maske). Ergebnis waren sichtbare rechteckige Blendenflecken. Das
  Verfahren ist wieder entfernt, nicht als toter Code geblieben.

Rest-Grenze, ehrlich: bei sehr naher Betrachtung (unter ~2 m Abstand) ist der
Kachelrhythmus weiterhin schwach erkennbar. Vollstaendig loesen liesse das nur
ein periodisch gebautes Material (z. B. 4D-Noise mit Ringschluss) oder ein
groesserer Atlas mit mehreren Varianten je Stil.

### Verifikation

* `tests/test_world_textures.gd` prueft im Godot-Lauf: jedes Mesh in drei
  Stichproben-Chunks hat `TEXCOORD_0`, `TANGENT`, eine Albedo-Textur und eine
  Normalmap. Gegenprobe mit `--no-textures` macht den Test rot (14/24 Meshes).
* `tools/render_world.py --check` zaehlt Materialien mit Bildtextur und
  meldet Bilder ohne Daten (dann findet der Import die externe Datei nicht).
* `tools/gpu_budget.py` weist Bild-Referenzen und Normalmap-Materialien aus
  und rechnet Texturbindekosten mit.

VRAM-Kompression bleibt an (`project.godot → rendering/textures/vram_compression/*`).
Kein DDS. Ein Atlas ist mit dem jetzigen Stand **nicht** noetig: fünf
Materialien teilen sich alle 763 Gebaeude, ein Chunk kommt mit 5 Materialien
und 10 Bild-Referenzen aus.
