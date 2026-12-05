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
