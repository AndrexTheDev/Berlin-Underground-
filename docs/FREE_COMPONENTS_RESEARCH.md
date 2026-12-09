# Freie Komponenten — systematische Recherche (Stand 2026-12-01)

Auftrag: „systematisch und detailliert nach freien Komponenten recherchieren,
die Arbeit sparen, und alles sauber implementieren." Diese Datei hält fest, was
geprüft wurde, was übernommen wurde und — genauso wichtig — **was verworfen
wurde und warum**. Ohne den Verwerfungsgrund wird dieselbe Suche in der nächsten
Runde wiederholt.

## 1. Suchweg und Grenzen

Abfragen liefen über die GitHub-Suche (`api.github.com/search/repositories`,
sortiert nach Sternen) sowie über `codeload.github.com` für Archiv-Downloads.
Aus der Sandbox **nicht** erreichbar (HTTP 000 / TLS-Abbruch, mehrfach geprüft):
`kenney.nl`, `ambientcg.com`, `api.polyhaven.com`, `quaternius.com`, `itch.io`,
`raw.githubusercontent.com`, `release-assets.githubusercontent.com`.

→ Konsequenz: Assets und Addons kommen ausschließlich als **GitHub-Tarball**
oder als **im Repo liegender Quellcode**. Das ist keine Bequemlichkeit, sondern
die einzige funktionierende Leitung.

## 2. Geprüfte Kandidaten

### 2.1 Übernommen

| Komponente | Repo / Quelle | Lizenz | Umfang | Wofür im Spiel |
|---|---|---|---|---|
| **ambientCG-PBR-Sets** (7 × Color/Normal/Roughness) | `petroulacl/fps-buildings-env-kit` (Sammelarchiv, Inhalte von ambientcg.com) | CC0-1.0 | 21 Karten à 512 px, 1,37 MB | Straßen, Pflaster, Klinker-, Putz- und Betonfassaden |
| **Poly-Haven-HDRIs** (2) | dasselbe Archiv (Inhalte von polyhaven.com) | CC0-1.0 | 7,0 + 5,3 MB, 2K | HDRI-Himmel statt prozeduralem Verlauf |
| **`peter-kish/gloot` (v3.0.2)** | GitHub (`peter-kish/gloot`) | MIT | 112 Dateien, 487 KB | Raster-Inventar (`GridConstraint`), Gewichts-Limit (`WeightConstraint`), `ProtoTree`, `CtrlInventoryGrid` |
| **CC0-Möbel & Loot-Props** (34 GLBs) | Kenney 3D Furniture & Quaternius Showcase | CC0-1.0 | 17 + 17 GLBs (808 KB), texturlos | Begehbare Berliner Innenräume und greifbare Loot-Behälter/Items |
| **CC0-Zusatzfahrzeuge** (6 GLBs) | `Arslan12216775/kenney_car-kit` (Kenney Car Kit 3.1) | CC0-1.0 | 6 GLBs (1,26 MB) | Feuerwehr, Sportwagen, Luxus-SUV, Pritschenwagen, Radlader, Rennwagen (`assets/vehicles/models/`) |
| **CC0-Tiere & POI-Props** (12 GLBs) | `trebeljahr/quaternius-showcase` (`animals_pack`, `cyberpunk_pack`, `survival_pack`) | CC0-1.0 | 12 GLBs (1,8 MB) | Animierte Hunde/Füchse (`Husky`, `ShibaInu`, `Fox`) für Parkspaziergänger/Stadtleben, Leuchtschilder & Vorratsdosen |

> **Verworfene Kandidaten der Erweiterungsrunde:** `benjaminpjones/catch-the-animal` (fehlende eigene LICENSE-Datei im Repo → ersetzt durch verifiziertes `trebeljahr/quaternius-showcase`), `thiagoamendola/godot-color-lut-shader` (Godot-3-Filter → ersetzt durch schlanken `mobile`/`gl_compatibility`-sicheren `shaders/style_harmonizer.gdshader`), `BobMervell/Verlet_rope_addon` (als Physik-Referenz analysiert; Verlet-Lasso direkt als performantes Modul `scripts/combat/lasso_system.gd` auf `ImmediateMesh` umgesetzt).

Beides wird **nicht** eingecheckt, sondern über `tools/asset_fetch.py
--targets pbr_berlin` geholt (Thin-Repo-Regel). Lizenznachweis und
Dateiliste: `ASSETS_LICENSE_MANIFEST.md`, Abschnitt 2a3. `addons/gloot/` sowie
die texturlosen CC0-GLBs unter `assets/props/{loot,interior}/` sind unter
ihren dokumentierten Ausnahmen in `.gitignore` und `ASSETS_LICENSE_MANIFEST.md`
integriert.

### 2.2 Geprüft und verworfen

| Kandidat | Sterne | Lizenz | Warum nicht |
|---|---|---|---|
| `nathanhoad/godot_dialogue_manager` | 4022 | MIT | Ein ausgezeichnetes Dialogsystem — aber unser Missionssystem ist **datengetrieben über JSON** und hat keine Dialogbäume. Ein Dialog-Addon ohne Dialogcontent wäre eine weitere Abhängigkeit ohne Wirkung. **Wenn** Dialoge kommen (GTA-5-Vergleich: „Strangers & Freaks"), ist das der erste Kandidat. |
| `alfredbaudisch/GodotDynamicInventorySystem` | 673 | NOASSERTION | Lizenz unklar (API meldet keine SPDX-ID) → nach der strikten CC0/MIT-Regel nicht übernehmbar, solange die LICENSE-Datei nicht eindeutig ist. |
| `TheWalruzz/godot-questify`, `Rubonnek/quest-manager`, `Chevifier/QuestManager` | 256 / 202 / 158 | MIT | Unser `MissionSystem` ist 200 Zeilen, vollständig getestet und an die eigenen Objective-Typen gebunden (`reach`, `kill_count`, `ride_transit`, …). Ein graphbasierter Quest-Editor würde die Daten aus `data/missions.json` in ein fremdes Format zwingen. **Verworfen zugunsten Eigenbau** — die Erweiterung dieser Runde (4 neue Objective-Typen, 4 neue Missionen) kostete weniger als eine Migration. |
| `AdamKormos/SaveMadeEasy` | 219 | MIT | `SaveSystem` existiert, ist getestet und schreibt `GameState` + Missionen. Kein Bedarf. |
| `kS222138/TCA_Weather_System` | 40 | MIT | `WeatherSystem` + `Atmosphere` + `Sky3D` decken Wetter, Nebel, Glow und Tageszeit bereits ab. Ein zweites Wettersystem würde mit `Atmosphere.apply()` um dieselben `Environment`-Felder konkurrieren. |
| `COOKIE-POLICE/godot-material-footsteps` | 65 | MIT | Fußstapfen nach Untergrund existieren bereits in `player_controller._update_footstep_sound()` (Kopfsteinpflaster dumpf, Asphalt hell). Kein Bedarf. |
| `godot-collective/godot-shadcn-ui-kit` | 4 | MIT | Unser HUD ist Code-generiert (`hud.gd`, Control-Nodes, keine Fontdateien) — ein Theme-Kit brächte PNG-Assets und Fonts mit, also genau die Binärlast, die das Thin-Repo vermeidet. |
| `MusaInc/CityEmpire` | 0 | keine | Open-World-Business-Sim, kein ÖPNV/Gang-Code, keine Lizenz. |
| `SteveSmith16384/TinyTrainsToy` | 8 | MIT | Früher geprüft: reines Spiel, kein wiederverwendbares Modul. |
| `DmitriySalnikov/godot_debug_draw_3d` | — | MIT | GDExtension-Binaries liegen nur in GitHub-Releases (nicht erreichbar); eigenes `scripts/debug/debug_overlay.gd` reicht. |

### 2.3 Gesucht und **nicht gefunden**

| Gesucht | Ergebnis |
|---|---|
| Godot-Addon für **ÖPNV/U-Bahn-Fahrgastlogik** | Nichts. Alle Treffer sind fertige Spiele ohne wiederverwendbares Modul. → Eigenbau (`scripts/world/transit_ride.gd`). |
| Godot-Addon für **Gang-/Companion-Rekrutierung** | Nichts. `gang`, `companion follow`, `crew recruit` liefern 0 brauchbare Repos. → Eigenbau (`scripts/game/gang_system.gd`) auf der vorhandenen `HumanoidActor.set_nav_direction()`-Schnittstelle. |
| Godot-**Minimap/Radar**-Modul | Nichts Brauchbares (ein Treffer war ein Tornado-Spiel). Die eigene Minimap in `hud.gd` bleibt. |
| Godot-**Post-Processing/Bloom** | Nichts Notwendiges — Godot bringt Glow/SSAO/SSIL im `Environment` mit, `Atmosphere.apply_glow()` nutzt sie schon. |
| Freie **Stadt-Audio-Streams** | Keine erreichbare CC0-Quelle. `audio_director.gd` synthetisiert weiter zur Laufzeit (Sinus + Rauschen) — lizenzfrei per Konstruktion. |

## 3. Was diese Runde daraus geworden ist

| Auftrag | Umsetzung | Datei |
|---|---|---|
| Grafik verbessern | Echte PBR-Karten (Albedo+Normal+Rauheit) statt prozeduralem Grau; 512-px-Downscale; Rückfall auf prozedural, wenn Assets fehlen | `scripts/world/pbr_textures.gd`, `chunk_generator.gd` |
| Himmel | HDRI (2K, CC0) statt Verlauf; zweiter Himmel als Reserve | `scripts/world/hdri_sky.gd`, `main.gd` |
| ÖPNV benutzbar | Ein-/Aussteigen, Fahrt zum nächsten Halt mit Bremsformel, Wenden am Linienende, Stationszähler für Missionen | `scripts/world/transit_ride.gd`, `transit_network.stations_of_line()` |
| Gang | Bis zu 3 Mitglieder, 700 EUR je Kopf, Folgen über `set_nav_direction`, Mitkämpfen nur bei Fahndung | `scripts/game/gang_system.gd` |
| Missionssystem | 4 neue Objective-Typen (`ride_transit`, `recruit_gang`, `survive_wanted`, `earn_money`), 4 neue Missionen (8 gesamt) | `data/missions.json`, `mission_system.gd` |

## 4. Regel für die nächste Recherche

1. Erst `api.github.com/search/repositories?q=…+language:GDScript&sort=stars`.
2. Lizenz aus der **LICENSE-Datei** prüfen, nicht aus der API (`NOASSERTION`
   heißt „die API hat nichts erkannt", nicht „keine Lizenz").
3. Gegen den vorhandenen Code prüfen, ob die Komponente etwas ersetzt, das
   schon getestet ist. **Ersetzen kostet mehr als ergänzen.**
4. Ergebnis hier eintragen — auch die Verwerfungen.

---

## 5. Recherche- & Komponentenrunde: GTA-5-Fahrzeugschaden, Bruchsicheres/Voronoi-Glas, Ego-Körper & Kamera (2026-12-01)

| Komponente | Repo / Quelle | Lizenz | Status | Ergebnis / Grund |
|---|---|---|---|---|
| **BreakableGlassCustom** (`Stand43/godot_breakable_glass_custom`) | GitHub (`api.github.com/repos/Stand43/godot_breakable_glass_custom`) | **MIT** | **Übernommen** nach `addons/BreakableGlassCustom/` | Echte Voronoi-/Radialring-Scherben (`RigidBody3D` + `ConvexPolygonShape3D`), 14 KB Code-Only; gekapselt durch `DestructibleGlassPane` (Riss-Vorstufe, Scherben-Limit `48`, SceneTree-Schutz, `repair()`). |
| **Kenney Car Kit 3.1 Debris & Räder** (`debris-tire.glb`, `debris-door-window.glb`, `debris-door.glb`, `wheel-dark.glb`) | `Arslan12216775/kenney_car-kit` | **CC0-1.0** | **Übernommen** nach `assets/vehicles/models/` | Alle < 42 KB; genutzt für abgesprengte Gummi-Reifenfetzen, dunkle Stahlfelgen nach Reifenplatzer und Fahrzeug-Trümmer. |
| **GSCameraSmoothing** (`gamespice-platform/camera`) | GitHub (`gamespice-platform/camera`) | **MIT** | **Nur Formel adaptiert** | Das volle Addon erfordert externes `gamespice-platform/core` (`GSConfig` Parse Error) → Addon verworfen; nur die ratenunabhängige Exponential-Glättungsformel (`1 - pow(0.5, delta / half_life)`) mit MIT-Hinweis in `PlayerCameraRig` adaptiert. |
| **dicnunz/vehicle-physics** | GitHub (`dicnunz/vehicle-physics`) | **MIT** | **Verworfen (Binaries) / Referenziert** | `sedan.glb` (`45 MB`) überschreitet Thin-Repo-Limits deutlich; nur Architekturprinzipien für radweise Schadenszustände & Cockpit-Instrumente als Inspiration genutzt. |
| **NafisRayan / Quaternius UAL2** | `NafisRayan/Animate-Rigged-Humanoid-No-Blender` | **CC0-1.0** | **Verworfen (Größe)** | `UAL2_Standard.glb` (`8,09 MB`) sprengt das `1 MB`-Datei-/6 MB-Gesamtbudget von `test_repo_hygiene.gd`; 26 neue Parkour-/Kampf-/Inspektions-/Steuerungs-Posen direkt leichtgewichtig in `NpcActionLibrary` + `NpcActionPosesExtra` (`128` Aktionen gesamt) ergänzt. |

---

## 6. Recherche- & Komponentenrunde: HL2-Grafik, Compatibility-Decals, ÖPNV-Fuhrpark & Blender-Nachbau (2026-12-09)

| Komponente | Repo / Quelle | Lizenz | Status | Ergebnis / Grund |
|---|---|---|---|---|
| **Godot-Compatibility-Decal-Node** (`antzGames/Godot-Compatibility-Decal-Node`) | GitHub (`antzGames/Godot-Compatibility-Decal-Node`) | **MIT** | **Übernommen** nach `addons/decal_compatibility/` | Projizierte 3D-Decals (`DecalCompatibility`, `DecalInstanceCompatibility`) per Depth-Buffer-Rekonstruktion für **beide** Renderer (`gl_compatibility` & `mobile`), ~67 KB gesamt; ersetzt flache `QuadMesh`-Treffermarken ohne Kantenanpassung. |
| **Kenney CC0 3D Packs** (`train`, `retro-urban`, `city-roads`, `city-industrial`, `mini-market`, `food`, `blaster`) | GitHub (`shorepine/kenney`) | **CC0-1.0** | **Übernommen** nach `assets/vehicles/train/` & `assets/props/berlin_city/` | Echte Tram (`train-tram-modern/classic`), U-Bahn (`train-electric-subway-a/b/c`), RE1-Doppelstock (`train-electric-double-a/b/c`), S-Bahn-Mittelwagen (`train-electric-city-c`), Schienen (`track-detailed`), Brückenpfeiler (`bridge-pillar-wide`), Straßensperren, Baustellen-Kegel/Warnleuchten, Gerüste, Ruinenmauern, Müllcontainer, Schornsteine, Späti-/Pfand-Requisiten (~1,5 MB inkl. Colormaps). |
| **Quaternius Showcase** (`cyberpunk_pack`, `house_interior_pack`, `potsdamer_platz_1k.hdr`) | GitHub (`trebeljahr/quaternius-showcase`) | **CC0-1.0** | **Übernommen** (`potsdamer_platz_1k.hdr` via `asset_fetch.py` gitignored) | Dach-AC-Einheiten, Antennen, Rohre, Geländer, Bar-/Club-Möbel (`190 KB`) sowie echte Berliner **Potsdamer-Platz-HDRI** für `HdriSky`. |
| **haowg/GODOT-VFX-LIBRARY** | GitHub (`haowg/GODOT-VFX-LIBRARY`) | **MIT** | **Verworfen (2D-only)** | Alle 30 `effects/*.tscn` und 20 `shaders/*.gdshader` sind `CPUParticles2D` / `shader_type canvas_item` — für unsere 3D-Open-World nicht einsetzbar. |
| **KorinDev/Godot-Post-Process-Plugin** | GitHub (`KorinDev/Godot-Post-Process-Plugin`) | *keine LICENSE* | **Verworfen (Lizenz fehlt)** | Keine `LICENSE`-Datei im Repo (HTTP 404); zudem bereits eigene `mobile`/`gl_compatibility`-sichere Pipeline (`shaders/style_harmonizer.gdshader`). |
| **godot-extended-libraries/godot-realistic-water** | GitHub | **MIT** | **Verworfen (Godot 3.x)** | Legacy-Godot-3.1.1-Shader-Syntax; stattdessen `shaders/hl2_water.gdshader` direkt mit Dual-Normal-Wellen, Fresnel & Uferschaum auf HL2-Niveau aufgewertet. |
| **Eigener Headless-Blender-Generator (`bpy 4.5.9 LTS`)** | `tools/blender/build_hl2_assets.py` | **CC0-1.0** (Eigenbau) | **Erstellt & integriert** | Ersetzt alle verbleibenden detaillierten Primitiv-Meshes (EC-135 Bundespolizei-Heli, BVG-Doppeldecker, Fahrzeug-Cockpits, Toolgun, Nagelband, Litfaßsäule, Stromkasten, BVG-Haltestelle, Spielplatzgeräte, Club-DJ/PA/Zapfanlage, Fernsehturm, Berliner Mauer, Skate-Quarterpipe, 16 NPC-Hand-Props, 5 Wardrobe-Accessoires, Gore-Organe & Cycles-Detail/Decal-Maps). |

