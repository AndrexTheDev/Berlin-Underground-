class_name AnimationLibrarySet
extends RefCounted
## Animationskatalog fuer alle Figuren — aus `data/animations.json`.
##
## Warum eine Klasse und keine `.tres`-AnimationLibrary: die Originalclips
## liegen NICHT im Repo (THIN-REPO). Hier steht nur, WELCHER Clip wohin gehoert.
## Fehlt `assets/animations/`, laeuft alles ueber `AnimProcedural` — dieselben
## Zustaende, nur ohne Skelettanimation.
##
## Der Trick gegen RAM-Verschwendung (8 GB / Onboard-GPU): **ein** Katalog,
## **eine** Zustandsmaschine, **ein** Satz Clip-Namen. 100 Passanten-Skins
## unterscheiden sich nur in den Clip-IDs ihrer Gangart (`npc_variants`), nicht
## in eigenen Animationsdateien.

const DATA_PATH := "res://data/animations.json"

var loaded: bool = false
var error: String = ""

## id -> {id, source, clip, loop, role}
var clips: Dictionary = {}
## role -> [clip_id, ...] in Dateireihenfolge (erster Treffer = Standard)
var by_role: Dictionary = {}
## id -> {id, role, loops}
var states: Dictionary = {}
var transitions: Dictionary = {}
## Zielknochen (dieses Projekts) -> [Quellknochen in Klammerreihenfolge]
var bone_map: Dictionary = {}
var sources: Dictionary = {}
var banned: Dictionary = {}
var variants: Array[Dictionary] = []
var locomotion: Dictionary = {}
var budget: Dictionary = {}
var ik: Dictionary = {}


func load_from(path: String = DATA_PATH) -> bool:
	loaded = false
	error = ""
	clips.clear()
	by_role.clear()
	states.clear()
	transitions.clear()
	bone_map.clear()
	sources.clear()
	banned.clear()
	variants.clear()
	if not FileAccess.file_exists(path):
		error = "Datei fehlt: %s" % path
		return false
	# `JSON.new()` statt `JSON.parse_string()`: bei kaputter Datei gibt es eine
	# Zeilennummer statt einer Engine-Fehlermeldung (die GUT als Fehler zaehlt).
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		error = "JSON kaputt in Zeile %d: %s" % [
			parser.get_error_line(), parser.get_error_message()]
		return false
	if not (parser.data is Dictionary):
		error = "Wurzel ist kein Objekt"
		return false
	var root: Dictionary = parser.data

	for s: Dictionary in root.get("sources", []):
		sources[String(s.get("id", ""))] = s
	for b: Dictionary in root.get("banned_sources", []):
		banned[String(b.get("id", ""))] = String(b.get("reason", ""))
	for c: Dictionary in root.get("clips", []):
		var id: String = String(c.get("id", ""))
		if id.is_empty():
			continue
		clips[id] = c
		var role: String = String(c.get("role", ""))
		if not by_role.has(role):
			by_role[role] = []
		(by_role[role] as Array).append(id)
	var st: Variant = root.get("states", {})
	if st is Dictionary:
		for s: Dictionary in (st as Dictionary).get("states", []):
			states[String(s.get("id", ""))] = s
		var tr: Variant = (st as Dictionary).get("transitions", {})
		if tr is Dictionary:
			for key: Variant in (tr as Dictionary).keys():
				var targets: Array[String] = []
				for t: Variant in (tr as Dictionary)[key]:
					targets.append(String(t))
				transitions[String(key)] = targets
	var bm: Variant = root.get("bone_map", {})
	if bm is Dictionary:
		for key: Variant in (bm as Dictionary).keys():
			var list: Array[String] = []
			for name: Variant in (bm as Dictionary)[key]:
				list.append(String(name))
			bone_map[String(key)] = list
	var nv: Variant = root.get("npc_variants", {})
	if nv is Dictionary:
		for v: Dictionary in (nv as Dictionary).get("variants", []):
			variants.append(v)
	locomotion = root.get("locomotion", {})
	budget = root.get("budget", {})
	ik = root.get("ik", {})

	if clips.is_empty():
		error = "keine Clips in der Datei"
		return false
	loaded = true
	return true


func clip(clip_id: String) -> Dictionary:
	var c: Variant = clips.get(clip_id, {})
	return c if c is Dictionary else {}


## Erster Clip einer Rolle — die Zustandsmaschine arbeitet mit Rollen, nicht
## mit Clip-Namen. So kann ein Skin eine andere Gangart waehlen, ohne dass die
## Zustandslogik etwas davon merkt.
func clip_for_role(role: String, variant: String = "") -> String:
	if not variant.is_empty():
		var v: Dictionary = variant_of(variant)
		if not v.is_empty():
			var key: String = String(v.get("walk" if role == "walk" else "idle", ""))
			if not key.is_empty() and clips.has(key):
				return key
	var list: Variant = by_role.get(role, [])
	if list is Array and not (list as Array).is_empty():
		return String((list as Array)[0])
	return ""


func variant_of(variant_id: String) -> Dictionary:
	for v: Dictionary in variants:
		if String(v.get("id", "")) == variant_id:
			return v
	return {}


## Gewichtete Zufallswahl der Gangart — Passanten sollen nicht alle gleich
## laufen, aber auch nicht alle gleich oft selten sein.
func pick_variant(rng: RandomNumberGenerator) -> Dictionary:
	var total: int = 0
	for v: Dictionary in variants:
		total += int(v.get("weight", 1))
	if total <= 0 or variants.is_empty():
		return {}
	var roll: int = rng.randi_range(1, total)
	for v: Dictionary in variants:
		roll -= int(v.get("weight", 1))
		if roll <= 0:
			return v
	return variants[variants.size() - 1]


func can_transition(from_state: String, to_state: String) -> bool:
	var list: Variant = transitions.get(from_state, [])
	return list is Array and (list as Array).has(to_state)


func is_loop(state_id: String) -> bool:
	var s: Dictionary = states.get(state_id, {})
	return bool(s.get("loops", true))


## Quelle eines Clips ist erlaubt? Schuetzt davor, dass spaeter jemand einen
## Mixamo-/LAFAN1-Clip in die JSON traegt: das Repo-public-Argument verbietet
## die Weitergabe der Rohdaten.
func source_allowed(source_id: String) -> bool:
	if banned.has(source_id):
		return false
	return sources.has(source_id)


## Geschwindigkeit, bei der eine Rolle laufen soll (m/s).
func speed_for(role: String) -> float:
	match role:
		"walk":
			return float(locomotion.get("walk_speed", 1.4))
		"run":
			return float(locomotion.get("run_speed", 2.2))
		"sprint":
			return float(locomotion.get("sprint_speed", 5.6))
		"crouch_walk":
			return float(locomotion.get("crouch_speed", 0.9))
		_:
			return 0.0
