# Berlin Underground

3D-Open-World-Actionspiel im GTA-Stil, Setting **Berlin-Mitte** (Startsektor
Alexanderplatz, 1,5 × 1,5 km). Half-Life-2-Objektphysik (Jolt), Postal-2-artiges
Dismemberment und HL2-Optik (PBR + AgX + Distanznebel) — gebaut für Laptops mit
iGPU und 8 GB RAM.

* **Engine:** Godot 4.7.2 (nativ Jolt Physics 3D), Mobile-Renderer mit
  getestetem Fallback auf Compatibility / OpenGL 3
* **Assets:** 100 % lizenzsicher — alles im Repo ist generiert (CC0).
  CC0-Quellen für die nächste Ausbaustufe sind dokumentiert, aber nicht
  eingecheckt. Keine Mixamo-/Sonniss-Daten, kein `figurophobia/gore`.
* **Stadt:** deterministische 10×10-Chunk-Kacheln à 150 m, Spree mit Brücken,
  Altbau/Klinker/Plattenbau/Beton, Streaming mit 3×3-Grid

## Schnellstart

```bash
export GODOT_BIN=/pfad/zu/godot-4.7.2
"$GODOT_BIN" --headless --path . --import
"$GODOT_BIN" --path .                       # spielen
./tools/run_tests.sh "$GODOT_BIN"           # Abnahme-Tests
```

Ausführlich: **[RUN_AND_OPTIMIZE.md](RUN_AND_OPTIMIZE.md)**

## Steuerung (Auszug)

| Taste | Wirkung |
|---|---|
| W A S D / Maus | Laufen, umsehen |
| E | Interagieren (Props aufheben, Fahrzeug, Kanister) |
| F | Fahrzeug ein-/aussteigen |
| Q | Pinkeln (optional, Postal-2-Mechanik) |
| **F5** | **Spiel speichern** (`user://saves/slot1.json`) |
| **F9** | **Spiel laden** |

Tag/Nacht läuft automatisch (96 Minuten pro Spieltag, Berliner Koordinaten).
Wetter wechselt alle 1,5–4 Minuten zwischen klar, Regen, Sturm, Schnee und
Nebel — deterministisch aus `WeatherSystem.seed_value`.

## Echte Renderings (ohne GPU erzeugt)

Die Bilder unten werden nicht nachgebaut, sondern mit Blender/Cycles-CPU aus
den **echten** Dateien des Repos gerendert (`tools/render_world.py`,
`tools/render_shots.py` — bpy-Wheel, kein Blender-Binary, kein Display):

| Bild | Zeigt |
|---|---|
| `docs/shots/world_aerial.png` | 5 × 5 gestreamte Chunks (750 × 750 m) aus `worlds/chunks/*.glb` |
| `docs/shots/city_shot.png` | Blockrand, Fensterraster, Spree mit Brücke |
| `docs/shots/props_shot.png` | Straßen-Props aus `assets/props/*.glb` |
| `docs/shots/gibs_shot.png` | Gib-Meshes mit Stumpf-Kappen (`assets/gibs/*.glb`) |
| `docs/shots/hero_shot.png` | Fernsehturm-Silhouette (`assets/hero/`) |
| `docs/shots/vehicles_shot.png` | Taxi/Polizei/BVG/Civilian-Skins |
| `docs/shots/gore_mask.png` | gebackene Blut-Maske aus `shaders/blood_splat.gdshader` |

Reproduzieren:

```bash
tools/blender/run_bpy.sh tools/render_shots.py -- --out docs/shots
tools/blender/run_bpy.sh tools/render_world.py -- --focus 4,4 --radius 2
```

## Dokumente

| Datei | Inhalt |
|---|---|
| `RUN_AND_OPTIMIZE.md` | Engine-Build, Start, Tests, Performance-Stellschrauben, Messwerte |
| `ASSETS_LICENSE_MANIFEST.md` | Jede Datei mit Quelle und Lizenz; Verbotsliste |
| `CHANGELOG_AUTONOMOUS.md` | Arbeitsprotokoll inkl. Selbstheilungs-Ereignissen |
| `ROADMAP.md` | Geplante Features (Ego-Ansicht, Pinkeln, Feuerspur, Skateboard) mit Abnahmekriterien; erledigte Punkte sind als solche markiert |
| `docs/ASSET_PIPELINE.md` | Wie Chunks, Props, Gibs entstehen (inkl. bpy-Renderings) |
| `docs/MCP_NOTES.md` | Status der `@satelliteoflove/godot-mcp`-Anbindung |
| `docs/ATTRIBUTION.md` | Attributionsblock für Auslieferung mit OSM/LoD2 |

## Struktur

```
scenes/main.tscn           dünne Szene, Welt wird in main.gd aufgebaut
scripts/world/             WorldBuilder, ChunkStreamer, ChunkGenerator, LoD2-Import
scripts/physics/           PhysicsProp3D (HL2), GravityCarryComponent
scripts/actors/            PlayerController, HumanoidActor (Ragdoll + Dismemberment)
scripts/combat/            GorePoolManager (50 Decals / 25 Gibs, hart gedeckelt)
scripts/vehicles/          VehicleController (Raycast-Federung), TrafficManager
scripts/ai/                PoliceDirector (Fahndungssterne)
scripts/game/              GameState, AudioDirector (synthetisch), MissionSystem
scripts/ui/hud.gd          HUD + Minimap ohne Asset-Abhängigkeit
shaders/blood_splat.gdshader   Mobile + Compatibility tauglicher Splat
tools/                     build_chunks.py, blender_export.py, asset_fetch.py,
                           geo_fetch.py, bench_headless.gd, run_tests.sh
tests/                     GUT-Suite (Pflicht-Abnahme + Zusatztests)
worlds/chunks/             gebackene GLB-Kacheln (optional, generiert)
```
