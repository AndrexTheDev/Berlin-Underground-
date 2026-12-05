# `assets/` — erzeugt, nicht eingecheckt

Dieser Ordner ist im Repository **leer**. Alles darin entsteht aus Skripten,
weil schwere Assets nicht ins Repo gehören (siehe `.gitignore` und
`ASSETS_LICENSE_MANIFEST.md`). Nur diese Datei ist eingecheckt.

## Was hier landet (und wodurch)

| Pfad | Erzeuger | Größe |
|---|---|---|
| `assets/textures/` | `tools/blender_bake_textures.py` | ~5 Materialien, 512 px |
| `assets/textures/manifest.json` | dito | Arm, Normal, Rauheit, Kachelmaß |
| `assets/audio/` | **nicht mehr benutzt** — der `SFX`-Bus wird prozedural in `audio_director.gd` angelegt | — |
| `assets/animations/` | `python3 tools/asset_fetch.py --targets animations --out assets` | 3,5 MB gepackt, 46 Clips |

## Echte Figurenanimationen

`assets/animations/` bekommt die Quaternius Universal Animation Library
(CC0 1.0, 46 Clips, Rigify-Rig mit `DEF-*-Knochen`):

```bash
python3 tools/asset_fetch.py --targets animations --out assets
python3 tools/animations_import_check.py      # muss Exit 0 melden
```

Danach laufen die Figuren ueber `AnimRetarget` mit echten Clips. Fehlt der
Ordner, bleibt alles bei `AnimProcedural` — gleiche Zustaende, andere
Pose-Quelle, kein Fehler.

## Werkzeuge

```bash
# Texturen (bpy-Wheel, kein Blender-Binary nötig)
LD_LIBRARY_PATH=build/toolchain/bpy/stubs \
  build/toolchain/bpy/venv/bin/python tools/blender_bake_textures.py -- --out assets/textures

# danach die Chunks neu backen — sie lesen den Textursatz
build/toolchain/py/venv/bin/python tools/build_chunks.py --out worlds/chunks --chunks 10
```

**Reihenfolge ist Pflicht:** Texturen **vor** Chunks. Umgekehrt entstehen GLBs
ohne `TEXCOORD_0` und ohne Normalen, und der Bake meldet trotzdem Erfolg.
`build_chunks.py` warnt inzwischen, `tests/test_world_textures.gd` prüft es.

## Warum hier nichts liegt

Ein Release-Build ist vollständig, sobald die Skripte gelaufen sind — das Repo
enthält nur Quellcode, Konfiguration, Manifeste und die prozeduralen
Generatoren. Frühere Fassungen trugen 131,6 MB Binärlast im Git; die Historie
dazu steht in `CHANGELOG_AUTONOMOUS.md`.

**Wenn ein Pfad unter `assets/` in `project.godot` steht, ist das ein Fehler:**
er existiert im frischen Klon nicht. Genau so fehlte einmal
`assets/audio/default_bus_layout.tres` — das Spiel lief dann ohne jeden Ton.
`tests/test_hud_and_audio.gd::test_projektdatei_verweist_nur_auf_vorhandene_pfade`
prüft seither jeden `res://`-Pfad in der Projektdatei gegen das Dateisystem.
