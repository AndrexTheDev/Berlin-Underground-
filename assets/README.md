# `assets/` — überwiegend erzeugt, vier Kategorien eingecheckt

Der Thin-Repo-Ansatz gilt weiter: schwere Assets entstehen aus Skripten und
liegen **nicht** im Git (siehe `.gitignore`). Ausgenommen sind vier Kategorien,
deren Lizenznachweis lückenlos ist — zusammen **7,3 MB**:

| Pfad | Im Git? | Herkunft / Lizenz | Größe |
|---|---|---|---|
| `assets/animations/` | **ja** | Quaternius Universal Animation Library, CC0 1.0 — `LICENSE` liegt bei | 3,9 MB |
| `assets/textures/` | **ja** | 7 ambientCG-PBR-Sets, CC0 1.0, 2048 → 512 px | 1,4 MB |
| `assets/audio/` | **ja** | Kenney (Starter-Kit-FPS/City-Builder), CC0 — `LICENSE_SOURCE.md` liegt bei | 1,5 MB |
| `assets/props/` | **ja** | Kenney City-Builder, CC0 — Bäume + Brunnen, 152 KB | 152 KB |
| `assets/skyboxes/` | nein | Poly Haven HDRI, CC0 — per `asset_fetch.py` | 13 MB |

**Warum nur Bäume und ein Brunnen aus den 3D-Modellen:** die City-Builder-Modelle
sind auf 1 x 1 m normiert — `building-small-c.glb` ist 1,00 x 1,75 x 1,00 m. Das
sind Maßstabsmodelle für ein Bauspiel, keine Gebäude. Unser Haus ist 17 m hoch
und 43 m breit; ein 1-m-Klotz darauf skaliert ergibt eine geflieste Fassade.
Ein Baum ist dagegen in jedem Maßstab ein Baum — der ist übernommen
(`grass-trees-tall`, 5,6 x 4,0 m, 380 Dreiecke, Basis auf y = 0).

**Audio:** 22 OGG-Dateien. `ambience.ogg` ist 63 s echte Stadtatmosphäre und
ersetzt das synthetische `city_ambience`. Neun weitere Zuordnungen in
`audio_director.gd`; der Rest bleibt synthetisch, weil es kein Gegenstück gibt
oder die Datei zu kurz ist (`toggle.ogg` 0,01 s ist kein Ampelticken).

Die Herkunft der Texturen ist am 2026-12-01 gegen das Archiv nachgemessen
worden: mittlerer Kanalabstand **2,3–7,2 von 255** gegen die jeweilige
2048-px-Originaldatei, also eindeutig daraus abgeleitet. Die HDRIs sind
**bitgleich** (identische SHA256). Details in `ASSETS_LICENSE_MANIFEST.md`.

Warum nicht mehr: eine volle Weltbake sind 174×174 = 30.276 Kacheln à 32 KB,
also **0,92 GB** bei 1 GB Repo-Limit. Git zählt jede Änderung, nicht den
Endstand — ein zweiter Bake nach einem Kartenfix wäre nicht mehr committbar.
Die Weltkacheln bleiben deshalb Generator-Sache.

## Was hier erzeugt wird (und wodurch)

| Pfad | Erzeuger | Größe |
|---|---|---|
| `assets/textures/` | `tools/blender_bake_textures.py` **oder** `asset_fetch.py` | 5 Materialien, 512 px |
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
