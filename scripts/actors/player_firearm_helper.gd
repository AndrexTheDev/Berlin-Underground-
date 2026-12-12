class_name PlayerFirearmHelper
extends RefCounted
## Isoliert den Hitscan-Schussablauf; `PlayerController` behaelt seine Fassade.

const PlayerCombatHelper = preload("res://scripts/actors/player_combat_helper.gd")


static func execute_shot(player: PlayerController, weapon: Dictionary) -> void:
	if player.hostage_system != null:
		player.hostage_system.notify_player_aggression()
	var weapon_id: String = String(weapon["id"])
	var sound_key: StringName = &"gunshot_pistol"
	var has_sil: bool = player.workbench != null and String(player.workbench.mounted.get(weapon_id, {}).get("muzzle", "")) == "muzzle_suppressor"
	if has_sil or float(weapon.get("noise_radius", 60.0)) <= 18.0:
		sound_key = &"gunshot_silenced"
	else:
		match weapon_id:
			"shotgun":
				sound_key = &"gunshot_shotgun"
			"smg":
				sound_key = &"gunshot_smg"
			"rifle":
				sound_key = &"gunshot_rifle"
			"sniper":
				sound_key = &"gunshot_sniper"
			"launcher":
				sound_key = &"gunshot_rocket"
			"grenade":
				sound_key = &"explosion"
	AudioDirector.play_at(sound_key, player.camera.global_position, 0.9, randf_range(0.94, 1.06))
	var loud: bool = float(weapon.get("noise_radius", 60.0)) > 0.5
	if loud:
		var wanted_before: int = GameState.wanted_level
		GameState.report_crime_event(14.0, player.global_position)
		if GameState.wanted_level <= wanted_before:
			GameState.escalate_wanted(1)
	player._shoot_ray.force_raycast_update()
	var muzzle_p: Vector3 = player._muzzle_mesh.global_position if player._muzzle_mesh != null else player.camera.global_position
	var aim_fwd: Vector3 = (-player._shoot_ray.global_transform.basis.z).normalized()
	var end_p: Vector3 = player._shoot_ray.get_collision_point() if player._shoot_ray.is_colliding() else (muzzle_p + aim_fwd * 52.0)
	PlayerCombatHelper.spawn_bullet_tracer(player, muzzle_p, end_p, has_sil)
	if not player._shoot_ray.is_colliding():
		return
	var point: Vector3 = player._shoot_ray.get_collision_point()
	var collider: Object = player._shoot_ray.get_collider()
	var dir: Vector3 = (player._shoot_ray.global_transform.basis.z * -1.0).normalized()
	var aim_err: float = GameState.body_status.aim_spread_rad() if GameState.body_status != null else 0.0
	if aim_err > 0.0005:
		dir = (dir + Vector3(
			randf_range(-aim_err, aim_err),
			randf_range(-aim_err, aim_err),
			randf_range(-aim_err, aim_err))).normalized()
	var damage: float = float(weapon["damage"]) * (player.special_ability.damage_multiplier(false) if player.special_ability != null else 1.0)
	if collider != null and collider.has_meta(&"destructible_glass"):
		var gp := collider.get_meta(&"destructible_glass") as DestructibleGlassPane
		if gp != null:
			gp.damage_glass(damage, point, dir)
			if gp.state == DestructibleGlassPane.State.SHATTERED:
				player._shoot_ray.force_raycast_update()
				if not player._shoot_ray.is_colliding():
					return
				point = player._shoot_ray.get_collision_point()
				collider = player._shoot_ray.get_collider()
			else:
				return
	if collider != null and collider.has_meta(&"vehicle_tire_idx"):
		var vds := collider.get_meta(&"vehicle_damage_sys") as VehicleDamageSystem
		var widx: int = int(collider.get_meta(&"vehicle_tire_idx"))
		if vds != null:
			vds.damage_tire(widx, damage, point, dir)
			GameState.report_crime_event(6.0, point)
			return
	if not (collider is Area3D):
		player._spawn_impact_mark(point, player._shoot_ray.get_collision_normal(), collider)
	var hit_target: Object = collider
	var hit_bone: Variant = &""
	if hit_target != null and not hit_target.has_method("apply_hit") and hit_target.has_meta(&"owner_actor"):
		var own: Variant = hit_target.get_meta(&"owner_actor")
		hit_bone = hit_target.get_meta(&"bone", &"")
		if own is Object and is_instance_valid(own) and (own as Object).has_method("apply_hit"):
			hit_target = own as Object
	if hit_target != null and hit_target.has_method("apply_hit"):
		var shots: int = 6 if weapon_id == "shotgun" else 1
		if player.special_ability != null:
			player.special_ability.add_energy(10.0)
		for s in shots:
			var spread_dir: Vector3 = dir
			if shots > 1:
				spread_dir = (dir + Vector3(randf_range(-0.06, 0.06), randf_range(-0.06, 0.06), randf_range(-0.06, 0.06))).normalized()
			hit_target.call("apply_hit", {
				"damage": damage / float(shots),
				"position": point,
				"direction": spread_dir,
				"source": StringName(weapon_id),
				"dismember": randf() < float(weapon["dismember_chance"]),
				"attacker": player,
				"bone": hit_bone,
			})
	elif collider != null and collider.has_meta(&"apply_hit_proxy"):
		(collider.get_meta(&"apply_hit_proxy") as Callable).call()
	elif collider is RigidBody3D:
		(collider as RigidBody3D).apply_impulse(dir * float(weapon["damage"]) * 0.6, point - (collider as Node3D).global_position)
