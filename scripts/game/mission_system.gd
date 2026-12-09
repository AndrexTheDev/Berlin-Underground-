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
##
## --- Mehrstufige Ketten (Roadmap 3.6) ---------------------------------------
##
## Eine Mission kann statt eines einzelnen Objectives eine Liste `stages`
## haben. Jede Etappe hat dieselben Felder wie eine Mission (`objective`,
## `objective_value`, optional `target_pos`/`target_radius`/`title`). Die
## Etappen laufen STRENG der Reihe nach: erst wenn Etappe 1 erfuellt ist,
## zaehlt Etappe 2. Ohne das war ein Heist nicht abbildbar — "fahre hin,
## knacke den Safe, fliehe" haette in einem einzigen Zaehler gestanden, und
## drei Etappen gleichzeitig offen waeren in einer beliebigen Reihenfolge
## erfuellbar gewesen.
##
##     "stages": [
##       {"objective": "reach", "target_pos": [12, 1, 26], "target_radius": 4},
##       {"objective": "earn_money", "objective_value": 2500},
##       {"objective": "survive_wanted", "objective_value": 1}
##     ]
##
## Wichtig fuer die Zaehler: `counter_events` und `observed` sind GLOBAL und
## laufen ueber die ganze Mission weiter — sie werden beim Etappenwechsel
## NICHT zurueckgesetzt. Ein Spieler, der fuer Etappe 3 bereits 900 EUR
## verdient hat, soll sie nicht verlieren, nur weil Etappe 2 gerade erst
## begann. Deshalb merkt sich jede Etappe ihren Startwert (`_stage_base`)
## und zaehlt ab dort; ein `reach`-Ziel ist ein Zustand und braucht keinen
## Startwert.
##
## Eine Mission ohne `stages` verhaelt sich exakt wie vorher: `objective`
## auf oberster Ebene, eine Etappe. `stage_count()` liefert dann 1.

signal mission_started(mission: Dictionary)
signal mission_completed(mission: Dictionary)
signal objective_updated(mission_id: String, progress: int, target: int)
## Eine Etappe ist erfuellt und die naechste wurde freigeschaltet.
## `index` ist die NEUE Etappe (0-basiert), `total` die Gesamtzahl.
signal stage_advanced(mission_id: String, index: int, total: int)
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
## Aktuelle Etappe der laufenden Mission (0-basiert). 0, solange die Mission
## keine `stages` hat — dann ist die gesamte Mission eine einzige Etappe.
var stage_index: int = 0
## Startwerte der Zaehler beim Betreten der aktuellen Etappe, s. Docstring.
## Beispiel: {"earn_money": 900} bedeutet, dass 900 EUR bereits VOR dieser
## Etappe verdient wurden und fuer den Fortschritt nicht zaehlen.
var _stage_base: Dictionary = {}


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
##
## Ausnahme ist die ETAPPE einer laufenden Mission (Roadmap 3.6): sie steht in
## `GameState.active_mission_stage` und wird hier gelesen, damit ein Heist
## nicht wieder bei Etappe 1 beginnt. Weil die Mission selbst nicht
## weiterlaeuft, ist der Wert nur fuer Anzeige und einen spaeteren
## Wiederaufnahme-Pfad relevant — er darf nicht als "Mission laeuft" gelten.
func restore_from_game_state() -> void:
	completed.clear()
	active_mission = {}
	progress = 0
	stage_index = 0
	_stage_base.clear()
	counter_events.clear()
	for id: Variant in GameState.missions.keys():
		if String(GameState.missions[id]) == "completed":
			completed[String(id)] = true
	var stage: Dictionary = GameState.active_mission_stage
	if stage.has("id") and String(stage["id"]) != "":
		var sid: String = String(stage["id"])
		# Nur fuer eine Mission, die laut Spielstand noch laeuft. Eine fertige
		# Mission hat keine offene Etappe mehr.
		if String(GameState.missions.get(sid, "")) == "active":
			stage_index = maxi(int(stage.get("index", 0)), 0)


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
		stage_index = 0
		_stage_base.clear()
		# Der Startwert der ERSTEN Etappe: Ereignisse, die vor dem Start
		# gezaehlt wurden, duerfen sie nicht vorab erfuellen. Bei Missionen
		# ohne `stages` ist das die Mission selbst — und dort war das bisher
		# auch schon so, weil `counter_events` geleert wird.
		var first: Dictionary = _current_stage()
		var fkey: String = String(first.get("objective", "reach"))
		if fkey != "reach" and fkey != "recruit_gang":
			_stage_base[fkey] = int(counter_events.get(fkey, 0))
		counter_events.clear()
		GameState.set_mission_state(mission_id, "active")
		GameState.set_mission_stage(mission_id, 0)
		AudioDirector.play_ui(&"mission_start", 0.52)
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


## Wird pro Frame aufgerufen; prueft das Objective der aktiven Mission.
func tick(_delta: float) -> void:
	if active_mission.is_empty() or player == null or not is_instance_valid(player):
		return
	# Etappe pruefen. Ohne `stages` ist die Mission selbst die einzige Etappe
	# (Kompatibilitaet: alle bisherigen Missionen haben keine `stages`).
	if _evaluate_stage(_current_stage()):
		_advance_stage()


## Etappen einer Mission. Ohne `stages` liefert das genau die Mission selbst —
## damit hat jede Mission mindestens eine Etappe und der Rest des Codes
## braucht keinen Sonderfall.
func mission_stages(mission: Dictionary) -> Array:
	var stages: Array = mission.get("stages", [])
	if stages.is_empty():
		return [mission]
	return stages


## Anzahl der Etappen der laufenden Mission (>= 1).
func stage_count() -> int:
	return mission_stages(active_mission).size()


## Etappe, an der die laufende Mission gerade steht. Ausserhalb einer Mission
## ein leeres Dictionary.
func _current_stage() -> Dictionary:
	if active_mission.is_empty():
		return {}
	var stages: Array = mission_stages(active_mission)
	if stage_index < 0 or stage_index >= stages.size():
		return {}
	return stages[stage_index] as Dictionary


## Prueft EINE Etappe und gibt zurueck, ob sie erfuellt ist.
##
## Die Zaehler laufen ueber die ganze Mission weiter (s. Docstring oben),
## deshalb wird bei Ereignis-Zielen der Startwert der Etappe abgezogen.
## `reach` ist ein Zustand und braucht keinen Startwert: der Spieler ist am
## Ziel oder nicht.
func _evaluate_stage(stage: Dictionary) -> bool:
	if stage.is_empty():
		return false
	var objective: String = String(stage.get("objective", "reach"))
	var target: int = int(stage.get("objective_value", 1))
	var done: int = 0
	match objective:
		"reach":
			var tp: Array = stage.get("target_pos", [0, 0, 0])
			var target_pos := Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
			var radius: float = float(stage.get("target_radius", 6.0))
			if player.global_position.distance_to(target_pos) <= radius:
				done = target
		"recruit_gang":
			# ZUSTAND, kein Ereignis: die Groesse der Gang. Ein Ereignis waere
			# hier falsch — wer ein Mitglied entlaesst und neu anheuert, haette
			# sonst doppelt gezaehlt. Aus demselben Grund kein Startwert:
			# eine Gang schrumpft auch wieder.
			done = int(observed.get(objective, 0))
		_:
			# Reine Ereignis-Zaehler: `dismember_count`, `steal_vehicle`,
			# `kill_count`, `earn_money`, `ride_transit`, `survive_wanted`.
			# Der Startwert der Etappe wird abgezogen, damit Etappe 2 nicht
			# schon durch Ereignisse erfuellt ist, die vor ihr passiert sind.
			var base: int = int(_stage_base.get(objective, 0))
			done = int(counter_events.get(objective, 0)) - base
	progress = done
	return done >= target


## Schaltet die naechste Etappe frei oder schliesst die Mission ab.
func _advance_stage() -> void:
	if active_mission.is_empty():
		return
	var stages: Array = mission_stages(active_mission)
	if stage_index + 1 < stages.size():
		stage_index += 1
		# Startwerte der neuen Etappe festhalten: alles, was BIS JETZT gezaehlt
		# wurde, ist Vorgeschichte und darf die neue Etappe nicht vorab
		# erfuellen.
		_stage_base.clear()
		var next: Dictionary = stages[stage_index] as Dictionary
		var key: String = String(next.get("objective", "reach"))
		if key != "reach" and key != "recruit_gang":
			_stage_base[key] = int(counter_events.get(key, 0))
		progress = 0
		var id: String = String(active_mission.get("id", ""))
		GameState.set_mission_stage(id, stage_index)
		objective_updated.emit(id, 0, int(next.get("objective_value", 1)))
		stage_advanced.emit(id, stage_index, stages.size())
		return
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
	var stage: Dictionary = _current_stage()
	if stage.is_empty():
		return
	if String(stage.get("objective", "")) != key:
		return
	var target: int = int(stage.get("objective_value", 1))
	objective_updated.emit(String(active_mission.get("id", "")), value, target)
	if value >= target:
		progress = value
		_advance_stage()


## Fahndung ueberlebt: wird gerufen, wenn `GameState.wanted_level` auf 0 faellt
## und vorher > 0 war. Ohne diesen Haken gab es keinen Auftrag, der Flucht
## belohnt — die Sterne waren reine Bestrafung.
func on_wanted_cleared() -> void:
	report_event("survive_wanted", 1)


func report_event(event_key: String, amount: int = 1) -> void:
	counter_events[event_key] = int(counter_events.get(event_key, 0)) + amount
	if active_mission.is_empty():
		return
	# Ziel der AKTUELLEN Etappe, nicht der Mission: bei mehrstufigen Ketten
	# steht das Objective nur in der Etappe.
	var stage: Dictionary = _current_stage()
	if stage.is_empty():
		return
	var objective: String = String(stage.get("objective", ""))
	if objective != event_key:
		return
	var base: int = int(_stage_base.get(event_key, 0))
	progress = int(counter_events[event_key]) - base
	var target: int = int(stage.get("objective_value", 1))
	objective_updated.emit(String(active_mission.get("id", "")), progress, target)
	# Abschluss direkt hier pruefen, nicht erst im naechsten `tick()`.
	# Vorher blieb eine Ereignis-Mission offen, wenn der Aufrufer tick() nicht
	# mehr aufrief (gemessen im Test: `dismember_count`-Mission blieb aktiv,
	# obwohl die Zielzahl erreicht war, und die Belohnung wurde nie gutgeschrieben).
	if progress >= target:
		_advance_stage()


func _complete() -> void:
	if active_mission.is_empty():
		return
	var m: Dictionary = active_mission.duplicate()
	var id: String = String(m.get("id", ""))
	completed[id] = true
	GameState.set_mission_state(id, "completed")
	GameState.record_stat("missions_completed", 1)
	GameState.add_money(int(m.get("reward_eur", 0)))
	AudioDirector.play_ui(&"mission_complete", 0.58)
	mission_completed.emit(m)
	active_mission = {}
	stage_index = 0
	_stage_base.clear()
	if available_missions().is_empty():
		all_missions_completed.emit()


func is_completed(mission_id: String) -> bool:
	return completed.has(mission_id)


func objective_progress() -> int:
	return progress
