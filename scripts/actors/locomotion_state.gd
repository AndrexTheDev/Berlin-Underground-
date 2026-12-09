class_name LocomotionState
extends RefCounted
## Zustandsmaschine fuer Figurenbewegung: aus Geschwindigkeit, Bodenkontakt
## und Aktionen wird ein Animationszustand.
##
## Bewusst **ohne** `AnimationTree`: der Baum waere pro Figur eine eigene
## Ressource mit eigenem Speicher, und bei 60 Figuren auf 8 GB ist das genau
## der Punkt, an dem es eng wird. Stattdessen: ein geteilter Katalog
## (`AnimationLibrarySet`), eine Zustandslogik, und die Figur fragt nur
## "welchen Zustand habe ich jetzt?".
##
## Die Logik ist absichtlich frei von Godot-Nodes — dadurch im Test ohne Szene
## pruefbar (siehe `tests/test_animation_states.gd`).

## Zustaende, die AUSSCHLIESSLICH aus der Bewegung folgen (Tempo, Boden,
## Wasser, Hocke). Sie duerfen die Uebergangstabelle nicht fragen: die Tabelle
## beschreibt Aktionen ("aus `air` kommt man durch Landen raus"), aber welcher
## Bewegungszustand nach dem Landen gilt, entscheidet die Physik.
## Gemessen: ohne diese Ausnahme blieb nach einem Sprung `air` stehen und die
## Figur lief nie wieder — alle 18 NPCs hingen in `air` fest, obwohl sie auf
## dem Boden standen.
const LOCOMOTION_STATES := ["idle", "walk", "run", "sprint", "crouch",
	"crouch_walk", "air", "swim"]

## Ab dieser Geschwindigkeit gilt eine Figur als laufend statt gehend.
const RUN_THRESHOLD := 2.6
const SPRINT_THRESHOLD := 4.6
const CROUCH_THRESHOLD := 1.2

var catalog: AnimationLibrarySet = null
var state: String = "idle"
var previous_state: String = "idle"
var variant: String = ""
## Restzeit eines Einmal-Zustands (Schlag, Schuss, Treffer). Solange > 0,
## laeuft die Figur nicht in den naechsten Bewegungszustand.
var action_time: float = 0.0
var action_state: String = ""


func _init(katalog: AnimationLibrarySet = null) -> void:
	catalog = katalog


## Einmal-Zustand ausloesen (melee / shoot / hit / land / get_up). Dauer in
## Sekunden; danach faellt die Figur in den Bewegungszustand zurueck.
func trigger(state_id: String, duration: float = 0.5) -> bool:
	if catalog != null and not catalog.states.has(state_id):
		return false
	if catalog != null and not catalog.can_transition(state, state_id):
		return false
	previous_state = state
	state = state_id
	action_state = state_id
	action_time = maxf(duration, 0.05)
	return true


## Tod ist endgueltig: aus `death` geht es nur ueber `get_up` (Wiederbelebung
## durch das Ragdoll-System, nicht durch Bewegung).
func die() -> void:
	previous_state = state
	state = "death"
	action_state = ""
	action_time = 0.0


## Aufstehen. Aus `death` (Wiederbelebung) und aus `hit` (Benommenheit laesst
## nach) — beides steht in der Uebergangstabelle von `data/animations.json`.
func get_up() -> bool:
	if state != "death" and state != "hit":
		return false
	previous_state = state
	state = "get_up"
	action_state = "get_up"
	action_time = 0.8
	return true


## Pro Frame: Zustand aus der Bewegung ableiten. `speed` in m/s.
## Rueckgabe ist der neue Zustand (gleich wie `state`, damit Aufrufer nicht
## zweimal nachsehen muessen).
func update(delta: float, speed: float, on_floor: bool = true,
		swimming: bool = false, crouching: bool = false) -> String:
	if action_time > 0.0:
		action_time = maxf(action_time - delta, 0.0)
		if action_time == 0.0:
			# Zurueck in die Bewegung — es sei denn, es war der Tod.
			state = "death" if action_state == "death" else _locomotion_state(
				speed, on_floor, swimming, crouching)
			action_state = ""
		return state
	if state == "death":
		return state

	var wanted: String = _locomotion_state(speed, on_floor, swimming, crouching)
	if wanted != state:
		# Zwei Faelle:
		#  * beide Zustaende kommen aus der Bewegung -> immer erlaubt, die
		#    Physik ist die Autoritaet.
		#  * ein Aktionszustand ist beteiligt -> der Katalog entscheidet, damit
		#    kein Schlag aus dem Nichts kommt.
		var beide_bewegung: bool = state in LOCOMOTION_STATES and wanted in LOCOMOTION_STATES
		if beide_bewegung or catalog == null or catalog.can_transition(state, wanted):
			previous_state = state
			state = wanted
	return state


func _locomotion_state(speed: float, on_floor: bool, swimming: bool,
		crouching: bool) -> String:
	# Reihenfolge ist die Prioritaet: Wasser schlaegt alles, dann Luft, dann
	# Hocke, dann Tempo.
	var result: String = "idle"
	if swimming:
		result = "swim" if speed > 0.15 else "idle"
	elif not on_floor:
		result = "air"
	elif crouching:
		result = "crouch_walk" if speed > 0.12 else "crouch"
	elif speed >= SPRINT_THRESHOLD:
		result = "sprint"
	elif speed >= RUN_THRESHOLD:
		result = "run"
	elif speed > 0.12:
		result = "walk"
	return result


## Rolle fuer den aktuellen Zustand, inklusive der Gangart-Variante.
func current_role() -> String:
	if catalog == null:
		return "idle"
	if not action_state.is_empty():
		var s: Dictionary = catalog.states.get(action_state, {})
		return String(s.get("role", "idle"))
	if state == "idle" and not variant.is_empty():
		var v: Dictionary = catalog.variant_of(variant)
		if not v.is_empty():
			return String(v.get("idle", "idle"))
	var st: Dictionary = catalog.states.get(state, {})
	return String(st.get("role", "idle"))


## 0 = steht, 1 = laeuft mit voller Geschwindigkeit. Wird fuer den Blend
## zwischen Walk und Jog gebraucht (ersetzt einen BlendSpace2D).
func speed_ratio(speed: float) -> float:
	if catalog == null:
		return 0.0
	var run: float = catalog.speed_for("run")
	if run <= 0.0:
		return 0.0
	return clampf(speed / run, 0.0, 1.6)


## Clip-ID, die die Darstellung jetzt abspielen soll. Leer, wenn der Katalog
## die Rolle nicht kennt (dann bleibt die Ruhepose).
func current_clip() -> String:
	if catalog == null:
		return ""
	return catalog.clip_for_role(current_role(), variant)
