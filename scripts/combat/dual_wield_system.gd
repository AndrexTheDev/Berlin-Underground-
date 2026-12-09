class_name DualWieldSystem
extends Node
## Beidhaendiges Waffen-System (frei kombinierbare Links/Rechts-Kombos aus
## allen Waffen inkl. Nahkampf, Schusswaffen, Granaten, Raketenwerfer & Lasso).

const OFFHAND_MODEL_OFFSET := Vector3(-0.22, -0.20, -0.42)

var player: Node3D = null
var holder: Node3D = null
var _muzzle_light: OmniLight3D = null
var _muzzle_mesh: MeshInstance3D = null
var _muzzle_timer: float = 0.0
var cooldown: float = 0.0


func setup(p: Node3D, cam: Camera3D) -> void:
	player = p
	if cam == null:
		return
	holder = Node3D.new()
	holder.name = "OffhandWeaponHolder"
	cam.add_child(holder)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "OffhandMuzzleLight"
	_muzzle_light.light_color = Color(1.0, 0.78, 0.36)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 8.0
	_muzzle_light.shadow_enabled = false
	_muzzle_light.position = OFFHAND_MODEL_OFFSET + Vector3(0.0, 0.06, -0.35)
	cam.add_child(_muzzle_light)

	_muzzle_mesh = MeshInstance3D.new()
	_muzzle_mesh.name = "OffhandMuzzleStar"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.86, 0.42, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.74, 0.28)
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	_muzzle_mesh.mesh = quad
	_muzzle_mesh.position = OFFHAND_MODEL_OFFSET + Vector3(0.0, 0.06, -0.35)
	_muzzle_mesh.visible = false
	cam.add_child(_muzzle_mesh)


func tick(delta: float) -> void:
	if cooldown > 0.0:
		cooldown = maxf(cooldown - delta, 0.0)
	if _muzzle_timer > 0.0:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0:
			if _muzzle_light != null:
				_muzzle_light.light_energy = 0.0
			if _muzzle_mesh != null:
				_muzzle_mesh.visible = false


func has_offhand() -> bool:
	return not GameState.current_offhand_weapon().is_empty()


func refresh_model() -> void:
	if holder == null:
		return
	for child: Node in holder.get_children():
		holder.remove_child(child)
		child.queue_free()
	var w: Dictionary = GameState.current_offhand_weapon()
	if w.is_empty():
		return
	var wid: String = String(w.get("id", ""))
	var model: Node3D = null
	if bool(w.get("melee", false)):
		var combo: Variant = w.get("combo_of", null)
		if combo is Array and (combo as Array).size() == 2 and player != null and player.has_method("_build_combo_model"):
			model = player.call("_build_combo_model", String((combo as Array)[0]), String((combo as Array)[1])) as Node3D
		elif player != null and player.has_method("_build_simple_melee"):
			model = player.call("_build_simple_melee", wid) as Node3D
		else:
			model = WeaponBuilder.build_melee_part({"id": "part_" + wid, "role": "head"})
	else:
		var wb: Variant = player.get("workbench") if player != null else null
		var has_sil: bool = false
		var cmp_stk: bool = false
		if wb != null:
			var tbl: Dictionary = wb.mounted.get(wid, {})
			has_sil = String(tbl.get("muzzle", "")) == "muzzle_suppressor"
			cmp_stk = String(tbl.get("stock", "")) == "stock_folding"
		var tier: int = int(GameState.weapon_tiers.get(wid, 0))
		model = WeaponBuilder.build_firearm(wid, has_sil, tier, cmp_stk)
	if model == null:
		return
	AssetStyleHarmonizer.harmonize_tree(model, float(GraphicsSettings.current().get("style_strength", 0.75)))
	holder.add_child(model)
	model.position = OFFHAND_MODEL_OFFSET
	model.rotation = Vector3(0.0, PI, 0.0)


func trigger_muzzle_flash() -> void:
	_muzzle_timer = 0.055
	if _muzzle_light != null:
		_muzzle_light.light_energy = 4.2
	if _muzzle_mesh != null:
		_muzzle_mesh.visible = true
		_muzzle_mesh.rotation.z = randf() * TAU


func fire_offhand() -> bool:
	if cooldown > 0.0 or player == null:
		return false
	var w: Dictionary = GameState.current_offhand_weapon()
	if w.is_empty():
		return false
	var wid: String = String(w.get("id", ""))
	var ok: bool = true
	if wid == "lasso":
		cooldown = float(w.get("cooldown", 0.45))
		if player.has_method("_use_lasso_action"):
			player.call("_use_lasso_action")
	elif not GameState.consume_ammo(wid, 1):
		AudioDirector.play_at(&"melee_swing", player.global_position, 0.3, 0.7)
		ok = false
	elif bool(w.get("melee", false)):
		cooldown = float(w.get("cooldown", 0.32))
		AudioDirector.play_at(&"melee_swing", player.global_position, 0.6, 1.05)
		if player.has_method("_melee_hit"):
			player.call("_melee_hit", w)
	elif wid == "grenade" or wid == "launcher":
		cooldown = float(w.get("cooldown", 0.32))
		if player.has_method("_throw_or_launch_weapon"):
			player.call("_throw_or_launch_weapon", w)
	else:
		cooldown = float(w.get("cooldown", 0.32))
		trigger_muzzle_flash()
		if player.has_method("_execute_firearm_shot"):
			player.call("_execute_firearm_shot", w)
	return ok


func handle_input(p: Node, delta: float, lasso: LassoSystem, hud_node: Node) -> void:
	tick(delta)
	if Input.is_action_just_pressed("cycle_offhand"):
		GameState.cycle_offhand(1)
	if Input.is_action_just_pressed("dual_menu") and hud_node != null and hud_node.has_method("toggle_dual_wield_menu"):
		hud_node.call("toggle_dual_wield_menu")
	var cur_w: Dictionary = GameState.current_weapon()
	var is_lasso: bool = String(cur_w.get("id", "")) == "lasso"
	if lasso != null:
		if lasso.is_dragging() and Input.is_action_pressed("alt_fire"):
			lasso.reel_in(delta * 4.2)
		if is_lasso and lasso.has_tethers() and Input.is_action_pressed("reload"):
			lasso.reel_all_tethers(delta)
		if Input.is_action_just_pressed("ignite_fuel") and (lasso.is_active() or lasso.has_tethers()):
			lasso.release_lasso()
		if is_lasso and Input.is_action_just_pressed("cycle_fuel"):
			var tm: bool = lasso.toggle_tether_mode()
			if hud_node != null and hud_node.has_method("show_toast"):
				hud_node.call("show_toast",
					"Lasso: 2-Punkt-Seil (A->B)" if tm else "Lasso: Klassischer Wurf", 1.8)
	if Input.is_action_just_pressed("alt_fire"):
		if String(cur_w.get("id", "")) == "sandbox_tool" and p != null:
			var st: Variant = p.get("sandbox_tool")
			if st is GmodSandboxTool:
				var sres: Dictionary = (st as GmodSandboxTool).secondary_fire()
				if bool(sres.get("ok", false)) and hud_node != null and hud_node.has_method("show_toast"):
					hud_node.call("show_toast", (st as GmodSandboxTool).get_hud_status(), 1.8)
				return
		if is_lasso and lasso != null and not lasso.is_dragging():
			var tres: Dictionary = lasso.shoot_tether_point()
			if bool(tres.get("ok", false)) and hud_node != null and hud_node.has_method("show_toast"):
				if String(tres.get("step", "")) == "point_a":
					hud_node.call("show_toast", "Seilpunkt A gesetzt — [RMB] Ziel B wählen!", 1.8)
				else:
					hud_node.call("show_toast", "2-Punkt-Seil befestigt! ([R] Einziehen · [H] Lösen)", 2.0)
			return
		if not GameState.current_offhand_weapon().is_empty():
			fire_offhand()
		elif lasso == null or not lasso.is_dragging():
			if not bool(cur_w.get("melee", false)):
				if p != null and p.has_method("_throw_at_aim"):
					p.call("_throw_at_aim")


static func trigger_rocket_blast(world_node: Node3D, center: Vector3, attacker: Node3D,
		damage: float, fire_sys: FireSystem = null) -> void:
	if world_node == null:
		return
	AudioDirector.play_at(&"explosion", center, 0.95, randf_range(0.9, 1.05))
	GorePool.spawn_decal(center, Vector3.UP, 1.8, Color(0.14, 0.13, 0.12, 0.78))
	if fire_sys != null:
		fire_sys.ignite_near_world(center, 2.8)
	var space: PhysicsDirectSpaceState3D = world_node.get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 5.2
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5)
	params.collide_with_bodies = true
	for hit: Dictionary in space.intersect_shape(params, 16):
		var obj: Object = hit.get("collider")
		if obj == null or obj == attacker:
			continue
		if obj.has_method("apply_hit"):
			var target_pos: Vector3 = (obj as Node3D).global_position
			var dist: float = center.distance_to(target_pos)
			var falloff: float = clampf(1.0 - dist / 5.5, 0.2, 1.0)
			obj.call("apply_hit", {
				"damage": damage * falloff,
				"position": target_pos,
				"direction": (target_pos - center).normalized(),
				"source": &"explosion",
				"dismember": falloff > 0.45,
				"attacker": attacker,
			})
		elif obj is RigidBody3D:
			var rb := obj as RigidBody3D
			rb.apply_central_impulse((rb.global_position - center).normalized() * 320.0 + Vector3.UP * 140.0)
	GameState.report_crime_event(24.0, center)

