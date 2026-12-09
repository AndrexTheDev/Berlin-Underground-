# SETUP — frischer Checkout bis spielbare Welt

Zwei Stufen. **Stufe 1 genügt, um zu spielen** — die Stadt wird dann prozedural
gebaut. Stufe 2 hebt dieselbe Welt auf die gebackenen GLB-Chunks mit echten
LoD2-Grundrissen und PBR-Texturen.

---

## Stufe 0 — Engine und Werkzeuge (einmal, ~30 s)

```bash
tools/bootstrap_toolchain.sh
```

Holt Godot 4.7.2 (headless), bpy 4.5.9, gdtoolkit, scons, pyproj und fiona
(GDAL). Prüfsummen werden verifiziert. Alles landet in `build/toolchain/`
(gitignored), nichts davon im Repo.

Status jederzeit prüfen:

```bash
tools/bootstrap_toolchain.sh --check
```

```
  Godot (entpackt)           OK
  Godot (Repo-Cache)         OK
  bpy (venv)                 OK
  bpy Stubs                  OK
  Repo-Wheels (offline)      OK
  bpy-Wheel-Cache            leer (ok, PyPI in ~3 s)
  gdlint (py venv)           OK
  scons (py venv)            OK
  pyproj                     OK
  fiona/GDAL                 OK
  numpy<2 (py venv)          OK
  bpy importierbar           OK
```

---

## Stufe 1 — Sofort spielen (prozedurale Stadt)

```bash
export GODOT_BIN=build/toolchain/godot/godot
"$GODOT_BIN" --headless --path . --import     # Klassen registrieren (Pflicht nach jedem Pull)
"$GODOT_BIN" --path .                          # spielen
```

Ohne `worlds/chunks/` baut `scripts/world/chunk_streamer.gd` jeden Chunk über
`_build_procedural()` aus `scripts/world/chunk_generator.gd`. Dieselbe Stadt:
Straßenraster, Spree, Brücken, Parzellen, Props — nur ohne die gebackenen
Meshes, LoD2-Grundrisse und PBR-Texturen.

---

## Stufe 2 — Gebackene Welt

```bash
export GODOT_BIN=build/toolchain/godot/godot
PY=build/toolchain/py/venv/bin/python
BPY="env LD_LIBRARY_PATH=build/toolchain/bpy/stubs build/toolchain/bpy/venv/bin/python"

# 1) PBR-Texturen ZUERST (albedo + normal + manifest.json)
$BPY tools/blender_bake_textures.py -- --out assets/textures

# 2) Spiel-Assets über bpy: Props, Gibs, Fahrzeuge, Hero, Skyline + HL2-Detail-Assets
$BPY tools/blender_export.py -- --mode all --out assets
tools/blender/run_bpy.sh tools/blender/build_hl2_assets.py

# 3) 100 GLB-Chunks (inkl. LoD2, Spree, Brücken) — ~20 s
#    MUSS NACH 1) LAUFEN: die Chunks lesen assets/textures/manifest.json ein.
#    In der falschen Reihenfolge entstehen GLBs ohne TEXCOORD_0 und ohne
#    Texturen — der Bake meldet trotzdem Erfolg, erst test_world_textures
#    schlägt fehl (im Test nachgestellt).
$PY tools/build_chunks.py --out worlds/chunks --chunks 10

# 4) Klassen neu registrieren, dann starten
"$GODOT_BIN" --headless --path . --import
"$GODOT_BIN" --path .
```

Danach findet `chunk_streamer` die GLBs über `ResourceLoader.exists()` und
bevorzugt sie automatisch — kein Schalter, keine Konfiguration.

### Varianten

| Ziel | Befehl |
|---|---|
| Ohne Texturen (schnell, Farbfaktor) | `build_chunks.py --out worlds/chunks --chunks 10 --no-textures` |
| Texturen in jedes GLB einbetten (Standalone, ~40× größer) | `build_chunks.py --embed-textures` |
| Nur Statistik, nichts schreiben | `build_chunks.py --verify` |
| LoD2 gezielt einspielen | `--lod2 data/lod2_buildings.geojson` |

---

## Daten, die im Repo bleiben (Metadaten, kein Ballast)

| Datei | Größe | Warum im Repo |
|---|---|---|
| `data/lod2_buildings.geojson` | 239 KB | echte Grundrisse, DL-DE-Zero-2.0 — Grundlage des Bakes |
| `data/transit_stops.json` | 59 KB | VBB-Zugänge, aus offenen Daten erzeugt |
| `data/missions.json` | — | Missionsdefinitionen |

LoD2 **neu erzeugen** (Rohdaten extern, `assets_external/`):

```bash
$PY tools/lod2_reproject.py --in assets_external/lod2_raw.geojson \
    --out data/lod2_buildings.geojson --anchor-bake --min-area 10
```

`--min-area` verwirft Extraktionsartefakte der Quelle (Fragmente unter 10 m²).

---

## Tests

```bash
tools/run_tests.sh "$GODOT_BIN"
```

Nach Stufe 1 sind **24 Tests `pending`** statt grün: sie prüfen die gebackenen
Chunks (Kollision, Merge, Texturen, LoD2-GLB-Konsistenz) und können ohne Bake
nicht laufen. `pending` ist Absicht — ein stilles `return` würde einen grünen
Test vortäuschen. Nach Stufe 2 laufen alle 215.

---

## Warum die Assets nicht im Repo liegen

| Kategorie | Größe vorher | Jetzt |
|---|---|---|
| Godot-xz + Python-Wheels (`toolchains/`) | 105 MB | 0 — `bootstrap_toolchain.sh` |
| Bildschirmfotos (`docs/shots/`) | 8,4 MB | 0 — `tools/render_shots.py` |
| GLB-Assets (`assets/`) | 3,7 MB | 0 — `tools/blender_export.py` |
| GLB-Welt (`worlds/chunks/`) | 6,1 MB | 0 — `tools/build_chunks.py` |
| **Repository** | **131,6 MB** | **< 2 MB** |

Quellcode und Doku zusammen bleiben unter 2 MB; alles andere entsteht in
Sekunden bis Minuten aus den Generatoren. Lizenzen und Herkunft jeder
erzeugten Datei: `ASSETS_LICENSE_MANIFEST.md`.
