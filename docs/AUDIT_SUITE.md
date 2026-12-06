# Audit-Suite — Befunde

Automatisierte, deterministische Prüfung der nicht-geometrischen und
systemübergreifenden Fehler. Läuft headless, ohne GPU, ohne Fenster.

```bash
# alle sechs Module
godot --headless --path . --script res://tests/run_all_audits.gd

# ein Modul, mit Messwerten
godot --headless --path . --script res://tests/run_all_audits.gd -- --only=gameplay_rules --verbose

# CI: WARN zählt als Fehlschlag
godot --headless --path . --script res://tests/run_all_audits.gd -- --strict
```

**Alle Schalter hinter `--`.** Was davor steht, geht an die Engine und kommt in
`OS.get_cmdline_user_args()` nicht an; der Audit läuft dann still ohne den
gewünschten Schalter.

Exit-Code 1 bei mindestens einem `ERROR`, sonst 0.

## Aufbau

| Datei | Aufgabe |
| --- | --- |
| `tests/run_all_audits.gd` | Einstiegspunkt, Laufzeiten, Gesamtbericht, Exit-Code |
| `scripts/audit/audit_report.gd` | Befund-Container: `ERROR`/`WARN`/`INFO`, Sortierung, Ausgabe |
| `scripts/audit/audit_scanner.gd` | Dateizugriff, `mask_code()`, Funktionsgrenzen |
| `scripts/audit/audit_scene_integrity.gd` | Szenen, NodePaths, Signale, Autoloads, Input, Layer |
| `scripts/audit/audit_materials_and_shaders.gd` | Shader, Materialien, Fremd-Pakete, Texturen |
| `scripts/audit/audit_animations_and_states.gd` | Animationen, Zustandsautomaten, Reset-Invarianten |
| `scripts/audit/audit_navigation_and_ai.gd` | Straßennetz, Erreichbarkeit, Sackgassen, KI |
| `scripts/audit/audit_gameplay_rules.gd` | Grenzwerte, Division, Save/Load, Seed-Determinismus |
| `scripts/audit/audit_code_and_perf.gd` | Hot-Loops, Monolithen, Signale, Laufzeitmessung |

Die Prüflogik liegt vollständig unter `scripts/audit/` und `tests/`; kein
Produktionsskript enthält Audit-Code. Jedes Modul lässt sich einzeln starten
und über den Runner aufrufen.

## Ergebnis (2026-12-01)

| Modul | ERROR | WARN | INFO | Laufzeit |
| --- | --- | --- | --- | --- |
| scene_integrity | 0 | 1 | 4 | 2,3 s |
| materials_and_shaders | 0 | 1 | 9 | 0,7 s |
| animations_and_states | 0 | 0 | 10 | 7 ms |
| navigation_and_ai | 0 | 0 | 5 | 1,7 s |
| gameplay_rules | **1** | 1 | 7 | 0,3 s |
| code_and_perf | 0 | 3 | 9 | 1,7 s |
| **gesamt** | **1** | **6** | **44** | **6,7 s** |

Die vollständige Testsuite bleibt davon unberührt: **530/530 Tests, 17 591
Asserts, 0 pending**.

## Echte Befunde

### 1. `try_spend()` akzeptiert negative Beträge — ERROR

`scripts/game/game_state.gd`

```gdscript
func try_spend(amount: int) -> bool:
    if amount > money:      # prüft nur die Obergrenze
        return false
    money -= amount
    return true
```

`try_spend(-500)` bei 100 € ergibt **600 €**. Aus einem Kauf wird eine
Geldquelle. Der einzige heutige Aufrufer (`gang_system.gd:86`) übergibt eine
positive Konstante, der Fehler ist also **latent, nicht ausnutzbar** — aber er
sitzt an einer öffentlichen API.

**Fix:** `if amount <= 0: return false`

### 2. `add_money()` klemmt nicht auf 0 — WARN

`scripts/game/game_state.gd`

`add_money(-500)` bei 50 € ergibt −450 €. Das HUD zeigt dann ein negatives
Konto. Ein Kontostand unter 0 ist ein Zustand, den die Spielmechanik nirgends
vorsieht.

**Fix:** `money = maxi(0, money + amount)` oder negativen Betrag ablehnen.

### 3. `ground_height()` kostet 190 µs pro Aufruf — WARN

`scripts/world/world_builder.gd:1153`

Gemessen über 200 Stichproben nach dem Kaltstart: **189,8 µs pro Aufruf**. Die
Abfrage läuft linear über alle **766 Straßen** statt in einem Raster. Der
Kaltstart (Gitteraufbau) kostet zusätzlich einmalig 9 ms — das ist in Ordnung.

Entscheidend ist, *wo* die Abfrage steht:

* `humanoid_actor.get_up()` — einmalig beim Aufstehen, unkritisch.
* `vehicle_controller.gd:435` — pro Physik-Frame im Verdacht; hier wären
  190 µs bei 60 Hz bereits 1,1 % eines Frames pro Fahrzeug.

Ein Raster (wie es `light_zones` schon macht) würde die Abfrage auf
Mikrosekunden drücken.

### 4. Vier tote Input-Actions — WARN

`alt_fire`, `reload`, `handbrake`, `toggle_debug` sind in der Input-Map
definiert, werden aber von keinem Skript gelesen. Entweder fehlt die
Implementierung oder die Aktion ist überflüssig.

### 5. Drei Skripte mit Albedo, aber ohne Normal-Map — WARN

Materialien erhalten eine Farbtextur, aber keine Normal-Map. Sie reagieren
damit kaum auf Licht und wirken neben den vollständig bestückten Nachbarn
auffällig flach.

### 6. `fire_reached` wird nie emittiert — WARN

`scripts/combat/fire_system.gd` deklariert ein Signal, das nirgends
`emit`tet wird. Ein `await` darauf hängt für immer.

### 7. 13 Skripte über 500 Zeilen — WARN

`transit_network.gd` (1294), `world_builder.gd` (1166), `humanoid_actor.gd`
(1148), `main.gd` (1119), `anim_retarget.gd` (864), `hud.gd` (820),
`player_controller.gd` (783), `nightlife_builder.gd` (647),
`prop_batcher.gd` (549), `street_furniture.gd` (517), `park_builder.gd` (511),
`chunk_generator.gd` (510), `skateboard_system.gd` (502).

Das ist keine akute Fehlfunktion, sondern eine Wartungsschuld: in 1300 Zeilen
trifft eine Änderung leicht das Falsche.

## Was bewusst NICHT gemeldet wird

Ein Audit ist nur brauchbar, wenn seine Warnungen stimmen. Diese Dinge sehen
nach einem Befund aus, sind aber keiner — und wären als Falschmeldung
schädlicher als gar keine Prüfung:

* **`.gdshader`-Pfade in Doku-Strings** — jeder Pfad im Kommentar wurde als
  kaputter `preload()` gelesen. Behoben durch `_looks_like_path()`.
* **Fehlende Normal-Map bei 20 von 21 Texturen** — `PbrTextures` lädt Texturen
  als `<set>_<map>.jpg` aus einem Set-Namen; Dateinamen stehen nie im Code.
  Die Prüfung suchte den Dateinamen und meldete alles als ungenutzt.
* **Fehlende Lizenzdatei in `textures/`** — `ASSETS_LICENSE_MANIFEST.md`
  nennt die Quelle zentral in Zeile 72/73.
* **Divisionen durch `step`, `r`, `minimap_world_radius`** — `step` ist
  `WorldBuilder.CHUNK_SIZE`, `r` wird mit `if d >= r: continue`
  ausgeschlossen, `minimap_world_radius` ist `@export`. Die Heuristik sieht
  nur Text und stuft sie als `INFO` ein, nicht als `WARN`.
* **`RENDER_TOTAL_DRAW_CALLS`** — der Dummy-Renderer meldet konstant 0. Eine
  Zahl, die hier immer 0 ist, taugt nicht als Befund.
* **`AnimationTree` fehlt** — trifft nicht zu, das Projekt nutzt
  `LocomotionState` und `AnimationLibrarySet`. Ein Audit, der den Zustands-
  automaten im `AnimationTree` sucht, hätte 0 Zustände gefunden und nichts
  gemessen.

## Eigene Fehler, die die Suite gefunden hat

Dokumentiert, weil sie zeigen, wo die Grenzen solcher Prüfungen liegen:

* **`get_up()` schien zu hängen** — der Audit testete einen Frame, die Aktion
  dauert 0,8 s. Der Fehler lag im Test, nicht im Spiel.
* **`crouch`/`crouch_walk` schienen tote Zustände** — die Simulation übergab
  `crouching` konstant `false`. Ein Zustandsautomat braucht Rauschen in *allen*
  Eingabedimensionen, sonst meldet der Audit Zustände als unerreichbar, die
  nur nie angesteuert wurden.
* **Ein Modul mit Parse-Fehler ließ den Runner hängen** — `script.new()`
  lieferte ein Objekt, auf dem der Aufruf ins Leere lief. Jetzt prüft der
  Runner `can_instantiate()` und meldet einen Fehler. Ein Audit, das hängt,
  ist schlimmer als eines, das einen Fehler meldet.
* **`script.call("methode")` statt `instanz.call("methode")`** — `load()`
  liefert das `GDScript`, nicht eine Instanz. Der Aufruf gab `null` zurück und
  die Messung landete als `0.0 ms` im Bericht: ein perfektes Ergebnis, das
  nichts gemessen hatte.
