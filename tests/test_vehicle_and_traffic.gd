extends GutTest
## Abnahme-Test 4: Ein-/Aussteigen, Fahren, Prop-Kollision, LD->Physik-Umschaltung.

var _world: Node3D
var _player: PlayerController
var _traffic: TrafficManager


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)
	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0, 1.2, 0)
	_traffic = TrafficManager.new()
	_world.add_child(_traffic)
	_traffic.setup(_player)
	await get_tree().physics_frame


func after_each() -> void:
	if is_instance_valid(_traffic):
		_traffic.reset()


func _make_vehicle(skin: StringName = &"taxi") -> VehicleController:
	var v := VehicleController.new()
	v.skin = skin
	_world.add_child(v)
	v.global_position = Vector3(2.0, 0.9, 0)
	return v


func test_enter_and_exit_vehicle() -> void:
	var v: VehicleController = _make_vehicle()
	await get_tree().physics_frame
	_player.enter_vehicle(v)
	assert_eq(_player.current_vehicle, v, "Spieler sitzt im Fahrzeug")
	assert_true(v.has_driver(), "Fahrzeug kennt seinen Fahrer")
	assert_false(_player.visible, "Spieler-Mesh ausgeblendet im Auto")
	_player.exit_vehicle()
	assert_null(_player.current_vehicle, "Spieler ist ausgestiegen")
	assert_true(_player.visible, "Spieler wieder sichtbar")
	assert_gt(_player.global_position.distance_to(v.global_position), 0.5, "Spieler steht neben dem Auto")


func test_drive_moves_vehicle() -> void:
	var v: VehicleController = _make_vehicle()
	await get_tree().physics_frame
	var start: Vector3 = v.global_position
	v.set_inputs(1.0, 0.0, 0.0, false)
	for i in 40:
		await get_tree().physics_frame
	assert_gt(v.global_position.distance_to(start), 0.3,
		"Fahrzeug bewegt sich bei Vollgas (Distanz: %.2f)" % v.global_position.distance_to(start))


## Der bestehende Fahrtest setzt `set_inputs()` direkt und prueft damit nur den
## Controller. Er konnte nicht bemerken, dass NIEMAND die Eingaben einspeiste:
## `player_controller._process` kehrte im Fahrzeug sofort zurueck, `_throttle`
## blieb 0, und das Auto stand still. Diese beiden Tests gehen ueber die echte
## Tastatureingabe.
func test_player_input_drives_vehicle() -> void:
	var v: VehicleController = _make_vehicle()
	await get_tree().physics_frame
	_player.enter_vehicle(v)
	await get_tree().physics_frame
	var start: Vector3 = v.global_position
	Input.action_press("move_forward")
	for i in 40:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var travelled: float = v.global_position.distance_to(start)
	assert_gt(travelled, 0.3,
		"Gas-Taste bewegt das Fahrzeug (Distanz: %.2f m)" % travelled)


## Handbremse war eine definierte, aber nie gelesene Action. Sie muss das
## Fahrzeug anhalten, auch wenn Gas gehalten wird.
func test_handbrake_stops_vehicle() -> void:
	var v: VehicleController = _make_vehicle()
	await get_tree().physics_frame
	_player.enter_vehicle(v)
	await get_tree().physics_frame
	Input.action_press("move_forward")
	for i in 40:
		await get_tree().physics_frame
	var speed_before: float = v.linear_velocity.length()
	assert_gt(speed_before, 1.0, "Fahrzeug faehrt vor der Handbremse (%.2f m/s)" % speed_before)
	Input.action_press("handbrake")
	for i in 30:
		await get_tree().physics_frame
	var speed_after: float = v.linear_velocity.length()
	Input.action_release("handbrake")
	Input.action_release("move_forward")
	assert_lt(speed_after, speed_before * 0.6,
		"Handbremse bremst ab (%.2f -> %.2f m/s)" % [speed_before, speed_after])


## Lenken: der Controller hatte einen Platzhalter, der den Lenkwinkel jeden
## Frame auf 0 zog. Ein Fahrzeug mit gerader Fahrt und eingeschlagener Lenkung
## muss den Kurs aendern.
func test_steering_changes_heading() -> void:
	var v: VehicleController = _make_vehicle()
	await get_tree().physics_frame
	_player.enter_vehicle(v)
	await get_tree().physics_frame
	var heading_start: Vector3 = -v.global_transform.basis.z
	heading_start.y = 0.0
	Input.action_press("move_forward")
	Input.action_press("move_left")
	for i in 60:
		await get_tree().physics_frame
	Input.action_release("move_left")
	Input.action_release("move_forward")
	var heading_end: Vector3 = -v.global_transform.basis.z
	heading_end.y = 0.0
	var turned: float = rad_to_deg(heading_start.angle_to(heading_end))
	assert_gt(turned, 5.0, "Lenkung aendert den Kurs (%.1f Grad)" % turned)


func test_vehicle_hits_prop() -> void:
	var prop := PhysicsProp3D.new()
	prop.mass = 10.0
	prop.material_hint = &"wood"
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.6, 0.6)
	mi.mesh = box
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 0.6, 0.6)
	cs.shape = shape
	prop.add_child(cs)
	_world.add_child(prop)
	prop.global_position = Vector3(6.0, 0.5, 0)
	var v := _make_vehicle()
	v.global_position = Vector3(0.0, 0.9, 0)
	v.linear_velocity = Vector3(24.0, 0, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# Kollision ausloesen
	v._on_body_entered(prop)
	assert_gt(prop.linear_velocity.length(), 0.1, "Prop wird vom Fahrzeug weggeschleudert")


func test_ld_traffic_switches_to_physics_on_steal() -> void:
	var v: VehicleController = _make_vehicle(&"civilian")
	v.set_kinematic_traffic(true)
	assert_true(v.kinematic_mode, "Verkehr startet kinematisch")
	assert_true(v.freeze, "Kinematischer Modus friert den RigidBody ein")
	_traffic.on_vehicle_stolen(v)
	assert_false(v.kinematic_mode, "Nach Diebstahl volle Raycast-Physik")
	assert_false(v.freeze, "RigidBody ist wieder aktiv")
	assert_eq(v.collision_layer, 1 << 4, "Fahrzeug liegt wieder auf Layer 5")


func test_traffic_manager_respects_budget() -> void:
	_traffic.reset()
	for i in 40:
		_traffic._spawn_one()
	assert_lte(_traffic.get_active_count(), TrafficManager.MAX_LIVE_ACTIVE,
		"Maximal %d aktive KI-Fahrzeuge" % TrafficManager.MAX_LIVE_ACTIVE)


func test_vehicle_ram_dismembers_npc() -> void:
	var npc := HumanoidActor.new()
	_world.add_child(npc)
	npc.global_position = Vector3(10, 1.1, 0)
	await get_tree().physics_frame
	var v := _make_vehicle()
	v.global_position = Vector3(0, 0.9, 0)
	v.linear_velocity = Vector3(22.0, 0, 0)
	v._on_body_entered(npc)
	assert_true(npc.is_dead(), "NPC sterben beim Aufprall mit hoher Geschwindigkeit")
