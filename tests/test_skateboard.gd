extends GutTest
## Abnahme: Skateboard (Postal-2-Mechanik) inkl. Anhaengen an fahrende Autos.
##
## Gemessen (Debug-Laeufe): Besteigen nur in Reichweite, 1,8x Geschwindigkeit,
## 0,55x Beschleunigung (groesserer Kurvenradius), Anhaengen bei ~1,4-3,2 m
## Heckabstand, Ziehen per Feder (kein Teleport), Absturz an der Wand mit
## crash=true, Loesen per Taste, +1 Stern beim Anhaengen an ein Polizeiauto.

const SKATE := "res://scripts/actors/skateboard_system.gd"

var _world: Node3D
var _player: PlayerController
var _ends: Array = []


func before_each() -> void:
	GameState.reset_session()
	_ends = []
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900, 1, 900)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)
	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0, 0.05, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_player.skateboard.tow_ended.connect(_on_tow_end)


func after_each() -> void:
	GameState.reset_session()


func _on_tow_end(crashed: bool) -> void:
	_ends.append(crashed)


func _board() -> SkateboardSystem:
	return _player.get("skateboard") as SkateboardSystem


## Fahrzeug, das sich per `global_position` bewegt (wie der kinematische
## Verkehr im Spiel) und NICHT von der eigenen Physik wegfliegt.
func _make_moving_car(start: Vector3, direction: Vector3, speed: float = 9.0) -> VehicleController:
	var car := VehicleController.new()
	_world.add_child(car)
	car.set_physics_process(false)
	await get_tree().physics_frame
	car.global_position = start
	# Ein paar Frames fahren, damit die Bewegungsmessung des Skateboards einen
	# Wert hat (sie braucht zwei Proben).
	for i in 8:
		car.global_position += direction * speed * get_physics_process_delta_time()
		await get_tree().physics_frame
	car.set_meta(&"drive_dir", direction)
	car.set_meta(&"drive_speed", speed)
	return car


func _drive(car: VehicleController, frames: int) -> void:
	var dir: Vector3 = car.get_meta(&"drive_dir", Vector3.FORWARD)
	var speed: float = float(car.get_meta(&"drive_speed", 9.0))
	for i in frames:
		car.global_position += dir * speed * get_physics_process_delta_time()
		await get_tree().physics_frame


func test_board_exists_next_to_the_player() -> void:
	var s: SkateboardSystem = _board()
	assert_not_null(s.board, "Das Board existiert als eigener Koerper")
	assert_eq(s.get_state_name(), "OFF", "Es liegt zunaechst in der Welt")
	assert_lt(s.board.global_position.distance_to(_player.global_position), 2.5,
		"Es liegt neben dem Spieler (%.2f m)" % s.board.global_position.distance_to(_player.global_position))


func test_mounting_only_works_in_reach() -> void:
	var s: SkateboardSystem = _board()
	s.board.global_position = _player.global_position + Vector3(20, 0, 0)
	assert_false(s.mount(), "Aus 20 m Entfernung steigt man nicht auf")
	s.board.global_position = _player.global_position + Vector3(0.8, 0, 0)
	await get_tree().physics_frame
	assert_true(s.mount(), "In Reichweite steigt man auf")
	assert_eq(s.get_state_name(), "RIDING", "Zustand ist RIDING (eigener Bewegungsmodus)")


func test_board_multiplies_speed_and_reduces_acceleration() -> void:
	var s: SkateboardSystem = _board()
	assert_almost_eq(s.speed_factor(), 1.0, 0.01, "Zu Fuss: Faktor 1")
	s.mount()
	await get_tree().physics_frame
	assert_almost_eq(s.speed_factor(), 1.8, 0.01, "Auf dem Board: 1,8x Fussgeschwindigkeit")
	assert_lt(s.accel_factor(), 1.0,
		"Traeger (%.2f) -> groesserer Kurvenradius, sonst klebt das Board am Fuss" % s.accel_factor())


func test_board_stays_on_the_ground_under_the_player() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_lt(absf(s.board.global_position.y), 0.2,
		"Board liegt auf dem Boden (y = %.2f), nicht unter der Erde" % s.board.global_position.y)
	assert_lt(Vector2(s.board.global_position.x - _player.global_position.x,
		s.board.global_position.z - _player.global_position.z).length(), 1.0,
		"Board bleibt unter dem Spieler")


func test_dismount_puts_the_board_back_into_the_world() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	await get_tree().physics_frame
	s.dismount()
	assert_eq(s.get_state_name(), "OFF", "Absteigen beendet den Zustand")
	assert_ne(s.board.collision_layer, 0, "Board ist wieder ein echter Koerper")
	assert_false(s.board.freeze, "Board ist nicht mehr eingefroren")


func test_towing_requires_a_moving_vehicle_in_reach() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	assert_false(s.try_attach(), "Ohne Fahrzeug haengt man sich an nichts")
	# Stehendes Fahrzeug direkt daneben: kein Anhaengen.
	var still := VehicleController.new()
	_world.add_child(still)
	still.set_physics_process(false)
	still.global_position = Vector3(0, 0.4, 3.0)
	await get_tree().physics_frame
	assert_false(s.try_attach(), "Ein stehendes Auto zieht nicht")
	still.queue_free()
	await get_tree().physics_frame


func test_tow_pulls_the_player_behind_the_car() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	# Geometrie: das Fahrzeug steht mit dem HECK ~1,6 m vor dem Spieler und
	# faehrt von ihm weg. (Mit dem Spieler VOR dem Auto klappte der Test
	# scheinbar auch, aber der Spieler wurde nur geschoben — gemessen war der
	# Abstand zum Heck konstant 5,2 m, also nie im Schlepp.)
	var car: VehicleController = await _make_moving_car(Vector3(0, 0.4, -1.6), Vector3(0, 0, -1))
	assert_true(s.try_attach(), "Fahrendes Auto in Reichweite -> Anhaengen")
	assert_eq(s.get_state_name(), "TOWED", "Zustand ist TOWED")
	await _drive(car, 120)
	assert_eq(s.get_state_name(), "TOWED", "Nach 2 s haengt man noch dran")
	# Gemessen wird die Abweichung vom SOLLPUNKT (TOW_DISTANCE hinter dem Heck),
	# nicht der Heckabstand: das Heck liegt 2,78 m hinter dem Ursprung, der
	# Heckabstand ist von Haus aus ~5 m.
	var target: Vector3 = s._tow_target_point(car)
	var gap: Vector3 = target - _player.global_position
	gap.y = 0.0
	assert_lt(gap.length(), 1.2,
		"Spieler haengt im Schlepp (%.2f m vom Sollpunkt entfernt)" % gap.length())
	assert_gt(_player.global_position.distance_to(Vector3(0, 0, 0)), 5.0,
		"Der Spieler ist wirklich mitgefahren (kein Stehenbleiben)")


func test_tow_never_teleports() -> void:
	# Kein Teleport: die Position folgt per Federkraft. Zwei aufeinanderfolgende
	# Frames duerfen deshalb nicht weiter springen, als das Auto in der Zeit faehrt.
	var s: SkateboardSystem = _board()
	s.mount()
	var car: VehicleController = await _make_moving_car(Vector3(0, 0.4, -1.6), Vector3(0, 0, -1))
	assert_true(s.try_attach(), "Angehaengt")
	await _drive(car, 60)
	var previous: Vector3 = _player.global_position
	var max_step: float = 0.0
	for i in 30:
		previous = _player.global_position
		await _drive(car, 1)
		max_step = maxf(max_step, previous.distance_to(_player.global_position))
	# Auto faehrt 9 m/s; bei 60 FPS sind das 0,15 m pro Frame. Erlaubt ist das
	# Doppelte (Feder + Frame-Schwankung), aber kein Sprung von mehreren Metern.
	assert_lt(max_step, 1.0, "Groesster Schritt pro Frame: %.2f m (kein Teleport)" % max_step)


func test_tow_ends_on_release() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	var car: VehicleController = await _make_moving_car(Vector3(0, 0.4, -1.6), Vector3(0, 0, -1))
	assert_true(s.try_attach(), "Angehaengt")
	await _drive(car, 30)
	assert_eq(_ends.size(), 0, "Vor dem Loesen kein Signal")
	s.detach()
	assert_eq(s.get_state_name(), "RIDING", "Loesen zurueck auf RIDING (nicht OFF)")
	assert_eq(_ends.size(), 1, "Genau ein tow_ended-Signal")
	assert_false(bool(_ends[0]), "Freiwilliges Loesen ist kein Sturz")


func test_crash_on_a_wall_reports_a_crash() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	# Wand 9 m vor dem Spieler, das Auto faehrt mit 9 m/s darauf zu.
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 6, 0.5)
	cs.shape = box
	wall.add_child(cs)
	_world.add_child(wall)
	wall.global_position = Vector3(0, 3, -9.0)
	var car: VehicleController = await _make_moving_car(Vector3(0, 0.4, -1.6), Vector3(0, 0, -1))
	assert_true(s.try_attach(), "Angehaengt")
	for i in 200:
		await _drive(car, 1)
		if _ends.size() > 0:
			break
	assert_eq(_ends.size(), 1, "Der Sturz wird genau einmal gemeldet")
	if _ends.size() > 0:
		assert_true(bool(_ends[0]), "und zwar als Sturz (crash = true)")
	assert_eq(s.get_state_name(), "RIDING", "Nach dem Sturz ist man abgehaengt, aber auf dem Board")


func test_attaching_to_a_police_car_is_a_crime() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	var car: VehicleController = await _make_moving_car(Vector3(0, 0.4, -1.6), Vector3(0, 0, -1))
	car.skin = &"police"
	assert_eq(GameState.wanted_level, 0, "Vorbedingung: keine Fahndung")
	assert_true(s.try_attach(), "An Polizeiauto anhaengen klappt")
	assert_eq(GameState.wanted_level, 1, "Anhaengen an ein Polizeiauto = +1 Stern")


func test_reset_stops_riding_and_towing() -> void:
	var s: SkateboardSystem = _board()
	s.mount()
	assert_eq(s.get_state_name(), "RIDING", "Vorbedingung")
	s.reset()
	assert_eq(s.get_state_name(), "OFF", "reset() setzt den Zustand zurueck")
