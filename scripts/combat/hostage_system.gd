class_name HostageSystem
extends Node
## GTA-inspiriertes Geiselnahme- & Polizei-Standoff-System.
##
## Features:
##  * Packt einen nahen NPC von hinten/nah als menschlichen Schutzschild (`[O]`).
##  * Synchronisiert Spieler- und Geisel-Pose (`hostage_taker_hold` + `hostage_victim_shield`),
##    Blickrichtung und Laufbewegung im Verbund.
##  * Panikwelle fuer Zeugen im Umfeld & automatischer Standoff-Abstand der Polizei.
##  * Fängt feindliche Frontalschuesse auf die Geisel ab (`intercept_incoming_shot`).
##  * Sauberes Befreien, K.O.-Schlagen/Wegstossen oder Exekutieren.

signal hostage_taken(victim: Node)
signal hostage_released(victim: Node, knocked_out: bool)
signal hostage_executed(victim: Node)

const GRAB_RANGE: float = 2.4
const WITNESS_PANIC_RADIUS: float = 20.0
const SHIELD_OFFSET_FWD: float = 0.56
const SHIELD_OFFSET_RIGHT: float = 0.16

var player: Node3D = null
var active_hostage: HumanoidActor = null
var standoff_aggravated: bool = false
var _panic_timer: float = 0.0
var _standoff_shout_timer: float = 0.0


func setup(p: Node3D) -> void:
	player = p


func is_holding_hostage() -> bool:
	return active_hostage != null and is_instance_valid(active_hostage) and not active_hostage.dead


func get_interact_prompt() -> String:
	if not is_holding_hostage():
		return ""
	var state_txt: String = "POLIZEI-STANDOFF" if not standoff_aggravated else "FEUER FREI!"
	return "[O] Geisel freilassen | [U] Wegstossen | %s" % state_txt


func try_toggle_hostage() -> bool:
	if is_holding_hostage():
		release_hostage(false)
		return true
	return try_grab_nearest_hostage()


func try_grab_nearest_hostage() -> bool:
	if player == null or not player.is_inside_tree():
		return false
	var w3d: World3D = player.get_world_3d()
	if w3d == null:
		return false
	var space := w3d.direct_space_state
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var params := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = GRAB_RANGE
	params.shape = sph
	params.transform = Transform3D(Basis.IDENTITY, player.global_position + fwd * 0.9 + Vector3.UP)
	params.collision_mask = 1 << 2
	params.collide_with_bodies = true
	var best: HumanoidActor = null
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
	return grab_hostage(best)


func grab_hostage(victim: HumanoidActor) -> bool:
	if victim == null or not is_instance_valid(victim) or victim.dead:
		return false
	if is_holding_hostage():
		release_hostage(false)
	active_hostage = victim
	standoff_aggravated = false
	_panic_timer = 0.0
	_standoff_shout_timer = 1.5
	victim.set_meta(&"hostage_of", player)
	victim.clear_nav_direction()
	victim.is_panicked = true
	if victim.behavior != null:
		victim.behavior.play_action("hostage_victim_shield", 999.0, true)
	if victim.has_method("speak_simlish"):
		victim.call("speak_simlish", "hostage", 2.4)
	if player != null and player.has_method("play_action"):
		player.call("play_action", "hostage_taker_hold", 999.0)
	AudioDirector.play_at(&"hostage_grab", victim.global_position, 0.72, randf_range(0.96, 1.05))
	AudioDirector.play_at(&"police_standoff", victim.global_position, 0.55, 1.0)
	_trigger_witness_panic()
	GameState.report_crime_event(22.0, player.global_position if player != null else victim.global_position)
	GameState.report_side_contract("hostage", 1)
	hostage_taken.emit(victim)
	return true


func release_hostage(knock_out: bool = false) -> void:
	if active_hostage == null or not is_instance_valid(active_hostage):
		active_hostage = null
		return
	var v: HumanoidActor = active_hostage
	active_hostage = null
	standoff_aggravated = false
	v.remove_meta(&"hostage_of")
	if v.behavior != null:
		v.behavior.stop_action(true)
	if player != null and player.has_method("play_action"):
		player.call("play_action", "holster_weapon", 0.35)
	if not v.dead:
		v.is_panicked = true
		if knock_out and player != null:
			var fwd: Vector3 = -player.global_transform.basis.z
			v.stun(2.4, fwd)
			v.apply_hit({
				"damage": 22.0,
				"position": v.global_position + Vector3.UP,
				"direction": fwd,
				"impulse": 34.0,
				"source": &"fists",
				"attacker": player,
			})
		elif player != null:
			var away: Vector3 = (v.global_position - player.global_position).normalized()
			v.set_nav_direction(away, 1.45)
	hostage_released.emit(v, knock_out)


func execute_hostage() -> bool:
	if not is_holding_hostage():
		return false
	var v: HumanoidActor = active_hostage
	active_hostage = null
	standoff_aggravated = true
	v.remove_meta(&"hostage_of")
	if v.behavior != null:
		v.behavior.stop_action(true)
	var fwd: Vector3 = -player.global_transform.basis.z if player != null else Vector3.FORWARD
	AudioDirector.play_at(&"gunshot_pistol", v.global_position + Vector3.UP * 1.4, 0.85, 0.96)
	v.apply_hit({
		"damage": maxf(v.health + 50.0, 200.0),
		"position": v.global_position + Vector3.UP * 1.55,
		"direction": fwd,
		"impulse": 30.0,
		"source": &"pistol",
		"dismember": false,
		"attacker": player,
	})
	GameState.escalate_wanted(2)
	if player != null and player.has_method("play_action"):
		player.call("play_action", "shoot_recoil", 0.45)
	hostage_executed.emit(v)
	return true


func notify_player_aggression() -> void:
	if is_holding_hostage():
		standoff_aggravated = true


func intercept_incoming_shot(info: Dictionary) -> Dictionary:
	var out: Dictionary = info.duplicate()
	if not is_holding_hostage() or player == null:
		return out
	var src: String = String(info.get("source", ""))
	if not (src in ["police", "pistol", "shotgun", "smg", "rifle", "gang", "faction"]):
		return out
	var dir: Vector3 = info.get("direction", Vector3.ZERO) as Vector3
	var player_fwd: Vector3 = -player.global_transform.basis.z
	player_fwd.y = 0.0
	var front_dot: float = (-dir).normalized().dot(player_fwd.normalized())
	var hit_shield: bool = front_dot > 0.45 or (front_dot > 0.10 and randf() < 0.72)
	if hit_shield:
		var v: HumanoidActor = active_hostage
		v.apply_hit({
			"damage": float(info.get("damage", 15.0)) * 0.90,
			"position": v.global_position + Vector3.UP * 1.15,
			"direction": dir,
			"source": StringName(src),
			"attacker": info.get("attacker", null),
		})
		if v.dead:
			release_hostage(false)
		out["damage"] = 0.0
		out["shielded_by_hostage"] = true
	return out


func _physics_process(delta: float) -> void:
	if active_hostage == null:
		return
	if not is_holding_hostage() or player == null or not is_instance_valid(player):
		release_hostage(false)
		return
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right: Vector3 = Vector3(fwd.z, 0.0, -fwd.x)
	var target_pos: Vector3 = player.global_position + fwd * SHIELD_OFFSET_FWD + right * SHIELD_OFFSET_RIGHT
	active_hostage.global_position = active_hostage.global_position.lerp(target_pos, minf(delta * 18.0, 1.0))
	active_hostage.rotation.y = player.rotation.y
	if player.has_method("play_action") and String(player.get("_player_action")) != "hostage_taker_hold":
		player.call("play_action", "hostage_taker_hold", 1.5)
	_panic_timer += delta
	if _panic_timer >= 1.8:
		_panic_timer = 0.0
		_trigger_witness_panic()
		if randf() < 0.55 and active_hostage.has_method("speak_simlish"):
			active_hostage.call("speak_simlish", "hostage", 2.0)
	_standoff_shout_timer -= delta
	if _standoff_shout_timer <= 0.0:
		_standoff_shout_timer = 3.6
		_shout_police_standoff()


func _trigger_witness_panic() -> void:
	if player == null or not player.is_inside_tree():
		return
	var tree: SceneTree = player.get_tree()
	if tree == null:
		return
	var ppos: Vector3 = player.global_position
	var r2: float = WITNESS_PANIC_RADIUS * WITNESS_PANIC_RADIUS
	for ped_v: Variant in tree.get_nodes_in_group(&"pedestrians"):
		var ped := ped_v as HumanoidActor
		if ped == null or not is_instance_valid(ped) or ped == active_hostage or ped.dead:
			continue
		if ped.global_position.distance_squared_to(ppos) <= r2:
			ped.is_panicked = true
			var away: Vector3 = (ped.global_position - ppos)
			away.y = 0.0
			if away.length_squared() > 0.01:
				ped.set_nav_direction(away.normalized(), 1.65)


func _shout_police_standoff() -> void:
	if player == null or not player.is_inside_tree():
		return
	var tree: SceneTree = player.get_tree()
	if tree == null:
		return
	for cop_v: Variant in tree.get_nodes_in_group(&"police_officers"):
		var cop := cop_v as HumanoidActor
		if cop == null or not is_instance_valid(cop) or cop.dead:
			continue
		if cop.global_position.distance_to(player.global_position) < 26.0:
			if cop.has_method("speak_simlish"):
				cop.call("speak_simlish", "police", 2.2)
			return
