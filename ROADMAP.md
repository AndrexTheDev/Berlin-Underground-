# ROADMAP — Berlin Underground

Geplante Features und offene technische Hebel. Reihenfolge = vorgesehene
Reihenfolge, nicht Zusage. Jeder Punkt nennt das **Abnahmekriterium**: woran
messbar ist, dass er fertig ist. Alles andere ist Wunschdenken.

Stand: 2026-12-01. Erledigtes steht im `CHANGELOG_AUTONOMOUS.md`.

---

## 0a. Ganz Berlin 1:1 — FERTIG

Die Welt ist **43,4 x 38,4 km** gross, Massstab 1:1, Ursprung Alexanderplatz,
`CHUNK_SIZE = 250`, `GRID_DIM = 174`, Sichtfenster 9 x 9 (2,25 km).

**Gemessen:** 766 Strassenachsen (49 Hauptachsen mit echten Koordinaten),
**18 817 gueltige Chunks** (30 625 Rasterzellen geprueft), **170 287
Gebaeude** im gebackenen Bestand, Berghain 2 326 m wie in echt, Görlitzer
Park 2 097 Faelle/Jahr (Risiko 1,0), Tiergarten 0,063 bei Nacht, 12 Parks
mit 973 ha.

**Offen — mit Abnahmekriterium:**

| Punkt | Fertig, wenn |
|---|---|
| ~~GLB-Bakes fuer alle Chunks~~ | **ERLEDIGT.** Die Zahl „5 762" war veraltet: `is_valid_chunk()` liefert **18 817** gueltige Chunks in `-87..87`. Bake ueber `--range=-87:87,-87:87` (30 625 geprueft, 0,14 s/Chunk, ~7 min): **170 287 Gebaeude, 477 MB**, davon **18 817 GLBs / 465 MB** nach `worlds/chunks/` kopiert. `--import` danach. `worlds/chunks/` bleibt gitignored (reproduzierbar aus `tools/build_chunks.py`), die Tests laufen mit den Dateien. |
| ~~`elevation()`~~ | **ERLEDIGT, war kein Fehler**: `elevation()` liefert bewusst Hoehe UEBER DER STADTEBENE (Alex = 0, Kreuzberg = 32, Teufelsberg = 81). `ground_height()` gibt fuer Asphalt 0,0 zurueck; 34 m (NN) hier waeren 34 m unter dem eigenen Boden. Dokumentiert im Code. |
| ~~`district_at()`~~ | **ERLEDIGT**: 12 Bezirke als Schwerpunkt + Radius, auf den Radius normiert. Lichtenberg (8 800, 200) und Marzahn (14 800, -6 500) werden unterschieden, `test_die_bezirke_werden_unterschieden`. |
| ~~`PARK_RECTS` generieren~~ | **ERLEDIGT**: `WorldBuilder.park_rects()` und `build_chunks._load_park_rects()` lesen `data/parks.json` (Bounding-Box des amtlichen Umrisses). Bake == Laufzeit bleibt 50 605 = 50 605. |
| ~~Reste des alten Flussmodells~~ | **ERLEDIGT**: `RIVER_Z_CENTER`, `RIVER_MEANDER` und `RIVER_WIDTH` geloescht (`river_width()` liest `BerlinGeo.SPREE_WIDTH`). Wasser und Bruecken in `chunk_collision.gd` und im Bake fragen jetzt `is_river()`/`_majors()`. |

---

## 0b. Berliner Strassenbild & Atmosphaere — FUNKTIONAL FERTIG

Ampelmännchen, BSR-Muelleimer, Poller, Kopfsteinpflaster, Graffiti,
POLIZEI-/TAXI-Beschriftung, bedeckter Himmel, Zonennebel, nasser Asphalt und
warmes Laternenlicht — alles prozedural und in den vorhandenen Chunks.

**Gemessen:** 406 Tests / 379 gruen / 6 816 Asserts (beide Renderer),
Spielstart 0 Warnungen, 61 Ampeln + 195 Muelleimer + 249 Poller + 173 Buegel +
505 Graffiti-Striche in 25 Chunks, 7 Texturen mit 0,68 MB, Atmosphaere 8,1 us
pro Aufruf, Lichtpool 25,4 us fuer 203 Kandidaten, 12 aktive Lichter am Start.
Innenblock-Nebenstrassen: 7 m breit, 2 Pflasterstreifen je Chunk, 755 Gebaeude
in GDScript und Python identisch.

**Offen — mit Abnahmekriterium:**

| Punkt | Fertig, wenn |
|---|---|
| ~~Kopfsteinpflaster in Nebenstrassen sichtbar~~ | **ERLEDIGT**: `_build_side_streets()` legt zwei gekreuzte Pflasterstreifen je Chunk, 2 je Chunk gemessen, Bodenhoehe 0,020 m |
| ~~Passanten auf dem Buergersteig~~ | **ERLEDIGT**: `sidewalk_point_near()` + `SIDEWALK_WANDER_SHARE = 0.7`, gemessen > 85 % der Ziele auf dem Gehweg, 0 Ziele im Wasser |
| ~~Lichtpool ohne Neusortierung~~ | **ERLEDIGT**: Cache haelt die Auswahl bis 3 m Bewegung, gemessen 33,0 -> 12,2 us (Faktor 2,7), 1 statt 100 Sortierungen |
| ~~Graffiti an echten Fassaden~~ | **ERLEDIGT**: `facade_point_near()` liefert Kantenpunkt + Aussennormale, gemessen **450 von 450** Strichen an einer Wand (vorher 0), Höhe 0,55–2,45 m |
| ~~Verkehr auf der Fahrbahn~~ | **ERLEDIGT**: 110 von 110 Routenpunkten auf der Fahrbahn, Höhe 0,40 m, alle vier Skins im Umlauf, Dekore am Fahrzeug |
| ~~Missionsrollen wirksam~~ | **ERLEDIGT**: Wachen bleiben am Posten (0,00 m statt 18,15 m), Kontaktleute stehen, Sichtweite 24/12/14 m wird von der Zeugenprüfung gelesen, HP 120–150 aus den Daten |
| Sichtpruefung am Bildschirm — **dauerhaft nicht in der Sandbox pruefbar** | Screenshot-Export mit echten Treibern zeigt Ampelmännchen und POLIZEI-Band lesbar. Die Sandbox hat nur den `dummy`-Renderer und **keine Vulkan-Bibliothek** (`libvulkan*` fehlt). Die Geometrie ist stattdessen messbar: `test_street_furniture` prueft Position und Groesse der Schilder, `tools/render_shots.py` erzeugt die Bilder ausserhalb der Engine (bpy/Cycles-CPU). |
| Klang am Ohr pruefen — **dauerhaft nicht in der Sandbox pruefbar** | `city_ambience` ist auf echter Hardware hoerbar, Ampel-Ticken im 6-s-Takt. Die Sandbox hat **kein `/dev/snd`** und nur den `Dummy`-Audiortreiber. Messbar ist der Rest und gemessen: `test_hud_and_audio` prueft Bus-Layout, Stream-Existenz, Pool-Player und Distanz-Culling. |

---

## 0a. Figurenanimation & Missionsszenen — GRUNDGERUEST STEHT

Figuren laufen (prozedural), Missionen haben einen Schauplatz. Katalog mit
52 Clip-IDs, 16 Zustaenden, 6 Gangarten in `data/animations.json`; Zustands-
maschine und Ersatzbewegung getestet; Szenenbau aus den Missionsdaten.

**Gemessen:** 526 Tests / 515 gruen / 17 006 Asserts, Spielstart 0 Warnungen,
Animation +0,049 ms/Frametime bei 18 NPCs, Missionsszene 63 Meshes mit
9 geteilten Materialien.

**Offen — mit Abnahmekriterium:**

| Punkt | Fertig, wenn |
|---|---|
| ~~Echte Clips anbinden~~ | **ERLEDIGT** (UAL1): `animations_import_check.py` **Exit 0**, 31 von 52 Clips im Katalog spielbar, 13/13 Knochen gemappt, Knie 0,459 rad Spanne im Skelett, `Pistol_Shoot`-Ende < 1,2 rad; UAL2 (21 Clips) fehlt weiter, Quelle nicht erreichbar |
| ~~Aktives Ragdoll mit Aufstehen~~ | **ERLEDIGT**: `knock_down()`/`get_up()`, 1,6 s Sturz + 0,9 s Aufstehen, tiefster Knochen > −1,5 m, danach läuft die Figur wieder (8 Tests in `tests/test_ragdoll_get_up.gd`) |
| ~~Foot-IK~~ | **ERLEDIGT — war keine IK, sondern eine zu kurze Beinkette.** `BONE_LAYOUT` hatte Oberschenkel −0,06, Schienbein −0,22, Fuss −0,30: zusammen 0,58 m statt 0,83 m. Knie bei 0,67 (echt 0,47), Fusspunkt bei **0,358 m** — die Figur schwebte 35 cm ueber dem Grund, waehrend die Kapsel sauber aufstand. Genau das hatte `test_figur_steht_auf_dem_boden_aber_fuesse_schweben` als Ist-Zustand festgehalten, ohne die Ursache zu nennen. Jetzt −0,05/−0,43/−0,395 → Huefte 0,90, Knie 0,47, Knoechel 0,075. **Gemessen: tiefster Fusspunkt 0,041..0,089 m, Sohle 0,024 m** (vorher 0,358). Die Beckenabsenkung bleibt draussen — sie war wirkungslos (9 mm), weil sie das Becken bewegte, statt die Beine zu verlaengern. |
| ~~Clips lokal holen~~ | **ERLEDIGT**: `tools/asset_fetch.py --targets animations --out assets` holt `AnimationLibrary_Godot_Standard.gltf/.bin` (3,5 MB) ueber `codeload.github.com`. `assets/` bleibt gitignored. Danach laufen die 8 Tests in `test_anim_clips` und die 2 Clip-Tests in `test_foot_ik` statt `pending`. |

---

## 0. Werkbank / Gunsmith / Kombiwaffen — ERLEDIGT

Werkbank im Unterschlupf (E), fuenf Aufsatz-Slots (Optik, Muendung,
Underbarrel, Magazin, Schaft), Dead-Rising-Kombis aus Griff + Kopf — freies
Tape-Together **und** fuenf benannte Blueprints. Alles prozedural.

**Gemessen:** 293 Tests / 266 gruen / 5 081 Asserts, beide Renderer gruen,
Spielstart 0 Warnungen, Werkbank 12 sichtbare Meshes und 0,13 ms Bauzeit,
9 geteilte Materialien fuer 30 Meshes. Details und die vier gefundenen Fehler
stehen im `CHANGELOG_AUTONOMOUS.md`.

**Offen (bewusst nicht in dieser Runde):** Aufsaetze aus dem Sichtmodell in
die Welt tragen (Teile finden statt kaufen), Werkbank in einem eigenen
Innenraum statt am Spawn, Kombi-Vorschau als 3D-Drehmodell.

---

## 1. Spieler-Features (Postal-2-Mechaniken)

Vorbild ist bewusst Postal 2: die Mechaniken sind **situativ komisch, nicht
effizient**. Sie sollen die Welt lebendig machen, nicht das Balancing
verschieben. Alle vier sind optional — das Spiel bleibt ohne sie spielbar.

### 1.1 Optionale Ego-Perspektive — ERLEDIGT

Umschalter mit `V` (`PlayerController.set_first_person()`), HUD-Zielkreuz
wechselt die Form (`hud.gd::_is_first_person()`), Tests in
`tests/test_camera_and_carry.gd` (6 neue Tests).

**Gemessen:**

| Prüfung | Ergebnis |
|---|---|
| Kamera-Abstand zum Kopf | 3,40 m (3. Person) ↔ **0,00 m** (Ego) ↔ 3,40 m (zurück) |
| Blickachse vor/nach Umschalten | `dot = 1,00` (unverändert) |
| Schuss auf 12-m-Wand | trifft in **beiden** Modi dieselbe Wand |
| Greifen (Ray 3 m) | funktioniert in beiden Modi, `is_holding = true` |
| Eigener Körper | Ego unsichtbar, Kapsel bleibt auf Layer 3 mit Maske ≠ 0 |
| Trageabstand | 2,6 m → 1,3 m (sonst schwebt das Objekt im Blickfeld) |

Der Umschalter ändert **nur** das Rig (SpringArm-Länge, Körper-Mesh-Sichtbarkeit,
Trageabstand); `_forward()` und alle vier Aufrufstellen bleiben unangetastet.

### 1.2 Pinkeln (Bedürfnis-System) — ERLEDIGT

`scripts/actors/urination_system.gd` (Taste `Q`), Tests in
`tests/test_urination.gd` (10 Tests).

**Gemessen:**

| Prüfung | Ergebnis |
|---|---|
| Strahldauer | **2,51 s** (nominal 2,5 s) |
| Pfützen | 6 Decals im vorhandenen 50er-Ring (`active_decals` 45 nach mehreren Läufen) |
| Trefferpunkt | Raycast, 1,99 m vor dem Spieler; Wand davor: Treffer auf y ≈ 0,6 (nicht der Boden dahinter) |
| Fahndung öffentlich | 0 → **+1 Stern**, danach 60 s Sperrzeit (zweiter Strahl: kein Stern) |
| Park / außerhalb der Stadt | **kein** Stern |
| Zeugen | NPC in 3 m: `last_witnesses = 1`, genau eine Reaktion je Zeuge |
| Abbruch | Einsteigen ins Auto, Treffer, Tod brechen den Strahl ab |

Farbe: eigener gelblicher Tint im vorhandenen Splatter-Shader (keine
Blutfarbe, keine neue Textur).

**Fallstrick, der gemessen wurde:** die erste Neigung (0,32 ≈ 18°) ließ den
Strahl bei 3,2 m Reichweite **5 mm über dem Boden** enden — Treffer „nichts".
Mit 0,55 (~29°) trifft er nach ~2,1 m.

### 1.3 Brennbare Benzin-/Alkoholspur — ERLEDIGT

`scripts/combat/fire_system.gd` + `shaders/flame.gdshader` (Tasten `G` halten =
vergießen, `H` = anzünden), Test in `tests/test_fire_trail.gd` (13 Tests).

**Gemessen im echten Spiel (main.tscn):** 24 Segmente auf 12 m, alle 24 brennen
gleichzeitig, Feuer erlischt nach 9,9 s, 16 Benzinkanister liegen in der Welt
und füllen den Vorrat über `E` auf.

| Prüfung | Ergebnis |
|---|---|
| Segmentabstand | 0,5 m, Ringpuffer hart bei 40 |
| Vorrat | 14 m pro Kanister, danach kein Nachlegen |
| Ausbreitung | **6,0 m/s** (ein Segment à 0,5 m alle 0,083 s) |
| Brenndauer | 8 s je Segment |
| Props | Holz/Kunststoff fängt Feuer, explodierende Fässer detonieren über `_explode()` |
| NPCs | nehmen Schaden über `apply_hit` |
| Fahndung | +1 nur mit Polizei in 60 m, einmal pro Brand |
| Darstellung | **2 Draw Calls** (Flüssigkeit + Flammen in je einer MultiMesh), kein `GPUParticles3D` |

**Was dabei nicht stimmte und repariert wurde:**
* **`PhysicsProp3D` hatte kein `apply_hit`.** Die Roadmap setzte die „vorhandene
  Schnittstelle" voraus — Props waren gegen Feuer immun. Jetzt haben sie
  Struktur-HP (Masse + Material) und zerfallen mit Decals über den GorePool,
  statt ein neues Schadenssystem zu bekommen.
* Die Ausbreitung war als Nachbarschafts-Ping-Pong gebaut und blieb auf zwei
  Segmenten stehen; jetzt ist sie ein Fahrplan (kumulative Distanz / 6 m/s).
* `_damage_accum` war global und wurde pro Segment zurückgesetzt → gemessen
  **0 Schaden** an allem. Jetzt ein Takt pro Frame (`_damage_ticked`).
* Ein freigegebenes Objekt ist in GDScript `== null` **wahr**; im GorePool und
  im Feuersystem fehlte `is_instance_valid` → „Trying to cast a freed object".
* `MultiMesh.use_custom_data` muss **vor** `instance_count` gesetzt werden.
* Die Spur brach im Spielbetrieb nach 0,5 m ab (der `_process`-Zweig stoppte
  sie, ohne den Vorrat zu verbrauchen).

### 1.4 Skateboard (inkl. Anhängen an Fahrzeuge) — ERLEDIGT

**Was:** Ein Skateboard, das der Spieler aufnehmen, fahren und an fahrende
Autos hängen kann („Skit"-Mechanik). Auf dem Board ist man schneller als zu
Fuß, aber schlechter kontrollierbar; beim Anhängen an ein Auto wird man
mitgezogen.

**Warum es hierher gehört:** Es ist die einzige Mechanik der Liste, die
**neue Physik** braucht, und deshalb die aufwendigste. Sie kommt zuletzt.

**Abnahme:**
* Board liegt in der Welt, ist aufnehmbar (vorhandenes
  `GravityCarryComponent`) und mit einer Taste besteigbar.
* Auf dem Board: Grundgeschwindigkeit ~1,8× Fußgeschwindigkeit, Kurvenradius
  größer (Trägheit), Bremsen per Taste.
* Anhängen: In der Nähe eines fahrenden Fahrzeugs (Layer 5) Taste halten →
  Board folgt dem Fahrzeug in ~2 m Abstand, Spieler wird mitgezogen.
  Lösen jederzeit möglich; bei Kollision Sturz (Ragdoll über die vorhandene
  `HumanoidActor.die()`-Kette, aber ohne Tod).
* Kein Teleport: die Position folgt per Federkraft wie beim Tragen
  (`GravityCarryComponent`), nicht per `global_position`.
* Fahndung: Anhängen an ein Polizeiauto ist eine Straftat (+1 Stern).

**Technischer Hinweis:** `HumanoidActor._physics_process()` hat aktuell drei
Bewegungsmodi (Wandern, `_nav_dir`, Tod). Ein vierter („auf dem Board")
sollte als eigener Zustand dazukommen, nicht als weiteres `if` — sonst wird
die Funktion unwartbar.

**Umgesetzt:** `scripts/actors/skateboard_system.gd` ist ein eigener Knoten mit
Zustand (`OFF` / `RIDING` / `TOWED`); `PlayerController` fragt nur
`speed_factor()`, `accel_factor()` und `is_towed()` ab statt einen vierten
Zweig zu bekommen. Das Board ist eine Box mit vier Rollen (kein Fremd-Asset).

**Gemessen:** Besteigen nur in Reichweite (2,5 m), `speed_factor` 1,8 /
`accel_factor` 0,55; Board folgt auf Bodenhöhe +0,05 m; Anhängen nur an ein
fahrrendes Fahrzeug (≥ 1,2 m/s, gemessen über ein Positionsfenster), Ziehen
mit ~9 m/s bei 0,7–0,9 m Abweichung vom Sollpunkt (2,2 m hinter dem Heck);
größter Schritt pro Frame < 1 m (kein Teleport); Sturz an einer Wand meldet
`tow_ended(crashed = true)` genau einmal, danach RIDING; Polizeiauto = +1 Stern;
Lösen per Taste meldet `crashed = false`.

---

## 2. Technische Hebel (offen)

### 2.1 Props im Stillstand in ein MultiMesh — ERLEDIGT

Umgesetzt in `scripts/world/prop_batcher.gd`, Verdrahtung in `main.gd` und
`prop_culler.gd`, Tests in `tests/test_prop_batcher.gd` (10 Tests).

**Gemessen:** `draw_calls_estimate` **130 → 120** (dreimal reproduziert), 15 von
15 sichtbaren Props gebatcht, 6 Batches (eine je Prop-Art),
`process_frame_avg` unverändert 6,76 ms, `props_visible` unverändert 15–17.

Kein reines „17 → 6": 120 statt 6, weil der Prop-Anteil nur 15 der 130 Draw
Calls war (Chunks 83, NPCs 13, Sonstiges 13). Der Rest ist 2.1 nicht zurechenbar.

Was dabei gelernt wurde (steht im Code):
* `MultiMesh.get_instance_transform()` liefert headless die Identität — der
  Batcher merkt sich deshalb selbst, was er geschrieben hat (`written_transform`).
* Ein freigegebenes Objekt vergleicht sich in GDScript mit `null` als **wahr**;
  nur `typeof(v) == TYPE_NIL` unterscheidet Leerstellen von Leichen.
* Hysterese muss richtig herum sein: `STATIC_SPEED` < `WAKE_SPEED`, sonst
  flackert ein langsam rutschender Prop jeden Frame zwischen Batch und Mesh.
* Der Culler bleibt die Autorität für sichtbar/unsichtbar; der Batcher fragt
  `is_culled()`, sonst machen beide sich gegenseitig die Arbeit kaputt.

### 2.2 Brücken-Kreuzungen begehbar machen — ERLEDIGT

**Was wirklich fehlte (gemessen):** nicht die geräumte Fahrbahn, sondern der
Fluss und die Brücken selbst. Ein Raster von 34 969 Raycasts über die ganze
Karte traf **immer** y = 0,00 m — auch dort, wo `ground_height()` Wasser
(−1,20 m) und Brücken (+1,60 m) behauptete. Im GLB gab es 0 Wasser- und 0
Brücken-Meshes. Der gemeldete 12-m-Sturz war ein Rechenfehler des Scanners
(Testboden am Ursprung), nicht der Welt: die Kreuzung war flach und begehbar,
aber unsichtbar falsch.

**Umgesetzt:**
* `WorldBuilder.bridge_decks()` ist die EINZIGE Quelle für Deck-Rechtecke —
  `is_on_bridge()`, die Kollision (`chunk_collision.gd`) und das GLB
  (`tools/build_chunks.py`) leiten daraus ab. Vorher waren es drei Faustregeln,
  die auseinanderliefen (das Deck landete 75 m neben der Straße).
* Boden wird in Streifen gelegt und über dem Fluss ausgespart; Wasser
  (`WATER_Y = −1,2 m`) und Deck (`BRIDGE_Y = 0,0 m`, straßenbündig) haben echte
  Kollision. Das Deck liegt bewusst auf Straßenhöhe: die erste Fassung mit
  1,6 m war nicht überwindbar (Sprung aus dem Stand = 0,81 m, gemessen blieb
  der Spieler an der Kante stehen).
* Wasserflächen und Decks sind auch als Mesh im GLB (je 6 Wasserstreifen,
  1–2 Decks pro Kachel).

**Gemessen:** Spieler läuft von z = −439 bis z = −387 über die Brücke
(y bleibt 0,00 m, tiefster Punkt 0,00, kein Sturz); im Fluss abseits der
Brücke steht er auf −1,20 m; Deck durchgehend ohne Lücke (91 Stichproben,
größte Stufe 0,00 m); `ground_height()` und Kollision weichen < 0,25 m ab.

**Folge für Fussgaenger:** der Umweg am Ufer in `street_point_near()` ist
entfernt (Test `test_pedestrian_can_cross_the_bridge`, 40 Ziele, alle erlaubt);
Ziele im offenen Fluss bleiben ausgeschlossen.

**Kosten:** 60 Bodenboxen + 1 Wasser + 2 Decks je Kachel (vorher 1 Bodenbox);
`draw_calls_estimate` 123 → **128** (+5 Wasser/Deck-Materialien),
`process_frame_avg` 6,76 → **6,76 ms** (unverändert).

### 3.1 Untergrund aus echten VBB-Zugangsdaten — ERLEDIGT

Der Untergrund ist **keine Erfindung**: `data/transit_stops.json` entsteht mit
`tools/build_transit_stops.py` aus den offenen Zugangsdaten des VBB
(`derhuerst/vbb-entrances`, Daten von daten.berlin.de, CC BY 3.0) — 21 247
Rohpunkte, davon **13 027 im Stadtgebiet** (bei Maßstab 1:1). Linien S1, S2,
S3, S5, S9, S25 und U1–U9.

Bis 2026-12 stand hier „329 im 1500-m-Weltfenster" — das war der alte
Maßstab. Mit der 1:1-Umstellung lagen diese 329 Punkte alle in einem
±750-m-Quadrat um den Alexanderplatz; der Rest der Stadt hatte keinen
Untergrund. Der Datensatz wird jetzt über die echte Stadtgrenze
(`inside_city()`, 24 Stützpunkte) gefiltert statt über ein Quadrat.

**Nicht alle 13 027 entstehen beim Start.** Alle auf einmal sind 8 024
Bodenaussparungen und ebenso viele Schächte — zusammen sprengt das das
Jolt-Limit von 10 240 Bodies (gemessen: „Failed to create underlying Jolt
Physics body"). Gebaut wird im 900-m-Radius um den Spieler
(`TransitNetwork.BUILD_RADIUS`), der Rest beim Näherkommen
(`ensure_around()`, alle 2 s aus `main.gd`).

Was daraus gebaut wird (`scripts/world/transit_network.gd`):

| Element | Herkunft | Anzahl |
|---|---|---|
| Bahnsteige (Achse aus den Endpunkten „Bahnsteig Gleis 1/2") | Daten | 8 |
| Tunnelroehren auf Bahnsteigtiefe | abgeleitet (Zylinder) | 8 |
| Zugangsgraeben mit Rampe (Treppe/Rolltreppe/Aufzug) | Daten (Lage), Graben (Form) | 208 im Startradius (13 027 gesamt) |

Abgeleitet und im Code als Annahme markiert: Bahnsteigachse (Verlaengerung um
18 m), Tunnelverlauf (gerade Roehre, echte Kurven stecken nicht in den Daten).

**Zwei Befunde, die den Umbau bestimmt haben** (beide gemessen, nicht vermutet):

1. **Jolt-Bodylimit.** Die erste Fassung baute 30 Stufen-Bodies pro Schacht =
   5 643 Bodies. Damit lief die Physik ins Limit („Failed to create underlying
   Jolt Physics body, maximum number of bodies is currently set to 10240") —
   und der Spieler hatte in der Naehe **gar keine Kollision** mehr. Jetzt: ein
   StaticBody mit vier Shapes pro Zugang, Rampe 18,8 Grad (begehbar rauf und
   runter) statt Stufen.
2. **Der Strassenboden deckte den Zugang zu.** Die Kollision des Zugangs war
   vorhanden, aber unsichtbar unter der Bodenplatte. `ChunkCollision.carve_rects`
   spart jetzt genau den Graben aus — in X **und** Z. Nur in Z zu schneiden riss
   ein 10 m breites Loch vor die Treppe (gemessen: 520 m Fall).

Performance: 171 Zugaege als MultiMesh (3 Draw Calls statt 5 813 Meshes).
Benchmark vorher/nachher: **5 722 → 137 Draw Calls** (Ausgangswert ohne
Untergrund: 128). Dabei fiel ein zweiter Fehler auf: die Graben-Aussparung
zerlegte jede Bodenzelle in 5-8 Boxen — 6 390 statt 614 StaticBodies im Spiel,
also 62 % des Jolt-Limits von 10 240. Nach dem Fix: 1 052 Bodies.

**Abnahme:** `tests/test_transit_network.gd` (9 Tests) — Bahnsteigtiefe per
Raycast, Jolt-Budget, Aussparungsgeometrie, echter `CharacterBody3D` laeuft
6 m weit bis unter die Strasse (−8,1 m) und wieder herauf.

### 3.2 Tag/Nacht, Wetter und Spielstand — ERLEDIGT

14 GitHub-Addons geprüft, **drei** eingebunden, **elf** verworfen (Begründung
je Paket in `ASSETS_LICENSE_MANIFEST.md` Abschnitt 2b).

**Tag/Nacht (Sky3D, MIT).** `world_environment_setup.gd` baut jetzt optional
Sky3D statt des statischen ProceduralSky. Zwei Fehler waren dabei lehrreich:
`ClassDB.class_exists("Sky3D")` kennt keine GDScript-`class_name` (der Check
war immer falsch), und `Node.new()` + `set_script()` wird von Godot abgelehnt,
weil Sky3D von `WorldEnvironment` erbt. Die Ortsangaben liegen auf dem
**Kindknoten** `TimeOfDay` — `sky.set("latitude", …)` lief ins Leere, die Sonne
stand mit dem Addon-Standard in Vietnam. Jetzt 52,52 N / 13,40 O, UTC +1.

**Wetter (eigener Code).** `weather_system.gd`: Regen, Sturm, Schnee, Nebel,
deterministisch aus einem Seed. Kein Addon — die geprüften „Lite"-Varianten
sagen in ihrer eigenen README, dass Übergänge, Forecast und Gameplay-Hooks
Bezahlfunktionen sind.

**Spielstand (eigener Code).** `save_system.gd`: JSON in `user://saves/`,
F5/F9 im Spiel wählbar, jede Zahl beim Laden begrenzt. Kein `.tres`, weil ein
fremder Spielstand dort Code ausführen könnte.

**Performance:** Sky3D +1 Draw Call (137 → 138), +8 Nodes, +165 ms Aufbau.
Wetter im Trockenen: 0 Draw Calls. Regen (Sturm, 600 Partikel): +0,21 ms/Frame.

Nachweise: `tests/test_day_cycle.gd` (4), `tests/test_weather_system.gd` (6),
`tests/test_save_system.gd` (6) — 192 Tests / 3 120 Asserts grün.

### 3.3 Verbindungsgang Schacht → Bahnsteig — ERLEDIGT

Bisher endete jeder Abstieg auf einem Podest ohne Anschluss: Schacht und
Bahnsteig waren zwei getrennte Bauwerke. Jetzt hängt an jedem Zugang ein Gang.

**Datenlage zuerst geklärt.** Der Datensatz liefert nur Bahnsteig-*Mitten*
(belegt über ein Einmal-Skript „U2|Bahnsteig U2" = 2 Punkte mit 1174,9 m
Spanne). Frühere Annahme „volle Endpunkte im Datensatz" war falsch. Die Achse
wird daher über `GROUP_RADIUS 20,0` aus den Mitten gruppiert und mit
`PLATFORM_AXIS_MAX 120,0` als **dokumentierte Annahme** halbiert.

**Gemessene Fehler auf dem Weg** (jeder kostete einen Testlauf):

| Fehler | Messung | Ursache |
|---|---|---|
| Zugänge ohne `line` nie verbunden | 0 Gänge bei 171 Schächten | Schleifenfilter `line != ""` |
| 1175-m-Achse quer durch Berlin | 140 von 171 Zugängen > 60 m entfernt | Mitten als Endpunkte gelesen |
| Gang 337 m neben dem Schacht | Box bei x = 363 statt 336 | Weltkoordinate am lokalen Body |
| Körper blieb bei −2,1 stehen | Gangboden unter Podestboden | volle Box als Gang |
| Körper blieb bei −2,76 | Podest 1,8 m breit | Wendefläche fehlte |
| Körper blieb bei −6,95 | Wand über der Mündung | kein Durchlass |
| Körper blieb bei −8,10 | Stirnwand im Weg | Wand am Podestende |
| Index zeigte auf falschen Schacht | Gang 1412 m entfernt | `find_children` sortiert nach Namen |

Der letzte Punkt ist der lehrreichste: `ShaftBody_10` sortiert vor
`ShaftBody_2`. Die Namen sind jetzt dreistellig (`ShaftBody_%03d`), und das
Gangziel steht in `gang_targets[]` **parallel zu** `shaft_positions[]` statt in
einer eigenen Liste, die auseinanderlief.

**Ergebnis, gemessen 2026-12-01 (volle Suite 530/530, 17 591 Asserts):**
208 Schächte im Startradius, **46 Verbindungsgänge** (28 gerade, 18 mit
Knick), **162 ohne** Anschluss. Ganglänge 1 / 53 / 120 m (min/median/max).
Vorher waren es 23 — der Sprung kommt aus der Wegsuche, nicht aus einer
gelockerten Grenze.

**Die drei Bausteine der Wegsuche:**

1. **Zuordnung ≠ Baubarkeit.** `ACCESS_MAX_DISTANCE = 500,0` sagt, welcher
   Bahnsteig zu einem Zugang gehört; `GANG_MAX_LENGTH = 120,0` sagt, ob sich
   der Anschluss bauen lässt (war 45,0). Mit einem einzigen Wert entstand ein
   312 m langer, 43° schräger Tunnel quer durch den Stadtteil.
2. **Knick erlaubt.** Der Gang darf hinter der eigenen Stirnwand abbiegen und
   den eigenen Graben umrunden. Gesucht wird die kürzeste zulässige Verbindung
   aus 24 Winkeln × 3 Abständen; gerade Verbindungen werden zuerst geprüft.
   Ohne Knick blieben es 23 Gänge, mit ihm sind es 46 (im Modell vorher
   gerechnet: 23 → 51; die Engine kommt auf 46, weil sie zusätzlich die
   Bahnsteigachse anders legt als das Modell).
3. **Erreichbaren Bahnsteig wählen, nicht den nächsten.** Die Achse ist 120 m
   lang und liegt mittig zur Gleismitte — der nächste Punkt darauf liegt oft
   seitlich hinter dem Zugang. Dann wird der nächste Bahnsteig *derselben
   Linie* probiert, für den eine Verbindung baubar ist.

**Warum 162 ohne Anschluss.** Berliner Zugänge stehen dicht: **898
Schachtpaare** liegen unter 60 m auseinander. Ein Gang ist ein 3,8 m breites
Bauwerk mit Wänden und Decke und kann nicht durch einen fremden Graben
führen. Die Diagnose im kalibrierten Modell (217 Schächte, 300 Bahnsteige —
dieselben Zahlen wie die Engine):

| Grund | Anzahl |
|---|---|
| kein Bahnsteig der Linie im 500-m-Radius (meist Zugänge ohne `line`) | 32 |
| Achse nur rückwärts erreichbar (Bahnsteig westlich des Zugangs) | 32 |
| Verbindung wäre länger als 120 m | 79 |
| fremder Zugang im Weg | 74 |

Der Median der Achsabstände liegt bei 270 m — ein Zugang bräuchte also oft
einen Gang, der länger wäre als baubar. Dann bleibt er ohne Anschluss, statt
einen Tunnel durch die halbe Stadt zu legen.

**Begehbarkeit nachgewiesen, nicht behauptet.** `test_gang_zum_bahnsteig_ist_
begehbar` setzt einen CharacterBody3D auf die Straße, läuft die Rampe hinunter,
über das Podest und durch den Gang bis 5 m vor die Bahnsteigmündung, ohne
einen einzigen Fall unter das Bahnsteigniveau. Drei weitere Tests sichern den
Umbau ab: `test_kein_gang_durch_einen_fremden_zugang` (jeder Wegpunkt gegen
alle 208 Zugänge), `test_gang_wegpunkte_sind_vollstaendig` (Wegpunkte ↔
Schenkel ↔ Baugrenze) und `test_gangabdeckung_nicht_verschlechtert`
(Untergrenze 40, damit eine Änderung nicht unbemerkt Gänge kostet).

**Gemessene Fehler auf dem Weg zur 1:1-Fassung** (jeder kostete einen Lauf):

| Fehler | Messung | Ursache |
|---|---|---|
| 183 von 208 ohne Gang | alle > 60 m entfernt | `ACCESS_MAX_DISTANCE` = 60 war ein 1,5-km-Wert |
| 312 m langer, 43° schräger Tunnel | Körper kam 3,8 m weit | Zuordnung und Baubarkeit mit demselben Wert |
| Körper blieb nach 1,0 m | Gang lief nach −x über den Schacht zurück | keine Richtungsprüfung |
| Körper blieb bei −4,10 | Podestmitte lag 1,2 m neben der Gangachse | Stirnwand ohne Durchlass |
| Körper blieb nach 23,1 m | fremder Schacht im Gang | Prüfung sah nur *gebaute* Schächte |
| Körper blieb bei −1,84 | fremder Gang kreuzte die Rampe | Streifen war auf das Podest verkürzt |
| 519 Bodies statt 510 | 219 Aussparungen statt 208 | Fallback baute den Zugang ein zweites Mal |
| Körper blieb nach 1,2 m | beide Grabenwände zu | `opened` pauschal auf `false` gesetzt |
| Körper kam 1,2 m weit | Gang nur 24,8 m | Tiefe kam nicht vom gewählten Bahnsteig |

**Performance:** alle Gänge in **einem** MultiMesh (Länge über die
Transform-Skalierung). Erste Fassung mit einem MultiMesh je Länge kostete
22 Draw Calls extra — deshalb ein einziges.

Nachweise: `tests/test_transit_network.gd` (13 Tests), 193 Tests /
3 129 Asserts grün, `gdlint` sauber.

**Beschilderung.** Jeder Zugang trägt ein Schild mit Linie, Fahrtrichtung und
Zugangsart („U5 > Ost (504|97) [Aufzug]"). 63 von 171 Zugängen kennen ihre
Linie; die übrigen 108 liegen laut Datensatz weiter als 60 m von jeder
Bahnsteigachse entfernt und zeigen ehrlich „U-Bahn", statt eine Linie zu raten.

171 `Label3D` wären 171 Draw Calls, deshalb ein **Pool von 12** Labels, der
beim Laufen auf die nächsten Zugänge verteilt wird (`SIGN_RANGE 28 m`).
Gemessen: 139 Draw Calls mit Beschilderung, `label3d_instances 0` in der
Bench (kein Spieler in der Szene → Pool aus).

Nebenbei aufgefallen: die Bench-Draw-Call-Schätzung zählte `Label3D` gar nicht
mit — jetzt in `label3d_instances` getrennt ausgewiesen. Und
`tools/dump_parcels.gd` hatte seit einem früheren Commit einen
`gdlint`-Verstoß (`__WB`), der nie auffiel, weil nur `scripts/` und `tests/`
geprüft wurden.

Nachweise: `tests/test_transit_network.gd` (15 Tests), **195 Tests /
3 307 Asserts grün**, `gdlint` sauber für `scripts/`, `tests/`, `tools/`.

### 3.4 Static Mesh Merger auf GLB-Chunks — ERLEDIGT

Zuerst gemessen, wo überhaupt Einzelmeshes stehen. Ergebnis im laufenden Spiel
nach 4 s: **77 von 126 sichtbaren `MeshInstance3D` waren einzelne Gebäude**
(`B_altbau_*`, `B_klinker_*`, `B_beton_*`). Der Grund: die *prozeduralen*
Chunks bauen ihre Gebäude als MultiMesh, die *gebackenen* GLB-Chunks kommen
mit einer `MeshInstance3D` je Gebäude aus dem Blender-Export.

**Eingebaut:** `scripts/world/chunk_merger.gd` fasst die Einzelmeshes eines
Chunks über den Static Mesh Merger zu **einem** Mesh je Material zusammen
(`ChunkStreamer.merge_chunks`, abschaltbar). Der Halter bekommt die **inverse
Welttransform** des Chunk-Knotens: der Merger backt Welttransformationen in die
Vertices, ohne Gegenrechnung wäre die Stadt um die Chunkposition gesprungen.

**Ergebnis (Bench):**

| | vorher | nachher |
|---|---|---|
| Draw Calls | 139 | **65** |
| `mesh_by_chunks` | 83 | **9** |
| Nodes | 4 694 | 4 620 |
| `process_frame_avg` | 6,869 ms | 6,765 ms |
| `main_scene_build` | 694 ms | 764 ms (+70 ms) |

Im laufenden Spiel nach 4 s: 58 statt 132 sichtbare Einzelmeshes. Der Aufpreis
beim Chunk-Aufbau (~8 ms je Chunk) fällt einmalig an, die Draw Calls dauerhaft.

**Was der Merge NICHT anfasst:** die Kollision. Sie läuft über
`ChunkCollision.attach()` mit eigenen StaticBodies und bleibt unberührt —
`test_kollision_bleibt_erhalten` prüft das mit einem Strahl vor und nach dem
Merge (gleiche Aufschlaghöhe). Knoten mit Kindern (LOD-Ketten) und Knoten mit
Skript werden **samt Teilbaum** übersprungen; eine erste Fassung verschmolz das
Kind-Mesh trotzdem und verlor dessen Geometrie (gemessen: 10 statt 9).

Nachweise: `tests/test_chunk_merger.gd` (4 Tests). Stand damals 199 Tests /
3 325 Asserts — heute **249 Tests / 4 737 Asserts** (33 Testdateien) grün,
davon 27 „Pending" (gebackene Chunks fehlen im frischen Klon, siehe
`assets/README.md`), 0 Engine-Fehler, `gdlint` sauber.

### 3.7 Berlins echtes Nachtleben — ERLEDIGT

Der Auftrag war, das reale Nachtleben der Stadt ins Spiel zu holen. Vorher gab
es keines: `grep -rEi "club|bar|nachtleben|party"` in `scripts/` und `data/`
ergab null Treffer, und auch kein begehbares Gebaeude (`interior|begehbar` = 0).
Die Stadt war reine Fassade.

**Ergebnis:** 17 echte Orte an ihren Adressen, sieben Partymeilen, zehn Clubs mit
**4 638 m2 begehbarer Innenflaeche**.

| Aspekt | Entscheidung | Begruendung |
|---|---|---|
| Massstab | **1:1** (war 1:6, beim Umbau umgestellt) | Die 1:6-Entscheidung galt fuer die 1,5-km-Welt: bei 1:1 sprengte Sisyphos (4,7 km) das Sichtfenster. Seit 0a ist die Welt 43 x 38 km, also stimmen die Abstaende wieder — `data/nightlife.json` traegt `scale: 1.0`, Berghain liegt 2 046/1 154 m vom Alex (echt 2 326 m Luftlinie). `test_der_berghain_ist_echt_weit_weg` haelt das fest. |
| Koordinaten | aus Adressen gerechnet, nicht getippt | `tools/build_nightlife.py` mit demselben Geo-Anker wie `build_transit_stops.py`; Test prueft PLZ gegen Bezirk |
| Innenraeume | Geometrie-Beschreibung ohne Physik (`InteriorSpace`) | testbar ohne Renderer; der Builder baut daraus Meshes/Bodies |
| Watergate | bleibt leeres graues Gebaeude | geschlossen am 31.12.2024 — Clubsterben ist Teil der Stadt |
| Nacht | echte `open_days` je Ort | Samstag 00:00: 16 von 17 offen. Ein Spieltag = 96 min, die Woche laeuft mit. |
| Tuer | Text im HUD, **kein** Wuerfel | Berghains Auswahlregel ist unbekannt; ein zufaelliges "abgelehnt" waere erfunden |
| Reservierung | Clubflaeche sperrt Parzellen + Dach-Regel | sonst steht Berghain in einem Wohnhaus. Gemessen: 2 Haeuser im Club der Visionaere, auf 3,6 m gekappt (Hinterhof-Logik) |

Der wichtigste Nebeneffekt war ein Fehler, der schon vorher da war: der
Parzellen-Generator in Godot und `tools/build_chunks.py` liefen **nicht**
identisch (Zufallsfolge durch einen frueheren `can_build_at`-Test verschoben).
Erst nach drei Korrekturen: **747 = 747 Gebaeude, 0 abweichende Chunks**.
`tests/test_nightlife_bake_sync.gd` ruft das Python-Modul direkt auf und haelt
die Zahl dauerhaft.

Belebung (nachgezogen): Tresen mit `E`, 6 EUR pro Getraenk und ein
angeheiterter Spieler (`add_buzz`, Kamera-Roll + traegere Maus + langsamer),
sowie Menschen, die mit der Nacht kommen — Samstag 00:00: 82 in neun offenen
Clubs, mittags null. Sie sind bewusst **keine** `HumanoidActor` (Skelett +
20 Physikbodies je Figur waeren ~3 200 Koerper), sondern schlanke
`CharacterBody3D` auf derselben Kollisionsebene — schiessbar wie alles andere.

Offen bleibt: keine Tuer-Mechanik (bewusst: die Auswahlregel ist unbekannt),
keine echte Musik/Hoerprobe, keine Sitzmoeglichkeiten oder Garderobe.

### 2.3 Bebauungsdichte nach der Ursprungs-Korrektur — ERLEDIGT

Frage war: sind die zwei leeren Blockmitten (753 statt 763 Gebäude) gewollt
oder ein Artefakt der Ursprungs-Korrektur?

**Antwort: gewollt.** Gemessen über alle 100 Chunks sind genau zwei unbebaut
(`1_7` und `7_2`) — und beide stehen so in `WorldBuilder.is_park()`:

```
func is_park(cx: int, cy: int) -> bool:
	# Zwei gruene Lungen im Startsektor (bewusst asymmetrisch).
	return (cx == 1 and cy == 7) or (cx == 7 and cy == 2)
```

Aufgeschlüsselt: `7_2` liegt mit 10 von 25 Stichproben im Flussbett (doppelt
erklärt), `1_7` hat weder Wasser noch Fluss — reiner Park. Kein Artefakt.

Statt der geforderten Sichtprüfung per bpy-Rendering (dafür bräuchte es das
Blender-Wheel, und ein Bild beweist keine Zahl) steht die Aussage jetzt als
Test: `tests/test_parcel_density.gd` prüft, dass genau zwei Chunks leer sind,
dass beide Parks sind, dass in keinem Park etwas steht, dass die Summe 753
bleibt und dass der Parkboden über dem Wasser liegt.

### 2.4 LoD2-Daten wirklich einspielen — erledigt (Alternative zur blockierten Quelle)

Der amtliche Weg war blockiert: `gdi.berlin.de` liefert den ATom-Feed für die
1×1-km-LoD2-Kacheln, die Sandbox kommt dort nicht raus. Statt den Punkt als
blockiert stehen zu lassen, gibt es jetzt eine **Alternative**:

* **Quelle:** `kylemichaelreaves/berlin-architecture-geometry`,
  `out/map-buildings.geojson` (1 295 896 B, 2 521 Features). Über
  `api.github.com` → `git/blobs/<sha>` geholt (Dateien > 1 MB liefern über
  `contents` keinen Inhalt).
* **Lizenz:** LoD2-Teil = **Datenlizenz Deutschland Zero 2.0** (keine
  Pflichten). Die 166 `hero-*`-Features im selben Datensatz sind OSM/ODbL
  (share-alike) und wurden **verworfen**.
* **Reprojektion:** `tools/lod2_reproject.py` (WGS84 → EPSG:25833, `pyproj`),
  `--selftest` prüft Alexanderplatz auf ±1 m, `--anchor-bake` verschiebt den
  Satz auf den Weltanker, `--min-area` filtert Artefakte.
* **Ergebnis:** `data/lod2_buildings.geojson`, **364 echte Grundrisse**,
  4,9 × 3,2 km, Flächen 10–17 059 m² (Median 261 m²), Höhen 4,3–63,0 m
  (Median 19,3 m).

**Der Datensatz war zu 85 % Müll — das fiel erst durch Nachmessen auf.** 1 991
der 2 355 Features sind Fragmente von je ~2,4 m², verstreut über 3 × 3 km; ihre
`footprint_m2`-Eigenschaft behauptet dagegen bis zu 3 311 m². Geometrie und
Eigenschaften passen bei 174 Features nicht zusammen (Faktor > 2). Das sind
Extraktionsartefakte, keine Gebäude: in Berlin gibt es keine 2,4-m²-Häuser, und
Garagen liegen bei 15–20 m². Der Konverter verwirft sie mit `--min-area 10`
(Default). Ohne den Filter lag der Median-Grundriss bei 2,4 m² und die
Median-Höhe bei 3,0 m — mit Filter 261 m² und 19,3 m.
* **Lizenz pro Feature:** jedes Feature trägt `license: DL-DE-Zero-2.0` —
  nicht nur der Dateikopf. Sobald ein Datensatz aus mehreren Quellen kommt,
  ist die Dateiebene zu grob.

**Der Datensatz ist ein Auszug, kein Vollbestand.** Nach dem Artefaktfilter
bleiben 364 Gebäude auf 4,9 × 3,2 km. Für die **tatsächlich spielbare**
1,5 × 1,5 km = 2,25 km² große Welt gemessen:

| Kennzahl | Wert |
|---|---|
| echte LoD2-Gebäude in der Spielwelt | **119** von 364 |
| Grundfläche gesamt | 100 969 m² = **4,5 %** der 2,25 km² |
| Median-Grundriss | 235 m² |
| im Bake platziert | 119 in **29** von 100 Chunks |
| nach Fluss-/Platzfilter insgesamt | 346 Gebäude (18 verworfen) |

> **Korrektur 2026-12-01.** Hier standen „64 Gebäude / 6,1 % der 1 km² /
> 81 Chunks" — drei Zahlen, die alle aus derselben falschen Annahme kamen:
> einer 1-km²-Welt mit 100-m-Chunks. Die Welt war damals 1,5 km breit
> (`CHUNK_SIZE = 150`, `GRID_DIM = 10` → 2,25 km²). Der Fehler steckte auch im
> Test (`const CHUNK_SIZE := 100.0`), weshalb er sich selbst bestätigte.
>
> **Nachtrag 2026-12-03:** Diese Messung gilt für die alte 1,5-km-Welt. Bei
> 1:1 (`CHUNK_SIZE = 250`, `GRID_DIM = 174`, 5 762 gültige Chunks) muss die
> LoD2-Abdeckung neu gemessen werden — die 364 Gebäude des Auszugs verteilen
> sich auf 4,9 × 3,2 km mitten in einer 43 × 38 km großen Stadt.

**Gefundener Platzierungsfehler (2026-12-01).** `_load_lod2()` rechnete die
Chunk-lokale Position ohne die halbe Chunkbreite, die `chunk_to_world()`
genau wegen der Straßen auf den Chunk-Kanten hat. Folge: **252 von 348**
LoD2-Gebäuden standen genau **75 m** neben ihrer Chunk-Platte, also in der
Nachbarzelle. Am GLB war das nicht zu sehen, weil Boden, Wasser und Gebäude
denselben Versatz trugen — sichtbar war nur, dass Häuser über Chunk-Kanten
hingen (gemessen **97** Gebäude). Aufgefallen ist es erst beim Bau eines
Draufsicht-Renders (`tools/render_lod2_overview.py`), der den Datensatz gegen
den Boden legt statt gegen die Gebäude.

Behoben durch `to_chunk_local()` als **einzigen** Umrechenweg (vorher stand
die Subtraktion an zwei Stellen und driftete). Danach: 0 Gebäude außerhalb
ihrer Platte, 36 statt 97 mit Kantenüberstand, und ein Nebenbefund fiel mit
weg — zwei Häuser standen mitten auf der Spree, weil der Bake `is_river_only()`
nutzte (erlaubt Fluss **unter Brücken**, richtig für Fußgänger, falsch für
Bauten); jetzt `is_river()`.

`test_lod2_bake_consistency` prüft seither: alle Gebäude-Mitten in ±75 m
(**rot** gegen die alte Bake-Ausgabe, 89 Verstöße), kein Haus überwiegend
über einer `Water_*`-Fläche, und die Konstanten 150/750.**

**Alternativen geprüft, keine bessere gefunden.** Systematisch durchsucht:
GitHub (`berlin lod2`, `berlin gebaeude geojson`, `alkis berlin geojson`),
npm (`lod2`, `citygml`, `geojson buildings`, `osm buildings berlin`). Der
einzige weitere LoD2-Fund ist `Klotzkette/isometric-berlin` — ein
isometrischer Viewer für das Regierungsviertel (≈ 2,5 km²), dessen Daten als
`.json.gz`-Pakete pro Bauwerk vorliegen (`NOASSERTION`-Lizenz), ohne
GeoJSON-Flächengeometrie und ohne nutzbaren Vollbestand. Kein Ersatz. Deshalb wird die prozedurale Bebauung **nicht
ersetzt, sondern ergänzt** (`parcels_for_chunk`): LoD2 zuerst, dann die
prozeduralen Parzellen, deren Mitte in keinem LoD2-Grundriss liegt. Ersetzen
dünnte die Stadt aus — gemessen fiel Chunk (4,5) von 8 auf 1 Gebäude.
Ergebnis: **753 → 858 Gebäude**, 29 von 100 Chunks mit echten Footprints.

**Konflikt mit dem älteren Weltlayout.** Das synthetische Raster ist älter als
die echten Grundrisse. Gefiltert wird nur, wo das Layout **Physik** hat:
Fluss (14 Gebäude) und Alexanderplatz (0). Straßen bewusst **nicht** — 589 von
2 355 Gebäuden „liegen auf der Straße", das ist ein Artefakt der Nicht-
Deckung, kein Konflikt; Straßen sind flach. Der volle `can_build_at()`-Filter
würfe 603 Gebäude weg (26 %).

Ohne diesen Filter brach die zentrale Kollisionszusicherung: ein LoD2-Dach lag
**26,57 m über der Spree** an (−150, −353), `ground_height()` sagte Wasser.
Jetzt prüft `tests/test_lod2_bake_consistency.gd` direkt am GLB, dass kein
Gebäude-Node über einer `Water_*`-Fläche liegt — nicht am Filtercode, also
auch gegen Filterfehler robust.

**Abgrenzung Bake ↔ Laufzeit.** `chunk_streamer` bevorzugt
`worlds/chunks/*.glb`; `WorldBuilder.get_parcels()` ist nur der Fallback und
kennt LoD2 nicht. Deshalb bleibt `test_parcel_density` bei **753** (reine
Fallback-Referenz), und der neue Test hält fest, dass alle 100 GLBs gebacken
sind und jeder LoD2-Chunk eine GLB hat. Vorher war genau diese Lücke offen:
ein Bake ohne LoD2 wäre unbemerkt geblieben.

**Was von der Abnahme erfüllt ist:** Kollision deckt alle Grundrisse
(`test_lod2_bake_consistency`), keine Gebäude über Wasser, alle LoD2-Chunks
gebacken, **jedes Gebäude steht in seiner Chunk-Platte** (seit 2026-12-01
auch geprüft, nicht nur behauptet).

**Was noch fehlt:** der *visuelle* Beleg. Alle bisherigen Prüfungen sind
Zahlen am GLB. `tools/render_lod2_overview.py` rendert eine Draufsicht der
gebackenen Chunks und legt die LoD2-Grundrisse deckungsgleich darüber — damit
ist „steht an seinem Platz" am Bild ablesbar statt an Koordinaten.

**Was offen bleibt:** „Gebäudezahl weicht < 5 % von der amtlichen Statistik
ab" ist mit diesem Auszug nicht erfüllbar — 23 statt ~2 000 Gebäude/km². Dafür
bräuchte es den amtlichen Vollbestand (`gdi.berlin.de`, in der Sandbox
gesperrt). Die Abnahme ist damit **nicht** erfüllt; erfüllt ist „LoD2-Gebäude
sind echt, vermessen und stehen an ihrem Platz".

---

### 3.8 Was die 1:1-Umstellung im Untergrund kaputtgemacht hat — ERLEDIGT

Nach dem Maßstabswechsel auf 1:1 waren 38 Tests „pending" (fehlende GLBs) statt
rot. Nach dem Bake kamen **drei echte Fehler** zum Vorschein, alle gemessen:

| Befund | Messung | Ursache |
|---|---|---|
| Jolt-Limit gesprengt | „Failed to create underlying Jolt Physics body … Maximum is 10240" | 8 024 Aussparungen; jeder Bodenstreifen lief durch alle Rechtecke |
| 272 Bodenboxen je Chunk | Schwelle war 200; 27 200 für 100 Chunks | dieselben Aussparungen zerschnitten jeden Streifen in Bänder |
| 2 Props unter dem Boden | y < −1,0 bei 1 049 Props | 55 m breites Band ohne Kollision |

**1. Aussparungen indiziert.** `carve_rects` (8 024 Rechtecke) bekommt einen
räumlichen Index über 100-m-Zellen (`ChunkCollision.carve_near()`). Ein
Bodenstreifen sieht damit 1–4 statt 8 024 Rechtecke. Der Index wird über
`_carve_version` und die Listenlänge invalidiert — nötig, weil Tests
`carve_rects` direkt zuweisen und der Index sonst stehen bleibt (gemessen:
0 von 208 Treffern, die Rampe fehlte im Kollisionstest).

**2. Schächte nur im Radius.** `TransitNetwork.BUILD_RADIUS = 900 m`;
`ensure_around()` baut alle 2 s nach, was der Spieler zu Fuß erreicht. Vorher
lagen alle 8 024 Bodies auf einmal in der Welt.

**3. Band nicht mehr ganz verworfen.** `_add_ground()` hatte ein
`if is_river(wx, wz): continue` — es warf das ganze 62,5-m-Band weg, sobald
seine *Mitte* im Fluss lag (Fluss 110 m breit, selten bandbündig). An x = 918
fehlte so das Band z 437,5..500, obwohl der Fluss erst bei 492,5 beginnt.
Ausgespart wird jetzt ausschließlich über `_river_spans()` an den echten
Flusskanten.

**Nebenbefund:** `chunk_generator._build_ground()` legte zusätzlich eine
250 × 250-m-Platte über den Chunk — sie deckte die Zugangsgräben wieder zu
(Ray in die Grabmitte: 0,00 m statt −1,2 m). Sie kommt jetzt aus
`ChunkCollision._add_ground()`.

**Bodengranularität:** `GROUND_STRIP` 10 m → 25 m. Die Spree ist 110 m breit,
ihre Krümmung auf 25 m liegt weit unter 1 m — die feinere Auflösung kostete
nur Bodies.

Nachweise: `tests/test_chunk_collision.gd` (8), `test_transit_network.gd` (13),
`test_transit_ride.gd` (10), `test_repo_hygiene.gd` (7). Gesamtsuite
**497/516**; die 8 verbleibenden sind die schon vorher roten (Fluss/Brücken,
Texturen, LOD2-Bake, `test_gang_zum_bahnsteig_ist_begehbar`) — geprüft durch
`git stash` und Gegenprobe auf dem Basisstand.

---

### 3.6 Missionen: Sequenzen für Heists — ERLEDIGT

Bisher hatte jede Mission **genau ein** Objective. Eine Kette wie „hinfahren,
Wachen räumen, rauskommen" wäre damit in einem einzigen Zähler gestanden — und
drei Ziele nebeneinander wären in beliebiger Reihenfolge erfüllbar gewesen,
also kein Heist, sondern eine Checkliste.

**Gelöst über `stages` im JSON.** Jede Etappe hat dieselben Felder wie eine
Mission (`objective`, `objective_value`, optional `target_pos`/`target_radius`/
`title`/`hint`). Die Etappen laufen **streng der Reihe nach**: erst wenn Etappe
1 erfüllt ist, zählt Etappe 2.

Die eigentliche Schwierigkeit waren die **Zähler**. `counter_events` und
`observed` laufen global über die ganze Mission — und müssen das auch, sonst
verliert ein Spieler die 900 €, die er für die letzte Etappe schon verdient
hat, sobald Etappe 2 beginnt. Gleichzeitig darf die Vorgeschichte die nächste
Etappe nicht vorab erfüllen. Beides geht nur mit einem **Startwert je Etappe**
(`_stage_base`): Ereignis-Ziele zählen ab ihrem Betreten, `reach` und
`recruit_gang` brauchen keinen Startwert (Position bzw. Zustand, kein Zähler).

`fernsehturm_heist` ist jetzt die erste echte Kette:

| Etappe | Ziel | Wert |
|---|---|---|
| 1. Zum Turm | `reach` am Fernsehturm (−279, 1, 79), Radius 40 m | — |
| 2. Wachen räumen | `kill_count` | 4 |
| 3. Rauskommen | `survive_wanted` (Fahndung abschütteln) | 1 |

**Rückwärtskompatibilität:** sieben der acht Missionen haben keine `stages`
und verhalten sich exakt wie vorher. `mission_stages()` liefert für sie die
Mission selbst, `stage_count()` = 1. Ein eigener Test hält das fest.

**Spielstand:** `GameState.active_mission_stage` merkt sich Mission + Etappe,
`SaveSystem` schreibt das Feld mit. Ohne das stünde ein Heist nach F9 wieder
in Etappe 1, obwohl `GameState.missions` ihn als `active` führt. Ein
`restore_from_game_state()` stellt den Wert nur wieder her, wenn die Mission
laut Spielstand noch läuft — eine abgeschlossene Mission hat keine offene
Etappe.

**HUD:** `stage_advanced` ist ein eigenes Signal. Vorher kannte das HUD nur
`mission_started` und `objective_updated` und blieb bei „Ziel: 1 / 1" stehen,
obwohl die zweite Etappe lief. Jetzt steht dort „Wachen räumen (2 / 3) —
Ziel: 0 / 4"; die Zählung ist 1-basiert, damit „Etappe 1 von 3" auch so heißt.

**Abnahme (9 neue Tests, `test_mission_chain` 22/22):**

* Der Heist hat drei Etappen in fester Reihenfolge.
* Etappe 1 braucht Anwesenheit: `kill_count` schiebt die Mission **nicht**
  vor, solange Etappe 0 offen ist — gemessen `stage_index` bleibt 0.
* Die vier Wachen aus Etappe 1 erfüllen Etappe 2 **nicht** (anderes Objective,
  und der Startwert deckt den Rest).
* Die letzte Etappe schließt ab, zahlt 1 450 € **genau einmal** und setzt den
  Etappenzähler zurück.
* Etappenstand überlebt Speichern/Laden; eine abgeschlossene Mission nicht.
* Eine Mission ohne `stages` verhält sich wie vorher.
* HUD zeigt „(2 / 3)" und springt auf „(3 / 3)".
* `test_jede_mission_hat_vollstaendige_felder` prüft Pflichtfelder jetzt auch
  **in jeder Etappe** — eine Etappe ohne `objective_value` würde sonst still
  als Ziel 1 gelten und sofort erfüllen.
* `test_ziele_liegen_an_der_echten_stelle` rechnet die Turmkoordinaten
  (52.520815, 13.409419) gegen die Projektion aus der README nach.

**Dabei ein Datenfehler gefunden, der schon vorher da war:**
`fernsehturm_heist` hieß „Turmwache" und die Etappe „Zum Turm" — das Ziel
stand aber bei (4, 1, −6), also **283 m daneben auf dem Alex**. Kein Test
prüfte Missionsziele gegen die echte Lage; `test_missionen_liegen_in_der_spielwelt`
fragt nur, ob das Ziel in einem gültigen Chunk liegt, und das trifft auf den
Alex zu. Korrigiert auf **(−279, 1, 79)**, den echten Turm.

**Suite: 525 Tests / 514 grün / 11 skipped / 17 003 Asserts.**

---

## 3. Bewusst NICHT geplant

* **Multiplayer.** Kein Bedarf, und die Physik-Architektur (Jolt, Ragdolls,
  feste Autoloads) ist nicht darauf ausgelegt.
* **Echte Sprachausgabe / Dialoge.** `AudioDirector` synthetisiert; alles
  andere bräuchte Assets, die es im Repo nicht gibt (und nicht geben soll).
* **Mehr Gewalt als Dismemberment.** Das Spiel hat eine klare Grenze: Ragdoll,
  Blut, Abtrennen — aber keine Folter-Mechaniken. Die Postal-2-Vorbilder in
  Abschnitt 1 sind bewusst die **harmlosen** (Pinkeln, Feuer, Skateboard).
* **Fotorealistische Texturen.** CC0-prozedural, 600×600, das bleibt.

---

## 4. Reihenfolge (Vorschlag)

1. ~~**2.1 MultiMesh-Props**~~ — **erledigt** (130 → 120 Draw Calls, gemessen).
2. ~~**1.1 Ego-Ansicht**~~ — **erledigt** (3,40 m ↔ 0,00 m, Blickachse `dot = 1,00`).
3. ~~**1.2 Pinkeln**~~ — **erledigt** (2,51 s Strahl, 6 Pfützen, +1 Stern öffentlich).
4. ~~**1.3 Brennbare Spur**~~ — **erledigt** (6 m/s, 8 s, Kettenreaktion über `apply_hit`).
5. ~~**1.4 Skateboard**~~ — **erledigt** (1,8× Tempo, Feder-Schlepp 0,7–0,9 m).
6. ~~**2.2 Brücken/Fluss**~~ — **erledigt** (Wasser −1,2 m, Deck 0,0 m, 0 Lücken).
7. ~~**3.1 Untergrund**~~ — **erledigt** (329 Zugangspunkte, 171 begehbare
   Graeben, 137 statt 5 722 Draw Calls).
8. ~~**3.2 Tag/Nacht, Wetter, Spielstand**~~ — **erledigt** (drei MIT-Addons,
   Wetter und Spielstand selbst; 138 Draw Calls, Regen +0,21 ms).
9. ~~**3.3 ÖPNV benutzbar**~~ — **erledigt**: `TransitRide` hält an den
   gebauten Bahnsteigen, Ein-/Aussteigen mit F, Bremsformel (Abweichung
   < 5 cm am Halt), Wenden am Linienende, Stationen zählen für Missionen.
   Vorher war das Netz reine Kulisse (0 Treffer für `board|ride|passenger`).
10. ~~**3.4 Gang-Rekrutierung**~~ — **erledigt**: bis zu 3 Mitglieder,
    700 EUR je Kopf, Folgen über `set_nav_direction`, Mitkämpfen nur bei
    Fahndung, HUD-Leiste. Vorher: 0 Treffer für `crew|recruit|gang_member`.
11. ~~**3.5 Grafik: PBR + HDRI**~~ — **erledigt**: 7 ambientCG-Sets
    (Color/Normal/Roughness, 2K → 512 px, 1,37 MB) und 2 Poly-Haven-HDRIs,
    CC0 über `asset_fetch.py --targets pbr_berlin`. Vorher: nur prozedurale
    256-px-Kacheln **ohne Normal** — gemessen `normal_enabled=false` auf
    Boden, Pflaster und Fassade.
12. ~~**3.6 Missionen: Sequenzen für Heists**~~ — **erledigt**: `stages` im
    JSON, streng sequenziell, mit Startwert je Etappe gegen vorab erfüllte
    Zähler. `fernsehturm_heist` ist eine dreistufige Kette, Etappenstand
    überlebt F9, HUD nennt „Etappe 2 von 3". 8 neue Tests.
13. ~~**2.3 / 2.4**~~ — **erledigt**: drei tote Konstanten entfernt
    (`TOWER_POS` mit der falschen Turmposition, `ANCHOR_X`/`ANCHOR_Z` als
    Kopie des Konverter-Ankers ohne Wirkung), drei verwaiste `.uid`-Dateien
    geloescht, und ein Test (`test_keine_verwaisten_uid_dateien`) haelt das
    sauber.

Jeder Punkt wird erst begonnen, wenn der vorherige **gemessen** abgenommen ist.
Ein Feature, das nur im Code steht, zählt nicht.

---

## 5. Release-Pfad — ERLEDIGT (Stand: 249 Tests / 4 737 Asserts)

Drei Blocker, alle drei gefunden, weil der *frische Klon* geprüft wurde und
nicht der Arbeitsbaum:

| Blocker | Wirkung | Behebung |
|---|---|---|
| `buses/default_bus_layout` zeigt auf gitignorierte, nirgends erzeugte Datei | **kein Ton im Release**, Tests trotzdem grün | `audio_director.gd::_ensure_sfx_bus()` legt den Bus zur Laufzeit an |
| `scaling_3d/mode=1` (FSR1) im Mobile-Renderer | Godot verwirft den Modus bei jedem Start; `scale = 0.85` (der dokumentierte Performance-Hebel) wirkt nicht | `mode=0` (Bilinear) + Test Renderer × Upscaler |
| `export_presets.cfg` gitignored, `geojson` ist für Godot ein `TextFile` | Release hätte **ohne LoD2** gebaut, mit prozeduralen Ersatzgebäuden | `export_presets.example.cfg` mit `include_filter` |

Gemeinsam ist allen drei: eine Konfiguration, die niemand liest, ein Log, das
niemand liest, eine Suite, die beides nicht abdeckt. Deshalb sind die
Gegenmaßnahmen Tests, nicht Kommentare:

* `test_projektdatei_verweist_nur_auf_vorhandene_pfade` — jeder `res://`-Pfad
  in `project.godot` gegen das Dateisystem,
* `test_sfx_bus_existiert_und_die_pool_player_haengen_daran`,
* `test_projektdatei_setzt_keinen_upscaler_den_der_renderer_verwirft`,
* `test_export_vorlage_nennt_alle_laufzeit_daten`.

### Missionen: startbar und abschließbar

Zwei Löcher derselben Klasse wie oben — Funktionalität, die im Code steht und
im Spiel nie erreicht wird:

* **`start_mission()` ohne Aufrufer.** Vier Aufträge in `data/missions.json`,
  vollständiges `MissionSystem`, keine Möglichkeit sie zu starten. Jetzt
  TAB-Auftragsauswahl im HUD (`toggle_mission_menu()`), Liste aus
  `available_missions()`, Klick startet.
* **`steal_vehicle` ohne Melder.** `taxi_wars` verlangt es, gemeldet wurden nur
  `kill_count`/`dismember_count`. Jetzt an `player.entered_vehicle` gehängt.

Nachweise: `test_missionsmenue_listet_und_startet_einen_auftrag`,
`test_steal_vehicle_ziel_ist_erreichbar` (nimmt den echten Signalweg, nicht
`report_event` — ein Test gegen die Methode wäre grün geblieben).

### Missionsfortschritt im Spielstand

`GameState.missions` wurde gespeichert und geladen, `MissionSystem.completed`
nie daraus gefüllt — nach F9 waren alle Aufträge wieder offen. Beim Reparieren
zeigte sich, dass `start_mission()` auch `completed` nicht prüfte: **320 € pro
Klick**. Jetzt `restore_from_game_state()` (aus `setup()` und nach jedem
Laden) plus Wiederhol-Sperre.

Nachweise: `test_abgeschlossene_missionen_ueberleben_das_laden`,
`test_abgeschlossene_mission_ist_nicht_wiederholbar`.

### Ziele und Höhen gegen die echte Geometrie

* `taxi_wars` zeigte auf (150, 1, 50) — die Taxi-Routen laufen nur auf jeder
  **zweiten** Chunk-Kante (`range(0, count, 2)`), bei z = 50 ist die nächste
  Achse 100 m weg. Ziel jetzt (150, 1, 150). Der erste Fix (z = 75) war falsch
  und wurde vom neuen Test in derselben Minute widerlegt.
* LoD2-Höhen gingen ungeprüft in den Bake: min 1,9 m, max 63,0 m über 364
  Gebäude. Jetzt auf 3–90 m geklemmt.

Nachweise: `test_ziele_liegen_nicht_abseits_der_fahrbahn`,
`test_lod2_hoehen_sind_im_gebaeckten_chunk_begehbar`.

### Waffenbalance gemessen, nicht gelesen

Feuerraten im echten Spiel gemessen: Machete 131 DPS gegen Pistole 39 und
Schrotflinte 34 — der Nahkampf war die beste Fernkampfwaffe. Feuerrate und
Schaden lagen in zwei getrennten Tabellen. Jetzt eine Tabelle, alle drei
Schusswaffen bei 100 DPS.

Dabei zwei weitere Defekte gefunden: der Cooldown-Timer lief in
`_physics_process` statt `_process` (gegengemessen: 14,49/s statt 7,69/s bei
doppeltem Timer), und der Spielstand überschrieb beim Laden das komplette
Waffen-Dictionary samt Schaden.

Nachweis: `test_feuerrate_entspricht_den_waffendaten`,
`test_schusswaffen_sind_staerker_als_der_nahkampf`,
`test_laden_ueberschreibt_nur_die_munition_nicht_das_ganze_wafficht`.

**Was ein Export aus dem frischen Klon bewusst nicht enthält:**
`worlds/chunks/` (prozeduraler Fallback), `assets/textures/`,
`assets/audio/`. Gemessen: PCK 2 406 568 B mit `include_filter` +
`exclude_filter="tests/*"`, 0 `res://tests/` im Log. Details in
`RUN_AND_OPTIMIZE.md`, Abschnitt 5b.

---

## 6. Kombinierte Asset-, Grafik- & Animations-Pipeline (Masterprompt — GTA-5-Qualität auf iGPU & 8 GB DDR4 RAM) — ABGESCHLOSSEN (PHASE 1–5 / BATCH 1–11)

Überarbeitung und Strukturierung aller Animationen sowie der zugehörigen Asset- und
Beschriftungs-Anbindung mit dem Qualitätsziel **mindestens *GTA-5*-Niveau** bei
Bewegungen (natürliche Gewichtsverlagerung, geschmeidiges Blending, glaubwürdige
Fahrzeugreaktionen, saubere Ein-/Ausstiegs- und Interaktionsabläufe, keine steifen
„Roboter-Posen“ oder abgehackten Sprünge) und **strikter Tauglichkeit für ein
Laptop-Setup mit integrierter Grafik (iGPU) und 8 GB DDR4 RAM**.

### 6.1 Verbindliche Kombination der Werkzeuge

1. **Godot (GDScript / `AnimationTree` / `Tween` / `AnimationPlayer` / Shader) — Dynamik, Blending & Echtzeit-Reaktionen:**
   * Geschwindigkeits- & inputabhängige Bewegungen (`VehicleController`: Radrotation/Lenkwinkel/Nicken/Wanken auch im `kinematic_mode`, `TransitVehicle`: Anfahr-/Brems-Nicken & Schiebetüren, `PoliceHelicopter`: Rotoren & Kurven-Banking, `SkateboardSystem`: Carving-Neigung, `PlayerCameraRig`: Duck-Absenkung, Geh-Bob & Rückstoß-Decay).
   * Zustands-Blending & Überlagerungen (genau `1` `PlayerAnimationTree` mit `BlendSpace1D` `idle <-> walk <-> run <-> sprint`, `crouch_space`, `state_mux`, Oberkörper-`Blend2` & `-OneShot` über aktiver Beinbewegung; NPCs ohne `AnimationTree` mit geteilter `"gta"`-`AnimationLibrary`, 0,18 s Crossfades, Kurven-Neigung & Distanz-/Offscreen-LOD).
   * `Tween`-Übergänge (`DriverDoorPivot` an `VehicleController` beim Ein-/Aussteigen).
2. **Headless Blender (`BPY_BUILD_DIR=build/toolchain/bpy tools/blender/run_bpy.sh` -> `.glb` mit NLA/Actions):**
   * `assets/models/animated/characters/humanoid_core_clips.glb` (`280.4 KB`, `18` Clips auf dem 19-Knochen-Scitizia-Shared-Rig über exakte `M_rest^-1 @ R_char @ M_rest` Transformation).
   * `assets/models/animated/characters/boar_animated.glb` (`101.9 KB`, 8-Bone-Quadruped-Rig + `Idle`/`Walk`/`Run`) und `assets/models/animated/characters/squirrel_animated.glb` (`497.4 KB`, bestehendes Rig + `Idle`/`Walk`/`Run`).
3. **Python-2D-Skripte (`blender_assets/scripts/generate_shared_signs.py` -> `.png`) — Scharfe Beschriftungen & Displays:**
   * `assets/textures/shared/signs/`: `bvg_stop_sign.png` (`2.5 KB`), `bvg_daisy_display.png` (`1.5 KB`), `berlin_street_sign.png` (`1.4 KB`), `ampelmann_atlas.png` (`1.1 KB`) auf `PublicTransitSystem`, `TransitVehicle` (`InteriorRouteMonitor`) & `UrbanDetailBuilder` (`Strassenschilder`).

### 6.4 Phasen & Batch-Umsetzungsplan (Abnahmestatus)

| Phase / Batch | Umfang | Abnahmekriterium | Status |
|---|---|---|---|
| **Phase 1: Inventar** | Vollständige Bestandsaufnahme & Werkzeug-Zuordnung | Tabelle & Architektur dokumentiert | **ERLEDIGT** |
| **Phase 2: Struktur** | Ordner (`blender_assets/scripts/animations/`, `assets/models/animated/{characters,vehicles,props}/`, `assets/textures/shared/signs/`), `.gitignore`-Freischaltung | Verzeichnisse angelegt, `test_repo_hygiene` & `run_all_audits` grün | **ERLEDIGT** |
| **Batch 1 (Priorität Hoch)** | `humanoid_core_clips.glb` (`18` Clips), `PlayerAnimationController` (`AnimationTree`), `VehicleController` (`DriverDoorPivot`-`Tween`, Radrotation & Nicken/Wanken im `kinematic_mode`), `crouch`-Input | `test_animated_pipeline`, `test_vehicle_and_traffic`, `test_gta5_realism_and_parkour`, `test_anim_clips`, `test_character_model`, `test_camera_and_carry` grün | **ERLEDIGT** |
| **Batch 2 (Priorität Hoch)** | Shared `"gta"`-`AnimationLibrary` mit 0,18 s Crossfades & Start-Phasenversatz, `HumanoidActor`-Weichlenkung (`_steer_towards`) + Kurven-Banking + Distanz-LOD (`0/1/2`), `NightlifeCrowd.ActorStub`-Crossfades & LOD | Kein `AnimationTree` pro NPC, flüssige NPC-Übergänge & Kurvenneigung, iGPU-/RAM-LOD aktiv, `test_npc_ai`, `test_animation_states`, `test_nightlife_crowd` grün | **ERLEDIGT** |
| **Batch 3 (Priorität Mittel)** | Animierte `boar_animated.glb` & `squirrel_animated.glb` + Flucht-/Lauf-Crossfades in `CityLifeDirector`, 2D-PNG-Schilder/Displays (`bvg_stop_sign`, `bvg_daisy_display`, `berlin_street_sign`, `ampelmann_atlas`), `TransitVehicle`-Anfahr-/Bremsnicken, `StreetFurniture.tick_traffic_lights()` Ampelzyklus, `PublicTransitSystem` `Label3D` Distanz-Culling (`18 m`), `SwearGestureVM` kubisches Easing | `test_city_life_and_audit_cleanups`, `test_transit_ride`, `test_transit_network` (`16/16`, `762` Asserts), `test_street_furniture`, `test_swear_and_gta5_ui`, `test_sandbox_transit_tether` grün | **ERLEDIGT** |
| **Batch 4 & Phase 5 (Audit & Abschluss)** | `PlayerCameraRig` Duck-Absenkung/Geh-Bob/Rückstoß-Decay, `PlayerAnimationController`-OneShot für Nachladen/Wurf/Ellbogen, `PoliceHelicopter`-Kurvenbanking, `SkateboardSystem`-Carving-Neigung, Benchmark (`scenes/bench.tscn`: `process_frame_avg 20.95 ms`, `81` Chunks, `31` Humanoids) & Vollprüfung | `gdlint` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `test_animated_pipeline` (`10/10`, `49/49` Asserts), `test_renderer_compatibility` & alle geprüften GUT-Suiten grün | **ERLEDIGT** |
| **Batch 5 (Welt-Mechanismen & Ampel-Atlas)** | `shaders/escalator_scroll.gdshader` (`EscalatorSteps` + `LiftBeacons` MultiMeshes in `TransitNetwork`), Blender-Gelenk-Props (`interior_swing_door.glb` mit Annäherungs-`Tween` in `InteriorBuilder`, `bvg_barrier_arm.glb` an `PoliceSpikeStrip.spawn_roadblock`), `ampelmann_atlas.png` mit UV-Split (`0.0`/`0.5`) auf `StreetFurniture` | `gdlint` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `test_animated_pipeline` (`11/11`, `59/59` Asserts unter `mobile` & `gl_compatibility`), `test_transit_network` (`16/16`, `762` Asserts), `test_street_furniture` (`10/10`), `test_loot_and_interiors` (`13/13`) & `test_repo_hygiene` (`10/10`) grün | **ERLEDIGT** |
| **Batch 6 (Skyline-Beacons & Fahrzeug-Lichtik)** | `shaders/beacon_blink.gdshader` (GPU-Leuchtfeuer am `Fernsehturm`, Tele-Café-Ring & Baustellen in `WorldLandmarksBuilder`), dynamische Brems-/Rücklichter an `TransitVehicle`, blinkender Blaulichtbalken (`PoliceRoofBeacon_L/R`) an `VehicleController` (`&"police"`/`&"firetruck"`) | `gdlint` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `test_animated_pipeline` (`12/12`, `71/71` Asserts unter `mobile` & `gl_compatibility`), `test_vehicle_and_traffic` (`9/9`), `test_mission_vehicle_model` (`10/10`), `test_transit_ride` (`10/10`), `test_mission_chain` (`22/22`), `test_renderer_compatibility` (`6/6`) & `test_repo_hygiene` (`10/10`) grün | **ERLEDIGT** |
| **Batch 7 (Cross-Renderer-Wetter, Club-Neon & Leuchtspur-Tracer)** | `shaders/weather_precip.gdshader` (`WeatherPrecipSheet`-MultiMesh für Regen/Schnee in `gl_compatibility` & `mobile`), `shaders/club_neon.gdshader` (128-BPM-Puls auf `ClubNeonSign` & `BarNeonSign` in `NightlifeBuilder`), geteilter Leuchtspur-Tracer (`PlayerCombatHelper.spawn_bullet_tracer`) | `gdlint`/`gdparse` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `test_animated_pipeline` (`13/13`, `81/81` Asserts unter `mobile` & `gl_compatibility`), `test_weather_system` (`6/6`, beide Renderer), `test_nightlife` (`19/19`), `test_nightlife_crowd` (`12/12`), `test_nightlife_bake_sync` (`6/6`), `test_combat_and_traffic` (`6/6`), `test_renderer_compatibility` (`6/6`) & `test_repo_hygiene` (`10/10`) grün | **ERLEDIGT** |
| **Batch 8 (iGPU-Draw-Call-Batching & Distanz-Culling)** | Gleis- & Viaduktpfeiler-`MultiMeshInstance3D`s (`TrackSegmentsMultiMesh`, `ViaductPillarsMultiMesh`) in `TrainSurfSystem` (`4000` statt `4337` Meshes, `draw_calls_estimate 5354` statt `5688`, `process_frame_avg 9.64 ms` in `bench.tscn`), GPU-`visibility_range_end` & `OmniLight3D.distance_fade_enabled` über `NightlifeBuilder`, `PublicTransitSystem`, `InteriorBuilder`, `ParkBuilder` & `NightlifeCrowd` | `gdlint`/`gdparse` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `validate_world` (`0 ERROR, 0 WARN`), `test_animated_pipeline` (`14/14`, `89/89` Asserts unter `mobile` & `gl_compatibility`) & alle 13 abhängigen GUT-Suiten grün | **ERLEDIGT** |
| **Batch 9 (Glas-, Brücken- & ÖPNV-Innenraum-Culling + Nacht-Scheinwerfer)** | `DestructibleGlassPane.pane_visibility_range_end` (`110–115 m` für 60+ Haltestellen-/Laden-/ÖPNV-Scheiben), `TransitVehicle`-Innenraum-/Fahrgast-/`Label3D`-Culling (`36–280 m`) & dynamische Tag-/Nacht-Scheinwerfer (`_headlight_mat`), `ChunkGenerator`-Brückendeck-/-geländer-Culling (`LOD_FAR`) | `gdlint`/`gdparse` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `validate_world` (`0 ERROR, 0 WARN`), `test_animated_pipeline` (`15/15`, `95/95` Asserts unter `mobile` & `gl_compatibility`), `test_transit_ride` (`10/10`), `test_gta5_realism_and_parkour`, `test_sandbox_transit_tether`, `test_loot_and_interiors` & `test_repo_hygiene` (`10/10`) grün | **ERLEDIGT** |
| **Batch 10 (Vollständiges Sign-, LightPool-, Cockpit-, Spielplatz- & Kiosk-Culling)** | `Label3D`-Pools in `TransitNetwork` & `InteriorBuilder` (`28 m`), `PoiFacadeBuilder` (`80–115 m`), `PlaygroundBuilder` (`135 m`), `WorldSpots` (`95–130 m`), `VehicleInteriorBuilder` (Cockpit `55 m` & Scheiben `95 m`), `LightZones` (alle 24 Pool-Lichter mit `distance_fade_enabled` `42–58 m`) -> `0` ungedämpfte Weltlichter & `0` ungecullte `Label3D`s | `gdlint`/`gdparse` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `validate_world` (`0 ERROR, 0 WARN`), `test_animated_pipeline` (`16/16`, `122/122` Asserts unter `mobile` & `gl_compatibility`), `test_transit_network` (`16/16`, `762` Asserts), `test_loot_and_interiors` (`13/13`), `test_light_zones` (`9/9`), `test_gta5_realism_and_parkour`, `test_vehicle_and_traffic`, `test_mission_vehicle_model`, `test_renderer_compatibility` & `test_repo_hygiene` grün | **ERLEDIGT** |
| **Batch 11 (Chunk-Prop-, Zug-, Tier-, Charakter-, Fahrzeug- & Werkbank-Culling)** | `ChunkPropSpawner` (`115 m` + Fade) & `PropBatcher` (`120 m` MultiMesh-Culling über 1.049 Chunk-Props), `TransitVehicle` (Türen `220 m` & Lichter `180 m` -> `458/458` gecullt), `TrainSurfSystem` (`210–260 m` ohne Rad-/Stromabnehmer-Schatten -> `32/32`), `NightlifeCrowd` (`65 m` ohne Schatten -> `145/145`), `CharacterModel` (`135 m` nur für NPC-Skelette -> `Actors 27/27`), `CityLifeDirector` (Tiere `80–140 m` & Angelrute `90 m` -> `26/26`), `VehicleController` (`95–240 m` + Fallback-Räder sofort ausblendet & ohne Schatten -> `Traffic 56/56`), `WeaponBuilder` (Werkbank `65 m` -> `4/4`); `bench.tscn`: `4055 → 4000` Meshes, `draw_calls_estimate 5409 → 5346`, `process_frame_avg 10.13 → 8.31 ms` | `gdlint`/`gdparse` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`6/6`, `ERROR 0, WARN 2`), `validate_world` (`0 ERROR, 0 WARN`), `test_animated_pipeline` (`17/17`, `221/221` Asserts unter `mobile` & `gl_compatibility`) sowie alle 16 weiteren geprüften GUT-Suiten (`test_city_life_and_audit_cleanups`, `test_nightlife_crowd`, `test_nightlife`, `test_npc_actions_and_cutscenes`, `test_npc_ai`, `test_prop_batcher`, `test_prop_culling`, `test_world_prop_models`, `test_vehicle_and_traffic`, `test_mission_vehicle_model`, `test_loot_and_interiors`, `test_workbench`, `test_workbench_scene`, `test_transit_ride`, `test_renderer_compatibility`, `test_repo_hygiene`) grün | **ERLEDIGT** |
| **Batch 12 (Doppel-UrbanDetails-Fix, Barzeilen-MultiMesh-Batching, Loot-Culling & Asset-Audit-Bereinigung)** | Doppelten `_on_chunk_loaded`-/`UrbanDetails`-Spawn in `Main` (`_chunk_wired`) & `UrbanDetailBuilder` (`has("UrbanDetails")`-Guard, `Strassenschilder`/`PlakateSticker` ohne Schatten) behoben (`81` statt `162` `UrbanDetails`), `54` Partymeilen-Kiosk-Bars (`432` `MeshInstance3D`s) in `NightlifeBuilder` zu `6` `MultiMeshInstance3D`s (`BarShell_*`, `BarFloorMM`, `BarBenchMM`, `BarTapMM`, `Nightlife` `718 → 286` MIs) gebatcht, `SideStreets` (`260 m`), `Graffiti` (`135 m`), `LootPickupProp` (`55 m`), `LootContainer` & `BreakableLootCrate` (`85 m`, ohne Schatten -> `WorldSpots 36/36`, `InteriorBuilder 268/268`) gecullt, `5` verwaiste `retro_urban`-PNGs entfernt (`materials_and_shaders` nun `0 ERROR, 0 WARN`), `TrainSurfSystem` auf `494` Zeilen reduziert; `bench.tscn`: `multimesh_instances 2444 → 2204`, `mesh_instances 4000 → 3567`, `draw_calls_estimate 5346 → 4673` (`-673` Draw Calls) | `gdlint`/`gdparse` (`0`), `check_scripts` (`154/0`), `run_all_audits` (`5/6` komplett `0 ERROR, 0 WARN`, Gesamt `ERROR 0, WARN 1`), `validate_world` (`0 ERROR, 0 WARN, 157 INFO`), `test_animated_pipeline` (`18/18`, `232` Asserts unter `mobile` & `gl_compatibility`) sowie `test_nightlife`, `test_nightlife_crowd`, `test_nightlife_bake_sync`, `test_loot_and_interiors`, `test_chunk_streaming`, `test_smoke_world`, `test_world_integrity`, `test_world_prop_models`, `test_world_speed_normals_and_dialogues`, `test_city_life_and_audit_cleanups`, `test_renderer_compatibility` & `test_repo_hygiene` grün | **ERLEDIGT** |
| **Batch 13 (0-ObjectDB-Leak-Fix, Park-MultiMesh-Culling & Modularisierung von 8 Systemskripten)** | Zyklische Strong-Ref-Kette (`_parent`/`_root`) in GLoot `Prototype` per `WeakRef` aufgelöst (`58 ObjectDB instances leaked` + `1 resource still in use` auf **0** gesenkt!), verwaistes `retro_urban/Textures/tiles.png` entfernt, `ParkBuilder`-Vegetation (`Trees*` `240 m`), `Paths` (`260 m`), `LampPoles` (`175 m`, ohne Schatten) & `ParkBenches` (`135 m`, ohne Schatten) gecullt, `bench_headless.gd` autoload-sicher gemacht und `8` >500-Zeilen-Skripte modularisiert (`RadioSynthBank` → `radio_director.gd` `220`, `FireVisualsHelper` → `fire_system.gd` `454`, `WorkbenchPartsTab` → `workbench_panel.gd` `458`, `SkateboardTowTracker` → `skateboard_system.gd` `436`, `PropBatchBuffer` → `prop_batcher.gd` `438`, `LassoPhysicsHelper` → `lasso_system.gd` `464`, `ScitiziaBoneModifier` + `CharacterModelCatalog` → `character_model.gd` `466`, `ParkMaterials` → `park_builder.gd` `487`; `code_and_perf/size` von `33` auf `25` Skripte gesenkt) | `gdlint`/`gdparse` (`0`), `check_scripts` (`163/0`), `run_all_audits` (`5/6` komplett `0 ERROR, 0 WARN`, Gesamt `ERROR 0, WARN 1`, `size=25`), `validate_world` (`0 ERROR, 0 WARN, 157 INFO`), `0` `ObjectDB`-/`Resource`-Leaks, `test_animated_pipeline` (`19/19` unter `mobile` & `gl_compatibility`) sowie `test_workbench`, `test_workbench_scene`, `test_workbench_save_flow`, `test_skateboard`, `test_prop_batcher`, `test_prop_culling`, `test_fire_trail`, `test_radio_simlish_and_sounds`, `test_character_model`, `test_facial_and_gore_polish`, `test_integrations_upgrade`, `test_sandbox_transit_tether`, `test_world_prop_models`, `test_npc_actions_and_cutscenes`, `test_loot_and_interiors`, `test_renderer_compatibility` & `test_repo_hygiene` grün | **ERLEDIGT** |
| **Batch 14 (WorldLandmarks modularisiert & `-s`-autoload-frei)** | `world_landmarks_builder.gd` von `686` auf `400` Zeilen reduziert: Material-/Mesh-/GLB-Fabrik in `world_landmark_factory.gd` (`192` Z.), Interaktions-/Autoload-Helfer in `world_landmark_interactions.gd` (`92` Z.); `WorldBuilder` und `AudioDirector` werden dynamisch über den `SceneTree`-Root aufgelöst, die öffentliche `WorldLandmarksBuilder`-API bleibt erhalten. | `gdparse`/`gdlint` bestanden; Headless-Import erfolgreich, `check_scripts`: `GEPRUEFT=167 KAPUTT=0`; `test_features_5_to_9.gd` `5/5` unter `mobile` und `gl_compatibility`; vollständige GUT-Suite je Renderer `87` Skripte/`771` Tests, `743` bestanden, `28` pending wegen fehlender Bake-/Skybox-Assets; `validate_world`: `0 ERROR, 0 WARN, 157 INFO`; Audit `0 ERROR, 1 WARN` (übrige Langskripte) | **HEADLESS-VERIFIKATION BESTANDEN; 28 ASSET-BEDINGTE PENDING** |
| **Batch 15 (NPC-Action-Library modularisiert)** | `npc_action_library.gd` von `684` auf `39` Zeilen verkleinert; der unveränderte `139`-Aktionen-Katalog liegt in `npc_action_data.gd` (`157` Z.), die Pose-Auswertung in `npc_action_evaluator.gd` (`499` Z.). `NpcActionLibrary.ACTIONS`, `all_action_ids`, `has_action`, `actions_in_category`, `meta` und `evaluate` bleiben als kompatible Fassade erhalten; Fallback auf `NpcActionPosesExtra` bleibt angebunden. | Godot-Import und `check_scripts` bestanden; alle fünf betroffenen GUT-Suiten unter beiden Renderern grün: `test_features_5_to_9` `5/5`, `test_gta5_realism_and_parkour` `5/5`, `test_npc_actions_and_cutscenes` `4/4`, `test_substances_and_melee` `6/6`, `test_swear_and_gta5_ui` `7/7`; komplette GUT-Suite je Renderer `743` bestanden, `28` pending wegen fehlender Bake-/Skybox-Assets | **HEADLESS-VERIFIKATION BESTANDEN; 28 ASSET-BEDINGTE PENDING** |
| **Batch 16 (Blender-Runner argument- und install-stabil)** | `tools/blender/run_bpy.sh` akzeptiert jetzt den dokumentierten optionalen `--`-Separator, prüft das installierte Modul per `find_spec` statt eines Imports ohne Stubs und verifiziert den bpy-Import mit `LD_LIBRARY_PATH`. | `bash -n` bestanden; Blender-Overview-Check `360/360`; `run_bpy.sh blender_export.py -- --mode all` exportiert `23` GLBs; Python `10/10` und `lod2_convert.py --selftest` bestanden. Der dokumentierte Godot-Source-Build wurde abgeschlossen; `tools/run_tests.sh` danach mit Exit `0`: Import OK, `check_scripts` `167/0`, GUT in beiden Renderern je `87` Skripte/`771` Tests (`743` bestanden, `28` pending), `validate_world` `0 ERROR/0 WARN`; Audit `0 ERROR/1 WARN`; gesamter Prüfprozess `tests=0 audits=0`. | **GODOT- & BLENDER-VERIFIKATION BESTANDEN; 1 AUDIT-WARNUNG** |
| **Batch 17 (CityMapPanel-Zeichenlogik modularisiert)** | Kartenrendering (Raster, Parks/Spree, Transitlinien, Bezirke, POIs, GPS und Spieler-Marker) aus `city_map_panel.gd` in `city_map_draw_helper.gd` ausgelagert; öffentliche Panel-/Waypoint-API unverändert. `city_map_panel.gd`: `601 → 387` Zeilen; Helper: `246` Zeilen. | `gdparse`/`gdlint` für alle `254` GDScript-Dateien bestanden; Godot-Import und `check_scripts`: `168/0`; Python `10/10`; vollständige GUT-Suite je Renderer (`mobile`, `gl_compatibility`): `87` Skripte/`771` Tests, `743` bestanden, `28` pending wegen fehlender Bake-/Skybox-Assets, `16.821` Assertions; `validate_world`: `0 ERROR, 0 WARN, 157 INFO`; Audit `0 ERROR/1 WARN` (22 Skripte über 500 Zeilen). `tools/run_tests.sh` und Audit-Runner: Exit `0`. | **HEADLESS-VERIFIKATION BESTANDEN; 28 ASSET-BEDINGTE PENDING, 1 AUDIT-WARNUNG** |
| **Batch 18 (Cutscene-Katalog modularisiert)** | Preset-Auflistung, Missionszuordnung und fünf Cutscene-Spezifikationen nach `cutscene_catalog.gd` extrahiert; `CutsceneDirector`-API und `_build_preset`-Fassade bleiben erhalten. `cutscene_director.gd`: `628 → 490` Zeilen; Katalog: `155` Zeilen. `test_cutscene_catalog_presets_are_complete` ergänzt. | `gdparse`/`gdlint` für alle `255` damaligen GDScript-Dateien bestanden; extrahierter Preset-Body byte-identisch zum bisherigen Stand. PR `#3` als `5dd74d5` gemergt; CI (`Validator-Selbsttest`, `Welt-Geometrie`) grün. Der vollständige GUT-Lauf in Batch 19 enthält den Cutscene-Test (`5/5` im betroffenen Skript je Renderer). | **ERLEDIGT; CI- UND GUT-VERIFIZIERT** |
| **Batch 19 (VehicleInteriorBuilder modularisiert)** | `vehicle_interior_builder.gd` von `630` auf `469` Zeilen reduziert; Fahrzeugdaten und Cockpit-GLB-Cache nach `vehicle_interior_catalog.gd` (`123` Zeilen), Material-/Mesh-Fabriken nach `vehicle_interior_parts.gd` (`55` Zeilen) ausgelagert. `_load_cockpit_glb` und `_spec_for_skin` bleiben als delegierende Fassaden erhalten; extrahierte Spezifikationen und Fabrikfunktionen sind unverändert. `test_vehicle_interior_catalog.gd` prüft alle `20` Modell-Skins, die Fassade sowie Race-/Schwerlast-Sonderfälle. Godot-UID-Sidecars für die neuen Dateien und den Batch-18-Katalog ergänzt. | `gdparse`/`gdlint` für alle `258` GDScript-Dateien bestanden; Godot-Import erfolgreich, `check_scripts`: `171/0`; Python `10/10`; neuer Katalogtest `3/3`, betroffene Fahrzeug-/Cutscene-Suiten grün. Vollständige GUT-Suite je Renderer: `88` Skripte/`775` Tests, `747` bestanden, `28` pending wegen fehlender Bake-/Skybox-Assets, `17.230` Assertions; `tools/run_tests.sh`: Exit `0`; `validate_world`: `0 ERROR, 0 WARN, 157 INFO`. Audit: `0 ERROR, 1 WARN` (`code_and_perf/size`: `20` Skripte über 500 Zeilen). Mobile-GUT protokollierte zusätzlich `6` ObjectDB-Instanzen beim Prozessende; die gezielten Fahrzeug-/Cutscene-Läufe waren leckfrei. | **ERLEDIGT; RUNTIME BESTANDEN; 28 ASSET-BEDINGTE PENDING, MOBILE-SHUTDOWN-WARNUNG** |
| **Batch 20 (InteriorBuilder-Möblierung modularisiert)** | `interior_builder.gd` von `641` auf `393` Zeilen reduziert; archetyp-spezifische Möblierung, GLB-Prop-Kollisionen, Werkbank-/Interaktionscallbacks und Loot-Container/Crates/Pickups nach `interior_furnishing_builder.gd` (`278` Zeilen) ausgelagert. `_furnish_interior` bleibt als delegierende Fassade erhalten; Katalogauflösung, Streaming, Shell-Geometrie, Türen, Schilder und `_add_facade_sign` bleiben unverändert. Der Safehouse-Stash bleibt an `GameState.stash_inventory` gebunden. Regressionstests prüfen Stash-Binding und Weitergabe des Interior-Workbench-Callbacks. | `gdparse`/`gdlint` für alle `259` GDScript-Dateien unter `scripts/` und `tests/`; Godot-Import erfolgreich, `check_scripts`: `172/0`; Python `10/10`. Vollständige GUT-Sweeps je Renderer: `88` Skripte/`775` Tests, `747` bestanden, `28` asset-bedingt pending; nach dem zusätzlichen Callback-Test lief `test_loot_and_interiors` in beiden Renderern `14/14` mit `504` Assertions. Außerdem `test_integrations_upgrade` `16/16`, `test_animated_pipeline` `19/19`, `test_gta5_realism_and_parkour` `5/5`; `validate_world`: `0 ERROR, 0 WARN, 157 INFO`. Audit: `0 ERROR, 1 WARN` (`code_and_perf/size`: `19` Skripte über 500 Zeilen; `InteriorBuilder` nicht mehr in der Liste). Der vollständige `gl_compatibility`-GUT-Lauf protokollierte `6` ObjectDB-Instanzen beim Prozessende; die fokussierten Interior-/Callback-Läufe unter beiden Renderern endeten leakfrei. | **ERLEDIGT; FOKUS-RUNTIME BESTANDEN; 28 ASSET-BEDINGTE PENDING, GL-SHUTDOWN-WARNUNG, 1 AUDIT-WARNUNG** |
| **Batch 21 (Hehler-Panel in `RpgPanels` modularisiert)** | `rpg_panels.gd` von `635` auf `497` Zeilen reduziert; Hehler-Rendering und Verkaufs-/Geldwäsche-/Shop-/Munitionscallbacks nach `rpg_fence_panel_builder.gd` (`193` Zeilen) ausgelagert. `RpgPanels` behält öffentliche Panel-API sowie die bisherigen Callback-Fassaden. `test_fence_panel_sale_button_uses_trade_flow` prüft Rendering, Signalweg und tatsächlichen Schwarzverkauf; der GitHub-Workflow führt nun `test_rpg_systems.gd` aus. | `gdparse`/`gdlint` für die drei geänderten GDScripts bestanden; Workflow-YAML geparst; Godot-Import auf GitHub Runner, Validator-Selbsttest, gezielter GUT-Lauf `test_rpg_systems.gd` (`10` Tests) und Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 22 (GameHUD-Missionsauswahl modularisiert)** | `hud.gd` von `1320` auf `1266` Zeilen reduziert; Aufbau und Rendering der Missionsauswahl nach `hud_mission_panel_builder.gd` (`69` Zeilen) ausgelagert. `GameHUD` behält `toggle_mission_menu`, `_build_mission_panel`, `_refresh_mission_list` und den Missionsstart-Callback als kompatible Fassade. Regressionstest prüft Panel-Sichtbarkeit, Verarbeitung während Pause, Button-Signal sowie wiederholtes Öffnen/Schließen. | `gdparse`/`gdlint` für die drei geänderten GDScripts; Workflow-YAML und UID-Sidecar geprüft. GitHub Runner: Import, Validator-Selbsttest, `test_rpg_systems.gd` (`10` Tests), `test_hud_and_audio.gd` (`14` Tests) und Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 23 (GameHUD-Grundwidgets modularisiert)** | `hud.gd` von `1266` auf `1121` Zeilen reduziert; Aufbau der dauerhaft sichtbaren Basis-Widgets (Overlay, Minimap, Balken, Sterne sowie Geld-/Waffen-/Kompassanzeigen) nach `hud_base_widget_builder.gd` (`205` Zeilen) ausgelagert. `GameHUD` übernimmt weiterhin die Widgets in dieselben Felder und erstellt die übrigen Panels unverändert. Der HUD-Smoke-Test prüft zusätzlich die zurückgegebenen Controls und alle fünf Fahndungssterne. | `gdparse`/`gdlint` für die geänderten GDScripts bestanden; Workflow-YAML und UID-Sidecar geprüft. GitHub Runner: Import, Validator-Selbsttest, `test_rpg_systems.gd` (`10` Tests), `test_hud_and_audio.gd` (`14` Tests) und Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 24 (GameHUD-Status- und Kompasslogik modularisiert)** | `hud.gd` von `1121` auf `972` Zeilen reduziert; Debug-, Gang-, Club-, Transit-, Waffen-/Munition-, Fahrzeug-, Missionsziel- und Kompasstext nach `hud_status_text_helper.gd` (`192` Zeilen) ausgelagert. Die `GameHUD`-Felder und delegierenden Fassaden bleiben erhalten; die Missionszielsuche erfolgt weiterhin erst nach den bisherigen Nullprüfungen. Drei HUD-Regressionsprüfungen decken Kurs/Ziel/GPS, aktives Etappenziel und Haupt-/Nebenwaffe samt Munition ab. Der Workflow veröffentlicht bei HUD-GUT-Fehlern nun zusätzlich den relevanten Protokollschluss als Check-Anmerkung. | `gdparse`/`gdlint` für alle `263` GDScripts in `scripts/` und `tests/`; Workflow-YAML, eingebettetes Diagnose-Python, UID-Eindeutigkeit und Extraktionsäquivalenz geprüft. GitHub Actions Run `48911207938`: Godot-Import, Validator-Selbsttest, RPG-Systeme (`10` Tests), HUD/Audio (`17` Tests) und Weltvalidierung bestanden. Der Post-Merge-Run `48911733626` deckte die alte Testannahme auf, die Polizeiautos beim Gesamtzähler ignorierte; Folgefix in PR `#10` prüft zivile und Polizei-Fahrzeuge aus demselben synchronisierten HUD-Snapshot (`48912018185` bestanden). | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 25 (TransitNetwork-MultiMesh-Visualisierung modularisiert)** | `transit_network.gd` von `1347` auf `1234` Zeilen reduziert; MultiMesh-Szenenbau und Material-/Linienfarb-Fabriken in `transit_network_visual_builder.gd` (`175` Zeilen) ausgelagert. Maße und Material-/Helper-Zugriffe bleiben über `TransitNetwork`-Konstanten und delegierende Fassaden kompatibel. Neuer Regressionstest prüft gebündelte Meshes und den Rolltreppen-Shader; GitHub Actions führt nun `test_transit_network.gd` aus. | `gdparse`/`gdlint` für alle `264` GDScripts, Workflow-YAML und UID-Eindeutigkeit geprüft. GitHub Actions Run `49002073600`: Godot-Import, Validator-Selbsttests, RPG-/HUD-GUT, Transitnetz-GUT (`test_transit_network.gd`) und Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 26 (TransitNetwork-Zugangsbeschilderung modularisiert)** | `transit_network.gd` von `1234` auf `1156` Zeilen reduziert; Beschriftung der Zugänge, Linien-/Art-Text und Aktualisierung des `Label3D`-Pools nach `transit_network_sign_builder.gd` (`101` Zeilen) ausgelagert. `_build_signs`, `_update_signs`, `_nearest_line` und `_kind_label` bleiben als `TransitNetwork`-Fassaden erhalten; `signs`, Poolgröße, Sichtweite und Positionierung bleiben kompatibel. | `gdparse`/`gdlint` für alle `265` GDScripts sowie UID-Eindeutigkeit geprüft. GitHub Actions Run `49031015890`: Godot-Import, Validator-Selbsttests, RPG-/HUD-GUT, Transitnetz-GUT (`test_transit_network.gd`) und Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 27 (ChunkGenerator-Gebaeudebau modularisiert)** | `chunk_generator.gd` von `1156` auf `882` Zeilen reduziert; Parzellenkappung, Gebaeude-MultiMeshes, Fassadenmesh-/Materialfabriken, Fenster-/Sockel-/Attika-/Dachdetails und Kollisionsboxen in `chunk_building_builder.gd` (`415` Zeilen) ausgelagert. `_build_buildings`, `_build_facade_details` und bisherige Fassaden-/Materialzugriffe bleiben delegierende Fassaden; `ChunkGenerator` behaelt gemeinsame Material-/Mesh-Caches, Diagnosezaehler sowie LOD-/GLB-/MultiMesh-Fabriken. Regression prueft neun Parzellen, Haus-MultiMeshes, Sockel-/Attika-Instanzen und je-Haus-Kollisionen; Workflow fuehrt Fassaden- und Texturskalierungstests aus. | `gdparse`/`gdlint` fuer alle `266` GDScripts bestanden; Workflow-YAML, `426` UID-Sidecars und `git diff --check` geprueft. GitHub Actions Run `49035965278`: Import, Validator-Selbsttest, RPG-/HUD-GUT, Transitnetz-Regression, Fassaden-/Texturskalierungs-GUT und Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 28 (PlayerController-Hitscan modularisiert)** | `player_controller.gd` von `1347` auf `1253` Zeilen reduziert; Hitscan-/Trefferaufloesung nach `player_firearm_helper.gd` (`102` Zeilen) ausgelagert. `_execute_firearm_shot` bleibt als delegierende Fassade; Suppressor-/Fahndungslogik, Glas-/Reifentreffer, Tracer, Hitbox-/Actor-Aufloesung und Schadenspfad bleiben im selben Ablauf. Neuer `test_player_firearm.gd` prueft den Schuss ueber die Fassade bis zum Schaden am `HumanoidActor`; der Workflow fuehrt den GUT-Test aus. | `gdparse`/`gdlint` fuer alle `268` GDScripts bestanden; `428` UID-Sidecars eindeutig; extrahierter Methodenrumpf gegen den Originalstand verglichen (nur Receiver-Referenzen qualifiziert). GitHub Actions Run `49037457533`: Import, Validator-Selbsttest, RPG-/HUD-/Transit-/Chunk-Regressionen, Spieler-Feuerwaffen-Test und Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 29 (HumanoidActor-Todesablauf modularisiert)** | `humanoid_actor.gd` von `1347` auf `1259` Zeilen reduziert; Todes-Choreografie, Ragdoll-Start und Trefferimpulse in `humanoid_death_helper.gd` (`112` Zeilen) ausgelagert. `die`, `_tick_death_anim`, `_start_death_ragdoll`, `_apply_post_spawn_impulse` und `_impulse_bone` bleiben als delegierende Fassaden erhalten; Treffer-/Health- und Dismemberment-Logik bleiben im Actor. Regressionstest prueft, dass eine Explosion sofort ins Ragdoll wechselt; der Workflow fuehrt `test_ragdoll_get_up.gd` (`9` Tests) aus. | `gdparse`/`gdlint` fuer alle `269` GDScripts bestanden; Workflow-YAML geparst; `429` UID-Sidecars eindeutig; alle fuenf extrahierten Methoden mit dem Original verglichen (nur Actor-Receiver qualifiziert). GitHub Actions Run `49042057038`: Import, Validator-Selbsttest, RPG-/HUD-/Transit-/Chunk-/Feuerwaffen- und Humanoid-Tod/Ragdoll-Regressionen sowie Weltvalidierung bestanden. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 30 (VehicleController-Visualaufbau modularisiert)** | `vehicle_controller.gd` von `1213` auf `1062` Zeilen reduziert; Chassis-/Modellaufbau, Federbein-Raycasts und Ersatzraeder, Skin-Decals sowie Rueck- und Blaulichter nach `vehicle_visual_builder.gd` (`167` Zeilen) ausgelagert. `_build_chassis`, `_build_wheels`, `_build_skin_decals` und `_build_taillights` bleiben delegierende Fassaden; Modell-Ladecache, Fahrzeugphysik sowie Damage- und Interior-System bleiben unveraendert. Drei GUT-Regressionen pruefen Chassis-/Kollisionsgroesse und vier Federbein-Raycasts, zivile/Polizei-/Motorrad-Beleuchtung sowie Taxi-/Polizei-Decals; `validate-world.yml` fuehrt `test_vehicle_visual_builder.gd` aus und publiziert bei Fehlschlag die GUT-Diagnose. | `gdparse` fuer alle `430` getrackten GDScripts; `gdlint` fuer alle `275` Projekt-GDScripts (vendored Addons ausgenommen); Workflow-YAML, `431` UID-Sidecars, `git diff --check` und die unveraenderte Extraktion der vier Methoden (nur Receiver-/Konstantenzugriffe qualifiziert) geprueft. GitHub Actions Run `49045222036`: Godot-Import, Validator-Selbsttest, RPG-/HUD-/Transit-/Chunk-/Feuerwaffen-/Humanoid-/Fahrzeug-GUT und Weltgeometrie bestanden. PR `#16`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 31 (TransitNetwork-Schaechte und Verbindungsgang modularisiert)** | `transit_network.gd` von `1156` auf `885` Zeilen reduziert; `_build_shaft_geometry`, `_connect_shaft_to_platform` und `_gang_leg` nach `transit_network_shaft_builder.gd` (`300` Zeilen) ausgelagert. Die drei bisherigen `TransitNetwork`-Fassaden, Zaehler, `carve_rects`, Gang-Routen und gebuendelte Sichtdaten bleiben erhalten. `test_transit_network_shaft_builder.gd` (`3` Tests) deckt Ein-Body-Schacht, Bodenaussparung, Anschlussroute sowie Gang-Kollision/MultiMesh-Transform ab; `validate-world.yml` fuehrt den neuen Lauf inklusive Fehlerdiagnose aus. | `gdparse`/`gdlint` fuer `277` Projekt-GDScripts (vendored Addons ausgenommen), Workflow-YAML/Diagnose-Python, `433` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich (alle drei Methoden, nur Receiver-/Klassenzugriffe qualifiziert) bestanden. GitHub Actions Run `49047429402`: Godot-Import, Validator-Selbsttest, Transitnetz-Regressionen, neuer Schacht-Builder-Test und Weltgeometrie bestanden. PR `#17`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 32 (WorldBuilder-Strassen- und Gehwegziele modularisiert)** | `world_builder.gd` von `1122` auf `986` Zeilen reduziert; `nearest_street_point`, `street_point_near`, `_nearest_street` und `sidewalk_point_near` nach `world_navigation_helper.gd` (`168` Zeilen) ausgelagert. Die vier `WorldBuilder`-Fassaden und ihre bisherigen Aufrufsignaturen bleiben erhalten. `test_world_navigation_helper.gd` (`3` Tests) prueft Zielabstand, Richtungswahl sowie Gehweg-/Hoehenvertrag; `validate-world.yml` fuehrt den fokussierten Lauf samt Fehlerdiagnose aus. | `gdparse`/`gdlint` fuer `279` Projekt-GDScripts (vendored Addons ausgenommen), Workflow-YAML/Diagnose-Python, `435` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich aller vier Methoden bestanden (Receiverqualifizierung; `river_width()` durch die aequivalente Quelle `BerlinGeo.SPREE_WIDTH` ersetzt). GitHub Actions Run `49049427955`: Godot-Import, Validator-Selbsttest, neuer WorldBuilder-GUT-Lauf, Transit-/Chunk-/Spieler-/Humanoid-/Fahrzeug-Regressionen und Weltgeometrie bestanden. PR `#18`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 33 (WorldBuilder-Bauwerk-Abfragen modularisiert)** | `world_builder.gd` von `986` auf `950` Zeilen reduziert; `inside_building` und `facade_point_near` nach `world_building_query_helper.gd` (`49` Zeilen) ausgelagert. Beide `WorldBuilder`-Fassaden und ihre bisherigen Signaturen bleiben erhalten. `test_world_building_query_helper.gd` (`3` Tests) prueft Gebaeude-/Spawn-Abfrage, naechste Fassadenkante samt Aussennormale und den „keine Wand“-Fall im Spreebereich; `validate-world.yml` fuehrt den fokussierten GUT-Lauf samt Fehlerdiagnose aus. | `gdparse`/`gdlint` fuer `281` Projekt-GDScripts (vendored Addons ausgenommen), Workflow-YAML/Diagnose-Python, `437` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich beider Methoden bestanden (nur WorldBuilder-Receiver qualifiziert). GitHub Actions Run `49053450112`: Godot-Import, neue Bauwerk-Query-Regressionen, WorldBuilder-Navigation, Transit-/Chunk-/Spieler-/Humanoid-/Fahrzeug-Regressionen und Weltgeometrie bestanden. PR `#18`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 34 (WorldBuilder-Parzellenbau modularisiert)** | `world_builder.gd` von `950` auf `802` Zeilen reduziert; `_build_parcels`, `_pick_style` und `_floors_for` nach `world_parcel_builder.gd` (`164` Zeilen) ausgelagert. `get_parcels()` und sein invalidierbarer Ergebnis-Cache bleiben im `WorldBuilder`; die drei bisherigen Methoden behalten ihre Signaturen als delegierende Fassaden. `test_world_parcel_builder.gd` (`2` Tests) vergleicht die frische Parzellenberechnung vollstaendig mit dem Cache (inkl. Position, Stil, Geschosse, Hoehe und yaw) und prueft Stil-/Geschossbereiche; `validate-world.yml` fuehrt den fokussierten GUT-Lauf samt Fehlerdiagnose aus. | `gdparse`/`gdlint` fuer `283` Projekt-GDScripts (vendored Addons ausgenommen), Workflow-YAML/Diagnose-Python, `439` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich aller drei Methoden bestanden (Receiverqualifizierung und explizite statische Style-/Geschoss-Helperaufrufe). GitHub Actions Run `49054761929`: Import, Validator-Selbsttest, Parzellen-Regressionen, WorldBuilder-Navigation/-Abfragen, Transit-/Chunk-/Spieler-/Humanoid-/Fahrzeug-Regressionen und Weltgeometrie bestanden. PR `#18`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 35 (WorldBuilder-Fluss- und Brueckengeometrie modularisiert)** | `world_builder.gd` von `802` auf `742` Zeilen reduziert; `river_width`, `is_river`, `river_center_z`, `bridge_half_width`, `is_on_bridge`, `_is_on_bridge_river`, `bridge_decks` und `is_river_only` nach `world_waterway_helper.gd` (`96` Zeilen) ausgelagert. Alle bisherigen Signaturen und `WorldBuilder`-Fassaden bleiben erhalten; Hauptstrassennetz und Konstanten werden ueber den WorldBuilder-Receiver genutzt. `test_world_waterway_helper.gd` (`2` Tests) prueft BerlinGeo-Flussquelle und -Mittelachse, Deckbreite, bekannte Hauptstrassenbruecke, Deckrechtecke und Fluss-/Brueckenklassifizierung ueber Helper und Fassaden; `validate-world.yml` fuehrt den fokussierten GUT-Lauf samt Fehlerdiagnose aus. | `gdparse`/`gdlint` fuer `285` Projekt-GDScripts (vendored Addons ausgenommen), Workflow-YAML und Diagnose-Python, `441` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich aller acht Methoden bestanden (nur Receiver-/Helperqualifizierung). GitHub Actions Run `49090798086`: Godot-Import, Validator-Selbsttest, neue Fluss-/Bruecken-Regressionen, WorldBuilder-Navigation/-Abfragen/-Parzellen, Transit-/Chunk-/Spieler-/Humanoid-/Fahrzeug-Regressionen und Weltgeometrie bestanden. PR `#18`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 36 (WorldBuilder-Bebauungspruefungen modularisiert)** | `world_builder.gd` von `742` auf `686` Zeilen reduziert; `footprint_is_free`, `_crosses_major_street`, `can_build_at`, `is_outside_city` und `_block_is_buildable` nach `world_building_placement_helper.gd` (`80` Zeilen) ausgelagert. Alle bisherigen `WorldBuilder`-Signaturen und -Fassaden bleiben erhalten. `test_world_building_placement_helper.gd` (`3` Tests) prueft Stadtgrenze und bekannte Sperrflaechen, Strassenkreuzung/Grundrissfreiheit sowie einen bebaubaren Block; `validate-world.yml` fuehrt den fokussierten GUT-Lauf samt Fehlerdiagnose aus. | `gdparse`/`gdlint` fuer `287` Projekt-GDScripts (vendored Addons ausgenommen), Workflow-YAML/Diagnose-Python, `443` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich aller fuenf Methoden bestanden (nur WorldBuilder-Receiverqualifizierung). GitHub Actions Run `49092955204`: Godot-Import, Validator-Selbsttest, neue Bebauungs-Regressionen, WorldBuilder-Navigation/-Abfragen/-Parzellen/-Fluss, Transit-/Chunk-/Spieler-/Humanoid-/Fahrzeug-Regressionen und Weltgeometrie bestanden. PR `#18`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 37 (WorldBuilder-Parkdaten und -abfragen modularisiert)** | `world_builder.gd` von `686` auf `648` Zeilen reduziert; lazy gecachten `park_rects`-Loader sowie `is_park` und `is_park_at` nach `world_park_query_helper.gd` (`55` Zeilen) ausgelagert. Alle bisherigen drei `WorldBuilder`-Signaturen und -Fassaden bleiben erhalten; `data/parks.json`, deterministische Parzellengenerierung und `tools/build_chunks.py` bleiben unveraendert. `test_world_park_query_helper.gd` (`2` Tests) vergleicht alle Park-Bounding-Boxen mit den Quellumrissen und prueft Helper-/Facade-Daten, Tiergarten-Punkt-/Chunk-Abfragen und einen entfernten Negativfall; der Workflow fuehrt den fokussierten Lauf samt GUT-Diagnose aus. | `gdparse` fuer alle `289` Projekt-GDScripts und `gdlint` fuer die drei geaenderten GDScripts bestanden; Workflow-YAML/Diagnose-Python, `445` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich aller drei Methoden bestanden (nur Pfad-/Receiverqualifizierung). `python3 tools/build_chunks.py --verify --chunks 1 --range 4:4,4:4` lief erfolgreich mit aktivem LoD2-Bake. GitHub Actions Run `49126259919`: Godot-Import, Validator-Selbsttest, Parkabfrage-, WorldBuilder-, Transit-/Chunk-/Spieler-/Humanoid-/Fahrzeug-Regressionen und Weltvalidierung bestanden. PR `#18`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 38 (WorldBuilder-Reservierungen und Club-Fussabdruecke modularisiert)** | `world_builder.gd` von `648` auf `619` Zeilen reduziert; neun Reservierungs-/Club-Methoden und drei gemeinsame Listen nach `world_reservation_helper.gd` (`63` Zeilen) ausgelagert. Alle neun bisherigen `WorldBuilder`-Signaturen und -Fassaden bleiben erhalten; `_parcel_cache` bleibt im Builder und wird bei Reservieren/Loeschen weiter invalidiert. `test_world_reservation_helper.gd` (`3` Tests) prueft Standard-Margin, Punkt-/Rechteck-Ueberlappung, den hoechsten Club-Hoehencap, das Loeschen beider Listen und deterministische Parzellen nach Cache-Invalidierung. Der Workflow fuehrt Helper-GUT samt Diagnose sowie `test_nightlife_bake_sync.gd` fuer Python-/Laufzeit-Paritaet aus. | `gdparse` fuer alle `291` Projekt-GDScripts und `gdlint` fuer die drei geaenderten GDScripts bestanden; Workflow-YAML/Diagnose-Python, `447` eindeutige UID-Sidecars, `git diff --check` und Extraktionsvergleich aller neun Fassaden/Methoden bestanden. `python3 tools/build_chunks.py --verify --chunks 1 --range 4:4,4:4` lief erfolgreich. GitHub Actions Run `49133721698`: Reservierungs- und Nachtleben-Bake-Synchronisierungs-Regressionen, uebrige WorldBuilder-/System-Regressionen, Godot-Import und Weltvalidierung bestanden. PR `#18`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 39 (WorldBuilder-Chunk-Grenzpruefungen modularisiert)** | `world_builder.gd` von `619` auf `602` Zeilen reduziert; `is_valid_chunk` und `is_brandenburg_chunk` nach `world_chunk_eligibility_helper.gd` (`29` Zeilen) ausgelagert. Beide bisherigen `WorldBuilder`-Fassaden und Signaturen bleiben erhalten; Stadtgrenzen- und 7-km-Umlandlogik sind unveraendert. `test_world_chunk_eligibility_helper.gd` (`2` Tests) prueft Innenstadt-, bekannten Brandenburg- und entfernten Chunk sowie Helper-/Facade-Gleichheit; der Workflow fuehrt den GUT-Lauf inklusive Diagnose aus. `tools/build_chunks.py` und Parzellenberechnung bleiben unveraendert; die Nachtleben-Bake-Synchronisierung behaelt die Python-/Laufzeit-Paritaetspruefung. | `gdparse` fuer alle `293` Projekt-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML/Diagnose-Python, `449` eindeutige UID-Sidecars, `git diff --check` und genauer Extraktionsvergleich beider Methoden bestanden (nur Receiverqualifizierung). `python3 tools/build_chunks.py --verify --chunks 1 --range 4:4,4:4` erfolgreich. GitHub Actions Run `49137335393`: Chunk-Grenz-GUT, Nachtleben-Bake-Synchronisierung, uebrige Regressionen, Godot-Import und Weltvalidierung bestanden. PR `#19`. | **CI- UND FOKUS-RUNTIME-VERIFIZIERT** |
| **Batch 40 (WorldBuilder-Chunkkoordinaten und Road-Grid modularisiert)** | `world_builder.gd` von `602` auf `567` Zeilen reduziert; `chunk_to_world`, `world_to_chunk`, `street_lines` und `build_road_waypoints` nach `world_grid_geometry_helper.gd` (`40` Zeilen) ausgelagert. Vier bisherige `WorldBuilder`-Fassaden und Signaturen bleiben erhalten; Chunk-Mitte/Inverse, inklusive Rasterlinien und 250-m-Wegpunktgitter behalten ihre Formeln. `test_world_grid_geometry_helper.gd` prueft exakte Chunkzentren und Umkehrung, Ursprung/Rundungsgrenzen, Linienintervalle sowie Road-Grid-Endpunkte und -Abstand; fokussierter GUT-Lauf ist in `validate-world.yml` aufgenommen. | `gdparse` fuer `291` GDScripts in `scripts/` und `tests/`, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML/Shell/Diagnose-Python, `py_compile`, `git diff --check`, Extraktionsvergleich aller vier Methoden (nur Receiver-/Typ-/Formatierungsqualifizierung), `451` eindeutige UID-Sidecars und `tools/build_chunks.py --verify --chunks 1 --range 4:4,4:4` bestanden. Godot `4.7.2.stable.custom_build`: Import/GUT-Quick-Lauf bestanden; `GEPRUEFT=192 KAPUTT=0`, Python `10/10`, GUT `812` Tests (`784` bestanden, `28` pending/risky), `17.827` Assertions (zusaetzlich 6 ObjectDB-Leak-Warnungen am Suite-Ende, Exitcode `0`); Geometrievalidierung `0 ERROR / 0 WARN / 157 INFO`. Fokussierter GUT-Lauf: `2/2` Tests, `206` Assertions. GitHub Actions Run `50690299760`: Import, Validator-Selbsttest, Grid-/Road-Regression und Weltvalidierung bestanden. | **LOKAL UND HOSTED CI VERIFIZIERT** |
| **Batch 41 (WorldBuilder-Strassen- und Bodenabfragen modularisiert)** | `world_builder.gd` von `567` auf `541` Zeilen reduziert; Cache-Aufbau (`streets`, `major_streets`) sowie `street_distance_x/z`, `is_street_x/z`, `is_street`, `is_inner_street`, `is_sidewalk`, `is_plaza` und `ground_height` nach `world_surface_query_helper.gd` (`72` Zeilen) verschoben. Alle bisherigen WorldBuilder-Fassaden und Signaturen bleiben erhalten. `test_world_surface_query_helper.gd` (`3` Tests) prueft Cache-Identitaet, Haupt-/Nebenstrassen, Achsabstaende, Gehweg, Platzgrenze sowie Wasser-, Bruecken-, Fahrbahn- und Gehwegshoehen; `validate-world.yml` fuehrt GUT samt Fehlerdiagnose aus. Veraltete Koordinatenkommentare in `tools/render_lod2_overview.py`, `tools/render_shots.py` und `tests/test_chunk_collision.gd` korrigiert; die Kollision prueft nun den bei `build_chunks.py --verify` gebaeudeleeren Chunk `(2,0)` und liest `CHUNK_SIZE` direkt aus WorldBuilder. | `gdparse` fuer alle `293` GDScripts, `gdlint` fuer vier geaenderte GDScripts, Workflow-YAML/Shell/Diagnose-Python, Python-Compile, `git diff --check`, `458` eindeutige UID-Sidecars und Vergleich von neun extrahierten Methodenkoerpern bestanden. `build_chunks.py --verify`: `(4,4)` = 29 Gebaeude, `(0,0)` = 2, `(2,0)` = 0. Fokussiert: Grid `2/2`, `206` Assertions; Oberflaechenabfragen `3/3`, `48` Assertions. Voller Nicht-Quick-Lauf, je `mobile` und `gl_compatibility`: `815` Tests, `787` bestanden, `28` assetbedingte pending/risky, `17.875` Assertions; `run_tests.sh` Exitcode `0`; Geometrievalidierung `0 ERROR / 0 WARN / 157 INFO`. GUT meldet ausserdem eine Warnung und der Dummy-Renderer protokolliert `Parameter "material" is null` bei bestehenden Test-Autofree-Aufraeumungen; keine `SCRIPT ERROR`, Parse-/NaN- oder ObjectDB-Leak-Treffer. GitHub Actions Run `50690299760`: Oberflaechen- und Grid-Regressionen, weitere WorldBuilder-/Transit-/Spieler-/Humanoid-/Fahrzeugtests, Import und Weltvalidierung bestanden. | **LOKAL UND HOSTED CI VERIFIZIERT** |
| **Batch 42 (WorldBuilder-Parzellen-Ergebniscache modularisiert)** | `world_builder.gd` von `541` auf `538` Zeilen reduziert; den instanzgebundenen Cache fuer `get_parcels()` einschliesslich Treffer und Invalidierung nach `world_parcel_cache_helper.gd` (`20` Zeilen) ausgelagert. Die bisherigen `WorldBuilder`-Fassaden `get_parcels()` und `_parcels_invalidate()` bleiben erhalten; Reservierungs-/Loeschpfade invalidieren denselben Cache, Parzellenbau und Bake bleiben unveraendert. `test_world_parcel_cache_helper.gd` (`2` Tests) prueft Cache-Identitaet, getrennte Chunk-Schluessel, Neuaufbau nach Invalidierung sowie Cache-Hit und Reservierungsinvalidierung ueber die Fassade; `validate-world.yml` fuehrt den fokussierten Lauf samt Fehlerdiagnose aus. | `gdparse` fuer alle `295` Projekt-GDScripts (vendored Addons ausgenommen), `gdlint` fuer drei geaenderte GDScripts, Workflow-YAML/Embedded-Python/`bash -n`/`git diff --check` und `460` eindeutige UID-Sidecars bestanden. Fokussiert: Cache `2/2` (`11` Assertions), Parzellen `2/2` (`79`), Reservierungen `3/3` (`25`), Bebauung `3/3` (`28`), Nachtleben-Bake-Sync `6/6` (`9`). `build_chunks.py --verify`: Chunk `(4,4)` = `29` Gebaeude. Voller `tools/run_tests.sh`: Import, `GEPRUEFT=194 KAPUTT=0`, Python `10/10`, je Renderer `817` GUT-Tests (`789` bestanden, `28` assetbedingte pending/risky), `17.886` Assertions; Geometrievalidierung `0 ERROR / 0 WARN / 157 INFO`, Exitcode `0`. GitHub Actions Run `50694617657` (SHA `f6ce5170a0ba3c72062cb359af4c4a325c7a204e`): Cache- und Parzellen-GUT, weitere WorldBuilder-Regressionsjobs, Import und Weltvalidierung bestanden. | **LOKAL UND HOSTED CI VERIFIZIERT** |
| **Batch 43 (WorldBuilder-Layoutkonfiguration modularisiert)** | `world_builder.gd` von `538` auf `501` Zeilen reduziert; 19 unveraenderte Welt-, Strassen-, Parzellen-, Wasser- und Brueckenkonstanten nach `world_layout_config.gd` (`66` Zeilen) verschoben. `WorldBuilder` behaelt typisierte Konstanten-Aliase und alle bisherigen Accessor-/Helper-Fassaden; `PARKS_PATH`, Bake und Laufzeitverhalten bleiben unveraendert. `test_world_layout_config.gd` (`2` Tests, `25` Assertions) vergleicht alle Aliaswerte und schuetzt Chunkgroesse, Rasterausdehnung sowie `get_chunk_size()`/`get_grid_dim()`; `validate-world.yml` fuehrt GUT samt Fehlerdiagnose aus. | `gdparse` fuer `297` Projekt-GDScripts (vendored Addons ausgenommen), `gdlint` fuer drei geaenderte GDScripts, Workflow-YAML/16 Embedded-Python-Bloecke/`bash -n`/`git diff --check`, `462` eindeutige UID-Sidecars und exakter Vergleich aller 19 Konstanten mit dem Vor-Batch-Stand bestanden. `build_chunks.py --verify --chunks 1 --range 4:4,4:4`: Chunk `(4,4)` = `29` Gebaeude. Voller `tools/run_tests.sh`: Import, `GEPRUEFT=195 KAPUTT=0`, Python `10/10`, je Renderer `819` GUT-Tests (`791` bestanden, `28` assetbedingte pending/risky), `17.911` Assertions; Geometrievalidierung `0 ERROR / 0 WARN / 157 INFO`, Exitcode `0`. GitHub Actions Run `50698875037` (SHA `0fa0be2040fe9d74271a8be813639d6438cf9fed`): Konfigurations-/WorldBuilder-Regressionen, Import und Weltvalidierung bestanden. | **LOKAL UND HOSTED CI VERIFIZIERT** |
| **Batch 44 (TransitNetwork-Bahnsteiggruppierung modularisiert)** | `transit_network.gd` von `885` auf `813` Zeilen reduziert; Stationsgruppen, Achsen-/Laengenableitung und Mittelwert nach `transit_network_platform_builder.gd` (`86` Zeilen) ausgelagert. `_build_platforms` und `_average` bleiben als `TransitNetwork`-Fassaden erhalten; `_build_platform_geometry`, `platforms` und Tiefenabbildung bleiben unveraendert. Zwei Regressionstests pruefen Gruppenabstand, Datensaetze, Visual-Batches und Fassade; `validate-world.yml` fuehrt den neuen Lauf samt Diagnose aus. | `gdparse` fuer `299` GDScripts bestanden; `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML, `459` eindeutige UID-Sidecars und `git diff --check` bestanden. Projektweiter `gdlint` meldet `19` bereits vorhandene Findings in anderen Dateien. GitHub Actions Run `52116264797` (`37b8e5b`): Godot-Import, Validator-Selbsttest, Bahnsteig-/Transit-Regressionen und Weltgeometrie bestanden. | **LOKALER STATIKCHECK UND HOSTED CI BESTANDEN** |
| **Batch 45 (TransitNetwork-Gangrouten modularisiert)** | `transit_network.gd` von `813` auf `740` Zeilen reduziert; Zugangshindernispruefung (`_point_blocked`), kuerzeste Gangroute (`_shortest_gang_route`) und Streckenfreiheit (`_route_free`) in den vorhandenen `transit_network_shaft_builder.gd` verschoben. Alle drei `TransitNetwork`-Fassaden und Aufrufreihenfolgen bleiben erhalten; Anschlussgeometrie und oeffentliche Daten unveraendert. Eine vierte Regression in `test_transit_network_shaft_builder.gd` prueft eigenen/fremden Schacht, freie/gesperrte Strecke und direkte kuerzeste Route; der bestehende Workflow fuehrt die Suite bereits aus. | `gdparse` fuer alle `299` Projekt-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, `459` eindeutige UID-Sidecars, exakter Vergleich der drei extrahierten Methodenkoerper nach Receiver-/Konstantenqualifizierung und `git diff --check` bestanden. Godot/GUT-Runtime-Lauf lokal nicht verfuegbar. GitHub Actions Run `52118131708` (SHA `e54821f`): Godot-Import, Transit-Schaft-Builder-GUT mit neuer Routenregression, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 46 (TransitNetwork-Schaftbau modularisiert)** | `transit_network.gd` von `740` auf `631` Zeilen reduziert; Radius-/Typ-/Tiefenfilter, Plattformkandidatensuche, Erreichbarkeitswahl, Einmalbau und Streaming-Deduplizierung aus `_build_shafts` nach `TransitNetworkShaftBuilder.build_shafts` (`transit_network_shaft_builder.gd` von `392` auf `508` Zeilen) verschoben. Die bisherige `_build_shafts(stops, center, only_new)`-Fassade und `ensure_around` bleiben erhalten; Fallback, Zugangszahlen und Bauverhalten unveraendert. Ein fuenfter Regressionstest prueft Filter, Radius, unverbundenen Zugang und inkrementelles einmaliges Bauen; der bestehende Workflow fuehrt die Shaft-Builder-Suite aus. | `gdparse` fuer alle `299` Projekt-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, `459` eindeutige UID-Sidecars, exakter Vergleich des verschobenen Methodenkoerpers nach Receiver-/Konstantenqualifizierung und `git diff --check` bestanden. Godot/GUT-Runtime lokal nicht verfuegbar. GitHub Actions Run `52130814210` (SHA `3b77dd4`): Godot-Import, Transit-Schaft-Builder-GUT mit Filter-/Fallback-/Streaming-Regression, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 47 (TransitNetwork-Abfragen modularisiert)** | `transit_network.gd` von `631` auf `600` Zeilen reduziert; die vier read-only Abfragen `nearest_access`, `nearest_platform`, `stations_of_line` und `line_names` nach `transit_network_query_helper.gd` (`55` Zeilen) ausgelagert. Alle bisherigen oeffentlichen `TransitNetwork`-Signaturen bleiben als Fassaden erhalten; X/Z-Distanz, Achsensortierung, leere Rueckgaben und alphabetische deduplizierte Liniennamen bleiben unveraendert. Drei fokussierte Regressionen pruefen Helper-/Fassadengleichheit, naechste Datensaetze, Leerfaelle und Stationsreihenfolge; `validate-world.yml` fuehrt die neue GUT-Suite samt Fehlerdiagnose aus. | `gdparse` fuer alle `301` Projekt-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML, `461` eindeutige UID-Sidecars, exakter Vergleich aller vier verschobenen Methodenkoerper und `git diff --check` bestanden. Godot/GUT-Runtime lokal nicht verfuegbar. GitHub Actions Run `52134602236` (SHA `49d0ae1`): Godot-Import, Transitnetz-Abfrage-Helper-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 48 (TransitNetwork-Bahnsteiggeometrie modularisiert)** | `transit_network.gd` von `600` auf `560` Zeilen reduziert; Aufbau der pro Linie gebuendelten Tunnel-/Deck-Transforms und der Bahnsteig-Kollisionsbox nach `TransitNetworkPlatformBuilder.build_platform_geometry` verschoben (`transit_network_platform_builder.gd` von `86` auf `132` Zeilen). `_build_platform_geometry(record)` bleibt als `TransitNetwork`-Fassade erhalten; Zaehler, Body-Name, Boxmasse und Transform-Formeln bleiben gleich. Ein dritter Regressionstest vergleicht Helper und Fassade sowie Visual-Batches, Kollisionskoerper, Lage und Boxgroesse; die vorhandene Bahnsteig-Builder-GUT-Suite deckt ihn ab. | `gdparse` fuer alle `460` GDScripts, `gdlint` fuer die drei geaenderten GDScripts, `483` eindeutige UID-Sidecars, exakter Vergleich des verschobenen Methodenkoerpers nach Receiver-/Konstantenqualifizierung und `git diff --check` bestanden. GitHub Actions PR-Lauf `52138032114` (Commit `978b8d7`): Godot-Import, Bahnsteig-Builder-GUT einschliesslich neuer Kollisionstest, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 49 (TransitNetwork-Schilderbeschriftung modularisiert)** | `transit_network.gd` von `560` auf `535` Zeilen reduziert; die Formatierung von Bahnsteiglinie, Himmelsrichtung und optionalen Koordinaten nach `TransitNetworkSignBuilder.platform_label` verschoben (`transit_network_sign_builder.gd` von `101` auf `126` Zeilen). `_platform_label(target)` bleibt als Fassade fuer den Schachtbau erhalten; Leerziel, Default-Achse, Richtungsgrenzen, Integer-Koordinaten und Textformat bleiben gleich. Vier fokussierte Tests decken Fallbacks, vier Kardinalrichtungen, Koordinatenkuerzung und Helper-/Fassadenparitaet ab; der neue GUT-Lauf samt Fehlerdiagnose ist in `validate-world.yml` registriert. | `gdparse` fuer alle `461` GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML, `484` eindeutige UID-Sidecars, exakter Vergleich des extrahierten Formatter-Methodenkoerpers und `git diff --check` bestanden. GitHub Actions PR-Lauf `52170258917` (Commit `959c098`): Godot-Import, Transitnetz-Schilder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 50 (TransitNetwork-Spieler-/Kameraposition modularisiert)** | `transit_network.gd` von `535` auf `520` Zeilen reduziert; die Ermittlung der Spieler- bzw. aktiven Kameraposition nach `TransitNetworkSignBuilder.viewer_position(owner)` verschoben (`transit_network_sign_builder.gd` von `126` auf `146` Zeilen). `_viewer_position()` bleibt als Fassade erhalten; Spielergruppe vor Kamera, nicht-raeumliches Gruppenmitglied, fehlender SceneTree und `Vector3.INF`-Fallback bleiben unveraendert. Drei neue Regressionen erweitern die bestehende Schilder-GUT-Suite auf sieben Tests und decken Kamera-Fallback, Spielerprioritaet und fehlenden SceneTree samt Fassadenparitaet ab; der bestehende Workflow fuehrt die Suite aus. | `gdparse` fuer alle `461` GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML, `484` eindeutige UID-Sidecars, Vergleich des verschobenen Methodenkoerpers nach Owner-Qualifizierung und explizitem Outside-Tree-Guard sowie `git diff --check` bestanden. GitHub Actions PR-Lauf `52175571827` (Commit `52a1967`): Godot-Import, Transitnetz-Schilder-GUT mit allen sieben Tests, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 51 (TransitNetwork-Zustandsreset modularisiert)** | `transit_network.gd` von `520` auf `487` Zeilen reduziert; die gecachte Netzbau-Resetlogik nach `transit_network_state_helper.gd` (`42` Zeilen) verschoben. `_reset()` bleibt als `TransitNetwork`-Fassade erhalten; Root-Freigabe, Daten-/Visual-Arrays, Bodenaussparung und Zaehler bleiben erhalten, und der vorher nicht geleerte `_last_route`-Cache wird jetzt ebenfalls verworfen. Zwei fokussierte GUT-Regressionen pruefen Helper und Fassade, Szene-Root, globale Carve-Liste, alle Reset-Caches/Zaehler und `_last_route`; `validate-world.yml` fuehrt die Suite samt Fehlerdiagnose aus. | `gdparse` fuer alle `463` GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML, `464` eindeutige UID-Sidecars und `git diff --check` bestanden. GitHub Actions PR-Lauf `52178353425` (SHA `9f587c7`): Godot-Import, Zustands-Reset-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 52 (TransitNetwork-Datenladen modularisiert)** | `transit_network.gd` von `487` auf `479` Zeilen reduziert; Ressourcenerkennung, Dateiöffnung, JSON-Parsing und Dictionary-Fallback nach `transit_network_data_loader.gd` (`20` Zeilen) verschoben. `_load_data()` bleibt als Kompatibilitaetsfassade erhalten. Zwei fokussierte GUT-Regressionen pruefen die echte Transitdatei samt Fassade sowie fehlende Datei, syntaktisch fehlerhaftes JSON und gueltiges Nicht-Dictionary-JSON; `validate-world.yml` fuehrt die Suite samt Fehlerdiagnose aus. | `gdparse` fuer alle `465` GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML, `466` eindeutige UID-Sidecars und `git diff --check` bestanden. Erster Actions-Lauf `52180780178` deckte auf, dass `JSON.parse_string` bei fehlerhaftem JSON einen GUT-Enginefehler protokolliert; der Loader prueft jetzt den Fehlercode von `JSON.parse`. Finaler GitHub Actions PR-Lauf `52181456204` (SHA `fd7feeb`): Datenlade-GUT, Validator-Selbsttest, Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 53 (TransitNetwork-Gangroutenpruefung modularisiert)** | `transit_network_shaft_builder.gd` von `508` auf `438` Zeilen reduziert; Zugangshindernispruefung (`point_blocked`), kuerzeste Route (`shortest_gang_route`) und Streckenfreiheit (`route_free`) nach `transit_network_gang_route_helper.gd` (`95` Zeilen) verschoben. Die `TransitNetworkShaftBuilder`- und bisherigen `TransitNetwork`-Fassaden bleiben erhalten; Aufrufreihenfolge und Routenverhalten bleiben gleich. Die bestehende 5-Test-Schaft-Builder-Suite prueft jetzt zusaetzlich Helper-/Fassadenparitaet fuer eigene/fremde Schaechte, freie/gesperrte Segmente und die kuerzeste direkte Route; der bereits registrierte Workflow-Lauf deckt sie ab. | `gdparse` fuer alle `466` GDScripts, `gdlint` fuer die drei geaenderten GDScripts, `467` eindeutige UID-Sidecars, exakter Vergleich der drei verschobenen Methodenkoerper und `git diff --check` bestanden. GitHub Actions PR-Lauf `52269075603` (SHA `5f464fe`): Godot-Import, Transit-Schaft-Builder-GUT mit der Helperregression, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 54 (TransitNetwork-Schachtgeometrie modularisiert)** | `TransitNetworkShaftBuilder.build_shaft_geometry` aus `transit_network_shaft_builder.gd` (`438` → `253` Zeilen) nach `transit_network_shaft_geometry_builder.gd` (`198` Zeilen) verschoben; die bisherigen `TransitNetwork`- und `TransitNetworkShaftBuilder`-Fassaden/Signaturen bleiben erhalten. Rampen-, Podest-, Wand- und Stirnwandkollision, Bodenaussparung, Visual-Batches, Zaehlwerte und Ganganschluss bleiben paritaetisch. Die 6-Test-Schaft-Builder-GUT-Suite vergleicht Helper und Fassade fuer Fallback und verbundenen Schacht samt Kollisionsformen; `validate-world.yml` fuehrt sie bereits samt Fehlerdiagnose aus. | `gdparse` fuer `467` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Methodenvergleich nach Qualifizierung des Anschluss-Fassadenaufrufs, `468` eindeutige UID-Sidecars und `git diff --check` bestanden. Godot/GUT-Runtime lokal nicht verfuegbar. GitHub-Actions-PR-Lauf `52288550156` (Commit `78e1f68`): Import, Transit-Schaft-Builder-GUT mit Fallback- und verbundener Helper-/Fassaden-Paritaet, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 55 (TransitNetwork-Ganggeometrie modularisiert)** | `connect_shaft_to_platform` und `gang_leg` aus `transit_network_shaft_builder.gd` (`253` → `168` Zeilen) nach `transit_network_gang_builder.gd` (`106` Zeilen) verschoben. Die bisherigen `TransitNetworkShaftBuilder`- und `TransitNetwork`-Fassaden/Signaturen bleiben erhalten; der Helper baut Anschluss und Gangsegmente intern direkt. Die bestehende 7-Test-Schaft-Builder-Suite prueft jetzt direkte Helper-/Fassadenparitaet fuer erfolgreiche und unerreichbare Anschlussroute sowie Gangsegmente samt Zaehlwerten, MultiMesh-Transforms und Kollisionsformen; der bestehende Workflow deckt sie ab. | `gdparse` fuer `468` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Vergleich beider extrahierter Methoden nach Qualifizierung des Fassadenaufrufs, `469` eindeutige UID-Sidecars und `git diff --check` bestanden. Godot/GUT-Runtime lokal nicht verfuegbar. GitHub-Actions-Lauf `52308405685` deckte eine zu strikte Assertion auf dynamische `StaticBody3D`-Namen auf; der Paritaetscheck vergleicht jetzt nur Transformation und Kollisionsformen. Finaler PR-Lauf `52309498020` (Commit `38e07ec`): Import, Schaft-Builder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED RUNTIME-CI BESTANDEN** |
| **Batch 56 (TransitNetwork-Schaftzielauswahl modularisiert)** | `transit_network_shaft_builder.gd` von `168` auf `123` Zeilen reduziert; Plattformkandidaten nach Linienzuordnung und Zugangsdistanz sortieren, Erreichbarkeit prüfen und zielabhängige Tiefe wählen nach `transit_network_shaft_target_helper.gd` (`44` Zeilen) verschoben. `build_shafts` baut wie zuvor genau einen Körper; Standardtiefen-/Podest-Fallback und bestehende `TransitNetwork`-/`TransitNetworkShaftBuilder`-Fassaden bleiben erhalten. Die achte Regression der Schacht-Builder-Suite prüft Linienfilter, linienfreie Zugänge, das Überspringen des nächsten unerreichbaren Kandidaten, gewählte Rampentiefe/Route sowie Standardtiefen-Fallback bei ausschließlich unerreichbaren Plattformen; der bestehende Workflow deckt sie ab. | `gdparse` für alle `469` Repository-GDScripts, `gdlint` für alle drei geänderten GDScripts, `492` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfügbar. GitHub Actions PR-Lauf `52347112579` (Commit `797a27f`): Import, Transit-Schaft-Builder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 57 (TransitNetwork-Schaftzugangsfilter modularisiert)** | `transit_network_shaft_builder.gd` von `123` auf `107` Zeilen reduziert; Prüfung auf Dictionary, schachtfähige Art, oberirdisches `level` und `BUILD_RADIUS` sowie Koordinaten-Defaults nach `transit_network_shaft_stop_helper.gd` (`27` Zeilen) ausgelagert. Der Helper erhält Eingabereihenfolge und liefert dieselbe Kandidatenliste für Hindernis-Vorpass und Bau; `_build_shafts`-Fassade, `_all_shafts`-Vollständigkeit und Streaming-Deduplizierung bleiben unverändert. Die neunte Regression prüft ungültige Einträge, Typ-/Level-/Radiusfilter, fehlende Koordinaten, Reihenfolge und Vorpass-/Bau-Parität; der bestehende Workflow deckt sie ab. | `gdparse` für alle `470` Repository-GDScripts, `gdlint` für die drei geänderten GDScripts, `493` eindeutige UID-Sidecars und `git diff --check` bestanden; lokale Godot/GUT-Runtime nicht verfügbar. GitHub Actions PR-Lauf `52366757605` (Commit `1524612`): Import, Transit-Schaft-Builder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 58 (TransitNetwork-Plattformtiefe modularisiert)** | `TransitNetwork.depth_of(level)` aus der Netzkoordination in den bestehenden `transit_network_platform_builder.gd` verschoben (`transit_network.gd` `479` → `476` Zeilen; Plattform-Builder `132` → `141`). Die `TransitNetwork`-Methode bleibt als delegierende Fassade erhalten; Levelabbildung, 3-m-Offset, Nulltiefe oberirdischer Level und `TUNNEL_DEPTH`-Cap bleiben unverändert. Die Plattform-Builder-Suite wächst auf vier Tests und prüft Fassade/Helper-Parität für Level −10 bis +4 sowie konkrete und begrenzte Tiefenwerte; der bestehende Workflow führt sie aus. | `gdparse` für alle `470` Repository-GDScripts, `gdlint` für die drei geänderten GDScripts, `493` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfügbar. GitHub Actions PR-Lauf `52370821903` (Commit `2e6b867`): Import, Plattform-Builder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 59 (TransitNetwork-Build-Koordination modularisiert)** | Vollstaendigen Aufbauablauf (`reset`, Datenlade-Fehlerpfad, Root, Bahnsteige, Startradius-Schaechte, Schilder, MultiMeshes, Carve-Meldung und `network_built`) in `transit_network_build_coordinator.gd` (`35` Zeilen) verschoben; `TransitNetwork.build()` und `ensure_around()` bleiben als delegierende Fassaden. Reihenfolge, Rueckgabewerte und Signale bleiben erhalten. Ein kleines JSON-Fixture mit zwei Plattformpunkten, Zugang im Startradius und Streaming-Zugang ergaenzt die zwei GUT-Regressionen fuer Helper-/Fassaden-Paritaet, Build-/Carve-/Signalzustand und Streaming ohne Duplikate; `validate-world.yml` fuehrt die Suite samt Fehlerdiagnose aus. | `gdparse` fuer alle `472` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Workflow-YAML, `495` eindeutige UID-Sidecars und `git diff --check` bestanden; lokale Godot/GUT-Runtime nicht verfuegbar. GitHub-Actions-PR-Lauf `52376136508` (Commit `64c6a9b`): Import, Build-Koordinator-GUT-Suite, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 60 (TransitNetwork-Schilder-Lifecycle modularisiert)** | Schilder-Root/Label-Pool-Aufbau, Node-Prozesssteuerung und Pool-Aktualisierung aus `transit_network.gd` in `TransitNetworkSignBuilder` verschoben (`transit_network.gd` `456` → `445` Zeilen; Sign-Builder `148` → `175`). `_build_signs()`, `_process()` und `_update_signs()` bleiben als delegierende Fassaden erhalten; Visual-/Zugangsguards, Abschaltung bei leerem Pool, Spieler-/Kamera-Fallback, Schildtexte und -positionen bleiben unveraendert. Die Schilder-GUT-Suite waechst von sieben auf zehn Tests und prueft Helper-/Fassadenparitaet, Guards, leeren Pool und sichtbares Billboard-Update; der bestehende Workflow deckt die Suite ab. | `gdparse` fuer alle `472` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Vergleich der drei verschobenen Methoden nach Owner-/Konstanten-Qualifizierung, `495` eindeutige UID-Sidecars und `git diff --check` bestanden; lokale Godot/GUT-Runtime nicht verfuegbar. GitHub-Actions-PR-Lauf `52392552641` (Commit `a423802`): Import, Transitnetz-Schilder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 61 (TransitNetwork-MultiMesh-Batch-Handoff modularisiert)** | `_build_multimeshes()` bleibt als kompatible Fassade erhalten und delegiert jetzt an `TransitNetworkVisualBuilder.build_for_network(self)`. Der Builder uebernimmt die Zusammenstellung aller Schritt-, Rolltreppen-, Aufzug-, Wand-, Kappen-, Gang-, Deck- und Tunnel-Batches, addiert wie zuvor die gebauten Visuals/Tunnel/Bahnsteige zu `built_nodes` und setzt Tunnel-/Bahnsteig-Zaehler zurueck; `build()` leert weiterhin saemtliche uebergebenen Transform-Batches. Die Transitnetz-GUT-Suite waechst auf 18 Tests und vergleicht Fassaden-/Builder-MultiMesh-Namen und -Transforms, Zaehlerparitaet, Resetverhalten und geleerte Batches. `validate-world.yml` ergaenzt fuer diese Suite eine GUT-Fehlerdiagnose. | `gdparse` fuer alle `472` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, Methodenkoerper-Paritaet nach Owner-Qualifizierung, `495` eindeutige UID-Sidecars und `git diff --check` bestanden; lokale Godot/GUT-Runtime nicht verfuegbar. Der erste Actions-Lauf zeigte eine instabile Sortierannahme fuer `StringName`; der Test normalisiert Namen jetzt vor dem Vergleich. Finaler GitHub-Actions-PR-Lauf `52400475366` (Code-Commit `fc670ad`): Transitnetz-MultiMesh-GUT, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 62 (TransitNetwork-Schaftbau-Koordination modularisiert)** | Die zentrale Schleife von `TransitNetworkShaftBuilder.build_shafts()` aus dem Fassaden-Builder nach `transit_network_shaft_build_coordinator.gd` verschoben (`transit_network_shaft_builder.gd` `107` → `61` Zeilen; neuer Koordinator `59` Zeilen). Die bisherige `TransitNetworkShaftBuilder`-Methode und `TransitNetwork._build_shafts()` bleiben als delegierende Kompatibilitaetsfassaden erhalten. Filterung/Reihenfolge, Vollbau-Hindernisliste, Positions-Deduplizierung beim Streaming, Linien-/Tiefen-Zielwahl, Fallback-Podest, Geometrieaufruf, Gangdaten und Zaehler bleiben gleich. Die Schacht-Builder-GUT-Suite waechst von neun auf zehn Tests; der neue Helper-/Fassaden-Paritaetstest vergleicht Vollbau mit erreichbarem Bahnsteig, Filterung, Kollision/Visual-Batches und anschliessendes Streaming samt Positionsduplikat. Die bereits registrierte `Transit-Schaft-Builder-Regressionen`-Workflowstufe fuehrt die Suite samt Fehlerdiagnose aus. | `gdparse` fuer alle `473` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Methodenrumpfvergleich vor/nach Verschiebung, `496` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-PR-Lauf `52765029214` auf Code-Commit `7990e0b`: Schacht-Builder-GUT, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 63 (TransitNetwork-Bahnsteiglayout modularisiert)** | Die Ableitung der Bahnsteigdatensaetze (Linien-/Naehengruppierung, Mittelpunkt, Gleisachse, begrenzte Endpunkte/Laenge und Leveltiefe) aus `transit_network_platform_builder.gd` nach `transit_network_platform_layout_helper.gd` verschoben. `TransitNetworkPlatformBuilder.build_platforms()` und `average()` sowie die bestehenden `TransitNetwork`-Fassaden bleiben erhalten; Geometrie-/Kollisionserzeugung bleibt im Builder. Die Plattform-Builder-GUT-Suite waechst von vier auf fuenf Tests; der neue Helper-/Builder-Paritaetstest prueft Gruppierung, Filter, Zentrum, Level, Achse, Endpunkte und Laenge. Der vorhandene `validate-world.yml`-Lauf fuehrt die Suite bereits aus. | `gdparse` fuer alle `474` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, `475` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-PR-Lauf `52768735498` (Code-Commit `2a4a559`): Import, Plattform-Builder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 64 (TransitNetwork-Bahnsteiggeometrie modularisiert)** | Die Erzeugung von Tunnel-/Bahnsteigvisuals, MultiMesh-Transforms, Zaehlwerten und Kollisionskoerpern aus `transit_network_platform_builder.gd` nach `transit_network_platform_geometry_builder.gd` verschoben (`transit_network_platform_builder.gd` `73` → `34` Zeilen; neuer Geometry-Builder `49` Zeilen). `TransitNetworkPlatformBuilder.build_platform_geometry()` und `TransitNetwork._build_platform_geometry()` bleiben als Kompatibilitaetsfassaden erhalten; Geometrie, Transform-Batches, Namen, Kollisionsmasse und Zaehler bleiben unveraendert. Die fuenfteilige Plattform-Builder-Suite erweitert den Geometrie-Paritaetstest auf TransitNetwork-Fassade, Plattform-Builder-Fassade und direkten Geometry-Builder; geprueft werden Tunnel-/Deck-Transforms, Zaehler sowie Body- und Boxgeometrie. Der bestehende `validate-world.yml`-Lauf fuehrt die Suite aus. | `gdparse` fuer alle `475` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Methodenrumpfvergleich gegen den Vor-Batch-Stand, `476` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-PR-Lauf `52790247418` (Code-Commit `e45a154`): Plattform-Builder-GUT, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 65 (TransitNetwork-Materialpool modularisiert)** | Material-Cache, Linienfarben und die Rolltreppen-/Aufzug-Materialfabriken aus `transit_network_visual_builder.gd` nach `transit_network_material_factory.gd` verschoben (`transit_network_visual_builder.gd` `195` → `164` Zeilen; neue Fabrik `57` Zeilen). Die vier bisherigen `TransitNetworkVisualBuilder`-Materialmethoden bleiben als Fassaden erhalten; `TransitNetwork`-Materialfassaden und MultiMesh-Aufbau bleiben kompatibel. `test_transit_network.gd` waechst von 18 auf 19 Tests und prueft Shader-/Aufzugmaterial, alle Linienfarben samt Fallback, geteilten Cache und die Netzwerk-/Builder-/Factory-Fassaden. | `gdparse` fuer alle `476` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Vergleich aller vier verschobenen Methoden nach Cache-Namensqualifizierung, `477` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. Der erste Hosted-Lauf `52821578765` fand einen zu strikten Float-Gleichheitscheck fuer `roughness`; Assertion auf Toleranz umgestellt. Folge-Lauf `52822646231` (Code-Commit `501c829`): Transitnetz-MultiMesh-GUT (19 Tests), Import, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 66 (TransitNetwork-Schaftkollision modularisiert)** | Rampen-, Podest-, Gang-, Seitenwand- und Stirnwandkollision aus `transit_network_shaft_geometry_builder.gd` (`198` → `53` Zeilen) in den neuen `TransitNetworkShaftCollisionBuilder` (`160` Zeilen) verschoben. Geometry-Builder, `TransitNetwork`- und `TransitNetworkShaftBuilder`-Fassaden bleiben erhalten; Body-Namen, Shapes, Positionen, Gangroute und Zaehler bleiben unveraendert. Die bestehende 10-Test-Schaft-Builder-Suite prueft den direkten Collision-Helper fuer Podest-Fallback und Plattformanschluss gegen die Fassade, einschliesslich Kollisionssignatur, Route und Zaehlern; `validate-world.yml` fuehrt sie bereits aus. Die Material-Factory- und neue Collision-Builder-UID wurden auf das kanonische Godot-4.5-Alphabet korrigiert. | `gdparse` fuer alle `477` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Vergleich des extrahierten Kollisionskoerpers mit dem Vor-Batch-Stand, `478` eindeutige UID-Sidecars (beide beruehrten IDs kanonisch) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `52826336990` (Code-Commit `30dee29`): Schaft-Builder-GUT, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 67 (TransitNetwork-Schildtext modularisiert)** | Schildtext-Auswahl, Linien-Fallback, naechste Linienachse, Bahnsteigrichtung/Koordinaten und Zugangstyp-Bezeichnungen aus `transit_network_sign_builder.gd` in den neuen `TransitNetworkSignTextHelper` (`85` Zeilen) verschoben. `TransitNetworkSignBuilder` behaelt Fassaden fuer `platform_label`, `nearest_line` und `kind_label`; `TransitNetwork`-Fassaden sowie Schild-Root, Label-Pool, Spieler-/Kameraauswahl und Lifecycle bleiben erhalten. Die Schilder-GUT-Suite waechst von zehn auf elf Tests und prueft explizite Bahnsteig-/Linienprioritaet, naechste Achsenlinie, generischen U-Bahn-Fallback, deutsche Zugangslabels und Helper-/Builder-/Netzfassaden; der bestehende Workflow deckt sie ab. | `gdparse` fuer alle `478` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Vergleich der drei verschobenen Textmethoden, `479` eindeutige UID-Sidecars (neue Helper-UID kanonisch) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. Der erste Hosted-Lauf `52829322130` fand einen unvollstaendig bestueckten Test-Netzdatensatz fuer die neue `_nearest_line`-Fassadenpruefung; dieser setzt jetzt die Bahnsteige. Folge-Lauf `52830423100` (Commit `4540f35`): Schilder-Builder-GUT (11 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 68 (TransitNetwork-Schildpool modularisiert)** | Viewer-Auswahl (Spieler/Kamera) und die Distanzsortierung/Positionierung des begrenzten `Label3D`-Pools aus `transit_network_sign_builder.gd` in den neuen `TransitNetworkSignPoolHelper` (`51` Zeilen) verschoben. `TransitNetworkSignBuilder.viewer_position()` und `update_signs()` bleiben delegierende Fassaden; `TransitNetwork._viewer_position()`, Schilderaufbau, Gueltigkeits-/Reichweitengrenzen, Naechstenreihenfolge und Labelposition bleiben unveraendert. Die Schilder-GUT-Suite waechst von elf auf zwoelf Tests und prueft direkte Helper-/Builder-Paritaet, Viewer-Fallbacks, naechste Schilder, ausserhalb der Reichweite liegende Zugangsstellen und Pool-Erhalt bei ungueltigem Viewer; `validate-world.yml` fuehrt sie bereits aus. | `gdparse` fuer alle `479` Repository-GDScripts, `gdlint` fuer die drei geaenderten GDScripts, exakter Vergleich beider verschobener Methodenkoerper, `480` eindeutige UID-Sidecars (neue Helper-UID kanonisch) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53036182625` (Code-Commit `be89493`): Schilder-Builder-GUT (12 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 69 (TransitNetwork-Gangsegmentgeometrie modularisiert)** | `gang_leg` aus `transit_network_gang_builder.gd` in den neuen `transit_network_gang_segment_builder.gd` (`61` Zeilen) verschoben. `TransitNetworkGangBuilder.gang_leg()` bleibt als Fassade erhalten; Verbindungskoordination, Boden-/Wand-/Deckenkollisionen, Gang-Visual-Batches und Geometrie bleiben gleich. Die 10-Test-Schaft-Builder-Suite prueft direkte Helper-/Fassaden-Paritaet sowie das degenerierte Null-Laengen-Segment; der vorhandene `validate-world.yml`-Lauf fuehrt sie aus. | `gdparse` fuer alle `480` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, exakter Methodenrumpf-Verschiebungsvergleich, `481` eindeutige UID-Sidecars und `git diff --check` bestanden. GitHub-Actions-PR-Lauf `53038951154` (Commit `a772e24`): Import, Transit-Schaft-Builder-GUT, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 70 (TransitNetwork-Schaftwandkollision modularisiert)** | Die 92-zeilige Seiten-/Stirnwandkollision aus `transit_network_shaft_collision_builder.gd` (`160` → `73` Zeilen) in den neuen `TransitNetworkShaftWallCollisionBuilder` (`101` Zeilen) verschoben. `build_shaft_collision()` bleibt Fassade; Ganganschluss, Shape-Reihenfolge, Fallback, Wanddurchlass und geschlitzte Stirnwand bleiben unveraendert. Die Schaft-Builder-GUT-Suite waechst von zehn auf elf Tests und vergleicht den direkten Wand-Helper im Fallback sowie bei Gangoeffnung nach +Z mit den Shapes des vollstaendigen Builders; geprueft wird auch, dass nur die Gangseite geoeffnet wird. | `gdparse` fuer alle `481` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, exakter Vergleich des 92-zeiligen extrahierten Methodenrumpfs (nur `network._last_route` → `route`-Parameter), `482` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-PR-Lauf `53040436334` (Commit `3cb559f`): Transit-Schaft-Builder-GUT, Import, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 71 (TransitNetwork-MultiMesh-Instanzerzeugung modularisiert)** | Die generische MultiMesh-Knoten- und Instanzerzeugung aus `transit_network_visual_builder.gd` (`164` → `152` Zeilen) in den neuen `transit_network_multimesh_builder.gd` (`32` Zeilen) verschoben. `_add_multimesh()` und `_add_multimesh_mat()` bleiben als delegierende Visual-Builder-Fassaden erhalten; Materialcache, Batch-Namen, Mesh, Transformformat, Material-Override, leere Batches und deaktiviertes Shadow-Casting bleiben gleich. Die Transitnetz-MultiMesh-GUT-Suite waechst von 19 auf 20 Tests und prueft direkte Fabrik-/Fassaden-Paritaet fuer Farb-/Explizitmaterial, Transform-Readbacks und leere Batches; `validate-world.yml` fuehrt die Suite bereits aus. Der erste Hosted-Lauf zeigte, dass der Headless-Readback nicht direkt gegen Eingabe-Transforms verglichen werden darf; der Test vergleicht jetzt die Fassaden-/Helper-Readbacks, die extrahierten Produktionsmethoden bleiben unveraendert. | `gdparse` fuer alle `482` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, exakter Methodenrumpfvergleich nach Fassadennamen-Normalisierung, `483` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. Finaler GitHub-Actions-PR-Lauf `53063544654` (Commit `cac59d9`): Transitnetz-MultiMesh-GUT (20 Tests), Validator-Selbsttest, Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 72 (TransitNetwork-Linienvisualisierung modularisiert)** | Die pro Linie gebuendelte Tunnel- und Bahnsteigdeck-Erzeugung aus `TransitNetworkVisualBuilder.build()` in den neuen `TransitNetworkLineVisualBuilder` (`20` Zeilen) verschoben. Der uebergeordnete Visual-Builder behaelt Mesh-Laden, Zaehler und Batch-Reset; Linienfarben, neutrale Deckfarbe, Namen, Meshes, Transforms, Material-Override und deaktiviertes Shadow-Casting bleiben unveraendert. Die Transitnetz-MultiMesh-Suite waechst von 20 auf 21 Tests und vergleicht den direkten Linien-Helper mit dem vollstaendigen Visual-Builder fuer U2/U8, einschliesslich Zaehler- und Batch-Reset, Farben, Meshes, Instanzzahlen und Transform-Readback-Paritaet; der vorhandene `validate-world.yml`-Lauf fuehrt sie aus. | `gdparse` fuer alle `483` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, Vergleich beider extrahierter Linienloops nach Fassaden-Normalisierung, `484` eindeutige UID-Sidecars (neue Helper-UID kanonisch) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. Erster Hosted-Lauf `53120013427` fand im Test-Fixture fehlende typisierte Leer-Batches; nach deren Ergaenzung bestand GitHub-Actions-Lauf `53120681331` (Code-Commit `7274f99`): Transitnetz-MultiMesh-GUT (21 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 73 (TransitNetwork-Gangvisualisierung modularisiert)** | Laengenskalierung der Gang-Transforms und gebuendelte Gang-MultiMesh-Erzeugung aus `TransitNetworkVisualBuilder.build()` in den neuen `TransitNetworkGangVisualBuilder` (`32` Zeilen) verschoben. Die Visual-Fassade behaelt Reihenfolge, Zaehler und Batch-Reset; Ganglaenge, Meshdimensionen, Farbe, Materialcache und deaktiviertes Shadow-Casting bleiben unveraendert. Die Transitnetz-MultiMesh-Suite waechst von 21 auf 22 Tests und prueft die skalierten Transform-Basiswerte gegen explizite Erwartungen, direkten Helper-/Fassaden-Output fuer zwei Ganglaengen, Material/Mesh/Instanzanzahl sowie leere Batches. | `gdparse` fuer alle `484` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, exakter Vergleich des verschobenen Skalierungsloops, `485` eindeutige UID-Sidecars (neue Helper-UID kanonisch) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53129504012` (Code-Commit `b13e4cc`): Transitnetz-MultiMesh-GUT (22 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 74 (TransitNetwork-Schachtvisualisierung modularisiert)** | Schachtwaende und Zugangskappen aus `TransitNetworkVisualBuilder.build()` in den neuen `TransitNetworkShaftVisualBuilder` (`26` Zeilen) verschoben; `TUNNEL_DEPTH` und `MAX_SHAFT_RUN` bleiben ueber die bisherigen Visual-Builder-Konstanten erreichbar. Reihenfolge, Meshabmessungen, Farben, Materialcache, Material-Override, Shadow-Setting und Batch-Reset bleiben erhalten. Die Transitnetz-MultiMesh-Suite waechst von 22 auf 23 Tests und vergleicht direkten Helper und Fassadenaufbau fuer Wand- und Kappenbatches, Zaehler, Materialien, Meshes, Instanzzahlen, Konstanten-Aliase und leere Batches. | `gdparse` fuer alle `485` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, Vergleich beider extrahierter MultiMesh-Aufrufe nach Fassaden-Normalisierung, `486` eindeutige UID-Sidecars (neue Helper-UID kanonisch) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53131462950` (Code-Commit `c4ceb35`): Transitnetz-MultiMesh-GUT (23 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 75 (TransitNetwork-Zugangsvisualisierung modularisiert)** | Stufen-, Rolltreppen- und Aufzug-Beacon-Erzeugung aus `TransitNetworkVisualBuilder.build()` in den neuen `TransitNetworkAccessVisualBuilder` (`36` Zeilen) verschoben. `STAIR_RUN`, `SHAFT_WIDTH` und `SHAFT_STEP_SLOTS` bleiben ueber die bisherigen Visual-Builder-/TransitNetwork-Konstanten erreichbar. Build-Reihenfolge, Geometrie- und Mesh-Skalierung, Farben, Materialcache, Material-Override, Shadow-Setting und Batch-Reset bleiben erhalten. Die Transitnetz-MultiMesh-Suite waechst von 23 auf 24 Tests und vergleicht direkten Helper-/Fassaden-Output fuer Stufen, Rolltreppen und Aufzug-Beacons, einschliesslich Reihenfolge, Konstanten-Aliase, Materialien, Meshes, Instanzzahlen, Transform-Readbacks und leere Batches. | `gdparse` fuer alle `486` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, exakter Vergleich des extrahierten Blocks nach Helper-Delegationsqualifizierung (keine inhaltlichen Abweichungen), `487` eindeutige UID-Sidecars (neue Helper-UID im kanonischen Godot-Alphabet) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53137578851` (Commit `a3a16e4`): Transitnetz-MultiMesh-GUT (24 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 76 (TransitNetwork-Linienmesh-Laden modularisiert)** | Laden der Tunnelroehren- und Bahnsteigdeck-Meshes aus `TransitNetworkVisualBuilder.build()` in `TransitNetworkLineVisualBuilder` (`20` → `29` Zeilen) verschoben. `TUNNEL_RADIUS` bleibt ueber die bisherige Visual-Builder-/TransitNetwork-Konstantenfassade erreichbar. Meshpfade, Skalierung, Ladeparameter, Laden vor den Linienloops, Build-Reihenfolge, Linienfarben, neutrale Bahnsteigfarbe, Material-Override, Shadow-Setting und Batch-Reset bleiben unveraendert. Die Transitnetz-MultiMesh-Suite waechst von 24 auf 25 Tests; die Linienregression prueft direkten Helper-/Fassaden-Output fuer U2/U8 bei helper-eigenem Mesh-Laden, Radius-Alias, Farben, Meshes, Instanzzahlen und Transform-Readbacks; ein weiterer Test prueft leere Batches. | `gdparse` fuer alle `486` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, Vergleich von Mesh-Ladeblock und Linienloops mit der Vorversion (keine inhaltlichen Abweichungen), `487` eindeutige UID-Sidecars (bestehende Helper-UID erhalten) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53148513698` (Code-Commit `f1fd4e0`): Transitnetz-MultiMesh-GUT (25 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 77 (TransitNetwork-Visualbatch-Orchestrierung modularisiert)** | Typisierte Batch-Extraktion, Unterbuilder-Aufrufreihenfolge, Batch-Leerung und Sichtknoten-Zaehler aus `TransitNetworkVisualBuilder.build()` in den neuen `TransitNetworkVisualBatchCoordinator` (`48` Zeilen) verschoben; `TransitNetworkVisualBuilder.build()` bleibt als Kompatibilitaetsfassade (`108` → `77` Zeilen). Der `build_for_network()`-Handoff, Netzwerk-Zaehler und bestehende Konstanten-/Materialfassaden bleiben erhalten. Die Transitnetz-MultiMesh-Suite waechst von 25 auf 26 Tests; der direkte Coordinator-Test prueft exakte Knotennamenreihenfolge, Rueckgabezaehler, erhaltene Sammelzaehler und geleerte Array-/Dictionary-Batches. | `gdparse` fuer alle `487` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, whitespace-normalisierter Vergleich des extrahierten `build()`-Rumpfs mit der Vorversion (keine logischen Aenderungen), `488` eindeutige UID-Sidecars (neue Coordinator-UID im kanonischen Godot-Alphabet) und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53154886928` (Code-Commit `2c8af08`): Transitnetz-MultiMesh-GUT (26 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 78 (TransitNetwork-Visualbatch-Zuordnung modularisiert)** | Zuordnung der neun Transform-/Groessen-Batches und drei Sammelzaehler aus `TransitNetworkVisualBuilder.build_for_network()` in `TransitNetworkVisualBatchCoordinator.batches_for_network()` verschoben. Die bestehende `build_for_network()`-Fassade akkumuliert `built_nodes` weiter und setzt `_tunnels_visual` sowie `_platforms_visual` nach dem Build zurueck; die Batch-Arrays und -Dictionaries bleiben Live-Referenzen. Die Transitnetz-MultiMesh-Suite waechst von 26 auf 27 Tests; der neue Mapping-Test prueft alle 12 Schluessel und Werte, die bestehende Handoff-Regression weiterhin Zaehler, Aufruf und geleerte Puffer. | `gdparse` fuer alle `487` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, Vergleich des Network-Mappings und des Coordinator-Build-Rumpfs mit der Vorversion (keine inhaltlichen Aenderungen), `488` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53199400602` (Code-Commit `eca54d8`): Transitnetz-MultiMesh-GUT (27 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 79 (TransitNetwork-Netz-Handoff im Visualbatch-Koordinator modularisiert)** | Der Transitnetz-Handoff aus `TransitNetworkVisualBuilder.build_for_network()` liegt jetzt in `TransitNetworkVisualBatchCoordinator.build_for_network()`; die bestehende Visual-Builder-Methode bleibt delegierende Kompatibilitaetsfassade. `built_nodes` wird weiter addiert, `_tunnels_visual` und `_platforms_visual` werden nach dem Build auf null gesetzt, und alle Batch-Puffer werden geleert. Die vorhandene Handoff-Regression ruft nun sowohl Fassade als auch Coordinator direkt auf und prueft Ausgabe, Zaehler und geleerte Puffer; die Suite bleibt bei 27 Tests. | `gdparse` fuer alle `487` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, `488` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53204657141` (Code-Commit `0c5c024`): Transitnetz-MultiMesh-GUT (27 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 80 (TransitNetwork-Gangabmessungen modularisiert)** | Die drei Gangabmessungen `GANG_HEIGHT`, `GANG_WIDTH` und `GANG_FUNNEL` liegen nun als Quelle der Wahrheit in `TransitNetworkGangVisualBuilder`; `TransitNetworkVisualBuilder` und `TransitNetwork` behalten ihre Konstanten-Fassaden als Aliase, damit Gangroute, Kollision und bestehende Aufrufer dieselben Werte sehen. Die vorhandene Gangvisualisierungs-Regression prueft alle drei Ursprungswerte sowie beide Fassadenebenen; die Suite bleibt bei 27 Tests. | `gdparse` fuer alle `487` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, `488` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53206955339` (Code-Commit `83e8e6e`): Transitnetz-MultiMesh-GUT (27 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 81 (TransitNetwork-Schilder-Labelpool modularisiert)** | Erzeugung und Stilkonfiguration des begrenzten `Label3D`-Pools aus `TransitNetworkSignBuilder.build_signs()` in `TransitNetworkSignPoolHelper.build_label_pool()` verschoben; Schilder-Metadaten und Textwahl bleiben im Sign-Builder. Poollimit, Reichweite, Start-Sichtbarkeit, Billboard, Pixel-/Font-/Outlinegroesse und Farben bleiben gleich. Die Schilder-GUT-Suite waechst von 12 auf 13 Tests; der neue Regressionstest prueft Kapazitaetsgrenzen, Stilwerte und den leeren Pool. | `gdparse` fuer alle `487` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, exakter Vergleich des extrahierten Label-Pool-Rumpfs (nur der Eintragszaehler ist parametrisiert), `488` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. Der erste Hosted-Lauf `53209187230` zeigte Float-Rundung bei `Label3D.pixel_size`; die Assertion verwendet nun eine `1e-6`-Toleranz. GitHub-Actions-Rerun `53211625781` (Code-Fix-Commit `a2c6c43`): Transitnetz-Schilder-GUT (13 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 82 (TransitNetwork-Schaftwandkollision modularisiert)** | `TransitNetworkShaftWallCollisionBuilder.build_wall_collisions()` koordiniert jetzt getrennte `build_side_wall_collisions()`- und `build_end_wall_collision()`-Routinen. Oeffnung der Gangseite, geschlossene Stirnwand und Gangschlitz bleiben unveraendert; die bestehende Fassade behaelt Reihenfolge und Ausgabe. Die Regression setzt beide Teilbuilder separat zusammen und vergleicht Shapes/Transforms gegen den kombinierten Helper und den Schacht-Collision-Builder, sowohl ohne Gang als auch mit Gangdurchlass; die Suite bleibt bei 11 Tests. | `gdparse` fuer alle `487` Repository-GDScripts, `gdlint` fuer zwei geaenderte GDScripts, exakter Vergleich beider verschobener Methodenrumpfe, `488` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53213949733` (Code-Commit `9baa382`): Transit-Schaft-Builder-GUT (11 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 83 (TransitNetwork-Schaft-Zugangsgeometrie modularisiert)** | `TransitNetworkShaftCollisionBuilder.build_shaft_collision()` delegiert Rampenlauf und Podest jetzt an `TransitNetworkShaftApproachCollisionBuilder.build_approach_collisions()`; die Fassade behaelt Body-Name, Ganganschluss, Wandreihenfolge, Root-Einbau und Zaehler. Der neue Ansatz-Helper fuegt Rampe vor Podest ein. Eine Regression vergleicht beide Shapes mit den ersten zwei Shapes des Schachtkoerpers und prueft zusaetzlich Typ, Groesse, Transform sowie explizite Rampen-/Podestmaße und -positionen; die Schacht-Builder-Suite waechst von 11 auf 12 Tests. | `gdparse` fuer alle `488` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, bytegenauer Vergleich des verschobenen Rampen-/Podestblocks, `489` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53280910157` (Code-Commit `54d2f14`): Transit-Schaft-Builder-Regressionen, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 84 (TransitNetwork-Bahnsteig-Record-Erzeugung modularisiert)** | `TransitNetworkPlatformLayoutHelper.build_platform_records()` behaelt die Gruppierung der Gleispunkte nach Linie und Naehe; Achse, Tiefe und Bahnsteiglaenge werden an den neuen `TransitNetworkPlatformRecordBuilder.build_records()` delegiert. Reihenfolge, Filter fuer Gruppen ohne Tunnel-Tiefe, 4-m-Achsgrenze, 120-m-Standardachse, Overhang und Record-Felder bleiben unveraendert. Eine sechste Bahnsteig-Builder-Regression prueft den direkten Record-Builder, Reihenfolge, Tiefenfilter, Achsen-Fallback sowie Endpunkte. | `gdparse` fuer alle `489` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, bytegenauer Vergleich des verschobenen Record-Blocks, `490` eindeutige UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53283827304` (Code-Commit `5e999de`): Transitnetz-Bahnsteig-Builder-Regressionen, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 85 (TransitNetwork-Gangroutenplanung modularisiert)** | `TransitNetworkGangRouteHelper.shortest_gang_route()` delegiert die kuerzeste Gangroutenplanung jetzt an den neuen `TransitNetworkGangRoutePlanner.shortest_gang_route()`; Zugangshindernis- und Streckenfreiheit bleiben im Helper, die bisherige TransitNetwork-/ShaftBuilder-Delegationskette bleibt erhalten. Regressionen pruefen Direktverbindung, Planner-/Helper-/Netz-Fassaden-Paritaet und einen Ein-Knick-Umweg; die Schacht-Builder-Suite waechst von 12 auf 13 Tests. | `gdparse` fuer alle `490` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, bytegenauer Vergleich des verschobenen Methodenrumpfs, `491` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53287505195` (Code-Commit `e57b4a8`): Transit-Schaft-Builder-Regressionen (13 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 86 (TransitNetwork-Bahnsteig-Gruppierung modularisiert)** | `TransitNetworkPlatformLayoutHelper.build_platform_records()` delegiert die Gruppierung roher Gleispunkte an den neuen `TransitNetworkPlatformGroupBuilder.group_platform_stops()`; der Record-Builder behaelt Achse, Tiefe und Laenge. Linienabgleich, Eingabereihenfolge, laufender Mittelpunkt, tiefstes Level, Filter ungueltiger/Nicht-Bahnsteig-Eintraege und inklusive 20-m-Gruppengrenze bleiben erhalten. Eine direkte Group-Builder-Regression prueft diese Grenze sowie den separaten Tiefenfilter; die Bahnsteig-Builder-Suite waechst von 6 auf 7 Tests. | `gdparse` fuer alle `491` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, Vergleich des verschobenen Gruppenalgorithmus (inhaltlich unveraendert), `492` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53303824221` (Code-Commit `14f671b`): Transitnetz-Bahnsteig-Builder-Regressionen (7 Tests), Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 87 (Welt-Brueckendeck-Builder modularisiert)** | `WorldWaterwayHelper.bridge_decks()` delegiert die Erzeugung und Bereichsbeschneidung der Deckrechtecke an den neuen `WorldBridgeDeckBuilder`; die Spree-Innenbereichspruefung liegt dort ebenfalls als gemeinsame Methode. Hauptachsenfilter, 2-m-Abtastung, 400-m-Suchspanne, Deckbreite und Schnittfilter bleiben erhalten. Die bestehende Wasserweg-Regression vergleicht nun direkten Builder, Helper und WorldBuilder-Fassade sowie die Spreeklassifikation; die Suite bleibt bei 2 Tests. | `gdparse` fuer alle `492` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, Vergleich des verschobenen Rumpfs (nur Halbbreitenuebergabe und Besitzer der Flusspruefung angepasst), `493` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53316126977` (Code-Commit `a00bd15`): WorldBuilder-Fluss-und-Bruecken-Regressionen, Godot-Import, Validator-Selbsttest und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 88 (Gehwegziel-Helper modularisiert)** | `WorldNavigationHelper.sidewalk_point_near()` behaelt die bestehende Fassade und delegiert die Gehwegzielberechnung an `WorldSidewalkTargetHelper.sidewalk_point_near()`. Der Algorithmus bleibt unveraendert; die Navigation-Regression prueft die Fassaden-/Helper-Paritaet und identische Resultate mit zwei gleich gesetzten RNG-Seeds ueber 12 Samples. Die Suite waechst auf 4 Tests. | `gdparse` fuer alle `493` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, Vergleich des verschobenen Algorithmus (abgesehen von der delegierten Strassensuche unveraendert), `494` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53324322798` (Code-Commit `7eab599`): WorldBuilder-Navigations-Regressionen, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 89 (Strassenziel-Helper modularisiert)** | `WorldNavigationHelper.street_point_near()` behaelt die Kompatibilitaetsfassade und delegiert die Zielberechnung an `WorldStreetTargetHelper.street_point_near()`. Der extrahierte Algorithmus bleibt bis auf den gleichwertigen lokalen Aufruf der Strassensuche unveraendert; Regressionen vergleichen Fassaden- und Direktaufruf mit expliziter Richtung sowie ueber 12 Samples mit gleichen RNG-Seeds. Die Navigations-Suite waechst von 4 auf 5 Tests. | `gdparse` fuer alle `494` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, bytegenauer Vergleich des extrahierten Methodenrumpfs (nur Strassensuche an den Helper gebunden), `495` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53344588373` (Code-Commit `fc6c1df`): WorldBuilder-Navigations-Regressionen, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
| **Batch 90 (Strassenpunktprojektion modularisiert)** | `WorldNavigationHelper.nearest_street_point()` behaelt seine Kompatibilitaetsfassade und delegiert jetzt an `WorldStreetTargetHelper.nearest_street_point()`. Der Projektionsalgorithmus wurde bytegenau uebernommen. Eine neue Regression prueft direkte Helper-/Fassaden-Paritaet an drei Positionen mit Standard-, positivem und negativem Laengsversatz; der Test, der Null-Distanz verhindert, prueft ebenfalls beide Aufrufwege. Die Navigations-Suite waechst von 5 auf 6 Tests. | `gdparse` fuer alle `494` Repository-GDScripts, `gdlint` fuer drei geaenderte GDScripts, bytegenauer Vergleich des extrahierten Methodenrumpfs, `495` eindeutige GDScript-UID-Sidecars und `git diff --check` bestanden; Godot/GUT lokal nicht verfuegbar. GitHub-Actions-Lauf `53346547581` (Code-Commit `7cf28c0`): WorldBuilder-Navigations-Regressionen, Validator-Selbsttest, Godot-Import und Weltgeometrie bestanden. | **STATISCHECK UND HOSTED CI BESTANDEN** |
