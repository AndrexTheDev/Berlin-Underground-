class_name MissionSystem
extends Node
## JSON-basiertes Missionssystem fuer Berlin-Mitte.
##
## Missionsdatei: res://data/missions.json
## Schema:
## {
##   "missions": [
##     {
##       "id": "alex_first_look",
##       "title": "Willkommen am Alex",
##       "briefing": "Ein Typ am Brunnen will seine Uhr zurück.",
##       "start_pos": [12, 1, 26],
##       "target_pos": [64, 1, -38],
##       "target_radius": 6.0,
##       "reward_eur": 480,
##       "objective": "reach",       // reach | dismember_count | steal_vehicle
##       "objective_value": 1,
##       "requires": []
##     }
##   ]
## }
##
## Der Fortschritt ist bewusst datengetrieben gehalten: neue Missionen sind
## reine JSON-Eintraege, kein GDScript.

signal mission_started(mission: Dictionary)
signal mission_completed(mission: Dictionary)
signal objective_updated(mission_id: String, progress: int, target: int)
signal all_missions_completed

const MISSIONS_PATH: String = "res://data/missions.json"

var missions: Array[Dictionary] = []
var active_mission: Dictionary = {}
var completed: Dictionary = {}
var progress: int = 0
var counter_events: Dictionary = {}   ## z. B. {"dismember": 3, "steal_vehicle": 1}

var player: Node3D = null
## Zug-System fuer `ride_transit`-Missionen (null = keine U-Bahn in der Naehe).
var transit_ride: Node3D = null
## Gang-System fuer `recruit_gang`-Missionen.
var gang: Node = null
## Fortschritt, den `tick()` aus fremden Systemen abliest (z. B. rekrutierte
## Mitglieder). Getrennt von `counter_events`, weil diese Werte NICHT
## aufaddiert werden — sie sind ein Zustand, kein Ereignis.
var observed: Dictionary = {}


func setup(p: Node3D) -> void:
	player = p
	load_missions()
	# `SaveSystem` schreibt `GameState.missions` (id -> "completed"/"active")
	# und liest es beim Laden zurueck — aber `MissionSystem.completed` ist ein
	# eigener Zustand und wurde nie daraus gefuellt. Gemessen: nach F9 waren
	# alle vier Auftraege wieder offen, der Fortschritt der laufenden Mission
	# weg, und `start_mission()` waere fuer bereits bezahlte Auftraege wieder
	# moeglich gewesen (doppelte Belohnung).
	restore_from_game_state()


## Uebernimmt den gespeicherten Missionsstand. Wird von `setup()` und nach
## einem Ladevorgang aufgerufen. Laufende Missionen werden bewusst NICHT
## wieder aufgenommen: der Zwischenstand (Zaehler, Position) ist nicht im
## Spielstand — ein halb wiederhergestellter Auftrag waere schlimmer als ein
## abgebrochener. Sie gelten als "abandoned" und sind erneut waehlbar.
func restore_from_game_state() -> void:
	completed.clear()
	active_mission = {}
	progress = 0
	counter_events.clear()
	for id: Variant in GameState.missions.keys():
		if String(GameState.missions[id]) == "completed":
			completed[String(id)] = true


func load_missions() -> void:
	missions.clear()
	if not FileAccess.file_exists(MISSIONS_PATH):
		return
	var f := FileAccess.open(MISSIONS_PATH, FileAccess.READ)
	if f == null:
		return
	var raw: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		for m: Variant in (parsed as Dictionary).get("missions", []):
			if m is Dictionary:
				missions.append(m)


func available_missions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: Dictionary in missions:
		var id: String = String(m.get("id", ""))
		if completed.has(id):
			continue
		var reqs: Array = m.get("requires", [])
		var ok: bool = true
		for r: Variant in reqs:
			if not completed.has(String(r)):
				ok = false
				break
		if ok:
			out.append(m)
	return out


func start_mission(mission_id: String) -> bool:
	for m: Dictionary in missions:
		if String(m.get("id", "")) != mission_id:
			continue
		# Vorbedingungen pruefen. Vorher startete JEDE Mission, auch ohne
		# erfuelltes `requires` — gemessen: "kotti_prophet" liess sich ohne
		# "alex_first_look" starten (return true). Das Missionsrad war damit
		# wirkungslos, das HUD zeigte nur die erste Mission.
		# Eine bereits bezahlte Mission ist nicht wiederholbar. `available_
		# missions()` filtert sie zwar aus dem Menue, der direkte Aufruf kam
		# aber durch — und `_complete()` schreibt die Belohnung jedes Mal gut.
		# Gemessen: nach dem Laden war `start_mission("alex_first_look")` erneut
		# true, 320 EUR pro Klick.
		if completed.has(mission_id):
			return false
		if not _requirements_met(m):
			return false
		if not active_mission.is_empty():
			# Nur eine Mission gleichzeitig: die alte sauber abbrechen.
			GameState.set_mission_state(String(active_mission.get("id", "")), "abandoned")
		active_mission = m
		progress = 0
		counter_events.clear()
		GameState.set_mission_state(mission_id, "active")
		mission_started.emit(m)
		objective_updated.emit(mission_id, 0, int(m.get("objective_value", 1)))
		return true
	return false


## Sind alle `requires` einer Mission erfuellt?
func _requirements_met(mission: Dictionary) -> bool:
	for r: Variant in mission.get("requires", []):
		if not completed.has(String(r)):
			return false
	return true


## Wird pro Frame aufgerufen; prueft das Objective des aktiven Auftrags.
func tick(_delta: float) -> void:
	if active_mission.is_empty() or player == null or not is_instance_valid(player):
		return
	var objective: String = String(active_mission.get("objective", "reach"))
	var target: int = int(active_mission.get("objective_value", 1))
	match objective:
		"reach":
			var tp: Array = active_mission.get("target_pos", [0, 0, 0])
			var target_pos := Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
			var radius: float = float(active_mission.get("target_radius", 6.0))
			if player.global_position.distance_to(target_pos) <= radius:
				progress = target
		"dismember_count", "steal_vehicle", "kill_count", "earn_money", \
				"ride_transit", "survive_wanted":
			# Reine Ereignis-Zaehler. `ride_transit` zaehlt angefahrene
			# Stationen (`TransitRide.arrived`), `survive_wanted` ueberlebte
			# Fahndungen (`main.gd` beim Abklingen), `earn_money` jeden Euro
			# waehrend des Auftrags.
			progress = int(counter_events.get(objective, 0))
		"recruit_gang":
			# ZUSTAND, kein Ereignis: die Groesse der Gang. Ein Ereignis waere
			# hier falsch — wer ein Mitglied entlaesst und neu anheuert, haette
			# sonst doppelt gezaehlt.
			progress = int(observed.get("recruit_gang", 0))
		_:
			progress = int(counter_events.get(objective, 0))
	if progress >= target:
		_complete()


## Liest den Zustand fremder Systeme in `observed`. Wird von `tick()` genutzt,
## damit `ride_transit` und `recruit_gang` ohne Ereignis-Feuer funktionieren:
## ein Zustand ist kein Ereignis, und ein doppelt gezaehlter Zustand waere ein
## zweiter Fortschritt ohne Handlung.
## `key` ist der OBJECTIVE-Name der Mission (nicht ein freier Schluessel),
## damit `tick()` und `observe_state()` dieselbe Zeichenkette benutzen. Ein
## Auseinanderlaufen waere still: die Mission bliebe einfach offen.
func observe_state(key: String, value: int) -> void:
	observed[key] = value
	if active_mission.is_empty():
		return
	if String(active_mission.get("objective", "")) != key:
		return
	var target: int = int(active_mission.get("objective_value", 1))
	objective_updated.emit(String(active_mission.get("id", "")), value, target)
	if value >= target:
		progress = value
		_complete()


## Fahndung ueberlebt: wird gerufen, wenn `GameState.wanted_level` auf 0 faellt
## und vorher > 0 war. Ohne diesen Haken gab es keinen Auftrag, der Flucht
## belohnt — die Sterne waren reine Bestrafung.
func on_wanted_cleared() -> void:
	report_event("survive_wanted", 1)


func report_event(event_key: String, amount: int = 1) -> void:
	counter_events[event_key] = int(counter_events.get(event_key, 0)) + amount
	if active_mission.is_empty():
		return
	var objective: String = String(active_mission.get("objective", ""))
	if objective != event_key:
		return
	progress = int(counter_events[event_key])
	var target: int = int(active_mission.get("objective_value", 1))
	objective_updated.emit(String(active_mission.get("id", "")), progress, target)
	# Abschluss direkt hier pruefen, nicht erst im naechsten `tick()`.
	# Vorher blieb eine Ereignis-Mission offen, wenn der Aufrufer tick() nicht
	# mehr aufrief (gemessen im Test: `dismember_count`-Mission blieb aktiv,
	# obwohl die Zielzahl erreicht war, und die Belohnung wurde nie gutgeschrieben).
	if progress >= target:
		_complete()


func _complete() -> void:
	if active_mission.is_empty():
		return
	var m: Dictionary = active_mission.duplicate()
	var id: String = String(m.get("id", ""))
	completed[id] = true
	GameState.set_mission_state(id, "completed")
	GameState.add_money(int(m.get("reward_eur", 0)))
	mission_completed.emit(m)
	active_mission = {}
	if available_missions().is_empty():
		all_missions_completed.emit()


func is_completed(mission_id: String) -> bool:
	return completed.has(mission_id)


func objective_progress() -> int:
	return progress
