class_name PlayerParkourSystem
extends Node
## Kontext-Parkour, Motorhauben-Rutschen (`hood_slide`), Hechtsprung (`dive_forward`),
## Kampfrollen (`dodge_roll_left`/`dodge_roll_right`/`backflip_stunt`),
## Durchbruch-Tritt (`kick_door` / Scheibenschlag `window_smash_elbow`) und
## Waffen-Inspektion / Emotes fuer `PlayerController`.

signal parkour_triggered(action_id: String)

var player: CharacterBody3D = null
var _slide_timer: float = 0.0
var _slide_velocity: Vector3 = Vector3.ZERO
var _exempt_vehicle: Node3D = null
var _exempt_timer: float = 0.0
var _emote_idx: int = 0

const EMOTE_CYCLE: Array[String] = [
	"celebrate_pump",
	"salute_kiez",
	"gang_sign_flash",
	"wipe_brow",
	"stretch_neck",
	"hands_on_hips",
	"arms_crossed_wait",
]


func setup(owner_player: CharacterBody3D) -> void:
	player = owner_player


func is_sliding_over_hood() -> bool:
	return _slide_timer > 0.0


func tick(delta: float) -> void:
	if _exempt_timer > 0.0:
		_exempt_timer = maxf(0.0, _exempt_timer - delta)
		if _exempt_timer <= 0.0 and _exempt_vehicle != null and is_instance_valid(_exempt_vehicle) and player != null:
			player.remove_collision_exception_with(_exempt_vehicle)
			_exempt_vehicle = null
	if _slide_timer > 0.0 and player != null:
		_slide_timer = maxf(0.0, _slide_timer - delta)
		player.velocity.x = _slide_velocity.x
		player.velocity.z = _slide_velocity.z


func try_contextual_jump_parkour(forward_dir: Vector3, wants_sprint: bool) -> bool:
	if player == null or not player.is_on_floor():
		return false
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	if space == null:
		return false
	var fwd: Vector3 = forward_dir.normalized() if forward_dir.length_squared() > 0.01 \
		else (-player.global_transform.basis.z * Vector3(1, 0, 1)).normalized()

	# 1. Suche nach Auto direkt voraus (Motorhauben-Rutschen!)
	var car_query := PhysicsRayQueryParameters3D.create(
		player.global_position + Vector3(0.0, 0.72, 0.0),
		player.global_position + Vector3(0.0, 0.72, 0.0) + fwd * 2.5,
		1 << 4
	)
	car_query.collide_with_bodies = true
	var car_hit: Dictionary = space.intersect_ray(car_query)
	if not car_hit.is_empty():
		var col: Object = car_hit.get("collider")
		if col is VehicleController or col is Node3D:
			return trigger_hood_slide(col as Node3D, fwd)

	# 2. Wenn im Sprint vor niedrigem Hindernis (Mauer/Gelaender), Parkour-Vault!
	if wants_sprint:
		var low_q := PhysicsRayQueryParameters3D.create(
			player.global_position + Vector3(0.0, 0.55, 0.0),
			player.global_position + Vector3(0.0, 0.55, 0.0) + fwd * 1.45,
			(1 << 0) | (1 << 1)
		)
		var high_q := PhysicsRayQueryParameters3D.create(
			player.global_position + Vector3(0.0, 1.55, 0.0),
			player.global_position + Vector3(0.0, 1.55, 0.0) + fwd * 1.45,
			(1 << 0) | (1 << 1)
		)
		var low_hit: Dictionary = space.intersect_ray(low_q)
		var high_hit: Dictionary = space.intersect_ray(high_q)
		if not low_hit.is_empty() and high_hit.is_empty():
			return trigger_parkour_vault(fwd)
	return false


func trigger_hood_slide(vehicle: Node3D = null, dir_override: Vector3 = Vector3.ZERO) -> bool:
	if player == null:
		return false
	var fwd: Vector3 = dir_override.normalized() if dir_override.length_squared() > 0.01 \
		else (-player.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
	if vehicle != null and is_instance_valid(vehicle):
		player.add_collision_exception_with(vehicle)
		_exempt_vehicle = vehicle
		_exempt_timer = 0.75
	_slide_timer = 0.58
	_slide_velocity = fwd * 10.6
	player.velocity = fwd * 10.6 + Vector3(0.0, 5.8, 0.0)
	if player.has_method("play_action"):
		player.call("play_action", "hood_slide", 0.72)
	if player.is_inside_tree():
		AudioDirector.play_at(&"hood_slide", player.global_position, 0.65, randf_range(0.94, 1.06))
	parkour_triggered.emit("hood_slide")
	return true


func trigger_parkour_vault(dir_override: Vector3 = Vector3.ZERO) -> bool:
	if player == null:
		return false
	var fwd: Vector3 = dir_override.normalized() if dir_override.length_squared() > 0.01 \
		else (-player.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
	_slide_timer = 0.42
	_slide_velocity = fwd * 8.4
	player.velocity = fwd * 8.4 + Vector3(0.0, 6.2, 0.0)
	if player.has_method("play_action"):
		player.call("play_action", "parkour_vault", 0.75)
	if player.is_inside_tree():
		AudioDirector.play_at(&"parkour_vault", player.global_position, 0.60, randf_range(0.95, 1.08))
	parkour_triggered.emit("parkour_vault")
	return true


func trigger_dive_or_roll(input_dir: Vector2, wants_sprint: bool) -> String:
	if player == null or not player.is_on_floor():
		return ""
	var basis: Basis = player.global_transform.basis
	var fwd: Vector3 = (-basis.z * Vector3(1, 0, 1)).normalized()
	var right: Vector3 = (basis.x * Vector3(1, 0, 1)).normalized()
	var action_id: String = "dodge_roll_right"
	var vel: Vector3 = right * 9.0 + Vector3(0.0, 2.5, 0.0)

	if wants_sprint and input_dir.y < -0.2:
		action_id = "dive_forward"
		vel = fwd * 11.4 + Vector3(0.0, 4.6, 0.0)
		_slide_timer = 0.48
		_slide_velocity = fwd * 11.4
	elif input_dir.y > 0.4:
		action_id = "backflip_stunt"
		vel = -fwd * 6.8 + Vector3(0.0, 7.2, 0.0)
	elif input_dir.x < -0.3:
		action_id = "dodge_roll_left"
		vel = -right * 9.0 + Vector3(0.0, 2.4, 0.0)
	elif input_dir.x > 0.3:
		action_id = "dodge_roll_right"
		vel = right * 9.0 + Vector3(0.0, 2.4, 0.0)
	else:
		action_id = "sprint_slide"
		vel = fwd * 10.2 + Vector3(0.0, 1.6, 0.0)
		_slide_timer = 0.45
		_slide_velocity = fwd * 10.2

	player.velocity = vel
	if player.has_method("play_action"):
		player.call("play_action", action_id, 0.78)
	if player.is_inside_tree():
		AudioDirector.play_at(&"dive_whoosh", player.global_position, 0.62, randf_range(0.92, 1.08))
	parkour_triggered.emit(action_id)
	return action_id


func trigger_breach_kick_or_smash(cam: Camera3D) -> String:
	if player == null or cam == null:
		return ""
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var dir: Vector3 = -cam.global_transform.basis.z
	var origin: Vector3 = player.global_position + Vector3(0.0, 1.22, 0.0)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 2.5,
		(1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5))
	q.collide_with_areas = true
	q.exclude = [player.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	var action_id: String = "kick_door"

	if not hit.is_empty():
		var col: Object = hit.get("collider")
		var hit_pos: Vector3 = hit.get("position", origin + dir * 2.0) as Vector3
		if col is Node and (col as Node).has_meta(&"destructible_glass"):
			var gp := (col as Node).get_meta(&"destructible_glass") as DestructibleGlassPane
			if gp != null:
				gp.damage_glass(55.0, hit_pos, dir)
				action_id = "window_smash_elbow"
		elif col is Node and (col as Node).has_meta(&"vehicle_tire_idx"):
			var vds := (col as Node).get_meta(&"vehicle_damage_sys") as VehicleDamageSystem
			var widx: int = int((col as Node).get_meta(&"vehicle_tire_idx"))
			if vds != null:
				vds.damage_tire(widx, 42.0, hit_pos, dir)
				action_id = "tire_slash_crouch"
		elif col != null and col.has_method("apply_hit"):
			col.call("apply_hit", {
				"damage": 45.0,
				"position": hit_pos,
				"direction": dir,
				"source": &"melee_kick",
				"attacker": player,
				"impulse": 16.0,
			})
		elif col is RigidBody3D:
			(col as RigidBody3D).apply_central_impulse(dir * 38.0 + Vector3(0.0, 8.0, 0.0))

	if player.has_method("play_action"):
		player.call("play_action", action_id, 0.62)
	if player.is_inside_tree():
		AudioDirector.play_at(&"kick_breach", player.global_position, 0.68, randf_range(0.92, 1.06))
	parkour_triggered.emit(action_id)
	return action_id


func trigger_inspect_or_emote(weapon_id: String) -> String:
	if player == null:
		return ""
	var action_id: String = ""
	if weapon_id != "fists" and not weapon_id.is_empty():
		action_id = "check_mags" if weapon_id in ["rifle", "smg", "shotgun", "sniper"] else "weapon_inspect"
	else:
		action_id = EMOTE_CYCLE[_emote_idx % EMOTE_CYCLE.size()]
		_emote_idx = (_emote_idx + 1) % EMOTE_CYCLE.size()
	if player.has_method("play_action"):
		player.call("play_action", action_id, 1.75)
	parkour_triggered.emit(action_id)
	return action_id
