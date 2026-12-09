class_name MeleeCombatSystem
extends Node
## GTA-6-inspiriertes Nahkampf-, Kombo-, Block/Konter-, Clinch- & Wurf-System.
##
## Features:
##  * 3-Schlag-Kombo (Jab -> Hook -> Finisher) + Sprint-/Heavy-Schlag
##  * Blocken (`block_guard`) & Perfektes Parieren mit Gegenstoß-Stun (`parry`)
##  * Ausweichrolle (`dodge_roll_left` / `dodge_roll_right`) mit kurzen I-Frames
##  * Clinch / Griff (`grappled_actor`) mit Schulterwurf / Stoß gegen Waende & NPCs
##  * Ballistischer Wurf von Flasche/Messer/Rohr/Schaufel mit Glas-Splittern

signal combo_landed(step: int, damage: float)
signal parry_triggered(attacker: Node)
signal grapple_started(victim: Node)
signal grapple_thrown(victim: Node)

const COMBO_WINDOW: float = 0.95
const PARRY_WINDOW: float = 0.28
const COUNTER_BONUS_SEC: float = 1.25
const DODGE_INVULN_SEC: float = 0.36
const GRAPPLE_RANGE: float = 2.25

var player: Node3D = null
var camera: Camera3D = null

var combo_step: int = 0
var _combo_timer: float = 0.0
var blocking: bool = false
var _parry_timer: float = 0.0
var counter_timer: float = 0.0
var dodge_invuln: float = 0.0
var _dodge_cooldown: float = 0.0
var grappled_actor: Node3D = null
var _grapple_timer: float = 0.0


func setup(p: Node3D, cam: Camera3D) -> void:
	player = p
	camera = cam


func _physics_process(delta: float) -> void:
	if _combo_timer > 0.0:
		_combo_timer = maxf(0.0, _combo_timer - delta)
		if _combo_timer <= 0.0:
			combo_step = 0
	if _parry_timer > 0.0:
		_parry_timer = maxf(0.0, _parry_timer - delta)
	if counter_timer > 0.0:
		counter_timer = maxf(0.0, counter_timer - delta)
	if dodge_invuln > 0.0:
		dodge_invuln = maxf(0.0, dodge_invuln - delta)
	if _dodge_cooldown > 0.0:
		_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	if grappled_actor != null:
		_tick_grapple(delta)


func set_blocking(enabled: bool) -> void:
	if enabled == blocking:
		return
	blocking = enabled
	if enabled:
		_parry_timer = PARRY_WINDOW
		if player != null and player.has_method("play_action"):
			player.call("play_action", "block_guard", 0.35)


func absorb_incoming_hit(info: Dictionary) -> Dictionary:
	var out: Dictionary = info.duplicate()
	if dodge_invuln > 0.0:
		out["damage"] = 0.0
		out["evaded"] = true
		return out
	var src: String = String(info.get("source", ""))
	var is_melee: bool = src in ["fists", "machete", "shovel", "bottle", "pipe", "melee", "faction", "animal"]
	if not blocking or not is_melee:
		return out
	var raw_dmg: float = float(info.get("damage", 0.0))
	var pos: Vector3 = player.global_position + Vector3.UP if player != null else Vector3.ZERO
	if _parry_timer > 0.0:
		out["damage"] = raw_dmg * 0.10
		out["parried"] = true
		counter_timer = COUNTER_BONUS_SEC
		AudioDirector.play_at(&"melee_counter", pos, 0.72, randf_range(0.96, 1.06))
		var attacker: Object = info.get("attacker", null)
		if attacker != null and is_instance_valid(attacker) and attacker.has_method("stun"):
			var away: Vector3 = ((attacker as Node3D).global_position - pos).normalized()
			attacker.call("stun", 1.5, away)
		parry_triggered.emit(attacker as Node)
	else:
		out["damage"] = raw_dmg * 0.30
		out["blocked"] = true
		AudioDirector.play_at(&"melee_block", pos, 0.62, randf_range(0.92, 1.08))
	return out


func try_dodge(move_dir: Vector3) -> bool:
	if player == null or _dodge_cooldown > 0.0:
		return false
	if GameState.body_status != null and GameState.body_status.stamina < 12.0:
		return false
	if GameState.body_status != null:
		GameState.body_status.stamina = maxf(0.0, GameState.body_status.stamina - 12.0)
	dodge_invuln = DODGE_INVULN_SEC
	_dodge_cooldown = 0.65
	var side_dir: Vector3 = move_dir
	if side_dir.length_squared() < 0.05:
		side_dir = -player.global_transform.basis.x
	side_dir.y = 0.0
	side_dir = side_dir.normalized()
	if player is CharacterBody3D:
		var cb := player as CharacterBody3D
		cb.velocity.x += side_dir.x * 8.5
		cb.velocity.z += side_dir.z * 8.5
	var right_dot: float = side_dir.dot(player.global_transform.basis.x)
	var anim: String = "dodge_roll_right" if right_dot >= 0.0 else "dodge_roll_left"
	if player.has_method("play_action"):
		player.call("play_action", anim, 0.62)
	AudioDirector.play_at(&"melee_swing", player.global_position, 0.45, 1.25)
	return true


func perform_attack(weapon: Dictionary, is_heavy: bool = false) -> float:
	if player == null or not player.is_inside_tree():
		return 0.38
	if grappled_actor != null and is_instance_valid(grappled_actor):
		shove_grappled()
		return 0.48
	set_blocking(false)
	var weapon_id: String = String(weapon.get("id", "fists"))
	var step: int = 2 if is_heavy else combo_step
	var anim: String = "melee_jab"
	var dmg_mult: float = 1.0
	var impulse_pow: float = 20.0
	var cd: float = float(weapon.get("cooldown", 0.36))
	if is_heavy or step == 2:
		anim = "melee_combo_finish" if weapon_id == "fists" else "melee_heavy_swing"
		dmg_mult = 1.65
		impulse_pow = 48.0
		cd *= 1.18
	elif step == 1:
		anim = "melee_hook"
		dmg_mult = 1.25
		impulse_pow = 30.0
		cd *= 0.92
	else:
		anim = "melee_jab" if weapon_id in ["fists", "knife", "bottle"] else "melee_heavy_swing"
		dmg_mult = 1.0
		impulse_pow = 20.0
	if counter_timer > 0.0:
		dmg_mult *= 1.45
		impulse_pow += 18.0
		counter_timer = 0.0
	if GameState.body_status != null:
		var cost: float = 11.0 if step == 2 else 6.0
		GameState.body_status.stamina = maxf(0.0, GameState.body_status.stamina - cost)
		dmg_mult *= GameState.body_status.melee_damage_multiplier()
	if player.has_method("play_action"):
		player.call("play_action", anim, 0.52 if step == 2 else 0.44)
	var m_snd: StringName = &"knife_slash" if weapon_id in ["machete", "knife"] else &"melee_swing"
	AudioDirector.play_at(m_snd, player.global_position, 0.62, randf_range(0.94, 1.12))

	_execute_melee_sphere(weapon, dmg_mult, impulse_pow, step >= 2 or is_heavy)
	combo_step = 0 if step >= 2 else step + 1
	_combo_timer = COMBO_WINDOW
	return cd


func _execute_melee_sphere(weapon: Dictionary, dmg_mult: float,
		impulse_pow: float, force_stun: bool) -> void:
	var w3d: World3D = player.get_world_3d()
	if w3d == null:
		return
	var space := w3d.direct_space_state
	var aim_pos: Vector3 = camera.global_position if camera != null else (player.global_position + Vector3.UP * 1.4)
	var aim_fwd: Vector3 = -camera.global_transform.basis.z if camera != null else -player.global_transform.basis.z
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = float(weapon.get("reach", 1.65)) + (0.35 if force_stun else 0.20)
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, aim_pos + aim_fwd * 1.15)
	params.collision_mask = (1 << 2) | (1 << 5) | (1 << 1) | (1 << 3)
	params.collide_with_bodies = true
	params.collide_with_areas = true
	var hits: Array[Dictionary] = space.intersect_shape(params, 8)
	var hit_any: bool = false
	var hit_actor: bool = false
	var dmg: float = float(weapon.get("damage", 12.0)) * dmg_mult
	var sa: Variant = player.get("special_ability")
	if sa != null and sa.has_method("damage_multiplier"):
		dmg *= float(sa.call("damage_multiplier", true))
	for hit: Dictionary in hits:
		var node: Object = hit.get("collider")
		if node == player or node == null:
			continue
		if node is Node and (node as Node).has_meta(&"destructible_glass"):
			var gp := (node as Node).get_meta(&"destructible_glass") as DestructibleGlassPane
			if gp != null:
				hit_any = true
				gp.damage_glass(dmg, (node as Node3D).global_position, aim_fwd)
				continue
		if node is Node and (node as Node).has_meta(&"vehicle_tire_idx"):
			var vds := (node as Node).get_meta(&"vehicle_damage_sys") as VehicleDamageSystem
			var widx: int = int((node as Node).get_meta(&"vehicle_tire_idx"))
			if vds != null:
				hit_any = true
				vds.damage_tire(widx, dmg, (node as Node3D).global_position, aim_fwd)
				continue
		if node.has_method("apply_hit"):
			hit_any = true
			if node is HumanoidActor:
				hit_actor = true
			node.call("apply_hit", {
				"damage": dmg,
				"position": (node as Node3D).global_position + Vector3.UP * 1.0,
				"direction": aim_fwd,
				"impulse": impulse_pow,
				"source": StringName(String(weapon.get("id", "fists"))),
				"dismember": randf() < float(weapon.get("dismember_chance", 0.0)),
				"attacker": player,
			})
			if force_stun and node.has_method("stun"):
				node.call("stun", 1.6, aim_fwd)
		elif node is RigidBody3D:
			hit_any = true
			(node as RigidBody3D).apply_central_impulse(aim_fwd * (90.0 + impulse_pow * 1.8))
	if hit_any:
		AudioDirector.play_at(&"melee_hit_flesh" if hit_actor else &"flesh",
			player.global_position, 0.82, randf_range(0.92, 1.08))
		combo_landed.emit(combo_step, dmg)
		if hit_actor and force_stun:
			GameState.report_side_contract("melee_ko", 1)
		if hit_actor and sa != null and sa.has_method("add_energy"):
			sa.call("add_energy", 12.0)
		if hit_actor:
			GameState.report_crime_event(6.0, player.global_position)


func try_grapple_or_shove() -> bool:
	if player == null or not player.is_inside_tree():
		return false
	if grappled_actor != null and is_instance_valid(grappled_actor):
		return shove_grappled()
	var w3d: World3D = player.get_world_3d()
	if w3d == null:
		return false
	var space := w3d.direct_space_state
	var fwd: Vector3 = -camera.global_transform.basis.z if camera != null else -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var params := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = GRAPPLE_RANGE
	params.shape = sph
	params.transform = Transform3D(Basis.IDENTITY, player.global_position + fwd * 1.1 + Vector3.UP)
	params.collision_mask = 1 << 2
	params.collide_with_bodies = true
	var best: Node3D = null
	var best_d: float = INF
	for hit: Dictionary in space.intersect_shape(params, 8):
		var obj: Object = hit.get("collider")
		if obj == player or not (obj is HumanoidActor):
			continue
		var act := obj as HumanoidActor
		if act.dead:
			continue
		var d: float = player.global_position.distance_to(act.global_position)
		if d < best_d:
			best_d = d
			best = act
	if best == null:
		return false
	grappled_actor = best
	_grapple_timer = 4.0
	if best is HumanoidActor:
		var ha := best as HumanoidActor
		ha.set_meta(&"grappled_by", player)
		if ha.behavior != null:
			ha.behavior.play_action("grappled_victim", 4.0, true)
	if player.has_method("play_action"):
		player.call("play_action", "grapple_hold", 4.0)
	AudioDirector.play_at(&"grapple_grab", best.global_position, 0.70, randf_range(0.95, 1.05))
	grapple_started.emit(best)
	return true


func shove_grappled() -> bool:
	if grappled_actor == null or not is_instance_valid(grappled_actor):
		grappled_actor = null
		return false
	var victim: Node3D = grappled_actor
	grappled_actor = null
	_grapple_timer = 0.0
	var fwd: Vector3 = -camera.global_transform.basis.z if camera != null else -player.global_transform.basis.z
	fwd.y = 0.22
	fwd = fwd.normalized()
	if victim is HumanoidActor:
		var ha := victim as HumanoidActor
		ha.remove_meta(&"grappled_by")
		if ha.behavior != null:
			ha.behavior.stop_action(true)
		ha.apply_hit({
			"damage": 28.0,
			"position": ha.global_position + Vector3.UP * 1.1,
			"direction": fwd,
			"impulse": 55.0,
			"source": &"fists",
			"dismember": false,
			"attacker": player,
		})
		ha.stun(2.0, fwd)
	if player != null and player.has_method("play_action"):
		player.call("play_action", "melee_combo_finish", 0.55)
	AudioDirector.play_at(&"melee_hit_flesh", victim.global_position, 0.85, 0.90)
	grapple_thrown.emit(victim)
	return true


func release_grapple() -> void:
	if grappled_actor != null and is_instance_valid(grappled_actor) and grappled_actor is HumanoidActor:
		var ha := grappled_actor as HumanoidActor
		ha.remove_meta(&"grappled_by")
		if ha.behavior != null:
			ha.behavior.stop_action(true)
	grappled_actor = null
	_grapple_timer = 0.0


func _tick_grapple(delta: float) -> void:
	if not is_instance_valid(grappled_actor) or (grappled_actor is HumanoidActor and (grappled_actor as HumanoidActor).dead):
		release_grapple()
		return
	_grapple_timer -= delta
	if _grapple_timer <= 0.0:
		release_grapple()
		return
	if player == null:
		return
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	grappled_actor.global_position = grappled_actor.global_position.lerp(
		player.global_position + fwd * 1.05, minf(delta * 12.0, 1.0))


func throw_melee_weapon(weapon: Dictionary) -> bool:
	if player == null or not player.is_inside_tree() or camera == null:
		return false
	var wid: String = String(weapon.get("id", "bottle"))
	if not (wid in ["bottle", "knife", "pipe", "machete", "shovel"]):
		return false
	var part_id: String = {
		"bottle": "part_bottle",
		"knife": "part_knife",
		"pipe": "part_pipe",
		"machete": "part_machete",
		"shovel": "part_broom",
	}[wid]
	var prop := PhysicsProp3D.new()
	prop.prop_id = StringName(wid)
	prop.material_hint = &"glass" if wid == "bottle" else &"metal"
	prop.mass = 1.1 if wid == "bottle" else 2.2
	prop.set_meta(&"thrown_by", player)
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.16
	cs.shape = sph
	prop.add_child(cs)
	var mesh_node: Node3D = WeaponBuilder.build_melee_part({"id": part_id, "role": "head"})
	if mesh_node != null:
		prop.add_child(mesh_node)
	var fwd: Vector3 = -camera.global_transform.basis.z
	var host: Node = player.get_parent() if player.get_parent() != null else player
	host.add_child(prop)
	prop.global_position = camera.global_position + fwd * 0.75
	prop.launch(fwd * (prop.mass * 24.0) + Vector3.UP * (prop.mass * 3.5))
	var wr_prop: WeakRef = weakref(prop)
	var wr_player: WeakRef = weakref(player)
	prop.body_entered.connect(func(other: Node) -> void:
		var p_node: RigidBody3D = wr_prop.get_ref() as RigidBody3D
		var pl_node: Node = wr_player.get_ref() as Node
		if other == pl_node or p_node == null or not is_instance_valid(p_node):
			return
		var smash_pos: Vector3 = p_node.global_position
		if wid == "bottle":
			AudioDirector.play_at(&"bottle_smash", smash_pos, 0.85, randf_range(0.94, 1.08))
			if other != null and other.has_method("apply_hit"):
				other.call("apply_hit", {
					"damage": 38.0, "position": smash_pos, "direction": fwd,
					"impulse": 36.0, "source": &"bottle", "dismember": false, "attacker": pl_node,
				})
				if other.has_method("stun"):
					other.call("stun", 1.8, fwd)
			p_node.queue_free()
		elif other != null and other.has_method("apply_hit"):
			other.call("apply_hit", {
				"damage": float(weapon.get("damage", 42.0)) * 1.15,
				"position": smash_pos, "direction": fwd,
				"impulse": 42.0, "source": StringName(wid),
				"dismember": randf() < float(weapon.get("dismember_chance", 0.25)),
				"attacker": pl_node,
			})
	, CONNECT_ONE_SHOT)
	if player.has_method("play_action"):
		player.call("play_action", "throw_overhand", 0.55)
	AudioDirector.play_at(&"grenade_throw", camera.global_position, 0.65, 1.15)
	var lifetime := Timer.new()
	lifetime.wait_time = 8.0
	lifetime.one_shot = true
	lifetime.autostart = true
	lifetime.timeout.connect(prop.queue_free)
	prop.add_child(lifetime)
	return true
