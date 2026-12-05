extends GutTest
## Abnahme-Test 2: 10 Ragdolls, starke Impulse, nach 3 s keine NaN und y > -50.

const ACTOR_COUNT: int = 10
const SIM_SECONDS: float = 3.0


func _make_world() -> Node3D:
	var world := Node3D.new()
	add_child_autofree(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	world.add_child(floor_body)
	return world


func test_ragdolls_stay_stable() -> void:
	var world := _make_world()
	var actors: Array[HumanoidActor] = []
	for i in ACTOR_COUNT:
		var a := HumanoidActor.new()
		a.max_health = 100.0
		a.health = 100.0
		world.add_child(a)
		a.global_position = Vector3(float(i - 5) * 1.6, 1.2, 0.0)
		actors.append(a)
	await get_tree().physics_frame
	await get_tree().physics_frame

	for a in actors:
		assert_false(a.is_dead(), "Actor lebt vor dem Test")
		a.die(Vector3(1, 0.4, 0.2).normalized(), {"impulse": 240.0, "position": a.global_position + Vector3.UP * 1.2})
	# Simulation laufen lassen
	var elapsed: float = 0.0
	var max_observed_y: float = -INF
	var min_observed_y: float = INF
	while elapsed < SIM_SECONDS:
		await get_tree().physics_frame
		elapsed += 1.0 / 60.0
		for a in actors:
			if not is_instance_valid(a):
				continue
			var p: Vector3 = a.global_position
			assert_false(is_nan(p.x) or is_nan(p.y) or is_nan(p.z),
				"Keine NaN-Position (Actor %s -> %s)" % [a.name, str(p)])
			max_observed_y = maxf(max_observed_y, p.y)
			min_observed_y = minf(min_observed_y, p.y)
	for a in actors:
		if not is_instance_valid(a):
			continue
		assert_gt(a.global_position.y, -50.0, "Ragdoll faellt nicht unter y = -50 (%s -> %.2f)" % [a.name, a.global_position.y])
		assert_true(a.ragdoll_active, "Ragdoll-Simulation wurde gestartet")
	assert_gt(max_observed_y, -50.0)
	assert_gt(min_observed_y, -50.0)
