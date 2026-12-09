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
		mesh_instance.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/unit_sphere_faceted.glb",
			"", Vector3.ONE * 0.28, false, false, true)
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
		var wr_b: WeakRef = weakref(body)
		var wr_o: WeakRef = weakref(owner_node) if owner_node != null else null
		var fuse_t := Timer.new()
		fuse_t.wait_time = explosive_fuse_sec
		fuse_t.one_shot = true
		fuse_t.autostart = true
		fuse_t.timeout.connect(func() -> void:
			var b: RigidBody3D = wr_b.get_ref() as RigidBody3D
			var o: Node = wr_o.get_ref() as Node if wr_o != null else null
			if b != null and is_instance_valid(b):
				TacticalGrenade.detonate(b, damage, grenade_kind, o))
		fuse_t.timeout.connect(fuse_t.queue_free)
		body.add_child(fuse_t)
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
	puff.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/smoke_puff_icosphere.glb",
		"", Vector3.ONE, false, false, true)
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
	var glb_path: String = "res://assets/props/berlin_details/toolgun.glb"
	if ResourceLoader.exists(glb_path):
		var ps: PackedScene = load(glb_path) as PackedScene
		if ps != null:
			var inst: Node3D = ps.instantiate() as Node3D
			if inst != null:
				inst.name = "ToolgunMesh"
				inst.scale = Vector3.ONE * 1.15
				root.add_child(inst)
				return root
	var fb_tool: Node3D = SharedMaterials.instantiate_glb(
		"res://assets/models/generated/props/toolgun_fallback.glb")
	if fb_tool != null:
		fb_tool.name = "ToolgunFallback"
		root.add_child(fb_tool)
	return root


static func execute_melee_hit(player: CharacterBody3D, camera: Camera3D,
		weapon: Dictionary, special_ability: Node) -> void:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = float(weapon.get("reach", 1.6)) + 0.20
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, camera.global_position - camera.global_transform.basis.z * 1.2)
	params.collision_mask = (1 << 2) | (1 << 5) | (1 << 1) | (1 << 3)
	params.collide_with_bodies = true
	params.collide_with_areas = true
	var hits: Array[Dictionary] = space.intersect_shape(params, 8)
	var hit_any: bool = false
	var hit_actor: bool = false
	var melee_mult: float = GameState.body_status.melee_damage_multiplier() if GameState.body_status != null else 1.0
	if special_ability != null and special_ability.has_method("damage_multiplier"):
		melee_mult *= float(special_ability.call("damage_multiplier", true))
	var aim_fwd: Vector3 = -camera.global_transform.basis.z
	var seen_actors: Dictionary = {}
	for hit: Dictionary in hits:
		var node: Object = hit.get("collider")
		if node == player or node == null:
			continue
		if node is Node and (node as Node).has_meta(&"destructible_glass"):
			var gp := (node as Node).get_meta(&"destructible_glass") as DestructibleGlassPane
			if gp != null:
				hit_any = true
				gp.damage_glass(float(weapon["damage"]) * melee_mult, (node as Node3D).global_position, aim_fwd)
				continue
		if node is Node and (node as Node).has_meta(&"vehicle_tire_idx"):
			var vds := (node as Node).get_meta(&"vehicle_damage_sys") as VehicleDamageSystem
			var widx: int = int((node as Node).get_meta(&"vehicle_tire_idx"))
			if vds != null:
				hit_any = true
				vds.damage_tire(widx, float(weapon["damage"]) * melee_mult, (node as Node3D).global_position, aim_fwd)
				continue
		var target_obj: Object = node
		var hit_bone: Variant = &""
		if not target_obj.has_method("apply_hit") and target_obj.has_meta(&"owner_actor"):
			var own: Variant = target_obj.get_meta(&"owner_actor")
			hit_bone = target_obj.get_meta(&"bone", &"")
			if own is Object and is_instance_valid(own) and (own as Object).has_method("apply_hit"):
				target_obj = own as Object
		if target_obj == player:
			continue
		if target_obj.has_method("apply_hit"):
			var tid: int = target_obj.get_instance_id()
			if seen_actors.has(tid):
				continue
			seen_actors[tid] = true
			hit_any = true
			if target_obj is HumanoidActor:
				hit_actor = true
			var hit_pos: Vector3 = (node as Node3D).global_position if node is Node3D else (target_obj as Node3D).global_position
			target_obj.call("apply_hit", {
				"damage": float(weapon["damage"]) * melee_mult,
				"position": hit_pos,
				"direction": aim_fwd,
				"source": StringName(weapon["id"]),
				"dismember": randf() < float(weapon["dismember_chance"]),
				"attacker": player,
				"bone": hit_bone,
			})
		elif node is RigidBody3D:
			hit_any = true
			(node as RigidBody3D).apply_central_impulse(aim_fwd * 90.0)
	if hit_any:
		AudioDirector.play_at(&"melee_hit_flesh" if hit_actor else &"flesh", player.global_position, 0.8, randf_range(0.94, 1.08))
		if hit_actor and special_ability != null and special_ability.has_method("add_energy"):
			special_ability.call("add_energy", 10.0)
		if hit_actor and has_police_witness_nearby(player, 22.0):
			GameState.report_crime_event(6.0, player.global_position)


static func has_police_witness_nearby(player: Node3D, radius: float) -> bool:
	var tree: SceneTree = player.get_tree() if player != null else null
	if tree == null:
		return false
	for cop: Node in tree.get_nodes_in_group(&"police_officers"):
		if cop is Node3D and is_instance_valid(cop):
			if (cop as Node3D).global_position.distance_to(player.global_position) <= radius:
				return true
	return false


static func repair_vehicle_with_cost(player: Node3D, current_vehicle: Node3D, hud: Node) -> bool:
	if current_vehicle == null or not (current_vehicle is VehicleController):
		return false
	var vc := current_vehicle as VehicleController
	if vc.vehicle_health >= 99.0 and not vc._is_wrecked and vc.get_blown_tire_count() <= 0:
		return false
	var used_scrap: bool = false
	if GameState.loot_inventory != null and GameState.loot_inventory.count_item("scrap_metal") > 0:
		used_scrap = GameState.loot_inventory.remove_item_amount("scrap_metal", 1)
	if not used_scrap and not GameState.try_spend(80):
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Reparatur kostet 1x Altmetall oder 80 EUR", 2.0)
		AudioDirector.play_ui(&"ui_error", 0.40)
		return false
	vc.repair_vehicle()
	GameState.record_stat("vehicles_repaired", 1)
	AudioDirector.play_ui(&"ui_confirm", 0.48)
	if hud != null and hud.has_method("show_toast"):
		hud.call("show_toast",
			"Fahrzeug repariert! (%s)" % ("1x Altmetall" if used_scrap else "80 EUR"), 2.2)
	return true


static func spawn_impact_mark(point: Vector3, normal: Vector3, collider: Object,
		fire_system: Node, spark_particles: CPUParticles3D) -> void:
	if fire_system != null and fire_system.has_method("ignite_near_world"):
		fire_system.call("ignite_near_world", point, 1.45)
	if collider is Node3D and (collider as Node3D).has_method("apply_hit"):
		return
	if normal.length_squared() < 0.01:
		return
	if GorePool.has_method("spawn_bullet_decal"):
		GorePool.call("spawn_bullet_decal", point, normal, randf_range(0.18, 0.28))
	else:
		GorePool.spawn_decal(point, normal, randf_range(0.09, 0.16),
			Color(0.62, 0.60, 0.56, 0.55))
	if spark_particles != null and spark_particles.is_inside_tree():
		spark_particles.global_position = point + normal.normalized() * 0.04
		spark_particles.direction = normal.normalized()
		spark_particles.emitting = true
		spark_particles.restart()


static func execute_drive_by_fire(player: Node, vehicle: Node3D, shoot_ray: RayCast3D,
		camera: Camera3D, hud: Node) -> Dictionary:
	var weapon: Dictionary = GameState.current_weapon()
	var wid: String = String(weapon.get("id", "fists"))
	if wid == "sandbox_tool":
		var sb: Variant = player.get("sandbox_tool")
		if sb != null and sb.has_method("primary_fire"):
			player.call("play_action", "shoot_recoil", 0.22)
			sb.call("primary_fire")
			return {"fired": true, "cooldown": 0.16, "kind": wid}
		return {"fired": false}
	if bool(weapon.get("melee", false)) or wid == "lasso":
		if hud != null and hud.has_method("show_toast"):
			hud.call("show_toast", "Drive-By: Schusswaffe / Granate mit [Mausrad] waehlen", 1.5)
		return {"fired": false, "cooldown": 0.35}
	if not GameState.consume_ammo(wid, 1):
		AudioDirector.play_at(&"dry_fire", player.global_position, 0.48, randf_range(0.96, 1.04))
		return {"fired": false, "cooldown": 0.25}
	# Zuerst eigene Seitenscheibe/Windschutzscheibe durchbrechen, wenn intakt
	var cam_fwd: Vector3 = -camera.global_transform.basis.z if camera != null else -vehicle.global_transform.basis.z
	var vb: Basis = vehicle.global_transform.basis
	var side_dot: float = cam_fwd.dot(vb.x)
	var fwd_dot: float = cam_fwd.dot(-vb.z)
	var added_exceptions: Array[CollisionObject3D] = []
	if vehicle is VehicleController:
		var vc := vehicle as VehicleController
		if shoot_ray != null:
			shoot_ray.add_exception(vc)
			added_exceptions.append(vc)
		if shoot_ray != null and vc.damage_system != null:
			for hb: Area3D in vc.damage_system.get_tire_hitboxes():
				if hb != null and is_instance_valid(hb):
					shoot_ray.add_exception(hb)
					added_exceptions.append(hb)
		if vc.interior != null:
			var broke_exit: bool = false
			for gp: DestructibleGlassPane in vc.interior.get_glass_panes():
				if gp == null or not is_instance_valid(gp):
					continue
				if not broke_exit and not gp.is_broken():
					var nm: String = gp.name
					var match_pane: bool = (fwd_dot > 0.65 and nm == "Windshield") \
						or (fwd_dot < -0.65 and nm == "RearWindow") \
						or (side_dot <= 0.0 and nm == "LeftWindow") \
						or (side_dot > 0.0 and nm == "RightWindow")
					if match_pane:
						gp.shatter(gp.global_position, cam_fwd)
						broke_exit = true
				if shoot_ray != null and gp._hit_area != null and is_instance_valid(gp._hit_area):
					shoot_ray.add_exception(gp._hit_area)
					added_exceptions.append(gp._hit_area)
	if wid == "grenade" or wid == "launcher":
		player.call("_throw_or_launch_weapon", weapon)
	else:
		player.call("play_action", "shoot_recoil", 0.24)
		player.call("_trigger_muzzle_flash")
		player.call("_execute_firearm_shot", weapon)
	if shoot_ray != null:
		for exc: CollisionObject3D in added_exceptions:
			if is_instance_valid(exc):
				shoot_ray.remove_exception(exc)
	return {"fired": true, "cooldown": float(weapon.get("cooldown", 0.28)), "kind": wid}


static func apply_player_hit_zone(info: Dictionary, armor: float, player_y: float) -> void:
	if GameState.body_status == null:
		return
	var raw_dmg: float = float(info.get("damage", 10.0))
	var hit_pos: Vector3 = info.get("position", Vector3(0.0, player_y + 1.0, 0.0))
	var rel_y: float = hit_pos.y - player_y
	var zone: String = "torso"
	if rel_y > 1.45:
		zone = "head"
	elif rel_y < 0.78:
		zone = "leg"
	elif rel_y > 1.05:
		zone = "arm"
	GameState.body_status.apply_hit_zone(zone, raw_dmg, armor)


static var _tracer_mesh: BoxMesh = null
static var _tracer_mat: StandardMaterial3D = null
static var _tracer_sil_mat: StandardMaterial3D = null


static func spawn_bullet_tracer(owner_node: Node3D, from: Vector3, to: Vector3,
		is_silenced: bool = false) -> void:
	if owner_node == null or not owner_node.is_inside_tree():
		return
	var dist: float = from.distance_to(to)
	if dist < 0.35:
		return
	var host: Node = owner_node.get_parent() if owner_node.get_parent() != null else owner_node
	if _tracer_mesh == null:
		_tracer_mesh = BoxMesh.new()
		_tracer_mesh.size = Vector3(0.015, 0.015, 1.0)
	if _tracer_mat == null:
		_tracer_mat = _make_tracer_mat(Color(1.0, 0.88, 0.46), Color(1.0, 0.78, 0.28), 3.6)
	if _tracer_sil_mat == null:
		_tracer_sil_mat = _make_tracer_mat(Color(0.70, 0.92, 1.0), Color(0.55, 0.86, 1.0), 2.4)
	var mi := MeshInstance3D.new()
	mi.name = "BulletTracer"
	mi.mesh = _tracer_mesh
	mi.material_override = _tracer_sil_mat if is_silenced else _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = (from + to) * 0.5
	var dir_v: Vector3 = (to - from).normalized()
	var up_v: Vector3 = Vector3.RIGHT if absf(dir_v.dot(Vector3.UP)) > 0.98 else Vector3.UP
	mi.look_at(to, up_v)
	mi.scale = Vector3(1.0, 1.0, clampf(dist, 0.4, 95.0))
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale:x", 0.05, 0.065)
	tw.parallel().tween_property(mi, "scale:y", 0.05, 0.065)
	tw.tween_callback(mi.queue_free)
static func _make_tracer_mat(col: Color, emit: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

