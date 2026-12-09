class_name HumanoidGoreHelper
extends RefCounted
## Ausgelagerte Gore-, Wunden-, Stumpf-, Gib- und Ragdoll-Joint-Helfer
## fuer `HumanoidActor` (Entlastung ohne Aenderung an Actor-Signalen/APIs).


static func configure_joint(pb: PhysicalBone3D, bone: StringName,
		layout: Dictionary) -> void:
	var name_str: String = String(bone)
	var is_limb: bool = name_str.begins_with("upperarm") or name_str.begins_with("thigh")
	var is_elbow: bool = name_str.begins_with("forearm") or name_str.begins_with("shin")
	pb.set("joint_offset", Transform3D(Basis.IDENTITY, layout["offset"] as Vector3))
	if is_elbow:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
		pb.set("joint_rotation", Vector3(0.0, 0.0, PI * 0.5))
		pb.set("joint_constraints/angular_limit_enabled", true)
		pb.set("joint_constraints/angular_limit_lower", -110.0)
		pb.set("joint_constraints/angular_limit_upper", 5.0)
	elif is_limb:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_rotation", Vector3(0.0, 0.0, PI * 0.5))
		pb.set("joint_constraints/swing_span", 80.0)
		pb.set("joint_constraints/twist_span", 60.0)
	else:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_constraints/swing_span", 32.0)
		pb.set("joint_constraints/twist_span", 30.0)
	pb.can_sleep = true
	pb.linear_damp = 0.6
	pb.angular_damp = 1.2


static func tick_bleeding(actor: HumanoidActor, delta: float,
		bleed_timers: Dictionary, blood_pool_spawned: bool,
		pelvis_bone: StringName) -> bool:
	var spawned: bool = blood_pool_spawned
	for bone: StringName in bleed_timers.keys():
		var remaining: float = float(bleed_timers[bone]) - delta
		bleed_timers[bone] = remaining
		if remaining <= 0.0:
			bleed_timers.erase(bone)
			continue
		if randf() < 0.34:
			var world_pos: Vector3 = actor.bone_world_position(bone)
			GorePool.spawn_decal(world_pos, Vector3.UP, randf_range(0.45, 0.90))
			if randf() < 0.35:
				var jet_dir := Vector3(randf_range(-0.35, 0.35), 1.0, randf_range(-0.35, 0.35)).normalized()
				GorePool.spawn_blood_burst(world_pos, jet_dir, 0.85)
		if actor.dead and not spawned and remaining < 12.0:
			spawned = true
			GorePool.spawn_blood_pool(actor.bone_world_position(pelvis_bone), randf_range(1.4, 2.2))
	return spawned


static func ensure_bone_attachment(skeleton: Skeleton3D,
		bone_name: StringName) -> BoneAttachment3D:
	if skeleton == null:
		return null
	var bone_idx: int = skeleton.find_bone(String(bone_name))
	if bone_idx < 0:
		return null
	for c in skeleton.get_children():
		if c is BoneAttachment3D and (c as BoneAttachment3D).bone_idx == bone_idx:
			return c as BoneAttachment3D
	var attach := BoneAttachment3D.new()
	attach.name = "Attach_%s" % String(bone_name)
	attach.bone_idx = bone_idx
	skeleton.add_child(attach)
	return attach


static func ensure_stump_mesh(skeleton: Skeleton3D, stump_meshes: Dictionary,
		bone_layout: Dictionary, parent_bone: StringName) -> MeshInstance3D:
	var existing: MeshInstance3D = stump_meshes.get(parent_bone, null)
	if existing != null and is_instance_valid(existing):
		return existing
	var layout: Dictionary = bone_layout.get(parent_bone, {})
	if layout.is_empty():
		return null
	var size: Vector3 = layout["size"]
	var stump: MeshInstance3D = GoreAnatomy.create_stump_node(parent_bone, size)
	var attach: BoneAttachment3D = ensure_bone_attachment(skeleton, parent_bone)
	if attach == null:
		stump.free()
		return null
	attach.add_child(stump)
	stump_meshes[parent_bone] = stump
	return stump


static func ensure_torso_wound(skeleton: Skeleton3D, existing: Node3D,
		bone: StringName, chest_bone: StringName,
		spine_bone: StringName) -> Node3D:
	if existing != null and is_instance_valid(existing):
		existing.visible = true
		return existing
	var target_bone: StringName = chest_bone if bone != spine_bone else spine_bone
	var attach: BoneAttachment3D = ensure_bone_attachment(skeleton, target_bone)
	if attach == null:
		return existing
	var wound: Node3D = GoreAnatomy.create_torso_wound()
	attach.add_child(wound)
	return wound


static func ensure_head_wound(skeleton: Skeleton3D, existing: Node3D,
		detached: Dictionary, head_bone: StringName) -> Node3D:
	if detached.has(head_bone):
		return existing
	if existing != null and is_instance_valid(existing):
		existing.visible = true
		return existing
	var attach: BoneAttachment3D = ensure_bone_attachment(skeleton, head_bone)
	if attach == null:
		return existing
	var wound: Node3D = GoreAnatomy.create_head_wound()
	attach.add_child(wound)
	return wound


static func spawn_gib(bone: StringName, spawn_pos: Vector3,
		size: Vector3, direction: Vector3) -> void:
	var gib := RigidBody3D.new()
	gib.name = "Gib_%s" % String(bone)
	gib.collision_layer = 1 << 1
	gib.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 5)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size * 1.8
	cs.shape = box
	gib.add_child(cs)
	gib.add_child(GoreAnatomy.create_gib_visual(bone, size))
	gib.mass = 1.4
	gib.linear_damp = 0.32
	if not GorePool.register_gib(gib):
		gib.free()
		return
	gib.global_position = spawn_pos
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	gib.apply_central_impulse(dir * 16.0 + Vector3.UP * 7.5
		+ Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0)))
	gib.angular_velocity = Vector3(randf_range(-10.0, 10.0), randf_range(-10.0, 10.0), randf_range(-10.0, 10.0))
	GorePool.spawn_decal(spawn_pos, Vector3.UP, randf_range(0.6, 1.2))


static func spawn_extra_gib(kind: StringName, spawn_pos: Vector3,
		direction: Vector3) -> void:
	var gib := RigidBody3D.new()
	gib.name = "Gib_%s" % String(kind)
	gib.collision_layer = 1 << 1
	gib.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 5)
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.11
	cs.shape = sphere
	gib.add_child(cs)
	gib.add_child(GoreAnatomy.create_gib_visual(kind, Vector3(0.09, 0.09, 0.09)))
	gib.mass = 0.85
	gib.linear_damp = 0.35
	if not GorePool.register_gib(gib):
		gib.free()
		return
	gib.global_position = spawn_pos
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	gib.apply_central_impulse(dir * 11.0 + Vector3.UP * 6.5
		+ Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0)))
	gib.angular_velocity = Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))


static func set_collision_disabled_recursive(node: Node,
		capsule: CollisionShape3D) -> void:
	for child in node.get_children():
		if child is CollisionShape3D and child != capsule:
			if not (child.get_parent() is PhysicalBone3D):
				(child as CollisionShape3D).disabled = true
		set_collision_disabled_recursive(child, capsule)
