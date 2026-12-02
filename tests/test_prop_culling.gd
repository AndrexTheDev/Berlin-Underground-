extends GutTest
## Abnahme: Prop-Distanz-Culling blendet ferne Props aus und friert sie ein,
## ohne getragene oder fliegende Props anzutasten.
##
## Befund vorher (gemessen im 3x3-Grid): 101 Props, davon 83 weiter als 120 m
## vom Spieler. Alle mit Draw Call und aktivem RigidBody.

const CULLER_SCRIPT := "res://scripts/world/prop_culler.gd"

var _world: Node3D
var _player: Node3D
var _culler: Node


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	_player = Node3D.new()
	_world.add_child(_player)
	_player.global_position = Vector3.ZERO
	_culler = load(CULLER_SCRIPT).new()
	_world.add_child(_culler)
	_culler.call("setup", _player)
	# Der Culler tickt im Spiel selbst alle 0,25 s. In den Tests misst sonst der
	# Hintergrund-Tick mit und die Batch-Pruefung waere nicht mehr eindeutig.
	(_culler as Node).process_mode = Node.PROCESS_MODE_DISABLED


func after_each() -> void:
	if is_instance_valid(_culler):
		_culler.call("reset")


func _make_prop(pos: Vector3) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mi.mesh = box
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE
	cs.shape = shape
	prop.add_child(cs)
	_world.add_child(prop)
	prop.global_position = pos
	# Props liegen im Spiel ruhend am Boden; ein frei fallender Prop wuerde vom
	# Culler korrekterweise nicht eingefroren (er ist ja in Bewegung).
	prop.freeze = true
	return prop


func _mesh_visible(prop: PhysicsProp3D) -> bool:
	for mi: Node in prop.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).visible:
			return true
	return false


func test_far_prop_is_hidden_and_frozen() -> void:
	var near_prop: PhysicsProp3D = _make_prop(Vector3(10, 0.5, 0))
	var far_prop: PhysicsProp3D = _make_prop(Vector3(200, 0.5, 0))
	await get_tree().physics_frame
	var culled: int = int(_culler.call("step"))
	assert_eq(culled, 1, "Genau der ferne Prop wird ausgeblendet")
	assert_true(_mesh_visible(near_prop), "Naher Prop bleibt sichtbar")
	assert_false(_mesh_visible(far_prop), "Ferner Prop ist unsichtbar (kein Draw Call)")
	assert_true(far_prop.freeze, "Ferner Prop ist eingefroren (kein Solver-Aufwand)")


func test_hysteresis_prevents_flicker_at_the_border() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3(0, 0.5, -115))
	await get_tree().physics_frame
	_culler.call("step")
	assert_false(_mesh_visible(prop), "Bei 115 m (ueber CULL_DISTANCE) ausgeblendet")
	# Zwischen RESTORE und CULL: muss ausgeblendet BLEIBEN.
	prop.global_position = Vector3(0, 0.5, -100)
	_culler.call("step")
	assert_false(_mesh_visible(prop),
		"Zwischen 95 und 110 m bleibt er aus (Hysterese, kein Flackern)")
	prop.global_position = Vector3(0, 0.5, -90)
	_culler.call("step")
	assert_true(_mesh_visible(prop), "Unter RESTORE_DISTANCE wieder sichtbar")
	assert_false(prop.freeze, "Wieder eingefroren -> Physik aktiv")


func test_carried_prop_is_never_culled() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3(200, 0.5, 0))
	prop.freeze = false
	prop.carried = true
	await get_tree().physics_frame
	_culler.call("step")
	assert_true(_mesh_visible(prop), "Getragener Prop wird nicht ausgeblendet")
	assert_false(prop.freeze, "Getragener Prop bleibt in Physik")


func test_moving_prop_is_not_frozen() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3(200, 0.5, 0))
	await get_tree().physics_frame
	prop.freeze = false
	prop.linear_velocity = Vector3(18, 0, 0)
	_culler.call("step")
	assert_true(_mesh_visible(prop), "Fliegender Prop wird nicht eingefroren")


func test_batched_step_covers_all_props_over_time() -> void:
	for i in 40:
		_make_prop(Vector3(180.0 + float(i), 0.5, 0))
	await get_tree().physics_frame
	var hidden_after_one: int = 0
	_culler.call("step_batched")
	hidden_after_one = int(_culler.call("hidden_count"))
	assert_gt(hidden_after_one, 0, "Ein Batch blendet schon etwas aus")
	assert_lt(hidden_after_one, 40, "Ein Batch prueft nicht alle Props in einem Frame")
	for i in 8:
		_culler.call("step_batched")
	assert_eq(int(_culler.call("hidden_count")), 40,
		"Nach mehreren Batches sind alle fernen Props ausgeblendet")


func test_reset_restores_everything() -> void:
	var far_prop: PhysicsProp3D = _make_prop(Vector3(200, 0.5, 0))
	await get_tree().physics_frame
	_culler.call("step")
	assert_true(far_prop.freeze, "Eingefroren vor reset()")
	_culler.call("reset")
	assert_true(_mesh_visible(far_prop), "reset() macht alle Props wieder sichtbar")
	assert_false(far_prop.freeze, "reset() taut alle Props wieder auf")
