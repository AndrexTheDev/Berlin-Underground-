class_name HumanoidDeathHelper
extends RefCounted
## Ausgelagerte Todes-Choreografie und Ragdoll-Impulse fuer `HumanoidActor`.


static func die(actor: HumanoidActor, direction: Vector3 = Vector3.UP, info: Dictionary = {}) -> void:
	if actor.dead:
		return
	actor.dead = true
	actor.health = 0.0
	actor._blood_pool_spawned = false
	if actor.capsule != null:
		actor.capsule.disabled = true
	actor.collision_layer = 0
	actor.collision_mask = 0
	actor.velocity = Vector3.ZERO
	actor._set_collision_disabled_recursive(actor)

	var impulse_val: float = float(info.get("impulse", 26.0))
	var src: StringName = StringName(info.get("source", &"unknown"))
	var bone: StringName = actor._nearest_bone_to_position(info.get("position", actor.global_position))
	var instant_blast: bool = impulse_val >= 95.0 or actor.detached.has(HumanoidActor.BONE_HEAD) \
		or src in [&"shotgun", &"grenade", &"explosion"]

	if actor.modell != null:
		actor.modell.stoppe_clip()
		if actor.modell.face != null:
			actor.modell.face.trigger_pain(0.5, direction)
			actor.modell.face.set_dead(true)
	if actor.behavior != null:
		actor.behavior.on_actor_dead()

	# Schwere Brust-/Rueckentreffer bei Explosion/Schrotflinte legen Rippen & Eingeweide frei
	if src in [&"shotgun", &"grenade", &"explosion"] and not actor.detached.has(HumanoidActor.BONE_CHEST):
		actor._ensure_torso_wound(bone if bone == HumanoidActor.BONE_SPINE else HumanoidActor.BONE_CHEST)
		actor._spawn_extra_gib(&"organ", actor.global_position + Vector3.UP * 1.1, direction)

	actor._bleed_timers[bone] = maxf(float(actor._bleed_timers.get(bone, 0.0)), 14.0)

	if instant_blast:
		actor._start_death_ragdoll(direction, info, true)
	else:
		actor._death_anim_active = true
		actor._death_anim_t = 0.0
		actor._death_anim_duration = 0.34
		actor._death_hit_dir = direction.normalized() if direction.length_squared() > 0.001 else Vector3.BACK
		actor._death_hit_info = info.duplicate()
		var fwd: Vector3 = -actor.global_transform.basis.z
		actor._death_anim_kind = DeathAnimations.pick_for_hit(bone, actor._death_hit_dir, fwd)
		actor._death_anim_spin = -1.0 if randf() < 0.5 else 1.0

	if not instant_blast:
		AudioDirector.play_at(&"npc_die", actor.global_position, 0.52, randf_range(0.92, 1.08))
	if actor._last_attacker != null and is_instance_valid(actor._last_attacker) and actor._last_attacker.is_in_group(&"player"):
		GameState.record_stat("enemies_defeated", 1)
	if actor.is_police:
		GameState.escalate_wanted(2)
	else:
		GameState.escalate_wanted(1)
	actor.died.emit(actor)


static func tick_death_anim(actor: HumanoidActor, delta: float) -> void:
	if not actor._death_anim_active:
		return
	actor._death_anim_t += delta
	var t: float = clampf(actor._death_anim_t / maxf(actor._death_anim_duration, 0.01), 0.0, 1.0)
	actor._apply_pose(DeathAnimations.pose(actor._death_anim_kind as DeathAnimations.Kind, t, actor._death_anim_spin))
	# Taumel-Schritt waehrend der kurzen Sterbe-Choreografie
	var slide := Vector3(actor._death_hit_dir.x, 0.0, actor._death_hit_dir.z)
	if slide.length_squared() > 0.001:
		actor.global_position += slide.normalized() * delta * 0.9 * (1.0 - t)
	if randf() < 0.35:
		GorePool.spawn_blood_burst(actor.bone_world_position(HumanoidActor.BONE_CHEST), actor._death_hit_dir + Vector3.UP * 0.4, 0.9)
	if t >= 1.0:
		actor._death_anim_active = false
		actor._start_death_ragdoll(actor._death_hit_dir, actor._death_hit_info, false)


static func start_ragdoll(actor: HumanoidActor, direction: Vector3, info: Dictionary, extra_spin: bool) -> void:
	if actor.ragdoll_active:
		return
	if actor.simulator != null:
		actor.simulator.physical_bones_start_simulation()
	actor.ragdoll_active = true
	actor._apply_post_spawn_impulse(direction, info, extra_spin)
	if not actor._blood_pool_spawned:
		actor._blood_pool_spawned = true
		GorePool.spawn_blood_pool(actor.global_position, randf_range(1.4, 2.2))


static func apply_post_spawn_impulse(actor: HumanoidActor, direction: Vector3, info: Dictionary, extra_spin: bool = false) -> void:
	var tree := actor.get_tree()
	if tree == null:
		return
	await tree.physics_frame
	if not is_instance_valid(actor):
		return
	var strength: float = float(info.get("impulse", 26.0))
	var bone: StringName = actor._nearest_bone_to_position(info.get("position", actor.global_position))
	actor._impulse_bone(bone, direction, strength, extra_spin)


static func impulse_bone(actor: HumanoidActor, bone: StringName, direction: Vector3, strength: float, extra_spin: bool = false) -> void:
	var pb: PhysicalBone3D = actor.bone_bones.get(bone, null)
	if pb == null or not is_instance_valid(pb) or not pb.is_inside_tree():
		return
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	pb.apply_central_impulse(dir * strength * pb.mass)
	if extra_spin:
		var offset := Vector3(randf_range(-0.14, 0.14), 0.22, randf_range(-0.14, 0.14))
		pb.apply_impulse(dir * strength * 0.45 * pb.mass, offset)
