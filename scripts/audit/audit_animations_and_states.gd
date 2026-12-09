class_name AuditAnimationsAndStates
extends RefCounted
## Modul 2 — Animationen, Rigging und Zustands-Transitions.
##
## Dieses Projekt benutzt bewusst **keinen** `AnimationTree`: bei 60 Figuren
## auf 8 GB waere ein eigener Baum je Figur zu teuer (`locomotion_state.gd`).
## Stattdessen: ein geteilter Katalog (`AnimationLibrarySet` aus
## `data/animations.json`) und eine Zustandslogik ohne Godot-Nodes.
##
## Der Audit prueft deshalb zweigleisig:
##  * STATISCH — der Katalog ist in sich stimmig: jede Transition nennt einen
##    existierenden Zustand, jeder Zustand hat eine Rolle, jede Rolle Clips,
##    jeder Clip eine erlaubte Quelle.
##  * SIMULATION — die echte `LocomotionState` wird mit festen Seeds
##    durchgespielt: erreicht sie jeden Zustand, gibt es Sackgassen, bleibt sie
##    nach `death` haengen, und kommen Reset-Pfade wieder auf `idle`?

const CATEGORY := "animations_and_states"

## Ein Zufalls-Seed, damit die Simulation reproduzierbar ist.
## GEMESSEN: mit diesem Seed laufen 20 000 Schritte in unter 0,3 s.
const SEED := 20261201
const SIM_STEPS := 4000

var scanner: AuditScanner
var report: AuditReport

var catalog: AnimationLibrarySet
var states: Dictionary = {}
var transitions: Dictionary = {}


func _init(p_scanner: AuditScanner, p_report: AuditReport) -> void:
	scanner = p_scanner
	report = p_report


func run() -> void:
	catalog = AnimationLibrarySet.new()
	if not catalog.load_from():
		report.error(CATEGORY, "catalog", "res://data/animations.json",
			"Animationskatalog laedt nicht: %s" % catalog.error,
			"ohne Katalog laeuft jede Figur in der prozeduralen Ersatzbewegung",
			"data/animations.json pruefen")
		return
	states = catalog.states
	transitions = catalog.transitions
	check_state_definitions()
	check_transition_targets()
	check_reachability()
	check_role_coverage()
	check_clip_sources()
	check_locomotion_constants()
	simulate_state_machine()
	simulate_reset_paths()


# ------------------------------------------------------ Zustandsdefinitionen
func check_state_definitions() -> void:
	var no_role: Array[String] = []
	for id: String in states:
		var entry: Dictionary = states[id]
		var role: String = String(entry.get("role", ""))
		if role == "":
			no_role.append(id)
		# Jede Rolle muss im Katalog vorkommen, sonst liefert
		# `clip_for_role` einen leeren Namen und die Figur steht.
		if not catalog.by_role.has(role) and role != "":
			report.warn(CATEGORY, "state", "res://data/animations.json",
				"Zustand \"%s\" hat Rolle \"%s\", die keine Clips hat" % [id, role],
				"clip_for_role(role) liefert dann \"\" und die Figur bewegt sich nicht",
				"Clip mit dieser Rolle ergaenzen oder Rolle korrigieren",
				{"state": id, "role": role})
	if not no_role.is_empty():
		report.error(CATEGORY, "state", "res://data/animations.json",
			"%d Zustaende ohne Rolle: %s" % [no_role.size(), ", ".join(no_role)],
			"jeder Zustand braucht eine Rolle, sonst ist er nicht animierbar",
			"role-Feld ergaenzen")
	report.info(CATEGORY, "state", "res://data/animations.json",
		"%d Zustaende definiert" % states.size(), {"states": states.size()})


# ------------------------------------------------------- Transition-Ziele
## Jede Transition muss auf einen existierenden Zustand zeigen. Ein Tippfehler
## hier macht den Zielzustand unerreichbar — die Figur bleibt im alten stehen.
func check_transition_targets() -> void:
	var bad: int = 0
	for from_state: String in transitions:
		if not states.has(from_state):
			report.error(CATEGORY, "transition", "res://data/animations.json",
				"Transition von unbekanntem Zustand \"%s\"" % from_state,
				"der Quellzustand steht nicht in `states`", "Tippfehler korrigieren",
				{"state": from_state})
			bad += 1
		var targets: Variant = transitions[from_state]
		if not targets is Array:
			report.error(CATEGORY, "transition", "res://data/animations.json",
				"Transition \"%s\" ist keine Liste" % from_state, "", "")
			continue
		for to_state: String in targets:
			if not states.has(to_state):
				report.error(CATEGORY, "transition", "res://data/animations.json",
					"Transition %s -> %s: Zielzustand existiert nicht"
					% [from_state, to_state],
					"der Zielzustand steht nicht in `states`; `can_transition` "
					+ "liefert true, aber es gibt keinen Clip dafuer",
					"Tippfehler korrigieren oder Zustand definieren",
					{"from": from_state, "to_state": to_state})
				bad += 1
	report.info(CATEGORY, "transition", "res://data/animations.json",
		"%d Uebergaenge, %d fehlerhaft" % [transitions.size(), bad],
		{"transitions": transitions.size(), "bad": bad})


# ------------------------------------------------------------- Erreichbarkeit
## Erreichbarkeit vom Startzustand `idle` aus (BFS).
##
## Nicht erreichbar heisst: der Zustand ist totes Gewicht im Katalog. Bei
## `death`/`get_up` ist das anders — die werden nicht durch Bewegung, sondern
## durch das Ragdoll-System gesetzt. Solche Zustaende werden als "extern
## erreichbar" gefuehrt und nicht beanstandet.
const EXTERNALLY_REACHED: Array[String] = ["death", "get_up", "hit", "land",
	"melee", "shoot", "drive", "work"]

func check_reachability() -> void:
	var seen: Dictionary = {"idle": true}
	var queue: Array[String] = ["idle"]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for nxt: String in transitions.get(cur, []):
			if not seen.has(nxt):
				seen[nxt] = true
				queue.append(nxt)
	var unreachable: Array[String] = []
	for id: String in states:
		if seen.has(id):
			continue
		if id in EXTERNALLY_REACHED:
			continue
		unreachable.append(id)
	if not unreachable.is_empty():
		report.warn(CATEGORY, "reachability", "res://data/animations.json",
			"%d Zustaende sind ueber keine Transition erreichbar: %s"
			% [unreachable.size(), ", ".join(unreachable)],
			"kein anderer Zustand fuehrt dorthin; der Zustand kann nur durch "
			+ "direktes Setzen im Code aktiv werden",
			"Transition ergaenzen oder als extern erreichbar eintragen",
			{"unreachable": ",".join(unreachable)})
	# Sackgassen: Zustaende ohne Ausgang. Ausnahme `death` — dort endet alles
	# bis zur Wiederbelebung.
	var dead_ends: Array[String] = []
	for id: String in states:
		var out: Variant = transitions.get(id, [])
		if not out is Array or (out as Array).is_empty():
			if id != "death":
				dead_ends.append(id)
	if not dead_ends.is_empty():
		report.error(CATEGORY, "reachability", "res://data/animations.json",
			"%d Zustaende ohne Ausgang: %s" % [dead_ends.size(), ", ".join(dead_ends)],
			"`can_transition` liefert fuer jeden Zielzustand false; die Figur "
			+ "bleibt fuer immer in diesem Zustand",
			"Transition aus dem Zustand heraus ergaenzen",
			{"dead_ends": ",".join(dead_ends)})
	report.info(CATEGORY, "reachability", "res://data/animations.json",
		"%d von %d Zustaenden vom Start aus erreichbar"
		% [seen.size(), states.size()], {"reached": seen.size(), "total": states.size()})


# ------------------------------------------------------------ Rollen-Abdeckung
## Jede Rolle, die ein Zustand nennt, braucht mindestens einen Clip. Und jede
## Rolle, die der Katalog anbietet, sollte von einem Zustand genutzt werden —
## sonst laedt das Spiel Clips, die nie laufen.
func check_role_coverage() -> void:
	var used_roles: Dictionary = {}
	for id: String in states:
		var role: String = String((states[id] as Dictionary).get("role", ""))
		if role != "":
			used_roles[role] = id
	var missing: Array[String] = []
	for role: String in used_roles:
		if not catalog.by_role.has(role):
			missing.append(role)
	if not missing.is_empty():
		report.error(CATEGORY, "role", "res://data/animations.json",
			"%d Rollen ohne Clip: %s" % [missing.size(), ", ".join(missing)],
			"ein Zustand mit dieser Rolle liefert keinen Clip-Namen",
			"Clip ergaenzen", {"roles": ",".join(missing)})
	var unused_roles: Array[String] = []
	for role: String in catalog.by_role:
		if not used_roles.has(role):
			unused_roles.append(role)
	if not unused_roles.is_empty():
		report.info(CATEGORY, "role", "res://data/animations.json",
			"%d Rollen im Katalog werden von keinem Zustand genutzt: %s"
			% [unused_roles.size(), ", ".join(unused_roles)],
			{"unused_roles": unused_roles.size()})
	report.info(CATEGORY, "role", "res://data/animations.json",
		"%d Rollen im Katalog, %d von Zustaenden genutzt"
		% [catalog.by_role.size(), used_roles.size()],
		{"roles": catalog.by_role.size(), "used": used_roles.size()})


# ------------------------------------------------------------- Clip-Quellen
## Jeder Clip nennt eine Quelle. Nicht freigegebene Quellen sind gesperrt
## (`source_allowed`) — ein Clip daraus wuerde stumm bleiben.
func check_clip_sources() -> void:
	var banned: Array[String] = []
	var unknown: Dictionary = {}
	for id: String in catalog.clips:
		var clip: Dictionary = catalog.clips[id]
		var src: String = String(clip.get("source", ""))
		if src == "":
			unknown[id] = "ohne Quelle"
			continue
		if not catalog.sources.has(src):
			unknown[id] = src
			continue
		if not catalog.source_allowed(src):
			banned.append("%s (%s)" % [id, src])
	if not unknown.is_empty():
		report.error(CATEGORY, "clip", "res://data/animations.json",
			"%d Clips nennen eine unbekannte Quelle" % unknown.size(),
			"die Quelle steht nicht in `sources`; `load_from` ueberspringt sie",
			"Quelle in `sources` deklarieren", {"clips": unknown.size()})
	if not banned.is_empty():
		report.error(CATEGORY, "clip", "res://data/animations.json",
			"%d Clips stammen aus gesperrter Quelle: %s"
			% [banned.size(), ", ".join(banned.slice(0, 6))],
			"`banned_sources` schliesst diese Quelle aus (Rechte nicht geklaert); "
			+ "der Clip laedt nie",
			"Clip entfernen oder Quelle freigeben",
			{"clips": banned.size()})
	report.info(CATEGORY, "clip", "res://data/animations.json",
		"%d Clips, %d Quellen, %d gesperrt"
		% [catalog.clips.size(), catalog.sources.size(), banned.size()],
		{"clips": catalog.clips.size(), "sources": catalog.sources.size()})


# ---------------------------------------------------- Bewegungs-Schwellen
## Die Schwellen in `LocomotionState` muessen aufsteigend sein, sonst ist ein
## Zustand unerreichbar: bei RUN_THRESHOLD >= SPRINT_THRESHOLD gibt es kein
## Tempo, bei dem "sprint" gilt.
func check_locomotion_constants() -> void:
	var run := LocomotionState.RUN_THRESHOLD
	var sprint := LocomotionState.SPRINT_THRESHOLD
	var crouch := LocomotionState.CROUCH_THRESHOLD
	if run >= sprint:
		report.error(CATEGORY, "locomotion", "res://scripts/actors/locomotion_state.gd",
			"RUN_THRESHOLD (%.2f) >= SPRINT_THRESHOLD (%.2f)" % [run, sprint],
			"kein Tempo erfuellt beide Bedingungen so, dass `sprint` gewinnt",
			"Schwellen aufsteigend setzen", {"run": run, "sprint": sprint})
	if crouch <= 0.0:
		report.error(CATEGORY, "locomotion", "res://scripts/actors/locomotion_state.gd",
			"CROUCH_THRESHOLD ist %.2f" % crouch,
			"bei 0 gilt jede Bewegung als Hocke", "Wert > 0 waehlen", {"crouch": crouch})
	# Und jeder Bewegungszustand muss erreichbar sein.
	var loco: Array = LocomotionState.LOCOMOTION_STATES
	for needed: String in ["idle", "walk", "run", "sprint", "crouch", "air"]:
		if not needed in loco:
			report.error(CATEGORY, "locomotion",
				"res://scripts/actors/locomotion_state.gd",
				"Bewegungszustand \"%s\" fehlt in LOCOMOTION_STATES" % needed,
				"die Zustandslogik kann ihn dann nie setzen", "")
	report.info(CATEGORY, "locomotion", "res://scripts/actors/locomotion_state.gd",
		"Schwellen: hocke %.2f, laufen %.2f, sprinten %.2f"
		% [crouch, run, sprint], {"crouch": crouch, "run": run, "sprint": sprint})


# ------------------------------------------------------- Zustands-Simulation
## Durchspielen der echten `LocomotionState` mit festem Seed.
##
## Gemessen wird:
##  * welche Zustaende im Lauf ueberhaupt vorkommen (Abdeckung)
##  * ob ein Zustand dauerhaft haengt (mehr als HANG_LIMIT Schritte gleich)
##  * ob `speed_ratio` bei Tempo 0 endlich bleibt (kein NaN/INF)
##  * ob `die()` wirklich in `death` fuehrt und `get_up()` wieder heraus
const HANG_LIMIT := 600

var _last_getup_frames: int = 0
const SPEEDS: Array[float] = [0.0, 0.5, 1.2, 2.0, 2.6, 3.5, 4.6, 6.0, 12.0]

func simulate_state_machine() -> void:
	var loco := LocomotionState.new(catalog)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var seen: Dictionary = {}
	var hang_state: String = loco.state
	var hang_steps: int = 0
	var max_hang: int = 0
	var max_hang_state: String = loco.state
	var bad_ratio: int = 0
	for step: int in SIM_STEPS:
		var speed: float = SPEEDS[rng.randi_range(0, SPEEDS.size() - 1)]
		var on_floor: bool = rng.randf() > 0.15
		var swimming: bool = rng.randf() < 0.05
		# `crouching` MUSS variieren, sonst sind `crouch` und `crouch_walk`
		# strukturell unerreichbar und der Audit meldet sie faelschlich als
		# tote Zustaende (gemessen 2026-12-01: genau das passierte).
		var crouching: bool = rng.randf() < 0.15
		loco.update(1.0 / 60.0, speed, on_floor, swimming, crouching)
		# Gelegentlich Aktionen ausloesen, wie es das Spiel tut.
		var roll: float = rng.randf()
		if roll < 0.02:
			loco.trigger("melee", 0.4)
		elif roll < 0.04:
			loco.trigger("shoot", 0.3)
		elif roll < 0.05:
			loco.trigger("hit", 0.5)
		seen[loco.state] = true
		if loco.state == hang_state:
			hang_steps += 1
			if hang_steps > max_hang:
				max_hang = hang_steps
				max_hang_state = loco.state
		else:
			hang_state = loco.state
			hang_steps = 0
		var ratio: float = loco.speed_ratio(speed)
		if is_nan(ratio) or is_inf(ratio):
			bad_ratio += 1
	if bad_ratio > 0:
		report.error(CATEGORY, "simulation", "res://scripts/actors/locomotion_state.gd",
			"speed_ratio liefert %d mal NaN/INF" % bad_ratio,
			"Division durch eine Schwelle, die 0 sein kann",
			"Schwelle auf > 0 pruefen", {"count": bad_ratio})
	# Abdeckung: alle Bewegungszustaende sollten in 4000 Schritten vorkommen.
	var missing: Array[String] = []
	for s: String in LocomotionState.LOCOMOTION_STATES:
		if not seen.has(s):
			missing.append(s)
	if not missing.is_empty():
		report.warn(CATEGORY, "simulation", "res://scripts/actors/locomotion_state.gd",
			"%d Bewegungszustaende kamen in %d Schritten nie vor: %s"
			% [missing.size(), SIM_STEPS, ", ".join(missing)],
			"entweder ist der Zustand unter diesen Eingaben unerreichbar, oder "
			+ "die Schwellen liegen zu weit auseinander",
			"Schwellen pruefen oder Eingaberauschen erweitern",
			{"missing": ",".join(missing)})
	if max_hang > HANG_LIMIT:
		report.error(CATEGORY, "simulation", "res://scripts/actors/locomotion_state.gd",
			"Zustand \"%s\" blieb %d Schritte unveraendert" % [max_hang_state, max_hang],
			"laenger als %d Schritte (%.1f s) im selben Zustand, obwohl sich "
			% [HANG_LIMIT, HANG_LIMIT / 60.0]
			+ "Tempo und Bodenkontakt aendern sich",
			"Austrittsbedingung aus diesem Zustand pruefen",
			{"state": max_hang_state, "steps": max_hang})
	report.info(CATEGORY, "simulation", "res://scripts/actors/locomotion_state.gd",
		"%d Schritte, %d Zustaende gesehen, laengster Verweil %d Schritte (%s)"
		% [SIM_STEPS, seen.size(), max_hang, max_hang_state],
		{"steps": SIM_STEPS, "seen": seen.size(), "max_hang": max_hang})


# ------------------------------------------------------------------ Resets
## Reset-Pfade: Tod -> Wiederbelebung, und Wenden aus jeder Lage.
##
## Was hier zusammenbricht, ist im Spiel ein Soft-Lock: die Figur steht nach
## dem Aufstehen still, oder sie kommt aus `death` nicht heraus.
func simulate_reset_paths() -> void:
	var loco := LocomotionState.new(catalog)
	loco.die()
	if loco.state != "death":
		report.error(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
			"die() fuehrt nicht in den Zustand \"death\" (sondern \"%s\")" % loco.state,
			"das Ragdoll-System setzt den Zustand direkt", "", {"state": loco.state})
	else:
		# Aus death darf NUR get_up herausfuehren.
		if not loco.get_up():
			report.error(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
				"get_up() gelingt nach die() nicht",
				"die Wiederbelebung ist damit unmoeglich", "")
		elif loco.state == "death":
			report.error(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
				"get_up() laesst den Zustand auf \"death\"",
				"der Aufsteh-Clip laeuft, aber der Zustand bleibt tot", "")
	# Nach dem Aufstehen muss Bewegung wieder funktionieren.
	#
	# `get_up()` setzt `action_time = 0.8` — das Aufstehen ist ein
	# Einmal-Zustand und laeuft per `update()` aus. Ein einzelner Frame
	# genuegt deshalb NICHT; gemessen (2026-12-01) meldete die erste Fassung
	# hier faelschlich "bleibt in get_up", weil sie nur einen Frame wartete.
	if loco.state != "death":
		var waited: int = 0
		while loco.state == "get_up" and waited < 600:
			loco.update(1.0 / 60.0, 3.0, true)
			waited += 1
		_last_getup_frames = waited
		if waited >= 600:
			report.error(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
				"Aufstehen laeuft nicht aus (600 Frames = 10 s)",
				"`action_time` wird fuer get_up nicht heruntergezaehlt",
				"update() prueft action_time auch fuer get_up",
				{"frames": waited})
		elif loco.state == "death":
			report.error(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
				"nach dem Aufstehen faellt der Zustand auf \"death\" zurueck",
				"die Wiederbelebung endet wieder im Tod", "", {})
	report.info(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
		"Aufstehen dauert %d Frames (%.2f s)" % [_last_getup_frames, _last_getup_frames / 60.0],
		{"frames": _last_getup_frames})
	# Einmal-Zustand muss von selbst auslaufen.
	var timed := LocomotionState.new(catalog)
	timed.trigger("melee", 0.3)
	var steps: int = 0
	while timed.state == "melee" and steps < 600:
		timed.update(1.0 / 60.0, 0.0, true)
		steps += 1
	if timed.state == "melee":
		report.error(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
			"Einmal-Zustand \"melee\" laeuft nicht aus",
			"`action_time` wird nicht heruntergezaehlt; die Figur bleibt fuer "
			+ "immer im Schlag",
			"update() prueft action_time", {"steps": steps})
	report.info(CATEGORY, "reset", "res://scripts/actors/locomotion_state.gd",
		"Tod/Aufstehen/Einmal-Zustand durchgespielt", {"melee_steps": steps})
