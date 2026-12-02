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

## Dokumente

| Datei | Inhalt |
|---|---|
| `RUN_AND_OPTIMIZE.md` | Engine-Build, Start, Tests, Performance-Stellschrauben, Messwerte |
| `ASSETS_LICENSE_MANIFEST.md` | Jede Datei mit Quelle und Lizenz; Verbotsliste |
| `CHANGELOG_AUTONOMOUS.md` | Arbeitsprotokoll inkl. Selbstheilungs-Ereignissen |
| `docs/ASSET_PIPELINE.md` | Wie Chunks, Props, Gibs entstehen |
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
