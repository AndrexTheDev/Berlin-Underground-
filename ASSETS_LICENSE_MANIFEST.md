# ASSETS & LICENSE MANIFEST — Berlin Underground

**Stand:** 2026-12-01 · **Repo:** AndrexTheDev/Berlin-Underground-

> Regel dieses Projekts: Was im Repo liegt, muss unter einer Lizenz stehen, die
> Weiterverbreitung erlaubt. Alles, was das nicht erfüllt (Mixamo-Rohdaten,
> Sonniss-GDC-Samples, kommerzielle CC-BY-NC-Assets), kommt **nicht** ins Repo —
> auch nicht als „nur zum Testen". Keine derartigen Daten werden für
> ML-Training verwendet.

---

## 1. Was tatsächlich im Repo liegt

**Seit dem 2026-12-01 enthält das Repo zwei belegte Asset-Kategorien fest
eingecheckt** (Animationen, Texturen — zusammen 5,2 MB), alles andere ist
`.gitignore`d und wird von Generatoren erzeugt (siehe `SETUP.md`).

**Seit dem 2026-12-02 zusätzlich eingecheckt:** echte 3D-Modelle für Figuren,
Fahrzeuge und Waffen (41,5 MB, siehe 2d). Sie ersetzen die prozeduralen
Platzhalter in genau den Bereichen, in denen eine Form sofort erkennbar ist;
Gebäude bleiben prozedural.

Die Entscheidung im Einzelnen:

| Kategorie | Im Git? | Begründung |
|---|---|---|
| Animationen (Quaternius, CC0) | **ja** — 3,9 MB | eigene `LICENSE`-Datei liegt bei, Urheber im README des Archivs benannt |
| Texturen (ambientCG, CC0) | **ja** — 1,4 MB | Herkunft per Pixelvergleich nachgewiesen (siehe 2a3) |
| Skyboxen (Poly Haven, CC0) | nein — 13 MB | bitgleich verfügbar, aber Lizenzkette nur über Sammelarchiv; 2K-HDRIs rechtfertigen 13 MB nicht, wenn der Fallback existiert |
| Weltkacheln (eigene Generierung) | nein — 0,92 GB | volle Welt sprengt die 1-GB-Grenze; Git zählt jede Änderung, ein zweiter Bake wäre nicht mehr committbar |

**Warum nicht „alles":** Eine volle Weltbake sind 174×174 = 30.276 Kacheln à
32 KB = **0,92 GB** bei 1 GB Repo-Limit. Das ist ohne History-Rewrite nicht
rückholbar, und der nächste Kartenfix (siehe Commit `b7d5624`, 11 Gebäude quer
über einer Fahrbahn) würde die Grenze endgültig reißen.

Die folgende Tabelle beschreibt den Bestand: Lizenz und Herkunft gelten
unverändert, nur der Ablageort ist unterschiedlich.

| Kategorie | Datei(en) | Herkunft | Lizenz | Im Repo? |
|---|---|---|---|---|
| Engine | Godot 4.7.2 Editor-Build (headless) | `github.com/godotengine/godot` | MIT | **nein** — `bootstrap_toolchain.sh` |
| Testframework | `addons/gut/**` (Gut 9.7.1) | github.com/bitwes/Gut | MIT | ja (Quellcode) |
| Stadtgeometrie (Chunks) | `worlds/chunks/chunk_*.glb` | **eigene Generierung** (`tools/build_chunks.py`) | CC0 | **nein** — Generator |
| Stadtgeometrie (Runtime) | `scripts/world/chunk_generator.gd` | eigene Generierung | CC0 | ja |
| Prozedurale Props/Charaktere/Fahrzeuge | `scripts/**` | eigene Generierung (BoxMesh/Primitive) | CC0 | ja |
| Strassenbild-Texturen (Ampelmännchen, POLIZEI/TAXI, Asphalt, Kopfsteinpflaster, Putz) | `scripts/world/procedural_textures.gd` | **zur Laufzeit gezeichnet** (Bitmasken + Bitmap-Font, `Image`/`ImageTexture`); keine Bilddatei im Repo | CC0 | ja |
| Innenblock-Nebenstrasse (Pflaster, Geo- und Bodenlogik) | `scripts/world/world_builder.gd`, `scripts/world/chunk_generator.gd` | eigene Autorenschaft (7-m-Steg, `is_inner_street()`); Layout identisch in `tools/build_chunks.py` | CC0 | ja |
| Strassenmoebel (Ampeln, Muelleimer, Poller, Buegel, Graffiti) | `scripts/world/street_furniture.gd` | eigene prozedurale Erzeugung, MultiMesh | CC0 | ja |
| Atmosphaere (Himmel, Nebel, Zonenlicht) | `scripts/world/atmosphere.gd` | eigene Autorenschaft, Werte im Code | CC0 | ja |
| Blut-Shader | `shaders/blood_splat.gdshader` | eigene Autorenschaft | CC0 | ja |
| Sounds | `scripts/game/audio_director.gd` (synthetisiert zur Laufzeit) | eigene Generierung (Sinus + Rauschen, `AudioStreamWAV`) | CC0 | ja |
| UI | `scripts/ui/hud.gd` (Control-Nodes, keine Fontdateien) | eigene Generierung | CC0 | ja |
| Missionsdaten | `data/missions.json` | eigene Autorenschaft | CC0 | ja |
| Icon | `icon.svg` | eigene Autorenschaft | CC0 | ja |
| Props/Gibs/Fahrzeuge/Hero/Skyline | `assets/props/*.glb` u. a. | **eigene Generierung** mit Blender über `tools/blender_export.py` (bpy) | CC0 | **nein** — Generator |
| PBR-Texturen (Albedo + Normal, 512²) | `assets/textures/*.png`, Kopien in `worlds/chunks/` | **eigene prozedurale Bake-Arbeit** mit Blender/Cycles (`tools/blender_bake_textures.py`); keine Fremdtexturen | CC0 | **nein** — Generator |
| Renderings | `docs/shots/*.png` | **eigene Generierung** (`tools/render_shots.py`, `tools/render_world.py`, `tools/gore_mask.py`) | CC0 | **nein** — Generator |
| LoD2-Grundrisse | `data/lod2_buildings.geojson` | Ersatzdatensatz, siehe 2a2 | **DL-DE-Zero-2.0** | ja (Metadaten, 239 KB) |
| ÖPNV-Geometrie | `data/transit_stops.json` | VBB-Zugangsdaten, siehe 2a | offene Daten | ja (Metadaten, 59 KB) |
| Toolchain-Binaries | `toolchains/*` | PyPI / GitHub Releases | diverse | **nein** — `bootstrap_toolchain.sh` |

**Blender/bpy** wird ausschließlich als **Generator** benutzt (Bake der
`assets/**.glb` und Rendern der `docs/shots/*.png`). Es wird kein Blender-Code
und kein Blender-Material ausgeliefert, die GPL wirkt daher nicht auf die
Spieldaten. Die Ausgabe entsteht vollständig aus eigenen Skripten.

Ausgelieferte Spieldaten bleiben CC0. Werkzeuge, die **nicht** ausgeliefert
werden: Blender 4.5 LTS als pip-Modul `bpy==4.5.9` (pypi.org, GPL, nur
Generator für `assets/**.glb` und `docs/shots/*.png`), Godot 4.7.2 (MIT),
Gut 9.7.1 (MIT).

**Fazit:** Der aktuelle Stand enthält **keine Fremd-Assets** (Meshes, Texturen,
Sounds). Fremd sind nur zwei **offene Datensätze**, beide weiterverbreitbar:
`data/transit_stops.json` (VBB-Zugangsdaten, Abschnitt 2a) und
`data/lod2_buildings.geojson` (LoD2, **DL-DE-Zero-2.0**, Abschnitt 2a2 — ohne
jede Attributionspflicht). Damit ist das Repo zu 100 % weiterverbreitbar, auch
öffentlich und unter MIT.

---

## 2d. 3D-Modelle (2026-12-02)

Drei Quellen, alle **CC0-1.0**, alle mit Lizenzdatei im selben Ordner.

### Figuren — Scitizia: people (55 Charaktere)

| Feld | Wert |
|---|---|
| Dateien | `assets/characters/scitizia/*.glb` (55) + `*.png` (55 Texturen) |
| Groesse | 17 MB GLB + 6,6 MB PNG |
| Lizenz | **CC0-1.0** — `LICENSE-CC0.txt` (voller Lizenztext) |
| Quelle | `github.com/kayquer/scitizia-pessoas-64` |
| Katalog | `catalog.json` (Figuren, Dreiecke, Groessen, Clips) |
| Inhalt | 19-Knochen-Skelett, 10 Clips, 1.058–1.806 Dreiecke je Figur, metrisch, Y hoch, +Z vorn, Ursprung zwischen den Fuessen |
| Clips | `parado`, `andar`, `correr`, `empurrar`, `comemorar`, `acenar`, `pular`, `sentar`, `torcer`, `apontar` |

**Die PNG-Dateien sind Pflicht, keine Redundanz.** Die Textur steckt zwar
auch im GLB (als eingebettete `bufferView`), aber Godot verlinkt beim Import
die separate Datei `<figur>_<figur>.png`. Fehlt sie, laesst sich die GLB nicht
mehr laden (`Failed loading resource`) — im Test reproduziert. Der Name muss
exakt `<modellname>_<texturname>.png` lauten.

### Fahrzeuge — Kenney Car Kit 3.1

| Feld | Wert |
|---|---|
| Dateien | `assets/vehicles/models/*.glb` (11) |
| Groesse | 2,4 MB |
| Lizenz | **CC0-1.0** — `LICENSE-CC0.txt` (Kenney, „Car Kit (3.1)") |
| Quelle | `github.com/Arslan12216775/kenney_car-kit` (Spiegel des offiziellen Kits) |
| Inhalt | sedan, van, taxi, suv, hatchback-sports, police, ambulance, delivery, truck, garbage-truck, wheel-default |
| Masstab | Kit-intern 1.50 m breit; **Faktor 1.2333** auf 1.85 m normiert (siehe `vehicle_controller.gd`) |
| Besonderheit | benannte Radknoten (`wheel-front-left` …) und Lackierung in der Modelltextur — Polizei und Taxi sind bereits beschriftet |

### Waffen — Kenney Weapon Pack

| Feld | Wert |
|---|---|
| Dateien | `assets/weapons/*.glb` (37) |
| Groesse | 2,0 MB |
| Lizenz | **CC0-1.0** — `LICENSE-CC0.txt` (Kenney) |
| Quelle | `github.com/shorepine/kenney` → `3d/weapon` |
| Genutzt | pistol, shotgun, uzi (= Spiel-ID `smg`), machinegun (= `rifle`), sniper, knife_sharp, rocketlauncher |
| Rest | 30 weitere Varianten (Schalldaempfer, Gold, Munition) liegen bereit, aber ungenutzt |

### Weitere CC0-Props, Fahrzeuge und Gore-Modelle (2026-12-07)

Alle folgenden Ordner enthalten eigene `LICENSE-CC0.txt`-Nachweise im selben
Verzeichnis und bleiben je Datei deutlich unter 1 MB (zusammen ~1,3 MB):

| Ordner | Inhalt | Quelle / Pack | Lizenz |
|---|---|---|---|
| `assets/gore/` | `Skull.glb`, `Bones.glb`, `Bones2.glb` | Quaternius „Modular Dungeon Pack" (Spiegel `trebeljahr/quaternius-showcase`) | **CC0-1.0** |
| `assets/props/loot/` | `backpack`, `duffel_bag`, `pouch`, `stash_chest`, `cardboard_box_*`, `bandages`, `first_aid_hard`, `battery_*`, `phone`, `radio`, `laptop`, `can_closed`, `water_bottle`, `propane_tank`, `key` | Quaternius „Survival Pack" / „RPG Items Pack" (`trebeljahr/quaternius-showcase`) & Kenney „Furniture Kit" (`shorepine/kenney`, alle ohne externe Texturen) | **CC0-1.0** |
| `assets/props/interior/` | `desk`, `chair_desk`, `bookcase_*`, `fridge`, `counter_bar`, `sofa`, `table`, `bed_single`, `bedDouble`, `tv_*`, `speaker`, `stool_bar`, `drawer_table`, `rug_rect`, `potted_plant`, `coat_rack`, `computerScreen`, `computerKeyboard`, `lampRoundFloor`, `kitchenBar`, `books`, `chairModernCushion` | Kenney „Furniture Kit" (`shorepine/kenney`, 3d/furniture, ohne externe Texturen) | **CC0-1.0** |
| `assets/props/street/` | `TrafficLight`, `Streetlight_Single`, `Streetlight_Double`, `Sign_*` | Quaternius „Modular Streets Pack" | **CC0-1.0** |
| `assets/props/survival/` | `Axe`, `FirstAidKit`, `GasCan`, `Torch`, `Trashcan` | Quaternius „Survival Pack" | **CC0-1.0** |
| `assets/props/quaternius/` | `Barrel`, `Chair_1`, `Crate`, `Fence` | Quaternius „Ultimate Fantasy RTS" | **CC0-1.0** |
| `assets/props/city/` | `banco_praca`, `bicicleta`, `bicicletario`, `lixeira` | kayquer „Low Poly City Kit" (`kayquer/kit-cidade-lowpoly`) | **CC0-1.0** |
| `assets/props/kaykit/` | `bento.gltf` + Textur/Bin | Kay Lousberg „KayKit: City Builder Bits 1.0" | **CC0-1.0** |
| `assets/vehicles/racing/` | `vehicle-motorcycle`, `vehicle-truck-green`, `vehicle-truck-red`, `colormap.png` | Kenney „Starter-Kit-Racing" | **CC0-1.0** |
| `assets/vehicles/skate/` | `skateboard.glb` + Textur | Kenney „Mini Skate 1.2" | **CC0-1.0** |
| `assets/vehicles/train/` | `train-electric-city-a.glb`, `train-electric-city-b.glb`, `Textures/colormap.png` | Kenney „Train Kit" (`Calinou/kenney-train-kit`) | **CC0-1.0** |
| `assets/vehicles/models/` (Erweiterung) | `firetruck.glb`, `sedan-sports.glb`, `suv-luxury.glb`, `delivery-flat.glb`, `tractor-shovel.glb`, `race.glb` | Kenney „Car Kit (3.1)" (`Arslan12216775/kenney_car-kit`) | **CC0-1.0** |
| `assets/characters/animals/` | `Husky.glb`, `ShibaInu.glb`, `Fox.glb`, `Deer.glb`, `Stag.glb`, `Rat.glb`, `Bee.glb`, `Wasp.glb` | Quaternius „Ultimate Animated Animal Pack", „Easy Enemy Pack", „Platformer Game Kit" (`trebeljahr/quaternius-showcase`) | **CC0-1.0** |
| `assets/characters/animals/` (OpenGameArt) | `Cat.glb` (HR78, `animated-animales-low-poly`), `Bird.glb` (Teh_Bucket, `raven-0`), `Boar.glb` (`low-poly-3d-pig`), `Squirrel.glb` (Julius, `flying-squirrel`), `Butterfly.glb` (Zuxal, `butterfly-animated`) | OpenGameArt CC0 über `oosawak/cc0-monsters` (alle einzeln mit `LICENSE-CC0.txt` dokumentiert) | **CC0-1.0** |
| `assets/props/vegetation/` | `CommonTree_1..3`, `BirchTree_1..2`, `PineTree_1..3`, `Willow_1..2`, `Bush_1..2`, `BushBerries_1`, `Flowers`, `Grass`, `Grass_Short`, `Plant_1..2`, `Lilypad`, `TreeStump`, `WoodLog`, `Rock_Moss_1`, `Wheat_1`, `Corn_3`, `Mushroom_1..2` (26 GLBs, 1,7 MB) | Quaternius „Ultimate Nature Pack" & „Ultimate Crops Pack" (`trebeljahr/quaternius-showcase`) | **CC0-1.0** |
| `assets/props/brandenburg/` | `1Story_GableRoof_Mat`, `2Story_GableRoof_Mat`, `1Story_Mat`, `BarnHouse_1`, `VillageInn`, `Hay`, `Cart`, `Well` (8 GLBs, 1,6 MB) | Quaternius „Ultimate Textured Buildings (Pack 3)" & „Medieval Village Pack" (`trebeljahr/quaternius-showcase`) | **CC0-1.0** |
| `assets/props/poi/` | `Sign_1..4.glb`, `Sign_Small_1..2.glb`, `Lootbox.glb` | Quaternius „Cyberpunk Game Kit" (`trebeljahr/quaternius-showcase`) | **CC0-1.0** |
| `assets/props/survival/` (Erweiterung) | `Can_Red.glb`, `WaterBottle_1.glb` | Quaternius „Survival Pack" (`trebeljahr/quaternius-showcase`) | **CC0-1.0** |
| `assets/audio/ui/` | `{click,close,confirmation,drop,error,open}_001.wav` | Kenney „Interface Sounds" (`Calinou/kenney-interface-sounds`) | **CC0-1.0** |

### Was bewusst NICHT genommen wurde

| Quelle | Grund |
|---|---|
| Quaternius-Modelle | Lizenz verbietet Weiterverteilung als Asset-Paket |
| `beep2bleep/FreeAssetsByKenneyNLandQuaternius` | 360 MB, **keine** Lizenzdatei |
| `Touhid-HZ/shooter-asset-library` | 268 MB, Lizenz `NOASSERTION` |
| Mixamo | keine Weiterverteilung erlaubt (Projektregel seit Runde G) |


## 2. Vorgesehene CC0-Quellen für die nächste Asset-Stufe

Diese Quellen sind geprüft und dürfen ergänzt werden. Sie sind **noch nicht**
eingecheckt, weil im Build-Sandbox kein Zugriff auf die jeweiligen CDNs besteht
(Allowlist: github.com, api.github.com, pypi.org, registry.npmjs.org). Die
Download-Skripte sind vorbereitet (`tools/asset_fetch.py`, siehe Abschnitt 5).

| Quelle | Inhalt | Lizenz | URL |
|---|---|---|---|
| ambientCG | PBR-Texturen: Asphalt, Altbau-Putz, Klinker, Beton, Kopfsteinpflaster | CC0 1.0 | https://ambientcg.com/ — **nicht mehr benoetigt**: die fuenf Fassaden-/Bodenmaterialien werden jetzt selbst gebacken (`tools/blender_bake_textures.py`); ambientCG bleibt Option fuer spaetere Detailstufen |
| Poly Haven | HDRIs (Berlin-Dämmerung), zusätzliche PBR-Sets | CC0 1.0 | https://polyhaven.com/ |
| Kenney | Props, Fahrzeuge, UI-Pakete („Car Kit", „City Kit") | CC0 1.0 | https://kenney.nl/assets |
| Quaternius | Charaktere + Universal Animation Library | CC0 1.0 | https://quaternius.com/ |
| The Base Mesh | Basismeshes (humanoid) | CC0 1.0 | https://thebasemesh.com/ |
| Freesound | Aufprall-/Umgebungs-Samples, **streng auf CC0 gefiltert** | CC0 1.0 | https://freesound.org/search/?f=license:%22Creative+Commons+0%22 |
| Berlin Open Data | LoD2-Gebäudemodell (CityGML), Startsektor Mitte | Datenlizenz Deutschland – Zero 2.0 | https://daten.berlin.de/datensaetze/3d-geometrien-von-gebaeuden-lod2 |
| OpenStreetMap | Straßen, Bahntrassen, Spree, Parks (via Blosm) | ODbL 1.0 (Attribution!) | https://www.openstreetmap.org/copyright |
| Blosm (Blender-Addon) | OSM-/GeoJSON-Import | GPL-3.0 (Addon), Daten ODbL | https://github.com/vvoovv/blosm |

### Figurenanimation (Katalog: `data/animations.json`)

Nichts davon liegt im Repo — die Clip-IDs stehen in der JSON, die Dateien holt
`tools/asset_fetch.py --targets animations --out assets` nach `assets/`
(gitignored). Geprueft am 2026-12-01:

| Quelle | Lizenz | Namensnennung | Anmerkung |
|---|---|---|---|
| **Quaternius UAL1 (im Einsatz)** | CC0-1.0 | nein | Archiv `github.com/J-Ponzo/gltf-universal-animation-library` (CC0-Wiederveroeffentlichung der itch.io-Fassung vom 2025-06-10). Dateien: `AnimationLibrary_Godot_Standard.gltf` (2 459 987 B, sha256 `6e65377d81558333c409…`) + `.bin` (1 587 224 B, `0ff075c7ad6855c5c2c3…`) + `LICENSE` (7 048 B). **46 Clips**, 53-Bone-Rigify-Rig (`DEF-*`). Direkt erreichbar ueber `codeload.github.com`; `raw.githubusercontent.com` ist in der Sandbox gesperrt, `quaternius.com` und `quaternius.itch.io` antworten nicht (TLS-Abbruch). |
| Quaternius UAL2 (Standard) | CC0-1.0 | nein | zweites Paket, **nicht** beschafft (Quelle nicht erreichbar). 21 Katalog-Clips haengen daran; `tools/animations_import_check.py` meldet sie als „optionales Paket fehlt" (Exit 0), nicht als Namensfehler. |
| Mesh2Motion | CC0-1.0 (Clips), MIT (App) | nein | Rigging-Werkzeug, keine gebundene Datei |
| CMU Mocap | frei, auch kommerziell | nein | kein Weiterverkauf des Datensatzes; BVH, Retargeting noetig |
| 100STYLE | CC BY 4.0 | **ja** | 100 Laufstile, nur nach Attribution nutzbar |

**Gesperrt** (in `tools/asset_fetch.py::BLOCKED_HOSTS` und per Test
durchgesetzt, `tests/test_animation_licences.gd`):

| Quelle | Grund |
|---|---|
| LAFAN1 | CC BY-NC-ND 4.0 — keine kommerzielle Nutzung, **keine Ableitungen** (Retargeting ist eine) |
| Mixamo | Rohdateien duerfen nicht in oeffentlichen Repos weitergegeben werden |

### Attributionspflichten
* **ODbL (OSM-Daten):** Bei Auslieferung mit OSM-Daten muss im Spiel ein
  Attributionstext sichtbar sein: „© OpenStreetMap contributors, ODbL 1.0".
  Der HUD-About-Screen ist dafür vorbereitet (`docs/ATTRIBUTION.md`).
* **DL-DE-Zero-2.0 (LoD2):** Keine Namensnennung nötig, Quellenangabe ist
  freiwillig — wird in `CHANGELOG_AUTONOMOUS.md` dennoch dokumentiert.
* **CC0:** Keine Pflicht. Wir dokumentieren trotzdem jede Datei hier.

---

---

## 2a. ÖPNV-Geometrie (VBB-Zugangsdaten) — **im Repo verwendet**

`data/transit_stops.json` (59,3 KB) ist aus offenen Daten erzeugt und wird mit
ausgeliefert. Es ist der einzige **fremde Datensatz**, der aktuell im Spiel
steckt.

| Feld | Wert |
|---|---|
| Datei | `data/transit_stops.json` |
| Erzeugt von | `tools/build_transit_stops.py` (eigener Code, MIT wie das Projekt) |
| Rohquelle | `derhuerst/vbb-entrances` (npm `vbb-entrances@0.2.1`, `package/data.json`) |
| Ursprung der Daten | Datenportal Berlin / VBB, Stand 2020 |
| Lizenz der **Daten** | **CC BY 3.0** (`data.md` im Quellrepo) |
| Lizenz des **Codes** dort | ISC |
| Umfang im Spiel | 329 von 21 247 Rohpunkten innerhalb des 1500×1500-m-Weltfensters |
| Inhalt | nur Lage (`x`, `z`), Art (`access`/`stairs`/`escalator`/`lift`/`platform`/`structure`), Linie, Name, Ebene |

**Attributionspflicht (CC BY 3.0):** Namensnennung + Lizenzhinweis sind Pflicht,
Share-Alike ist es **nicht** (BY, nicht BY-SA). Der Hinweis steht deshalb im
About-Screen (`docs/ATTRIBUTION.md`) und hier:

> Zugangsdaten des Berliner ÖPNV: „VBB-Zugangsdaten", bereitgestellt über
> daten.berlin.de / VBB, lizenziert unter CC BY 3.0
> (https://creativecommons.org/licenses/by/3.0/de/). Verändert: auf das
> Weltfenster gefiltert, Koordinaten auf den Spielanker Alexanderplatz
> verschoben, `latitude`/`longitude` vertauscht korrigiert.

Nicht aus den Daten (im Code als Annahme markiert): Bahnsteigachsen,
Tunnelverläufe, Treppen-/Schachtgeometrie. Diese sind prozedural und damit
eigener Inhalt.

**Was bewusst NICHT übernommen wurde:** `derhuerst/vbb-station-photos`
(CC BY-SA 4.0 — Share-Alike waere ein Lizenzrisiko fuer das Gesamtprojekt).

---

## 2a2. LoD2-Gebäudegrundrisse Berlin — **im Repo verwendet**

`data/lod2_buildings.geojson` (239 KB) enthält **364 echte
Gebäudegrundrisse** mit Höhe (Median 261 m² / 19,3 m, max. 17 059 m² /
63,0 m). Das ist nach der VBB-Geometrie der zweite fremde Datensatz im Spiel.

| Feld | Wert |
|---|---|
| Datei | `data/lod2_buildings.geojson` |
| Features | 364 (reine LoD2-Grundrisse, Artefakte gefiltert) |
| Lizenz | **Datenlizenz Deutschland Zero 2.0** (DL-DE-Zero-2.0) |
| Attributionspflicht | **keine** — Zero verlangt nichts, Namensnennung freiwillig |
| Kennzeichnung | `license: "DL-DE-Zero-2.0"` **pro Feature**, nicht nur im Dateikopf |
| Quelle | `kylemichaelreaves/berlin-architecture-geometry`, `out/map-buildings.geojson` |
| Koordinaten | EPSG:25833, auf den Weltanker verschoben |
| Werkzeug | `tools/lod2_reproject.py` (`--selftest`, `--anchor-bake`) |

**Warum überhaupt ein Ersatzdatensatz:** der amtliche Weg
(`gdi.berlin.de/data/a_lod2/atom/`, 1×1-km-Kacheln, ~550 000 Gebäude,
Refresh Juni 2026) ist in der Sandbox nicht erreichbar. Der Auszug hier ist
**kein Vollbestand** — nach dem Artefaktfilter rund 23 Gebäude/km² gegen
~2 000 in Berlin-Mitte. Deshalb ergänzt er die prozedurale Bebauung, statt sie
zu ersetzen.

**Qualitätsbefund (wichtig für die Bewertung der Quelle):** von den 2 355
LoD2-Features in `out/map-buildings.geojson` sind **1 991 Extraktions-
artefakte** — Fragmente von je ~2,4 m², verstreut über 3 × 3 km, deren
`footprint_m2`-Eigenschaft bis 3 311 m² behauptet. Bei 174 Features passt die
Geometrie nicht zu den Eigenschaften (Faktor > 2). Verworfen mit
`--min-area 10` (in Berlin gibt es keine 2,4-m²-Gebäude; Garagen liegen bei
15–20 m²). Übrig: 364 Grundrisse, davon 348 in der Spielwelt, 16 fallen auf
Fluss-/Platzflächen des älteren Weltlayouts.

**Was bewusst NICHT übernommen wurde:** derselbe Datensatz enthält 166
`hero-*`-Features aus OpenStreetMap (`building:part`-Solids für acht
Wahrzeichen). Die stehen unter **ODbL** (Share-Alike) und sind **verworfen** —
übernommen wurden ausschließlich die LoD2-Features. Das Repository selbst
(`kylemichaelreaves/berlin-architecture-geometry`) trägt **keine eigene
Lizenz**; maßgeblich ist die Lizenz der enthaltenen Geodaten, und das ist für
den LoD2-Teil DL-DE-Zero-2.0.

**Sandbox-Beschaffung:** `raw.githubusercontent.com` und `gdi.berlin.de` sind
gesperrt. Dateien > 1 MB liefern über `api.github.com/.../contents/` keinen
Inhalt (`encoding: none`) — der Umweg war `git/blobs/<sha>` (base64).

---

## 2a3. PBR-Texturen und HDRI-Himmel — **über `asset_fetch.py` bezogen**

**Stand 2026-12-01.** Diese Runde brachte erstmals echte Bild-Assets ins Spiel:
7 ambientCG-PBR-Sets (Albedo + NormalGL + Roughness) und 2 Poly-Haven-HDRIs.
Sie liegen unter `assets/textures/` und `assets/skyboxes/` — **nicht** im Git
(`.gitignore` → `/assets/**`), sondern werden reproduzierbar geholt:

```bash
build/toolchain/py/venv/bin/pip install Pillow     # einmalig
build/toolchain/py/venv/bin/python tools/asset_fetch.py --targets pbr_berlin
```

### Woher und unter welcher Lizenz

Beides sind **CC0-1.0**-Werke. Bezogen werden sie über ein Sammelarchiv auf
GitHub, weil `ambientcg.com`, `polyhaven.com` und `kenney.nl` aus der Sandbox
nicht erreichbar sind (TLS-Abbruch, HTTP 000).

| Frage | Antwort |
|---|---|
| Archiv | `https://codeload.github.com/petroulacl/fps-buildings-env-kit/tar.gz/HEAD` (318 MB) |
| Eigene Lizenzdatei des Sammelrepos? | **Nein** — die GitHub-API meldet keine SPDX-ID |
| Ist die Lizenz trotzdem belegt? | **Ja, zweifach:** (1) `README.md` des Repos führt eine Quellen-Tabelle, die ambientCG und Poly Haven ausdrücklich als **CC0** nennt; (2) die mitgelieferten Kenney-Pakete enthalten ihre `License.txt` („Creative Commons Zero, CC0", geprüft im Archiv). |
| Was wird übernommen? | **Nur** Dateien, deren Ursprung im Archivpfad ablesbar ist: `ground-textures/ambientcg/<Set>_2K-JPG/*` und `skyboxes/polyhaven-hdri/*`. Alles andere (FBX-Modelle, Previews, Militär-Pakete) bleibt ungenutzt. |
| Bearbeitung | 2K → **512 px** JPEG (Qualität 88), HDRIs unverändert. Verkleinern ist bei CC0 ausdrücklich erlaubt (keine Attribution nötig, keine Share-Alike). |

### Nachweis 2026-12-01 (vor dem ersten Einchecken erbracht)

Weil die Assets jetzt **im Repo liegen** statt nur lokal erzeugt zu werden,
wurde die Herkunft nicht mehr behauptet, sondern gemessen — gegen das
Originalarchiv, in einer Sandbox mit Netzzugang:

| Prüfung | Ergebnis |
|---|---|
| HDRIs bitgleich? | **ja** — `urban_street_01_2k.hdr` und `kloppenheim_02_puresky_2k.hdr` haben identische SHA256 mit dem Archiv |
| Texturen aus den 2048-px-Originalen abgeleitet? | **ja** — mittlerer Kanalabstand je Set: asphalt 3,0 · bricks 2,4 · concrete 2,7 · grass 7,0 · ground 7,2 · metal 2,7 · road 2,3 (von 255) |
| Animationen aus Quaternius? | **ja** — `LICENSE` im Archiv ist CC0 1.0, README nennt Quaternius als Urheber und den itch.io-Stand 2025-06-10 |

Der Kanalabstand von 7/255 bei `grass004` und `ground037` ist erwartbar: diese
beiden haben feines Hochfrequenz-Detail, das beim Downsampling auf 512 px stärker
gemittelt wird. Alles unter 12/255 gilt als eindeutig abgeleitet.

### Was konkret übernommen wurde

| Datei | Herkunft | Lizenz | Größe |
|---|---|---|---|
| `assets/textures/{asphalt021,bricks066,concrete012,grass004,ground037,metal063,road001}_{color,normalgl,roughness}.jpg` (21 Dateien) | ambientCG über o. g. Archiv | CC0-1.0 | 1,37 MB zusammen |
| `assets/skyboxes/urban_street_01_2k.hdr` | Poly Haven (via Archiv) | CC0-1.0 | 7,0 MB |
| `assets/skyboxes/kloppenheim_02_puresky_2k.hdr` | Poly Haven (via Archiv) | CC0-1.0 | 5,3 MB |

### Wo sie im Spiel landen

| Set | Verwendung | Datei |
|---|---|---|
| `asphalt021` | Straßenbelag der Chunks (Albedo + Normal + Rauheit) | `scripts/world/chunk_generator.gd` → `_ground_material()` |
| `bricks066` | Kopfsteinpflaster der Innenblock-Nebenstraßen **und** Klinkerfassaden | ebd. → `_side_street_material()`, `_facade_material()` |
| `concrete012` | Putz-/Plattenbau-Fassaden | ebd. → `_facade_material()` |
| `urban_street_01` | HDRI-Himmel (Stadtkante am Horizont) | `scripts/main.gd` → `HdriSky.apply_to()` |
| `kloppenheim_02` | Reserve-Himmel (freier Himmel, für Wetterwechsel) | `HdriSky.ALT_HDRI` |

**Rückfall ohne Assets:** `PbrTextures.apply()` gibt `false` zurück, wenn die
Datei fehlt, und `HdriSky.build()` gibt `null` zurück. Beide Aufrufer fallen
dann auf die prozeduralen Texturen bzw. den prozeduralen Himmel zurück — das
Spiel startet in einem frischen Klon **ohne** diese Dateien fehlerfrei, es sieht
nur flacher aus. `tests/test_pbr_textures.gd` prüft beide Wege.

---

## 2a4. Berliner Nachtleben — reine Geodaten, **keine Assets**

Die 17 Nachtleben-Orte (`data/nightlife.json`) enthalten **keine** uebernommenen
Dateien: nur Adressen, Koordinaten, Oeffnungstage und Beschreibungen. Gebaeude
und Innenraeume werden vollstaendig prozedural gebaut
(`scripts/world/nightlife_builder.gd`, `interior_space.gd`) — es gibt kein
importiertes Mesh, keine Textur und keine Audiodatei aus diesem Abschnitt.

### Woher die Angaben stammen

Recherchiert am 2026-12-01 aus frei zugaenglichen Quellen (Websuche zu den
Partymeilen und Clubverzeichnissen); uebernommen wurden ausschliesslich
Tatsachenangaben — keine Texte, keine Bilder, kein Kartenmaterial.

| Ort | Adresse | Beleg |
|---|---|---|
| Berghain / Panorama Bar | Am Wriezener Bahnhof, 10243 Berlin | Clubverzeichnis + eigene Website |
| Tresor | Köpenicker Str. 70, 10179 Berlin | eigene Website |
| KitKatClub | Köpenicker Str. 76, 10179 Berlin | Clubverzeichnis |
| Kater | Pflügerstr. 31, 12047 Berlin | Clubverzeichnis |
| Sisyphos | Hauptstr. 15, 10317 Berlin | Clubverzeichnis |
| Wilde Renate | Alt-Stralau 70, 10245 Berlin | Clubverzeichnis |
| ://about blank | Markgrafendamm 10, 10245 Berlin | Clubverzeichnis |
| Watergate | Falckensteinstr. 49, 10997 Berlin | Presse (Schliessung 31.12.2024) |
| Ritter Butzke | Ritterstr. 24, 10969 Berlin | eigene Website |
| Club der Visionäre | Am Flutgraben 1, 12435 Berlin | Clubverzeichnis |

Partymeilen (Simon-Dach-Strasse, Boxhagener Platz, RAW-Gelaende,
Oranienstrasse, Weserstrasse, Warschauer Strasse, Kottbusser Tor): Strassenzuege
und Kiezgrenzen aus oeffentlichen Karten bzw. Presseberichten, nur als
Koordinaten uebernommen.

### Warum das hier steht, obwohl keine Datei betroffen ist

Weil die Regel „keine Assets ohne nachweisbare Herkunft" auch fuer Daten gilt.
Wer die Adressen bezweifelt, soll nachpruefen koennen, woher sie kommen — und
`tools/build_nightlife.py` ist die einzige Stelle, an der sie stehen.

Der Massstab **1:6** ist eine eigene Entscheidung, keine Angabe aus einer Quelle:
die echten Abstaende sprengen die 1,5-km-Welt. Sie ist in den Daten (`scale`) und
im Konverter dokumentiert, damit niemand die Koordinaten fuer echte Meter haelt.

---

## 2b. Eingebundene Drittanbieter-Addons (Stand 2026-12-02)

Alle vier sind **MIT** und wurden gegen die GitHub-API und die LICENSE-Datei
geprüft (die API meldet bei drei von ihnen `NOASSERTION`, die LICENSE-Datei
sagt eindeutig MIT).

| Addon | Repo | Lizenz | Umfang | Wofür |
|---|---|---|---|---|
| **Sky3D** 2.2-dev | TokisanGames/Sky3D | MIT (`LICENSE.txt`) | 6,4 MB | Tag/Nacht-Zyklus: Sonne, Mond, Sterne, Nebel. Läuft laut README auf Forward+, **Mobile und Compatibility** |
| **GodotImposter** | zhangjt93/godot-imposter | MIT | 353 KB | Editor-Plugin: ferne Gebäude als Oktaeder-Impostors |
| **Static Mesh Merger** 1.0.4 | EverettM12/Static-Mesh-Merger | MIT | 28 KB | Editor-Plugin: statische Meshes backen, Kollision bleibt erhalten |
| **GLoot** 3.0.2 | peter-kish/gloot | MIT (`addons/gloot/LICENSE`) | 487 KB | Grid-, Gewichts-, Stack- & Slot-Inventarsystem (`Inventory`, `GridConstraint`, `WeightConstraint`, `CtrlInventoryGrid`) |
| *(nicht eingebunden)* | DmitriySalnikov/godot_debug_draw_3d | MIT | — | Debug-Linien zur Laufzeit. **Verworfen:** die Binärdateien stecken nicht im Repo (GDExtension lädt sie aus GitHub-Releases); unser eigenes `scripts/debug/debug_overlay.gd` reicht |

### Anpassungen an Sky3D (dokumentiert, damit Updates nachvollziehbar bleiben)
Siehe `addons/sky_3d/BERLIN_ANPASSUNGEN.md`. Kurz: die beiden
Milchstraßen-Texturen sind entfernt (4,7 MB), und die 6,1-MB-`MoonMap.png` ist
durch eine **prozedurale Mondtextur im Shader** ersetzt (`SkyMaterial.gdshader`,
`procedural_moon()`), sonst unverändert.

### Drittinhalte INNERHALB der Addons — Attributionspflichten
* **`MoonMap.png`** (Sky3D): Copyright (c) 2019 GPoSM, **MIT** — **entfernt**
  (6,1 MB, war die letzte Datei über dem 1-MB-Limit). Der Mond entsteht jetzt
  prozedural im Shader: fünf Mare-Regionen plus Kraterkorn, am Modell
  ausgemessen (Maria-Anteil 18,7 % der Fläche, echter Wert ~17 %; Naht zwischen
  u=0 und u=1 bei 0,0016). Keine Bilddatei, keine Attribution nötig. Der
  Lizenztext bleibt als Nachweis liegen. Wer das Kartenbild zurückwill: Datei
  zurücklegen und `moon_use_texture` im Shader auf `true` setzen.
* **`Milkyway.jpg` / `StarField.jpg`** (Sky3D): ESO/S. Brunier, **CC BY 4.0** —
  **entfernt**. Der Lizenztext bleibt als Nachweis liegen. Wird die Datei
  wieder eingesetzt, ist folgender Hinweis Pflicht (steht auch in
  `docs/ATTRIBUTION.md`):
  > The Milky Way panorama by ESO/S. Brunier, licensed under CC BY 4.0 and used
  > in original and modified forms. https://www.eso.org/public/images/eso0932a/

**Nicht eingebunden, obwohl empfohlen worden:** jede Lizenz mit
Copyleft-/NC-Anteil. Konkret geprüft und abgelehnt:
`idoraz1/ValTrainer` (**GPL-3.0**), `gdquest-demos/godot-4-3d-third-person-controller`
(Assets **CC BY-NC-SA 4.0**), `Ashutos1997/SummerNights-Godot` (**keine Lizenz**),
`thedivergentai/Game-Dev-Agentic-Skills` (**LGPL-3.0**).

---

## 3. Code-Lizenzen (Fremdcode, nachimplementiert oder eingebettet)

| Projekt | Lizenz | Verwendung | Status |
|---|---|---|---|
| Godot Engine 4.7.2 | MIT | Engine | unverändert, headless aus Quellen gebaut |
| Gut 9.7.1 (bitwes/Gut) | MIT | Testframework | `addons/gut` unverändert eingecheckt |
| DAShoe1/Godot-Easy-Vehicle-Physics | MIT | Idee/Parameter des Raycast-Fahrwerks | **nachimplementiert** in `scripts/vehicles/vehicle_controller.gd` (kein Code kopiert, nur Konzept + Federn/Dämpfer-Kalibrierung) |
| Seerban/godot-vehicle | MIT | Dual-Mode-Verkehrsmuster (kinematisch ↔ Physik) | nachimplementiert in `scripts/vehicles/traffic_manager.gd` |
| Alenvei/Dismemberment_Tutorial_Godot4.2 | MIT | Dismemberment-Ansatz (Bone-Scale + Stumpf + Gib) | nachimplementiert in `scripts/actors/humanoid_actor.gd` |
| Jolt Physics | MIT | Physik-Backend (in Godot integriert) | `3d/physics_engine="Jolt Physics"` |
| gdtoolkit (Scony/godot-gdscript-toolkit) | MIT | Linting/Formatting im CI | nur Entwicklungswerkzeug, nicht ausgeliefert |
| @satelliteoflove/godot-mcp | MIT | MCP-Brücke zum Editor (optional) | nicht eingebunden, siehe `docs/MCP_NOTES.md` |

---

## 4. Harte Verbote (dokumentiert, damit sie nicht versehentlich passieren)

1. **Mixamo-Rohdateien** dürfen nicht in dieses Repository (public/MIT).
   Ein etwaiger lokaler Test-Import bleibt ausschließlich in `~/.cache/` oder
   `build/` (gitignored) und wird nie committet, nie weitergegeben, nie für
   ML-Training verwendet.
2. **Sonniss GDC-Soundpakete** sind ausgeschlossen — nicht committen, nicht
   trainieren, nicht weitergeben.
3. **figurophobia/gore** ist **keine** Gore-Bibliothek, sondern das Godot
   RE Toolkit (Reverse Engineering). Wird nicht verwendet.
4. Keine Assets ohne eindeutige Lizenz. Unbekannte Lizenz = nicht verwenden.

---

## 5. Reproduzierbare Beschaffung

```bash
# 1) Prozedurale Assets (funktionieren ohne Netz, 100 % CC0)
python3 tools/build_chunks.py --out worlds/chunks --chunks 10
blender -b -P tools/blender_export.py -- --mode all --out assets

# 2) CC0-Assets von den oben gelisteten Quellen (benötigt Internetzugang)
python3 tools/asset_fetch.py --targets kenney,quaternius,ambientcg --out assets/external
# -> schreibt assets/external/MANIFEST.generated.md mit SHA256 + Lizenz pro Datei

# 3) Berlin LoD2 (CityGML) / OSM-Fallback
python3 tools/geo_fetch.py --source lod2 --bbox 13.4000,52.5150,13.4250,52.5300
python3 tools/geo_fetch.py --source osm  --bbox 13.4000,52.5150,13.4250,52.5300
```

Jeder Fetch-Lauf **muss** anschließend in Abschnitt 1 dieser Datei eingetragen
werden (Datei, Quelle, Lizenz, SHA256). Das ist Teil der Definition of Done.

## 5b. Toolchain — **nicht** im Repo, per Skript reproduzierbar

Diese Dateien lagen zeitweise im Repo und wurden wieder entfernt: 105 MB
Binaries sind kein Quellcode. `tools/bootstrap_toolchain.sh` holt sie in
**~30 s** und verifiziert Prüfsummen — ein frischer Checkout braucht also keine
Netz-Hosts außer PyPI/GitHub, aber auch keinen 105-MB-Klon.

| Datei | Inhalt | Größe | SHA256 |
|---|---|---|---|
| Godot 4.7.2-stable headless | Engine | 57 MB | `b94b4e05…2ce944d0` |
| `bpy-4.5.9-…whl` | Blender als Python-Modul | 373 MB | `0bca32fe…b6b6a` |
| 19 Python-Wheels | scons 4.11.1, gdtoolkit 4.5.0, numpy 1.26.4, pyproj 3.7.2, fiona 1.10.1 (+ lark, radon, mando, docopt-ng, colorama, PyYAML, regex, six, setuptools, certifi, attrs, click, click-plugins, cligj) | 50 MB | `pip freeze` |

Lizenzen: Godot **MIT**, scons **MIT**, gdtoolkit **MIT**, lark **MIT**,
radon **MIT**, mando **MIT**, docopt-ng **MIT**, colorama **BSD-3**,
PyYAML **MIT**, regex **Apache-2.0**, six **MIT**, setuptools **MIT**,
numpy **BSD-3**, pyproj **MIT**, fiona **BSD-3**, attrs **MIT**,
click **BSD-3**, click-plugins **BSD-3**, cligj **BSD-3**, certifi **MPL-2.0**
(reine CA-Liste, keine Code-Copyleft-Wirkung). bpy **GPL-2.0-or-later**, nur
als Werkzeug benutzt und nicht ausgeliefert.
Alle permissiv (außer bpy, siehe unten) — keine Copyleft-Pflicht für die
ausgelieferten Spieldaten.

**Warum fiona:** das Wheel bringt **GDAL 3.9.2** gebündelt mit (GML- und
GeoJSON-Treiber verifiziert). `pip install gdal`/`pygdal` scheitert hier an
fehlendem `gdal-config` — fiona ist damit die einzige Möglichkeit, GML/GPKG
ohne System-GDAL zu lesen. Verifiziert: `convert_pbf_with_fiona()` liest die
2 355 LoD2-Rohfeatures.

**pyproj** braucht nur `tools/lod2_reproject.py` (LoD2-Umprojektion nach
EPSG:25833); es fehlte nach einem kalten Bootstrap, weil es zuvor manuell
nachinstalliert worden war.

### bpy 4.5.9 — nicht im Repo, aber in Sekunden reproduzierbar

373 MB Wheel (347 MB als xz) sind zu groß für ein sinnvolles Git-Repo. Gemessen
lädt PyPI es hier in **2,8 s** — ein Cache bringt also praktisch nichts, und
`$HOME/.cache` fällt ohnehin aus dem Snapshot. Deshalb:

```bash
tools/bootstrap_toolchain.sh     # holt bpy selbst, prüft die Prüfsumme
```

Der Ablauf im Skript: Wheel nach `/tmp/bpy-wheels` ziehen → **SHA256 prüfen**
(bei Abweichung wird der Download verworfen und der Lauf bricht ab) →
mit `--no-index --no-deps` installieren → numpy aus den Repo-Wheels →
**Cache löschen** (sonst 373 MB pro Lauf). Ein kalter Bootstrap dauert damit
**20,4 s** (gemessen).

Kein Cache ist ein Fehlerfall: `--check` markiert den Wheel-Cache als
„optional", PyPI ist der Normalfall.

```
sha256  0bca32fe0658388f5ef669631220d7147fc2544bb0103a0042603519552b6b6a
        bpy-4.5.9-cp311-cp311-manylinux_2_28_x86_64.whl
```

**Verifiziert nach kaltem Bootstrap:** `import bpy` → `BPY_OK 4.5.9 LTS`,
`foreach_get` mit numpy 1.26.4 liefert korrekte Werte, glTF-Export (1 732 B
Testwürfel) und Cycles-CPU-Render (59 317 B PNG) laufen. EEVEE ist **nicht**
verfügbar (kein EGL in der Sandbox) — `tools/render_shots.py` nutzt ohnehin
`CYCLES`.

bpy ist **GPL-2.0-or-later** (Blender). Es wird nur als Werkzeug zum Backen und
Rendern benutzt, **nicht** mit dem Spiel ausgeliefert — es entsteht keine
abgeleitete Werk-Kombination, die das Spiel unter GPL stellen müsste. Das ist
in Abschnitt 2b bereits so festgehalten.

---

## 6. UI-Komponenten in `addons/` (2026-12-08)

| Komponente | Pfad | Quelle | Lizenz |
|---|---|---|---|
| `iRadialMenu` (`RadialMenu2D`, `RadialMenuItem`, `RadialMenuSettings`) | `addons/iRadialMenu/` | `iRadEntertainment/iRadialMenu` | **MIT** |
| `Kenney Icon Font` (`kenney-icon-font.ttf`, 46 KB + `KenneyIcons`) | `addons/kenney_icons/` | `nicodinh/kenney-icon-font` | **CC0-1.0** |

---

## 7. Sandbox- & Spielplatz-Modelle in `assets/props/sandbox/`

| Komponente | Pfad | Quelle | Lizenz |
|---|---|---|---|
| 12 Sandbox- & Spielplatz-GLBs (`Bouncer.glb`, `Cannon.glb`, `Cannonball.glb`, `SpikyBall.glb`, `Bomb.glb`, `Lever.glb`, `BearTrap_Open.glb`, `BearTrap_Closed.glb`, `MovingPlatform_Long.glb`, `Ladder_medium.glb`, `YellowBox.glb`, `PropaneTank.glb`) | `assets/props/sandbox/` (334 KB) | `trebeljahr/quaternius-showcase` (Quaternius Platformer & Survival Packs) | **CC0-1.0** (`assets/props/sandbox/LICENSE-CC0.txt`) |

Alle 12 GLBs liegen optional im lokalen Asset-Pfad; ohne Asset-Ordner fallen `PlaygroundBuilder` und `GmodSandboxTool` vollstaendig auf eigene prozedurale Mesh-Geometrie zurueck.

---

## 8. Zerbrechliches Glas & Fahrzeug-Schadens-Assets (2026-12-01)

| Komponente | Pfad | Quelle | Lizenz |
|---|---|---|---|
| `BreakableGlassCustom` (`breakable_glass_custom.gd`, `plugin.gd`, `plugin.cfg`, `icon.svg`) | `addons/BreakableGlassCustom/` (14 KB, Code + Icon) | `Stand43/godot_breakable_glass_custom` | **MIT** (`addons/BreakableGlassCustom/LICENSE`) |
| Kenney Car Kit 3.1 Debris & Stahlfelgen (`debris-tire.glb`, `debris-door-window.glb`, `debris-door.glb`, `wheel-dark.glb`) | `assets/vehicles/models/` (< 42 KB je Datei) | `Arslan12216775/kenney_car-kit` | **CC0-1.0** (`assets/vehicles/models/LICENSE-CC0.txt`) |
| Ratenunabhaengige Exponential-Kameraglaettung (`damp` / `damp_vec3` / `damp_angle`) | `scripts/actors/player_camera_rig.gd` | `gamespice-platform/camera` (`gs_camera_smoothing.gd`) | **MIT** |

---

## 9. HL2-Grafikpipeline, Decal-Addon & Berliner/Hand-Detail-GLBs (2026-12-09)

| Komponente | Pfad | Quelle | Lizenz |
|---|---|---|---|
| `Godot-Compatibility-Decal-Node` (`DecalCompatibility`, `DecalInstanceCompatibility`, `decal.gdshader`, `decal_instance.gdshader`) | `addons/decal_compatibility/` (63 KB, 14 Dateien) | `antzGames/Godot-Compatibility-Decal-Node` | **MIT** (`addons/decal_compatibility/LICENSE`) |
| Berliner Stadt-/Interieur-Erweiterung (7 Pack-Unterordner mit isolierten Texturen: `blaster`, `city_industrial`, `city_roads`, `food`, `mini_market`, `retro_urban`, `quaternius_detail`) | `assets/props/berlin_city/` (~700 KB Quelldaten) | `shorepine/kenney` (Kenney CC0 Kits) & `trebeljahr/quaternius-showcase` (Quaternius Urban/Interior) | **CC0-1.0** (`LICENSE-CC0*` je Unterordner) |
| Kenney Train Kit Erweiterung (`+11` GLBs inkl. `train-tram-{classic,modern}`, `train-electric-{double,subway}-{a..c}`, `train-electric-city-c`, `railroad-straight`, `track-detailed`) | `assets/vehicles/train/` (+`Textures/colormap.png`) | `shorepine/kenney` | **CC0-1.0** (`assets/vehicles/train/LICENSE-CC0.txt`) |
| Poly Haven Berlin Potsdamer Platz 360°-HDRI (`potsdamer_platz_1k.hdr`, gitignored, reproduzierbar via `tools/asset_fetch.py --targets potsdamer_hdri`) | `assets/skyboxes/potsdamer_platz_1k.hdr` | Poly Haven über `trebeljahr/quaternius-showcase` | **CC0-1.0** |
| Blender-Fahrzeug- & Cockpit-GLBs (`police_helicopter.glb`, `bvg_doubledecker.glb`, 6 Cockpit-GLBs: `steering_wheel`, `moto_handlebar`, `car_seat`, `gear_shifter`, `rear_mirror`, `dash_cluster`) | `assets/vehicles/models/`, `assets/vehicles/cockpit/` (180 KB) | Eigenbau via `tools/blender/build_hl2_assets.py` (`bpy 4.5.9`) | **CC0-1.0** (`LICENSE-CC0.txt`) |
| Blender-Berliner-Stadt- & Wahrzeichen-GLBs (17 GLBs: `spike_strip`, `toolgun`, `litfass_pillar`, `utility_cabinet`, `bvg_stop_pole`, `bollard_berlin`, `swing_frame`, `slide_chute`, `carousel_wheel`, `seesaw_beam`, `dj_booth`, `pa_speaker`, `beer_tap`, `skate_ramp`, `berlin_wall`, `fernsehturm_hi`, `treehouse_cabin`) | `assets/props/berlin_details/` (648 KB) | Eigenbau via `tools/blender/build_hl2_assets.py` (`bpy 4.5.9`) | **CC0-1.0** (`LICENSE-CC0.txt`) |
| Blender-Hand-Props & Bekleidung (21 GLBs: 16 Hand-Requisiten + `cap`, `beanie`, `sunglasses`, `ski_mask`, `tactical_vest`) | `assets/props/hand/` (396 KB) | Eigenbau via `tools/blender/build_hl2_assets.py` (`bpy 4.5.9`) | **CC0-1.0** (`LICENSE-CC0.txt`) |
| Blender-Gore-Organe (`organ_heart.glb`, `organ_ribs.glb`, `limb_stump_cap.glb`) | `assets/gore/` (+50 KB) | Eigenbau via `tools/blender/build_hl2_assets.py` (`bpy 4.5.9`) | **CC0-1.0** |
| HL2-Mikro-Detail- & Einschuss-/Blut-Decal-PNGs (`detail_micro_albedo.png`, `detail_micro_normal.png`, `decal_bullet_hole.png`, `decal_blood_splat.png`) | `assets/textures/` (`animations + textures` = 4,68 MB < 5,72 MB Budget) | Eigenbau via `tools/blender/build_hl2_assets.py` | **CC0-1.0** |

