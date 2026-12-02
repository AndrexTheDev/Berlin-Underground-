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
  Main-Thread-Hitch. Datei pro 150-m-Kachel ≈ 9,5 KB.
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

## Texturen

Ziel: 512–1024 px, PNG/TGA als Quelle, VRAM-Kompression an
(`project.godot → rendering/textures/vram_compression/*`). Kein DDS.
Atlas-Bildung passiert je Materialfamilie (Altbau-Putz, Klinker, Beton,
Asphalt, Kopfsteinpflaster), damit ein Chunk mit einem Atlas auskommt.
