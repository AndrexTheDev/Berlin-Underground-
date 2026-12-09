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
