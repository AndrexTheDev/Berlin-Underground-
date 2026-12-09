# Berlin Underground

3D-Open-World-Actionspiel im GTA-Stil, Setting **ganz Berlin im Massstab 1:1**
(43,4 × 38,4 km, Ursprung Alexanderplatz). Half-Life-2-Objektphysik (Jolt),
Postal-2-artiges Dismemberment und HL2-Optik (PBR + AgX + Distanznebel) —
gebaut für Laptops mit iGPU und 8 GB RAM.

* **Engine:** Godot 4.7.2 (nativ Jolt Physics 3D), Mobile-Renderer mit
  getestetem Fallback auf Compatibility / OpenGL 3
* **Assets:** 100 % lizenzsicher — alles im Repo ist generiert (CC0).
  CC0-Quellen für die nächste Ausbaustufe sind dokumentiert, aber nicht
  eingecheckt. Keine Mixamo-/Sonniss-Daten, kein `figurophobia/gore`.
* **Stadt:** ganz Berlin 1:1 — 174 × 174 Chunk-Kacheln à 250 m, **766 echte
  Straßenachsen** (davon 49 Hauptachsen mit realen Koordinaten und Breiten),
  echte Stadtgrenze, 8 Seen, 6 Waldgebiete, der mäandernde Spree-Verlauf mit
  Brücken an den echten Querungen, Altbau/Klinker/Plattenbau/Beton,
  Streaming mit 9×9-Grid (2,25 km Sichtfenster)
* **Parks:** 12 echte Parks (973 ha) nach amtlichen Flächen — Tiergarten,
  Tempelhofer Feld, Treptower Park, Volkspark Friedrichshain, Görlitzer Park,
  Hasenheide, Mauerpark, Viktoriapark, Gleisdreieck, Jungfernheide,
  Boxhagener Platz, Monbijoupark — mit Terrain, Vegetation, Wegen, Wasser,
  Licht und **datengetriebenen Kriminalitätszonen** (PKS-Zahlen)
* **Untergrund:** **13 027 echte U-/S-Bahn-Zugänge** aus den offenen
  VBB-Daten (`derhuerst/vbb-entrances`, CC BY 3.0) — Zugangsgräben mit Rampe,
  8 Bahnsteige, Tunnel auf Bahnsteigtiefe, alle 16 Linien von U1 bis S25.
  Gebaut wird im 900-m-Radius um den Spieler, der Rest beim Näherkommen.
  Vom Zugang zum Bahnsteig führt ein begehbarer Gang — aber nur, wo er
  baubar ist: von den 208 Zugängen im Startradius haben **46** einen
  kollisionsfreien Anschluss (28 gerade, 18 mit Knick), die übrigen 162
  enden auf einem Podest. Berliner Zugänge stehen dicht (898 Paare unter
  60 m), ein Gang kann nicht durch einen fremden Graben führen. Der Gang darf
  hinter der eigenen Stirnwand abbiegen, um den eigenen Graben zu umrunden;
  gesucht wird die kürzeste freie Verbindung bis 120 m. Geprüft wird das,
  nicht behauptet (`test_gang_zum_bahnsteig_ist_begehbar` läuft den Gang im
  Physiklauf ab, `test_kein_gang_durch_einen_fremden_zugang` prüft jeden
  Wegpunkt gegen alle Zugänge)
* **Maßstab:** 1:1 und nichts anderes. Entfernungen im Spiel sind die echten:
  Berghain liegt 2 326 m vom Alex, Sisyphos 4 735 m

## Schnellstart

```bash
export GODOT_BIN=/pfad/zu/godot-4.7.2
"$GODOT_BIN" --headless --path . --import
"$GODOT_BIN" --path .                       # spielen
./tools/run_tests.sh "$GODOT_BIN"           # Abnahme-Tests
```

Ausführlich: **[RUN_AND_OPTIMIZE.md](RUN_AND_OPTIMIZE.md)**

## Maßstab und Geodaten

Die Welt ist **1:1**. Ursprung ist der Alexanderplatz, Norden ist `-z`, Osten
ist `+x`:

```
x = (lon − 13,413537) · cos(52,521522°) · 111 320
z = −(lat − 52,521522) · 111 320
```

Chunk (0,0) liegt auf dem Alex; `chunk_to_world(cx, cy) = (cx · 250, 0, cy · 250)`
und `world_to_chunk(p) = (round(p.x / 250), round(p.z / 250))`.

Die Geometrie steht als Konstanten im Repo (`berlin_geo.gd`, `street_grid.gd`,
`data/parks.json`) — kein Download nötig, kein Netz zur Laufzeit. Quellen:
OpenStreetMap (ODbL 1.0) für Straßenverläufe und Breiten, amtliche
Parkflächen, PKS-Zahlen des Berliner Abgeordnetenhauses für die
Kriminalitätszonen. Details in `ASSETS_LICENSE_MANIFEST.md` und
`docs/ATTRIBUTION.md`.

**Warum Konstanten und kein OSM-Import zur Laufzeit:** ein vollständiges
Straßennetz wären ~26 000 Wege und eine Routing-Datenbank. Hier stehen die
Achsen, die eine Stadt lesbar machen (Ring, Radialen, große Ost-West-Achsen)
plus ein 110-m-Nebennetz aus den echten Blockgrößen.

**Ausnahme: der Untergrund.** Die 13 027 Zugänge sind zu viele zum Abtippen
und zu unregelmäßig für ein Raster — sie stehen deshalb als Datensatz in
`data/transit_stops.json` (992 KB) und werden mit
`tools/build_transit_stops.py` erzeugt. Die Datei bleibt unter dem 1-MB-Limit
aus `test_repo_hygiene`, weil sie nur enthält, was das Spiel liest (Lage, Art,
Tiefe, Linie) — keine Stationsnamen und keine VBB-Kennungen:

```bash
curl -sL https://registry.npmjs.org/vbb-entrances/-/vbb-entrances-0.2.1.tgz \
  | tar xzO package/data.json > /tmp/vbb.json
python3 tools/build_transit_stops.py --json /tmp/vbb.json
```

## Steuerung (Auszug)

| Taste | Wirkung |
|---|---|
| W A S D / Maus | Laufen, umsehen |
| E | Interagieren (Props aufheben, Fahrzeug, Kanister, **Werkbank**) |
| F | Fahrzeug ein-/aussteigen |
| Q | Pinkeln (optional, Postal-2-Mechanik) |
| **F5** | **Spiel speichern** (`user://saves/slot1.json`) |
| **F9** | **Spiel laden** |
| **TAB** | **Auftragsauswahl** (offene Missionen starten, pausiert das Spiel) |
| **ESC** | **Pausenmenü** (Weiterspielen / Speichern / Beenden) |

Tag/Nacht läuft automatisch (96 Minuten pro Spieltag, Berliner Koordinaten).
Wetter wechselt alle 1,5–4 Minuten zwischen klar, Regen, Sturm, Schnee und
Nebel — deterministisch aus `WeatherSystem.seed_value`.

## Aufträge

Acht Aufträge, datengetrieben in `data/missions.json` — neue Missionen sind
JSON-Einträge, kein GDScript. Die Kette beginnt am Alex und verzweigt sich:

| Auftrag | Ziel | braucht |
|---|---|---|
| Willkommen am Alex | `reach` | — |
| Kotti-Propheten | 1 Dismemberment | Alex |
| Taxi-Kriege | 1 Fahrzeug stehlen | Alex |
| U2-Mitfahrer | 3 Stationen fahren | Alex |
| **Turmwache** | **drei Etappen** (s. u.), Ziel am echten Turm (−279, 79) | Kotti |
| Gang-Köpfe | 3 Mitglieder anheuern | Kotti |
| Kontrolle überlebt | 1 Fahndung abschütteln | Taxi |
| Kohle zählt | 2 500 € während des Auftrags | U2 |

**Mehrstufige Ketten.** Eine Mission kann statt eines einzelnen Objectives
eine Liste `stages` haben. Die Etappen laufen streng der Reihe nach:

```json
"stages": [
  {"title": "Zum Turm",      "objective": "reach",          "target_pos": [4, 1, -6], "target_radius": 40},
  {"title": "Wachen räumen", "objective": "kill_count",     "objective_value": 4},
  {"title": "Rauskommen",    "objective": "survive_wanted", "objective_value": 1}
]
```

Die Zähler laufen dabei über die **ganze** Mission weiter (sonst verlöre man
Geld, das man für die letzte Etappe schon verdient hat), aber jede Etappe
merkt sich ihren Startwert — Vorgeschichte erfüllt die nächste Etappe also
nicht vorab. Das HUD zeigt „Wachen räumen (2 / 3) — Ziel: 0 / 4", und der
Etappenstand überlebt F5/F9. Missionen ohne `stages` verhalten sich wie
vorher.

## Echte Renderings (ohne GPU erzeugt)

Die Bilder werden nicht nachgebaut, sondern mit Blender/Cycles-CPU aus den
**echten** gebackenen Dateien gerendert (`tools/render_world.py`,
`tools/render_shots.py` — bpy-Wheel, kein Blender-Binary, kein Display).

> **Diese Bilder liegen nicht im Repository.** Sie sind erzeugte Assets
> (zusammen 8,4 MB) und stehen wie `worlds/chunks/` und `assets/` in
> `.gitignore`. Erzeugen mit:
>
> ```bash
> tools/blender/run_bpy.sh tools/render_shots.py -- --out docs/shots
> tools/blender/run_bpy.sh tools/render_world.py -- --focus 4,4 --radius 2
> tools/blender/run_bpy.sh tools/render_lod2_overview.py -- --out docs/shots/lod2_overview.png
> ```
>
> Erwartete Dateien: `world_aerial.png` (gestreamte Chunks im Sichtfenster),
> `city_shot.png` (Blockrand, Fensterraster, Spree mit Brücke),
> `props_shot.png`, `gibs_shot.png`, `hero_shot.png`, `vehicles_shot.png`,
> `gore_mask.png`. Details: `docs/ASSET_PIPELINE.md`.
>
> `lod2_overview.png` ist der Abnahmebeleg für Roadmap 2.4: Draufsicht auf alle
> 100 gebackenen Chunks, darüber die echten LoD2-Grundrisse als magentafarbene
> Umrisse über den Dächern. `--verify` liefert statt des Bildes die Zahl dazu
> (Abstand Grundriss-Mitte → nächstes gebackenes Gebäude).

## Assets werden erzeugt, nicht ausgeliefert

Das Repository enthält **ausschließlich Quellcode, Shader, Konfiguration,
Generatoren, Metadaten und Dokumentation**. Keine `.glb`, `.png`, `.wav`,
keine Engine-Binaries, keine Wheel-Sammlungen.

| Wird erzeugt | Von | Läuft ohne? |
|---|---|---|
| `worlds/chunks/*.glb` | `tools/build_chunks.py` | **ja** — `chunk_streamer` baut dann prozedural (`_build_procedural`) |
| `assets/**/*.glb` | `tools/blender_export.py` | ja — Platzhalter/Prozedural |
| `assets/textures/*.png` | `tools/blender_bake_textures.py` | ja — Farbfaktor statt Textur (`--no-textures`) |
| `docs/shots/*.png` | `tools/render_shots.py` | — (nur Doku) |
| `toolchains/godot-*.xz`, `toolchains/wheels/*` | `tools/bootstrap_toolchain.sh` | nein — einmalig nötig |

Ein frischer Checkout ist also **sofort lauffähig** (prozedurale Stadt) und
lässt sich mit zwei Befehlen auf die gebackene Fassung heben. Siehe
`SETUP.md`.

```bash
python3 tools/build_texture_manifest.py                     # Pflicht, sonst NULL-UVs
python3 tools/build_chunks.py --out worlds/chunks --range=-87:87,-87:87
./godot --headless --path . --import
```

Der volle Lauf prüft **30 625** Rasterzellen, schreibt **18 817** Kacheln
(170 287 Gebäude, 465 MB) und dauert rund 7 Minuten; der Import danach
noch einmal so lange. Mit `--range=0:9,0:9` sind es 100 Kacheln in
Sekunden — genug für Tests und einen Blick auf den Startsektor.

## Dokumente

| Datei | Inhalt |
|---|---|
| `RUN_AND_OPTIMIZE.md` | Engine-Build, Start, Tests, Performance-Stellschrauben, Messwerte |
| `ASSETS_LICENSE_MANIFEST.md` | Jede Datei mit Quelle und Lizenz; Verbotsliste |
| `CHANGELOG_AUTONOMOUS.md` | Arbeitsprotokoll inkl. Selbstheilungs-Ereignissen |
| `ROADMAP.md` | Geplante Features mit Abnahmekriterien; erledigte Punkte sind als solche markiert. Aktueller Stand: **0a Ganz Berlin 1:1 (fertig)** |
| `docs/ASSET_PIPELINE.md` | Wie Chunks, Props, Gibs entstehen (inkl. bpy-Renderings) |
| `docs/MCP_NOTES.md` | Status der `@satelliteoflove/godot-mcp`-Anbindung |
| `docs/ATTRIBUTION.md` | Attributionsblock für Auslieferung mit OSM/LoD2 |
| `docs/AUDIT_SUITE.md` | Automatisierte Audit-Suite: was geprüft wird, echte Befunde, bewusste Nicht-Befunde |
| `docs/VALIDATION.md` | Geometrie-Validierung der gebauten Welt: AABB, Layout, Physik, Schwellenwerte, CI |
| `docs/TEXTURE_SCALE.md` | Wie gross eine Texturkachel auf Wand und Boden wirklich ist — und die drei Stellen, an denen das falsch war |

## Struktur

```
scenes/main.tscn           dünne Szene, Welt wird in main.gd aufgebaut
scripts/world/             WorldBuilder, ChunkStreamer, ChunkGenerator, LoD2-Import
  berlin_geo.gd            Stadtgrenze, Seen, Wälder, Spree, Höhen, 12 Bezirke
  street_grid.gd           766 Straßenachsen (49 Hauptachsen, echte Koordinaten)
  park_builder.gd          12 Parks: Terrain, Vegetation, Wege, Kriminalität
scripts/physics/           PhysicsProp3D (HL2), GravityCarryComponent
scripts/actors/            PlayerController, HumanoidActor (Ragdoll + Dismemberment)
scripts/combat/            GorePoolManager (50 Decals / 25 Gibs, hart gedeckelt)
scripts/vehicles/          VehicleController (Raycast-Federung), TrafficManager
scripts/ai/                PoliceDirector (Fahndungssterne)
scripts/game/              GameState, AudioDirector (synthetisch), MissionSystem
scripts/ui/hud.gd          HUD + Minimap ohne Asset-Abhängigkeit
shaders/blood_splat.gdshader   Mobile + Compatibility tauglicher Splat
tools/                     build_chunks.py, build_nightlife.py, build_parks.py,
                           blender_export.py, asset_fetch.py, geo_fetch.py,
                           bench_headless.gd, run_tests.sh
tests/                     GUT-Suite (Pflicht-Abnahme + Zusatztests)
worlds/chunks/             gebackene GLB-Kacheln (optional, generiert)
data/                      Straßennetz, Parks, Nachtleben, Missionen (JSON)
```
