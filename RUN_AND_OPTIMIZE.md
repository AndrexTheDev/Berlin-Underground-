# RUN_AND_OPTIMIZE — Berlin Underground

Zielhardware: Laptop mit iGPU und 8 GB RAM. Ziel: 30–60 FPS (16,7–33,3 ms),
Mobile-Renderer mit sauberem Fallback auf Compatibility/OpenGL 3.

---

## 1. Engine bereitstellen (Godot 4.7.2)

**Variante A — offizielles Binary (normale Umgebung mit Internet):**

```bash
curl -LO https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip
unzip Godot_v4.7.2-stable_linux.x86_64.zip
export GODOT_BIN="$PWD/Godot_v4.7.2-stable_linux.x86_64"
chmod +x "$GODOT_BIN"
```

**Variante B — aus Quellen bauen (so wurde hier verifiziert):**
Die Build-Sandbox erlaubt nur github.com/api.github.com/pypi/npm; der
Release-Download läuft über `objects.githubusercontent.com` und ist dort
blockiert. Deshalb wurde die Engine aus dem Quelltext-Tarball gebaut:

```bash
curl -L -o godot-src.tar.gz https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/4.7.2-stable
mkdir gsrc && tar xzf godot-src.tar.gz -C gsrc --strip-components=1
python3 -m venv /tmp/venv && /tmp/venv/bin/pip install scons

cd gsrc
# Headless-Editor-Build (keine GPU, kein Audio, kein X11) — passt zu CI/Low-End
/tmp/venv/bin/scons -j2 platform=linuxbsd target=editor production=yes lto=none \
  optimize=size vulkan=no opengl3=no x11=no wayland=no alsa=no pulseaudio=no \
  dbus=no speechd=no fontconfig=no udev=no tests=no scu_build=yes
export GODOT_BIN="$PWD/bin/godot.linuxbsd.editor.x86_64"
```

> **Wichtig:** `lto=none` ist nötig, wenn der Rechner wenig RAM hat — die
> LTO-Linkphase von Godot braucht sonst > 4 GB und wird vom OOM-Killer beendet.
> Fehlt `pkg-config` (Minimal-Debian), reicht ein Stub im PATH:
> `printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = --version ] && echo 0.29.2 && exit 0; done\nexit 1\n' > /tmp/bin/pkg-config`

---

## 2. Projekt starten

```bash
export GODOT_BIN=/pfad/zu/godot
"$GODOT_BIN" --headless --path . --import     # Klassen registrieren (Pflicht nach jeder Änderung)
"$GODOT_BIN" --path .                          # Spiel starten (mit GPU)
"$GODOT_BIN" --path . --rendering-method gl_compatibility   # Fallback-Test
```

### Steuerung

| Taste | Aktion |
|---|---|
| WASD | Laufen (Shift = Sprint) |
| Leertaste | Springen |
| Maus | Umsehen (Klick fängt den Mauszeiger) |
| E | HL2-Interaktion: Prop aufheben/ablegen |
| Linke Maus | Angriff/Feuer (Fäuste, Machete, Schaufel, Pistole, Shotgun, SMG, Granate) |
| Mausrad / 1–7 | Waffenrad |
| F | Fahrzeug ein-/aussteigen |
| V | Ego-Ansicht umschalten (optional) |
| Q | Pinkeln (optional) |
| G (halten) | Benzinkanister leeren — Treibstoffspur auf dem Boden |
| H | Treibstoffspur entzünden |
| B | Skateboard besteigen / absteigen |
| X (halten) | Am Heck eines fahrenden Fahrzeugs anhängen (Skit), loslassen = lösen |
| R | Nachladen (UI-Platzhalter) |
| Esc | Mauszeiger freigeben |

---

## 3. Testsuite (Abnahme)

```bash
./tools/run_tests.sh "$GODOT_BIN"            # Import + GUT mobile + GUT gl_compatibility
./tools/run_tests.sh "$GODOT_BIN" --quick    # nur ein Lauf (schnell)
```

Direkt mit GUT:

```bash
"$GODOT_BIN" --headless --path . --rendering-method mobile \
  -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json -gexit
```

Logs: `build/test-results/gut-mobile.log`, `gut-gl_compatibility.log`,
`junit.xml`. Der Runner bricht mit Exitcode ≠ 0 ab, wenn
`SCRIPT ERROR`, `Parse Error`, `ObjectDB instances leaked` oder `NaN` im Log
auftauchen.

### Pflicht-Tests → Datei

| Abnahme-Kriterium | Datei | Prüft |
|---|---|---|
| 1. Chunk-Streaming über 5 Chunks, konstante Node-Zahl | `tests/test_chunk_streaming.gd` | 9 Nodes steady-state, Budget, keine Reste nach `reset()` |
| 2. 10 Ragdolls, starke Impulse, 3 s, keine NaN/kein Fall < y=−50 | `tests/test_ragdoll_stability.gd` | Stabilität, `physical_bones_start_simulation` |
| 3. 100 Dismemberment-Treffer, `active_decals ≤ 50`, `active_gibs ≤ 25` | `tests/test_dismemberment_and_pooling.gd` | Ring-Buffer, Enthauptung, Stumpf-Mesh |
| 4. Ein-/Aussteigen, Fahren, Prop-Kollision, LD→Physik | `tests/test_vehicle_and_traffic.gd` | Fahrzeug, Verkehrsbudget, Ram-Dismemberment |
| 5. Smoke-Test in Mobile **und** `gl_compatibility` | `tests/test_renderer_compatibility.gd` | Shader-Kompilierung, keine Decal-/GPUParticles-Abhängigkeit, AgX |
| Zusatz: Welt-Smoke | `tests/test_smoke_world.gd` | Szene baut, Chunks, Layer, AgX |
| Zusatz: Gameplay | `tests/test_gameplay_systems.gd` | Waffenrad, Munition, Fahndung, Carry, Missionen, Polizei |
| Zusatz: Geo-Pipeline | `tests/test_geo_pipeline.gd` | LoD2-Parser, Simplifier, Stadtlayout |
| Zusatz: Parzellenlayout | `tests/test_parcel_layout.gd` | keine überlappenden Footprints, **kein Überstand in die Fahrbahn**, Chunk-Ursprung in der Blockmitte, Determinismus |
| Zusatz: NPC-KI | `tests/test_npc_ai.gd` | Bürger läuft wirklich, Polizei läuft statt zu teleportieren, Zielfindung meidet Brücken, Actor wird aus dem Nichts geholt |

---

### Wichtig: Chunk-Konvention

Die **Straßenachsen liegen auf den Chunk-Rändern** (−750, −600, … 600), die
**Chunk-Mitten** entsprechend bei −675, −525, … 675. `WorldBuilder.chunk_to_world()`
und `tools/build_chunks.py` müssen beide diesen Versatz von `CHUNK_SIZE / 2`
rechnen — sonst steht die Bebauung eine halbe Chunkbreite neben dem Straßennetz.

Genau das war bis 2026-12-02 der Fall: 46 von 74 Gebäuden standen in der
Fahrbahn (bis 6,8 m Überstand), die Straßen waren nur auf einer 0,1 m breiten
Linie begehbar, und die NPC-KI lief deshalb nicht. Zwei Tests halten das jetzt
fest (`test_chunk_origin_sits_between_streets`,
`test_no_building_intrudes_into_the_carriageway`).

---

## 4. Assets bauen

```bash
# Chunks (offline, 0 Fremdassets, 100 % CC0 durch Autorenschaft)
python3 tools/build_chunks.py --out worlds/chunks --chunks 10

# Blender-Pipeline (Props, Fernsehturm, Skyline, Gibs, Fahrzeug-Skins)
blender -b -P tools/blender_export.py -- --mode all --out assets
# ... oder ohne Blender-Binary über das bpy-Wheel (verifizierter Weg):
tools/blender/run_bpy.sh tools/blender_export.py -- --mode all --out assets

# Sichtprüfung der Assets/Chunks ohne GPU (Cycles-CPU):
tools/blender/run_bpy.sh tools/render_world.py -- --focus 4,4 --radius 2
tools/blender/run_bpy.sh tools/render_shots.py -- --out docs/shots
build/bpy/venv/bin/python tools/gore_mask.py --out docs/shots/gore_mask.png

# CC0-Assets beschaffen (Netz nötig) + Manifest mit SHA256
python3 tools/asset_fetch.py --list
python3 tools/asset_fetch.py --targets kenney,quaternius,ambientcg --out assets/external

# Berlin-Geometrie (LoD2 -> OSM-Fallback -> prozedural)
python3 tools/geo_fetch.py --probe
python3 tools/geo_fetch.py --source lod2 --bbox 13.4000,52.5150,13.4250,52.5300
```

Jeder Fetch-Lauf muss in `ASSETS_LICENSE_MANIFEST.md` Abschnitt 1 nachgetragen
werden.

---

## 5. Performance-Tuning (die Stellschrauben, die wirklich ziehen)

| Stellschraube | Datei / Setting | Wirkung |
|---|---|---|
| `grid_radius = 1` (3×3) | `ChunkStreamer` | hält ≤ 9 Chunks; +1 Radius vervierfacht Draw Calls |
| ein MultiMesh pro Fassadenstil | `chunk_generator.gd` | 4 statt ~30 Draw Calls pro Chunk |
| `visibility_range_end` für Laternen/Bäume/Poller | `chunk_generator.gd` | Kleinteile verschwinden ab 140–420 m |
| Decal-Pool 50 / Gib-Pool 25 | `gore_pool_manager.gd` | konstante Node-/RAM-Zahl, kein Wachstum |
| CPUParticles3D (18 Partikel) | `gore_pool_manager.gd` | ~0 GPU-Overhead, funktioniert im Compatibility-Renderer |
| Audio-Pool 24 Player | `audio_director.gd` | statt 300+ Audio-Knoten |
| `physics_ticks_per_second = 60` | `project.godot` | 120 Hz nur bei Bedarf (Fahrzeug-Feintuning) |
| `center_of_mass` unter Chassis | `vehicle_controller.gd` | kein Umkippen bei Raycast-Federung |
| Jolt + Tree-Update-Modus 1 | `project.godot` | schnellere Broadphase als Godot-Physics |
| `msaa_3d = 0`, `ssao` aus im Compatibility | `project.godot` / `world_environment_setup.gd` | iGPU-schonend, kein schwarzer Bildschirm |
| Texturen 512 px, VRAM-Kompression an | `project.godot` | 8-GB-RAM-Ziel; 5 Materialien, ~2.6 MB VRAM gesamt |
| Texturen **extern** statt eingebettet | `tools/build_chunks.py` | 19.7 statt 813 KB pro Chunk; jede Kachel wird einmal dekodiert statt 100× |
| Materialien global geteilt (5 Stile) | `tools/build_chunks.py` | Texturbindekosten steigen nicht mit der Chunk-Zahl |

### Gemessene Werte (headless, 2 vCPU / 3,8 GB RAM Sandbox, Godot 4.7.2 custom build)

Headless kann keine GPU-Frametimes messen. Gemessen wurden die CPU-Kosten, die
auf dem Zielgerät den Ausschlag geben — reproduzierbar mit:

```bash
"$GODOT_BIN" --headless --path . res://scenes/bench.tscn
# -> build/test-results/bench.log
```

| Messung | Ergebnis (Sandbox) | Einordnung für iGPU/8 GB |
|---|---|---|
| Chunk-Generierung, 9 Kacheln (MultiMesh + Kollision) | **20,2 ms total = 2,2 ms/Kachel** | Nachladen eines Chunks kostet ~2 ms Main-Thread; mit GLB + Threaded Load sogar 0 ms |
| Gebäude in 9 Chunks | 57 | 763 Gebäude im gesamten 1,5-km-Sektor, 4 Draw Calls pro Chunk |
| Szenenaufbau komplett (`main.tscn`, 3×3 Grid, Props, NPCs, HUD) | **137,8 ms** | einmalig beim Start; mit gebackenen Chunks + Ladebildschirm unsichtbar |
| Nodes im steady-state (9 Chunks + Props + 18 NPCs + Fahrzeuge) | **2 413** | flach, weil Deko/Gehäuse in MultiMeshes stecken |
| Straßen-Props aktiv | 101 (11 pro Chunk, deterministisch) | +14 RigidBodies pro zusätzlichem Chunk, hart an den Chunk gekoppelt |
| `process_frame_avg` (Welt läuft, 120 Frames) | **6,8 ms** | entspricht ~147 FPS CPU-seitig; GPU ist auf dem Zielgerät der Bottleneck |
| 10 Ragdolls spawnen (Tod + Impuls) | 2,00 ms | einmalig pro NPC-Tod |
| **10 Ragdolls simulieren** | **16,3 ms/Frame** | ⚠️ der teuerste Posten: Ragdolls sind der Grund für das 60-FPS-Ziel, nicht 144 |
| 100 Blut-Decals setzen (Ring-Buffer) | 2,84 ms für alle 100, Pool bleibt bei 50 | 0,03 ms pro Decal |
| 25 Gibs registrieren (Ring-Buffer) | 0,18 ms, Pool bleibt bei 25 | praktisch kostenlos |
| 200 lose RigidBodies | 16,6 ms/Frame | ⚠️ volle Physiklast; im Spiel sind es ~100 Props → ~8 ms |

**Wichtigste Erkenntnis aus der Messung:** Die Physik (viele Ragdolls, viele lose
Props) dominiert die CPU, nicht das Rendering der Stadt. Deshalb:
* Ragdolls simulieren nicht ewig → `GIB_SLEEP_AFTER`/Freeze im Gore-Pool,
* Props schlafen automatisch (Jolt `can_sleep`),
* Fahrzeuge im Verkehr laufen kinematisch (`TrafficManager.MAX_LIVE_ACTIVE = 14`),
* `common/max_physics_steps_per_frame = 4` verhindert Spirale bei Framedrops.

Wenn auf dem Zielgerät < 30 FPS: erst `grid_radius` prüfen (muss 1 sein), dann
`scaling_3d/scale = 0.85`, dann `directional_shadow_max_distance = 120`. Ragdolls
gleichzeitig begrenzen (z. B. `max_live_chunks` unverändert, aber NPC-Zahl im
Grid reduzieren) — das ist der stärkste Hebel.

Frame-Time-Ziel auf dem echten Gerät: Mobile-Renderer, 1280×720,
`scaling_3d/scale = 1.0`. Falls < 30 FPS: `scale` auf 0.85, `grid_radius` bleibt 1,
`directional_shadow_max_distance` auf 120 m.

---

## 6. Bekannte Grenzen dieses Builds — und was daraus wurde

### Grenze A: kein sichtbares Fenster in dieser Sandbox → gelöst durch Cycles-CPU

Der hier gebaute Godot-Editor ist **headless-only** (`vulkan=no`, `opengl3=no`,
`x11=no`), weil keine GPU/Treiber verfügbar sind. Auf Engine-Ebene ist das nicht
umgehbar: `DisplayServerHeadless` meldet nur den Treiber `dummy`, `main.cpp`
validiert Renderer↔Treiber strikt (`mobile` nur mit Vulkan/D3D12/Metal,
`gl_compatibility` nur mit OpenGL). Ein sichtbares Fenster braucht einen
Godot-Build mit Grafiktreiber (Abschnitt 1, Variante A).

**Ersatz mit Beweiswert:** `tools/render_world.py` importiert die *echten*
`worlds/chunks/*.glb` in Blender und rendert mit Cycles auf der CPU. Bilder in
`docs/shots/` — darunter `world_aerial.png` mit 5 × 5 Chunks (750 × 750 m).
`--check` liefert Maschinen-Statistik (Meshes, Dreiecke, Materialien,
Bounding-Box) und bricht bei leeren GLBs ab.

### Grenze B: „Blender ist nicht installiert" → gelöst über das bpy-Wheel

`tools/blender/run_bpy.sh` installiert `bpy==4.5.9` (Blender 4.5 LTS als
Python-Modul, ~373 MB) in `build/bpy/venv` und baut fehlende X11-/GL-Stubs
(`tools/blender/make_stubs.py`). Dann laufen `blender_export.py`,
`render_shots.py` und `render_world.py` ohne Blender-Binary und ohne Display.
EEVEE ist nicht erreichbar (kein GL-Kontext); Cycles-CPU ist der Renderpfad.

### Grenze C: Berlin LoD2/OSM nicht abrufbar → Verarbeitungskette fertig und getestet

Die Daten-Hosts antworten nicht (`000`): `overpass-api.de`, `daten.berlin.de`,
`download.geofabrik.de`, `api.openstreetmap.org`, `nominatim.openstreetmap.org`,
`download.bbbike.org`. Kein Download ist möglich — das lässt sich hier nicht
lösen.

**Was lösbar war, ist gelöst:** die gesamte *Verarbeitungskette* hinter dem
Download. `tools/lod2_convert.py` liest CityGML jetzt selbst (kein Blender-
Addon, keine GDAL-Installation nötig) und `tools/build_chunks.py` backt echte
LoD2-Footprints, sobald sie vorliegen:

```bash
# 1. CityGML (aus data/lod2/, sobald heruntergeladen) -> GeoJSON
python3 tools/lod2_convert.py --in data/lod2 --out data/lod2_buildings.geojson

# 2. Konverter selbst pruefen (synthetisches CityGML, kein Netz)
python3 tools/lod2_convert.py --selftest

# 3. Chunks mit echten Footprints backen (sonst prozeduraler Fallback)
python3 tools/build_chunks.py --lod2 data/lod2_buildings.geojson --out worlds/chunks
```

Verifiziert wurde der komplette Weg mit synthetischem CityGML (zwei Gebäude mit
`lod2Solid` bzw. `lod2MultiSurface`): 18,6 m `measuredHeight`, 500 m² Footprint,
geschlossener 5-Punkt-Ring → GeoJSON → GLB → Blender-Render zeigt die Gebäude
an den erwarteten Weltkoordinaten.

Alternativpfad über Fiona (Wheel mit gebündeltem GDAL 3.9.2 / GML-Treiber):
`convert_pbf_with_fiona()` liest GML/GeoJSON/GPKG direkt, ohne GDAL-Installation
(`gdal` und `pygdal` von PyPI scheitern hier an fehlendem `gdal-config`, Fiona
bringt GDAL mit).

Achtung bei echten Daten: die LoD2-EPSG:25833-Koordinaten werden im Konverter
auf den Weltmittelpunkt verschoben (Konstanten `392460.0`/`5820560.0`); bei
einem anderen Kartenausschnitt müssen sie angepasst werden.

### Grenze D: iGPU-Frame-Times → Draw-Call-Messung + Kostenbudget

Ein *echter* Frame-Zeit-Messwert auf iGPU ist hier nicht erzeugbar: es gibt
keine GPU, keinen Vulkan-Loader und keinen OpenGL-Kontext. Mesa/lavapipe sind
weder installiert noch per pip beschaffbar (die PyPI-Pakete mit „mesa"/„vulkan"
im Namen sind Bindings ohne Treiber — `PyMesa` ist ein Astrophysik-Paket).

Zwei Ersatzmessungen, die belastbar sind:

1. **CPU-Frame-Kosten (gemessen):** `process_frame_avg` = **6,8 ms** über
   120 Frames mit voll aufgebauter Welt (Abschnitt 5).
2. **Draw Calls pro Frame (gemessen, nicht geschätzt):** der Benchmark zählt
   jetzt jede `MultiMeshInstance3D` und `MeshInstance3D` und schlüsselt sie
   nach Herkunft auf:

   | Herkunft | Draw Calls | Anmerkung |
   |---|---|---|
   | Chunks (gebackene GLBs) | 83 | 9 Chunks, ~9 Gebäude je Chunk + Ground |
| — davon Kollision | (83 Bodies) | zählen nicht als Draw Call, stehen aber im Baum |
   | Straßen-Props | 101 | ein `MeshInstance3D` pro Physik-Prop |
   | **NPCs** | **18** | 18 Figuren × **1** MultiMesh (13 Instanzen darin) |
   | Sonstiges | 13 | Einschlagmarken, Fahrzeuge |
   | **Summe** | **215** | ohne NPC- und Prop-Culling gemessen |

   **Props sind seit 2026-12-02 distanzgecullt** (`scripts/world/prop_culler.gd`):
   gemessen lagen 83 von 101 Props weiter als 120 m vom Spieler, kosteten aber
   je einen Draw Call und einen aktiven Solver-Körper. Ausgeblendet wird ab
   110 m, wieder eingeblendet ab 95 m (Hysterese gegen Flackern); getragene und
   fliegende Props bleiben unangetastet. Ergebnis: `draw_calls_estimate`
   **215 → 133**, `props_visible 101 → 19`, `props_frozen 82`. Ein gestaffelter
   Durchlauf (25 Props pro Tick, 4 Hz) kostet 0,08 ms.

   > **Korrektur einer früheren Fehlmessung.** Bis hier standen 468 Draw Calls
   > für die NPCs (18 × 26) und 653 gesamt. Beides war falsch: der Zähler hat
   > die 13 **unsichtbaren** Stumpf-Kappen pro NPC mitgezählt, die nie einen
   > Draw Call erzeugen. Die tatsächlichen 234 sind jetzt zusätzlich zu 18
   > gebündelt — siehe unten.

   **Was den NPC-Anteil von 234 auf 18 gebracht hat** (ohne Skinning, ohne
   Atlas): `scripts/actors/limb_batcher.gd` bündelt die 13 Körperteile eines
   NPC in **ein** `MultiMeshInstance3D` mit 13 Instanz-Transforms. Das Skelett
   treibt weiterhin nur Transforms — genau das, was Ragdoll und
   Dismemberment brauchen. Kosten: ein CPU-Transform-Update pro Frame und NPC
   (nur bei Änderung geschrieben), gespart werden 13 Draw Calls pro Figur.

   Die Stumpf-Kappen (blutende Kappen an abgetrennten Stellen) entstehen
   **erst bei der Abtrennung** über `_ensure_stump_mesh()`; vorher wurden 13
   unsichtbare `MeshInstance3D` pro NPC dauerhaft mitgeschleppt (234 Nodes).

   Zusätzlich setzt `scripts/main.gd` beim Spawn ein Distanz-Culling auf alle
   NPC-Meshes (`visibility_range_end = 55 m`), weil die Boxen darüber < 20 px
   groß sind. Im echten Renderer bleiben damit ~4 der 18 NPC-Meshes aktiv.
   (Headless wirkt `visibility_range` nicht, deshalb misst der Benchmark 203
   und nicht 137.)

**Kostenbudget für Zielhardware** (rechnet mit den gemessenen Zahlen):

```bash
python3 tools/gpu_budget.py            # alle drei Szenarien
python3 tools/gpu_budget.py --preset low
```

| Szenario | Draw Calls | GPU-Schätzung | Frame (max CPU/GPU) |
|---|---|---|---|
| Praxis (GLB + NPC- und Prop-Culling) | **119** | 6,90 ms | **6,90 ms → ~145 FPS** |
| nur Stadtgebäude, kein NPC-Culling | 246 | 9,87 ms | 9,87 ms |
| theoretisch MultiMesh-Stadt | 201 | 9,17 ms | 9,17 ms |

Das Budget liegt mit **6,90 von 11,90 ms** (60-FPS-Ziel) im Rahmen; der
Fehlerbalken ist ±35 % (Treiber, Speicherbandbreite, Auflösung, iGPU-Drosselung).
Das ersetzt **keine** Messung auf Zielhardware — es sagt nur, ob das
Draw-Call- und Dreiecksbudget grundsätzlich passt.

**Wichtig zur Einordnung:** diese Zahlen messen Draw Calls. Die gebackene Welt
brauchte zusätzlich eine Korrektur, damit sie überhaupt begehbar ist: der
GLB-Pfad hatte **keine Kollision** und alle 9 Chunks standen auf (0,0,0).
Details im Changelog; festgehalten in `tests/test_chunk_collision.gd`.

Der frühere größte Einzelposten — die **101 Straßen-Props** (ein Mesh pro
Physik-Prop) — ist mit dem Distanz-Culling auf **19 sichtbare** geschrumpft
(215 → 133 Draw Calls). Material- und Mesh-Sharing je Prop-Art ist zusätzlich
umgesetzt (101 → 6 Ressourcen); es senkt die Draw Calls **nicht** (gemessen 203
vorher wie nachher), spart aber RAM und Sortieraufwand.

Nächster offener Hebel: **Props im Stillstand in ein MultiMesh überführen**
(`MultiMeshInstance3D` je Prop-Art, Instanzen nur für ruhende Props innerhalb
der Cull-Distanz). Das würde die 19 verbleibenden Prop-Draw-Calls auf ~6
drücken, kostet aber einen Umbau von `PhysicsProp3D` (Node-Transform ↔ Instanz-
Transform synchron halten, beim Aufwecken herausnehmen). Bewusst nicht in
diesem Schritt: erst sollte das Culling messbar greifen.

## 7. Lizenzübersicht (Kurzfassung)

* **Engine:** Godot 4.7.2 (MIT), Gut (MIT).
* **Alle Assets im Repo:** generiert → **CC0** (eigene Autorenschaft).
* **Fremdcode:** nur nachimplementierte Konzepte (MIT-Vorbilder), siehe
  `ASSETS_LICENSE_MANIFEST.md` Abschnitt 3.
* **Geodaten (optional, nicht eingecheckt):** Berlin LoD2 (DL-DE-Zero-2.0),
  OSM (ODbL, Attribution nötig).
* **Verboten:** Mixamo-Rohdaten, Sonniss-GDC-Samples, `figurophobia/gore`.
