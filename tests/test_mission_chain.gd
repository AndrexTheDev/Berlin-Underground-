extends GutTest
## Abnahme: Die Missionskette haelt ihre eigenen Regeln ein.
##
## Zwei gemessene Fehler in `MissionSystem`:
##   1. `start_mission()` ignorierte `requires` und gab `true` zurueck —
##      "kotti_prophet" liess sich ohne Vorquest starten. Die Vorbedingungen
##      standen also nur im JSON und hatten keine Wirkung.
##   2. `report_event()` zaehlte den Fortschritt, schloss die Mission aber
##      nicht ab. Der Abschluss haing an `tick()`, das im Test (und in jeder
##      Szene, die tick nicht aufruft) nie lief: Zielzahl erreicht, Mission
##      blieb aktiv, Belohnung wurde nie gutgeschrieben.

var _world: Node3D
var _system: MissionSystem


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	var player := PlayerController.new()
	_world.add_child(player)
	player.global_position = Vector3(0, 0.1, 0)
	await get_tree().physics_frame
	_system = MissionSystem.new()
	_world.add_child(_system)
	_system.setup(player)
	GameState.reset_session()
	_system.call("load_missions")


func after_each() -> void:
	GameState.reset_session()


func _start(id: String) -> bool:
	return bool(_system.call("start_mission", id))


func test_only_the_first_mission_is_available_at_the_start() -> void:
	assert_eq((_system.call("available_missions") as Array).size(), 1,
		"am Anfang ist genau eine Mission freigeschaltet")
	assert_eq(String((_system.call("available_missions") as Array)[0]["id"]),
		"alex_first_look", "und das ist die Einstiegsmission")


func test_locked_mission_cannot_be_started() -> void:
	assert_false(_start("kotti_prophet"),
		"Mission mit unerfuellter Vorbedingung startet NICHT")
	assert_true((_system.get("active_mission") as Dictionary).is_empty(),
		"und wird auch nicht aktiv")
	assert_false(_start("fernsehturm_heist"), "auch die letzte Mission bleibt zu")


func test_requirement_unlocks_the_next_mission() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("kotti_prophet"), "mit erfuellter Vorbedingung startet sie")
	assert_eq(String((_system.get("active_mission") as Dictionary)["id"]), "kotti_prophet")


func test_event_objective_completes_and_pays_out() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("kotti_prophet"))
	var money_before: int = GameState.money
	var target: int = int((_system.get("active_mission") as Dictionary)["objective_value"])
	for i in target:
		_system.call("report_event", "dismember_count", 1)
	assert_true(_system.call("is_completed", "kotti_prophet"),
		"Mission ist nach Erreichen der Zielzahl abgeschlossen")
	assert_eq(GameState.money, money_before + 780, "Belohnung wurde gutgeschrieben")
	assert_true((_system.get("active_mission") as Dictionary).is_empty(),
		"danach ist keine Mission mehr aktiv")


func test_steal_vehicle_objective_completes() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("taxi_wars"))
	_system.call("report_event", "steal_vehicle", 1)
	assert_true(_system.call("is_completed", "taxi_wars"),
		"Diebstahl-Mission schliesst nach einem Diebstahl ab")


func test_reach_objective_completes_in_tick() -> void:
	assert_true(_start("alex_first_look"))
	var player: Node3D = _world.get_child(0) as Node3D
	player.global_position = Vector3(0, 1.0, 0)
	_system.call("tick", 0.016)
	assert_true(_system.call("is_completed", "alex_first_look"),
		"Erreichen des Ziels schliesst die Mission ab")


func test_starting_a_second_mission_abandons_the_first() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("kotti_prophet"))
	assert_true(_start("taxi_wars"), "zweite Mission startet")
	assert_eq(String((_system.get("active_mission") as Dictionary)["id"]), "taxi_wars",
		"die neue Mission ist die aktive")
	assert_false(_system.call("is_completed", "kotti_prophet"),
		"die abgebrochene Mission gilt nicht als abgeschlossen")


# --- Die gelieferten Missionsdaten ------------------------------------------
# Die sieben Tests oben bauen ihre Missionen im Setup und pruefen damit die
# Mechanik. Was nie geprueft wurde: die Daten in `data/missions.json` selbst.
# Eine Mission mit unbekanntem `requires` waere fuer immer gesperrt (die Kette
# ist dann nicht durchspielbar), ein Ziel ausserhalb der Welt waere
# unerreichbar — beides faellt in keinem Mechanik-Test auf.

const MISSIONS_PATH := "res://data/missions.json"
const WORLD_HALF := 750.0
const OBJECTIVES := ["reach", "dismember_count", "kill_count", "steal_vehicle",
	"ride_transit", "recruit_gang", "survive_wanted", "earn_money"]


func _mission_data() -> Array:
	var doc: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(MISSIONS_PATH))
	if doc == null or not doc is Dictionary:
		return []
	return (doc as Dictionary).get("missions", [])


func test_missionsdatei_ist_lesbar_und_gefuellt() -> void:
	assert_true(FileAccess.file_exists(MISSIONS_PATH), "data/missions.json existiert")
	var missions: Array = _mission_data()
	assert_gte(missions.size(), 4,
		"mindestens 4 Missionen sind ausgeliefert (sind %d)" % missions.size())


func test_jede_mission_hat_vollstaendige_felder() -> void:
	var fehlend: Array[String] = []
	for m: Variant in _mission_data():
		var mission: Dictionary = m
		for key: String in ["id", "title", "briefing", "objective",
				"objective_value", "target_pos", "target_radius", "reward_eur"]:
			if not mission.has(key):
				fehlend.append("%s ohne %s" % [mission.get("id", "?"), key])
		if mission.has("objective") \
				and not OBJECTIVES.has(String(mission["objective"])):
			fehlend.append("%s hat unbekanntes objective '%s'"
				% [mission["id"], mission["objective"]])
	assert_eq(fehlend.size(), 0, "unvollstaendige Missionen: %s" % str(fehlend))


func test_missionen_liegen_in_der_spielwelt() -> void:
	var draussen: Array[String] = []
	for m: Variant in _mission_data():
		var mission: Dictionary = m
		var target: Array = mission["target_pos"]
		var x: float = float(target[0])
		var z: float = float(target[2])
		var radius: float = float(mission["target_radius"])
		if absf(x) + radius > WORLD_HALF or absf(z) + radius > WORLD_HALF:
			draussen.append("%s bei (%.0f, %.0f) r=%.0f"
				% [mission["id"], x, z, radius])
	assert_eq(draussen.size(), 0,
		"Ziele ausserhalb der 1500-m-Welt: %s" % str(draussen))


func test_missionskette_ist_durchspielbar() -> void:
	# Jedes `requires` muss auf eine existierende Mission zeigen, und es darf
	# keinen Zyklus geben — sonst ist die Kette fuer immer gesperrt.
	var missions: Array = _mission_data()
	var ids: Dictionary = {}
	for m: Variant in missions:
		ids[String((m as Dictionary)["id"])] = true
	var broken: Array[String] = []
	var requires: Dictionary = {}
	for m: Variant in missions:
		var mission: Dictionary = m
		var id: String = String(mission["id"])
		var req: Array = mission.get("requires", [])
		requires[id] = req
		for r: Variant in req:
			if not ids.has(String(r)):
				broken.append("%s braucht unbekanntes '%s'" % [id, r])
	assert_eq(broken.size(), 0, "kaputte Vorbedingungen: %s" % str(broken))
	# Genau eine Mission ohne Vorbedingung: der Einstieg.
	var ohne: int = 0
	for id: String in requires:
		if (requires[id] as Array).is_empty():
			ohne += 1
	assert_eq(ohne, 1, "genau eine Einstiegsmission ohne Vorbedingung (sind %d)" % ohne)
	# Von der Einstiegsmission muss jede andere erreichbar sein.
	var start: String = ""
	for id: String in requires:
		if (requires[id] as Array).is_empty():
			start = id
	var erreicht: Dictionary = {}
	var offen: Array[String] = [start]
	while not offen.is_empty():
		var cur: String = offen.pop_back()
		if erreicht.has(cur):
			continue
		erreicht[cur] = true
		for id: String in requires:
			if (requires[id] as Array).has(cur) and not erreicht.has(id):
				offen.append(id)
	var unerreichbar: Array[String] = []
	for id: String in requires:
		if not erreicht.has(id):
			unerreichbar.append(id)
	assert_eq(unerreichbar.size(), 0,
		"alle Missionen von '%s' aus erreichbar, sonst gesperrt: %s"
			% [start, str(unerreichbar)])


func _alle_missionen() -> Array:
	var missions: Array = []
	var f := FileAccess.open("res://data/missions.json", FileAccess.READ)
	if f == null:
		return missions
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		missions = (parsed as Dictionary).get("missions", [])
	return missions


func test_erste_mission_ist_beim_spawn_nicht_schon_erfuellt() -> void:
	# Gemessen: der Spieler spawnt bei (12, 1.2, 26), `alex_first_look` hatte
	# `target_pos [0,1,0]` und `target_radius 26.0` — Distanz 28,6 m. Also
	# 2,6 m vor der Ziellinie: ein Schritt nach vorn, und die erste Mission
	# des Spiels schloss sich ab, ohne dass man den Brunnen gesehen hatte.
	# Jetzt Radius 12 m (= 16,6 m Fussweg), Radius bleibt groesser als der
	# Brunnen, damit das Ziel nicht auf den Punkt genau getroffen werden muss.
	var missions: Array = _alle_missionen()
	assert_gt(missions.size(), 0, "missions.json hat Eintraege")
	var m: Dictionary = missions[0]
	var tp: Array = m.get("target_pos", [0, 1, 0])
	var ziel := Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
	var radius: float = float(m.get("target_radius", 6.0))
	var spawn := WorldBuilder.player_spawn()
	assert_gt(spawn.distance_to(ziel), radius,
		"Startposition liegt ausserhalb des Ziels von '%s' (%.1f m Distanz, %.1f m Radius)"
			% [String(m.get("id", "?")), spawn.distance_to(ziel), radius])
	assert_lt(spawn.distance_to(ziel), 60.0,
		"die erste Mission bleibt in Sichtweite des Spawns (war: %.1f m)"
			% spawn.distance_to(ziel))
	assert_gte(radius, 8.0,
		"Radius ist kein Punktziel — man muss den Brunnen nicht millimetergenau treffen")


func test_abgeschlossene_mission_ist_nicht_wiederholbar() -> void:
	# `available_missions()` filtert erledigte Auftraege aus dem Menue — aber
	# `start_mission()` prueft ihn nicht. Ein direkter Aufruf (oder ein alter
	# Spielstand) konnte dieselbe Mission erneut starten und `_complete()`
	# schrieb die Belohnung jedes Mal gut.
	assert_true(_start("alex_first_look"), "erster Start")
	_system.set("progress", 1)
	_system.call("_complete")
	var geld: int = GameState.money
	assert_true(_system.call("is_completed", "alex_first_look"), "abgeschlossen")
	assert_false(_start("alex_first_look"), "zweiter Start wird abgelehnt")
	assert_eq(GameState.money, geld, "keine zweite Belohnung")
	assert_eq((_system.get("active_mission") as Dictionary).size(), 0,
		"abgelehnter Start laesst keine Mission aktiv")


func test_ziele_liegen_nicht_abseits_der_fahrbahn() -> void:
	# `taxi_wars` zeigte auf (150, 1, 50) — 25 m neben der naechsten Strasse,
	# und die Taxis fahren dort nie hin. Beim Reparieren die Route nachgerechnet
	# statt geraten: `TrafficManager._build_routes()` laeuft ueber
	# `range(0, count, 2)`, die Routen liegen also auf JEDER ZWEITEN
	# Chunk-Kante (z = -750, -450, -150, 150, 450). Ein Ziel bei z = 75 haette
	# wieder 75 m daneben gelegen — der erste Fix war falsch, dieser Test hat
	# ihn widerlegt.
	var missions: Array = _alle_missionen()
	assert_gt(missions.size(), 0, "missions.json hat Eintraege")
	var step: float = WorldBuilder.get_chunk_size()
	var half: float = step * float(WorldBuilder.get_grid_dim()) * 0.5
	var count: int = int((half * 2.0) / step)
	var routen: Array[float] = []
	for i in range(0, count, 2):
		routen.append(-half + float(i) * step)
	assert_gte(routen.size(), 4, "Routenraster ist nicht leer")
	for m: Dictionary in missions:
		var tp: Array = m.get("target_pos", [0, 1, 0])
		var radius: float = float(m.get("target_radius", 6.0))
		var abstand: float = 1e9
		for r: float in routen:
			abstand = minf(abstand, absf(float(tp[2]) - r))
		if String(m.get("objective", "")) == "steal_vehicle":
			assert_lt(abstand, radius,
				"'%s' (steal_vehicle) muss auf einer befahrenen Achse liegen — "
					% String(m.get("id", "?"))
					+ "Ziel ist %.1f m von der naechsten Route weg, Radius nur %.1f m"
					% [abstand, radius])
		else:
			assert_lt(abstand, 200.0,
				"'%s' liegt %.1f m abseits der Fahrbahnen"
					% [String(m.get("id", "?")), abstand])
