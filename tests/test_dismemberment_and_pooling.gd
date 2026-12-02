extends GutTest
## Abnahme-Test 3: 100 toedliche Dismemberment-Treffer -> harte Pool-Grenzen.

const HITS: int = 100
const MAX_DECALS: int = 50
const MAX_GIBS: int = 25


func _make_world() -> Node3D:
	var world := Node3D.new()
	add_child_autofree(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	world.add_child(floor_body)
	GorePool.bind_world(world)
	GorePool.clear_all()
	await get_tree().process_frame
	return world


func before_each() -> void:
	await _make_world()


func after_each() -> void:
	GorePool.clear_all()


func test_100_lethal_dismemberments_respect_budget() -> void:
	for i in HITS:
		var a := HumanoidActor.new()
		add_child_autofree(a)
		a.global_position = Vector3(float(i % 10) * 2.0, 1.1, float(i / 10) * 2.0)
		await get_tree().physics_frame
		a.apply_hit({
			"damage": 400.0,
			"position": a.global_position + Vector3.UP,
			"direction": Vector3(1, 0.2, 0).normalized(),
			"source": &"shotgun",
			"dismember": true,
			"impulse": 120.0,
		})
		# Jeder zweite Treffer soll zusaetzlich ein Glied abtrennen.
		if i % 2 == 0:
			a.dismember(HumanoidActor.BONE_FOREARM_L, Vector3(1, 0.3, 0))
		if i % 3 == 0:
			await get_tree().physics_frame
		assert_lte(GorePool.active_decals, MAX_DECALS,
			"active_decals <= 50 (Treffer %d: %d)" % [i, GorePool.active_decals])
		assert_lte(GorePool.active_gibs, MAX_GIBS,
			"active_gibs <= 25 (Treffer %d: %d)" % [i, GorePool.active_gibs])

	await get_tree().process_frame
	assert_eq(GorePool.active_gibs <= MAX_GIBS, true, "Gib-Ringpuffer bleibt bei <= 25")
	assert_eq(GorePool.active_decals <= MAX_DECALS, true, "Decal-Ringpuffer bleibt bei <= 50")
	assert_gt(GorePool.total_gibs_requested, MAX_GIBS, "Es wurden mehr Gibs angefordert als das Budget (Recycling nachgewiesen)")
	assert_gt(GorePool.total_decals_requested, MAX_DECALS, "Es wurden mehr Decals angefordert als das Budget")


func test_head_dismemberment_kills_and_detaches() -> void:
	var a := HumanoidActor.new()
	add_child_autofree(a)
	a.global_position = Vector3(0, 1.2, 0)
	await get_tree().physics_frame
	var before_hp: float = a.get_health()
	# Treffer exakt auf die Kopf-Hitbox zielen (Bone-Attachment-Position).
	var head_box: Area3D = a.bone_hitboxes[HumanoidActor.BONE_HEAD]
	a.apply_hit({
		"damage": 25.0,
		"position": head_box.global_position,
		"direction": Vector3.FORWARD,
		"source": &"machete",
		"dismember": true,
	})
	assert_lt(a.get_health(), before_hp, "Kopf-Treffer verursacht Schaden")
	assert_true(a.is_dismembered(HumanoidActor.BONE_HEAD), "Kopf wurde abgetrennt")
	assert_true(a.is_dead(), "Enthauptung ist toedlich")


func test_non_detachable_bone_does_not_spawn_gib() -> void:
	var a := HumanoidActor.new()
	add_child_autofree(a)
	a.global_position = Vector3(0, 1.2, 0)
	var gibs_before: int = GorePool.active_gibs
	var ok: bool = a.dismember(HumanoidActor.BONE_PELVIS, Vector3.UP)
	assert_false(ok, "Pelvis ist nicht abtrennbar")
	assert_eq(GorePool.active_gibs, gibs_before, "Kein Gib fuer nicht abtrennbare Knochen")


func test_stump_mesh_visible_after_dismember() -> void:
	var a := HumanoidActor.new()
	add_child_autofree(a)
	a.global_position = Vector3(0, 1.2, 0)
	a.dismember(HumanoidActor.BONE_FOREARM_R, Vector3.RIGHT)
	var stump: Node = a.find_child("Stump_upperarm_r", true, false)
	assert_not_null(stump, "Stumpf-Kappe existiert")
	if stump is MeshInstance3D:
		assert_true((stump as MeshInstance3D).visible, "Stumpf-Kappe ist nach Abtrennung sichtbar")
