class_name PlayerCombatHelper
extends RefCounted
## Ausgelagerter Waffen-ViewModel-Bau & ballistischer Granatenwurf fuer
## `PlayerController` (haelt `player_controller.gd` deutlich unter 1350 Z.).


static func rebuild_view_model(weapon_holder: Node3D, workbench: Workbench,
		view_offset: Vector3) -> void:
	if weapon_holder == null:
		return
	for child: Node in weapon_holder.get_children():
		weapon_holder.remove_child(child)
		child.queue_free()
	var weapon: Dictionary = GameState.current_weapon()
	var id: String = String(weapon.get("id", ""))
	var model: Node3D = null
	if bool(weapon.get("melee", false)):
		var combo: Variant = weapon.get("combo_of", null)
		if combo is Array and (combo as Array).size() == 2:
			model = build_combo_model(workbench, String((combo as Array)[0]), String((combo as Array)[1]))
		else:
			model = build_simple_melee(workbench, id)
	else:
		var has_silencer: bool = false
		var compact_stock: bool = false
		if workbench != null:
			var tbl: Dictionary = workbench.mounted.get(id, {})
			has_silencer = String(tbl.get("muzzle", "")) == "muzzle_suppressor"
			compact_stock = String(tbl.get("stock", "")) == "stock_folding"
		var tier: int = int(GameState.weapon_tiers.get(id, 0))
		model = WeaponBuilder.build_firearm(id, has_silencer, tier, compact_stock)
		attach_mounted(workbench, model, id, WeaponBuilder.uses_built_in_silencer(id, has_silencer, tier))
	weapon_holder.add_child(model)
	model.position = view_offset
	model.rotation = Vector3(0.0, PI, 0.0)


static func attach_mounted(workbench: Workbench, model: Node3D,
		weapon_id: String, skip_muzzle_silencer: bool = false) -> void:
	if workbench == null:
		return
	for entry: Dictionary in workbench.attachment_data(weapon_id):
		var att_id: String = String(entry.get("id", ""))
		if skip_muzzle_silencer and att_id == "muzzle_suppressor":
			continue
		var slot: String = String(entry.get("slot", ""))
		var marker: Node3D = model.get_node_or_null(
			NodePath("Socket_%s" % slot.capitalize())) as Node3D
		if marker == null:
			continue
		marker.add_child(WeaponBuilder.build_attachment(att_id))


static func build_combo_model(workbench: Workbench, handle_id: String,
		head_id: String) -> Node3D:
	if workbench == null:
		return WeaponBuilder.build_melee_part({"id": handle_id, "role": "handle"})
	var handle: Dictionary = workbench.database.part(handle_id)
	var head: Dictionary = workbench.database.part(head_id)
	if handle.is_empty() or head.is_empty():
		return WeaponBuilder.build_melee_part({"id": handle_id, "role": "handle"})
	return WeaponBuilder.build_combo(handle, head)


static func build_simple_melee(workbench: Workbench, weapon_id: String) -> Node3D:
	var map := {
		"machete": "part_machete",
		"shovel": "part_broom",
		"pipe": "part_pipe",
		"bottle": "part_bottle",
		"lasso": "part_lasso",
		"knife": "part_knife",
		"fists": "",
	}
	var part_id: String = String(map.get(weapon_id, ""))
	if weapon_id == "sandbox_tool":
		return _build_toolgun_viewmodel()
	if part_id.is_empty():
		var dummy := Node3D.new()
		dummy.name = "Fists"
		return dummy
	if workbench != null:
		var part: Dictionary = workbench.database.part(part_id)
		if not part.is_empty():
			return WeaponBuilder.build_melee_part(part)
	return WeaponBuilder.build_melee_part({"id": part_id, "role": "head"})


static func hurl_body(owner_node: Node3D, from: Vector3, target: Vector3,
		explosive_fuse_sec: float = 0.0, damage: float = 140.0,
		grenade_kind: String = "frag") -> bool:
	var flat: Vector3 = Vector3(target.x - from.x, 0.0, target.z - from.z)
	var distance: float = flat.length()
	if distance < 0.3:
		flat = Vector3(0.0, 0.0, -1.0)
		distance = 1.0
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var horizontal: Vector3 = flat.normalized()
	var body := RigidBody3D.new()
	body.mass = 0.8
	body.gravity_scale = 1.0
	var shape := SphereShape3D.new()
	shape.radius = 0.14
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var hat_grenade: bool = false
	var g_path: String = TacticalGrenade.glb_path_for(grenade_kind)
	if ResourceLoader.exists(g_path):
		var ps: PackedScene = load(g_path) as PackedScene
		if ps != null:
			var gnode: Node3D = ps.instantiate() as Node3D
			if gnode != null:
				gnode.scale = Vector3.ONE * 1.8
				gnode.position = Vector3(0.0, -0.12, 0.0)
				body.add_child(gnode)
				hat_grenade = true
	if not hat_grenade:
		var mesh_instance := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.14
		sphere.height = 0.28
		mesh_instance.mesh = sphere
		body.add_child(mesh_instance)
	body.collision_layer = 1 << 4
	body.collision_mask = (1 << 0) | (1 << 1) | (1 << 2)
	var host: Node = owner_node.get_parent() if owner_node.get_parent() != null else owner_node
	host.add_child(body)
	body.global_position = from
	var flight_time: float = clampf(0.45 + distance / 26.0, 0.45, 2.0)
	var dy: float = target.y - from.y
	var vx: float = distance / flight_time
	var vy: float = (dy + 0.5 * maxf(gravity, 1.0) * flight_time * flight_time) / flight_time
	body.linear_velocity = horizontal * vx + Vector3.UP * vy
	body.angular_velocity = Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5),
		randf_range(-1.5, 1.5))
	if explosive_fuse_sec > 0.0 and body.is_inside_tree():
		var tree: SceneTree = body.get_tree()
		if tree != null:
			tree.create_timer(explosive_fuse_sec).timeout.connect(
				func() -> void: TacticalGrenade.detonate(body, damage, grenade_kind, owner_node))
	return true


static func on_substance_consumed(player: Node3D, res: Dictionary) -> void:
	if player == null or not is_instance_valid(player):
		return
	var anim: String = String(res.get("anim", ""))
	if not anim.is_empty() and player.has_method("play_action"):
		player.call("play_action", anim, 1.55)
	var pos: Vector3 = player.global_position + Vector3(0.0, 1.5, 0.0)
	var snd: String = String(res.get("sound", ""))
	if not snd.is_empty():
		AudioDirector.play_at(StringName(snd), pos, 0.58, randf_range(0.95, 1.06))
	var inh: String = String(res.get("inhale_sound", ""))
	var cough_ch: float = float(res.get("cough_chance", 0.0))
	var smoke: bool = bool(res.get("smoke_puff", false))
	var wr_p: WeakRef = weakref(player)
	if not inh.is_empty():
		var t_inh := Timer.new()
		t_inh.wait_time = 0.32
		t_inh.one_shot = true
		t_inh.autostart = true
		t_inh.timeout.connect(func() -> void:
			var p: Node3D = wr_p.get_ref() as Node3D
			if p != null and is_instance_valid(p):
				AudioDirector.play_at(StringName(inh), p.global_position + Vector3.UP * 1.5, 0.50, randf_range(0.94, 1.06)))
		t_inh.timeout.connect(t_inh.queue_free)
		player.add_child(t_inh)
	if smoke:
		var t_smk := Timer.new()
		t_smk.wait_time = 0.55
		t_smk.one_shot = true
		t_smk.autostart = true
		t_smk.timeout.connect(func() -> void:
			var p: Node3D = wr_p.get_ref() as Node3D
			if p != null and is_instance_valid(p):
				_spawn_smoke_puff(p))
		t_smk.timeout.connect(t_smk.queue_free)
		player.add_child(t_smk)
	if cough_ch > 0.0 and randf() < cough_ch:
		var t_cgh := Timer.new()
		t_cgh.wait_time = 0.95
		t_cgh.one_shot = true
		t_cgh.autostart = true
		t_cgh.timeout.connect(func() -> void:
			var p: Node3D = wr_p.get_ref() as Node3D
			if p != null and is_instance_valid(p):
				AudioDirector.play_at(&"cough", p.global_position + Vector3.UP * 1.5, 0.55, randf_range(0.92, 1.08)))
		t_cgh.timeout.connect(t_cgh.queue_free)
		player.add_child(t_cgh)


static func _spawn_smoke_puff(player: Node3D) -> void:
	var host: Node = player.get_parent() if player.get_parent() != null else player
	var puff := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.16
	sph.height = 0.32
	sph.radial_segments = 8
	sph.rings = 4
	puff.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.84, 0.86, 0.88, 0.42)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material_override = mat
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(puff)
	var fwd: Vector3 = -player.global_transform.basis.z
	puff.global_position = player.global_position + Vector3(0.0, 1.58, 0.0) + fwd * 0.35
	var tw: Tween = puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "global_position", puff.global_position + fwd * 0.45 + Vector3(0.0, 0.65, 0.0), 1.25)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.4, 1.25)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.25)
	tw.set_parallel(false)
	tw.tween_callback(puff.queue_free)


static func _build_toolgun_viewmodel() -> Node3D:
	var root := Node3D.new()
	root.name = "ToolgunViewModel"
	var body_m := StandardMaterial3D.new()
	body_m.albedo_color = Color(0.22, 0.25, 0.30)
	body_m.metallic = 0.65
	body_m.roughness = 0.35
	var glow_m := StandardMaterial3D.new()
	glow_m.albedo_color = Color(0.24, 0.85, 1.0)
	glow_m.emission_enabled = true
	glow_m.emission = Color(0.18, 0.82, 1.0)
	glow_m.emission_energy_multiplier = 2.6

	var chassis := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.08, 0.11, 0.34)
	chassis.mesh = cbox
	chassis.material_override = body_m
	chassis.position = Vector3(0.0, 0.0, 0.05)
	root.add_child(chassis)

	var core := MeshInstance3D.new()
	var csph := SphereMesh.new()
	csph.radius = 0.042
	csph.height = 0.084
	core.mesh = csph
	core.material_override = glow_m
	core.position = Vector3(0.0, 0.02, 0.21)
	root.add_child(core)

	for idx: int in 3:
		var ang: float = float(idx) * TAU / 3.0
		var prong := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.016, 0.016, 0.12)
		prong.mesh = pbox
		prong.material_override = glow_m
		prong.position = Vector3(cos(ang) * 0.045, sin(ang) * 0.045 + 0.015, 0.26)
		root.add_child(prong)
	return root

