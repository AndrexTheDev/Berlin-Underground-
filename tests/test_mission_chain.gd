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
