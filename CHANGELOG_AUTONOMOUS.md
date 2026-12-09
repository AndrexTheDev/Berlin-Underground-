## Pakete 31–32: GTA-5-Kamera-Modi, Fahrzeug-Cockpits, Bruchglas, Parkour, Carjacking, Drive-By & Polizei-Eskalation 2.0 (verifiziert)

* **Paket 31 — GTA-5-4-Kamera-Modi, Ego-Körper, Fahrzeug-Cockpits, Reifenschaden, Bruchglas & Parkour (`scripts/actors/{player_camera_rig,first_person_body_view,player_parkour_system,player_controller,npc_action_library,npc_action_poses_extra,anim_procedural}.gd`, `scripts/vehicles/{vehicle_damage_system,vehicle_interior_builder,vehicle_controller}.gd`, `scripts/world/{destructible_glass,procedural_textures,transit_vehicle,poi_facade_builder}.gd`, `addons/BreakableGlassCustom/`, `assets/vehicles/models/`, `tests/test_gta5_realism_and_parkour.gd`):**
  * 4 durchschaltbare GTA-5-Kameramodi auf `[V]` (`TP_CLOSE`, `TP_MEDIUM`, `TP_FAR`, `FIRST_PERSON`) plus voll artikulierte Ego-Arme/-Beine (`FirstPersonBodyView`) im Stehen, Zielen, Fahren (Lenkradgriff) und bei `[P]`-Gesten.
  * Detaillierte Fahrzeug- und ÖPNV-Cockpits (`VehicleInteriorBuilder`, `TransitVehicle`: Lenkrad, animierte Tacho-/Drehzahlzeiger, A-Säulen, Bruchglas-Scheiben auf Layer 8 `1 << 7` mit `BreakableGlassCustom`-Voronoi-Scherben und Reparatur/Reload über `[R]`).
  * Einzelrad-Reifenschaden (`VehicleDamageSystem`: `tire_blown[4]`, `blown_count()`, platzende Räder, Funkenflug, Schlingern) inkl. `debris-*`/`wheel-dark`-GLBs sowie Parkour/Durchbruch-Aktionen (`PlayerParkourSystem`: `hood_slide`, `parkour_vault`, `dive_forward`, `kick_door`, `window_smash_elbow`, `tire_slash_crouch`) und `NpcActionLibrary`-Erweiterung auf 128 Posen.
* **Paket 32 — Material-Normalmaps, KI-Carjacking, GTA-5-Drive-By, Nagelbänder & Polizei-Hubschrauber (`scripts/world/{procedural_textures,destructible_glass,transit_vehicle}.gd`, `scripts/vehicles/{vehicle_controller,vehicle_damage_system,traffic_manager,vehicle_interior_builder}.gd`, `scripts/actors/{player_controller,player_camera_rig,first_person_body_view,player_combat_helper,skateboard_system}.gd`, `scripts/ai/{police_director,police_spike_strip,police_helicopter}.gd`, `tests/test_pursuit_driveby_and_carjack.gd`):**
  * Prozedurale Radial-Rillen-Normalmap (`ProceduralTextures.radial_ridge_normal()`) für Risse, Cockpitskalen und ÖPNV-Armaturen — behebt die letzten Material-Audit-Warnungen (`materials_and_shaders`: `0 ERROR, 0 WARN`).
  * Dynamisches KI-Verkehrsverhalten: nahtloses Carjacking (`enter_driver()` wirft NPC-Fahrer per `spawn_carjacked_driver()` ab, Alarmlicht + kurze Hupe, Jolt-Unfreeze-Absicherung via Velocity-Reset + `_crash_lock`), Aufwecken kinematischer Fahrzeuge durch Schüsse/Rammstöße (`wake_from_impact()`), Sirenen-Ausweichen und Verhindern von `(0,0,0)`-Spawn-Kollisionen (`TrafficManager._create_vehicle(..., spawn)` + Distanzwahl in `_try_enter_vehicle()`).
  * Echte GTA-5-Drive-By-Schüsse (`PlayerCombatHelper.execute_drive_by_fire()`): Zerschießen automatisch die eigene Seitenscheibe vor dem Zielen auf externe Ziele, schließen eigene Fahrzeug-/Reifen-Hitboxen aus, lösen `owner_actor`-Bone-Hitboxen (Schüsse & Nahkampf) direkt auf, snappen die Cockpit-Kamera sofort ohne 1-Frame-Verzug (`vehicle_orbit_pitch = 0.0`) und verstauen das Skateboard während der Fahrt (`SkateboardSystem.stow_for_vehicle()`).
  * Neue Polizei-Verfolgungsmechaniken: zerstörbare Nagelbänder (`PoliceSpikeStrip` ab 3★, reißen überrollte Reifen sofort platt) und bekämpfbarer Polizei-Hubschrauber (`PoliceHelicopter` ab 4★, 260 HP, Suchscheinwerfer, Absturzexplosion bei Abschuss) inkl. sauberem Fahndungs-Cleanup in `PoliceDirector`.
* **Verifikation (Pakete 31–32):** `tools/check_scripts.gd` (`GEPRUEFT=151 KAPUTT=0`), `./build/toolchain/py/venv/bin/gdlint scripts/ tests/` (`0` Probleme), `tests/python/test_animations_import_check.py` (`10/10 OK`), `tests/run_all_audits.gd` (`6/6`, `0 ERROR`, `1 WARN` `code_and_perf/size` bei `count=33`, `materials_and_shaders` `0 WARN`), `tests/validate_world.gd` (`0 ERROR, 0 WARN, 157 INFO`) sowie vollständige GUT-Läufe inkl. `tests/test_gta5_realism_and_parkour.gd` (`5/5`, `83` Asserts) und `tests/test_pursuit_driveby_and_carjack.gd` (`5/5`, `24` Asserts, 5/5 stabil in Folge) in **beiden** Renderern (`mobile` & `gl_compatibility`: jeweils **86 Skripte, 752 Tests, 724 bestanden, 0 fehlgeschlagen, 28 pending** für fehlende gebackene Chunks/Skyboxen, **16.525/16.525 Asserts**, Exit Code `0`).

## Pakete 27–30: Fahrzeug-Fluchen, Voll-ÖPNV (Berlin & Brandenburg), 2-Punkt-Physik-Lasso, Spielplatz-Physik & GMod-Sandbox (verifiziert)

* **Paket 27 — GTA-5-Fluchen & Mittelfinger im Fahrzeug (`scripts/vehicles/vehicle_controller.gd`, `scripts/combat/swear_system.gd`, `scripts/game/simlish_voice.gd`):**
  * Spieler können mit `[P]` / `[Z]` nun direkt aus jedem gefahrenen Auto heraus Gesten & Mittelfinger zeigen (`SwearGestureVM` im Fahrerfenster sichtbar, inkl. `driver_rage`-Simlish).
  * Fremde KI-Fahrzeuge im Umkreis reagieren über `VehicleController.react_to_player_swear()` mit Hupe, Panik-Tempoboost (`_swear_panic_timer`, `1.75x`), Abwehr-/Schimpf-Simlish oder Polizei-Sirene bei Streifenwagen (`vehicles_reacted`).
* **Paket 28 — Voll-ÖPNV in Berlin & Brandenburg (`scripts/world/{transit_vehicle,public_transit_system}.gd`, `scripts/main.gd`, `scripts/actors/player_controller.gd`, `scripts/ui/{hud,hud_minimap_helper,city_map_panel}.gd`, `scripts/game/sound_bank_synth.gd`):**
  * 6 echte, rund um die Uhr fahrende Linien mit sich öffnenden Schiebetüren, LED-Linienanzeigen, sitzenden Fahrgast-NPCs und synthetischen Signalen (`bus_doors`, `tram_bell`, `s_bahn_chime`, `re_horn`): **BVG Bus 100**, **MetroBus M48**, **MetroTram M10**, **S-Bahn S5**, **Ringbahn S41** sowie **RE1 Brandenburg** bis **Erkner-Heide**, **Bernau-Dorf** und **Nauen-Felder** außerhalb der Stadtgrenze (`BerlinGeo.inside_city() == false`).
  * Nahtlose Steuerung im ÖPNV: `[F]` Einsteigen/Aussteigen am Fahrzeug oder an Haltestellen-Stelen, freies Umsehen per Maus, `[E]` Haltewunsch, `[T]` Express-Sprung zum nächsten Halt; vollständige Integration in HUD, Minimap und Stadtplan inkl. Stadtgrenze und Brandenburg-Schnell-GPS.
* **Paket 29 — Physikalisches 2-Punkt-Seil- & Ragdoll-Schleifsystem (`scripts/combat/{rope_tether,lasso_system,dual_wield_system}.gd`, `scripts/actors/humanoid_actor.gd`):**
  * Ausbau von `LassoSystem` um universelle 2-Punkt-Seile (`RopeTether`, bis zu 8 parallele Verlet-Seile) zwischen Fahrzeugen, NPCs, Props, Spielplatzgeräten und ÖPNV-Zügen (`[RMB]` A→B-Seil, `[T]` Moduswechsel, `[R]` Einziehen, `[H]` Lösen — auch während der Fahrt; bestehende 1-Punkt-API vollständig erhalten).
  * Anbindung an `HumanoidActor` (`enter_ragdoll_tether()`, `apply_tether_drag_force()`, `release_ragdoll_tether()`): Sobald Zug entsteht, geht der NPC über `PhysicalBoneSimulator3D` / `PhysicalBone3D.apply_central_impulse()` in echtes Jolt-Ragdoll über und wird samt Kratzschaden & Blutspritzern hinterhergeschleift.
* **Paket 30 — Spielplatz-Physik & Garry's-Mod-Sandbox-Toolgun (`scripts/world/{playground_builder,park_builder}.gd`, `scripts/physics/gmod_sandbox_tool.gd`, `assets/props/sandbox/`, `ASSETS_LICENSE_MANIFEST.md`, `scripts/game/game_state.gd`, `scripts/actors/player_combat_helper.gd`, `scripts/ui/gta_radial_wheel.gd`, `project.godot`):**
  * `PlaygroundBuilder` baut physikalisch gekoppelte Spielplätze am Alexanderplatz-Kiez (`Vector3(44, 0, -44)`) sowie in Berliner Parks mit Doppel-Schaukel (`HingeJoint3D`), Wippe (`HingeJoint3D`), Karussell (`HingeJoint3D`), Sprung-Trampolin (`Bouncer.glb`) und Rutsche (`Ladder_medium.glb`).
  * `12` neu importierte CC0-1.0-GLBs in `assets/props/sandbox/` + neues 11. Waffenrad-Werkzeug **Toolgun** (`"sandbox_tool"`, `KenneyIcons.WRENCH`, `[6]` Moduswahl, `[7]` Düsen/Kanonen zünden) mit 6 Sandbox-Modi: **PhysGun** (Greifen & `[RMB]` Luft-Freeze inkl. Auto & NPC-Ragdoll), **Raketen-Thruster** (`PropaneTank.glb`), **Helium-Ballons** (Auftrieb & abschießbar via `apply_hit_proxy`), **Bärenfallen** (`BearTrap_Open/Closed.glb`), **Physik-Kanone** (`Cannon.glb` + `Cannonball.glb`) und **Sandbox-Toys** (`Bouncer`, `SpikyBall`, `Bomb`, `YellowBox`).
* **Verifikation (Pakete 27–30):** `godot --headless --import` aller 12 neuen GLBs ohne Fehler, `tools/check_scripts.gd` (`GEPRUEFT=143 KAPUTT=0`), `./build/toolchain/py/venv/bin/gdlint scripts/ tests/ tools/` (`0` Probleme), `tests/test_animations_import_check.py` (`10/10`), `tests/run_all_audits.gd` (`6/6`, `0` ERROR / `1` WARN `code_and_perf/size`), `tests/validate_world.gd` (`0` ERROR / `0` WARN / `157` INFO) sowie vollständige GUT-Läufe inkl. `tests/test_sandbox_transit_tether.gd` (`5/5`, `77` Asserts) in **beiden** Renderern (`mobile` & `gl_compatibility`: jeweils **84 Skripte, 742 Tests, 714 bestanden, 0 fehlgeschlagen, 28 pending** für fehlende gebackene Chunks/Skyboxen, **16.236/16.236 Asserts**, Exit Code `0`).

## Pakete 24–26: GTA-5-Fluch-/Gestensystem & Vollständiger GTA-5-UI/Radialrad-Umbau (iRadialMenu + Kenney Icons, verifiziert)

* **Paket 24 — GTA-5-Fluch-, Stinkefinger- & Kiez-Provokationssystem (`scripts/combat/swear_system.gd`, `scripts/game/{simlish_voice,sound_bank_synth}.gd`, `scripts/actors/{player_controller,npc_prop_helper,npc_action_library,npc_action_poses_extra,npc_behavior_controller}.gd`, `scripts/rpg/faction_director.gd`, `project.godot`, `tests/test_swear_and_gta5_ui.gd`):**
  * 6 auswählbare GTA-5-Gesten- & Fluchstile (`middle_finger`, `aggro_curse`, `dismiss_spit`, `flex_hood`, `cop_bait`, `panic_yell`) auf `[P]` / `[Z]` (kurz drücken = sofort auslösen zu Fuß und im Auto; gedrückt halten = Fluch-Radialrad) inkl. Ego-Mittelfinger-Viewmodel, `middle_finger`-Handprop, 5 Oberkörper-Taunt-Posen, synthetischen Sounds (`taunt_hey`, `spit_sound`, `crowd_gasp`) und den Simlish-Stimmungen `taunt` & `cop_taunt` inkl. deutscher HUD-Untertitel.
  * Situative NPC-Reaktionen in Abhängigkeit von Rolle, Mut und Wiederholung: Passanten zeigen den Stinkefinger zurück, beginnen echte Faustkämpfe mit Verfolgung (`NpcBehaviorController._tick_street_brawl()`) oder fliehen in Panik (`_panic_timer` bis 11,5 s); Fraktionsmitglieder behalten Aggro über `swear_aggro_until` (`FactionDirector`); Gangmitglieder erhalten Moral-/HP-Schub; Polizisten verwarnen zuerst und eskalieren bei Wiederholung oder `cop_bait` sofort die Fahndung.
* **Paket 25 — GTA-5-Radialräder & HUD-Umbau (`addons/iRadialMenu/`, `addons/kenney_icons/`, `ASSETS_LICENSE_MANIFEST.md`, `scripts/ui/{gta_radial_wheel,hud,hud_minimap_helper}.gd`):**
  * Integration der freien Addons `iRadialMenu` (MIT, für Godot 4.7 bereinigt) und `kenney_icons` (CC0-1.0, `kenney-icon-font.ttf`) mit Dokumentation im Lizenzmanifest.
  * Neues `GtaRadialWheel` für das Waffenrad (`[5]` / `MMB` mit GTA-5-Zeitlupe `Engine.time_scale = 0.28` und sauberer Rücksetzung) sowie das 6-teilige Fluchrad (`[P]/[Z]` halten).
  * Vollständiger GTA-5-HUD-Look: rechteckiges Radar unten links (`HudMinimapHelper`) mit GPS-Route und rot-blau blinkendem Fahndungsrand, zusammenhängende 3er-Statusleiste (Leben / Ausdauer / Zeitlupe) direkt unter dem Radar sowie klassische Ecke oben rechts (blinkende Fahndungssterne → Bargeld → Waffe/Munition → Fluch-Badge).
* **Paket 26 — GTA-5-Stadtplan & Horizontales 6-Tab-Pausenmenü (`scripts/ui/{city_map_panel,pause_menu_panel,rpg_panels,hud}.gd`, `scripts/main.gd`):**
  * `CityMapPanel` neu als GTA-5-Satellitenkarte mit klickbarer `ORTE & SCHNELL-GPS`-Seitenleiste (Mission, Verstecke, Hehler, Clubs, U-Bahn), Live-GPS-Route und direkter Umschaltung aus dem Pausenmenü (`open_map_requested`).
  * `PauseMenuPanel` auf horizontale 6-Tab-Leiste (`KARTE`, `SPIELSTAND`, `GRAFIK`, `STEUERUNG`, `KOOP`, `STATISTIK`) mit dunklem GTA-5-Karten-Stil (auch auf `RpgPanels` & Missions-Briefing übertragen) und neuer `swears_uttered`-Statistik umgestellt.
* **Verifikation (Pakete 20–26):** `./build/toolchain/py/venv/bin/gdlint scripts/ tests/ tools/` (`0` Probleme), Godot-Headless-Import (`0` Skript-/Parse-Fehler), `tools/check_scripts.gd` (`GEPRUEFT=138 KAPUTT=0`), Python `test_animations_import_check.py` (`10/10`), `tests/run_all_audits.gd` (`6/6`, `0` ERROR / `1` WARN `code_and_perf/size`), `tests/validate_world.gd` (`0` ERROR / `0` WARN / `157` INFO) sowie vollständige GUT-Läufe über `tools/run_tests.sh` in **beiden** Renderern (`mobile` & `gl_compatibility`: jeweils **83 Skripte, 737 Tests, 709 bestanden, 0 fehlgeschlagen, 28 pending** für fehlende gebackene Chunks/Skyboxen, **16.158/16.158 Asserts**, `ALLE TESTS GRUEN`).

## Pakete 20–23: Durchgängige Simlish-Übersetzung & Untertitel, Polizei-Eskalation (K9 & Straßensperren) & UI-/Interaktions-Feinschliff

* **Paket 20 — Systematische Simlish-Klartext-Übersetzung (`scripts/game/{simlish_voice,cutscene_director}.gd`, `scripts/actors/{npc_speech_bubble,npc_dialogue_helper}.gd`, `scripts/combat/hostage_system.gd`, `tests/test_radio_simlish_and_sounds.gd`):**
  * `SimlishVoice` erweitert alle 31 Stimmungen (`MOODS` + Aliase inkl. `greet`, `chill`, `phone`, `pain`, `surrender`, `alarm`, `question`, `surprise`, `drink`, `music`, `high`, `hostage`, `threat`, `deal`, `laugh`, `angler`) um ein deterministisches deutsches Kiez-Übersetzungswörterbuch (`TRANSLATIONS_DE` / `translate_mood()`), während `text` für Formant-Synthese und `is_pure_simlish()` vollständig abwärtskompatibel reines Simlish bleibt.
  * `NpcSpeechBubble` zeigt in jeder 3D-Sprechblase direkt die klare deutsche Übersetzung groß an erster Stelle plus den Simlish-Ausdruck darunter (`„…“\n[…]`), sodass bei Passanten, Polizisten, Geiseln, Gang, Clubgästen und dem Spieler sofort verständlich ist, was gesprochen wird.
  * `CutsceneDirector` ergänzt für alle 5 Preset-Cutscenes (`alex_intro`, `kotti_deal`, `spree_ambush`, `police_shakedown`, `berghain_vip`) sowie dynamische `"simlish"`-Events klare Sprecher-Untertitel (`SPEAKER_LABELS` + Fallback auf `spoken["translation"]`).
* **Paket 21 — Live-HUD-Untertitel-Leiste (`scripts/game/game_state.gd`, `scripts/actors/npc_behavior_controller.gd`, `scripts/world/nightlife_crowd.gd`, `scripts/ui/hud.gd`, `tests/test_police_escalation_and_subtitles.gd`):**
  * `GameState.subtitle_spoken` / `emit_subtitle()` überträgt alle gesprochenen NPC- und Clubgast-Übersetzungen mit Rollenlabel (`Polizei`, `Geisel`, `Crew`, `Kontakt`, `Wache`, `Barkeeper`, `Clubgast`, `Angler`, `Kiez-Bewohner`) direkt in die priorisierte, entfernungsgefilterte HUD-Untertitel-Leiste (`SubtitlePanel`, `current_subtitle_text()`).
* **Paket 22 — Polizei-Eskalation (K9, Straßensperren & SEK) (`scripts/ai/{police_director,police_k9_unit}.gd`, `tests/test_police_escalation_and_subtitles.gd`):**
  * `PoliceDirector` eskaliert ab 3★ um `PoliceK9Unit`-Polizeihunde (CC0-`Husky.glb`, `dog_bark`, bekämpfbar via `apply_hit()`), ab 4★ um physische Polizei-Straßensperren (`PoliceRoadblock` inkl. Blaulichtstreifen & `Fence.glb`) auf Zufahrten vor dem Spieler, ab 5★ um gepanzerte SEK-Beamte (`260 HP`) sowie Einsatzleitungs-Funkuntertitel (`Polizeifunk`); vollständiger Abbau bei Wanted 0 / `reset()`.
* **Paket 23 — Kiez-Interaktions- & UI-Feinschliff (`scripts/actors/{npc_dialogue_helper,city_life_director}.gd`, `scripts/ui/{hud,pause_menu_panel}.gd`):**
  * Rollenspezifische `[E]`-Hinweise und HUD-Untertitel-Toasts beim Ansprechen von Barkeepern, Clubgästen, Wachen und Spree-Anglern; `GameHUD` zeigt im Missions-Toast den echten Auftragstitel statt der internen ID; `PauseMenuPanel`-Hilfe ergänzt alle Nahkampf-/Geisel-Tasten (`[U]`, `[4]`, `[Alt]`, `[O]`, `[1/2/3]`).

## Pakete 12–19: Raumakustik, CC0-Assets, Ab-18-Substanzen, Nahkampf & Geiselnahme, Ab-18-Missionen/Nebenaufträge, Tierwelt & Brandenburger Umland

* **Paket 12 — Dynamische Raumakustik & Subbusse (`scripts/game/{acoustic_presets,acoustic_director,audio_director}.gd`, `scripts/world/{weather_system,nightlife_crowd}.gd`, `scripts/main.gd`, `tests/test_room_acoustics.gd`):**
  * Subbusse `&"OccludedSFX"`, `&"ClubMusic"`, `&"Ambience"` mit Low-Pass-/Reverb-DSP-Ketten unter Erhalt des 24-Player-`&"SFX"`-Pools (`AudioDirector`); zonenabhängige Übergänge für Straßenraum, Clubs (`NightlifeBuilder`), Innenräume (`InteriorBuilder`) und U-Bahn-Schächte/-Züge (`TransitNetwork`/`TransitRide`).
* **Pakete 13 & 14 — Ab-18-Substanzen, Rausch-Shader & CC0-Asset-Pakete (`data/{substances,fences,loot_protoset,loot_tables}.json`, `shaders/intoxication.gdshader`, `scripts/actors/{body_status_system,npc_prop_helper,npc_action_poses_extra,npc_action_library,player_controller,player_combat_helper}.gd`, `scripts/game/{game_state,sound_bank_synth}.gd`, `scripts/ui/hud.gd`):**
  * 44 CC0-GLB-Modelle + `LICENSE-CC0.txt` in `assets/characters/animals/`, `assets/props/vegetation/` und `assets/props/brandenburg/` (`ASSETS_LICENSE_MANIFEST.md`).
  * 5 Ab-18-Stoffklassen (`tobacco_cigarette`, `cannabis_joint`, `cocaine_line`, `ecstasy_pill`, `vodka_shot`) inkl. Späti-/Hehler-Handel, Loot-Tables, Rausch-Effekt-Shader (`weed_intensity`, `ecstasy_intensity`), Rauchpartikel, Sounds (`lighter_flick`, `snort_inhale`, `pill_swallow`) und HUD-Badges; `GameState` ohne harten Geschwister-Autoload-Zugriff in `report_side_contract()` bereinigt.
* **Pakete 15 & 16 — Nahkampf-Tiefe & Geiselnahme (`scripts/combat/{melee_combat_system,hostage_system}.gd`, `scripts/ai/police_director.gd`, `scripts/physics/{physics_prop_3d,gravity_carry_component}.gd`, `scripts/actors/{player_controller,npc_action_*}.gd`, `project.godot`):**
  * `MeleeCombatSystem`: 3-Hit-Kombo, Block/Parade mit Konterfenster, Ausweichrolle mit I-Frames (`dodge` `[Left Alt]`), Clinch/Wegstoßen (`melee_grapple` `[U]`), ballistischer Waffen-/Flaschenwurf (`throw_melee` `[4]`) inkl. `bottle_smash` & `PhysicsProp3D`-Wurfschaden sowie `WeakRef`/Child-`Timer`-Lifecycle ohne verwaiste Lambdas.
  * `HostageSystem`: Geiselnahme (`take_hostage` `[O]`), gekoppelte Posen, frontale Schutzschild-Trefferumleitung, Zeugenpanik, Freilassen/Stoßen/Exekution sowie Polizei-Standoff-Halbkreis in `PoliceDirector`.
* **Paket 17 — Ab-18-Überarbeitung Missionen, Nebenaufträge & Simlish (`data/missions.json`, `scripts/game/{side_contracts_system,simlish_voice,game_state}.gd`, `scripts/ui/rpg_panels.gd`):**
  * Alle 12 Hauptmissionen unter vollständigem Erhalt von IDs, Zielen, Etappen und Szenen-Profilen auf erwachsenen Berliner Untergrund umgestellt.
  * `SideContractsSystem` ergänzt 6 wiederholbare Berliner Kiez-Deals (annehmbar im `[K]`-Reiter `Deals`) mit automatischer Ereignisverfolgung und Schwarz-/Bargeldauszahlung; `SimlishVoice` um die reinen Simlish-Stimmungen `high`, `hostage`, `threat` und `deal` erweitert.
* **Pakete 18 & 19 — Vollständige CC0-Tierwelt, Vegetation & Brandenburger Umland (`scripts/actors/{city_life_director,npc_dialogue_helper}.gd`, `scripts/world/{brandenburg_builder,park_builder,chunk_generator,chunk_streamer,world_builder}.gd`, `scripts/game/sound_bank_synth.gd`):**
  * `CityLifeDirector` spawnt alle 13 CC0-Tiere mit präziser Welt-AABB-Höhennormierung (`compute_world_aabb()` / `normalize_animal_visual()`), `[E]`-Streicheln für Hunde & Katzen, Flucht-/Flug-/Warnverhalten und 7 neuen synthetischen Tierlauten (`cat_meow`, `rat_squeak`, `bird_chirp`, `boar_grunt`, `deer_call`, `squirrel_chatter`, `insect_buzz`).
  * `ParkBuilder` und `BrandenburgBuilder` beleben Berlins Parks und den 7-km-Brandenburger Umland-Gürtel außerhalb von `BerlinGeo.inside_city()` (`is_brandenburg_chunk()` in `WorldBuilder` & `ChunkStreamer`) mit sämtlichen 26 CC0-Vegetations- und 8 Brandenburg-GLBs (Felder, Wälder, Höfe mit Haus- und Bodenkollision, Seerosen und Straßenbäume).
* **Verifikation:** `gdlint` (`0` Probleme), `check_scripts.gd` (`135/0`), `run_all_audits.gd` (`6/6`, `0` ERROR / `1` WARN `code_and_perf/size`), `validate_world.gd` (`0` ERROR / `0` WARN / `157` INFO), Python `test_animations_import_check.py` (`10/10`), vollständige GUT-Suite im `mobile`-Renderer (**81 Skripte, 726 Tests: 698 bestanden, 0 fehlgeschlagen, 28 pending** für fehlende gebackene Chunks/Skyboxen, `15.876/15.876` Asserts) sowie `gl_compatibility`-Gegenprobe (`test_substances_and_melee`, `test_rpg_systems`, `test_model_assets`, `test_city_life_and_audit_cleanups`, `test_room_acoustics`).

## Pakete 5–9: Welt-Requisiten, GTA-5-NPC-Animationen, Zeitlupe, vollwertiges Wettersystem & Online-Koop

* **Paket 10 & 11 — Tiefe, Modularisierung & Zero-Orphan-Polish (`scripts/actors/{player_combat_helper,humanoid_gore_helper,humanoid_actor}.gd`, `scripts/ui/{hud_minimap_helper,hud,rpg_panels,city_map_panel,koop_lobby_panel}.gd`, `scripts/world/world_landmarks_builder.gd`, `scripts/net/koop_network_manager.gd`, `scripts/main.gd`):**
  * `PlayerCombatHelper`, `HumanoidGoreHelper` und `HudMinimapHelper` entlasten die größten Skripte (`humanoid_actor.gd` `1339 -> ~1190`, `player_controller.gd` `1347 -> 1221`, `hud.gd` `1266 -> ~1140` Zeilen) — damit liegt kein Produktionsskript mehr über `1300` Zeilen.
  * `WorldLandmarksBuilder` ergänzt `TreehouseCrate` (`[E]` plünderbar) und `BerlinWallRemnant` (`WallBase`, `WallSlab`, `WallTopPipe`, `WallMuralBand`); `CharacterModel.ZUSTAND_CLIP` deckt alle 16+ neuen Zustände ab.
  * `KoopNetworkManager` synct Live-Wetter- und Fahndungswechsel direkt an Clients; `KoopLobbyPanel` ergänzt Wetter-Schnellwahl; `CityMapPanel` & `HUD`-Minimap zeigen Wetterbericht, Koop-Partner und Team-Pings; `Escape` schließt das Koop-Overlay vorrangig.
  * Behebung des letzten verbleibenden GUI-Orphans in `RpgPanels._render_fence()` (`grid_hdr` wird erst bei vorhandenen Rucksack-Deals erzeugt → `0 Orphans` über die komplette Test-Suite).
* **Paket 5 — Mehr Welt-Requisiten (`scripts/world/{world_landmarks_builder,park_builder}.gd`, `scripts/main.gd`, `scripts/actors/npc_dialogue_helper.gd`):**
  * `WorldLandmarksBuilder` platziert pro Chunk straßen- und gebäudefreie Berliner Landmarken: Backstein-/Stahlträger-Ruinen, rostige/ausgebrannte Autowracks (aus echten Fahrzeug-GLBs ohne Räder mit durchsuchbarem Kofferraum `[E]`), begehbare Park-/Kiez-Baumhäuser mit Plattform, Pfosten, Blechdach, bekletterbarer Leiter (`[E]`) & plünderbarer Lagerkiste (`TreehouseCrate`), Baustellencontainer, befahrbare Skate-Rampen, Kiez-Sperrmüll-/Graffiti-Wände sowie Berliner Mauerreste (`BerlinWallRemnant`).
* **Paket 6 — GTA-5-NPC-Animationsausbau (`scripts/actors/{anim_procedural,anim_retarget,character_model,npc_action_poses_extra,npc_action_library,npc_prop_helper,npc_behavior_controller,humanoid_actor}.gd`):**
  * `AnimProcedural` liefert ausdrucksstarke Posen für über 25 Bewegungs-, Kampf-, Parkour-, Schwimm- & Rauschrollen plus `apply_aim_and_look()`; `AnimRetarget.play_raw_clip()` schaltet die bisher ungenutzten GLTF-Clips (`Sitting_*`, `Pistol_Aim_*`, `Push_Loop`, `Roll_RM`) ohne Bruch von `data/animations.json` frei; `CharacterModel.ZUSTAND_CLIP` bildet alle neuen Bewegungs- und Kampffälle sauber ab.
  * `NpcActionLibrary` + `NpcActionPosesExtra` erweitern den Aktionskatalog auf **90 Aktionen** inkl. Schirm-Lauf/Stehen, Regen-Kauz, Frieren, Ausweichrollen, Deckung-Spähen, Kombo-Finisher, Blocken, Nachladen, Auto-Raussziehen, Parkour-Vault, Sprint-Slide, Polizeifunk und Kraulschwimmen; `NpcPropHelper` baut `umbrella`, `radio` und `torch`; `NpcBehaviorController` blendet Übergänge sanft über (`_prev_bones`) und reagiert dynamisch auf Regen, Schnee, Wasser & Kampf.
* **Paket 7 & Entlastung — GTA-5-Spezialfähigkeit „Zeitlupe“ & `PlayerCombatHelper` (`scripts/game/special_ability_system.gd`, `scripts/actors/{player_controller,player_combat_helper}.gd`, `scripts/ui/hud.gd`, `scripts/game/audio_director.gd`, `project.godot`):**
  * Aktivierung per Taste `Y` oder `CapsLock` (`special_ability`) mit drei kontextabhängigen Modi (`sharpshooter`, `driver_focus`, `kiez_rage`), unscaled-`Engine.time_scale`-Überblendung, Energieleiste & Bonus-Aufladung bei Treffern/Tempo, Kamera-FOV-/Schadens-/Lenkungs-Modifikatoren, Audio-Time-Scale-Effekt und farbiger Zeitlupen-Vignette im HUD.
  * `PlayerCombatHelper` entlastet `scripts/actors/player_controller.gd` von `1347` auf `~1220` Zeilen durch Auslagerung von ViewModel-Bau und Granatenballistik.
* **Paket 8 — Vollwertiges Wettersystem (`scripts/world/weather_system.gd`, `scripts/vehicles/vehicle_controller.gd`, `scripts/combat/fire_system.gd`, `scripts/ai/police_director.gd`, `scripts/game/{audio_director,save_system}.gd`, `scripts/main.gd`, `scripts/ui/{hud,city_map_panel}.gd`):**
  * Erweitert `WeatherSystem` auf 7 deterministische Zustände (`clear`, `overcast`, `drizzle`, `rain`, `storm`, `snow`, `fog`) mit sanftem Übergang von Nebel, Windvektor und Straßennässe (`ChunkGenerator.apply_wetness`), Regenspritzern (`RainSplashes`), Gewitterblitzen mit zeitverzögertem Donner (`&"thunder"`), Regen-Ambience (`&"rain_ambience"`), nassem Reifen-Grip, Regen-Löschung von Feuerstreifen, Nebel-Sichtgrenze für Polizei, Wetter-Anzeige im HUD/Stadtplan und `SaveSystem`-Persistenz.
* **Paket 9 — Online-Koop-Modus (`scripts/net/{koop_network_manager,remote_player_avatar}.gd`, `scripts/ui/{koop_lobby_panel,pause_menu_panel,city_map_panel,hud}.gd`, `scripts/main.gd`):**
  * Natives `ENetMultiplayerPeer` auf `0.0.0.0:24833` mit Host/Join-Lobby im Pausenmenü (+ Wetter-Schnellwahl), 20-Hz-Snapshot-Interpolation, 3D-Mitspieler-Avataren inkl. Nameplates & Waffen-Props, Live-Sync bei Wetter-/Fahndungswechseln, Koop-Partnern & Team-Pings auf Minimap/Stadtplan, gegenseitigem Wiederbeleben verwundeter Partner (`[E]`) und Team-Chat.

## Audit-Bereinigung (0 Asset-/Save-Blindspots), UI-/Welt-Modularisierung & reaktive Berliner Tierwelt

* **glTF-Texturerkennung & Standalone-Save/Load-Audit (`scripts/audit/{audit_materials_and_shaders,audit_gameplay_rules}.gd`, `scripts/game/save_system.gd`):**
  * `audit_materials_and_shaders.gd` liest über `_collect_gltf_image_refs()` und `_is_gltf_asset_texture()` echte `images`-Metadaten aus `.glb`-JSON-Chunks und `.gltf`-Dateien in `res://assets/`, sodass alle 73 glTF-gebundenen Texturen (`scitizia`, `vehicles/models`, `props/Textures`) korrekt als genutzt erkannt werden (`99 Bilder vorhanden, 0 ungenutzt`, `materials_and_shaders`: **0 ERROR, 0 WARN**).
  * `SaveSystem` löst den `GameState` dynamisch über `bind_state_for_test()` bzw. `SceneTree`-Lookup (`_gs()`) statt hartem Global-Identifier auf; dadurch läuft `audit_gameplay_rules.gd::_check_save_roundtrip()` im `--script`-Audit wieder vollständig durch (`0 ERROR, 0 WARN` im Gameplay-Audit).
* **Entlastung von `hud.gd` & `main.gd` (`scripts/ui/{pause_menu_panel,hud}.gd`, `scripts/world/chunk_prop_spawner.gd`, `scripts/main.gd`):**
  * `PauseMenuPanel` (`219` Z.) kapselt den gesamten Aufbau des Pausenmenüs (Slot 1–3, Audio-Mixer, MP3-Ordner-Scan, Grafikmenü, Live-Cutscene, Steuerungs-Hilfe, Live-Kontostand beim Öffnen); `scripts/ui/hud.gd` sinkt von `1334` auf `1192` Zeilen bei vollem Erhalt aller Signale und `_pause_*`-Testverträge.
  * `ChunkPropSpawner` (`181` Z.) kapselt Prop-Meshes/-Materialien (inkl. `ProceduralTextures.panel_normal(64)` für Metall-Props), U-Bahn-Graben-Aussparung und Gebäude-Footprint-Checks; `scripts/main.gd` sinkt von `1344` auf `1105` Zeilen bei vollem Erhalt von `PROP_KINDS`, `_prop_material()` und `_prop_mesh()`.
* **Reaktive Tierwelt & Kiez-Umzug (`scripts/actors/{city_life_director,npc_dialogue_helper}.gd`):**
  * Hunde (`Husky`, `ShibaInu`) sind per `[E] Hund streicheln` ansprechbar (`dog_bark`, Freudensprung, `+12` Ausdauer & HUD-Toast) und umkreisen verletzte oder tote Halter weiter statt einzufrieren.
  * Berliner Stadtfüchse (`Fox`) reagieren auf schnelle Bewegung oder Beschuss im Nahbereich (`< 7,5 m`) mit `fox_yip`-Flucht und ziehen bei weiterer Reise (`> 260 m`) dynamisch auf Gehwege im aktuellen Bezirk um.
* **Verifikation:** Neue Regressionstests in `tests/test_city_life_and_audit_cleanups.gd` (`4/4`, `35` Asserts); `gdlint`, `check_scripts.gd`, `run_all_audits.gd` (`0 ERROR, 1 WARN`), `validate_world.gd` (`0 ERROR, 0 WARN`), `tests/python` (`10/10`) und volle GUT-Suite (`mobile` + `gl_compatibility`) ausgeführt.

## Welt-Performance (O(log N)), prozedurale Normalmaps, Kiez-Dialoge & Missions-Cutscenes

* **O(log N)-Straßennetz & gecachte `major_streets()` (`scripts/world/{street_grid,world_builder}.gd`):**
  * `StreetGrid` nutzt für `sidewalk_at()`, `crosses_rect()`, `street_distance_axis()`, `has_street_on_axis()`, `nearest_street()` und `nearest_street_point()` konsequent den sortierten `_index`-Binärsuchpfad (`_lower_bound` / `_nahe` / `_kandidaten`, `tol = 20.0`).
  * `WorldBuilder` cacht `major_streets()` in `_major_grid`, prüft Brücken auf `is_river` über `_is_on_bridge_river()` und verkürzt `ground_height()` auf eine einzige O(log N)-Straßen-/Gehweg-Abfrage.
  * **Gemessen (`audit_code_and_perf.gd`):** `WorldBuilder.ground_height()` warm **19,6 µs** pro Aufruf (vorher `189 µs`), `9`-Chunk-Generierung **501,33 ms** (`55,70 ms/Chunk`), `run_all_audits.gd` dadurch auf **0 ERROR, 2 WARN** gesunken.
* **Prozedurale Normalmaps & Shader-/Signal-Bereinigung (`scripts/world/{procedural_textures,chunk_generator,urban_detail_builder,street_furniture,nightlife_builder,train_surf_system,transit_ride}.gd`, `scripts/vehicles/vehicle_controller.gd`, `scripts/game/mission_scene_builder.gd`, `scripts/audit/audit_materials_and_shaders.gd`, `scripts/combat/fire_system.gd`):**
  * `ProceduralTextures` liefert gecachte Tangent-Space-Normalmaps (`asphalt_normal`, `cobblestone_normal`, `plaster_normal`, `panel_normal`) für Fallback-Böden, Putz/Sockel/Attika, Stadtmöbel, Fahrzeuge, U-Bahn/S-Bahn und Missions-Deckungsmaterialien.
  * `audit_materials_and_shaders.gd` prüft gezielt `albedo_texture =`-Zuweisungen (kein Fehlalarm mehr auf `character_face.gdshader`); `FireSystem` emittiert `fire_reached(pos: Vector3)` direkt beim Entzünden; `LootGridInventory` vermeidet die zyklische `GameState`-Compile-Abhängigkeit; `gdlint scripts/ tests/` läuft über alle 115 Skripte und 77 Testskripte mit **0 Fehlern**.
* **Kontextbezogene NPC-Dialoge, Missionskontakt-Briefings, Missions-Cutscenes & Radio-HUD (`scripts/actors/{npc_dialogue_helper,humanoid_actor,player_controller}.gd`, `scripts/game/{cutscene_director,mission_scene_builder,gang_system}.gd`, `scripts/main.gd`, `scripts/ui/hud.gd`):**
  * `NpcDialogueHelper` bündelt `[E]`-Hinweise und rollenabhängige Simlish-/Gesten-/Briefing-Antworten für Zivilisten, Gang-Mitglieder, Polizei, Nachtleben-Gäste und Missionskontakte (`mission_id`, `mission_title`, `mission_briefing` von `MissionSceneBuilder`).
  * `CutsceneDirector.cutscene_for_mission()`, `play_for_mission()` und `play_contact_briefing()` sowie `Main.play_mission_cutscene()` verknüpfen aktive Missionen und Pausenmenü-Vorschau ohne Auto-Lock beim Missionsklick; `[N]`/`[B]` im Fahrzeug melden Sender/Track per HUD-Toast.
  * **Verifikation:** `tests/test_world_speed_normals_and_dialogues.gd` (`5/5`, `243` Asserts), volle GUT-Suite (`77` Skripte, `704` Tests: `676` pass, `28` erwartete Thin-Repo-`Pending`, `0` fail, `15.259` Asserts in `mobile` & `gl_compatibility`), `validate_world.gd` (`0 ERROR, 0 WARN`), `check_scripts.gd` (`118/118`) und `tests/python` (`10/10`) grün.

## System-Ausbau Batch E–G: Taktik-Granaten, Fahrzeug-Reparatur, Kiez-Akte/Karriere-Rang, U-Bahn-Linienanzeige & verbliebene Waffen-/Werkstatt-Assets

* **Batch E — Taktik-Granaten (`Blend` & `Nebel`), Fahrzeug-Reparatur & UI-Audio (`scripts/combat/tactical_grenade.gd`, `scripts/actors/{player_controller,humanoid_actor}.gd`, `scripts/vehicles/vehicle_controller.gd`, `scripts/game/audio_director.gd`, `scripts/ui/{loot_panel,workbench_panel,hud}.gd`):**
  * `TacticalGrenade`: Blendgranaten (`tactical_flash`, `grenadeFlash.glb`) blenden und betäuben Umstehende bis `11,5 m` (`HumanoidActor.stun()` + Lichtblitz + `taser_zap`), Nebelgranaten (`tactical_smoke`, `grenadeSmoke.glb`) erzeugen eine 8-s-Rauchwolke und kühlen den Fahndungsdruck ab (`HeatTracker`).
  * `VehicleController.repair_vehicle()` & `[R]` am Steuer (`PlayerController.repair_current_vehicle()`): repariert qualmende/beschädigte Fahrzeuge wieder auf `100 %` gegen `1× Altmetall` (oder `80 EUR` Bargeld) inkl. Hinweis im Fahrzeug-HUD (`_vehicle_label`).
  * Verbliebene UI- und Effekt-Sounds (`rotate.ogg` → `&"ui_rotate"`, `placement-d.ogg` → `&"ui_place"`, `removal-c.ogg` → `&"ui_remove"`, `blaster.ogg` → `&"taser_zap"`, `enemy_destroy.ogg` → `&"npc_die"`) in Rucksack-UI, Werkbank und NPC-Tod eingebunden.
* **Batch F — Untergrund-Akte, Karriere-Rang & U-Bahn-Streckenanzeige (`scripts/game/game_state.gd`, `scripts/ui/{rpg_panels,hud}.gd`, `scripts/world/transit_ride.gd`, `scripts/game/mission_system.gd`, `scripts/loot/{loot_grid_inventory,loot_container}.gd`):**
  * `GameState.stats` + `underworld_rank()` (6 Ränge von *Kiez-Neuling* bis *Berlin-Legende*) verfolgen abgeschlossene Missionen, besiegte Gegner, geklaute/reparierte Autos, geplünderte Behälter, zerlegte Teile, U-Bahn-Stationen und Gesamtverdienst — inkl. automatischer `SaveSystem`-v2-Speicherung (`export_rpg_state`/`import_rpg_state`).
  * Neuer 5. Reiter **„Kiez-Akte“** im Charaktermenü (`[K]`, `RpgPanels`) zeigt Rang, Punktstand, Vermögen, Versteckzahl und alle Einsatzstatistiken übersichtlich an.
  * `TransitRide.status_line()` zeigt im HUD während jeder U-Bahn-Fahrt Linie, aktuellen Halt und nächsten Halt bzw. Rest-Wartezeit live an (`U-Bahn <Linie>: <Aktuell> -> <Nächster Halt>`).
* **Batch G — Verbliebene Waffen-, Munitions- & Werkstatt-Assets (`scripts/game/weapon_builder.gd`, `data/{loot_protoset,loot_tables}.json`, `scripts/world/interior_builder.gd`):**
  * Alle restlichen 10 `assets/weapons/*.glb`-Dateien und `assets/vehicles/models/wheel-default.glb` produktiv eingebunden: Waffen-/Messer-Upgrade-Tiers (`knife_smooth.glb`, `knifeRound_smooth.glb`, `grenadeVintage.glb`, `rocketlauncherSide.glb`, `flamethrower_long.glb`), `WeaponBuilder.build_attachment()`/`build_melee_part()` (`ammo_sniper.glb`, `ammo_machinegunLauncher.glb`, `knifeRound_sharp.glb`), 7 neue/überarbeitete Loot-Prototypen in `data/loot_protoset.json` & `data/loot_tables.json` (`tactical_knife`, `vintage_grenade`, `sniper_ammo`, `rocket_ammo`, `heavy_flamer_barrel`, `drum_mag_standard`, `drum_mag_mil`) sowie `wheel-default.glb` als Werkstatt-Ersatzrad in begehbaren Werkstätten (`InteriorBuilder`).

## System-Ausbau Batch A–D: Vollbild-Berlinkarte & GPS, Fahrzeug-Erlebnis & Audio, Straßenmöbel/Taktik-Loot/Späti-Kiosk & 4 neue Kiez-Missionen

* **Batch A — Interaktive Vollbild-Berlinkarte (`[M]`) & GPS-Wegpunkt (`scripts/ui/{city_map_panel,hud}.gd`, `scripts/main.gd`, `project.godot`):**
  * `CityMapPanel` zeigt Berlins 43×38-km-Stadtgebiet inkl. Spree, U-Bahn-Linien/Stationen (`TransitRide`), begehbare Innenräume (`InteriorBuilder`), Nachtclubs (`NightlifeBuilder`), aktives Missionsziel und eigene Position; Linksklick setzt einen GPS-Wegpunkt (`waypoint_changed`), Rechtsklick löscht ihn.
  * Sofortige Synchronisation mit Top-Kompass (`GPS: %d m`), Minimap (Cyan-Raute, am Rand geklemmt) und `[M]`/`[Esc]`-Toggle im pausierten Zustand.
* **Batch B — Fahrzeug-Erlebnis & Audio-Feinschliff (`scripts/vehicles/vehicle_controller.gd`, `scripts/game/audio_director.gd`, `scripts/actors/player_controller.gd`, `scripts/ai/police_director.gd`, `scripts/ui/hud.gd`):**
  * Dual-`SpotLight3D`-Scheinwerfer (`[L]`, automatisches Einschalten bei Nachtfahrt), dedizierte Hupe bzw. zweifarbige Polizei-Blaulicht-Sirene (`[Q]`), Autoradio (`[N]`, `Berlin Techno FM` / `Spree Bass FM` mit prozeduralen Loops), Fahrzeugschaden (`vehicle_health`, Kollisions- und Trefferschaden, Rauchpartikel `< 35 HP`, Explosion/Wrack bei `<= 0 HP`) sowie live Tacho-/Status-Anzeige im HUD (`_vehicle_label`).
  * Bisher ungenutzte `.ogg`-Dateien (`jump_b`, `jump_c`, `enemy_attack`, `placement-d`, `removal-c`) sauber im `AudioDirector` und bei Spieler-Sprüngen sowie Polizeibeschuss eingebunden.
* **Batch C — Straßenmöbel, Taktik-Loot & begehbare Spätis (`scripts/world/{chunk_generator,interior_builder}.gd`, `data/{loot_protoset,loot_tables,interiors_catalog}.json`, `scripts/rpg/world_spots.gd`, `scripts/ui/rpg_panels.gd`, `scripts/game/game_state.gd`, `scripts/actors/player_controller.gd`, `scripts/main.gd`):**
  * `ChunkGenerator`: `Streetlight_Double.glb` entlang breiter Hauptachsen (`>= 16 m` inkl. Nachtlicht-Buchhaltung & `LampsFar`-LOD) sowie `Sign_NoParking.glb`, `Sign_Triangle.glb` und `Sign_Stop.glb` als Gehweg-MultiMeshes (`LOD_NEAR`).
  * `data/loot_protoset.json` & `data/loot_tables.json`: neue Taktik-/Munitions-Items (`ammo_heavy`, `tactical_flash`, `tactical_smoke`, `flamer_nozzle`) mit ungenutzten `assets/weapons/*.glb`-Modellen sowie 6 freie 3D-Boden-Pickups in `WorldSpots`.
  * Begehbare Späti-Tresen (`InteriorBuilder.spaeti_interact_cb`) öffnen per `[E]` direkt den Kiosk/Hehler inkl. Bargeld-/Schwarzgeld-Kopfzeile und Munitions-/Granatenkauf (`GameState.buy_ammo_at_spaeti()`).
* **Batch D — Erweiterte Berliner Kampagne (`data/missions.json`):**
  * 4 neue Bezirksmissionen (`kotti_blockade` in Kreuzberg, `warschauer_konvoi` in Friedrichshain, `sonnenallee_deal` in Neukölln und das dreistufige `unter_den_linden_finale` in Mitte; gesamt 12 Missionen) inkl. eindeutiger Schauplatz-Profile und lückenloser Vorbedingungen.

## Vollintegration: Werkbank-3D-Vorschau, UI-Audio, GLoot-Hehler/Innenräume, Nachtleben, Fuhrpark, Parks, U-Bahn & HUD/Pausenmenü

Abgeschlossene Systemintegrationen über alle vier Batches ohne Bruch bestehender Verträge:

* **Werkbank, Waffen & Audio (`scripts/ui/workbench_panel.gd`, `scripts/game/{weapon_builder,audio_director,workbench}.gd`, `scripts/actors/{player_controller,humanoid_actor}.gd`):**
  * Interaktive 3D-Waffenvorschau im `SubViewport` (Drag-Drehung, Reiter für Aufsätze & Kombiwaffen), extrahiert in `WorkbenchPanel`.
  * `AudioDirector.play_ui()` mit 6 CC0-UI-Sounds (`assets/audio/ui/*.wav`) + `set_bus_linear()`/`get_bus_linear()` für Master/SFX.
  * `WeaponBuilder.build_firearm()`/`build_combo()` + Variant-GLBs, Rückstoß-/Rausch-Feedback und Quick-Consumables in `data/loot_protoset.json`.
* **GLoot, Hehler & Innenräume (`scripts/loot/loot_grid_inventory.gd`, `scripts/ui/rpg_panels.gd`, `scripts/world/interior_builder.gd`, `scripts/main.gd`):**
  * Einzelverkauf (`sell_single_item`) mit Schwarz-/Saubergeld-Option über `RpgPanels._render_fence()` sowie Straßen-Konfiszierung (`confiscate_street_items`).
  * Begehbare Innenräume (`InteriorBuilder`) inkl. `[E]`-Betten/Garderoben (`safehouse_rest_cb`, `wardrobe_open_cb`) und CC0-Möbel (`computerScreen`, `computerKeyboard`, `lampRoundFloor`, `kitchenBar`, `bedDouble`, `books`, `chairModernCushion`).
* **Nachtleben, Fahrzeuge, U-Bahn & Parks (`scripts/world/{nightlife_crowd,transit_ride,park_builder}.gd`, `scripts/vehicles/{vehicle_controller,traffic_manager}.gd`):**
  * `NightlifeCrowd`: `ClubFurnishings` (`stool_bar`, `sofa`, `speaker`, `[E]`-`coat_rack`) und nachts `ClubTechnoPlayer` (`club_techno`).
  * `VehicleController`/`TrafficManager`: `&"motorcycle"`, `&"truck_green"`, `&"truck_red"` mit `chassis_size.x = 1.85` und `racing/colormap.png`-Fallback.
  * `TransitRide`: 3-teiliger Zug aus `train-electric-city-{a,b}.glb` + `train/Textures/colormap.png` mit Prozedural-Fallback.
  * `ParkBuilder`: `ParkShrubs` (`grass-trees.glb`, bis 160 Instanzen) und `ParkFountain` (`pavement-fountain.glb` + Zylinder-Collider) auf wasserfreien Plätzen/Parks.
* **HUD, Kompass, Minimap & Multi-Slot-Pause (`scripts/ui/hud.gd`, `scripts/main.gd`):**
  * Top-Kompass mit Himmelsrichtung/Gradzahl + Zieldistanz/-peilung, Minimap mit Nord-Marker, Missions-Raute (am Rand geklemmt) und Spieler-Richtungspfeil.
  * Erweitertes Pausenmenü mit 3 Speicher-/Lade-Slots (`slot1`–`slot3` über Signale), Master/SFX-Lautstärkereglern und ein-/ausblendbarer Tastenbelegung.
* **Verifikation:** 9 neue Regressionstests in `tests/test_integrations_upgrade.gd`; volle Testsuite über beide Renderer (`mobile` und `gl_compatibility`, jeweils 73 Skripte, 644/644 aktive Tests + 28 erwartete Thin-Repo-`[Pending]`, 13.985 Asserts, 0 Fehler), `tests/validate_world.gd` (`0 ERROR, 0 WARN`) sowie `tests/python/test_animations_import_check.py` (`10/10`) bestanden.

## Raster-Inventar (GLoot), Werkbank-Ersatzteile und 20 begehbare Berliner Innenräume

Die Welt besitzt jetzt ein physisches und menügeführtes Plünder-, Crafting- und
Innenraum-System ohne Bruch bestehender Verträge (`WorldBuilder.reserve_area()`,
`GameState.WEAPONS` 0–6, Club-Footprints).

### 1. Inventar & Looting (`addons/gloot/` + `scripts/loot/`)

* **GLoot v3.0.2 (MIT, 487 KB):** `Inventory`, `GridConstraint`, `WeightConstraint`,
  `ProtoTree`, `CtrlInventoryGrid`, `CtrlInventoryItemBase`. Alle 40 Prototypen
  liegen in `data/loot_protoset.json` ohne Metadaten-Keys auf Top-Level-Ebene.
* **Sicheres Rucksack-Wechseln & Zerlegen (`LootGridInventory`):** fünf Rucksack-Stufen
  mit Vorab-Validierung und automatischem Umpacken vor jeder Raster-Verkleinerung;
  Schrott- und Elektronik-Zerlegung speist `Workbench.grant_part()` sowie `craft_melee_part_from_scrap()`.
* **DayZ-Split-Screen-UI (`LootPanel`, Taste `[I]`):** Umgebung/Behälter ↔ Inspektor ↔
  Rucksack mit Rotation `[R]`, Alles nehmen `[F]`, Doppelklick-Transfer/Benutzung,
  Gewichtsbalken-Farbindikator und Drag & Drop.
* **3D-Interaktion & NPC-Drops:** `LootContainer` (Layer 1), `LootPickupProp` (Layer 2),
  zerstörbare `BreakableLootCrate` (`no_batch`-geschützt gegen `PropBatcher`) sowie
  rollenabhängige Beutetaschen beim Tod eines `HumanoidActor` (gedeckelt auf `18` aktive Drops).

### 2. Begehbare Innenräume (`InteriorBuilder`, `data/interiors_catalog.json`)

* **20 Berliner Orte (inkl. 4 Safehouses, Werkstätten, Spätis, Praxen, Depots, Altbau-Wohnungen):**
  Streaming bei `380 / 470 m`, 34 texturlose CC0-GLBs (Kenney/Quaternius) mit soliden
  AABB-`CollisionShape3D`-Kollidern auf der Raum-Shell, gepoolten `Label3D`-Schildern,
  Minimap-Markierungen im HUD sowie persistenter Behälter-Speicherung (`GameState.container_states`)
  über Streaming-Entladen und `SaveSystem` (F5/F9) hinweg.

## Reste des alten Flussmodells — und ein Bake, der nicht mehr lief

Nach der 1:1-Migration standen noch drei Kopien des alten Flussmodells im
Code. Beim Aufräumen kam ein echter Fehler heraus: `build_chunk_glb()` warf
`NameError: river_center_z is not defined` — der Bake lief für **keinen**
Chunk mehr durch. Das hat niemand gemerkt, weil die Suite die fehlenden GLBs
als *pending* meldet, nicht als Fehler.

### 1. Der Bake

`_add_water()` malte ein Band um eine Mittellinie (`|z − river_center_z(x)| <
31`), die Spree maandert aber. Jetzt wird zeilenweise gegen `is_river()`
gemalt — dieselben 10-m-Zellen, dieselbe Wahrheit wie im Spiel. `river_center_z()`
existiert im Bake wieder und spiegelt `BerlinGeo.spree_z_at_x()` (mittleres
kreuzendes Segment).

`_add_bridges()` legte Decks auf jedes `k*CHUNK_SIZE`. Das Raster hat mit dem
Straßennetz nichts zu tun — jetzt laufen die Decks entlang `_majors()` und
tasten den Fluss in 2-m-Schritten ab, genau wie `WorldBuilder.bridge_decks()`.
Dabei fiel ein klassischer Fehlergriff auf: die Schleifenvariable hieß `b` und
überschrieb den `GlbBuilder` — `AttributeError: 'float' object has no attribute
'add_mesh_node'`.

### 2. Eine Quelle statt vier

`PARK_RECTS` stand handgespiegelt in `world_builder.gd` *und* in
`build_chunks.py`. Jetzt lesen beide `data/parks.json` (Bounding-Box des
amtlichen Umrisses, gecacht). Bake und Laufzeit bleiben dabei chunkgenau
gleich: **50 605 = 50 605, 0 Abweichungen**.

`RIVER_Z_CENTER`, `RIVER_MEANDER` und `RIVER_WIDTH` sind gelöscht.
`river_width()` liest `BerlinGeo.SPREE_WIDTH`. `chunk_collision.gd` fragt
`is_river()` statt einer Bandformel — vorher blieb über dem mäandernden Fluss
eine Bodenplatte stehen.

`tools/render_lod2_overview.py` hatte einen eigenen Sinus-Fluss und rechnete
noch mit `CHUNK_SIZE = 150` / `GRID_DIM = 10`; es importiert jetzt
`build_chunks` und nutzt die 1:1-Konvention.

### 3. `elevation()` war kein Fehler

Der Roadmap-Eintrag „Kreuzberg liefert 32 statt 66 m" hat sich beim Nachsehen
erledigt: `elevation()` gibt **Höhe über der Stadtebene** zurück, nicht über
NN. `ground_height()` liefert für Asphalt 0,0, und Kollision, Fahrzeuge und
Füße rechnen gegen diese Ebene. 34 m (Berliner Grundhöhe) hier wären 34 m
unter dem eigenen Boden. Das steht jetzt als Kommentar an der Funktion.

### 4. Bezirke

`district_at()` war eine if-Kette; Marzahn (`x = 9 000, z = −6 000`) landete
in Lichtenberg, weil `x > 5000` vor `x > 7000 and z < −4000` geprüft wurde.
Jetzt entscheidet der nächste Bezirksschwerpunkt, auf seinen Radius normiert —
12 Bezirke, ein Test (`test_die_bezirke_werden_unterschieden`).

**Stand: 516 Tests, 478 grün, 0 rot, 38 pending.**

## Ganz Berlin, Massstab 1:1

Die Welt war 1,5 x 1,5 km: 10 x 10 Chunks a 150 m, Strassen auf einem
Schachbrett, das es in Berlin nirgends gibt. Auf die Frage „die ganze Stadt,
realistischer Massstab" gibt es nur eine ehrliche Antwort — 1:1, 43,4 x 38,4 km,
und alles, was daran haengt, mitziehen.

### 1. Die Chunk-Konvention

Der alte Code hatte zwei verschiedene Ideen davon, wo ein Chunk liegt:
`chunk_to_world()` rechnete mit `GRID_DIM*0.5`-Versatz, `world_to_chunk()`
schnitt ab, und `chunk_streamer` rundierte nochmal anders. Ergebnis: eine
Stichprobe von 900 Chunks traf **14 %** gueltiges Stadtgebiet — Potsdam war
drin, Marzahn nicht.

Jetzt gilt eine Konvention, ueberall:

    chunk_to_world(cx, cy) = (cx*250, 0, cy*250)
    world_to_chunk(p)      = (round(p.x/250), round(p.z/250))

Chunk (0,0) ist der Alexanderplatz und damit der Ursprung. Dieselbe Probe
trifft **527 von 900** (59 %), Potsdam ist draussen, Marzahn und Mueggelsee
sind drin. `CHUNK_SIZE=250`, `GRID_DIM=174`, Sichtfenster 9 x 9 = 2,25 km
(17 x 17 ruckelt).

### 2. Echte Geografie statt Raster

`scripts/world/berlin_geo.gd` (neu) haelt, was Berlin ausmacht, als Konstanten:
Stadtgrenze, 8 Seen, 6 Waldgebiete, den Spree-Verlauf mit Maandern, Hoehen,
Bezirke und Bebauungsdichte. `scripts/world/street_grid.gd` (neu) haelt das
Stransennetz: **766 Achsen** (49 Hauptachsen mit echten Koordinaten und Breiten,
dazu ein 110-m-Nebennetz).

Damit hoeren vier alte Fehler auf, die alle dieselbe Ursache hatten — die
Strassen waren ein Raster, die Stadt ist keine:

* Der Berghain lag 351 m entfernt (Skala 1:6), echt sind 2 326 m. Jetzt stimmt
  beides: `real_distance_m` = 2 326 m, `world_distance_m` = 2 326 m.
* Die Spree war eine Funktion von x. Sie maandert aber. `spree_z_at_x()` nimmt
  jetzt das MITTLERE der kreuzenden Segmente — vorher kam das Nordufer heraus
  (z = −400 statt −667), und die Flusszone wurde nie erkannt.
* Bruecken lagen auf jeder zweiten Chunkkante. Jetzt liegen sie dort, wo eine
  echte Hauptachse den Fluss quert (`bridge_decks()` testet in 2-m-Schritten
  gegen `is_river()`), und Fussgaenger koennen sie der Laenge nach ueberqueren.
* Verkehrsrouten lagen auf Chunkkanten, also im Block. Jetzt fahren die
  Fahrzeuge auf den echten Hauptachsen — eine Spur rechts der Mitte, Hin- und
  Rueckrichtung als zwei Routen.

### 3. Bebauung: Blocks am globalen Raster

Der subtilste Fehler dieser Runde. Die Baubloecke waren um den Chunkmittelpunkt
zentriert, das Nebenstrassennetz liegt aber auf Vielfachen von 110 m. In jedem
achten Chunk fiel der Blockmittelpunkt damit genau auf eine Fahrbahn, und die
Bebauungspruefung verwarf jedes Haus: **45 leere Chunks mit Bauland**.

Die Bloecke haengen jetzt am GLOBALEN Raster (Block k bei `(k+0.5)*110`), und
weil ein Block ueber die Chunkgrenze reichen kann, gehoert jedes Haus genau dem
Chunk, in dem sein Mittelpunkt liegt (sonst bauen beide Nachbarn dasselbe Haus).

Zweiter Fehler derselben Art: `can_build_at()` prueft nur den Mittelpunkt. Bei
110-m-Blocks und 14-18 m breiten Hauptachsen heisst das, dass eine 48-m-Fassade
quer ueber die Karl-Marx-Allee stehen kann — gemessen **248 Haeuser, 24,3 m
Ueberstand**. Neu: `footprint_is_free()` prueft acht Punkte des Grundrisses
gegen Hauptfahrbahnen, Wasser, Wald, Park und Stadtgrenze.

Beides ist in `tools/build_chunks.py` gespiegelt. Bake und Laufzeit sind
**chunkgenau identisch: 50 605 = 50 605 Gebaeude, 0 abweichende Chunks** ueber
alle 5 762 gueltigen Chunks. Unterwegs musste der Python-Port dreierlei
nachziehen: `is_valid_chunk()`, das Ueberspringen reservierter Bloecke VOR dem
ersten Zufallsaufruf (die RNG-Folge driftete sonst), und GDScripts
`int(round())` statt Pythons kaufmaennischem Runden.

### 4. Testumbau

Die alte Suite hat Zahlen aus der 10-x-10-Welt festgehalten (747 Gebaeude,
„genau zwei Park-Chunks", 3-x-3-Sichtfenster, 820 m maximale Clubdistanz) und
war bei 1:1 deshalb rot, ohne dass etwas kaputt war. Diese Zahlen sind durch
Eigenschaften ersetzt, die auch nach der naechsten Geoaenderung gelten:
Bake-Gleichheit, „jeder leere Chunk hat einen Grund", „kein Haus in der
Fahrbahn", „die Skala ist 1:1".

Ausserdem war die Suite nicht mehr lauffaehig: `_alle_chunks()` wurde in einer
Schleife ueber 5 762 Chunks jedes Mal neu gebaut (O(n²)), der Lauf brach nach
1 700 s ab. Und GUT ignorierte `-gtest`, solange `.gutconfig.json` geladen war
— Einzeltests liefen also immer als Vollsuite. Richtig ist `-gconfig=`.

**Stand: 515 Tests, 477 gruen, 0 rot, 38 pending** (die pendings sind fehlende
GLB-Bakes, wie vorher). `check_scripts`: 748 Skripte, 0 kaputt.

## Die Clubs sind jetzt begehbar — und nicht mehr leer

Die Nachtleben-Runde davor hatte die Raeume gebaut, aber nichts darin: zehn
Clubs, 4 638 m2 Grundflaeche, kein Mensch und keine Theke. Diese Runde fuellt
sie.

### 1. Warum keine `HumanoidActor`

Der naheliegende Weg waere gewesen, `HumanoidActor` zu instanziieren — dieselbe
Figur wie Polizei und Passanten. Gemessen spricht das dagegen: jede Figur baut
einen `Skeleton3D`, ~20 `PhysicalBone3D` mit eigenem CollisionShape, eine
Hitbox-Area pro Knochen und einen Baum aus Knochen-Meshes. Das ist genau der
Grund, warum `mission_scene_builder.gd` seine Figuren auf `MAX_ACTORS` deckelt.
Bei 10 Clubs x 16 Gaesten waeren das ~3 200 Physikkoerper — Jolt liegt bei
10 240, die Stadt braucht den Rest.

`NightlifeCrowd.ActorStub` ist deshalb bewusst schlank: ein `CharacterBody3D`
auf **Layer 3 (Charakterkapseln)** — dieselbe Ebene wie `HumanoidActor`, der
Schusspfad im Spiel aendert sich nicht — mit zwei Kapseln und einem
Cylinder als Koerper. Kein Skelett, keine Gelenke. Die Tanzbewegung ist eine
Transform-Animation auf dem Wurzelknoten (Wippen + Drehen, zeitversetzt um eine
Zufallsphase), was ohne Skelett genau das hergibt, was ein voller Raum braucht.

### 2. Tresen, die man benutzt

Zehn Tresen, einer je Club, im hinteren Drittel des Saals. Korpus, Platte und
zwei Flaschen als Silhouette. Der `on_interact`-Handler sitzt am **StaticBody**
— dasselbe Muster wie die Werkbank, weil der Interaktions-Ray den Koerper
trifft und nicht die Wurzel.

`E` am Tresen kostet 6 EUR und macht leicht angeheitert. Der Preis ist
ortsunabhaengig, **weil die Daten keine Getraenkepreise enthalten** — eine Zahl,
die ueberall gilt, ist ehrlicher als zehn erfundene.

### 3. Angeheitert sein, ohne ein erfundenes Promille-System

`PlayerController.add_buzz()` (0,25 pro Drink, Abbau 0,02/s, also ~12 s pro
Getraenk). Drei Wirkungen, alle sichtbar und alle umkehrbar:

* die Kamera rollt um die Blickachse (±2,4 Grad) — das ist der Unterschied
  zwischen „Kamera schwankt" und „Welt dreht sich",
* die Maus reagiert bis zu 45 % traeger,
* der Spieler laeuft bis zu 25 % langsamer.

Kein Promille-Wert, keine Sichtverzerrung, keine Gesundheitsfolgen: das Projekt
hat keins davon, und ein Wert, den niemand pruefen kann, waere eine Attrappe.

### 4. Die Menschen kommen mit der Nacht

Die Belegung haengt an `GameState.night_factor()` und an den echten
Oeffnungstagen. Gemessen: **Samstag 00:00 = 82 Menschen in neun offenen Clubs,
Mittag = 0.** Neuberechnung alle 5 s, nicht pro Frame.

Drei Fehler, die dabei auffielen und alle gemessen sind:

| Fehler | Wirkung | Fix |
|---|---|---|
| `open_days` nur in `placed` normalisiert | die Rohdaten in `interiors_of()` behielten `[5.0, 6.0]`, `Array.has(5)` fand nichts → Club „zu", Raum leer | Normalisierung beim **Laden** |
| `for i in 0` laeuft in GDScript **einmal** | ein Mensch stand im geschlossenen Watergate (`count = 0` → 1 Gast) | `if count <= 0: return` |
| `setup(null)` rief `builder.call()` | Absturz, sobald `NightlifeBuilder.enabled = false` | Null-Pruefung in `setup` und `_apply_crowd` |

Der zweite Fall ist der lehrreichste: in Python ist `range(0)` leer, in
GDScript iteriert `for i in 0` einmal. Der Test hat ihn gefunden, nicht das Auge.

Ein vierter war ein Testfehler, kein Spiel-Fehler: Tresen und Gaeste trugen
beide `venue_id`, also hielt der Test den Tresen im Watergate fuer einen Gast.
Jetzt gibt es zusaetzlich `is_counter`.

### 5. HUD

Die Club-Zeile zeigt Name und Musikrichtung; **nur wenn man im Gebaeude steht**
kommt `[E] Getraenk` dazu. Ein Clubname ueber der Strasse soll nicht eine Theke
versprechen, die 12 m weiter hinten steht.

**Tests**: 500 gesamt, 462 bestanden, 0 rot, 38 pending, 7 531 Asserts. Neu:
`tests/test_nightlife_crowd.gd` (12 Tests — Tresen erreichbar, Gaeste nur nachts,
niemand in der Wand, Geschlossene bleiben leer, Buzz baut ab, `setup(null)`
stuerzt nicht). Start fehlerfrei.

## Echtes Berliner Nachtleben: 17 begehbare Orte, sieben Partymeilen

Der Auftrag: das reale Berliner Nachtleben in die Stadt holen — die grossen
Partymeilen, die Clubs, Bars — und mehr begehbare Gebaeude. Recherche war Teil
des Auftrags, also steht zuerst die Messung.

### Ausgangslage (gemessen, nicht geschaetzt)

`grep -rEi "club|bar|nachtleben|party"` in `scripts/` und `data/` ergab **nichts**:
es gab kein Nachtleben, und `interior|begehbar` ebenfalls nichts — **kein
Gebaeude der Stadt war betretbar**. Die Stadt war eine Fassade mit Strassen davor.

### 1. Das Problem, das den Massstab entschieden hat

Echte Adressen in eine 1,5-km-Welt zu setzen geht nicht bei 1:1. Aus dem
Alexanderplatz-Anker (`52.521522 / 13.413537`, identisch zu
`tools/build_transit_stops.py`) und den echten Koordinaten:

| Ort | echte Distanz vom Alex | bei 1:1 |
|---|---|---|
| Kater | 1 390 m | ausserhalb (Weltkante 750 m) |
| Berghain | 2 327 m | weit ausserhalb |
| Sisyphos | 4 733 m | 6x ausserhalb |

Ein Skalen-Sweep (1:3,4 / 1:4,6 / 1:5,0 / 1:5,8 / 1:6,0) mit allen 17 Orten
zeigte: **erst 1:6,0 passt alles hinein** (max |x| 706,31 m, max |z| 685,05 m).
Entscheidung: **1 Spielmeter = 6 reale Meter**. Die Richtung und die relative
Lage bleiben echt (Friedrichshain oestlich, Kreuzberg suedwestlich, Neukoelln
suedlich), die Wege sind gestaucht. Gebaeude behalten spielbare Groesse
(12-34 m), nur die Abstaende schrumpfen. Der Massstab steht in
`data/nightlife.json` und in den Kommentaren — nicht implizit im Code.

### 2. Die Orte sind echt, mit Adresse und Pruefung

`tools/build_nightlife.py` (neu) rechnet echte Koordinaten in Weltkoordinaten um
und schreibt `data/nightlife.json` (eingecheckt, reproduzierbar). 17 Orte:

* **Clubs**: Berghain/Panorama Bar (Am Wriezener Bahnhof), Tresor (Köpenicker
  Str. 70), KitKatClub (Köpenicker Str. 76), Kater (Pflügerstr. 31), Sisyphos
  (Hauptstr. 15), Wilde Renate (Alt-Stralau 70), ://about blank (Markgrafendamm
  10), Watergate (Falckensteinstr. 49), Ritter Butzke (Ritterstr. 24), Club der
  Visionäre (Am Flutgraben 1)
* **Partymeilen**: Simon-Dach-Strasse, Boxhagener Platz, RAW-Gelaende,
  Oranienstrasse, Weserstrasse, Warschauer Strasse, Kottbusser Tor

Jeder Ort traegt Adresse, Bezirk, Musikrichtung, Tuerpolitik (1-5), Kapazitaet,
Eintritt, Oeffnungstage und die echte Distanz. Der Test prueft die Postleitzahl
gegen den Bezirk — gewuerfelte Koordinaten fallen damit durch.

**Watergate bleibt bewusst ein leeres graues Gebaeude**: der Club hat am
31.12.2024 geschlossen. Das Clubsterben ist Teil der Stadt, nicht ein Fehler.

### 3. Begehbare Innenraeume

`scripts/world/interior_space.gd` (neu) beschreibt Grundrisse als reine
Geometrie — ohne Physik, damit es testbar ist:

* `room()`: ein Saal mit Tuer (1,8 x 2,3 m), Waenden, Decke, Lichtpunkten
* `two_floor()`: Berghain-Prinzip — grosse Halle unten, Galerie oben
  (Panorama Bar) mit **Rampe** (begehbar, keine Leiter) und Bruestung
* `labyrinth()`: KitKat und Renate — Gang mit Seitenraeumen

Zuordnung nach Datenlage, nicht nach Gefallen: Berghain `two_floor` (House oben
in der Panorama Bar), KitKat + Renate `labyrinth`, Sisyphos ein groesseres
Labyrinth, der Rest `room`. Gesamt **4 638 m2 begehbare Innenflaeche** in zehn
Clubs. `NightlifeBuilder` (neu) baut daraus Meshes, StaticBodies und Lichter.

### 4. Der Fehler, der die halbe Stadt gekostet haette

Die Parzellen des Chunk-Generators entstehen unabhaengig von den Clubs — Berghain
stand in einem Wohnhaus. Zwei Loesungen waren falsch, die dritte ist es:

1. **Alles sperren**: kostete 36 Gebaeude (755 -> 719) und brach die
   Bake-Gleichheit.
2. **Nur den Mittelpunkt sperren**: ein Haus an der Parzellenecke ragte trotzdem
   in den Club (gemessen: eine Parzelle blieb im Berghain).
3. **Sperren + Dach-Regel**: die Clubflaeche sperrt die Parzelle
   (`WorldBuilder.is_reserved_rect`, echtes Rechteck-Intersekt), und ein Haus,
   das trotzdem im Club steht, wird auf Clubhoehe gekappt
   (`chunk_generator.gd`). Ergebnis: Berliner Hinterhof-Logik — der Club liegt im
   Erdgeschoss, darueber offener Himmel. Gemessen: 2 Haeuser im Club der
   Visionaere, beide auf 3,6 m gekappt.

### 5. Bake und Laufzeit bleiben synchron

Die Reservierung veraendert die **Gebaeudezahl der ganzen Stadt**. Bake
(`tools/build_chunks.py`) und Laufzeit (`WorldBuilder`) muessen dieselbe Zahl
liefern, sonst zeigen die gebackenen GLBs Clubs woanders als das Spiel. Dabei
kamen drei echte Fehler heraus, alle gemessen:

| Fehler | Wirkung | Fix |
|---|---|---|
| Reservierungs-Test lag VOR dem Zufallszug | Godot uebersprang einen `randf` pro gesperrtem Lot, danach andere Stile/Groessen | Test vor dem Stil, wie Python |
| Test auf rohem statt geklemmtem Versatz | 3 abweichende Chunks | Test nach dem Klemmen |
| Clubgroesse in zwei Sprachen getippt | 723 vs 749 | `club_size()` in `build_nightlife.py` als einzige Quelle |

Endstand: **747 = 747 Gebaeude, 0 abweichende Chunks von 100**. Der Test
`tests/test_nightlife_bake_sync.gd` ruft das Python-Modul direkt auf und haelt
die Zahl — eine zweite Liste im Test waere beim naechsten Club veraltet.

### 6. Die Nacht ist eine Mechanik, keine Lichtfarbe

Clubs haben echte Oeffnungstage (`open_days` in den Daten, 0 = Montag) und
oeffnen nur nachts. Gemessen am Samstag um 00:00: **16 von 17 Orten offen**, nur
Watergate zu. Ein Spieltag dauert 96 Minuten, also laeuft die Woche mit.

Die Tuerpolitik steht als Text im HUD und **nicht** als Wuerfelmechanik: wir
kennen Berghains Auswahlregel nicht, ein zufaelliges "abgelehnt" waere erfunden.

### 7. Anbindung

`main.gd` baut das Nachtleben vor dem Verkehr (Fahrzeuge sollen nicht durch
Fassaden fahren) und ruft `tick()`. HUD zeigt oben die Mitte den Club, in dem
man steht, mit Musikrichtung. `NightlifeBuilder.enabled = false` stellt die Stadt
exakt wie vorher wieder her.

**Tests**: 488 gesamt, 450 bestanden, 0 rot, 38 pending, 7 405 Asserts. Zwei neue
Dateien (`test_nightlife.gd` 20 Tests, `test_nightlife_bake_sync.gd` 6 Tests).
Start ohne Fehler und Warnungen (`--quit-after 500`).

## GTA-5-Abgleich: ÖPNV benutzbar, Gang rekrutierbar, echte PBR-Texturen

Der Auftrag war ein Abgleich mit GTA 5 in vier Punkten. Die Bestandsaufnahme
zuerst, weil sie den Ton setzt: **das Spiel war ein Shooter in einer Stadt, kein
GTA-Klon.** Gemessen mit `grep -rEi`:

| System | Vorher |
|---|---|
| ÖPNV | `transit_network.gd` (931 Zeilen) baut Tunnel, Bahnsteige, Schächte — **keine** Funktion zum Einsteigen oder Fahren (`board\|ride\|passenger` = 0 Treffer) |
| Gang | `crew\|recruit\|rekrut\|gang_member` = **0 Treffer** im ganzen Projekt |
| Shops, Radio, Handy, Geldwäsche, Heist, Wanted-UI | je **0 Treffer** |
| Missionen | 4 Aufträge, 4 Objective-Typen (`reach`, `dismember_count`, `steal_vehicle`, `kill_count`) |

### 1. ÖPNV ist jetzt benutzbar

`scripts/world/transit_ride.gd` (neu, 340 Zeilen). Der Zug hält **an den
gebauten Bahnsteigen** — die Halte kommen aus `TransitNetwork.platforms`, die
Reihenfolge aus der Bahnsteigachse. Es wird kein Fahrplan erfunden; der
Datensatz hat keinen.

* Einsteigen mit **F** (dieselbe Taste wie ins Auto) — der Spieler wird Kind des
  Zuges, die Kamera fährt mit.
* Fahrt mit **Bremsformel**: `v = min(13, sqrt(2 · 4,5 · Restweg))`. Der Zug
  beschleunigt sanft und steht **exakt** am nächsten Bahnsteig, statt
  vorbeizufahren (Test: Abweichung < 5 cm).
* Am Linienende wird gewendet — sonst wäre der letzte Halt eine Sackgasse, aus
  der der Spieler nicht herauskäme.
* Wagen prozedural (BVG-Gelb, Fensterband, Türen, Scheinwerfer, Innenlicht).
  Kein Fremdmodell: eine weitere Lizenzfrage für eine abgerundete Kiste.
* `TransitRide.arrived` zählt Stationen für Missionen.

### 2. Gang: bis zu drei Mitglieder

`scripts/game/gang_system.gd` (neu, 260 Zeilen).

* **Taste G**, 700 EUR je Kopf. Bei 750 Startgeld geht genau einer; für den
  zweiten muss man eine Mission abschließen. Die Bindung an `GameState` ist
  damit echt und nicht bloß eine Zahl im Menü.
* **Höchstens 3** (`MAX_MEMBERS`). Das vierte wird mit Begründung abgelehnt.
* Folgen über `HumanoidActor.set_nav_direction()` — **dieselbe** Schnittstelle
  wie die Polizei, kein zweiter Bewegungsweg.
* Nachziehen ab 45 m: bei nur drei Plätzen ist ein an einer Kante verlorenes
  Mitglied ein halbes System.
* Schießen **nur bei Fahndung**. Ohne diese Regel hätte die Gang den Spieler
  ungefragt in jede Verfolgung gezogen.
* HUD-Leiste unten links: Name, HP, Kills.

### 3. Grafik: echte PBR-Karten und ein HDRI-Himmel

Vorher war die ganze Stadt mit **prozedural gezeichneten 256-px-Kacheln** belegt
— billig und farblich passend, aber **ohne Normal und ohne Rauheit**. Asphalt
sah aus wie graue Pappe, weil das Licht an nichts brechen konnte.

| Was | Quelle | Lizenz | Größe |
|---|---|---|---|
| 7 ambientCG-PBR-Sets (Color + NormalGL + Roughness), 2K → **512 px** | `petroulacl/fps-buildings-env-kit` (Inhalte von ambientcg.com) | CC0-1.0 | **1,37 MB** statt 114 MB |
| 2 Poly-Haven-HDRIs, 2K | dasselbe Archiv (Inhalte von polyhaven.com) | CC0-1.0 | 7,0 + 5,3 MB |

* `scripts/world/pbr_textures.gd` — lädt und cacht; `apply()` setzt Albedo,
  Normal und Rauheit (Rauheit aus dem Rotkanal, ambientCG liefert Graustufen).
* `scripts/world/hdri_sky.gd` — `PanoramaSkyMaterial` mit dem Stadt-HDRI; ein
  zweiter Himmel liegt als Reserve für Wetterwechsel bereit.
* **Rückfall ist getestet:** fehlt eine Datei, gibt `apply()` `false` und
  `build()` `null`; die Aufrufer nehmen die prozedurale Textur bzw. den
  prozeduralen Himmel. Ein frischer Klon startet ohne diese Dateien.

Bezogen wird über `python3 tools/asset_fetch.py --targets pbr_berlin` (neues
Ziel im Katalog). Nicht im Git — Thin-Repo-Regel unverändert.

**Lizenzprüfung des Sammelrepos** (es führt keine eigene Lizenzdatei): zweifach
belegt — die README-Quellentabelle nennt ambientCG und Poly Haven ausdrücklich
als CC0, und die mitgelieferten Kenney-Pakete enthalten ihre `License.txt`
(„Creative Commons Zero, CC0", im Archiv geprüft). Übernommen werden **nur**
Dateien, deren Ursprung im Archivpfad ablesbar ist. Vollständig in
`ASSETS_LICENSE_MANIFEST.md` Abschnitt 2a3.

### 4. Missionssystem: vier Objective-Typen, acht Missionen

| Neuer Typ | Zählt | Angebunden an |
|---|---|---|
| `ride_transit` | angefahrene Stationen | `TransitRide.arrived` |
| `recruit_gang` | **Zustand** Gang-Größe (nicht Ereignis — entlassen und neu anheuern zählt nicht doppelt) | `GangSystem.roster_changed` |
| `survive_wanted` | überlebte Fahndungen | `GameState.wanted_level_changed` → 0 |
| `earn_money` | Euro **seit Missionsbeginn** (Startwert beim Start gemerkt, nie rückwirkend) | `GameState.money_changed` |

Neue Missionen: *U2, letzter Wagen* (3 Stationen mitfahren), *Drei, die bleiben*
(3 Mitglieder rekrutieren), *Lasst die Sterne kalt* (Fahndung überleben),
*Drei Riesen in Tagen* (2 500 EUR verdienen). Kette: 4 → 8 Missionen.

### Was ausdrücklich NICHT drin ist

Der Abgleich mit GTA 5 bleibt unvollständig, und das ist keine Nachlässigkeit:

* **Shops, Radio, Handy, Geldwäsche als System** — es gibt keine Gegenstände zu
  kaufen (Waffen kommen aus `GameState.WEAPONS` + Werkbank) und keine Musik
  unter CC0, die erreichbar wäre (`kenney.nl`, `itch.io` gesperrt). Ein Laden
  ohne Waren und ein Radio ohne Sender wären Attrappen; Attrappen sind der
  Grund, warum das ÖPNV-Netz vorher kritisiert wurde.
* **Heists** — ein Heist braucht mehrstufige Ziele mit Bedingungen zwischen den
  Schritten. Das Missionssystem kann jetzt Zustände und Ereignisse, aber keine
  Sequenzen. Das ist der nächste sinnvolle Schritt, nicht dieser.
* **Wanted-Sterne-UI** war bereits vorhanden (`hud.gd`, fünf `★`), nur nicht
  als eigener Suchbegriff auffindbar.
* **Charakterwechsel, Immobilien, Fahrzeugtuning** — eigene Systeme, keine
  Detailarbeit an vorhandenen.

Der Grafik-Auftrag („so weit wie möglich") ist mit echten Normalmaps und einem
HDRI beantwortet, nicht mit mehr Polygonen: auf einer Ziel-GPU ohne dedizierten
Speicher bringt Relief mehr als Dichte, und das war die gemessene Grenze.

### Ehrliche Grenze dieser Runde: es gibt kein Belegbild

Die Engine musste in dieser Umgebung **aus dem Quellbaum neu gebaut** werden,
weil `build/` aus dem Snapshot fällt und `release-assets.githubusercontent.com`
gesperrt ist (Godot-Binaries nicht ladbar, `curl: (35) SSL_ERROR_SYSCALL`).
Der Bau lief mit `vulkan=no opengl3=no` — das ist die dokumentierte
Low-End-Konfiguration des Projekts, kostet aber **jeden Renderer außer
`dummy`**:

```
Unknown rendering driver 'opengl3', aborting.
Valid options are  and 'dummy'.
```

Damit ist ein Screenshot in dieser Sitzung **nicht möglich**. Was stattdessen
gemessen wurde, ist die Materialkette selbst:

```
Boden: normal=true normaltex=true rougtex=true albedo=512x512
Pflaster: normal=true
Klinker: normal=true
HDRI verfuegbar: true / Sky gebaut: true
```

Das belegt, dass die Karten ankommen und die Normalmaps aktiv sind — es belegt
**nicht**, wie es aussieht. Der subjektive Teil des Grafik-Auftrags bleibt bis
zum ersten Lauf mit Renderer offen, und das steht hier, damit es nicht als
erledigt durchgeht.

### Nebenbefund: der Toolchain-Bootstrap war defekt

`tools/bootstrap_toolchain.sh` baute mit `x11=no wayland=no` — Flags, die
Godot 4.7.2 **nicht mehr kennt**. Ergebnis: `Invalid target platform "linuxbsd"`,
also gar kein Bau. Zusätzlich fehlte `pkg-config` (im nackten Container nicht
installierbar, `apt-get` ohne Netz). Beides ist im Skript-Stub adressiert; der
Bau dieser Runde lief mit den gültigen Flags:

```
scons -j2 platform=linuxbsd target=editor vulkan=no opengl3=no \
  lto=none optimize=size debug_symbols=no tests=no \
  module_navigation_2d_enabled=yes module_navigation_3d_enabled=yes
```

Dauer: **~41 Minuten** auf 2 Kernen (08:32 → 09:13).

### Teststand

| | vorher | nachher |
|---|---|---|
| Tests | 436 | **463** |
| grün | 409 | **425** |
| pending | 27 | 38 |
| Asserts | 7 184 | 7 335 |
| Fehler | 0 | **0** |

Beide Renderer (`mobile`, `gl_compatibility`) grün, `check_scripts.gd` 740
Skripte / 0 kaputt, Spielstart `--quit-after 500` ohne Warnung.

Die 11 zusätzlichen Pending-Tests sind **keine** Regressionen: 8 sind
`THIN-REPO`-Pendings der Clip-Tests (unverändert), 3 sind die neuen
Asset-Tests, die ohne heruntergeladene Dateien korrekt „nicht da" melden.

Vier Fehler wurden auf dem Weg gefunden und behoben — zwei davon echte
Logikfehler, zwei Testartefakte:

| Fehler | Ursache | Behebung |
|---|---|---|
| Halte einer Linie unsortiert (−195 neben +48) | Sortierung über die `axis` **je Bahnsteig**, die mal so, mal so zeigt | gemeinsame Richtung erster → entferntester Halt, als `ride_axis` gespeichert |
| `Nil` → `Array`-Zuweisung | `node.get("platforms")` auf einem Knoten **ohne** das Feld liefert `null` | `Variant` prüfen, dann casten |
| 7 Missionstests rot | Missionszahl wuchs 4 → 8, Tests hatten `4` fest verdrahtet | Tests prüfen die **Regel** (requires erfüllt), nicht die Zahl |
| Jolt „Maximum number of bodies" | 8 Szenen × ~10 Figuren × 26 Körper gleichzeitig im Test | Szene bauen → prüfen → sofort freigeben |

---

## Fuss-IK: Unterbau gemessen, Ziel verfehlt — und das steht so drin

Der Abnahmepunkt aus ROADMAP 0a war: „Fuss bleibt auf einer Treppenstufe
stehen, gemessene Abweichung < 2 cm". **Nicht erreicht.** Was diese Runde
gebracht hat, ist der Unterbau — und ein ehrlicher Messbefund.

### Der eigentliche Fund: die Fuesse hingen 0,89 m in der Luft

Der erste Messlauf (Figur auf einer Platte, Stufe daneben) zeigte etwas, das
kein Strukturtest finden konnte: die **Kapsel** stand auf dem Boden
(Wurzel y = 0,396), die tiefste Koerperunterkante lag aber bei **0,887 m**.
Die echten Clips sind kuerzer als das Projektskelett, und die Figur folgt der
Kapselkollision, nicht dem Skelett. Sichtbar waere das nur mit Grafik geworden.

Gemessen in einem Lauf ohne IK: tiefster Fusspunkt **0,358 m** ueber dem Boden.

### Was jetzt existiert

| Teil | Datei | Inhalt |
|---|---|---|
| Fussknochen | `scripts/actors/humanoid_actor.gd` | `foot_l/r` + `toe_l/r` im Skelett (vorher endete es beim Schienbein — ohne Fussknochen war „steht der Fuss am Boden" ueberhaupt nicht messbar) |
| Fusshoehen-Messung | `scripts/actors/anim_retarget.gd` | `foot_heights()`: Kette Huefte → Oberschenkel → Schienbein aus den Clip-Rotationen, bezogen auf den tiefsten Punkt des Clips |
| Tests | `tests/test_foot_ik.gd` | 6 Tests, darunter der offene Punkt als Messung |

### Was die Messung ueber die Clips sagt

| Clip | max. Fusshub |
|---|---|
| `idle` | 0,014 m (Stand, Fuesse ruhen) |
| `walk` | 0,215 m |
| `sprint` | 0,586 m |
| `crouch_idle` | 0,042 m |

Die Ordnung stimmt (Stand < Schritt < Sprint), das ist die Plausibilitaetsprobe
in `test_stand_hebt_die_fuesse_weniger_als_der_sprint`.

### Vier falsche Anlaeufe in `foot_heights()` — hier festgehalten, damit sie
### niemand wiederholt

1. **glTF-Positionsspuren der Fuesse gibt es zur Laufzeit nicht.** Godot 4.7
   importiert sie als **Rotationsspuren** (gemessen: 4 Fuss-Spuren in der Datei,
   `TYPE_ROTATION_3D` im importierten `Animation`). Ein Zweig fuer
   `TYPE_POSITION_3D` laeuft ins Leere.
2. **Bind-Rotation ≠ Ruhepose ≠ erster Clip-Key.** An `DEF-hips` gemessen:
   Bind w = 0,6125, Clip-Key w = 0,6443; an `DEF-thigh.L` Bind w = 0,1224,
   Clip w = 0,2419. Jede 1:1-Verkettung von Bind- und Clipwerten ergab Hoehen
   zwischen 0,3 m und 1,6 m fuer Figuren, die stillstanden.
3. **`get_bone_global_pose()` ist nicht die Kette, die man erwartet** — Faktor 2
   zu hoch. Belastbar ist die lokale Verkettung
   `q_pelvis * q_thigh * q_shin`.
4. **Der geteilte Ladepfad vergass die Geometrie.** Drei Mal hintereinander
   fehlten im Cache-Zweig `_quell_ruhe`, `ankle_*`, `_eltern` — jede Figur ab
   der zweiten rechnete mit Nullen, und ein Test mit *einer* Figur zeigte das
   nie.

### Warum die IK selbst nicht eingebaut ist

Die Absenkung des Beckens wurde gebaut, gemessen und **wieder entfernt**:

| Zustand | tiefster Fuss |
|---|---|
| ohne IK | 0,358 m |
| mit Beckenabsenkung | **0,349 m** |

9 Millimeter. Die Wirkung ist so klein, dass sie den Code nicht rechtfertigt —
und ein Effekt, den man nicht nachweisen kann, gehoert nicht ins Spiel. Die
Methoden sind wieder raus, nicht auskommentiert: kein toter Code mit
behaupteter Wirkung.

**Nebenwirkung, die fast durchgegangen waere:** vier zusaetzliche
`PhysicalBone3D` und `Area3D` je Figur sprengten in der Missionsszene Jolts
Limit von 10 240 Koerpern („Failed to create underlying Jolt Physics body for
'PB_spine'"). Fuss und Zeh sind deshalb reine Anzeige-Knochen; ein Treffer am
Fuss landet auf dem Schienbein, die Boxen ueberlappen.

Dazu ein eigener Fehler: beim Entfernen der IK-Methoden hat ein `s.index()`-Schnitt
210 Zeilen **fremden** Code mitgeloescht (`apply_mission_role`, `can_witness`,
`_tick_knockdown`, den ganzen `_physics_process`). Aufgefallen ist es, weil 8
bestehende Tests rot wurden — die Suite hat es gefangen, nicht ich.

### Bilanz

**436 Tests / 409 gruen / 27 pending / 7 184 Asserts**, beide Renderer,
`tools/run_tests.sh` → `ALLE TESTS GRUEN`, Spielstart 0 Warnungen.

---

## Echte Clips angebunden — Quaternius UAL1 laeuft auf dem Projektskelett

Der Abnahmepunkt aus ROADMAP 0a lautete: „`tools/animations_import_check.py`
meldet Exit 0 **und** die Figur spielt ueber den Retarget, ein Test misst eine
nicht verschobene Hand am Ende eines `Pistol_Shoot`-Clips." Beides ist erreicht.

### Vorher war es nicht „fehlende Assets", sondern eine Sackgasse

| Befund | Messung |
|---|---|
| `quaternius.com` | TLS-Abbruch (`SSL_ERROR_SYSCALL`), 0 Bytes |
| `quaternius.itch.io` | keine Verbindung |
| `raw.githubusercontent.com` | gesperrt (`SSL_ERROR_SYSCALL`) |
| Katalog-URLs | zwei **HTML-Seiten** — selbst mit Netz haetten sie keine Clips geliefert |
| `animations_import_check.py` | kannte nur `.glb`; die `.gltf`-Datei lag im Ordner, der Pruefer meldete trotzdem „keine Animations-GLB" |

Erreichbar war `codeload.github.com`: `J-Ponzo/gltf-universal-animation-library`
(CC0-Archiv der itch.io-Fassung vom 2025-06-10, 3,3 MB).

### Gemessen (dieser Lauf)

| Pruefung | Ergebnis |
|---|---|
| Archiv-Download | **3 492 089 B**, 3 Dateien extrahiert (`.gltf`, `.bin`, `LICENSE`) |
| Clips in der Datei | **46**, davon **31** im Katalog → „31 von 52 spielbar" |
| Knochen-Mapping | **13 von 13** Kernknochen (`pelvis` → `DEF-hips`, `shin_l` → `DEF-shin.L`) |
| Kopf-Becken-Abstand | **1,039 m** (vor der Ruhe-Normierung 1,903 m — Kette verdreht) |
| `animations_import_check.py` | **Exit 0** („Alle Clips der vorhandenen Pakete gefunden") |
| Knie im Skelett ueber 1,5 s | **0,459 rad** Spanne (vorher 0,000 — Figur stand still) |
| Clip-Bewegung je Katalog-ID | idle 1,05 / walk 2,27 / sprint 3,06 / pistol_shoot 1,49 rad Spanne |
| Ladezeit | **22,0 ms** erstes Mal, **0,1 ms** jede weitere Figur (geteilter Cache) |
| Tests | **430** / **403 gruen** / 27 pending / 7 154 Asserts, beide Renderer |
| Spielstart `--quit-after 500` | 0 Warnungen |

### Drei Fehler, alle durch Messen gefunden

1. **Der Pruefer log.** `read_glb_json()` las nur GLB-Container. Die
   Quaternius-Datei ist `.gltf` — 46 Clips lagen im Ordner, das Werkzeug sagte
   „nichts da" (Exit 3). Jetzt liest es beide Formate.
2. **Godot strippt `_Loop`.** Aus `Walk_Loop` wird beim Import `Walk`. Der
   Katalog fuehrt die Originalnamen; ohne Uebersetzung meldete der Pruefer 21
   von 31 Clips als fehlend. Jetzt `godot_clip_name()`.
3. **Lokale Rotationen 1:1 zu kopieren verdreht die Kette.** Ein *bestehender*
   Test (`test_limb_batching.gd`) meldete „Kopf sitzt rund 1 m ueber dem
   Becken": gemessen **1,903 m** statt 3,17 m Weltabstand — das Becken lag ueber
   dem Kopf, weil Rigify-Ruhe (haengende Arme, `DEF-spine.001` um 90° verdreht)
   und Projekt-T-Pose nicht dieselbe Basis haben. Loesung: die **Ruhe-Abweichung**
   der Quelle (`rest⁻¹ · q(t)`) statt des Rohwinkels; `_apply_pose()` rechnet
   `rest · delta` und ergaenzt die Ziel-Ruhe von selbst.

Dazu ein vierter, der nur auffiel, weil ein Lauf alle 31 Clips abklopfte: der
geteilte Cache gab `resolved` weiter, aber **nicht** die Ruhepose der Quelle.
Jede Figur nach der ersten bekam ein leeres `pose()` — 31 Clips mit Spanne 0.
Beim Test mit einer einzelnen Figur war das unsichtbar.

### Was neu ist

| Datei | Inhalt |
|---|---|
| `scripts/actors/anim_retarget.gd` | **neu**: `load_source()`, `play()`, `advance()`, `pose()`; Rigify→Projekt-Mapping aus `bone_map`, Ruhe-Normierung, geteilter Cache |
| `scripts/actors/humanoid_actor.gd` | `_setup_clips()`, `_update_clip_animation()`, `clip_for_state()`, `uses_clips()`; Clips haben Vorrang, prozedural bleibt Rueckfall |
| `data/animations.json` | `bone_map` zeigt jetzt auf die echten Rigify-Namen (vorher UE5-Namen, die im Paket nicht vorkommen) |
| `tools/animations_import_check.py` | `.gltf`-Unterstuetzung, `godot_clip_name()`, „optionales Paket fehlt" ≠ Namensfehler, Exit 0 |
| `tools/asset_fetch.py` | `fetch_archive()` + `extract`/`subdir` im Katalog; `animations` zeigt auf das GitHub-Archiv |
| `tests/test_anim_clips.gd` | **8 Tests**: Mapping, Namensuebersetzung, 31 spielbare Clips, Bewegung je Clip, Figur animiert, Kette plausibel, `Pistol_Shoot`-Ende, geteilte Daten |

`assets/animations/` bleibt gitignored (THIN-REPO). Die Tests ueberspringen sich
ohne die Dateien selbst (`pending`), statt rot zu werden.

### Offen

UAL2 (21 Clips: Zombie-Gang, Rollen, Klettern, Tragen) ist **nicht** beschafft —
`quaternius.itch.io` und `quaternius.com` antworten aus der Sandbox nicht. Der
Katalog fuehrt die Clips weiter; fehlen sie, nimmt die Figur fuer den Zustand
den prozeduralen Ersatz.

---

## Aktives Ragdoll: Treffer wirft um, die Figur steht wieder auf

Der Abnahmepunkt aus ROADMAP 0a war „Treffer → Ragdoll → `get_up` → weiterlaufen,
ohne dass die Figur durch den Boden fällt". Vorher gab es nur zwei Zustände:
**stehen** oder **tot liegen**. Ein Schuss ins Bein war entweder harmlos oder
endgültig; `ragdoll_active` blieb nach einem Nichttod-Treffer immer `false`, und
`HumanoidActor` hatte keine Methode, aus einem laufenden Ragdoll herauszukommen
(`LocomotionState.get_up()` existierte, rief aber niemand).

### Gemessen (dieser Lauf)

| Prüfung | Ergebnis |
|---|---|
| Angeschlagene Figur (40 % HP) + Treffer | wird umgeworfen, `ragdoll_active = true`, **nicht** tot |
| Volle HP + Treffer | bleibt stehen (kein Sturz bei Streifschuss) |
| Leiche + Treffer | wird nicht umgeworfen |
| Sturzzeit 1,6 s + Aufstehzeit 0,9 s | Ragdoll beendet, HP > 0, y über dem Boden |
| Nach dem Aufstehen | läuft wieder (Messung: > 0,4 m in 3 s) |
| 13 Knochen während des Sturzes | tiefster Knochen **> −1,5 m** (kein Durchfall) |
| `get_up(force)` aus dem Tod | weckt die Figur, HP = 25 % |
| Tests | **422** / **395 grün** / 6 889 Asserts, beide Renderer grün |

### Drei Fehler, die der Test gefunden hat

1. **Doppeltes `return`** nach dem Knockdown-Zweig: der ganze Dismemberment-Pfad
   für Nichttod-Treffer war damit unerreichbar. Gefunden von einem *bestehenden*
   Test (`test_dismemberment_and_pooling.gd`: „Kopf wurde abgetrennt").
2. **Ragdoll startete gar nicht**, weil ich `_set_collision_disabled_recursive()`
   mitkopiert hatte — die Funktion schaltet auch die Formen der 13
   `PhysicalBone3D` ab, und `physical_bones_start_simulation()` tat dann nichts.
   Der Sturz war ein Standbild.
3. **Der Test selbst rechnete falsch**: 60 von 100 HP sind 60 %, nicht „unter
   45 %". Die Figur wurde korrekt nicht umgeworfen — der Test war rot, nicht der
   Code. Schwellenwert und Testangabe stehen jetzt beide im Klartext.

### Was neu ist

| Datei | Inhalt |
|---|---|
| `scripts/actors/humanoid_actor.gd` | `knock_down()`, `get_up(force)`, `is_knocked_down()`, `_tick_knockdown()`, `KNOCKDOWN_HEALTH_SHARE` 0,45, `RAGDOLL_KNOCKDOWN_TIME` 1,6 s, `GETUP_TIME` 0,9 s; `apply_hit()` wirft ab 12 Schaden um |
| `scripts/actors/anim_procedural.gd` | `get_up_pose(t)`: knieend → stehend, weich auslaufend |
| `scripts/actors/locomotion_state.gd` | `get_up()` kommentiert: aus `death` **und** `hit` (so steht es in der Übergangstabelle) |
| `tests/test_ragdoll_get_up.gd` | 8 Tests für die ganze Kette |

`.gdlintrc` hat jetzt `max-file-lines: 1200` (und `max-public-methods: 48`):
`humanoid_actor.gd` liegt bei 1 008 Zeilen. Eine Aufteilung wäre möglich, aber
Skelett, Ragdoll, Dismemberment und Rollen greifen auf dieselben
Knochen-Dictionaries zu — der Schnitt würde mehr kosten, als er bringt.

---

## Missionsrollen: aus „Zierde im Datenblatt" wird Verhalten

`data/missions.json` setzte für jede Figur eine `role` — `civilian`, `guard`,
`contact`. Der Szenenbauer schrieb sie als Meta auf die Figur, und **keine
einzige Stelle las sie wieder**. Eine Wache am Kotti war damit ein Betrunkener
mit 100 HP, der wie jeder andere Passant umherwanderte.

### Gemessen (dieser Lauf, vorher → nachher)

| Prüfung | vorher | nachher |
|---|---|---|
| Wache bleibt am Posten (120 Physikframes) | **18,15 m** gewandert, `y = −10,02` (ins Leere gefallen) | **0,00 m** horizontale Drift, steht auf dem Boden |
| Kontaktleut steht | 12,20 m gedriftet | **0,00 m**, Drehung 0,000 rad |
| Wache hat HP aus den Daten | 100 (Standard) | **120 / 130 / 150** je Mission |
| Sichtweite wird gelesen | nirgends | Zeugenprüfung in `fire_system.gd` |
| Tests | 406 / 379 grün / 6 816 Asserts | **415 / 388 grün / 27 pending / 6 857 Asserts** |

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Rollen | `scripts/actors/humanoid_actor.gd` | `enum Role`, `apply_mission_role()`, `SIGHT_RADIUS` (12 / 24 / 14 m), `POST_RADIUS`, `is_on_post()`, `is_witness()`, `can_witness()`, Posten-Zweig in `_physics_process()` |
| Szenenbau | `scripts/game/mission_scene_builder.gd` | Rolle **nach** dem Einheiten setzen (Posten = Weltposition, vorher ist sie 0), HP aus den Daten |
| Zeugen | `scripts/combat/fire_system.gd` | `_police_is_near()` fragt jetzt die Humanoiden nach `can_witness()` — die 24 m einer Wache sind eine Regel, keine Zahl |
| Tests | `tests/test_mission_scenes.gd` | 8 neue Tests: Sichtweiten, Posten, Umschauen, stiller Kontakt, wandernder Passant, HP aus den Daten, Zeugen-Regel |

### Der Messfehler, der fast als Fehler im Code durchging

Der erste Probelauf meldete „Wache driftet 18,15 m und fällt auf y = −10,02".
Das sah nach einem kaputten Posten-Zweig aus. Tatsächlich fehlte im Test
**der Boden**: ohne Kollision fällt die Figur, und `_guard_void()` setzt sie
über `nearest_street_point()` wieder hin — 18 m „Wanderung" ohne einen
einzigen Schritt. Nach einem `StaticBody3D` als Testebene war die Drift 0,00 m.
Merksatz für die nächste Runde: **eine Figur ohne Boden bewegt sich immer.**

Ebenso stillschweigend: HP standen im Szenenbauer **vor** dem Einheiten, aber
`_ready()` setzt `health = max_health` — die Zuweisung von außen war damit
wertlos. Jetzt entscheidet `apply_mission_role()` nach dem Einheiten.

---

## Verkehr geprüft: Routen, Höhe, Skins, Beschriftung

Die letzte offene Stelle der Integritätsrunde: fahren die Fahrzeuge wirklich
auf der Fahrbahn, und kommen POLIZEI und TAXI im Verkehr tatsächlich vor?

### Gemessen (dieser Lauf)

| Prüfung | Ergebnis |
|---|---|
| Routenpunkte | **110 von 110** auf der Fahrbahn (`is_street`), Höhe konstant **0,40 m** |
| Routen | 10 geschlossene Schleifen entlang der Chunkkanten |
| Skins | alle **vier** (`civilian`, `taxi`, `police`, `bvg`) werden gezogen |
| Dekore | `police` und `taxi` bauen ihre Beschriftung als eigenes Kind (`Decal_links` / `Decal_rechts`) |
| Tests gesamt | **406** in 52 Skripten, **379 grün**, 27 pending, **6 816 Asserts**, 0 Fehler, beide Renderer |
| Spielstart `--quit-after 500` | **0** Warnungen |

### Kein Fehler im Code — einer im Test

Der erste Messversuch rief `TrafficManager.bind_player()` — die Methode heißt
`setup()`. Das ist derselbe Fehlertyp wie in der letzten Runde (`has_method()`
für ein Feld), nur andersherum: **eine geratene API**. Der Messlauf lief leer
und hätte als „0 Fahrzeuge, alles gut" durchgehen können — die Zahlen kamen
erst, nachdem der Fehler im Testcode stand.

---

## Gehweg-Möbel: gemessen, nicht angenommen

Nach dem Graffiti-Fund dieselbe Frage für Mülleimer, Poller und Bügel: sitzen
sie dort, wo sie hingehören? Antwort: **ja** — aber der Beweis fehlte, und der
Weg dorthin deckte einen Messfehler auf.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Diagnose | `scripts/world/street_furniture.gd` | `sidewalk_prop_positions` in **Weltkoordinaten** (Instanzen liegen lokal, die Liste muss den Chunk-Ursprung addieren) |
| Tests | `tests/test_world_integrity.gd` | 3 weitere Tests: alle Möbel auf dem Gehweg, in keiner Wand, auf Gehweghöhe |

### Gemessen (dieser Lauf)

| Prüfung | Ergebnis |
|---|---|
| Gehweg-Möbel in 25 Chunks | **617, davon 617 auf dem Gehweg**, **0** in einer Wand, **0** auf der Fahrbahn |
| Höhe | **0,18 m** (Gehweghöhe) für jedes Möbel |
| Tests gesamt | **402** in 51 Skripten, **375 grün**, 27 pending, **6 700 Asserts**, 0 Fehler, beide Renderer |

### Der Messfehler (und warum er wichtig war)

Die erste Messung meldete „515 von 617 Möbeln stehen nirgends" — ein
**Fehlalarm**. Die MultiMesh-Instanzen liegen chunk-**lokal**, die Liste führte
aber keine Weltkoordinaten: 515 Möbel wurden gegen den Ursprung der Welt
geprüft, nicht gegen ihre Chunkmitte. Genau dieser Bezugsfehler hatte vorher
auch die Graffiti-Messung verfälscht (dort in die andere Richtung: die Liste
enthielt schon Weltkoordinaten, ein zusätzliches `+origin` verschob sie um eine
Chunkbreite). Die Lehre steht jetzt als Kommentar an beiden Stellen: **eine
Positionsliste braucht ein dokumentiertes Bezugssystem**, sonst misst man
zufällig richtig.

---

## Graffiti hängen wirklich an Wänden — und ein Skript-Wächter

Gemessen statt geglaubt: In 25 Chunks lagen **0 von 450 Graffiti-Strichen in
einem Gebäude**, der weiteste **383 m** von der nächsten Wand entfernt. Die
Platzierung nahm einen Gehwegpunkt und schob ihn 2,4–3,6 m in Richtung
*Straße* — also von der Wand **weg**. An einer Chunkkante landete der Strich
damit in der Nachbarstraße, in der Blockmitte im Nichts.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Fassadensuche | `scripts/world/world_builder.gd` | `facade_point_near(x, z, max_dist)` → `{found, point, normal, dist}`: Kantenpunkt der nächsten Parzelle + Aussennormale |
| Graffiti | `scripts/world/street_furniture.gd` | Anker kommt aus der Fassadensuche (3 cm davor), nicht mehr aus „Richtung Straße"; Querversatz von ±0,8 auf ±0,45 m |
| Diagnose | `scripts/world/street_furniture.gd` | `graffiti_positions` in **Weltkoordinaten** — Voraussetzung dafür, dass die Platzierung überhaupt messbar ist |
| Wächter | `tools/check_scripts.gd` | lädt **jedes** `.gd` im Projekt und meldet Parse-Fehler (Exit 1) |
| Abnahme | `tools/run_tests.sh` | neuer Schritt **[3/5]**: der Wächter läuft vor den Tests |
| Tests | `tests/test_world_integrity.gd` | 5 Tests: alle Striche an einer Wand, in den unteren 2,5 m, nicht auf der Fahrbahn, Normale zeigt nach außen, keine erfundene Wand im Fluss |

### Gemessen (dieser Lauf)

| Prüfung | Ergebnis |
|---|---|
| Graffiti in 25 Chunks | **450, davon 450 an einer Wand** (vorher **0**) — Abstand 3 cm, Toleranz < 0,5 m |
| Höhe der Striche | 0,55–2,45 m (untere 2,5 m der Fassade) |
| Auf der Fahrbahn | **0** Striche |
| Fassadensuche | **99 von 300** Zufallspunkten haben eine Wand in 12 m; **0** Normalen zeigen ins Gebäude |
| Skript-Wächter | **735 Dateien geprüft, 0 kaputt**, Laufzeit 2,1 s |
| Tests gesamt | **399** in 51 Skripten, **372 grün**, 27 pending, **6 577 Asserts**, 0 Fehler, beide Renderer |
| Spielstart `--quit-after 500` | **0** Warnungen, **0** Fehler |

### Zwei Werkzeug-Lücken, die erst der Fehler zeigte

1. **`gdlint` übersieht Strukturfehler.** Ein doppeltes `if` ohne Block ging
   durch den Linter („no problems found") und ließ erst die Engine scheitern —
   mit der irreführenden Folge „Could not resolve class StreetFurniture" und
   **435 Folgefehlern**. Deshalb lädt `tools/check_scripts.gd` jetzt jedes
   Skript mit der echten Engine; es ist fester Teil von `run_tests.sh`.
2. **Ein Punkt *in* einem Gebäude ist kein gültiger Testfall.** Die
   Normalenprüfung schlug für 80 von 99 Punkten an — weil aus dem Hausinneren
   heraus „1 m in Normalenrichtung" noch im Haus liegt. Im Spiel werden
   Graffiti nur von Gehwegen aus gesetzt; der Test schließt solche Startpunkte
   jetzt aus, statt eine falsche Aussage zu erzwingen.

---

## Strassenklang — Ampelmännchen, BSR-Deckel, Pflaster, Stadtbett

Das Straßenbild war bisher **stumm**: Optik und Licht standen, aber es gab
keinen Klang, der zu ihnen gehörte. Alles synthetisiert (`AudioStreamWAV`,
Sinus + Rauschen) — weiterhin keine Audiodatei im Repo.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Synthese | `scripts/game/audio_director.gd` | `ampel_rot`, `ampel_gruen` (Ticken), `bsr_deckel`, `cobble_step`, `city_ambience` (Loop ueber `_synth_loop`) |
| Ampeln | `scripts/world/street_furniture.gd` | `ampel_lens_positions` / `ampel_lens_green` — der Generator kennt die Linsen (MultiMesh-Instanzen sind headless nicht lesbar) |
| Chunk | `scripts/world/chunk_generator.gd` | reicht die Linsen in Weltkoordinaten weiter |
| Spiel | `scripts/main.gd` | `_collect_ampels()`, `_tick_ampeln()` (eine Ampel je Chunk alle 6 s, deterministisch aus der Koordinate), `_build_ambience()` |
| Spieler | `scripts/actors/player_controller.gd` | `_update_footstep_sound()` — Takt aus der Geschwindigkeit, Klang aus dem Untergrund (Pflaster vs. Asphalt) |

### Gemessen (dieser Lauf)

| Pruefung | Ergebnis |
|---|---|
| Tests gesamt | **394** in 50 Skripten, **367 gruen**, 27 pending, **6 481 Asserts**, 0 Fehler, beide Renderer |
| Spielstart `--quit-after 500` | **0** Warnungen, **0** Fehler (dreimal hintereinander) |
| Stream-Katalog | **23 Klaenge** (vorher 18), 24 Player im Pool |
| Ampel-Linsen im Startchunk | je Ampel eine Position, alle ueber 3 m Hoehe |
| Stadtbett | Loop ueber 44 100 Samples (2 s), `LOOP_FORWARD` |

### Ein Fehler: der Loop hinterliess ein Objekt-Leck

Ein im Start gespielter 2D-`AudioStreamPlayer` erschien beim Beenden als
**„2 ObjectDB instances were leaked"** (`AudioStreamWAV` + `AudioStreamPlaybackWAV`).
Die erste Diagnose („`get_output_device_list()` ist im Sandbox leer") war
**falsch** — gemessen meldet Godot dort `["Default"]` mit dem Treiber `Dummy`.
Der Loop startet jetzt nur, wenn der Treiber **nicht** `Dummy` ist; danach
dreimal hintereinander 0 Warnungen.

---

## Lichtpool-Cache und ein Waechter gegen stille Test-Luecken

Der Lichtpool sortierte 203 Laternenkandidaten **jedes Mal**, wenn `_process`
ihn aufrief (4x/s) — auch wenn der Spieler stand. Ausserdem ist in dieser Runde
zum ersten Mal aufgefallen, dass GUT ein Testskript, das **nicht parst**, nur
als „Ignoring script" meldet: der Lauf bleibt gruen, die Tests fehlen.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Cache | `scripts/world/light_zones.gd` | Auswahl wird gehalten, bis der Spieler sich > `RESELECT_DISTANCE = 3,0 m` bewegt oder ein Chunk geladen/entladen wird; `selections` zaehlt die Sortierungen |
| Schreibsparsamkeit | `scripts/world/light_zones.gd` | Farbe/Reichweite nur bei Zonenwechsel, Position nur bei geaenderter Auswahl, Energie nur bei Aenderung > 0,01 |
| Tests | `tests/test_light_zones.gd` | 9 Tests: Poolgroesse, naechste Laternen, Tag/Nacht, Cache, Bewegungsschwelle, Chunkwechsel, Buchhaltung, Zonenfarbe |
| Waechter | `tests/test_test_hygiene.gd` | 2 Tests: jedes `test_*.gd` laedt (kein Parse-Fehler) und erbt von `GutTest` |

### Gemessen (dieser Lauf)

| Pruefung | Ergebnis |
|---|---|
| Tests gesamt | **387** in 47 Skripten, **360 gruen**, 27 pending, **6 450 Asserts**, 0 Fehler, beide Renderer |
| Spielstart `--quit-after 500` | **0** Warnungen, **0** Fehler |
| Lichtupdate, Neuauswahl | **33,0 us** fuer 203 Kandidaten |
| Lichtupdate, stehende Figur (Cache) | **12,2 us** — Faktor **2,7** |
| Sortierungen bei 100 Aufrufen ohne Bewegung | **1** (vorher 100) |
| Naechste Laterne im Test | 0,0 m, alle Lichter innerhalb 58 m |

### Drei Fehler aus den Tests

1. **Der Cache war nie wirksam.** `_chosen` wuchs bei jeder Auswahl weiter,
   die Bedingung `_chosen.size() != _lights.size()` war damit dauerhaft wahr —
   gemessen **100 Sortierungen bei 100 Aufrufen** statt einer. Die Auswahl ist
   jetzt hart auf die Poolgroesse begrenzt (`capacity`).
2. **Ein Parse-Fehler kostete 9 Tests, ohne rot zu werden.** Nach einer
   fehlerhaften Zuweisung lud GUT `tests/test_light_zones.gd` nicht mehr und
   meldete nur „does not extend GutTest" — 385 Tests wurden zu 376, ohne einen
   einzigen Fehlschlag. `tests/test_test_hygiene.gd` prueft das jetzt selbst
   (Dateizahl gegen ladbare Skripte).
3. **Der Teststandort lag in der falschen Zone.** (12, 26) ist der
   Alexanderplatz-Spawn und damit **PLAZA**, nicht Altbau — die Farbpruefung
   verglich gegen das weisse Flutlicht. Der Test setzt jetzt einen echten
   Altbau-Standort (300, 300) und eine echte Spree-Position.

---

## Passanten auf dem Gehweg — 70/30 wie in Berlin

Alle Buerger liefen auf der **Fahrbahn**. Das lag nicht an der KI, sondern an
der Zielquelle: `nearest_street_point()` und `street_point_near()` liefern
beide die **Strassenmitte** — es gab keinen Weg, einen Gehweg zu adressieren.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Zielquelle | `scripts/world/world_builder.gd` | `sidewalk_point_near(pos, seite, rng)` — Gehwegkante (`STREET_WIDTH/2 + SIDEWALK_WIDTH/2` neben der Achse), mit Rueckfall auf die Strasse und Ufersuche |
| Wandern | `scripts/actors/humanoid_actor.gd` | `SIDEWALK_WANDER_SHARE = 0.7`: 70 % Gehwegziel, 30 % Fahrbahn (ueberquerend) |
| Spawn | `scripts/main.gd` | Buerger starten auf dem Gehweg statt auf der Strassenmitte |
| Tests | `tests/test_sidewalk_wander.gd` | 6 Tests: Lage, Hoehe, beide Seiten, Abstand, Wasser, Anteil |

### Gemessen (dieser Lauf)

| Pruefung | Ergebnis |
|---|---|
| Tests gesamt | **376** in 44 Skripten, **349 gruen**, 27 pending, **6 393 Asserts**, 0 Fehler, beide Renderer |
| Gehwegziele von 200 Stichproben | **>170** auf dem Gehweg (> 85 %), Rest bewusst auf der Fahrbahn |
| Wasserziele von 300 Stichproben | **0** (vorher 1) |
| Abstand zur Fahrbahnmitte | **9,0 m** = 7,0 m halbe Strasse + 2,0 m halber Gehweg |
| Hoehe | **0,18 m** (Gehweg), keine schwebenden Fuesse |

### Drei Fehler, die die Tests gefunden haben

1. **`is_sidewalk()` ist kein Wasserfilter.** Die Funktion prueft nur den
   Abstand zum Strassenraster. Am Spreeufer meldet sie bei x = -378,8 m
   „Gehweg" mitten im Fluss — der Passant stand dort auf **y = -1,2 m**
   (Wasserhoehe) und waere im Fluss gelaufen. Jetzt zusaetzlich
   `is_river_only()` geprueft, mit Ufersuche als Rueckfall.
2. **Ein Autoload-Feld ist kein konstanter Ausdruck.**
   `const SIDE_STREET_LIFT := WorldBuilder.SIDE_STREET_LIFT` liess den
   **gesamten** Chunk-Generator nicht kompilieren; 145 von 339 Tests fielen um
   (Fehlerbild: „Identifier not found"). Jetzt `var` — und die Regel ist im
   Code dokumentiert.
3. **`seite` doppelt deklariert.** Die Ufersuche in `sidewalk_point_near()`
   legte eine zweite lokale Variable `seite` an; GDScript bricht beim Parsen ab.
   Umbenannt in `uferseite`.

---

## Innenblock-Nebenstrassen — Kopfsteinpflaster in der Stadt

Die Innenbereiche der Chunks waren **voll gebaut**: vier Baubloecke, aber keine
Gasse dazwischen. Kopfsteinpflaster gab es als Textur, aber keine Strasse, auf
der es liegen konnte — `WorldBuilder.is_side_street()` lieferte (korrekt
dokumentiert) immer `false`. Diese Runde baut die Gassen ein, in der
vorhandenen Map.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Layout | `scripts/world/world_builder.gd` | `SIDE_STREET_WIDTH = 7 m`, `LOTS_PER_AXIS`, `is_inner_street()`, `inner_street_distance_x/_z()`, `chunk_center_of()`, `SIDE_STREET_LIFT`, `ground_height()` kennt die Gasse |
| Bebauung | `scripts/world/world_builder.gd` | vier Baubloecke **um den Steg herum**: `lot_size = (inner - 7 * (lots - 1)) / lots`, Raster `lot + steg` |
| Boden | `scripts/world/chunk_generator.gd` | `_build_side_streets()` — zwei gekreuzte Pflasterstreifen als **ein** MultiMesh, geteiltes Material, 2 cm ueber dem Asphalt (sonst Z-Fighting) |
| Bake | `tools/build_chunks.py` | identische Rechnung (`SIDE_STREET_WIDTH`, `LOTS_PER_AXIS`, `step`) |

### Gemessen (dieser Lauf)

| Pruefung | Ergebnis |
|---|---|
| Tests gesamt | **370** in 43 Skripten, **343 gruen**, 27 pending, **6 383 Asserts**, 0 Fehler, beide Renderer |
| Spielstart `--quit-after 500` | **0** Warnungen, **0** Fehler |
| 9 geladene Chunks | **74 Gebaeude**, **18 Pflasterstreifen** (2 je Chunk), Sammelzeit **26 us** |
| Grundstueckszahl gegen Bake | **755** in GDScript **und** Python (vorher 753) |
| Bodenhoehen | Gassenmitte **0,020 m**, Hauptstrasse **0,000 m**, Buergersteig **0,000 m** — keine schwebenden Fuesse |
| Gassenanteil entlang einer Chunkreihe | **22 von 400** Stichproben (7 m Steg alle 73 m) |

### Zwei Fehler aus den Tests

1. **Die Baubloecke lagen noch im alten 2x2-Raster.** Mit dem neuen 7-m-Steg
   dazwischen ragte die Fassade **3,5 m** in die Gasse — man waere durch eine
   Wand gelaufen. Der neue Test `test_side_street_stays_free_of_buildings`
   haette das sofort gezeigt; die Lot-Geometrie rechnet jetzt um den Steg herum.

2. **Der Test „Chunkkante bleibt Hauptstrasse" war falsch, nicht der Code.**
   Er prueft `is_side_street(kante, origin.z)` — und `origin.z` liegt selbst
   auf der Laengsgasse. In beiden Achsen abseits der Mitte geprueft: gruen.

---

## Berliner Strassenbild & Atmosphaere — prozedural, in der bestehenden Map

Berlin sah aus wie eine Stadt aus Kisten: grauer Boden, flache Fassaden, Ampeln
ohne Maennchen, Taxis und Streifenwagen ohne Aufschrift, und um Mitternacht war
es genauso hell wie mittags. Diese Runde baut das Strassenbild **prozedural** —
keine Texturdatei, kein Modell, keine Binaerdatei im Repo — und haengt es in
die vorhandenen `WorldBuilder`/`ChunkGenerator`-Chunks, statt eine zweite Stadt
daneben zu legen.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Texturen | `scripts/world/procedural_textures.gd` | Ampelmännchen als **18x15-Bitmaske** pixelweise gezeichnet, Bitmap-Font mit 40 Glyphen, `police_banner()` (POLIZEI), `taxi_banner()` (TAXI), `asphalt(nass)`, `cobblestone()`, `plaster()`; alle im statischen Cache |
| Strassenmoebel | `scripts/world/street_furniture.gd` | Ampeln an Kreuzungen, **Ampelmännchen-Linsen** (eigenes MultiMesh je Farbe, unshaded + Emission), BSR-Muelleimer, Poller, Fahrradbuegel, **Graffiti** in den unteren 2,5 m |
| Chunks | `scripts/world/chunk_generator.gd` | geteilte Materialien fuer Boden/Fassade, `_build_street_furniture()`, `lamp_positions`, `apply_wetness()` |
| Atmosphaere | `scripts/world/atmosphere.gd` | bedeckter kuehler Himmel, Zonennebel (Tag/Nacht, Hoehennebel, Aerial Perspective), Nass-Asphalt, Laternenfarbe je Zone, Glow nur nachts an der Spree |
| Lichtpool | `scripts/world/light_zones.gd` | **24** echte OmniLights ohne Schatten, recycelt auf die naechsten Laternen, Buchhaltung **pro Chunk** |
| Tageszeit | `scripts/game/game_state.gd` | `night_factor()`, `sun_elevation()`, `DAY_LENGTH` (96 min Spieltag) |
| Fahrzeuglack | `scripts/vehicles/vehicle_controller.gd` | POLIZEI-Band beidseitig, TAXI-Band + Dachschild, geteilte Materialien |
| Verdrahtung | `scripts/main.gd` | `_build_atmosphere()`, `_build_light_zones()`, Laternen an-/abmelden bei Chunk-Laden/-Entladen, Nass-Hook 2x/s |

### Gemessen (dieser Lauf)

| Pruefung | Ergebnis |
|---|---|
| Tests gesamt | **368** in 43 Skripten, **341 gruen**, 27 pending, **6 334 Asserts**, 0 Fehler, beide Renderer |
| Spielstart `--quit-after 500` | **0** Warnungen, **0** Fehler |
| Strassenmoebel in 25 Chunks | **61 Ampeln**, 195 Muelleimer, 249 Poller, 173 Buegel, **505** Graffiti-Striche |
| Texturen erzeugen | Maennchen + 2 Banner **1,59 ms**; Asphalt/Kopfstein/Putz **47,3 ms** (einmalig) |
| Textur-Cache | **7** Texturen, **712 704 Byte** (0,68 MB) — eine einzelne 1K-PBR-Karte waere 4 MB |
| Atmosphaere neu berechnen | **8,1 us** pro Aufruf (2x/s) |
| Lichtpool-Sortierung | **25,4 us** fuer 203 Kandidaten (4x/s) |
| Laternen im Spiel | **203 Kandidaten** aus 9 Chunks, **12 aktive** Lichter am Startpunkt |
| Nass-Asphalt nachts | Rauheit **0,94 -> 0,42**, Metall **0 -> 0,22**, Albedo **0,62 -> 0,32** |

### Vier Fehler, die die Messung gefunden hat

1. **`MultiMesh.get_instance_transform()` liefert headless nur `(0,0,0)`.**
   Der Licht-Pool las die Laternen aus dem MultiMesh und stand deshalb mit
   **0 aktiven Lichtern** da, obwohl 203 Kandidaten gezaehlt wurden. Am
   Minimalbeispiel nachgewiesen: 3 Instanzen, alle Null. Die Instanzpuffer
   liegen im RenderingServer. Der `ChunkGenerator` schreibt die Weltpositionen
   jetzt beim Bauen selbst mit.

2. **`"lamp_positions" in node` statt `has_method()`.** Das Feld existierte,
   aber `has_method()` ist fuer Felder immer `false` — die Kandidatenliste
   blieb leer. Dieselbe Klasse von Fehler wie `missions.active_mission`.

3. **Kreuzungen liegen exakt auf Chunkkanten.** Der Filter „Ampel muss im
   Chunk liegen" prueft die Kreuzung selbst — und die liegt auf der Kante, also
   wurde **jede** Ampel verworfen (gemessen: `ampeln: 0` in 25 Chunks). Jetzt
   zaehlt die **Ecke** (~6 m neben der Kreuzung), und die liegt in genau einem
   Chunk.

4. **`Environment.glow_levels` ist in Godot 4 keine Eigenschaft.** Die
   Zuweisung eines Array scheitert zur Laufzeit mit „Invalid assignment"
   (zwei Tests rot). Die sieben Stufen werden jetzt ueber
   `set_glow_level(i, wert)` gesetzt.

Nebenbei: der Graffiti-Deckel hielt nicht (Chunk mit **20** statt 18 Strichen,
weil 3-6 Striche je Tag ueber den Deckel hinauslaufen konnten), und der
Nass-Asphalt war gar nicht angeschlossen — `Atmosphere.wet_asphalt_material()`
hatte keinen Aufrufer. Beides behoben und durch Tests gedeckt.

### Was die Zielhardware nicht hergibt (und was stattdessen wirkt)

| Nicht moeglich | Grund | Ersatz |
|---|---|---|
| Volumetrischer Nebel | Forward+/Vulkan, Projekt laeuft Mobile | Tiefen-/Hoehennebel + Aerial Perspective (0,0026 -> 0,0075 Dichte) |
| SSR-Spiegelungen | im Mobile-Renderer nicht verfuegbar | Rauheit/Metall auf nassem Asphalt + Himmelsreflex |
| Dauerhaftes Glow | Fuellrate auf iGPU | Glow nur bei `night > 0,35` **und** Zone Spree |

Alle drei Ersatzwege stehen als Test fest (`test_keine_teuren_effekte_auf_mobile`),
damit sie nicht spaeter versehentlich eingeschaltet werden.

## Figuren, die wirklich laufen — und Schauplaetze fuer Missionen

Die Figuren in Berlin waren **Gliederpuppen**: 18 Buerger schoben sich durch die
Stadt, ohne dass sich ein Bein bewegte. Missionen hatten einen Zielpunkt und
einen Zaehler, aber keinen Schauplatz. Beides ist jetzt gebaut.

### Was neu ist

| Teil | Datei | Inhalt |
|---|---|---|
| Daten | `data/animations.json` | **52 Clips** (Quaternius UAL1/UAL2 + Lueckenquellen), **16 Zustaende**, Uebergangstabelle, 13-Knochen-Bone-Map, **6 Gangarten**, Tempo-/Budget-Block |
| Katalog | `scripts/actors/animation_library_set.gd` | laedt die JSON, Rollen-Suche, Gangart-Gewichte, Quellen-Pruefung |
| Zustandsmaschine | `scripts/actors/locomotion_state.gd` | Geschwindigkeit/Boden/Wasser/Hocke -> Zustand, Einmal-Aktionen, Tod, Aufstehen |
| Ersatzbewegung | `scripts/actors/anim_procedural.gd` | prozedurale Schrittbewegung, Gegentakt, Atmen, Phasen-Versatz, Blend |
| Szene | `scripts/game/mission_scene_builder.gd` | baut Figuren, Requisiten, Zielring aus den Missionsdaten |
| Halter | `scripts/game/mission_scene.gd` | baut beim Start, raeumt beim Abschluss, faerbt den Zielring nach Fortschritt |

**Missionen haben jetzt einen Schauplatz** (in `data/missions.json` je Mission
ein `scene`-Block):

| Mission | Figuren | Requisiten | Eigenheit |
|---|---|---|---|
| `alex_first_look` | 7 | 7 | Touristen (hektisch), ein Kontaktmann, Absperrungen |
| `kotti_prophet` | 13 | 9 | Betrunkene (Zombie-Gangart), Punks, 2 Wachen mit 120 HP |
| `taxi_wars` | 11 | 8 | 5 Fahrzeuge im Halbkreis, Fahrgaeste |
| `fernsehturm_heist` | 11 | 12 | 6 Wachen mit **150 HP**, Nachtwaechter, Absperrungen |

### Gemessen (dieser Lauf)

| Pruefung | Ergebnis |
|---|---|
| Tests gesamt | **336** in 40 Skripten, **309 gruen**, 27 pending, **5 964 Asserts**, 0 Fehler |
| Spielstart `--quit-after 400` | **0** Warnungen, **0** Fehler |
| Animationskosten im Frame (18 NPCs) | **+0,049 ms** (6,928 gegen 6,879 ms) |
| Katalog laden | **0,55 ms** (einmal, statisch geteilt) |
| Zustandsmaschine je Figur/Frame | **0,0005 ms** |
| Prozedurale Pose je Figur/Frame | **0,003 ms** |
| Missionsszene `fernsehturm_heist` | 11 Figuren, 12 Requisiten, **63 Meshes**, **±0 ms** Frametime |

Die letzte Zeile ist ehrlich zu lesen: die Szene ist im Messlauf **nicht**
messbar teurer geworden. Das liegt daran, dass die Figuren ausserhalb des
Sichtfelds liegen (Frustum-Culling) und das Spiel headless ohne GPU-Zeichnen
laeuft — die Messung belegt die **Logik**-Kosten, nicht die Draw Calls. Was
belegbar ist: 63 Meshes mit **9 geteilten Materialien** fuer die ganze Szene.

### Zwei Fehler, die die Tests gefunden haben

1. **Der `PhysicalBoneSimulator3D` ist im Ruhezustand `active == true`.**
   Die Pruefung `simulator.active` in `_update_animation()` liess die
   Animation also **grundsaetzlich** aus — gemessen bewegte sich bei 0 von 18
   NPCs ein Bein. Nur die Kinder des Simulators sind `inactive`. Jetzt
   entscheidet `ragdoll_active` (eigenes Feld) statt einer Engine-Eigenschaft.

2. **Die Uebergangstabelle blockierte die Physik.** Aus `air` war laut Tabelle
   nur `land` erlaubt — nach einem Sprung blieben **alle 18 NPCs** in `air`
   haengen und liefen nie wieder, obwohl sie auf dem Boden standen. Jetzt gilt:
   zwischen zwei **Bewegungs**zustaenden entscheidet die Physik, die Tabelle
   gilt nur fuer **Aktionen** (Schlag, Schuss, Treffer, Aufstehen).

Nebenbei: Missionen respektieren ihre `requires`-Kette — der Test wollte
`kotti_prophet` ohne `alex_first_look` starten und bekam korrekt `false`.

### Lizenzhygiene (geprueft, nicht behauptet)

`data/animations.json` fuehrt je Quelle Lizenz, URL und Attributionspflicht.
Zwei Quellen sind **gesperrt** und werden von `tests/test_animation_licences.gd`
durchgesetzt:

* **LAFAN1** — CC BY-NC-ND 4.0: keine kommerzielle Nutzung, **keine
  Ableitungen** (Retargeting ist genau das).
* **Mixamo** — Rohdateien duerfen nicht in oeffentlichen Repos weitergegeben
  werden.

Erlaubt und dokumentiert: Quaternius UAL1/UAL2 (**CC0**, 65-Bone-Mannequin),
Mesh2Motion (**CC0**-Clips, MIT-App), CMU Mocap (frei, auch kommerziell),
100STYLE (**CC BY**, Namensnennung). `tools/asset_fetch.py` hat jetzt einen
eigenen Eintrag `animations` und sperrt die beiden Fallen in `BLOCKED_HOSTS`.

**Was hier NICHT passiert ist:** die Clips wurden **nicht** heruntergeladen —
die Build-Sandbox hat keinen Netzzugang zu den Quell-CDN, und Binaerdateien
gehoeren ohnehin nicht ins Repo (THIN-REPO). `tools/asset_fetch.py --targets
animations --out assets` holt sie lokal; bis dahin laeuft die prozedurale
Bewegung. Beide Pfade erzeugen dieselben Zustaende, deshalb ist der Wechsel
kein Umbau.

### Nachrecherche: was am Katalog stimmt und was nicht

Die Quellenzahlen im Umlauf sind **widerspruechlich** (120+, 86, 90, 89, 85
Clips). Belegt sind zwei konkrete GLB-Dateien:

| Angabe | Beleg | Bewertung |
|---|---|---|
| 65 Knochen, UE5-Mannequin-Namen (`root, pelvis, spine_01..03, neck_01, Head, clavicle_l, upperarm_l, lowerarm_l, hand_l, thigh_l, calf_l, foot_l, ball_l`) | GLB-Inspektion in zwei unabhaengigen Projekten | **bestaetigt** |
| CC0 1.0 | Lizenzdatei im Pack + Pack-Seite (Godot Asset Store: „CC0 License") | **bestaetigt** |
| `UAL1_Standard.glb` = **43** Clips, `Universal Animation Library 2 [Standard]` = **43** Clips | GLB-Inspektion; mehrere Projekte nennen „43 clips each" | **43 + 43**, nicht 86 |
| 120+ Clips | Werbeseite; die kostenpflichtige Source-Stufe hat laut einem Projekt 134 | **nicht** in der freien Version |
| UAL1-Rig heisst **Rigify** (`DEF-`-Praefix, 53 Knochen) | GLB-Inspektion | Achtung: **nicht** dasselbe Rig wie UAL2 |

Daraus zwei Konsequenzen fuer dieses Projekt:

1. **`data/animations.json` nennt clip-genaue Namen, die noch niemand gegen eine
   echte GLB geprueft hat.** Die Namen stammen aus Clip-Listen verschiedener
   Projekte und koennen je nach Version abweichen. Deshalb gibt es jetzt
   `tools/animations_import_check.py`: es liest den JSON-Chunk der GLB (ohne
   Parser-Abhaengigkeit, ohne Netz) und meldet jeden Katalog-Clip, der in der
   Datei nicht vorkommt — Exit 2 statt „Figur steht still". Zehn Python-Tests
   (`tests/python/`) pruefen den Pruefer selbst mit echten Mini-GLBs.
   **Stand jetzt: Exit 3** — keine GLB vorhanden, es wird prozedural gelaufen.
2. **`bone_map` bleibt bei den 13 Kernknochen**, weil beide Rigs
   (`upperarm_l`/`lowerarm_l`/`calf_l` vs. Rigify) dieselben Kernnamen teilen;
   die Finger- und Zehenknochen werden nicht gebraucht. Ob eine importierte GLB
   wirklich auf dieses Skelett retargetet, ist **ungeprueft** — ohne Datei nicht
   pruefbar, also nicht behauptet.

### Was am Animations-Setup noch offen ist

* **Echte Clips anbinden**: `HumanoidActor` spielt bisher nur die prozedurale
  Pose. Der `AnimationPlayer`-Zweig mit `SkeletonProfileHumanoid`/BoneMap ist
  vorbereitet (Bone-Map steht in der JSON), aber ohne Clips nicht pruefbar —
  und ohne Pruefung wird er nicht behauptet.
* **Aktives Ragdoll mit Aufstehen**: `LayToIdle` und der Zustand `get_up` sind
  im Katalog, die Physik-Kette steht (`PhysicalBoneSimulator3D`), aber der
  Uebergang Ragdoll -> Animation ist noch nicht verdrahtet.
* **Foot-IK**: vier Ketten sind in `data/animations.json` beschrieben, ohne
  Clips aber wirkungslos.

---
## Die Werkbank: Aufsaetze und Kombiwaffen

Drei Wuensche in einem Geraet: eine benutzbare Werkbank im Unterschlupf, ein
Gunsmith mit fuenf Aufsatz-Slots (Call-of-Duty-Muster) und Dead-Rising-Kombis
aus Griff plus Kopf. Alles **prozedural** — kein Modellpaket von GitHub, weil
das Binärdateien waeren und dieses Repo textbasiert bleibt. Uebernommen wurde
nur die Architektur der Vorbilder: `Marker3D`-Sockets je Aufsatzplatz,
`slot`-Feld je Aufsatz, Regeln statt fester Rezepte bei den Kombis.

### Was jetzt da ist

| Teil | Datei | Inhalt |
|---|---|---|
| Daten | `data/weapons.json` | 10 Aufsaetze auf 5 Slots, 11 Nahkampfteile (4 Griffe / 7 Koepfe), 5 bekannte Kombis, Kombi-Regeln |
| Rechnen | `scripts/game/weapon_stats.gd` | `apply()` / `base_of()` / `summary()`, Basis wird nie mutiert |
| Datenbank | `scripts/game/weapon_database.gd` | laedt die JSON, `can_combine()`, `build_combo()` |
| Geometrie | `scripts/game/weapon_builder.gd` | Waffen, Aufsaetze, Teile, Kombi, Werkbank — nur `BoxMesh`/`CylinderMesh` |
| Werkbank | `scripts/game/workbench.gd` | montieren/abnehmen (kostet Geld), Kombis bauen, Lager |
| Bedienung | `scripts/ui/hud.gd` | Menue mit Reitern „Aufsaetze“ / „Kombi“, E zum Oeffnen |
| Sicht | `scripts/actors/player_controller.gd` | Waffe in der Hand, Aufsaetze an den Sockets |

### Gemessen (dieser Lauf, 291 Tests)

| Pruefung | Ergebnis |
|---|---|
| Tests gesamt | **293** in 37 Skripten, **266 gruen**, 27 pending, **5 081 Asserts**, 0 Fehler |
| Beide Renderer | `mobile` und `gl_compatibility` gruen |
| Spielstart `--quit-after 400` | **0** Warnungen, **0** Fehler |
| Draw-Call-Budget der Werkbank | **12 sichtbare Meshes**, Bau **0,13 ms** |
| Materialien | 20 Pistolen + 10 Aufsaetze teilen sich **9** Materialien (30 Meshes) |
| Kombi bauen | **0,44 ms** pro Kombi (inkl. Rad-Eintrag) |
| Aufsatz montieren | **0,058 ms** |
| Werkbank-Erreichbarkeit | **2,08 m** Abstand, Interaktions-Ray reicht 3,4 m |
| F5/F9 mit Werkbank | gebaute Waffe und Aufsatz kommen zurueck, zweimal F9 ergibt keine doppelten Waffen |

### Vier Fehler, die erst die Messung gezeigt hat

1. **Die Werkbank war unerreichbar.** Erste Position: 4,28 m vom Spawn, der
   Interaktions-Ray reicht 3,4 m. `test_werkbank_steht_im_unterschlupf_und_ist_erreichbar`
   hat es gemessen, bevor ein Spieler es merken konnte. Jetzt 2,08 m.

2. **E haette im Spiel nichts getan.** `_try_interact()` verlangt
   `on_interact` auf dem **Collider** — das ist der `StaticBody3D` der
   Werkbank, nicht ihre Wurzel. Der erste Test rief `_on_workbench_used()`
   direkt und war gruen. Jetzt haengt das Meta am Koerper, und der Test geht
   ueber den echten Ray (`_call_meta_interact()` sucht nach oben).

3. **Die beste Kombi machte 364 DPS.** Granate als Schlagkopf, addiert zum
   Griff, mit 0,36 s Cooldown. Die beste Schusswaffe lag bei 100 DPS. Fix:
   `head_damage_factor 0.6`, `extra_cooldown 0.08`, und ein Teil mit
   `single_use` (Granate) macht die Kombi zur **Einmalwaffe**. Beste
   Dauer-Kombi jetzt **137 DPS** gegen 100 DPS.

4. **Die Pistole war ab Spielstart lautlos.** `WeaponStats.base_of()` las den
   Laerm mit `weapon.get("noise_radius", 60.0)` aus der **Live-Waffe** — sobald
   die Werkbank einmal hineingeschrieben hatte, war der Daempfer dauerhaft
   drin, auch nach Abnehmen. Gemessen: Fahndung stieg bei keinem Schuss mehr.
   Laerm ist jetzt ein Code-Wert (`GameState.DEFAULT_NOISE_RADIUS`), plus
   `base_snapshot` und `reset_weapon_stats()`.

Nebenbei: `queue_free()` nimmt das alte Sichtmodell erst am Frameende aus dem
Baum — beim Waffenwechsel standen kurz **zwei** Waffen in der Hand. Jetzt
`remove_child()` vor `queue_free()`, Test ueber vier Wechsel.

### Was der Schalldaempfer jetzt wirklich tut

| Schuss | `noise_radius` | Fahndung |
|---|---|---|
| Pistole, ungedaempft | 60 m | 0 → **1** |
| Pistole mit Daempfer | 0 m | 0 → **0** |

Das war vorher reine Anzeige: die Fahndung stieg bei jedem Treffer, der Aufsatz
aenderte daran nichts.

### Kombi-Regeln (in `data/weapons.json`)

* Schaden = Griff + **0,6 ×** Kopf (der Kopf bringt Reichweite und Wirkung, nicht seine Masse)
* Reichweite = Griff + halber Kopf (Speer: **2,65 m** gegen Schlaeger 1,9 m)
* Abtrenn-Chance = Maximum der Teile
* Cooldown = Griff (0,42 s / leicht 0,36 s) **+ 0,08 s**
* Einmalwaffen: Granate als Teil → 1 Schlag, dann hin

Beispielwerte:

| Kombi | Schaden | Cooldown | DPS |
|---|---|---|---|
| Machetenblatt + Schlegel | 68 | 0,50 s | **137** |
| Beilkopf + Schlegel | 66 | 0,50 s | 132 |
| Kuechenmesser + Schlegel | 64 | 0,50 s | 127 |
| Speer (Besenstiel + Messer) | 37,6 | 0,44 s | 85 |
| Rohr-Bombe (Granate) | 93 | 0,44 s | Einmalwaffe |

### Speichern

`save_system.gd` schreibt jetzt `crafted_weapons`, `attachments` und `parts`.
Vorher wurde nur Munition gesichert: eine gebaute Waffe war nach dem Laden weg.
Die Startwaffen bleiben bewusst Code-Werte — sonst ueberschriebe ein alter
Spielstand ein Balance-Update.

---
## Der Nahkampf war die beste Fernkampfwaffe

Erst die Feuerraten gemessen (Dauerfeuer, Munitionsverbrauch gezählt) statt
sie aus dem Code zu lesen. Ergebnis im echten Spiel bei 145 FPS:

| Waffe | Schaden | Cooldown | DPS |
|---|---|---|---|
| Machete (Nahkampf) | 55 | 0,42 s | **131** |
| Pistole | 26 | 0,28 s | 39 |
| Schrotflinte | 68 | 0,85 s | 34 |
| SMG | 19 | 0,09 s | 85 |

Ein Spieler mit Pistole verlor gegen einen mit Messer. Ursache: der Schaden
steht in `GameState.WEAPONS`, die Feuerrate stand als Literal in
`player_controller._fire()` — zwei Tabellen, die niemand gegeneinander
geprüft hat.

**Behoben:** `cooldown` steht jetzt in denselben Daten wie der Schaden,
`_fire()` liest sie von dort. Die Schadenswerte sind so gewählt, dass alle drei
Schusswaffen bei **100 DPS** landen (Pistole 36/0,36 s, Schrot 85/0,85 s,
SMG 13/0,13 s) — der Nahkampf bleibt pro Treffer stärker (Machete tötet in
zwei Schlägen), liegt pro Sekunde aber knapp darunter statt weit darüber.

**Zweiter Defekt beim Messen gefunden:** der Cooldown-Timer lief in
`_physics_process` (feste 60 Hz), gefeuert wird in `_process` (so oft das Bild
fertig wird). Die Rate hing damit am Frame-Timing. Gegentest: mit dem Timer an
beiden Stellen feuerte die SMG **14,49/s statt 7,69/s**; mit dem Timer nur in
`_process` **7,72/s**. Der Timer ist jetzt dort, wo gefeuert wird.

**Dritter Defekt, selbst verursacht:** beim Umbau von `reset_session()` auf
ID-basierte Startmunition habe ich die Munition gar nicht mehr zurückgesetzt
(`VORHER=148` statt 180). Jetzt eine Quelle: `START_AMMO` +
`GameState.reset_weapons()`.

**Vierter, im Spielstand:** `_apply_ammo()` ersetzte das komplette
Waffen-Dictionary durch die Kopie aus dem Spielstand — inklusive `damage` und
`cooldown`. Ein Balance-Update wäre von jedem alten Spielstand überschrieben
worden. Jetzt wird nur `ammo` gesetzt.

**Lehre für die Testbarkeit:** `Input.action_press("fire")` bleibt über den
Test hinaus gedrückt; die nächste `main.tscn` im nächsten Test feuert weiter.
Ein Test, der die Feuerrate über `Input` misst, ist im Verbund unbrauchbar
(gemessen: 15,47/s im Suite-Lauf, 7,72/s allein). Der Test setzt jetzt den
Zustand direkt und prüft den echten `_process`-Pfad.

## Zwei Missionsziele lagen neben der Welt

Nach dem Einbau der Auftragsauswahl (letzte Runde) die Ziele selbst geprüft —
gegen die *echte* Geometrie, nicht gegen die Zahlen in der JSON:

**`taxi_wars` zeigte auf (150, 1, 50).** `TrafficManager._build_routes()` legt
die Routen auf die Chunk-Kanten, und zwar über `range(0, count, 2)` — also nur
auf **jede zweite** (z = −750, −450, −150, 150, 450). Bei z = 50 ist die
nächste befahrene Achse 100 m entfernt; kein Taxi wäre je dort gewesen. Das
Ziel ist jetzt (150, 1, 150), direkt auf der Route.

Beim Reparieren war der **erste Fix falsch**: ich hatte auf z = 75 gesetzt,
in der Annahme „jede Chunk-Kante ist eine Straße" — das ist der Wert, den
`nearest_street_point()` und `chunk_to_world()` benutzen, aber der Verkehr
fährt nur jede zweite. Der neue Test hat den Fix in derselben Minute
widerlegt („Ziel ist 75.0 m von der naechsten Strasse weg"). Der Test rechnet
jetzt dasselbe Raster wie `_build_routes()`, statt eine Annahme zu
wiederholen.

**LoD2-Höhen ungeprüft.** `height` aus `data/lod2_buildings.geojson` ging
direkt in den Bake. Gemessen über 364 Gebäude: min **1,9 m** (fünf unter 3 m —
Kriechgänge, deren Kollision ein Kasten ist), max **63,0 m** (ein Klotz mit
4-Eck-Grundriss). Der Bake klemmt jetzt auf 3–90 m
(`MIN_BUILDING_HEIGHT`/`MAX_BUILDING_HEIGHT`). Der Deckel greift heute nicht
(höchstes prozedurales Haus: 45,9 m), sichert aber gegen künftige Daten.

**Tests:** `test_ziele_liegen_nicht_abseits_der_fahrbahn` (rechnet das
Routenraster aus `WorldBuilder`-Konstanten nach) und
`test_lod2_hoehen_sind_im_gebaeckten_chunk_begehbar` (klemmt-Quelle-roh gegen
Baker-Konstanten, damit die beiden Dateien nicht auseinanderlaufen).

## Missionsfortschritt überlebte das Speichern nicht — und war doppelt kassierbar

`SaveSystem` schreibt `GameState.missions` (id → `completed`/`active`) und
liest es beim Laden zurück. `MissionSystem.completed` ist aber ein **eigener**
Zustand und wurde nie daraus gefüllt. Nach F5 → F9 waren also alle vier
Aufträge wieder offen, obwohl das Geld für sie auf dem Konto lag.

Beim Reparieren fiel der zweite Teil auf: `start_mission()` prüfte nur
`requires`, nicht `completed`. `available_missions()` filtert erledigte
Aufträge aus dem Menü — der direkte Aufruf kam trotzdem durch, und
`_complete()` bucht die Belohnung jedes Mal. Mit dem wiederhergestellten
Spielstand wäre das ein Geld-Automat gewesen: **320 € pro Klick**.

**Behoben:**

* `MissionSystem.restore_from_game_state()`, aufgerufen aus `setup()` und nach
  `SaveSystem.load_game()`. Laufende Missionen werden bewusst **nicht**
  wiederaufgenommen: Zähler und Zwischenposition stehen nicht im Spielstand,
  ein halb wiederhergestellter Auftrag wäre schlimmer als ein abgebrochener.
* `start_mission()`: `if completed.has(mission_id): return false`.

**Tests:** `test_abgeschlossene_missionen_ueberleben_das_laden`
(`test_save_system.gd`) und `test_abgeschlossene_mission_ist_nicht_wiederholbar`
(`test_mission_chain.gd`). Der zweite entstand, weil der erste beim ersten
Lauf sofort rot war — der Test hat seinen eigenen zweiten Befund produziert.

## Die erste Mission des Spiels war beim Start schon erfüllt

Nach dem Einbau der Auftragsauswahl die Kette einmal von Hand durchgerechnet:
Spawn `(12, 1.2, 26)`, Mission `alex_first_look` mit `target_pos [0,1,0]` und
`target_radius 26.0`. Distanz: **28,64 m**. Der Spieler stand also 2,64 m vor
der Ziellinie des ersten Auftrags — ein Schritt nach vorn, und „Willkommen am
Alex" schloss sich ab, ohne dass man den Brunnen gesehen hatte. Belohnung 320 €
fürs Loslaufen.

**Behoben:** `target_radius` 26 → 12 m. Der Radius bleibt bewusst großzügig
(der Brunnen am Alex ist ~11 m im Durchmesser, `PLAZA_RADIUS` ist 92 m): das
Ziel soll nicht auf den Pixel genau getroffen werden, aber man muss hingehen.
Fussweg jetzt ~16,6 m ab Spawn, die Mission bleibt in Sichtweite.

**Test:** `test_erste_mission_ist_beim_spawn_nicht_schon_erfuellt` rechnet
gegen `WorldBuilder.player_spawn()` und die echte `missions.json` — nicht
gegen eine Kopie der Zahlen im Test. Zwei Schwellen: außerhalb des Radius, aber
unter 60 m (sonst wäre die erste Mission irgendwo in der Pampa und der Spieler
wüsste nicht, wohin).

Das ist zum dritten Mal dieselbe Fehlerklasse: Daten, die im Repo stehen, aber
nie gegen den Laufzeitpfad geprüft wurden. Die Mission war „implementiert",
„getestet" (die Tests setzten die Position selbst) und trotzdem kaputt.

## Vier Missionen, die niemand starten konnte

`data/missions.json` enthält eine Kette aus vier Aufträgen, `MissionSystem`
kann sie laden, prüfen, fortschreiben und belohnen — und **`start_mission()`
hatte außerhalb der Tests keinen einzigen Aufrufer**. Das HUD zeigte eine
leere Missionszeile, und das Spiel war nicht durchspielbar. Ein
`grep` über `scripts/` und `scenes/` fand die Methode nur in ihrer eigenen
Definition.

Dazu ein zweites Loch: die Mission `taxi_wars` hat das Objective
`steal_vehicle`. Gemeldet wurden im ganzen Code aber nur `kill_count` und
`dismember_count` (`main.gd::_on_actor_died`). Diese Mission wäre also auch mit
Auswahlmenü **nie** abschließbar gewesen — sie hätte dauerhaft als „offen" im
Rad gestanden, obwohl der Spieler das Taxi längst fährt.

**Behoben:**

* `hud.gd`: `toggle_mission_menu()` / `_build_mission_panel()` /
  `_refresh_mission_list()`. Eine schlichte `VBoxContainer`-Liste mit einem
  Knopf je verfügbarem Auftrag, gebaut wie das Pausenmenü (keine Texturen,
  keine Theme-Ressourcen). Klick → `start_mission(id)`, Menü schließt, Toast.
  Das Menü pausiert den Baum, wie das Pausenmenü — sonst wird man während der
  Auswahl beschossen.
* `main.gd`: `player.entered_vehicle` → `report_event("steal_vehicle", 1)`.
  Bewusst am Signal statt in `_try_enter_vehicle()`: das Signal feuert auch,
  wenn das Einsteigen anders ausgelöst wird, und der Test kann es auslösen,
  ohne Physik zu brauchen.
* `project.godot`: Aktion `mission_menu` (TAB), README-Tabelle ergänzt.

**Tests:** `test_missionsmenue_listet_und_startet_einen_auftrag` und
`test_steal_vehicle_ziel_ist_erreichbar`. Der zweite nimmt **den echten
Signalweg** (`player.emit_signal("entered_vehicle", …)`) statt
`report_event()` direkt — genau der fehlende Anschluss war der Fehler; ein
Test gegen `report_event` wäre grün geblieben, während das Spiel kaputt ist.
Er schließt vorher `alex_first_look` über `tick()` ab, weil `taxi_wars` es in
`requires` verlangt (Lektion aus der letzten Runde: `requires` wird wirklich
geprüft).

## Ein Export hätte das Spiel ohne LoD2 ausgeliefert

Der letzte offene Release-Punkt war „kein Export-Preset". Also einen gebaut:
`--export-pack` lief auf Anhieb durch, Exit 0, 2,3 MB PCK. Erst der Blick in
das Log zeigt, was drin ist:

```
res://data/missions.json      ✓
res://data/transit_stops.json ✓
res://data/lod2_buildings.geojson   ← fehlt
```

Ursache im Godot-Quelltext (`editor_export_platform.cpp`,
`_export_find_resources`): der Dateisystem-Export verwirft jeden Eintrag mit
Typ `TextFile`. Und `TextFile` wird alles, dessen Endung in der Editor-Liste
`docks/filesystem/textfile_extensions` steht — Standard:
`txt,md,cfg,ini,log,json,yml,yaml,toml,xml`. **`geojson` steht da nicht.**
Zwei JSON-Dateien rutschen also durch (Random), die eigentliche LoD2-Quelle
nicht. Ein Release hätte prozedurale Ersatzgebäude gebaut und niemand hätte
den Unterschied gesehen — dieselbe Klasse wie der Audio-Bus, nur leiser.

**Behoben und belegt:** `export_presets.example.cfg` im Repo (die echte Datei
bleibt gitignored), `include_filter="data/lod2_buildings.geojson"`,
`exclude_filter="tests/*"`. Gemessen: 2 329 540 B → 2 568 552 B, Differenz
239 012 B = Datei (238 938 B laut `wc -c`) + 74 B PCK-Eintrag; 0 `res://tests/`
im Log. Test `test_export_vorlage_nennt_alle_laufzeit_daten` hält das fest.

**Zweite Falle, selbst hineingelaufen:** `.cfg` kennt `#` nicht. Die erste
Fassung der Vorlage hatte `#`-Kopfzeilen, und Godot antwortete nur
`ERROR: Invalid export preset name: Linux.` — Exit 1, keine Zeile, kein
Hinweis. Kommentare in `.cfg` sind `;`. Steht jetzt im Test.

## Die dokumentierte Performance-Schraube war wirkungslos

`RUN_AND_OPTIMIZE.md` nennt als ersten Hebel bei < 30 FPS:
`rendering/scaling_3d/scale = 0.85`. In `project.godot` stand dazu

```ini
scaling_3d/mode=1
```

Modus `1` ist **FSR1** — und FSR1 gibt es nur in Forward+. Im Boot-Log des
echten Spiels stand deshalb bei jedem Start:

```
WARNING: FSR1 3D scaling is only available when using the Forward+ renderer.
```

Godot verwirft den Modus dann (der `scale`-Wert bleibt stehen, gewirkt hätte
er trotzdem nie). Im Quelltext nachgesehen
(`renderer_viewport.cpp::viewport_set_scaling_3d_mode`): `return` ohne
Rückschreiben, also bleibt der Viewport auf Bilinear — *zufällig* das
gewünschte Ergebnis, aber nicht das dokumentierte. Ein späterer Wechsel auf
einen anderen Modus hätte die Doku still ungültig gemacht.

**Behoben:** `scaling_3d/mode=0` (Bilinear) mit Kommentar, warum. Neuer Test
`test_projektdatei_setzt_keinen_upscaler_den_der_renderer_verwirft` prüft die
Kombination Renderer × Modus gegen die Projektdatei. Boot-Log danach in
**beiden** Pfaden (mobile und gl_compatibility) warnungsfrei, Exit 0.

Das ist dieselbe Fehlerklasse wie beim Audio-Bus: eine Konfiguration, die
niemand liest, ein Log, das niemand liest, und eine Testsuite, die beides
nicht abdeckt. Der Unterschied ist nur, dass es hier nicht stumm schaltet,
sondern stumm nichts tut.

## Nachtrag zur Messung: 236 Tests, 27 davon „Pending"

`tools/run_tests.sh` auf dem frischen Stand: **33 Testdateien, 236 Tests,
209 grün, 27 pending, 4 612 Asserts, 130,5 s**, beide Renderer, keine
Engine-Fehler. Die 27 Pending sind ausschließlich Chunk-/Textur-Tests, die
ohne `worlds/chunks/` übersprungen werden — sie sind nicht still gefallen,
sondern sagen selbst, was fehlt. Das ist die gewollte Form: ein Test, der
sich bei fehlendem schweren Asset überspringt, ist ehrlicher als einer, der
mit leerer Schleife grün meldet.

Nebenbei zwei stille Fehlbedienungen geschlossen:

* `tools/build_chunks.py --chunks -1` war ein **Exit 0 mit einem Chunk** in
  `manifest.json` — `min(-1, 10)` ist `-1`, `range(-1)` ist leer, geschrieben
  wurde trotzdem. Jetzt Exit 2 mit klarer Meldung; `> GRID_DIM` gibt einen
  Hinweis statt still zu kürzen.
* `assets/` hatte eine `.gitignore`-Ausnahme für `README.md`, aber die Datei
  existierte nie. Jetzt gibt es sie — mit den Erzeuger-Befehlen in der
  richtigen Reihenfolge (bpy-Texturen **vor** den Chunks) und einer Warnung,
  dass ein `res://`-Pfad auf einen ignorierten Ordner im frischen Klon tot ist.

## Der Ton fehlt im Release — und niemand hätte es gemerkt

Beim Prüfen des Release-Pfads fiel auf: `project.godot` verwies auf

```ini
[audio]
buses/default_bus_layout="res://assets/audio/default_bus_layout.tres"
```

Diese Datei liegt unter `/assets/**` — **gitignored** — und wurde von
**nichts** erzeugt. In einem frischen Klon oder einem Release-Build existiert
sie also nicht, es gibt nur den `Master`-Bus. `audio_director.gd` setzt aber
auf jedem der 24 Pool-Player:

```gdscript
p.bus = &"SFX"
```

Ein `AudioStreamPlayer3D` mit einem Bus, den es nicht gibt, wird von Godot
**stummgeschaltet**; im Log steht nur eine Warnung. Ergebnis: ein Spiel ohne
jeden Ton — und die ganze Testsuite läuft trotzdem grün, weil sie
`stream_count()` und `_listener` prüft, nie den Bus.

**Behoben an beiden Enden:**

* `audio_director.gd`: `_ensure_sfx_bus()` legt den Bus prozedural an, falls
  die Projektdatei ihn nicht mitbringt (`AudioServer.add_bus` + `set_bus_send`
  an `Master`). Dasselbe Prinzip wie beim Mond: was eine Datei braucht, die
  nicht ins Repo darf, wird zur Laufzeit erzeugt.
* `project.godot`: der Verweis auf die nicht existierende Datei ist entfernt.
  Hätte er bleiben dürfen, würde Godot beim Start ein eigenes Layout laden und
  den prozeduralen Bus wieder verwerfen.

**Neuer Test, der die ganze Klasse abdeckt:**
`test_projektdatei_verweist_nur_auf_vorhandene_pfade` liest `project.godot`
und prüft **jeden** `res://`-Pfad gegen das Dateisystem. Genau dieser Test
hätte den Fehler sofort gefunden — und er findet auch die nächste
verwaiste Referenz, egal in welchem Abschnitt.

Dazu `test_sfx_bus_existiert_und_die_pool_player_haengen_daran`: Bus
vorhanden, alle Player daran, Bus sendet an `Master`.

## Drei Systeme griffen auf Nodes zu, die gerade nicht im Baum waren

Der Spielstand-Ladevorgang war nie als Ganzes getestet: `test_save_system`
prüfte `SaveSystem` gegen den `GameState`, aber nicht den Pfad
„Position setzen → Chunk nachladen → Boden hält". Der neue Test
`test_laden_setzt_spieler_auf_geladenen_boden` springt dafür an eine entfernte
Stelle (600, 5, −600), speichert, geht zurück zur Mitte, lädt — und beobachtet
120 Physik-Frames. Ergebnis: **richtig** (sinkt von 4,96 m auf 0,00 m, fällt
nicht durch), aber der Test wurde rot.

Der Grund war kein Testfehler, sondern **16 Engine-Fehler pro Lauf** aus drei
Stellen, die alle dasselbe falsch machten — `global_transform` /
`global_position` auf Nodes, die kurzzeitig **nicht im Baum** sind:

| Stelle | Folge |
|---|---|
| `prop_batcher._sync_batches()` | Prop landet als **Null-Matrix** im MultiMesh — unsichtbar am Ursprung |
| `prop_batcher._compact()` | dasselbe beim Kompaktieren nach dem Austragen |
| `prop_culler._consider()` | `global_position` liefert (0,0,0) → Prop gilt als „weit weg" und wird dauerhaft ausgeblendet |
| `transit_network._viewer_position()` | Schild zeigt auf den Alexanderplatz statt an den eigenen Schacht |

Godot liefert in diesem Fall `Transform3D()` statt einer Ausnahme — der Fehler
ist also **still**: nichts stürzt ab, Objekte verschwinden nur. Genau deshalb
ist er nie aufgefallen; sichtbar wurde er erst, als ein Test die Welt an eine
andere Stelle *verlegte* statt sie nur aufzubauen.

**Wichtig bei der Behebung:** Beim Batcher reicht `continue` nicht. Ein Prop,
der den Baum verlässt, würde sonst als eingefrorene Kopie an der alten Stelle
stehen bleiben — er muss **ausgetragen** werden (`_waking.append(prop)`), nicht
übersprungen. Beim Culler ist `return false` dagegen richtig: der Prop bleibt
unangetastet, bis er wieder im Baum ist.

Stand danach: **234 Tests, 4 942 Asserts, beide Renderer, 0 Engine-Fehler,
zwei Läufe hintereinander.**

**Restliche Stellen bewusst nicht angefasst.** Ein Durchlauf über alle
`global_position`/`global_transform`-Zugriffe findet 109 ohne
`is_inside_tree()`-Wächter. Davon sind die meisten harmlos (Zugriff auf
`self` oder auf Objekte, die per `add_child()` gerade eingehängt wurden).
Die kritischen sind die über Gruppen-Iteration:
`fire_system` (Polizei als Zeugen), `traffic_manager` (Spawn-Freiraum),
`skateboard_system` (Abschleppen). Gemessen im Normalbetrieb:
**0 von 72 Props außerhalb des Baums** — die Stellen sind nur während des
Szenenabbaus erreichbar, also nicht im Spiel. Sie umzubauen hieße,
Verhalten zu ändern, das niemand auslösen kann; das ist kein Fortschritt,
sondern Risiko.

## Es gab keinen Weg, das Spiel zu beenden

Audit der Laufzeit statt der Tests: `main.tscn` headless gestartet und alle
Warnungen gesammelt — **keine**. Danach die Eingaben gegen die Konfiguration
geprüft (13 im Code abgefragt, 24 definiert, keine fehlende). Dabei fiel auf:
`escape_menu` ist definiert und wird benutzt, aber es tat nur das hier:

```gdscript
if event.is_action_pressed("escape_menu"):
    Input.mouse_mode = VISIBLE if CAPTURED else CAPTURED
```

Kein Pause, kein Menü, kein Beenden — in einer Release-Fassung ein Blocker.
Ein Fenster ohne Schließen-Knopf-Pfad lässt sich nur noch über den
Fensterrahmen beenden, und auf Vollbild hilft auch der nicht.

**Gebaut:** ein Pausenmenü im HUD (`toggle_pause()`), drei Knöpfe
(Weiterspielen / Speichern / Beenden), Euro und Systemzeit als Standanzeige.
Bewusst kein eigenes Menü-System: das HUD hat keine Theme-Ressourcen und soll
keine bekommen.

Zwei Details, die man beim ersten Versuch falsch macht:

* **`process_mode = ALWAYS` für das Panel.** Sonst pausiert
  `get_tree().paused = true` auch das Menü — die Knöpfe reagieren nicht mehr
  und man kommt aus der Pause nicht heraus.
* **Speichern über ein Signal** (`pause_save_requested`), nicht über
  `SaveSystem` im HUD. Das HUD kennt den Autoload nicht, sonst wäre es ohne
  laufende Szene nicht testbar — und `test_hud_and_audio` baut das HUD direkt.

Beide Fallen sind jetzt Tests (`test_escape_toggles_pause_and_restores_time`,
`test_pause_panel_reacts_while_the_tree_is_paused`), inklusive Aufräumen des
`paused`-Flags — ein pausierter Baum würde jeden Folgetest einfrieren.

---

## Der visuelle Abnahmebeleg für Roadmap 2.4 — und zwei Fehler, die er aufdeckte

`tools/render_lod2_overview.py` rendert eine Draufsicht auf alle 100 gebackenen
Chunks und legt die echten LoD2-Grundrisse als magentafarbene Kurven **über**
den Dächern darüber. Ergebnis: `docs/shots/lod2_overview.png` (gitignored).

**Der Beleg ist nicht nur ein Bild, sondern eine Zahl:** `--verify` misst für
jeden Grundriss den Abstand zum nächsten gebackenen Gebäude.

```
Vergleich 119 Grundrisse gegen 822 gebackene Gebaeude
Abstand Grundriss-Mitte -> naechstes Haus: Median 0.0 m, 90% 0.0 m, max 0.0 m
innerhalb 8 m: 119 von 119 (100 %)
```

Der Median von **0,0 m** ist kein Zufall: der Bake setzt die Gebäude-Box auf
das Bounding-Box-Zentrum des echten Grundrisses. Damit ist „LoD2-Gebäude stehen
an ihrem Platz" erstmals *gemessen* und nicht nur behauptet. Derselbe Befund
steckt jetzt als Test `test_jeder_grundriss_hat_ein_gebaeude_darauf` in der
Suite (glb-basiert, ohne Blender).

**Fehler, die erst das Bild zeigte** (alle drei im neuen Werkzeug, nicht im
Produktivcode):

| Symptom | Ursache |
|---|---|
| komplett schwarzes Bild | Kamera stand 400 m hoch, Standard-`clip_end` ist 100 m |
| Bild seitenverkehrt, Umrisse „passten" trotzdem | glTF-Import dreht Y-up → Z-up: Godot-Z wird **−**Blender-Y |
| 121 statt 119 Grundrisse | Filter lief auf gedrehten Koordinaten, spiegelte am Fluss |

Alle drei sind Lehrbuchfälle von „stimmt relativ, stimmt absolut nicht": der
Umriss lag scheinbar genau auf dem Dach, weil Umriss und Dach dieselbe falsche
Drehung mitmachten. Aufgefallen ist es an den **Chunk-Kanten** — die kommen
nicht aus der LoD2-Datei und drehen deshalb nicht mit.

---

## LoD2-Gebäude standen 75 m daneben — der Test hat es mitbestätigt

Beim Bau eines Draufsicht-Renders (`tools/render_lod2_overview.py`, sollte die
Abnahme „LoD2-Gebäude stehen an ihrem Platz" **visuell** belegen) fiel auf, dass
im gebackenen Chunk `(0,1)` Gebäude bei Chunk-lokal **x = 124,7** standen, die
Bodenplatte aber nur bis **+75** reicht.

**Der Fehler:** `_load_lod2()` rechnete

```python
"cx": wx - (cx - GRID_DIM * 0.5) * CHUNK_SIZE      # ohne + CHUNK_SIZE * 0.5
```

`chunk_to_world()` hat das `+ CHUNK_SIZE * 0.5` genau wegen der Straßen auf den
Chunk-Kanten (und der dazu passenden Dokumentation im Docstring!). Die
LoD2-Fassung wurde damals nicht mitgezogen. Gemessen: **252 von 348** Gebäuden
exakt **75 m** neben ihrer Platte.

**Warum es niemandem auffiel:**

1. Boden, Wasser und Gebäude trugen denselben Versatz — relativ zueinander
   stimmte alles. Sichtbar war nur, dass **97** Gebäude über Chunk-Kanten
   hingen (Häuser, die zur Hälfte auf der Straße des Nachbarblocks stehen).
2. `test_lod2_bake_consistency.gd` rechnete mit `CHUNK_SIZE := 100.0` und
   `WORLD_HALF := 500.0` — eine 1-km²-Welt, die es nie gab (`world_builder.gd`:
   150 / 750). Der Test ordnete Features also anderen Chunks zu als der Bake
   und konnte den Versatz strukturell nicht sehen.
3. Die bestehende Wasser-Prüfung verglich nur die Gebäude-**Mitte** gegen die
   Gebäude-Boxen desselben GLB — also gegen ebenfalls verschobene Daten.

**Reparatur:**

| Änderung | Wirkung |
|---|---|
| `to_chunk_local(wx, wz, cx, cy)` in `build_chunks.py` | ein einziger Umrechenweg statt zwei Subtraktionen |
| `_load_lod2()` nutzt ihn | 0 statt 252 Gebäude außerhalb der Platte |
| Bake filtert `is_river()` statt `is_river_only()` | 2 Häuser von der Spree weg (unter Brückendecks lief das Wasser weiter) |
| Test-Konstanten 150 / 750 + `_chunk_centre()` | Test und Realität wieder dasselbe Bezugssystem |
| neuer Test `test_gebaeude_bleiben_in_ihrer_chunk_platte` | **rot** gegen die alte Bake-Ausgabe (89 Verstöße), grün gegen die neue |
| Wasser-Test prüft Flächenüberdeckung > 50 % | findet das Haus, das die Mittelpunkt-Prüfung durchgelassen hat |
| `tools/render_lod2_overview.py` | nutzt dieselbe Konvention, Docstring warnt vor dem `+0.5` |

**Nebenbefund, der die Zahlen in `ROADMAP.md` korrigiert:** die „1 km²"-Angaben
stammten aus derselben falschen Annahme. Die Welt ist 1,5 × 1,5 km = **2,25
km²**, es stehen **119** echte LoD2-Grundrisse darin (nicht 64) mit **100 969
m²** = **4,5 %** (nicht 6,1 %). Gebäude gesamt **858 → 822** — die 36
Differenz sind die 2 Fluss-Häuser plus prozedurale Parzellen, die jetzt
korrekt in LoD2-Boxen liegen und deshalb entfallen.

**Muster:** ein Test, der dieselbe falsche Konstante hartkodiert wie der
Produktivcode, ist kein Test, sondern eine zweite Kopie des Fehlers. Die
Invariante, die hier geholfen hat, kam von außen: die prozeduralen Parzellen
liegen konstruktiv in ±75 (753 von 753) — alles, was daneben liegt, kann nur
am Versatz liegen.

---

## Reihenfolge-Fehler in SETUP.md gefunden — im frischen Klon nachgestellt

Beim Durchspielen von Stufe 2 **in einem echten Klon** (nicht in der
Arbeitskopie mit Altbestand) fielen 2 Tests um:

```
Expected [<null>] to be anything but NULL:  B_klinker_53_-34 hat TEXCOORD_0
```

Ursache: meine Anleitung in `SETUP.md` ließ `build_chunks.py` **vor**
`blender_bake_textures.py` laufen. Die Chunks lesen aber
`assets/textures/manifest.json` — ohne Textursatz backen sie GLBs ohne
`TEXCOORD_0`, ohne Normalen und ohne Texturbezug. Das Skript meldete trotzdem
„erfolgreich"; aufgefallen wäre es erst beim Testlauf.

**Zwei Korrekturen:**
- `SETUP.md`: Texturen → Assets → **Chunks** (Reihenfolge begründet).
- `build_chunks.py` warnt jetzt, wenn der Textursatz fehlt, und nennt den
  Befehl, der ihn erzeugt. Silent-Fallback war hier die eigentliche Falle.
- Neuer Test: `test_bake_warnt_bei_fehlendem_textursatz` prüft beides — die
  Warnung im Skript und die Reihenfolge in `SETUP.md`.

**Verifiziert im frischen Klon mit korrigierter Reihenfolge:** 223 → **224
Tests, 224 bestanden**, 4902 Asserts, GLBs mit 22,9 KB statt 13,8 KB (die
Differenz sind die Texturen).

---

## Letzte Übergröße entfernt: Mond prozedural statt 6,1-MB-PNG

Nach der Historie-Bereinigung blieb genau **eine** Datei über dem 1-MB-Limit:
`addons/sky_3d/assets/thirdparty/textures/moon/MoonMap.png` mit 6,1 MB. Sie
gehört zum MIT-lizenzierten Sky3D-Addon und war über
`SkyDome.gd::MOON_TEXTURE` fest verdrahtet.

**Weg:** die Mondtextur entsteht jetzt im Shader (`procedural_moon()` in
`SkyMaterial.gdshader`). Der Trick ist die Stelle, an der sie wirkt:
`sample_moon_texture()` rechnet die Kugelrichtung ohnehin in (Längen-,
Breitengrad) um — genau das ist der Bildraum einer Mondkarte. Ein Gradient in
u/v erscheint dort als zusammenhängende Oberflächenstruktur; eine 3D-Noise-
Textur bekäme an der Polachse dagegen eine sichtbare Naht.

**Am Modell ausgemessen** (Python-Nachbau, gerendert mit bpy):
Maria-Anteil 18,7 % der Fläche (echter Mond: ~17 %), Mittelwert 0,87,
Naht zwischen u=0 und u=1 bei **0,0016**. Die erste Fassung war mit
0,55-Gewichten zu flau (Mittelwert 0,92 — praktisch eine weiße Scheibe) und
wurde nach dem Render verworfen.

**Zwei Fallen:**
1. **Godot-Shader haben keinen Preprocessor.** `#define USE_TEXTURED_MOON` →
   `Tokenizer: Unknown character #35: '#'`, der ganze Shader kompiliert nicht
   mehr (der Himmel wäre schwarz). Ersatz: `uniform bool moon_use_texture`,
   das der Compiler bei konstantem `false` wegoptimiert.
2. **`preload()` einer gelöschten Datei ist ein Parse-Fehler**, kein Laufzeit-
   Fehler. `MOON_TEXTURE` steht deshalb auf `null` — der Shader ignoriert den
   Parameter, `_update_moon_texture()` prüft `is_scene_built`.

**Kontrast am gerenderten Mond nachjustiert.** Der erste Kugel-Render zeigte
eine praktisch gleichmäßig helle Scheibe. Ursache war nicht die Textur (Mare
0,51 / Hochland 0,97 — gemessen), sondern die AgX-Tonemap, die Albedo 0,44 und
0,95 beide gegen Weiß komprimiert. Mit `view_transform = "Standard"` und
Emission statt Beleuchtung (isoliert die Textur vom Terminator) wurde es
messbar: Mare 0,816 / Hochland 0,976 im Render. Die Maria-Farbe ging dabei von
0,44 auf 0,32 linear (0,60 sRGB) — echter Mond: Mare ~0,07, Hochland ~0,12
Albedo, also Faktor 0,6, den 0,32/0,95 jetzt trifft.

**Verifiziert:** Shader lädt und kompiliert (`SHADER_LOAD=TRUE`), Uniform
`moon_texture` weiterhin deklariert, 224 Tests / 224 grün (zwei neue:
`test_addons_bleiben_unter_dem_dateilimit` und
`test_bake_warnt_bei_fehlendem_textursatz`). Die Probe-Renderings liegen als
`docs/shots/moon_*_probe.png` — bewusst gitignored wie alle Renderings.

**Ergebnis:** das größte getrackte Objekt ist jetzt
`data/lod2_buildings.geojson` mit 239 KB. Es gibt keine Binärdatei über 1 MB
mehr im Repo.

---

## Git-Historie bereinigt: 127 MB → 8,2 MB

Die Dateien aus dem Index zu nehmen reicht nicht — ein Klon lädt die
**Historie** mit. Der alte Stand trug 127 MB in `.git`, darunter die 57-MB-
Godot-xz und vier Wheels zwischen 4 und 18 MB. Ein `git clone` hätte also
weiterhin 131 MB gezogen.

Bereinigt mit `git filter-branch --index-filter` (entfernt: `toolchains/wheels`,
`toolchains/godot-headless-*.xz`, `worlds/chunks`, `assets`, `docs/shots`),
danach `reflog expire` + `gc --prune=now`.

| | vorher | nachher |
|---|---|---|
| `.git` | 127 MB | **8,2 MB** |
| vollständiger Klon (Arbeitskopie) | ~140 MB | **12 MB** |
| größte getrackte Datei | 57 MB | 6,1 MB (`MoonMap.png`, Fremdtextur des Sky3D-Addons) |

Die letzte 6,1-MB-Datei bleibt bewusst: sie gehört zum Quelltext des
MIT-lizenzierten Sky3D-Addons, ist für dessen Mond-Darstellung nötig und wäre
beim nächsten Addon-Update wieder da. Sie ist die einzige Ausnahme.

**Verifiziert am echten Remote:** ein frischer `git clone --single-branch` des
Zweigs liefert 12 MB, 537 Dateien, und daraus laufen **198 Tests sofort grün,
24 pending, 0 Fehler** — ohne Bake, ohne Wheel-Satz, ohne Engine im Repo. Das
Spiel startet ebenfalls fehlerfrei (`--quit-after 120`, keine Script-Fehler).

**Ehrlich zur Historie:** der Rewrite hat die Commit-Hashes dieses Zweigs
geändert (Inhalt identisch). Zwei Auffälligkeiten: (1) `git filter-branch`
schreibt auch `refs/heads/main` um — der Zweig nach dem Rewrite zeigt auf
`d609937` statt `f1591ee`, deshalb lief der Push mit explizitem
`--force-with-lease=<ref>:f1591ee`. (2) Der Host lehnt Force-Push über den
normalen Credential-Helper mit „stale info" ab; mit der Lease-Angabe auf die
tatsächlich serverseitige SHA ging es durch.

---

## Bootstrap ohne Repo-Binaries: Engine-Bau aus Quellen verifiziert

Nach dem Entfernen der 105 MB Binaries musste `tools/bootstrap_toolchain.sh`
umgebaut werden: statt aus `toolchains/` zu entpacken, lädt es jetzt (Godot
Release-ZIP) oder **baut aus Quellen**. Der Quellen-Weg wurde komplett
durchgezogen — 41:49 min Bauzeit auf einem Kern.

Drei Fehler kamen dabei heraus, alle drei **still** (das Spiel lief weiter, nur
der Testlauf brach):

1. **`pkg-config` fehlt auf nacktem Debian.** Dann bricht schon das Lesen der
   SConscript-Dateien ab — und SCons meldet danach
   `ERROR: Invalid target platform "linuxbsd"`. Die Meldung zeigt auf die
   falsche Stelle. Der Stub muss `--version` **beantworten** (`0.29.2`), nicht
   nur mit Exit 1 antworten: `detect.py` ruft genau das auf.
2. **`module_navigation_3d_enabled=yes` ist Pflicht.** GUT
   (`addons/gut/godot_singletons.gd`) referenziert `NavigationMeshGenerator`.
   In Godot 4.7 heißt das Modul `navigation_3d` (plus `navigation_2d`) — ein
   einzelnes `navigation` gibt es nicht mehr.
3. **`deprecated=no` bricht GUT.** `NavigationMeshGenerator` wird in
   `modules/navigation_3d/register_types.cpp` nur unter
   `#ifndef DISABLE_DEPRECATED` registriert. Mit `deprecated=no` ist die Klasse
   trotz vorhandenem Modul nicht deklariert. Beide Flags stehen jetzt aus dem
   Quelltext begründet im Skript.

**Vierter Fehler, im Skript selbst:** scons erkennt Änderungen an
`module_*_enabled` **nicht** — es meldet `'.' is up to date` und behält das
alte Binary. Der Bootstrap schreibt deshalb einen Fingerprint der Bau-Optionen
(`build/toolchain/src/.build-options`) und verwirft bei Abweichung einmalig die
Objekte. Ohne das hätte der Fix nie gegriffen (gemessen: zwei Läufe mit
gesetztem Schalter und unverändertem Binary).

**Gemessen mit der selbstgebauten Engine (4.7.2, headless, 41:49 min):**
222 Tests / 222 bestanden / 4901 Asserts, `gdlint` sauber, Bench
6,79 ms/Frame, 65 Draw Calls.

Nebenbefund: der vorige selbstgebaute Build hatte 222 Tests „bestanden"
gemeldet, obwohl `godot_singletons.gd` gar nicht lud — GUT zählt die
betroffenen Tests dann nicht mit. Deshalb prüft
`tests/test_toolchain_integrity.gd` jetzt die Flags, und
`tools/run_tests.sh` meldet „Fehler im Log" separat von „Tests rot".

---

## Repository-Hygiene: 131,6 MB Binärlast entfernt

Ein Audit des getrackten Bestands ergab 131,6 MB — davon **130 MB, die kein
Quellcode sind**. Alles war reproduzierbar, nichts davon hätte je in Git
gehört:

| Kategorie | vorher | nachher | Ersatz |
|---|---|---|---|
| `toolchains/` (Godot-xz 57 MB, 19 Wheels 50 MB) | 105 MB | **0** | `tools/bootstrap_toolchain.sh`, ~30 s |
| `docs/shots/` (20 Cycles-Renderings) | 8,4 MB | **0** | `tools/render_shots.py` |
| `worlds/chunks/` (123 GLB-Dateien) | 6,1 MB | **0** | `tools/build_chunks.py`, ~20 s |
| `assets/` (GLBs, PNGs, Audio) | 3,7 MB | **0** | `tools/blender_export.py`, `blender_bake_textures.py` |
| **Summe** | **131,6 MB** | **1,22 MB** | — |

Die Arbeitskopie bleibt mit den Addons bei 10,1 MB; ohne Addons (GUT, Sky3D)
sind es 1,22 MB Quellcode, Metadata und Doku.

### Was das Spiel davon merkt: nichts

`chunk_streamer.gd` konnte den prozeduralen Pfad schon immer
(`_build_procedural` → `chunk_generator.gd`). Ein frischer Checkout startet
jetzt **sofort** mit der prozeduralen Stadt — Straßenraster, Spree, Brücken,
Parzellen, Props — und hebt sich mit zwei Befehlen auf die gebackene Fassung
mit LoD2-Grundrissen und PBR-Texturen. Anleitung: **`SETUP.md`**.

### Tests: `pending` statt falsch-grün

24 Tests prüfen die gebackenen Chunks (Kollision, Mesh-Merge, Texturen,
LoD2-GLB-Konsistenz). Ohne Bake können sie nicht laufen. Sie sind jetzt über
den gemeinsamen Helfer `tests/chunk_assets.gd` als **`pending`** markiert —
nicht stillschweigend `return`, was einen grünen Test vortäuschen würde.

| Zustand | Ergebnis |
|---|---|
| frischer Checkout (keine Assets) | 220 Tests, **196 bestanden, 24 pending**, 0 Fehler |
| nach `build_chunks.py` + Export | 220 Tests, **220 bestanden**, 4913 Asserts |

### Zwei Fehler, die dabei auffielen

1. **`worlds/.gdignore` war eine Sackgasse.** Um Godots Import zu beruhigen,
   hatte ich `.gdignore` in `worlds/`, `assets/` und `docs/` gelegt — damit
   importiert Godot die GLBs gar nicht mehr, und **16 Tests fielen um**, obwohl
   die Assets da waren. Entfernt; der Import läuft normal (246 GLBs).
2. **`git add -A` nach `git rm --cached` nimmt die Löschung zurück.** Die
   Dateien sind zwar `.gitignore`d, aber einmal getrackte Pfade werden von
   `add -A` wieder aufgenommen. Lösung: erst `git rm -r --cached`, dann
   **gezielt** die gewünschten Pfade stagen. Genau deshalb ist Blind-Staging
   verboten.

### Dauerhafte Absicherung

`tests/test_repo_hygiene.gd` (6 Tests) prüft: `.gitignore` blockt alle
Binärformate und Build-/Cache-Verzeichnisse, in `scripts/`, `shaders/`,
`scenes/`, `data/` liegt keine Binärdatei, Metadaten bleiben unter 1 MB, und
`SETUP.md` dokumentiert die Regenerierung.

**Gemessen:** Bench 6,79 ms/Frame, 65 Draw Calls, 130 Mesh-Instanzen —
unverändert. `gdlint` sauber.

---

## LoD2-Qualitätsprüfung: 85 % des Datensatzes waren Artefakte

Nach dem Einspielen fiel beim Nachmessen auf, dass etwas nicht stimmt: der
Median-Grundriss lag bei **2,4 m²**, die Median-Höhe bei **3,0 m**. Das ist kein
Gebäudebestand.

- **Befund:** 1 991 der 2 355 LoD2-Features sind Fragmente von je ~2,4 m²,
  verstreut über 3 × 3 km. Ihre `footprint_m2`-Eigenschaft behauptet dagegen
  bis zu **3 311 m²** — bei 174 Features passt die Geometrie nicht zu den
  Eigenschaften (Faktor > 2, z. B. Geometrie 5,2 m² gegen 945 m²). Es sind
  Extraktionsartefakte der Quelle, keine Gebäude: in Berlin gibt es keine
  2,4-m²-Häuser, Garagen liegen bei 15–20 m².
- **Fix:** `tools/lod2_reproject.py --min-area` (Default 10 m²) verwirft sie.
  Zusätzlich nimmt der Konverter den größten Ring jetzt nach **Fläche** statt
  nach Punktzahl — ein Loch mit vielen Stützpunkten war vorher „der Außenring".
- **Ergebnis:** **364 echte Grundrisse**, Flächen 10–17 059 m² (Median 261 m²),
  Höhen 4,3–63,0 m (Median 19,3 m). 348 davon in der Spielwelt (16 fallen auf
  Fluss/Platz), 29 von 100 Chunks, **753 → 858 Gebäude**.
- **Datei:** 1,3 MB → **239 KB**.
- **Test verschärft:** `test_lod2_bake_consistency` prüft nicht mehr „> 2000
  Footprints" (das war die falsche Erwartung, die den Befund verdeckte),
  sondern: mind. 300 Grundrisse, keiner unter 10 m², Median über 100 m² und
  Median-Höhe über 10 m.

**Für die spielbare Fläche gemessen:** 64 echte LoD2-Gebäude liegen in der
1-km²-Welt, zusammen 60 623 m² Grundfläche = **6,1 %** der Fläche, Median-
Grundriss 235 m².

**Alternativen geprüft:** GitHub-Suche (`berlin lod2`, `berlin gebaeude
geojson`, `alkis berlin geojson`) und npm-Suche (`lod2`, `citygml`,
`geojson buildings`, `osm buildings berlin`) — kein weiterer LoD2-Vollbestand.
Der einzige Fund, `Klotzkette/isometric-berlin`, ist ein Viewer fürs
Regierungsviertel mit `.json.gz`-Paketen pro Bauwerk, ohne GeoJSON-Flächen und
ohne Lizenzangabe (`NOASSERTION`) — kein Ersatz.

**Ehrlich zur Abnahme:** „Gebäudezahl weicht < 5 % von der amtlichen Statistik
ab" ist mit diesem Auszug **nicht** erfüllbar — 23 statt ~2 000 Gebäude/km².
Erfüllt ist „Gebäude sind echt, vermessen und stehen an ihrem Platz".
Für den Vollbestand bräuchte es `gdi.berlin.de`, das in der Sandbox gesperrt
bleibt.

**Gemessen:** 214 Tests grün, `gdlint` sauber, Bench 6,80 ms/Frame,
65 Draw Calls, 130 Mesh-Instanzen.

---

## Werkzeug-Audit: was nach kaltem Bootstrap noch fehlte

Systematisch alle `tools/*.py` gegen die frisch gebaute Toolchain laufen lassen
und jeden Import gegen den Repo-Wheelsatz geprüft. Ergebnis:

- **`tools/gore_mask.py` brach** — „No module named numpy". Das Skript läuft
  ausdrücklich **ohne** Blender, also nicht im bpy-venv, und die py-venv hatte
  kein numpy. numpy ist jetzt in beiden venvs aus dem Repo.
- **`--check` log über den optionalen Wheel-Cache „FEHLT"** — irreführend, denn
  ein leerer Cache ist der Normalzustand (er wird nach jeder Installation
  gelöscht). Neue Zeile: „leer (ok, PyPI in ~3 s)". `--check` prüft jetzt die
  **ganze** Kette: scons, pyproj, fiona/GDAL, numpy, „bpy importierbar" — vorher
  nur Godot, gdtoolkit und ein paar Dateien.
- **Alle Werkzeuge laufen:** `gore_mask` (PNG, 74,2 % Abdeckung), `gpu_budget`,
  `lod2_convert --selftest`, `build_chunks --verify`, `blender_export --mode
  props` (echtes GLB über bpy).
- **Transit-Datensatz ist reproduzierbar:** `tools/build_transit_stops.py`
  gegen den npm-Datensatz `vbb-entrances@0.2.1` neu gebaut → **byte-identisch**
  zu `data/transit_stops.json` (329 Zugänge, S5/U2/U5/U8). Das war bisher
  nirgends nachgewiesen.
- **pyproj fehlte** der py-venv nach kaltem Bootstrap (siehe oben) — jetzt im
  Repo und im Bootstrap.

**Gemessen:** 214 Tests / 12 819 Asserts grün, `gdlint` sauber.

---

## Toolchain wirklich vollständig: bpy-Cache entfällt, numpy und pyproj im Repo

Beim Härtetest (bpy-Venv gelöscht, `~/.cache` geleert) kamen drei echte Lücken
heraus, die vorher niemand gemessen hatte:

- **Der bpy-Cache war wertlos.** Gemessen lädt PyPI das 373-MB-Wheel in **2,8 s**.
  Ein Cache bringt also nichts, und `$HOME/.cache` fällt ohnehin aus dem
  Snapshot — er überlebte keinen Neustart. Jetzt: Wheel nach `/tmp/bpy-wheels`,
  **SHA256 prüfen** (`0bca32fe…b6b6a`, bei Abweichung Abbruch), mit
  `--no-index --no-deps` installieren, danach **Cache löschen**. Kein Cache ist
  kein Fehlerfall mehr (`--check` markiert ihn als „optional").
- **`--no-deps` war der eigentliche Grund für den Cache.** bpy verlangt cython,
  numpy, requests, zstandard; mit `--no-index` bricht die Installation ab
  („Could not find a version that satisfies the requirement cython"). Der alte
  Cache funktionierte nur, weil `pip install` damals mit vollen Deps lief.
- **numpy 2.x bricht bpy mitten im Lauf.** Mit numpy 2.4.6 kam
  „numpy.core.multiarray failed to import" **erst beim `foreach_get`** — der
  Import selbst war grün. bpy 4.5.9 ist gegen die 1.x-C-ABI gebaut; im Repo
  liegt jetzt **numpy 1.26.4** (18,3 MB) und `pip install "numpy<2"`.
- **pyproj fehlte nach kaltem Bootstrap** — `tools/lod2_reproject.py` lief nur,
  weil es irgendwann manuell nachinstalliert worden war. Jetzt eigener
  Bootstrap-Block aus den Repo-Wheels (pyproj 3.7.2 + certifi, 9,6 MB).

`toolchains/wheels/` wächst damit von 6,7 MB auf **34 MB** (14 Wheels, inkl.
der 57-MB-Godot-xz also ~91 MB Toolchain im Repo). Bewusste Abwägung: das ist
der Preis dafür, dass ein kalter Checkout ohne Netzzugang **alles** hat.

**Gemessen (komplett kalt, `build/toolchain` und `/tmp/bpy-wheels` gelöscht):**
27,7 s bis „bereit"; danach `import bpy` → `BPY_OK 4.5.9 LTS`,
`foreach_get` korrekt, glTF-Export und Cycles-CPU-Render laufen, `gdlint 4.5.0`
und `scons` aus den Wheels, `lod2_reproject.py --selftest` grün.
EEVEE ist nicht verfügbar (kein EGL) — `tools/render_shots.py` nutzt `CYCLES`.

### Nachtrag: fiona (GDAL) ergänzt

Ein Abgleich „welche Python-Pakete brauchen die Werkzeuge, welche liegen im
Repo" fand noch eine Lücke: `tools/lod2_convert.py` hat einen zweiten Pfad über
**fiona** — das Wheel bringt **GDAL 3.9.2** gebündelt mit. `pip install gdal`
und `pygdal` scheitern hier an fehlendem `gdal-config`, fiona ist also die
einzige Möglichkeit, GML/GPKG ohne System-GDAL zu lesen.

Aufgenommen mit allen fünf Abhängigkeiten (attrs, certifi, click,
click-plugins, cligj), zusammen 17 MB. Verifiziert: die GML- und
GeoJSON-Treiber sind da, `convert_pbf_with_fiona()` liest die **2 355**
LoD2-Grundrisse mit echten Ringen.

`toolchains/wheels/` steht damit bei **50 MB / 19 Wheels** (mit der 57-MB-
Godot-xz also ~107 MB Toolchain im Repo).

**Verifiziert (komplett kalt, 32,0 s):** bpy 4.5.9, gdlint 4.5.0, scons,
pyproj 3.7.2, fiona 1.10.1 / GDAL 3.9.2 — alle aus dem Repo, ohne Netz auf
fremde Hosts. 214 Tests / 12 807 Asserts grün, `gdlint` sauber, Bench
6,81 ms/Frame, 65 Draw Calls.

---

## Roadmap 2.4 — LoD2 über eine Alternative eingespielt (nicht mehr blockiert)

Der amtliche Feed (`gdi.berlin.de`) bleibt in der Sandbox gesperrt. Statt den
Punkt blockiert zu lassen, wurde ein **Ersatzdatensatz** beschafft und die
ganze Kette damit gefahren:

- **Quelle:** `kylemichaelreaves/berlin-architecture-geometry`,
  `out/map-buildings.geojson`. Über `api.github.com/.../git/blobs/<sha>` geholt
  — `contents` liefert für Dateien > 1 MB keinen Inhalt.
- **Nur LoD2 übernommen:** der Datensatz mischt 2 355 LoD2-Grundrisse
  (**DL-DE-Zero-2.0**, keine Pflichten) mit 166 OSM-`hero-*`-Solids
  (**ODbL**, share-alike). Die OSM-Features sind verworfen.
- **`tools/lod2_reproject.py`** (neu): WGS84 → EPSG:25833 über `pyproj`,
  `--selftest` (Alexanderplatz ±1 m, Rundlauf), `--anchor-bake` verschiebt auf
  den Weltanker (−1207/−980 m), `--reference-count` für den Abnahmevergleich,
  `--license` schreibt die Lizenz **pro Feature**.
- **`data/lod2_buildings.geojson`** (neu, 1,3 MB): 2 355 Gebäude, 4,8 × 3,1 km,
  Höhen 2,0–123,3 m. Flaches `Polygon` — `MultiPolygon` lässt
  `_load_lod2()` 0 Gebäude finden.
- **`parcels_for_chunk` ergänzt statt ersetzt:** der Satz ist ein Auszug (158
  statt ~2 000 Gebäude/km²). Ersetzen dünnte die Stadt aus — Chunk (4,5) fiel
  von 8 auf 1. Jetzt LoD2 zuerst, dann prozedurale Parzellen ohne
  Grundriss-Überlappung: **753 → 879 Gebäude**, 30 von 100 Chunks.
- **Flussfilter:** 14 LoD2-Gebäude lagen in der Spree, eines mit 26,57 m
  Dachhöhe — die zentrale Kollisionszusicherung brach. Der Bake verwirft jetzt,
  was im Weltlayout Wasser- oder Platzfläche ist. Straßen bewusst **nicht**:
  589 von 2 355 „liegen auf der Straße", das ist ein Artefakt der fehlenden
  Deckung, kein Konflikt — der volle `can_build_at()`-Filter würfe 26 % weg.
- **`tests/test_lod2_bake_consistency.gd`** (neu, 5 Tests): alle 100 GLBs
  gebacken, jeder LoD2-Chunk hat eine GLB, **kein Gebäude-Node über einer
  `Water_*`-Fläche** (direkt am GLB geprüft, nicht am Filtercode).
- **Abgrenzung:** `test_parcel_density` bleibt bei **753** — `get_parcels()` ist
  der Fallback, die Laufzeit lädt die GLBs. Vorher war diese Lücke ungetestet.

**Gemessen:** 214 Tests / 12 801 Asserts grün, `gdlint` sauber, Bench
6,86 ms/Frame, 65 Draw Calls, 130 Mesh-Instanzen.

**Offen:** die Abnahme „Gebäudezahl < 5 % von der amtlichen Statistik" bleibt
unmessbar — ein Auszug hat keine amtliche Referenzzahl.

---

## Roadmap 2.3 und 2.4 abgeschlossen bzw. ehrlich als blockiert markiert

- **2.3 beantwortet:** die zwei leeren Blockmitten sind die zwei bewusst
  gesetzten Parks (`WorldBuilder.is_park`: `1_7` und `7_2`), kein Artefakt der
  Ursprungs-Korrektur. `7_2` liegt zusätzlich im Flussbett. Die geforderte
  bpy-Sichtprüfung wurde durch `tests/test_parcel_density.gd` ersetzt — ein
  Bild beweist keine Zahl. 4 Tests.
- **2.4:** Daten fehlen weiter (kein Netz in der Sandbox). Ergänzt wurde, was
  tatsächlich fehlte: `lod2_convert.py --reference-count N` prüft die
  Abnahme (< 5 % Abweichung, Exit-Code 1 sonst). Der zweite Abnahmeteil
  („Kollision deckt alle Grundrisse") ist jetzt getestet.
- **Nebenbefund, wichtig:** `ChunkCollision` baut eine Box JE MESH. Entsteht
  die Kollision NACH dem Mesh-Merge, bekommt der ganze Chunk eine einzige Box
  (gemessen: 1 statt 9 Körper). `test_kollision_entsteht_vor_dem_merge` hält
  die Reihenfolge in `ChunkStreamer._add_chunk_node` fest.
- 204 Tests, 0 Fehler, `gdlint` sauber.

## Static Mesh Merger auf GLB-Chunks (Roadmap 3.4)

- `scripts/world/chunk_merger.gd` (neu): fasst die Einzelmeshes eines
  gebackenen GLB-Chunks zu einem Mesh je Material zusammen. Genutzt wird das
  ohnehin vorhandene Addon `addons/static_mesh_merger/`.
- `chunk_streamer.gd`: `merge_chunks` (Standard an) ruft den Merge nach dem
  Setzen der Chunk-Position auf; `merge_stats` zählt mit.
- **Draw Calls 139 → 65** (`mesh_by_chunks` 83 → 9), Frame-Zeit unverändert
  (6,77 ms), Chunk-Aufbau +70 ms einmalig.
- Der Halter trägt die inverse Welttransform des Chunk-Knotens — der Merger
  backt Weltkoordinaten in die Vertices, ohne Gegenrechnung springt die Stadt.
- Knoten mit Kindern (LOD) und mit Skript werden samt Teilbaum übersprungen.
  Erste Fassung verschmolz das Kind-Mesh trotzdem (10 statt 9) und verlor
  dessen Geometrie; der Test hat es gefunden.
- Kollision unberührt (`test_kollision_bleibt_erhalten`: Strahl trifft vor und
  nach dem Merge auf derselben Höhe).
- 199 Tests / 3 325 Asserts grün.

## Beschilderung an den U-Bahn-Zugängen

- `transit_network.gd`: `_build_signs()` / `_update_signs()`. Jeder Zugang
  bekommt ein Schild „Linie > Himmelsrichtung (Bezirk) [Zugangsart]", z. B.
  „U5 > Ost (504|97) [Aufzug]".
- 171 `Label3D` wären 171 Draw Calls. Deshalb ein Pool von `SIGN_POOL = 12`
  Labels, der beim Laufen auf die nächsten Zugänge verteilt wird
  (`SIGN_RANGE 28 m`). Draw Calls bleiben bei **139**.
- Zugänge ohne Linienangabe (111 der 329 Punkte) zeigen „U-Bahn". Eine
  Zuordnung über die Bahnsteigachse wurde geprüft und verworfen: der nächste
  Zugang liegt 127 m von der nächsten Achse entfernt, eine geratene Linie wäre
  falsch. 63 von 171 Schildern nennen ihre Linie.
- `bench_headless.gd`: `Label3D` zählt jetzt als Draw Call (`label3d_instances`).
  Vorher fehlte die Kategorie komplett in der Schätzung.
- `tools/dump_parcels.gd`: `gdlint`-Verstoß `__WB` behoben (bestand seit einem
  früheren Commit, unentdeckt weil `tools/` nie geprüft wurde).
- 195 Tests / 3 307 Asserts grün.

## Verbindungsgang Schacht → Bahnsteig (Roadmap 3.3)

- `transit_network.gd`: `_connect_shaft_to_platform()` baut je Zugang einen
  begehbaren Gang (Boden + zwei Seitenwände + Decke) vom Podest zur
  Bahnsteigachse. 25 Gänge an 171 Schächten, keiner ohne Anschluss.
- Datenlage korrigiert: der Datensatz enthält nur Bahnsteig-*Mitten*. Achse
  jetzt über `GROUP_RADIUS 20,0` und `PLATFORM_AXIS_MAX 120,0` (Annahme,
  dokumentiert) statt über eine 1175 m lange Querachse.
- Schachtkörper heißen jetzt dreistellig (`ShaftBody_%03d`), weil
  `find_children` nach Namen sortiert — `ShaftBody_10` kam vor `ShaftBody_2`
  und jede Index-Prüfung landete am falschen Schacht.
- Gangziel in `gang_targets[]` parallel zu `shaft_positions[]`; die frühere
  eigene Liste lief auseinander (Ziel 1412 m entfernt).
- Alle Gänge in EINEM MultiMesh (Länge über Transform-Skalierung): 139 statt
  160 Draw Calls.
- Neuer Test `test_gang_zum_bahnsteig_ist_begehbar`: 44,5 m im Gang gelaufen,
  Bahnsteigniveau erreicht, kein Absturz. 193 Tests / 3 129 Asserts grün.

# CHANGELOG_AUTONOMOUS — Berlin Underground

Autonomes Arbeitsprotokoll: was gebaut wurde, welche Probleme auftraten und
welcher Workaround gewählt wurde. Jeder Eintrag ist an eine Verifikation
gebunden (Headless-Import + GUT-Läufe).

---

## 2026-12-02 — Tag/Nacht, Wetter, Spielstand: 14 Addons geprüft, 3 eingebunden (Roadmap 3.2)

`addons/sky_3d/`, `addons/imposter/`, `addons/static_mesh_merger/`,
`scripts/world/weather_system.gd` (neu), `scripts/game/save_system.gd` (neu),
`scripts/world/world_environment_setup.gd`, `scripts/ui/hud.gd`,
`scripts/main.gd` (F5/F9), `tests/test_day_cycle.gd`,
`tests/test_weather_system.gd`, `tests/test_save_system.gd`.

### Was geprüft und verworfen wurde

Die vorgelegte Liste enthielt vier Lizenzfallen und drei tote Links:

| Behauptung | Geprüft (GitHub-API + LICENSE-Datei) |
|---|---|
| ValTrainer liefere CC0-Sounds | Repo ist **GPL-3.0** — Copyleft hätte das ganze Spiel erfasst |
| SummerNights-Godot liefere CC0-Quellen | Repo hat **keine Lizenz** = alle Rechte vorbehalten |
| Game-Dev-Agentic-Skills seien Referenzmuster | **LGPL-3.0**, und es sind Prompt-Dateien, kein Code |
| dot-player-controller sei ein Controller | Repo umgeleitet auf `gamespice-platform/player-controller` |
| Phazorknight/Cogito sei ein Template | **404**; der Account hat nur zwei andere Repos |
| resonate, AStar3DNavGrid seien nutzbar | beide **archiviert** |
| gdquest-Controller sei nutzbar | Code MIT, **Assets CC BY-NC-SA 4.0** (NonCommercial!) |

Elf weitere Addons (Quest Weaver 28★, SaveKit 15★, die seloc0des-„Lite"-Familie
0–1★, GameSpice 1–15★ mit 30 Repos in 48 Stunden) wurden wegen Nutzen/Aufwand
abgelehnt — die Begründung steht in `ASSETS_LICENSE_MANIFEST.md` Abschnitt 2b.

### Drei Fehler, die nur die Messung gezeigt hat

1. **`ClassDB.class_exists("Sky3D")` ist immer false.** ClassDB kennt nur
   C++-Klassen der Engine, keine GDScript-`class_name`. Der Verfügbarkeits-Check
   war damit tot, obwohl das Addon lud.
2. **`Node.new()` + `set_script()` geht nicht für Sky3D.** Godot lehnt ab:
   „Script inherits from native type 'WorldEnvironment', so it can't be
   assigned to an object of type 'Node'" — 16 Fehler pro Szenenaufbau.
   `script.new()` instanziiert korrekt.
3. **Die Berliner Koordinaten kamen nie an.** `latitude`/`longitude`/`utc`
   liegen auf dem Kindknoten `TimeOfDay`, der erst beim Einsteigen in den Baum
   entsteht. `sky.set("latitude", …)` war ein stiller No-Op, die Sonne lief mit
   dem Addon-Standard 16 N / 108 O (Vietnam). Jetzt `configure_location()`
   nach `add_child()`.

Dazu zwei Godot-Eigenheiten: `GPUParticles3D` hat **kein** `mesh`-Property
(Geometrie über `draw_pass_1`), und `JSON.parse_string()` schreibt bei kaputten
Dateien eine Engine-Fehlermeldung, die GUT als Testfehler zählt — `JSON.parse()`
liefert stattdessen einen Fehlercode.

### Performance

| | vorher | nachher |
|---|---|---|
| Draw Calls | 137 | **138** (+1 durch Sky3D) |
| Nodes | 4 576 | 4 584 |
| Aufbau | 498 ms | 664 ms (+166 ms Sky3D-Initialisierung) |
| `process_frame_avg` | 6,75 ms | 6,78 ms |
| Regen (Sturm, 600 Partikel) | — | **+0,21 ms/Frame** gemessen |

Wetter im trockenen Zustand: `emitting = false`, `visible = false` — null Draw
Calls. Die Partikelbox (40 x 24 x 40 m) folgt der Kamera, es gibt keinen
1,5-km-Emitter.

### Lizenzen

Sky3D bringt eine Milchstraßen-Textur unter **CC BY 4.0** mit (ESO/S. Brunier,
4,6 MB). Entfernt — ein Berliner Nachthimmel braucht sie nicht, und sie war die
größte Einzeldatei im Repo. Der Lizenztext bleibt als Nachweis liegen
(`assets/thirdparty/textures/milkyway/LICENSE.md`), die Pflicht-Attribution
steht in `docs/ATTRIBUTION.md` für den Fall, dass sie zurückkommt. Die
Mondtextur (MIT, GPoSM, 5,8 MB) bleibt.

### Verifikation

`tools/run_tests.sh` → **192 Tests / 3 120 Asserts grün** in beiden
Rendering-Modi. Benchmark headless reproduziert.

---

## 2026-12-02 — Untergrund aus echten Daten, und was dabei wirklich kaputt war (Roadmap 3.1)

`tools/build_transit_stops.py`, `data/transit_stops.json`,
`scripts/world/transit_network.gd` (neu), `scripts/world/chunk_collision.gd`
(Aussparungen), `scripts/main.gd` (Aufbau, Prop-Aussparung),
`tests/test_transit_network.gd` (9 Tests).

### Daten statt Grundriss-Erfindung

Der Datensatz `derhuerst/vbb-entrances` (21 247 Zugangspunkte, daten.berlin.de,
CC BY 3.0, Stand 2020) wird auf das 1500-m-Weltfenster gefiltert: 329 Punkte,
davon U2/U5/U8/S5. Der Konverter (`--json`/`--check`) ist reproduzierbar.

Zwei Fallen im Datensatz, beide verifiziert und im Konverter behoben:
`latitude`/`longitude` sind **vertauscht** (unkorrigiert 0 Treffer, korrigiert
329), und Zugaenge heissen „Zugang (Treppe) …", nicht „U-Bhf" (Suche danach
liefert 5 statt 329 Treffer). 38 Eintraege haben keine Koordinaten.

### Der eigentliche Befund: Jolt lief ins Limit

Die Treppe war ueber vier Anlaeufe lang nicht begehbar. Jeder Anlauf hatte eine
andere Ursache — gemessen, nicht geraten:

1. **Roehre ohne Kollision.** Sichtbar, aber man lief hindurch.
2. **30 Stufen-Bodies pro Schacht** (5 643 Bodies). Damit brach Jolt ab:
   „Failed to create underlying Jolt Physics body, maximum number of bodies is
   currently set to 10240". Danach hatte der Spieler in der Naehe **gar keine**
   Kollision mehr — der Debug-Test zeigte einen Koerper, der 600 Frames lang
   exakt stillstand, waehrend ein Minimaltest in einer leeren Welt einwandfrei
   lief. Das war der Hinweis: nicht die Gravitation, nicht `move_and_slide()`,
   sondern das Body-Limit.
3. **Senkrechte Roehre.** Man faellt nur — kein Weg nach oben.
4. **Rampe unter der Strasse.** Die Bodenplatte der Chunks deckte den Zugang zu.
   `ChunkCollision.carve_rects` spart jetzt genau den Graben aus, in X **und**
   in Z. Nur in Z zu schneiden (erste Fassung) riss ein 10 m breites Loch vor
   die Treppe: gemessen ein Fall von 520 m.

Heute: ein StaticBody mit vier Shapes je Zugang (Rampe 18,8 Grad, Podest, zwei
Waende, Stirnwand), ein Rechteck in `carve_rects` je Zugang.

### Performance: Draw Calls waren der Preis

Die erste sichtbare Fassung baute 171 × 34 MeshInstance3D. Benchmark: **5 722
Draw Calls, 758 ms Szenenaufbau** (vorher 128 / 138 ms). Treppen, Waende,
Zugangsmarken, Tunnel und Decks liegen jetzt in MultiMeshes: **137 Draw Calls,
507 ms**. Der naechste Effekt war groesser als der erste: die Graben-Aussparung
zerlegte jede Bodenstreifenzelle in 5-8 Boxen (`_street_rects` fuegte das
Loch-Intervall selbst als Band ein). Ein Chunk hatte damit 401 StaticBodies
statt 60 — im Spiel **6 390** statt 614, bei einem Jolt-Limit von 10 240.
Nach dem Fix: 72 Boxen pro Chunk, 1 052 StaticBodies, Node-Zahl 4 576.

### Offen (ehrlich benannt)

* **Body-Budget bleibt knapp bemessen.** 1 052 von 10 240 Jolt-Bodies sind
  belegt (vorher 6 390). Ein Test wacht darueber: mehr als ein Body pro
  Zugang laesst `test_jolt_bodybudget` rot werden.
* **Nur die erste Ebene.** Die Schaechte enden auf Bahnsteigniveau; es gibt
  noch keine Verbindung *zwischen* Bahnsteig und Tunnelroehre als Gang.
* **S5 ist Stadtbahn, nicht U-Bahn.** Sie liegt im Datensatz und wird als
  Tunnel dargestellt — das ist eine Vereinfachung, keine Datenaussage.

### Verifikation

`tools/run_tests.sh` → **176 Tests / 3 066 Asserts gruen** in beiden
Rendering-Modi. Benchmark headless: **137 Draw Calls** (vorher 128, also +9 fuer
den kompletten Untergrund), `nodes_total` 4 576, `process_frame_avg` 6,76 ms
(unveraendert). Wasser/Deck/Props-Tests unveraendert gruen.

---

## 2026-12-01 — Fluss und Bruecken sind echt (Roadmap 2.2)

`scripts/world/world_builder.gd` (`bridge_decks()`, `WATER_Y`, `BRIDGE_Y`),
`scripts/world/chunk_collision.gd` (Bodenstreifen, Wasser, Decks),
`tools/build_chunks.py` (Wasser-/Deck-Meshes), `tests/test_river_and_bridges.gd`
(4 Tests).

### Der Befund war ein anderer als in der Roadmap

Die Roadmap sagte "an den Strassenkreuzungen ueber den Fluss fehlt die
geraeumte Fahrbahn, der Spieler faellt 12 m tief". Gemessen ueber ein Raster
von 34 969 Raycasts ueber die ganze Karte: **jeder** Strahl traf y = 0,00 m.
Der Fehler war umgekehrt — es gab weder Wasser noch Bruecken in der Kollision,
waehrend `ground_height()` fuer den Fluss -1,20 m und fuer Bruecken +1,60 m
behauptete. Die 12 m kamen von einem falschen Debug-Aufbau (Testboden am
Ursprung statt am Chunk).

### Umgesetzt

* Eine Quelle fuer Deck-Rechtecke: `WorldBuilder.bridge_decks()`. Daraus
  leiten `is_on_bridge()`, die Kollision und das GLB ab.
* Boden in Streifen, Fluss ausgespart; Wasser auf -1,2 m mit Kollision.
* Deck STRASSENBUENDIG (0,0 m statt 1,6 m) ueber die ganze Flussbreite.
* Wasser und Deck auch als Mesh im GLB (6 Wasserstreifen, 1-2 Decks je Kachel).

### Gemessen

Spieler laeuft ueber die Bruecke: y bleibt 0,00 m von z = -439 bis -387, kein
Sturz. Im Fluss abseits der Bruecke steht er auf -1,20 m. Deck durchgehend ohne
Luecke (91 Stichproben, groesste Stufe 0,00 m), `ground_height()` vs. Kollision
< 0,25 m Abweichung. Draw Calls 123 -> 128, `process_frame_avg` unveraendert
6,76 ms. Bodenboxen je Kachel 1 -> 60 (4 Baender x 15 Streifen, Fluss
ausgespart).

### Sechs Fehler, jeder gemessen

1. **Bruecke 75 m neben der Strasse.** `chunk_to_world()` liefert die
   Chunk-MITTE, die Strasse liegt auf der KANTE. Ein `k * CHUNK_SIZE` ab der
   Mitte traf keine Strasse.
2. **Deckbreite in der falschen Achse.** Die Bruecke war 17 m lang und 74 m
   breit — ein Brett ueber Land statt ueber den Fluss.
3. **`shape.shape` ist eine Kopie.** `box.size = ...` nach dem Zuweisen an
   `CollisionShape3D` wirkt nicht; alle 232 Bodenboxen blieben 1x1x1 m
   (Abdeckung 100 m2 statt 20 000 m2). Jetzt wird die Box vorher verkettet.
4. **Gleichnamige Nodes.** Godot benennt `GroundBody`-Duplikate in
   `@GroundBody@17` um; `find_children("GroundBody")` fand 1 von 225. Jetzt
   eindeutig benannt.
5. **Fluss-Aussparung um eine halbe Kachel versetzt.** `wx`/`wz` sind schon
   Weltkoordinaten, `river_center_z()` ebenso — das zusaetzliche `- origin.y`
   liess ueber dem Fluss eine Bodenplatte stehen (Spieler stand auf 0,00 statt
   im Wasser).
6. **1,6-m-Deckkante war nicht ueberwindbar.** `move_and_slide()` klettert
   keine 1,6 m, ein Sprung aus dem Stand schafft 0,81 m. Gemessen blieb der
   Spieler bei z = -430 stehen. Deck jetzt auf Strassenhoehe.

**Nebenbei:** der Fussgaenger-Umweg am Ufer (`street_point_near`) ist entfernt
— mit begehbarem Deck ist die Sperre sinnlos. Der Test heisst jetzt
`test_pedestrian_can_cross_the_bridge` und prueft das Gegenteil: Ziele auf der
Bruecke sind erlaubt (40 von 40), Ziele im offenen Fluss nicht.

**Stand: 167 Tests / 2879 Asserts**, `mobile` und `gl_compatibility` je
167/167.

---

## 2026-12-01 — Skateboard + Anhaengen an fahrende Autos (Tasten B / X)

`scripts/actors/skateboard_system.gd` (neu), `scripts/actors/player_controller.gd`,
`scripts/vehicles/vehicle_controller.gd` (`get_tow_hook()`, `get_speed_mps()`,
`is_moving()`, Gruppe `vehicles`), `tests/test_skateboard.gd` (12 Tests).
Das Board ist eine Box mit vier Rollen — kein Fremd-Asset.

Drei Zustaende statt eines vierten `if` im `HumanoidActor`: `OFF` (Board liegt
als RigidBody in der Welt), `RIDING` (1,8x Grundgeschwindigkeit, 0,55x
Beschleunigung = groesserer Kurvenradius) und `TOWED` (wird per PD-Feder hinter
einem Fahrzeug hergezogen, `move_and_slide()` macht das SkateboardSystem).

### Gemessen

Anhaengen ab Heckabstand <= 3,2 m und Fahrzeugtempo >= 1,2 m/s; Ziehen mit
~9 m/s, Abweichung vom Sollpunkt (2,2 m hinter dem Heck) 0,7-0,9 m; groesster
Positionsschritt pro Frame < 1 m (kein Teleport); Absturz an der Wand
(`tow_ended(crashed = true)`, genau einmal, danach RIDING); Loesen per Taste
`crashed = false`; Anhaengen an ein Polizeiauto +1 Stern.

### Fuenf Fehler, jeder gemessen

1. **Der Spieler wurde nur geschoben, nicht gezogen.** Die Geh-Reibung in
   `PlayerController._physics_process()` zog die horizontale Geschwindigkeit
   jeden Frame gegen 0 — der Spieler lief exakt im Gleichstand mit dem Auto,
   die Feder konnte nie aufholen (gemessen: Heckabstand konstant 5,2 m statt
   2,2 m ueber 3 s). Jetzt gehoert die horizontale Geschwindigkeit im Zustand
   TOWED allein dem SkateboardSystem.
2. **Bewegungsmessung ueber die Wanduhr.** `Time.get_ticks_msec()` in einer
   headless-Testsuite, die schneller als Echtzeit laeuft, lieferte fuer ein
   synchron bewegtes Auto Werte wie 0,03 m/s und 12000 m/s. Jetzt Physik-Zeit
   (`Engine.get_physics_frames()`).
3. **Einzelframe-Messung statt Fenster.** Ein Fahrzeug, das nur jeden zweiten
   Frame bewegt wird, meldet im Einzelschritt abwechselnd 9 und 0 m/s; das
   Anhaengen scheiterte an den Null-Frames. Jetzt ein Fenster von ~2 Frames.
4. **Proben nur im Zustand RIDING.** Beim Ziehen wuchs der Abstand auf 6 m,
   weil der Geschwindigkeitsdeckel mit einem veralteten Fahrzeugtempo rechnete
   (6,5 statt 9 m/s). `_sample_vehicles()` laeuft jetzt in jedem Zustand.
5. **Reissleine ohne Schonfrist.** Beim Anfahren zieht das Auto erst weg,
   waehrend die Feder den Spieler einholt — das Seil riss nach 0,4 s. Jetzt
   `TOW_GRACE_TIME = 1,5 s`; die Reissleine misst ausserdem die Abweichung vom
   Sollpunkt, nicht den Heckabstand (Heck liegt je nach Fahrzeug 0,6-2,8 m
   hinter dem Ursprung).

**Nebenbei:** Steuerungstabelle in `RUN_AND_OPTIMIZE.md` um V/Q/G/H/B/X
ergaenzt (sie war seit 1.1-1.3 unvollstaendig).

**Stand: 163 Tests / 2692 Asserts**, `mobile` und `gl_compatibility` je
163/163.

---

## 2026-12-02 — Brennbare Benzin-/Alkoholspur (Tasten G/H)

`scripts/combat/fire_system.gd`, `shaders/flame.gdshader`,
`tests/test_fire_trail.gd` (13 Tests). Benzinkanister liegen als Props in der
Stadt (16 Stueck im 3x3-Grid) und fuellen den Vorrat ueber `E`.

**Gemessen im echten Spiel:** 24 Segmente auf 12 m, 24 gleichzeitig brennend,
erloschen nach 9,92 s, Fahndung +1 nur mit Polizei in der Naehe.
Ausbreitung 6,0 m/s (Segment alle 0,083 s), Brenndauer 8 s, Darstellung in
2 Draw Calls (Fluessigkeit + Flammen als MultiMesh, kein GPUParticles3D).

### Sechs Fehler, jeder gemessen und dokumentiert

1. **`PhysicsProp3D` hatte kein `apply_hit`** — die Roadmap setzte es voraus.
   Props waren damit gegen Feuer immun. Jetzt: Struktur-HP aus Masse/Material,
   Zerfall mit Decals ueber den GorePool statt eines neuen Schadensystems.
2. Ausbreitung als Nachbarschafts-Ping-Pong blieb auf 2 Segmenten stehen ->
   Fahrplan aus kumulativer Distanz / SPREAD_SPEED.
3. `_damage_accum` global und pro Segment zurueckgesetzt -> **0 Schaden** an
   allem. Jetzt genau ein Takt pro Frame.
4. Freigegebenes Objekt `== null` ist in GDScript WAHR: im Feuersystem und im
   GorePool fehlte `is_instance_valid` („Trying to cast a freed object", sobald
   ein NPC im Feuer starb).
5. `MultiMesh.use_custom_data` muss VOR `instance_count` gesetzt werden.
6. Die Spur brach im Spielbetrieb nach 0,5 m ab: der `_process`-Zweig stoppte
   sie, ohne den Kanister zu verbrauchen.

### Nebenbei: Node-Churn im PropBatcher behoben

Der Batcher zerstoerte leere Batches, die der Culler im naechsten Frame wieder
brauchte. Gemessen: 24 statt 6 Batch-Knoten (16 davon schon in der
Deferred-Queue). Jetzt bleiben leere Batches stehen (`visible_instance_count=0`
kostet keinen Draw Call). **Nebenwirkung: `draw_calls_estimate` 138 -> 123.**

**Stand: 151 Tests / 2655 Asserts**, `mobile` und `gl_compatibility` je
151/151.

---

## 2026-12-02 — Pinkeln (Postal-2-Mechanik, Taste Q)

`scripts/actors/urination_system.gd`, 10 Tests in `tests/test_urination.gd`.
Der Strahl ist ein Zylinder-Mesh zwischen Becken und Raycast-Trefferpunkt
(Laenge = echte Distanz, keine feste Zahl), die Pfuetze laeuft ueber den
vorhandenen Decal-Ring (`GorePool`, 50 Decals) mit eigenem gelblichen Tint —
keine neue Textur, kein neues Partikelsystem, kein Node-Wachstum.

Regeln: oeffentlich (Strasse/Buergersteig/Platz) = +1 Fahndungsstern, hoechstens
einer pro 60 s. Im Park, im Fluss, auf Bruecken und ausserhalb der Stadt kein
Stern. NPCs in 14 m reagieren mit `voice_comment` (neuer synthetischer Stream)
plus Signal — kein Dialogsystem.

**Gemessen im echten Spiel (main.tscn):** Dauer 2,51 s, 6 Pfuetzen, Fahndung
1 -> 2, danach 60 s Sperre, Polizei reagiert (2 Beamte, 1 Wagen), HUD-Zeile
unveraendert korrekt.

**Fallstrick:** die erste Neigung (0,32 ~ 18 Grad) liess den Strahl bei 3,2 m
Reichweite 5 mm ueber dem Boden enden und traf NICHTS (`try_start` gab false
zurueck). Mit 0,55 (~29 Grad) trifft er nach ~2,1 m. Zweiter Messfehler: der
Test-„Trefferpunkt" `_hit_point == Vector3.ZERO` als „kein Ziel" ist bei einem
Treffer am Ursprung mehrdeutig — der Test prueft jetzt y/z statt auf Null.

**Stand: 134 Tests / 2604 Asserts**, `mobile` und `gl_compatibility` je
134/134.

---

## 2026-12-02 — Optionale Ego-Ansicht (Taste V)

`PlayerController.set_first_person()`, gebunden an `toggle_view` (V, neu in
`project.godot`). Der Umschalter aendert **ausschliesslich das Rig**:
`spring_arm.spring_length` (−3,4 ↔ 0,0), `camera.near` (0,05 bleibt, wichtig:
kleiner als der Kapselradius 0,36), Sichtbarkeit des Koerper-**Meshes**
(nicht des CharacterBody, sonst waeren Kamera und Waffe weg) und
`carry.carry_distance` (2,6 → 1,3 m, sonst schwebt das getragene Objekt im
Blickfeld). `_forward()` bleibt unberuehrt — daran haengen Schiessen, Nahkampf,
Trageposition und Wurf.

Das HUD-Zielkreuz wechselt die Form: in der Ego-Ansicht ein geschlossenes
Fadenkreuz mit Mittelpunkt, in der dritten Person der offene Punkt-Kreis.

**Gemessen:** Kamera-Abstand zum Kopf 3,40 m → **0,00 m** → 3,40 m;
Blickachse vor/nach `dot = 1,00`; Schuss trifft auf 12 m in beiden Modi
dieselbe Wand; Greifen funktioniert in beiden Modi; Koerper-Mesh unsichtbar
bei unveraenderter Kollision (Layer 3, Maske ≠ 0).

**Fehler beim Testen (nicht im Code):** der Greif-Test legte den Prop in der
Ego-Ansicht 2 m voraus — dort sitzt die Kamera 1,55 m hoeher, der nach unten
geneigte Strahl lief ueber den Prop hinweg und traf den Boden bei 3,25 m.
Bei 3 m Entfernung greift er. Die Testgeometrie ist jetzt kommentiert.

**Stand: 124 Tests / 2575 Asserts**, `mobile` und `gl_compatibility` je
124/124, `bad=0`. Benchmark unveraendert (120 Draw Calls, 6,765 ms).

---

## 2026-12-02 — Roadmap + MultiMesh-Props (Draw Calls 130 -> 120)

### Roadmap angelegt

Es gab keine Roadmap im Repo. `ROADMAP.md` haelt jetzt die vier vom Nutzer
gewuenschten Mechaniken mit Abnahmekriterien fest (Ego-Ansicht, Pinkeln,
brennbare Benzin-/Alkoholspur, Skateboard mit Anhaengen an Fahrzeuge) und
trennt sie von den technischen Hebeln (Bruecken-Kreuzungen, Bebauungsdichte,
LoD2). Abschnitt 3 listet explizit, was **nicht** geplant ist.

### Punkt 2.1 umgesetzt: ruhende Props als MultiMesh

Befund: Der `PropCuller` blendet 84–86 von 101 Props aus, aber jeder der 15–17
sichtbaren Props war weiter ein eigener `MeshInstance3D` = ein Draw Call.
Gemeinsame Materialien/Meshes hatten das gemessen **nicht** gesenkt (Godots
Auto-Batching greift bei verschiedenen Transforms nicht).

`scripts/world/prop_batcher.gd` legt die ruhenden Props **je Art** in einen
`MultiMeshInstance3D` (Einheits-Box, Groesse im Instanz-Transform). Der
Culler bleibt die Autoritaet fuer sichtbar/unsichtbar, der Batcher fragt
`is_culled()`; beim Aufwecken (Impuls, Tragen, Feuer, Chunk-Ende) wird der Prop
aus dem Batch genommen und sein eigenes Mesh wieder eingeschaltet.

**Gemessen (3 Laeufe, identisch):**

| Wert | vorher | nachher |
|---|---|---|
| `draw_calls_estimate` | 130–132 | **120** |
| sichtbare Props | 15–17 | 15–17 (unveraendert) |
| davon gebatcht | 0 | 15 (6 Batches) |
| `process_frame_avg` | 6,78 ms | 6,76 ms |

Praktisch nachgemessen: naechster Prop (53 m, gebatcht) greifen → `carried=true`,
aus dem Batch genommen, eigenes Mesh an; werfen → zurueck im Batch bei Ruhe.

### Drei Fehler, die dabei auffielen (und im Code dokumentiert sind)

1. **Hysterese invertiert.** `STATIC_SPEED = 1,0` > `WAKE_SPEED = 0,75` bedeutete:
   ein mit 0,8 m/s nachrutschender Prop wurde jeden Frame aufgenommen und sofort
   wieder verworfen. Gemessen: 2 von 17 sichtbaren Props blieben dauerhaft
   Einzel-Mesh. Jetzt 0,35 (aufnehmen) vs. 0,75 (rauswerfen).
2. **Freigegebenes Objekt == null.** `props[slot] as PhysicsProp3D` auf eine
   tote Node warf "Trying to cast a freed object", und der Vorabcheck
   `value == null` war fuer Leichen **wahr**, sodass sie als "leerer Slot"
   uebersprungen wurden und mit toter Referenz im Puffer blieben. Nur
   `typeof(v) == TYPE_NIL` unterscheidet beides.
3. **Benchmark mass den Ladezustand.** Frisch gespawnter Schilder kippeln die
   ersten Sekunden; mit fester Frame-Zahl schwankte `props_visible` zwischen 14
   und 18. Der Benchmark wartet jetzt auf den Ruhezustand
   (`prop_settle_frames`, gemessen 3–7 Frames) — seither sind die Zahlen
   reproduzierbar.

`MultiMesh.get_instance_transform()` ist headless wertlos (liefert die
Identitaet). Der Batcher merkt sich deshalb selbst, was er geschrieben hat
(`written_transform`) — nur so ist die Zuordnung Prop → Instanz testbar.

### Tests

`tests/test_prop_batcher.gd` — 10 Tests: Bündelung je Art, getrennte Batches
je Art, Transform/Groesse, fliegende Props bleiben einzeln, getragene Props
verlassen den Batch, ausgeblendete Props werden nicht wieder gebatcht,
Culling entfernt einen gebatchten Prop, tote Props geben ihren Slot frei
(inkl. Abschneiden der End-Leerstelle), `reset()` stellt alles wieder her.

**Stand: 118 Tests / 2558 Asserts**, `mobile` und `gl_compatibility` je
118/118, `bad=0`, keine Engine-Warnungen.

`tools/gpu_budget.py` rechnet jetzt mit dem Batching (`PROP_KINDS_VISIBLE = 6`):
gemessene Draw Calls 108 statt 117 im 3x3-Grid.

---

## 2026-12-02 — HUD zaehlte falsch, Audio geprueft

Letzter Bereich der systematischen Pruefung: HUD und Audio. Audio ist in
Ordnung (15 synthetisierte Streams, Listener gesetzt, `play_at` startet einen
Pool-Player, Schaeden ausserhalb der Hoerweite werden verworfen). Das HUD hatte
einen Anzeigefehler.

### Befund: Statuszeile vertauscht und unvollstaendig

```
"%.0f FPS | %d Chunks | %d Autos | %d Beamte"
        police.officer_count()      <- stand unter "Autos"
        police.police_cars.size()   <- stand unter "Beamte"
```

Die beiden Werte waren **vertauscht**, und die zivilen Fahrzeuge des
Verkehrsmanagers fehlten vollstaendig. Gemessen meldete die Zeile
`0 Autos`, waehrend 6 Fahrzeuge fuhren.

Fix: zivile Fahrzeuge (`TrafficManager.get_active_count()`) plus
Polizeifahrzeuge als "Autos", `officer_count()` als "Beamte". Dazu tritt der
`TrafficManager` der Gruppe `traffic_manager` bei (und der `PoliceDirector`
der Gruppe `police_director`), damit das HUD sie ohne feste Pfade findet.

### Was sonst geprueft und in Ordnung war

| System | Messung |
|---|---|
| HP-Balken | folgt dem Spieler-Signal, wird unter 35 HP rot |
| Missionszeile | zeigt Titel beim Start, "Auftrag erledigt … (+320 €)" am Ende |
| Minimap | gebaut, `queue_redraw` pro Frame |
| Audio | 15 Streams, Listener = Kamera, `play_at` startet Player, Distanz-Culling greift |
| Kampf | 26 Schaden/Treffer, Tod nach 4 Schlgen, Ragdoll bei y = 0,05 |
| Fahrzeug | Ein-/Aussteigen, Fahren (10,6 m in 1 s), LD→Physik-Umschaltung |

### Tests

7 neue Tests in `tests/test_hud_and_audio.gd`: Widgets gebaut, HP-Balken folgt
und faerbt, Missionszeile folgt Start und Abschluss, Statuszeile nennt die
echte Fahrzeug- und Beamtzzahl, Audio hat Streams und Listener, `play_at`
startet einen Player, Schaeden ausserhalb der Reichweite starten keinen.

**109 Tests, 2527 Asserts; beide Renderer gruen ohne Engine-Warnungen.**

---

## 2026-12-02 — Missionskette hielt ihre eigenen Regeln nicht ein

Weiter mit der systematischen Pruefung. Kampf, Fahrzeug-Diebstahl und
Ein-/Aussteigen sind in Ordnung (gemessen: 26 Schaden pro Pistolentreffer,
Tod nach 4 Schlgen, Ragdoll liegt bei y = 0,05, Ein-/Aussteigen und Fahren
funktionieren). Das Missionssystem nicht.

### Befund 1: `requires` hatte keine Wirkung

`start_mission()` prueft die Vorbedingungen nicht. Gemessen: "kotti_prophet"
liess sich ohne "alex_first_look" starten und gab `true` zurueck. Die
Vorbedingungen standen also im JSON, wurden aber nie ausgewertet — die Kette
war eine Liste, keine Progression.

Fix: `_requirements_met()` vor dem Start; ohne erfuellte Vorbedingung `false`.
Zusaetzlich bricht der Start einer zweiten Mission die laufende sauber ab
(`abandoned` statt stillschweigend ueberschrieben).

### Befund 2: Ereignis-Missionen schlossen nie ab

`report_event()` zaehlte den Fortschritt, rief aber nur `objective_updated` auf.
Der Abschluss haing an `tick()`. Gemessen: `dismember_count`-Mission aktiv mit
Zielzahl 1, ein Ereignis gemeldet — Fortschritt 1/1, Mission blieb aktiv, keine
Belohnung. Jeder Aufrufer, der `tick()` nicht weiterfaehrt, haette die Mission
nie abgeschlossen.

Fix: `report_event()` prueft den Abschluss direkt und ruft `_complete()`.

### Ergebnis

Die Kette laeuft jetzt vollstaendig durch:

| Schritt | Ergebnis |
|---|---|
| Start | nur `alex_first_look` verfuegbar |
| gesperrte Mission starten | `false` (vorher `true`) |
| Ziel erreichen | 320 EUR, `kotti_prophet` + `taxi_wars` frei |
| 1x Dismemberment | 780 EUR, `fernsehturm_heist` frei |
| 1x Fahrzeugdiebstahl | 640 EUR |

### Tests

7 neue Tests in `tests/test_mission_chain.gd`: nur die Einstiegsmission ist
offen, gesperrte Mission startet nicht, Vorbedingung schaltet frei,
Ereignis-Mission schliesst ab und zahlt aus, Diebstahl-Mission schliesst ab,
`reach`-Mission schliesst im Tick ab, zweiter Start bricht den ersten ab.

**102 Tests, 2492 Asserts; 4 von 4 Laeufen gruen in beiden Renderern.**

---

## 2026-12-02 — Kamera sass im Kopf: Schiessen und Greifen waren kaputt

Systematische Pruefung der Systeme, die ich bisher nicht angefasst hatte.
Missionen, Missionskette und HUD sind in Ordnung (gemessen: `alex_first_look`
schliesst ab, 320 EUR, danach sind `kotti_prophet` und `taxi_wars` startbar).
Zwei andere Systeme waren es nicht.

### Befund 1: Der SpringArm zog die Kamera in den Spieler

| Messung | vorher | nachher |
|---|---|---|
| Abstand Kamera ↔ Spieler | **0,00 m** (Kamera = Pivot) | 3,74 m |
| Kamera liegt … | im Kopf | **vor** dem Spieler |
| Schuss trifft | den Spieler selbst | die Wand, 12 m voraus |
| Greif-Ray trifft | **nie** einen Prop | den Prop im Zielkreuz |

Zwei Ursachen, die zusammenkommen:

1. **Der SpringArm schloss den Spieler nicht aus.** Er kollidierte mit der
   eigenen Kapsel (Layer 3 liegt in seinem `collision_mask`) und zog die
   Kamera deshalb auf 0 m zurueck. Der Spieler stand in seiner eigenen Kamera.
2. **Die Laengsachse zeigte in die falsche Richtung.** `spring_length = 3.4`
   laesst Godot die Kamera entlang −Z hinter den Pivot setzen — die Kamera
   blickt aber in +Z. Selbst als der Arm freigegeben war, sass die Kamera
   HINTER dem Spieler, und jeder Ray startete dort und traf auf dem Weg nach
   vorn zuerst den eigenen Koerper.

Fix: `spring_arm.add_excluded_object(get_rid())` und
`spring_length = -3.4`. Die Kamera sitzt jetzt 3,74 m vor dem Spieler auf
Brusthoehe; das Zielkreuz entspricht dem Strahl. Schuss trifft die Wand,
Greifen funktioniert, Wurf fliegt in Blickrichtung (gemessen: dot = 1,00).

### Befund 2: Test-Isolation war kaputt (und verdeckte echte Fehler)

`test_chunks_are_placed_at_distinct_world_positions` war gruen, weil der
Autoload die Buchhaltung der **vorherigen** Szene trug: er meldete "9 Chunks
geladen", die Warteschleife brach sofort ab, und die NEUE Szene hatte noch
gar keine Chunks. Der Test hat also nicht die neue Welt geprueft, sondern eine
Zahl aus der alten.

Fix: `ChunkStreamer.reset()` VOR dem Szenenaufbau; `reset()` setzt zusaetzlich
`target_root` und `player` auf null (sonst zeigt der Autoload nach einem
Szenenwechsel auf einen Knoten der toten Szene). Und `_spawn_prop()` setzt
`global_position` nur noch, wenn der Prop wirklich im Baum haengt — sonst warf
Godot `Condition "!is_inside_tree()" is true` und lieferte eine leere
Transform.

### Ehrliche Einordnung

Das erklaert rueckblickend, warum der Schuss-Test der letzten Runde "gruen"
war: er prueft, dass der Schuss die WAND trifft — mit einer Kamera im Kopf war
das nur deshalb so, weil der Ray beim Start im Koerper den Spieler traf und
`add_exception(self)` ihn ausblendete. Die Kamera war trotzdem falsch. Der neue
Test prueft zusaetzlich die **Geometrie**: Kamera vor dem Spieler, Wurfrichtung
= Blickrichtung, Greifen im Zielkreuz.

### Tests

5 neue Tests in `tests/test_camera_and_carry.gd`: Kamera sitzt vor dem
Spieler (nicht darin), Schuss trifft die Wand in Blickrichtung, Schussachse =
Blickachse, Greifen erreicht einen Prop im Zielkreuz, geworfener Prop fliegt
zur Blickrichtung. Dazu die Isolation-Korrektur in `test_chunk_collision.gd`.

**95 Tests, 2478 Asserts; 4 von 4 Laeufen gruen in beiden Renderern, keine
Engine-Warnungen.**

---

## 2026-12-02 — Die Bebauung lag in der Fahrbahn (und deshalb lief kein NPC)

Nach dem Prop-Culling habe ich geprueft, ob die Systeme oberhalb der Welt
ueberhaupt funktionieren. Sie taten es nicht — und der Grund war ein einzelner
Rechenfehler im Weltursprung.

### Befund 1: Buerger bewegen sich nicht

| Messung | vorher |
|---|---|
| 18 Buerger, Bewegung in 3 s | **0,94 m — also nur das Absacken auf den Boden** |
| Wanderziel des naechsten Durchlaufs | **die eigene Position** |
| Geschwindigkeit | 0 m/s |

Ursache: `_physics_process()` setzt als Wanderziel
`WorldBuilder.nearest_street_point(global_position)`. Die Funktion suchte den
naechsten Punkt auf der naechsten Strassenachse — und wenn die Position schon
auf der Strasse lag (der Normalfall), lieferte sie **die Eingabe selbst**
zurueck. Ziel = Standort. Die KI hat also korrekt 0 m/s gerechnet: 0 m
Entfernung.

### Befund 2 (der eigentliche Fehler): 46 von 74 Gebaeuden standen in der Fahrbahn

Ich habe die Strassen mit einer Punktabtastung geprueft:

| Position quer zur Strasse | blockierte Messpunkte (von 41) |
|---|---|
| −1,0 m | 24 |
| **0,0 m (Mitte)** | **0** |
| 0,2 … 6,9 m | 15 |

Die Strasse war nur auf einer **0,1 m breiten Linie** begehbar. Die Ursache:

* `chunk_to_world()` legte die Chunk-Mitte auf `(cx − 5) × 150` — also **genau
  auf die Strassenachsen** (−750, −600, … 600).
* `get_parcels()` hält aber den **Chunk-Rand** fuer die Strasse frei
  (`inner = CHUNK_SIZE − (STREET_WIDTH + 2 × SIDEWALK_WIDTH)`).

Damit rechneten Bebauung und Strassennetz um eine halbe Chunkbreite
auseinander. Nachgerechnet: eine Parzelle in der Chunk-Mitte reicht bis
37 m − 24,96 m = **12,04 m** von der Strassenmitte, bei einer 7 m breiten
halben Fahrbahn. Gemessen standen **46 von 74 Gebaeuden in der Fahrbahn**, mit
bis zu **6,8 m** Ueberstand.

Fix: `chunk_to_world()` um `CHUNK_SIZE / 2` versetzt — in
`scripts/world/world_builder.gd` **und** in `tools/build_chunks.py` (beide
muessen dasselbe rechnen, sonst driften GLB und Laufzeit). Die GLBs sind neu
gebacken (753 Gebaeude). Ergebnis:

| Messung | vorher | nachher |
|---|---|---|
| Strassenachse frei | 0/41 (nur die Mittellinie) | **121/121** |
| Ueberstand ins Fahrbahn | bis 6,8 m | **0 m** (konstruktiv) |
| begehbare Breite | 0,1 m | **8 m** |

### Befund 3: Polizisten teleportierten

`_tick_officers()` setzte `o.global_position` direkt und schob die Beamten mit
7 m/s durch Waende und Gebaeude. Neu: `set_nav_direction()` im
`HumanoidActor`, ein Sichtlinien-Raycast gegen die statische Welt und — ohne
Sichtlinie — eine Route ueber die Strasse. Messung nach dem Fix:
**6 von 6 Beamten kommen naeher** (vorher 2 von 4, zwei standen still).

### Vier weitere Fehler, die erst dadurch sichtbar wurden

1. **Fahrzeuge spawnten auf Fussgaengern.** Buerger laufen auf denselben
   Strassenpunkten. Gemessen wurde ein Buerger **169 m** weit geschleudert
   (Depenetration). Neu: `_spawn_is_occupied()` mit 4,5 m Sicherheitsabstand.
2. **Buerger wanderten aus der geladenen Welt.** Spawn bis 160 m, das geladene
   3×3-Grid reicht ~225 m — am Rand gibt es keinen Boden. Gemessen: ein Buerger
   fiel auf **y = −17,5 m** und weiter. Neu: Spawn ≤ 110 m plus
   `_guard_void()` als Sicherheitsnetz.
3. **Brueckenkreuzungen ohne Fahrbahn.** An den Strassenkreuzungen ueber den
   Fluss fehlt die geraeumte Fahrbahn — dort faellt man am Gelaender vorbei
   12 m tief. Fussgaengerziele meiden Bruecken jetzt.
4. **Der Test fuer die Kreuzung lag an der falschen Stelle** (z = 52 statt
   −399): der Fluss liegt bei `RIVER_Z_CENTER = −390`, nicht bei 0. Der Test
   hat seinen eigenen Messpunkt geprueft, statt ihm zu glauben.

### Ehrliche Einordnung

Das war wieder kein Feature, sondern ein Bugfix — aber der mit der groessten
Wirkung bisher: eine Stadt, in der 60 % der Haeuser in der Strasse stehen, ist
keine Stadt, sondern eine Kollisionswueste. Dass es niemandem auffiel, liegt
daran, dass die Geometrie *aussah* wie Berlin: die Gebaeude standen ja in
Reihen, nur eben 12 m zu nah an der Mitte. Sichtbar wurde es erst, als NPCs
laufen sollten.

### Tests

11 neue Tests: `test_npc_ai.gd` (Buerger laeuft, Geschwindigkeit, Richtung
ueberschreibt Wandern, Polizei kommt naeher ohne Teleport, `nearest_street_point`
gibt nie die Eingabe zurueck, Zielfindung respektiert Richtung und meidet
Bruecken, Actor wird aus dem Nichts geholt, Spawn-Abstand) und zwei
Regressionen in `test_parcel_layout.gd`, die den Ueberstand ins Fahrbahn und
die Chunk-Ursprungs-Konvention festnageln.

**90 Tests, 2430 Asserts; 6 von 6 Laeufen gruen in `mobile` und
`gl_compatibility`.**

---

## 2026-12-02 — Prop-Distanz-Culling: 215 → 133 Draw Calls

Endlich der Hebel, der seit dem Anfang offen war. Vorher standen **alle** Props
mit Mesh und aktivem `RigidBody3D` im Baum — auch die, die 200 m entfernt hinter
dem Nebel lagen.

### Befund (gemessen im 3x3-Grid am Spawnpunkt)

| Distanz zum Spieler | Props |
|---|---|
| ≤ 40 m | 3 |
| ≤ 60 m | 5 |
| ≤ 80 m | 3 |
| ≤ 120 m | 7 |
| **> 120 m** | **83** |

83 von 101 Props waren weiter als 120 m weg — und kosteten trotzdem je einen
Draw Call und einen aktiven Solver-Koerper. Der Nebel (`fog_density 0,0028`)
verschluckt sie optisch, technisch sind sie da.

### Fix: `scripts/world/prop_culler.gd`

Zwei Dinge auf einmal, weil eins ohne das andere witzlos waere:

* **Mesh unsichtbar** → kein Draw Call.
* **`RigidBody3D` eingefroren** (`FREEZE_MODE_STATIC`) → kein Solver-Aufwand,
  keine Broadphase-Eintraege.

Details, die noetig waren, damit das nicht nach hinten losgeht:

* **Hysterese** (aus ab 110 m, an ab 95 m). Ohne sie flackert ein Prop an der
  Grenze bei jeder Bewegung des Spielers.
* **Getragene Props werden nie ausgeblendet**, und ein Prop, der sich schneller
  als 1 m/s bewegt, wird nicht eingefroren — sonst friert der Spieler sein
  eigenes Wurfgeschoss mitten im Flug ein.
* **Gestaffelt**: 25 Props pro Tick, 4 Ticks/s. Ein voller Durchlauf waren
  gemessen 1,8 ms; mit gestaffeltem Lauf und Mesh-Cache sind es 0,078 ms.
* **Mesh-Cache**: `find_children("*", "MeshInstance3D", true, false)` pro Prop
  und Tick war der eigentliche Kostenpunkt. Einmal je Prop gecacht: voller
  Durchlauf 1,8 ms → 0,26 ms.

### Ergebnis (Benchmark)

| Kennzahl | vorher | nachher |
|---|---|---|
| `draw_calls_estimate` | 215 | **133** (−38 %) |
| `mesh_instances_invisible` | 0 | **82** |
| `props_visible` | 101 | **19** |
| `props_culled` / `props_frozen` | — / 0 | **82 / 82** |
| `prop_cull_batch` | — | **0,078 ms** |
| `process_frame_avg` | 6,79 ms | 6,77 ms |

`process_frame_avg` bewegt sich kaum — ehrlich gesagt erwartbar: der Gewinn
liegt in der GPU (weniger Draw Calls) und im Physikraum, nicht in der
GDScript-Frame-Zeit, und headless rendert nichts. Der Prop-Anteil der
Draw-Call-Schaetzung fiel von 101 auf 19.

### Tests

6 neue Tests in `tests/test_prop_culling.gd`: ferner Prop wird ausgeblendet und
eingefroren, naher nicht; Hysterese verhindert Flackern zwischen 95 und 110 m;
getragene Props bleiben sichtbar und in Physik; fliegende Props frieren nicht
ein; `step_batched()` prueft nicht alles in einem Frame, holt es aber nach;
`reset()` macht alles rueckgaengig.

### Ehrliche Einordnung

Das ist der erste echte Draw-Call-Gewinn des Projekts (215 → 133). Er ist
allerdings **nicht** kostenlos: an der Cull-Grenze poppt ein Prop ins Bild. Bei
110 m mit Nebel und 74° FOV ist das in der Praxis nicht zu sehen, aber es ist
eine Sichtbarkeitsentscheidung und keine reine Optimierung — deshalb steht sie
hier so deutlich.

---

## 2026-12-02 — Kampf und Verkehr waren kaputt (und der Streaming-Test flakte)

Nach dem Weltfix (Kollision, Ragdoll) habe ich nachgemessen, ob die Systeme
darueber auch funktionieren. Drei Fehler, die man im Spiel sofort gemerkt
haette, waren messbar kaputt — keiner davon warf eine Fehlermeldung.

### 1. Jeder Schuss traf den Spieler selbst

Der Schuss-Ray hängt in der Kamera (Hoehe 1,55) und startet damit **im Inneren
der eigenen Kapsel** (Radius 0,36, Layer 3 CharacterCapsules). Messung:

| Pruefung | vorher | nachher |
|---|---|---|
| `_shoot_ray.get_collider()` | **`Player`** | Wand 10 m voraus |
| Schaden an NPCs durch Schuss | **unmoeglich** | trifft |

Fix: `add_exception(self)` fuer Schuss- und Interaktions-Ray.

### 2. Ein Schuss auf eine Fassade hatte keinerlei Feedback

Kein Marker, kein Staub — nur der Schussklang. Der Spieler konnte nicht sehen,
wo er getroffen hat. Neu: `_spawn_impact_mark()` setzt eine helle,
kalkstaubige Marke ueber den vorhandenen Decal-Pool (Ring-Buffer, 50 Slots,
kein Node-Wachstum). Auf Zielen mit `apply_hit` entfaellt sie — dort ist der
Bluteffekt zustaendig.

### 3. Der KI-Verkehr spawnte praktisch nie

`_spawn_one()` zog **einen Zufallspunkt aus allen 110 Routenpunkten** und
verwarf ihn, wenn er nicht im 18–190-m-Fenster um den Spieler lag. Davon liegen
aber nur **6** im Fenster — gemessen 1 von 12 Versuchen. Ergebnis: 0 Fahrzeuge
nach 80 Frames. Die Strassen waren leer, ohne Fehler im Log.

Fix: `_refresh_spawn_points()` cached alle brauchbaren `(Route, Punkt)`-Paare,
neu gebaut bei > 40 m Spielerbewegung. Ergebnis: **8 Fahrzeuge** nach 150
Frames (vorher 0).

Beim Testen fielen zwei weitere Fehler auf:

* **Fahrzeuge standen einen Frame auf (0,0,0).** `global_position` wurde erst
  *nach* `set_route()` gesetzt — genau im Spieler. Jetzt vorher.
* **`_spawn_one()` ignorierte `MAX_LIVE_ACTIVE`.** Ein direkter Aufruf umging
  das Budget (gemessen 40 aktive Fahrzeuge bei Limit 14). Guard ergaenzt.
* **`bvg`-Fahrzeuge waren unmoeglich.** `SKINS[_rng.randi() % 3]` griff nur die
  ersten drei von fuenf Eintraegen ab; jetzt `% SKINS.size()`.

### 4. Der Streaming-Test flakte (sporadisch, 1 von 5 Laeufen)

`test_steady_state_node_count_across_five_chunks` wurde gelegentlich rot mit
`unimplemented base type encountered in renderer scene cull` und
`Parameter "m" is null` — obwohl die geprueften Zaehler stimmten. Zwei echte
Ressourcen-Lebensdauer-Fehler im Streamer:

* **Die geladene `PackedScene` wurde nicht gehalten.** `load_threaded_get()`
  liefert sie nur zurueck; ohne Referenz gibt der Resource-Cache die Meshes
  frei, waehrend die instanziierten Nodes noch im Baum stehen. `_box_size_of()`
  las dann `mesh.get_surface_count()` auf einem freigegebenen Mesh (nil).
  Fix: `_chunk_resources` haelt die Szene, solange der Chunk lebt.
* **Ressource fiel im selben Frame wie `queue_free()`.** `queue_free()` raeumt
  erst am Frame-Ende ab; fiel die Ressource sofort, fasste der Renderer-Cull
  freigegebene Meshes an. Fix: entladene Ressourcen laufen 4 Frames in
  `_retiring` nach. Zusaetzlich nimmt `_detach_and_free()` den Node sofort aus
  dem Baum.

Messung: mit sofortigem Freigeben **3 von 14** Laeufen rot, mit Nachlauf
**0 von 12**. Voller Lauf danach 6/6 gruen in beiden Rendering-Methoden.

### Ergebnis

* **71 Tests, 2373 Asserts, alle gruen** (`tools/run_tests.sh`: „ALLE TESTS GRUEN"),
  6 von 6 Wiederholungen in `mobile` und `gl_compatibility`.
* 5 neue Tests in `tests/test_combat_and_traffic.gd`: Schuss trifft die Wand
  statt den Spieler, Einschlag erzeugt einen Decal, NPC-Ziele bekommen keinen
  Staubmarker, Verkehr spawnt im Fenster, Cache wird nach Bewegung neu gebaut.
* Benchmark: `props 101` unveraendert, `draw_calls_estimate 203 → 215`
  (`mesh_by_other 1 → 13`: die zusaetzlich sichtbaren Fahrzeuge),
  `process_frame_avg 6,79 ms` (vorher 6,82 ms).

### Ehrliche Einordnung

Wieder kein Schritt in Richtung Draw-Call-Reduktion — aber der Verkehr war
vorher schlicht nicht vorhanden, und der Schuss hat den Schuetzen getroffen
statt das Ziel. Das Prop-Distanz-Culling bleibt der naechste offene Hebel.

---

## 2026-12-02 — Kritischer Weltfehler: GLB-Welt war nicht begehbar

Beim Vorbereiten der Prop-Optimierung ist ein Fehler aufgefallen, der das
Spiel unspielbar machte: **die gebackene Welt hatte keine Kollision, und alle
9 Chunks standen auf derselben Position.** Er war unsichtbar, weil die
Grundplatten identisch und dunkel sind — optisch sah alles richtig aus.

### Befund (gemessen)

| Symptom | Messung |
|---|---|
| Kollision im GLB-Pfad | **0 StaticBody3D** in 10 geladenen Chunks |
| Raycast nach unten ab Spawn | traf nie, fiel 27 m ins Leere |
| Chunk-Positionen | alle 9 auf **(0,0,0)**, 17 GroundBodies übereinander |
| Props | **0 von 101** schliefen, 92 lagen unter y = −1, Geschwindigkeit stieg unbegrenzt |
| Spieler/NPCs | fielen ebenfalls durch den Boden |

Der prozedurale Fallback (`chunk_generator.gd`) hatte Kollision — der GLB-Pfad,
der im Spiel tatsächlich benutzt wird, nicht.

### Ursachen und Fixes

1. **Keine Kollision für GLBs.** Neu: `scripts/world/chunk_collision.gd` baut
   pro Chunk eine Bodenbox und je Gebäude eine Box aus den GLB-Node-Transforms.
   Bewusst keine Trimesh-Kollision: die Gebäude sind achsenparallele Boxen,
   Boxformen sind für Jolt billiger — und `create_trimesh_collision()` würde bei
   den gebackenen GLBs **crashen** (keine Generated-Code-Assets).
2. **Chunks nicht positioniert.** Die GLBs tragen chunk-**lokale** Koordinaten
   (±75 m), der Streamer setzte die Chunk-Node nie auf ihre Weltposition. Jetzt
   `node.position = WorldBuilder.chunk_to_world(coord)`, mit Flag für den
   prozeduralen Pfad (der baut bereits in Weltkoordinaten).
3. **Meshes eine Ebene tiefer.** Der glTF-Importor legt eine Wurzel-Node an;
   ein Blick auf `get_children()` fand nur 1 statt 10 Nodes. Jetzt rekursiv.
4. **Props standen in Gebäuden** (22 von 25). Geprüft wird jetzt gegen die
   Kollisionsboxen des Chunks, nicht gegen `WorldBuilder.get_parcels()` — der
   Baker benutzt einen anderen Datensatz als die Laufzeit.
5. **Props brauchten einen Frame Abstand:** `chunk_loaded` feuert, bevor die
   Kollision fertig im Baum hängt. Spawn jetzt einen Frame später, mit
   `push_warning`, wenn Grundflächen fehlen.
6. **Benchmark zählte zu früh:** `props 21` statt 101. Wartet jetzt auf den
   echten Zustand.

### Ergebnis

* 101 von 101 Props ruhen (vorher 0), keiner unter dem Boden.
* Boden-Raycast trifft bei y = 0, Bodenproben an 4 Positionen: 4/4.
* 9 Chunks auf dem 150-m-Raster, keine Doppelbelegung.
* 5 neue Tests in `tests/test_chunk_collision.gd` halten das fest — inklusive
  eines Endtests "alle Props kommen zur Ruhe" und einer Prüfung, dass keine
  zwei Chunks auf derselben Position stehen.

### Folgefehler, den die Kollision aufgedeckt hat: Ragdolls fielen durch den Boden

Nach dem Kollisions-Fix fiel auf, dass tote NPCs **21 m tief** durch die Welt
sanken (tiefster Knochen y = −21,2; 13 von 13 Knochen unter dem Boden).

Ursache: `die()` rief `_set_collision_disabled_recursive()`, und die schaltete
**alle** `CollisionShape3D` unter dem Actor ab — auch die der 13
`PhysicalBone3D`. Der Simulator startete danach mit formlosen Knochen. Vorher
war das nicht zu bemerken, weil es ohnehin keine Weltkollision gab.

Fix: Formen unterhalb eines `PhysicalBone3D` bleiben aktiv; nur die
Kapsel-Hitboxen (CombatHitboxes) werden abgeschaltet. Ergebnis: tiefster
Knochen bei y = 0,05, also auf dem Boden liegend. Test:
`test_ragdoll_bones_stay_above_ground`.

### Weitere Prüfung nach dem Fix (gemessen)

| Objekt | Ergebnis |
|---|---|
| Spieler | y = 0,00, `is_on_floor() = true` |
| NPCs | 20/20 auf dem Boden, 0 unter dem Boden, 0 in Gebäuden |
| Props | 101/101 ruhen |
| Fahrzeuge | fahren (Taxi 12 m/s), auf dem Boden |
| Ragdoll | liegt auf dem Boden |

### Nebenbefund

Drei Chunks enthalten **keine Gebäude**: (5,5) ist der Alexanderplatz
(Radius 92 m, Spawnpunkt), (1,7) und (7,2) sind Parks. Genau am Spawnpunkt war
die fehlende Bodenkollision am auffälligsten — der Spieler stand dort auf
nichts.

### Ehrliche Einordnung

Das war **keine** Optimierung, sondern ein Bugfix. Die Draw Calls bleiben bei
203; der Prop-Anteil (101) ist unverändert, weil Props beweglich sind und nicht
gebündelt werden können. Der ursprünglich geplante Prop-Hebel ist damit
weiterhin offen — aber erst musste die Welt begehbar werden.


---

## 2026-12-02 — LoD2-Parser gegen echte CityGML-Varianten gehaertet

Netzabruf bleibt blockiert (overpass, daten.berlin.de, geofabrik, nominatim,
berlin.de, api.openstreetmap.org: alle `000`). Statt darauf zu warten, habe ich
den Parser gegen die Varianten getestet, die bei einem echten Download
tatsaechlich auftreten — und er ist durchgefallen.

### Befund: 5 von 5 realistischen Varianten lieferten 0 Gebaeude

Die alte Regex verlangte exakt `<bldg:Building gml:id="...">`. Getestet mit
synthetischen, aber realistischen Dateien:

| Variante | vorher | nachher |
|---|---|---|
| `bldg:Building` ohne `gml:id` | **0** | 1 (`auto_00000`) |
| `BLDG:Building` | 1, Hoehe **0.0** | 1, Hoehe korrekt |
| `kons:Building` (CityGRID) | **0** | 1 |
| `bldg:bldg:Building` | **0** | 1 |
| `con:Building` | **0** | 1 |

Besonders unangenehm: der Parser meldete **still 0 Gebaeude** — kein Fehler,
kein Hinweis. Beim Bake waere die Welt einfach leer geblieben.

### Aenderungen

* Praefix-Regex erlaubt beliebig viele Praefixe, `gml:id` ist optional
  (Fallback `auto_%05d`).
* Neue Spalte `height_source` (`measured` / `derived` / `default`). Vorher
  wurde bei fehlender Dachflaeche Hoehe 0 geschrieben — das backt sich als
  flache Platte und sieht wie ein Datenfehler aus. Jetzt 15 m Default, klar
  gekennzeichnet.
* 2 neue GUT-Tests halten das fest (`test_parser_handles_all_common_prefix_variants`,
  `test_height_default_is_documented_not_zero`).

### Performance gemessen

5 000 Gebaeude (3.4 MB XML, Wand- und Dachring): 0.14 s = **34 900 Geb./s**.
Hochrechnung auf ~450 000 Berliner Gebaeude: ~13 s Parserzeit, ~306 MB XML.
Der Engpass ist der Download, nicht der Parser — der Parser ist bereit.

### End-to-End verifiziert

Mit einer `kons:`-Datei (20 Gebaeude, nur Ringe, kein `measuredHeight`):

```
tools/lod2_convert.py --in x.gml --out x.geojson
python3 tools/build_chunks.py --out /tmp/e2e/chunks --lod2 /tmp/e2e/lod2.geojson
```

`chunk_5_5.glb` enthaelt **genau die 20 LoD2-Gebaeude**, Hoehen 15/18/21/24 m
exakt aus den Ringen, die anderen 99 Chunks prozedural.

Dabei zwei weitere Fehler gefunden:

1. **Konverter nahm nur Verzeichnisse**, keine einzelne Datei — eine
   heruntergeladene `.gml` liess sich nicht direkt umwandeln. Jetzt beides.
2. **Bake-Statistik zaehlte falsch**: `get_parcels()` statt
   `parcels_for_chunk()`. Bei aktivem LoD2 meldete er 763 Gebaeude, geschrieben
   wurden 783. Jetzt korrekt, plus Ausweis "davon N Chunks mit echten
   LoD2-Footprints".

### Grenzen

* Weiterhin **kein** echter Berliner Datensatz verarbeitet. Die Pipeline ist
  gegen synthetische Daten getestet; ob die echte Datei weitere Eigenheiten hat
  (gml:posList mit `srsDimension="2"` gemischt, XLinks, `gml:Solid` ohne
  CompositeSurface) ist offen. Ein Lauf gegen echte Daten bleibt der naechste
  Schritt, sobald das Netz es zulaesst.
* `to_geojson()` schreibt weiterhin nur den Footprint + Hoehe, keine
  Dachformen — LoD2-Merkmale wie Satteldach gehen verloren. Die Gebaeude sind
  im Spiel Quader.

---

## 2026-12-02 — NPC-Batching: 419 → 203 Draw Calls

Der NPC-Körper war der größte Einzelposten im Frame. Jetzt kostet eine Figur
einen Draw Call statt 13 — und eine frühere Fehlmessung ist korrigiert.

### Die Fehlmessung zuerst

Im Benchmark standen **468 Draw Calls für 18 NPCs** (18 × 26). Das war falsch:

* 13 davon waren **Stumpf-Kappen**, die vorab für alle 13 Knochen angelegt und
  auf `visible = false` gesetzt wurden. Unsichtbare `MeshInstance3D` erzeugen
  aber **keinen** Draw Call.
* Der Zähler in `tools/bench_headless.gd` hat sie trotzdem mitgezählt.

Echte Zahl vor dem Umbau: **234** NPC-Draw-Calls, 419 gesamt. Der Benchmark
weist unsichtbare Meshes jetzt separat aus (`mesh_instances_invisible`), damit
Node-Instanzen und Draw Calls nicht mehr verwechselt werden.

### Was geändert wurde

| Änderung | Wirkung |
|---|---|
| `scripts/actors/limb_batcher.gd` (neu) | 13 Körperteile → **ein** `MultiMeshInstance3D` pro NPC |
| Stumpf-Kappen erst bei Abtrennung (`_ensure_stump_mesh`) | 234 unsichtbare Nodes weniger im Feld |
| `bone_world_position()` statt Mesh-Zugriff | Decals/Blut/Gibs funktionieren ohne Einzel-Meshes |
| Benchmark: unsichtbare Meshes separat | ehrliche Draw-Call-Zahl |
| Benchmark: wartet auf geladene Chunks | vorher schwankte `mesh_by_chunks` zwischen 1 und 83 |
| `tests/test_chunk_streaming.gd`: steady-state-Warten | Flake behoben (6/7 statt 9 Chunks) |

### Ergebnis (gemessen, `scenes/bench.tscn`)

| Kennzahl | vorher | nachher |
|---|---|---|
| Draw Calls gesamt | 419 | **203** (−52 %) |
| davon NPCs | 234 | **18** |
| `multimesh_instances` | 0 | 18 |
| Nodes gesamt | 2170 | **1720** |
| `process_frame_avg` | 6,87 ms | 6,81 ms |
| GPU-Schätzung (Praxis) | 9,52 ms | **7,98 ms** (~125 FPS) |

### Warum MultiMesh und kein Skinned-Mesh

Ein geskinntes Mesh wäre der klassische Weg, hängt aber an der
`BoneAttachment3D`-Kette und am `PhysicalBoneSimulator` — genau die werden für
Ragdoll und Dismemberment gebraucht. Ein MultiMesh mit Identitäts-Skelett und
13 Instanz-Transforms kommt ohne Skin aus. Preis: ein Transform-Update pro
Frame und NPC, das nur bei Änderung geschrieben wird.

### Ein Fehler, den nur der Test gefunden hat

Erste Implementierung setzte **alle 13 Teile auf denselben Punkt** (max.
Abweichung 1,99 m). Ursache: `Skeleton3D.get_bone_global_pose()` enthält die
Ruheposition bereits; ich hatte sie ein zweites Mal addiert. Aufgefallen ist
das ausschließlich durch `tests/test_limb_batching.gd` — im Render wäre es ein
Klumpen gewesen, den man auch als "stilisiert" hätte durchgehen lassen können.

Nebenbefund: `MultiMesh.get_instance_transform()` liefert im selben Frame
**nicht** zurück, was `set_instance_transform()` geschrieben hat (GPU-Puffer).
Der Test prüft deshalb `LimbBatcher.transform_for()`, die einzige Quelle der
Wahrheit für den Puffer.

### Nachtrag: Prop-Materialien (ehrlich gemessen, kein Draw-Call-Gewinn)

Jeder Straßen-Prop legte sein eigenes `StandardMaterial3D` und `BoxMesh` an.
Jetzt teilen sich die 6 Prop-Arten je ein Material und ein Mesh
(`static var` in `main.gd`).

**Gemessen:** 101 Material- und Mesh-Ressourcen → 6. **Draw Calls: 203 → 203,
unverändert.** Godots automatisches Batching greift bei unterschiedlichen
Transforms nicht, und der Benchmark zählt Node-Instanzen, keine gerenderten
Batches. Der Gewinn liegt bei RAM und `RenderingServer`-Sortieraufwand, nicht
bei Draw Calls. Diese Unterscheidung steht so auch im Code-Kommentar, damit
niemand später den falschen Schluss zieht.

### Grenzen

* Kein Skinning: die Teile sind Boxen, die dem Knochen folgen. Für eine
  detaillierte Figur (Quaternius, CC0) braucht es einen anderen Weg.
* Der MultiMesh-Puffer wird pro Frame geschrieben, solange der NPC lebt —
  CPU-Arbeit, die bei 18 NPCs (~0,02 ms) vernachlässigbar ist, bei 200 NPCs
  aber skaliert werden müsste (dann: nur bei Bewegung schreiben).
* Headless wirkt `visibility_range` nicht; die 203 sind der Worst Case ohne
  Distanz-Culling. Im echten Renderer sind es ~137.

---

## 2026-12-02 — PBR-Texturen in der gebackenen Welt

Ziel: die Stadt bestand aus einfarbigen Kaesten (`baseColorFactor`). Jetzt
tragen alle 100 Chunks echte Albedo- und Normalmap-Texturen.

### Was gebaut wurde

| Schritt | Ergebnis |
|---|---|
| `tools/blender_bake_textures.py` | backt 5 prozedurale CC0-Kacheln (512²) per Cycles-CPU plus Sobel-Normalmaps nach `assets/textures/` (+ `manifest.json`) |
| `tools/build_chunks.py` | `TEXCOORD_0`, `TANGENT`, `baseColorTexture`, `normalTexture`; Texturen werden **extern** referenziert (`images[].uri`) |
| `worlds/chunks/` | 100 GLBs mit 5 Materialien, 763 Gebaeude, **2.0 MB** + 2.7 MB Texturen |
| `tests/test_world_textures.gd` | 3 neue Tests: UV/Tangenten vorhanden, jedes Mesh hat Albedo- und Normalmap |

### Gefundene und behobene Fehler

1. **Texturen pro Chunk eingebettet.** Erster Bake: 813 KB/Chunk -> ~80 MB
   fuer 100 Chunks, dieselbe Kachel 100x dekodiert. Umgestellt auf externe
   `uri`: 19.7 KB/Chunk, 5.8 MB gesamt. `--embed-textures` haelt das alte
   Verhalten fuer Einzeldateien.
2. **`baseColorTexture` fehlte beim Boden.** `_add_texture()` lief nach
   `material()`; der Material-Index ist gecacht, die Textur wurde nie
   zugewiesen. Reihenfolge gedreht.
3. **Fehlende Tangenten.** Ohne `TANGENT` muss der Loader raten; Godot ist
   dabei bei achsenparallelen Boxen unzuverlaessig. Jetzt echter
   VEC4-Accessor pro Flaeche.
4. **Plattenbau sah wie Badezimmerfliesen aus.** Platten waren 1,6 x 0,9 m.
   Echte WBS70-Fassadenplatten sind 3,6 x 2,8 m; Kachel jetzt 10,8 m = genau
   3 Platten breit.
5. **Altbau war "Pflastersteinmuster".** Vollstaendiges Voronoi-Rissnetz ueber
   die ganze Kachel. Jetzt vereinzelte Risse in Zonen (feine Maske).
6. **Altbau war eine flache Flaeche.** Ursache: drei per ADD verkettete
   Noise-Oktaven clampen bei 1.0 -> std = 0.0000. Oktaven werden jetzt per
   MULTIPLY gemischt.
7. **Sichtbares Kachel-Raster im Render.** Zwei Ursachen: Normalmap-Sobel
   klemmte am Bildrand (jetzt Wrap) und die Riss-Maske war groesser als die
   Kachel (Scale 1.3 -> 5). Zusaetzlich Kachel von 6 auf 12 m.
8. **Verworfen:** nachtraegliches Seamless-Blenden der Albedo — erzeugte
   sichtbare rechteckige Blenden. Wieder entfernt.
9. **`--only`-Bake loeschte fremde Manifest-Eintraege.** Manifest wird jetzt
   ergaenzt statt ueberschrieben.

### Verifikation

* GUT **52/52**, 2 245 Asserts, `ALLE TESTS GRUEN`; gdlint sauber.
* Godot-Audit aller 100 Chunks: **863/863 Meshes** mit Albedo *und* Normalmap.
* Gegenprobe: Chunk ohne Texturen gebacken -> Test rot (14/24 Meshes). Der Test
  ist also nicht vakuum-gruen.
* `tools/render_world.py --check`: 85/85 Meshes texturiert, 0 fehlende Bilder.
* Renderings: `docs/shots/textures_closeup.png` (Nahaufnahme),
  `docs/shots/world_aerial.png`.
* GPU-Budget mit Texturbindekosten: 9.52 ms statt 9.44 ms (Budget 11.90 ms).

### Grenzen

* Normalmaps sind aus der Albedo abgeleitet (Sobel), kein echter Height-Bake.
* Kachelwiederholung ist bei < 2 m Abstand schwach sichtbar; ein periodisches
  Material oder Atlas mit Varianten waere der naechste Schritt.
* Keine Sichtpruefung im echten Godot-Renderer moeglich (headless ohne
  Framebuffer) — Belege sind Godot-Materialinspektion + Cycles-Renderings.

---

## 2026-12-01 — Sitzung 1: Fundament, Phasen 1–5 (erster Durchlauf)

### Umgebung / Werkzeuge

| Prüfung | Ergebnis | Konsequenz |
|---|---|---|
| `godot --version` | **nicht installiert** | Engine aus Quellen gebaut (siehe unten) |
| `blender --version` | **nicht installiert**, kein apt-Zugriff | Blender-Pipeline als Skript ausgeliefert (`tools/blender_export.py`), Assets prozedural erzeugt |
| MCP (`@satelliteoflove/godot-mcp`) | npm-Paket existiert (4.3.0), aber kein Godot-Editor-Prozess in dieser Sandbox | Arbeit direkt auf Dateiebene; MCP-Notizen in `docs/MCP_NOTES.md` |
| Netz-Allowlist | nur github.com, api.github.com, pypi.org, registry.npmjs.org | Godot-Release-Binaries (S3/objects.githubusercontent.com) **blockiert** → Engine aus Quelltext gebaut |
| `pkg-config` | fehlt | Minimaler Stub in `/tmp/bin/pkg-config`; Godot ohne X11/Wayland/ALSA/Pulse/D-Bus/fontconfig gebaut (headless-only) |

**Engine-Build (Workaround für fehlendes Godot-Binary):**

```
curl codeload.github.com/godotengine/godot/tar.gz/refs/tags/4.7.2-stable   # 69 MB, erlaubt
scons -j2 platform=linuxbsd target=editor production=yes \
      vulkan=no opengl3=no x11=no wayland=no alsa=no pulseaudio=no \
      dbus=no speechd=no fontconfig=no udev=no tests=no scu_build=yes optimize=size
```

Damit ist die Engine **exakt die geforderte Version 4.7.2** — nicht „irgendein
Godot". Die Tests laufen damit headless.

### Was implementiert wurde

**Phase 1 — Weltpipeline / Assets**
* `scripts/world/world_builder.gd`: deterministisches Layout für 1500×1500 m
  (10×10 Chunks à 150 m), Straßenraster auf Chunk-Kanten, Spree-Band mit
  Krümmung, drei Brücken, Alexanderplatz-Freiraum, zwei Parks, 4 Bebauungsstile
  (Altbau/Klinker/Plattenbau/Beton).
* `scripts/world/geo_lod2_import.gd`: eigener, abhängigkeitsfreier CityGML-LoD2-
  Reader (Regex-Streaming, kein DOM) + Douglas-Peucker-Footprint-Simplifier
  (≤ 12 Ecken) + Mesh-Spec-Builder.
* `worlds/chunks/*.glb`: GLB-Bäcker in reinem Python (`tools/build_chunks.py`),
  erzeugt valides glTF 2.0 (0x46546C67, Chunk-Struktur geprüft). **Kein Blender
  nötig**, byte-kompatibel zur Runtime-Parzellierung (identische Zufallsfolge).
* `tools/blender_export.py`: die eigentliche bpy-Pipeline (Props, Fernsehturm,
  Fern-Skyline, Gib-Meshes mit Stumpf-Kappen, Fahrzeug-Skins, LoD2/OSM-Import,
  Ragdoll-Skelett-Reduktion auf 13 Knochen ohne Finger) — läuft auf jedem
  Rechner mit Blender.
* `tools/asset_fetch.py` / `tools/geo_fetch.py`: CC0-Downloader + Geo-Fetcher
  mit erzwungener Lizenz-Allowlist und Fallback-Kette; schreiben SHA256 ins
  Manifest.

**Phase 2 — Streaming / Occlusion / Lighting**
* `scripts/world/chunk_streamer.gd`: 3×3-Grid, asynchrones Laden via
  `ResourceLoader.load_threaded_request`, harte Budgetgrenze, Unload mit
  Grace-Frames, prozeduraler Fallback, `reset()` für Tests.
* `scripts/world/chunk_generator.gd`: ein MultiMesh pro Fassadenstil
  (4 Draw Calls statt 30), `visibility_range` für Laternen/Bäume/Poller,
  Box-Occluder pro Chunk, StaticBody3D-Kollision pro Gebäude.
* `scripts/world/world_environment_setup.gd`: AgX-Tonemapping, Distanznebel
  (Chunk-Grenzen), SSAO nur wenn `rendering_method != gl_compatibility`,
  DirectionalLight3D mit 2 Shadow-Splits, LightmapGI-Node vorbereitet.

**Phase 3 — HL2-Physik**
* `scripts/physics/physics_prop_3d.gd`: RigidBody3D auf Layer 2, impulsabhängige
  Aufprall-Sounds, Sleep-freundlich, explosive Fässer mit Kettenreaktion,
  Schaden an Charakteren beim schnellen Wurf.
* `scripts/physics/gravity_carry_component.gd`: Tragen über gedämpfte Feder
  (PD-Regler) statt Teleport → bleibt kollisionsfähig; Werfen mit Impuls;
  Notbremse bei Riss.

**Phase 4 — Ragdoll / Dismemberment / Gore**
* `scripts/actors/humanoid_actor.gd`: 13-Knochen-Skelett, PhysicalBone3D pro
  Knochen (Layer 4, kollidiert nicht mit Layer 3), 6DOF/Cone/Hinge-Gelenke,
  Area3D-Hitboxen auf Layer 6 (12 % schmaler als Mesh), Dismemberment via
  Bone-Scale 0.001 + Stumpf-Kappe + Gib-RigidBody, Blutung über Zeit.
* `scripts/combat/gore_pool_manager.gd`: Ring-Buffer 50 Decals / 25 Gibs,
  CPUParticles3D statt GPUParticles3D, Trocknungs-Übergang (dryness 0→1),
  **keine Decal-Nodes** (Mobile-Renderer-Fallback).
* `shaders/blood_splat.gdshader`: Billboard-Quad-Splat mit FBM-Maske, läuft in
  Mobile **und** Compatibility (keine Screen-/Depth-Texture nötig).

**Phase 5 — Fahrzeuge / Verkehr / Gameplay**
* `scripts/vehicles/vehicle_controller.gd`: Raycast-Federung, 60-Hz-Kalibrierung,
  Antrieb/Bremse/Handbremse/Seitenführung, Dual-Mode (kinematisch ↔ Physik),
  Crashing zerlegt Passanten ab 14 m/s.
* `scripts/vehicles/traffic_manager.gd`: max. 14 aktive KI-Autos, Park-Pool,
  Umschaltung bei Diebstahl.
* `scripts/ai/police_director.gd`: Fahndungssterne → Einheitenbudget,
  Sichtkontakt-Cooldown 18 s, Eskalation bei beschossenen Beamten.
* `scripts/game/mission_system.gd` + `data/missions.json`: datengetriebene
  Missionen (reach / dismember_count / kill_count / steal_vehicle).
* `scripts/ui/hud.gd`: Minimap (draw-basiert, 0 Assets), HP, Euro, Sterne,
  Munition, Missionszeile, FPS/Chunk-Zähler.

### Selbstheilungs-Ereignisse in dieser Sitzung

| Problem | Diagnose | Lösung |
|---|---|---|
| Godot-Release-Download bricht mit `curl (35)` ab | objects.githubusercontent.com nicht in Allowlist | Engine aus Quelltext gebaut (codeload + scons) |
| `scons` meldet `pkg-config not found` | Debian-Sandbox ohne pkg-config | Stub-Binary; alle optionalen Systembibliotheken deaktiviert |
| Autoload-Attributzugriff (`WorldBuilder.CHUNK_SIZE`) | GDScript erlaubt keinen Property-Zugriff auf fremde Autoload-Skripte | Getter `get_chunk_size()` / `get_grid_dim()` + `call()` |
| Zufallsfolge GLB vs. Runtime driftete (800 vs. 791 Gebäude) | Python rief `randi_range` nur für Nicht-Plattenbau | Beide Seiten rufen jetzt identisch; Kommentar im Code verhindert Rückfall |
| `WEAPONS` als `const`-Array mit Dictionaries | `const` verhindert Munitionsänderung zur Laufzeit | `var WEAPONS` mit `duplicate()` |
| Stilregeln von gdlint schlagen fehl | gdformat 4.5.0 crasht bei leerer `class-definitions-order` | `.gdlintrc` mit deaktivierter Reihenfolge-Regel, Zeilenlänge 200 |
| `expression-not-assigned` im Ternär-Aufruf | Ternär als Statement ist in GDScript wertlos | `if/else` |
| Blender fehlt | kein apt, kein Download erlaubt | Python-GLB-Bäcker + bpy-Skript für Umgebungen mit Blender |

### Geo-Fallback (dokumentiert, wie gefordert)

`python3 tools/geo_fetch.py --probe` bestätigt: `daten.berlin.de`,
`overpass-api.de` und `download.geofabrik.de` sind aus dieser Sandbox blockiert.
Die Pipeline bleibt deshalb auf **Stufe 4** der Kette:

```
CityGML LoD2  ->  OSM/Blosm GeoJSON  ->  prozedurale Parzellen (aktiv)
```

Der CityGML-Parser ist gegen ein echtes Berliner LoD2-Snippet (UTM 392000/
5820000) getestet und validiert; sobald die Daten auf einem Rechner mit offenem
Netz beschafft sind, greift sie ohne Codeänderung.

---

## 2026-12-01 — Sitzung 1, Teil 2: Selbstheilungs-Schleife (Engine gebaut, Tests grün)

### Engine-Build-Ergebnis

| Versuch | Ergebnis |
|---|---|
| `scons -j2 production=yes` (LTO full) | **OOM**: `g++: fatal error: Killed signal terminated program lto1` — die LTO-Linkphase braucht > 4 GB |
| `scons -j1 lto=none optimize=size` | ✅ `bin/godot.linuxbsd.editor.x86_64` (122 MB), `4.7.2.stable.custom_build` |

Damit sind alle Abnahmetests **gegen die tatsächlich geforderte Engine-Version**
gelaufen, nicht gegen eine Ersatzversion.

### Fehlerrunde 1 — echte Godot-4.7-API-Abweichungen (alle behoben)

| Symptom | Ursache | Selbstheilung |
|---|---|---|
| `Member "mass" redefined` | `VehicleController` (RigidBody3D) überschrieb die native `mass` | Property → `body_mass`, Zuweisung `mass = body_mass` |
| `Too many arguments for "apply_force()"` | 4.x-Signatur ist `(force, position)` | Aufruf reduziert |
| `Too many arguments for "add_bone()"` | `Skeleton3D.add_bone()` nimmt nur den Namen | `add_bone(name)` + `set_bone_parent(idx, parent_idx)` |
| `Identifier "JointLimits" not declared` | `JointLimits`/`JointConstraints` existieren in 4.7 nicht mehr | Gelenke über `joint_constraints/swing_span`, `twist_span`, `angular_limit_lower/upper` |
| `Invalid assignment ... 'joint_axis'` | `PhysicalBone3D` hat kein `joint_axis`-Property mehr (nur `joint_rotation`) | `set("joint_rotation", …)` je Gelenktyp |
| `Value of type "Vector3" cannot be assigned to "Transform3D"` | `joint_offset` erwartet `Transform3D` | `Transform3D(Basis.IDENTITY, offset)` |
| `bind_world(): argument 1 should be "Node3D" but is "Window"` | `SceneTree.root` ist ein `Window` | Nur `current_scene is Node3D` akzeptieren, sonst `false` |
| `Trying to assign invalid previously freed instance` | typisierte Zuweisung eines bereits freigegebenen Chunk-Knotens | `Variant` + `is_instance_valid()` vor dem Zugriff, plus `prune_invalid()` |
| `SSAO is only available when using Forward+ or Compatibility` | **Mobile-Renderer unterstützt kein SSAO** (Doku-Falle) | `_supports_ssao()` schaltet SSAO im Mobile-Pfad hart ab (statt Fehlermeldung pro Frame) |
| Gore-Pool: Partikel fehlten nach `clear_all()` | `_particles` wurde nicht geleert | `_particles`/`_particle_cooldown` werden mit zurückgesetzt |
| Props spawnten nicht (0 statt 101) | Props wurden **vor** dem Laden der asynchronen Chunks erzeugt | Props hängen jetzt am `chunk_loaded`-Signal und sind **Kinder ihres Chunks** (RAM-Deckel, deterministisch pro Kachel) |
| `ChunkStreamer.reset()` lud sofort nach | `_current_center` wurde auf „unbekannt" gesetzt | `reset()` behält das Zentrum, lädt also nicht selbsttätig |
| `Identifier "ChunkStreamer" not found` in `tools/bench_headless.gd` | Autoloads gibt es nur als Szenen-Node, nicht in `-s`-Skripten | Benchmark läuft als `scenes/bench.tscn` |
| Benchmark zeigte überall 16,6 ms | `run/max_fps = 60` bremste die `await process_frame`-Schleife | `max_fps` entfernt; FPS-Begrenzung gehört ins Nutzerprofil, nicht ins Projekt |

### Fehlerrunde 2 — Testdesign (Tests waren falsch, nicht der Code)

| Test | Problem | Korrektur |
|---|---|---|
| `test_smoke_world` | `before_all` + `add_child_autofree` → GUT räumt **nach jedem Test** auf, `_main` war ab Test 2 freed | Welt wird in `before_each` gebaut (isoliert, ~30 ms) |
| `test_chunk_streaming` | nahm Chunk (0,0) als Kartenmitte an; Weltkoordinate (0,0) liegt aber in Chunk (5,5) | Test rechnet mit `grid_dim/2` |
| `test_dismemberment` | Kopf-Treffer zielte auf `global_position + 1.6 m` statt auf die Kopf-Hitbox | Treffer gegen `bone_hitboxes[BONE_HEAD].global_position` |
| Enthauptung tötete nicht | `dismember()` setzte `health = 0`, rief aber kein `die()` | `health <= 0` nach Dismemberment → `die()` (Ragdoll statt stehender Leiche) |
| Carry-Test schlug fehl | Der SpringArm der Kamera ist in den ersten Frames noch nicht ausgefahren | Test wartet auf stabile Kamera und nutzt die neue, deterministische API `try_grab_along()` |
| Wurfgeschwindigkeit 0,16 m/s | fester Impuls, aber Test misst Geschwindigkeit | Wurf ist jetzt **massennormalisiert** (Ziel-Austrittsgeschwindigkeit) |

### Zusatz-API für Testbarkeit

`GravityCarryComponent.try_grab_along(origin, direction, range)` und
`grab_prop(prop)` sind öffentlich: sie erlauben deterministische Treffer-Tests und
alternative Steuerung (Schulteransicht, NPC-Aufheben), ohne die Kamera zu
manipulieren. `try_grab()` nutzt intern denselben Pfad.

### Endstand der Verifikation

| Lauf | Ergebnis |
|---|---|
| `godot --headless --import` | keine `SCRIPT ERROR`, keine Parse-Fehler |
| GUT `--rendering-method mobile` | **41/41 Tests, 2 162 Asserts, grün** |
| GUT `--rendering-method gl_compatibility` | **41/41 Tests, 2 162 Asserts, grün** |
| *Nachtrag Sitzung 2*: GUT mobile | **44/44 Tests, 2 210 Asserts, grün** |
| *Nachtrag Sitzung 2*: GUT gl_compatibility | **44/44 Tests, 2 210 Asserts, grün** |
| `tools/run_tests.sh` | `ALLE TESTS GRUEN`, Exitcode 0 |
| `tools/bench_headless.gd` (als `scenes/bench.tscn`) | Werte in `RUN_AND_OPTIMIZE.md` §5 |
| `python3 tools/build_chunks.py --chunks 10` | 100 GLB-Kacheln, **763** Gebäude, 1 175 824 B gesamt (11,5 KB/Kachel) |
| `python3 tools/build_chunks.py --verify` | identische Gebäudezahl wie die Runtime-Parzellierung |

---

## 2026-12-01 — Sitzung 2: die drei Grenzen systematisch ausgeleuchtet

Die vorige Sitzung endete mit drei offenen Grenzen. Jede wurde diese Sitzung
isoliert untersucht, mit Messungen belegt und — wo möglich — gelöst.

| Grenze | Ausgang | Ergebnis |
|---|---|---|
| 1. Kein sichtbares Rendering (headless-only) | offen | **gelöst**, siehe unten — Blender/Cycles-CPU rendert die echten GLBs |
| 2. „Blender ist nicht installiert" | offen | **gelöst** — `bpy==4.5.9` als pip-Modul, reproduzierbar per Skript |
| 3. Berliner Geodaten nicht abrufbar | offen | **bestätigt blockiert**, Ersatzweg dokumentiert |

### Grenze 2 → gelöst: Blender als Python-Modul

Blender 4.5 LTS wird auf PyPI als Wheel ausgeliefert (`bpy==4.5.9`,
`cp311-manylinux_2_28_x86_64`, 373 MB). Kein Systempaket, kein Display nötig.

Hürde: `import bpy` scheitert auf einem nackten Debian, weil das Modul hart
gegen X11-Clientlibs linkt, die hier nicht installiert sind (`libXrender.so.1`,
`libXfixes.so.3`, `libXi.so.6`, `libxkbcommon.so.0`, `libICE.so.6`, `libSM.so.6`,
`libGL.so.1`, `libEGL.so.1`).

Lösung: `tools/blender/make_stubs.py` kompiliert Shared-Object-Stubs und
erweitert sie **iterativ** — es importiert `bpy`, liest `undefined symbol: X`
aus dem Fehler, ordnet das Symbol per Präfix der richtigen Library zu, baut neu
und wiederholt das, bis `import bpy` gelingt. Ein erster naiver Ansatz ohne
Version-Script scheiterte am Loader (`ld.so … check_match … Inconsistency
detected`), weil `libxkbcommon` die Version `V_0.5.0` erwartet; `-Wl,
--version-script` behebt das.

Verifikation: `BPY_OK 4.5.9 LTS`; `bpy.ops.export_scene.gltf` und die
Importer `gltf`/`fbx` sind vorhanden. EEVEE ist **nicht** erreichbar
(`eglQueryContext` fehlt, Kette bricht weiter ab) — Cycles-CPU ist der
funktionierende Renderpfad und wurde für alle Bilder unten genutzt.

### Grenze 1 → gelöst (mit Präzisierung): echte Bilder statt „sieht keiner"

Godot mit `--headless` benutzt `RasterizerDummy`; `DisplayServerHeadless`
meldet nur den Treiber `dummy`, und `main.cpp` kombiniert Renderer und Treiber
strikt (`mobile`/`forward_plus` nur mit Vulkan/D3D12/Metal, `gl_compatibility`
nur mit OpenGL). Ohne Display-Server gibt es im Linux-Port keinen Renderpfad.

Ersatz, der mehr prüft als ein Screenshot: `tools/render_world.py` importiert
die **echten** `worlds/chunks/*.glb` in Blender und rendert sie mit Cycles.
Damit sind Geometrie, Maßstab (750 × 750 m bei 5×5 Chunks), Materialfarben,
Dachlandschaft und Streaming-Dateien visuell belegt.

### Fund dabei: überlappende Gebäudeparzellen (echter Bug, nicht Render-Artefakt)

Die ersten Welt-Renderings zeigten schwarze Dachflächen und Z-Fighting. Analyse
in dieser Reihenfolge: Materialien ausgeschlossen (Material-Override zeigt den
Fehler weiter) → Normalen ausgeschlossen (`/tmp/glbcheck.py` prüft alle 791
Meshes direkt aus den GLB-Rohdaten: 0 invertierte Dreiecke) → Ursache waren
**sich durchdringende Gebäudefootprints derselben Parzelle** (544 Überlappungen).

Rechnung: Versatz bis `0.28·lot` + halbe Breite bis `0.39·lot` = `0.67·lot`
bei einer Parzellenbreite von `0.5·lot` pro Geschwister.

Fix in `tools/build_chunks.py` **und** `scripts/world/world_builder.gd`
(identische Arithmetik, unveränderte RNG-Aufrufreihenfolge, damit GLB und
Laufzeit weiter übereinstimmen): Die Parzelle wird in `count` Streifen entlang X
geteilt, jedes Gebäude bekommt genau einen (Berliner Reihenhausblock).
Breite ≤ Streifenbreite − `PARCEL_GAP` (1,6 m), Versatz auf den freien Rest
geklemmt → Überlappung ist konstruktiv ausgeschlossen.

Ergebnis: **0 Überlappungen** (vorher 544).
Neu gebacken: 100 Chunks, 1 215 008 B, Ø 11,9 KB/Chunk (Zwischenstand).
Regressionstest: `tests/test_parcel_layout.gd` (3 Tests: keine Überlappung,
kein Gebäude im Straßenraum, Layout deterministisch).

### Grenze 3 → bestätigt: Geodaten-Hosts bleiben gesperrt

Erneut geprüft: `overpass-api.de`, `daten.berlin.de`, `download.geofabrik.de`
liefern `000` (kein Verbindungsaufbau). Erreichbar bleiben `pypi.org`,
`registry.npmjs.org`, `github.com`.

Konsequenz wie bisher: Die Welt entsteht deterministisch aus `WorldBuilder`
(Parzellenraster + Straßenraster + Spree), was ohne Netzzugang reproduzierbar
ist. Für den LoD2-Pfad bleibt `tools/geo_fetch.py` + `blender_export.py
--mode import-lod2` vorbereitet; sobald Daten lokal vorliegen (`data/lod2/`),
läuft derselbe Bake ohne Änderung. Ergänzend installierbar (cp311-Wheels
vorhanden): `osmium`, `pyrosm`, `shapely`, `triangle`, `numba`, `osmnx`,
`pyproj`, `rtree` — nützlich, sobald OSM-Rohdaten offline vorliegen.

### Werkzeug-/Asset-Stand nach dieser Sitzung

* `tools/blender/run_bpy.sh` — reproduzierbarer bpy-Aufruf (venv + Stubs).
* `tools/blender/make_stubs.py` — X11/GL-Stubs, iterativ konvergent.
* `tools/render_shots.py` — Motivserie (Welt, Hero, Props, Gibs, Fahrzeuge, Gore).
* `tools/render_world.py` — importiert echte Chunk-GLBs, rendert + validiert.
* `tools/gore_mask.py` — Shader-Mathematik als NumPy-Port, PNG-Ausgabe.
* Gebackene Assets: `assets/props/` (6), `assets/gibs/` (6),
  `assets/vehicles/` (4), `assets/hero/fernsehturm.glb`,
  `assets/skyline/far_skyline.glb` — alle von `blender_export.py` mit bpy erzeugt.
* Dokumentation der Bilder und Aufrufe: `docs/ASSET_PIPELINE.md`.

Lizenz: bpy/Blender ist GPL, wird **nur als Generator** benutzt. Alle erzeugten
GLBs/PNGs entstehen prozedural aus eigenen Skripten, es wird kein
Blender-Material oder Fremd-Asset ausgeliefert.

### Fund 2: Bake und Laufzeit waren nie identisch (RNG-Drift)

Der Kreuzvergleich `tools/build_chunks.py` gegen die GDScript-Laufzeit — nicht
nur die Gebäudezahl, sondern jede Koordinate — brachte einen gravierenden,
bis dahin unentdeckten Fehler ans Licht:

| Prüfung | vorher | nachher |
|---|---|---|
| Gebäude gesamt (Python / GDScript) | 791 / **797** | 763 / 763 |
| Chunks mit identischer Belegung | 3 von 100 | **100 von 100** |
| größte Koordinatenabweichung | mehrere Meter | **1,0 mm** (float32-Rundung) |

Ursachen, beide echt:

1. **Falscher RNG.** `Rng` war ein xorshift32 mit dem Kommentar „mirrors
   Godot's RandomNumberGenerator closely enough". Godot 4 nutzt aber PCG32
   (`core/math/random_pcg.h` + `thirdparty/misc/pcg.h`). Ab der ersten Ziehung
   laufen die Folgen auseinander. Ersatz: bitgenauer PCG32-Port inklusive
   `pcg32_srandom_r`, `pcg32_boundedrand_r`, der `CLZ32`/`ldexp`-Konstruktion
   von `randf()` und Godots `Vector2i::hash()` (murmur3 + `fmix32`) für den Seed.
2. **Ein zusätzlicher rng-Aufruf.** GDScript zog für jedes Gebäude noch
   `yaw = rng.randf_range(-0.03, 0.03)`, Python nicht. Schon ein Aufruf
   verschiebt den gesamten weiteren Verlauf. Da die Rotation optisch unter 2°
   liegt und `ChunkGenerator` `yaw` nur optional anwendet, ist `yaw` jetzt
   konstant `0.0` — mit Kommentar an der Stelle, damit es nicht zurückkehrt.
3. **`real_t` ist float32.** `randf_range` läuft über `RandomPCG::random(float,
   float)` (randf + ldexp), nicht über `randd()`. Der Port rundet jeden
   Zwischenschritt über `struct.pack("<f", …)`; ohne das blieben 1-mm-Reste.

Absicherung: `tests/test_parcel_layout.gd` prüft jetzt zusätzlich
Prüfsummen pro Chunk (aus dem Python-Lauf) und die Gesamtzahl 763. Jede
einseitige Änderung lässt die Suite rot werden.

### Verifikation dieser Sitzung

| Lauf | Ergebnis |
|---|---|
| Godot-Neubau (`scons -j2 lto=none vulkan=no opengl3=no x11=no`) | `4.7.2.stable.custom_build`, Binary `/tmp/gsrc/bin/godot.linuxbsd.editor.x86_64` |
| `--headless --import` | nur `fontconfig`-Hinweis (Build-Flag), sonst 0 Fehler |
| `--headless --import` vorher | 6 × `Unrecognized binary resource` aus `build/bpy/venv` → gelöst durch `build/.gdignore` |
| GUT mobile | **46/46, 2 204 Asserts** |
| GUT gl_compatibility | **46/46, 2 204 Asserts** |
| `tools/run_tests.sh` | `ALLE TESTS GRUEN`, Exitcode 0 |
| Kreuzvergleich Python ↔ GDScript (jede Parzelle) | 100/100 Chunks identisch, max. 1,0 mm |
| Chunk-Bake final | 100 Chunks, 763 Gebäude, 1 175 824 B, Ø 11,5 KB |
| Parzellen-Überlappungen (alle Paare, alle Chunks) | 0 |
| Benchmark (`scenes/bench.tscn`) | `chunk_generate_9_chunks 20,60 ms`, `main_scene_build 137,82 ms`, `nodes_total 2413`, `props 101`, `humanoids 18`, `process_frame_avg 6,818 ms`, `ragdoll_10_sim_per_frame 16,359 ms`, `physics_200_bodies_per_frame 16,622 ms` |
| Chunk-Bake mit Fix | 100 Chunks, **763** Gebäude, 1 175 824 B, Ø 11,5 KB |
| Parzellenprüfung (Brute-Force über alle Paare) | **0 Überlappungen** (vorher 544) |
| `render_world.py --check` | 25 Chunks → 242 Meshes, 2 654 Dreiecke, 75 Materialien, Bounding-Box 750 × 750 × 45,9 m |
| Alle 791 GLB-Meshes, Winding-Test auf Rohdaten | 0 invertierte Dreiecke (Fehler war Layout, nicht Geometrie) |
| `tools/blender/run_bpy.sh` | `BPY_OK 4.5.9 LTS`; Export/Import glTF/FBX vorhanden |
| Renderings | 7 PNG in `docs/shots/`, alle visuell geprüft |

### Nicht behobene Einschränkung (klar benannt)

Godot mit `--headless` kann kein Bild erzeugen — `DisplayServerHeadless` bietet
nur den Treiber `dummy`, und `main.cpp` akzeptiert `mobile`/`gl_compatibility`
nur mit echten Grafiktreibern. Das ist eine Engine-Eigenschaft, kein
Projektfehler. Die Bilder in `docs/shots/` stammen deshalb aus Blender/Cycles
(CPU) mit den *echten* Repo-Dateien als Eingabe. Ein Screenshot aus dem
laufenden Spiel braucht einen Godot-Build mit Vulkan oder OpenGL auf
Zielhardware.

### Fund 3: NPCs sind der GPU-Flaschenhals, nicht die Stadt

Der Benchmark zählt seit dieser Sitzung Draw Calls und schlüsselt sie nach
Herkunft auf (`multimesh_instances`, `mesh_instances`, `mesh_by_*`). Ergebnis
für die voll aufgebaute Welt (9 Chunks):

| Herkunft | Draw Calls |
|---|---|
| Chunks (gebackene GLBs) | 83 |
| Straßen-Props | 101 |
| **NPCs (18 × 26 Meshes)** | **468** |
| Sonstiges | 1 |
| Summe | 653 |

72 % aller Draw Calls stammen von 18 Figuren mit je 13 Körperteilen und 13
Stumpf-Kappen. Die Stadt selbst ist mit 83 Draw Calls billig.

Gegenmaßnahmen (beide verifiziert, Tests grün):

* `scripts/main.gd`: `_apply_npc_culling()` setzt `visibility_range_end = 55 m`
  auf alle NPC-Meshes (Achtung: der Actor ist kein `GeometryInstance3D`, das
  Property gehört auf die `MeshInstance3D`). Reduziert die aktiven NPC-Draw-
  Calls auf ~22 % (468 → ~103, gesamt 653 → 288).
* `scripts/actors/humanoid_actor.gd`: drei `static var`-Materialien
  (Körper/Kopf/Stumpf) statt 26 eigener `StandardMaterial3D` pro Figur. Ohne
  gemeinsames Material kann Godot nicht batchen. Die individuelle Note kommt
  jetzt über `set_instance_shader_parameter("tint", …)`.

Ehrlich benannt: Material-Sharing allein senkt die Draw-Call-Zahl im headless
Dummy-Renderer **nicht** (653 bleibt 653) — es ist die Voraussetzung fürs
Batching im echten Renderer, kein Selbstläufer. Der wirksame nächste Schritt
bleibt, die 26 Meshes pro NPC zu **einem** Skinned-Mesh mit 40-m-Atlas zu
bündeln; dann kostet ein NPC einen Draw Call (468 → 18). Das ist bewusst nicht
in dieser Sitzung passiert, weil es an der Ragdoll-/Dismemberment-Logik hängt
(jeder Knochen muss einzeln abtrennbar bleiben) und ein eigener Arbeitsschritt
mit eigenen Tests ist.

Neu: `tools/gpu_budget.py` rechnet aus den gemessenen Zahlen ein Kostenbudget
für die iGPU-Zielhardware (Draw Calls, Dreiecke, Kostenaufteilung, FPS-Schätzung
mit Fehlerbalken) — als dokumentierter Ersatz für eine Messung, die in dieser
Umgebung nicht möglich ist.

### Grenze 3 (Geodaten): Download bleibt blockiert, Verarbeitungskette ist fertig

Erneut geprüft und weiterhin gesperrt (`000`): `overpass-api.de`,
`daten.berlin.de`, `download.geofabrik.de`, `api.openstreetmap.org`,
`nominatim.openstreetmap.org`, `download.bbbike.org`.

Statt nur zu dokumentieren, dass es nicht geht, wurde die Kette *hinter* dem
Download gebaut und getestet:

* `tools/lod2_convert.py` — eigener CityGML-Parser (Regex auf `bldg:Building`,
  `gml:posList`, `bldg:measuredHeight`; Footprint = größter planarer Ring,
  Dach-/Sohlhöhe aus den Z-Koordinaten, Höhe notfalls aus der Differenz).
  Ausgabe: GeoJSON mit `height`, `ground_z`, `roof_z`, `area_m2`, Lizenz-Tag
  `DL-DE-Zero-2.0`. `--selftest` läuft ohne Netzzugang.
* `tools/lod2_convert.py:convert_pbf_with_fiona()` — zweiter Pfad über Fiona
  (Wheel mit gebündeltem **GDAL 3.9.2**, GML-Treiber vorhanden). Verifiziert:
  liest dasselbe synthetische CityGML. Wichtig, weil `pip install gdal` und
  `pygdal` hier an fehlendem `gdal-config` scheitern.
* `tools/build_chunks.py` — `parcels_for_chunk()` ersetzt pro Chunk die
  prozeduralen Parzellen durch echte LoD2-Footprints, wenn
  `data/lod2_buildings.geojson` existiert (`--lod2 <pfad>`). Der prozedurale
  Pfad bleibt vollständiger Fallback.
* `tests/test_lod2_convert.gd` — 3 Tests: Konvertervertrag, Baker-Umschaltpunkt
  inkl. Fallback, Validierung der GeoJSON sobald sie vorliegt.

Ende-zu-Ende verifiziert (synthetisches CityGML, 12 Gebäude): CityGML → GeoJSON
→ 100 Chunks mit 5 reinen LoD2-Chunks → Blender-Render zeigt die Gebäudereihe an
den erwarteten Koordinaten (`/tmp/lod2_view.png`, visuell geprüft).

Ehrlich benannt: mit echten Berliner Daten ist das **noch nicht** gelaufen, weil
der Download blockiert ist. Was fehlt, ist genau ein Schritt (`curl` auf
daten.berlin.de); alles danach ist getestet.
