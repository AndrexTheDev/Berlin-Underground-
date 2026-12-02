# ROADMAP — Berlin Underground

Geplante Features und offene technische Hebel. Reihenfolge = vorgesehene
Reihenfolge, nicht Zusage. Jeder Punkt nennt das **Abnahmekriterium**: woran
messbar ist, dass er fertig ist. Alles andere ist Wunschdenken.

Stand: 2026-12-02. Erledigtes steht im `CHANGELOG_AUTONOMOUS.md`.

---

## 1. Spieler-Features (Postal-2-Mechaniken)

Vorbild ist bewusst Postal 2: die Mechaniken sind **situativ komisch, nicht
effizient**. Sie sollen die Welt lebendig machen, nicht das Balancing
verschieben. Alle vier sind optional — das Spiel bleibt ohne sie spielbar.

### 1.1 Optionale Ego-Perspektive

**Was:** Umschalter zwischen dritter Person (aktuell) und Ego-Ansicht. Taste
`V`, jederzeit, ohne Waffe neu zu ziehen. Die Kamera sitzt dann im Kopf des
Spielers statt davor.

**Warum optional:** Die dritte Person ist derzeit Pflicht, weil das
Kamera-Rig (SpringArm, Trageposition, Zielkreuz) auf „Kamera vor dem Körper"
gebaut ist. Ein harter Umschalt-Fehler hat in dieser Sitzung schon zweimal
Schießen und Greifen lahmgelegt — deshalb muss der Umschalter die vorhandene
Logik **wiederverwenden**, nicht eine zweite Variante einführen.

**Abnahme:**
* `V` schaltet um; Kamera-Abstand zum Kopf wechselt zwischen ~3,4 m und ~0,1 m.
* Schuss trifft in beiden Ansichten dieselbe Wand (bestehender Test
  `test_shot_matches_forward_axis` läuft für beide Modi).
* Greifen funktioniert in beiden Ansichten (Zielkreuz = Strahl).
* Der eigene Körper ist in Ego-Ansicht unsichtbar, aber die Kapsel bleibt
  kollidierbar (kein Durch-die-Wand-Schießen).
* HUD-Zielkreuz wechselt die Form (Fadenkreuz statt Punkt).

**Technischer Hinweis:** `spring_arm.spring_length` ist aktuell **negativ**
(−3,4), damit die Kamera vor dem Spieler sitzt. Ego = `0.0` plus
`camera.near = 0.05`. Der Umschalter darf `_forward()` nicht verändern —
alle vier Aufrufstellen (`_fire`, `_melee_hit`, Trageposition, Wurf) hängen
daran.

### 1.2 Pinkeln (Bedürfnis-System)

**Was:** Der Spieler kann jederzeit urinieren. Ein Strahl als Partikel-/Mesh-
Spur, der auf dem Boden eine Pfütze hinterlässt. Wer in der Öffentlichkeit
pinkelt, sammelt Fahndung (die Bullen finden das nicht witzig) — genau wie in
Postal 2.

**Warum es hierher gehört:** Es ist die billigste Mechanik mit der größten
Wirkung auf „die Stadt reagiert". Sie nutzt das vorhandene Decal- und
Partikelsystem (`GorePool`), braucht also keine neuen Assets.

**Abnahme:**
* Taste (`Q` oder Kontextmenü) startet einen ~2,5 s langen Strahl.
* Der Strahl trifft den Boden per Raycast und hinterlässt dort eine Pfütze
  (eigener Decal-Typ, keine Blutfarbe).
* In der Öffentlichkeit: +1 Fahndungsstern (gedrosselt, max. 1 pro Minute).
  Im Gebüsch/Park/in der eigenen Wohnung: kein Stern.
* Pfützen laufen über den bestehenden Ring-Buffer (50 Decals), kein
  Node-Wachstum.
* Umstehende NPCs reagieren (Kommentar-Emission an `AudioDirector`), ohne dass
  ein neues Dialogsystem entsteht.

**Offene Frage:** Eigene Pfützen-Textur oder Shader-Variante des vorhandenen
`blood_splat.gdshader` mit gelblichem `tint` und anderem `dryness`?

### 1.3 Brennbare Benzin-/Alkoholspur

**Was:** Der Spieler kann eine brennbare Flüssigkeit vergießen (Benzinkanister
aus der Welt aufheben, oder eine Flasche Hochprozentiges) und die Spur
anzünden. Das Feuer läuft die Spur entlang, breitet sich auf brennbare Props
aus und kann NPCs in Brand setzen.

**Warum es hierher gehört:** Es verbindet drei vorhandene Systeme (Props,
Decals, Gore-Pool) zu einer Kettenreaktion — und ist der übliche Grund, warum
Leute in Postal 2 überhaupt Benzin mitnehmen.

**Abnahme:**
* Kanister/Spur legen: Taste halten, Flüssigkeit läuft als Spur auf den Boden
  (Ringpuffer, max. ~40 Segmente), Segment-Länge ~0,5 m.
* Anzünden (Feuerzeug, Taste `F`): Flammen laufen die Spur entlang mit
  ~6 m/s, jedes Segment brennt ~8 s.
* Gegenstände im Feuer bekommen Schaden über die vorhandene
  `apply_hit`-Schnittstelle (kein neues Schadenssystem).
* Brennbare Props (`barrel`, `crate`, `material_hint` in
  {wood, plastic}) fangen Feuer und explodieren ggf. über das vorhandene
  `PhysicsProp3D._explode()`.
* Feuer erzeugt Fahndung, wenn die Polizei es sieht.
* Harte Obergrenze: max. 1 aktive Feuerspur, max. 40 Segmente, damit die
  iGPU nicht in Flammen aufgeht (wörtlich).

**Technischer Hinweis:** Feuer als `GPUParticles3D` ist im
`gl_compatibility`-Renderer nicht verfügbar — die Tests laufen mit beiden
Renderern. Also `CPUParticles3D` oder ein MultiMesh aus Flame-Quads, wie es
der `GorePool` schon macht.

### 1.4 Skateboard (inkl. Anhängen an Fahrzeuge)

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

### 2.2 Brücken-Kreuzungen begehbar machen

Die Straßenkreuzungen über den Fluss haben keine geräumte Fahrbahn; Fußgänger
meiden sie seit dem letzten Fix, der Spieler fällt dort noch 12 m tief.
**Abnahme:** Test `test_pedestrian_target_never_lands_on_a_bridge` kann
entfallen, weil die Kreuzung befahrbar ist; Spieler stürzt an keiner Stelle
der Karte tiefer als 1 m.

### 2.3 Bebauungsdichte nach der Ursprungs-Korrektur

Mit dem korrigierten Chunk-Ursprung sind zwei Blockmitten bebaubar geworden
(753 statt 763 Gebäude). Prüfen, ob die Lücke gewollt ist (Park/Platz) oder
ein Artefakt. **Abnahme:** Sichtprüfung per bpy-Rendering von 4 Chunks.

### 2.4 LoD2-Daten wirklich einspielen

Der Parser ist fertig und getestet (34 900 Gebäude/s), aber es liegen keine
echten LoD2-Daten im Repo (Netzabruf blockiert). Sobald ein Datensatz
vorliegt: `tools/lod2_convert.py` → `tools/build_chunks.py --lod2 …` und
Sichtvergleich. **Abnahme:** Gebäudezahl weicht < 5 % von der amtlichen
Statistik ab, Kollision deckt alle Grundrisse.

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
2. **1.1 Ego-Ansicht** — klein, aber berührt Kamera-Rig (Vorsicht).
3. **1.2 Pinkeln** — nutzt vorhandenes Decal-System, hohe Wirkung/ Aufwand.
4. **1.3 Brennbare Spur** — Kettenreaktion, braucht Partikel-Umbau.
5. **1.4 Skateboard** — neue Physik, zuletzt.
6. **2.2 / 2.3 / 2.4** — Aufräumen und Daten, wenn Kapazität da ist.

Jeder Punkt wird erst begonnen, wenn der vorherige **gemessen** abgenommen ist.
Ein Feature, das nur im Code steht, zählt nicht.
