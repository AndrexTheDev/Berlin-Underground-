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

## Blender-Schritt (optional, für echte Meshes)

`blender -b -P tools/blender_export.py -- --mode all --out assets`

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
