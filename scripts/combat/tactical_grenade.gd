class_name TacticalGrenade
extends RefCounted
## Ausfuehrung der Granat-Detonationen (Splitter, Blendgranate, Nebelgranate),
## extrahiert aus `player_controller.gd`, damit der Spieler-Controller kompakt bleibt.


static func glb_path_for(grenade_kind: String) -> String:
	match grenade_kind:
		"flash":
			return "res://assets/weapons/grenadeFlash.glb"
		"smoke":
			return "res://assets/weapons/grenadeSmoke.glb"
		_:
			return "res://assets/weapons/grenade.glb"


static func detonate(body: RigidBody3D, damage: float, grenade_kind: String,
		attacker: Node3D) -> void:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree():
		return
	var pos: Vector3 = body.global_position
	var world: World3D = body.get_world_3d()
	var host: Node = body.get_parent()
	body.queue_free()
	if grenade_kind == "flash":
		_spawn_flashbang_fx(pos, host)
	elif grenade_kind == "smoke":
		_spawn_smoke_fx(pos, host)
		return
	else:
		_spawn_frag_fx(pos, host)
		GameState.report_crime_event(22.0, pos)
	if world == null:
		return
	_apply_blast(world, pos, damage, grenade_kind, attacker)


static func _spawn_flashbang_fx(pos: Vector3, host: Node) -> void:
	AudioDirector.play_at(&"flashbang", pos, 1.0, randf_range(0.96, 1.04))
	AudioDirector.play_at(&"taser_zap", pos, 0.45, 1.18)
	if host == null:
		return
	var flash_l := OmniLight3D.new()
	flash_l.light_color = Color(0.95, 0.98, 1.0)
	flash_l.light_energy = 14.0
	flash_l.omni_range = 18.0
	host.add_child(flash_l)
	flash_l.global_position = pos + Vector3(0.0, 0.6, 0.0)
	var tree := host.get_tree()
	if tree != null:
		tree.create_timer(0.32).timeout.connect(flash_l.queue_free)


static func _spawn_smoke_fx(pos: Vector3, host: Node) -> void:
	AudioDirector.play_at(&"smoke_hiss", pos, 0.90, randf_range(0.92, 1.08))
	if GameState.heat != null:
		GameState.heat.cool_down_in_safehouse(0.45)
	if host == null:
		return
	var smoke := CPUParticles3D.new()
	smoke.amount = 28
	smoke.lifetime = 3.2
	smoke.gravity = Vector3(0.0, 0.45, 0.0)
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 2.4
	var qm := QuadMesh.new()
	qm.size = Vector2(1.8, 1.8)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.55, 0.58, 0.62, 0.58)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = smat
	smoke.mesh = qm
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(smoke)
	smoke.global_position = pos + Vector3(0.0, 0.4, 0.0)
	var tree := host.get_tree()
	if tree != null:
		tree.create_timer(8.0).timeout.connect(smoke.queue_free)


static func _spawn_frag_fx(pos: Vector3, host: Node) -> void:
	AudioDirector.play_at(&"explosion", pos, 1.0, randf_range(0.92, 1.08))
	GorePool.spawn_blood_burst(pos, Vector3.UP, 2.0)
	GorePool.spawn_decal(pos + Vector3(0.0, 0.25, 0.0), Vector3.UP, 2.4, Color(0.14, 0.12, 0.10))
	if host == null:
		return
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.58, 0.16)
	flash.light_energy = 7.5
	flash.omni_range = 10.5
	host.add_child(flash)
	flash.global_position = pos + Vector3(0.0, 0.4, 0.0)
	var tree := host.get_tree()
	if tree != null:
		tree.create_timer(0.18).timeout.connect(flash.queue_free)


static func _apply_blast(world: World3D, pos: Vector3, damage: float,
		grenade_kind: String, attacker: Node3D) -> void:
	var space := world.direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	var radius: float = 11.5 if grenade_kind == "flash" else 7.5
	sphere.radius = radius
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, pos)
	params.collision_mask = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4)
	params.collide_with_bodies = true
	for hit: Dictionary in space.intersect_shape(params, 24):
		var obj: Object = hit.get("collider")
		if obj == null or not (obj is Node3D):
			continue
		var node: Node3D = obj as Node3D
		if grenade_kind == "flash":
			if node != attacker and node.has_method("apply_hit"):
				if node.has_method("stun"):
					node.call("stun", 3.6, (node.global_position - pos).normalized())
				node.call("apply_hit", {
					"damage": 14.0,
					"position": node.global_position,
					"direction": (node.global_position - pos).normalized(),
					"source": &"flashbang",
					"dismember": false,
					"attacker": attacker,
				})
			continue
		var dist: float = pos.distance_to(node.global_position)
		var falloff: float = clampf(1.0 - dist / radius, 0.20, 1.0)
		var push: Vector3 = (node.global_position - pos + Vector3(0.0, 0.4, 0.0)).normalized()
		if node.has_method("apply_hit"):
			node.call("apply_hit", {
				"damage": damage * falloff,
				"position": node.global_position,
				"direction": push,
				"source": &"grenade",
				"dismember": falloff > 0.55,
				"attacker": attacker,
			})
		elif node is RigidBody3D:
			(node as RigidBody3D).apply_central_impulse(push * 180.0 * falloff)
