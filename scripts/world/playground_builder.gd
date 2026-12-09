class_name PlaygroundBuilder
extends Node3D
## Echte physikalische Berliner Spielplaetze (Jolt Physics):
##  * Doppel-Kettenschaukel (`HingeJoint3D` + schwingende Sitze, selbst schaukeln [E]!)
##  * Wippe (`HingeJoint3D`, Hebelphysik fuer Props, NPCs & Spieler)
##  * Spielplatz-Karussell (`HingeJoint3D`, anschubsen [E], Thruster/Seil-tauglich)
##  * Sprung-Trampolin (`Bouncer.glb` + Bounce-Trigger + Boing-SFX)
##  * Klettergeruest & Rutsche (`Ladder_medium.glb`, reibungsarme Schraege)

const BOUNCER_GLB := "res://assets/props/sandbox/Bouncer.glb"
const PLANK_GLB := "res://assets/props/berlin_details/seesaw_beam.glb"
const LADDER_GLB := "res://assets/props/sandbox/Ladder_medium.glb"
const SWING_GLB := "res://assets/props/berlin_details/swing_frame.glb"
const CAROUSEL_GLB := "res://assets/props/berlin_details/carousel_wheel.glb"
const SLIDE_GLB := "res://assets/props/berlin_details/slide_chute.glb"

static var _shared_mats: Dictionary = {}
static var _glb_cache: Dictionary = {}


static func _mat(key: String, col: Color, rough: float = 0.65,
		metallic: float = 0.15) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	_shared_mats[key] = m
	return m


static func _load_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	if not _glb_cache.has(path):
		_glb_cache[path] = load(path) as PackedScene
	var ps: PackedScene = _glb_cache.get(path) as PackedScene
	if ps == null:
		return null
	return ps.instantiate() as Node3D


static func build_playground_into(parent: Node3D, world_center: Vector3,
		yaw: float = 0.0, tag: String = "Kiez") -> Node3D:
	if parent == null:
		return null
	var root := Node3D.new()
	root.name = "Playground_" + tag.replace(" ", "_")
	root.add_to_group(&"playgrounds")
	root.position = world_center
	root.rotation.y = yaw
	parent.add_child(root)

	# Sandkasten-Bodenflaeche
	var pad := MeshInstance3D.new()
	pad.name = "SandSurface"
	pad.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3(16.0, 0.08, 12.0), false, false, true)
	pad.material_override = _mat("pg_sand", Color(0.76, 0.66, 0.44), 0.96, 0.0)
	pad.position = Vector3(0.0, 0.04, 0.0)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pad)

	_build_swing_set(root, Vector3(-4.2, 0.08, -2.5))
	_build_seesaw(root, Vector3(3.2, 0.08, -2.2))
	_build_carousel(root, Vector3(3.6, 0.08, 2.8))
	build_bouncer_pad(root, Vector3(-3.8, 0.08, 3.0))
	_build_slide_tower(root, Vector3(0.0, 0.08, 3.8))
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 135.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func _build_swing_set(root: Node3D, local_pos: Vector3) -> void:
	var swing_root := Node3D.new()
	swing_root.name = "SwingRig"
	swing_root.position = local_pos
	root.add_child(swing_root)

	var frame := StaticBody3D.new()
	frame.name = "SwingFrame"
	frame.collision_layer = 1
	frame.collision_mask = 0
	var steel_m := _mat("pg_steel", Color(0.84, 0.22, 0.16), 0.42, 0.55)
	var swing_vis: Node3D = _load_glb(SWING_GLB)
	var has_swing_glb: bool = swing_vis != null
	if has_swing_glb:
		swing_vis.scale = Vector3(1.24, 1.13, 1.0)
		frame.add_child(swing_vis)
	_add_frame_box(frame, Vector3(4.6, 0.14, 0.14), Vector3(0.0, 3.25, 0.0), steel_m, Vector3.ZERO, not has_swing_glb)
	for sx: float in [-2.2, 2.2]:
		for sz: float in [-0.9, 0.9]:
			var leg_pos := Vector3(sx, 1.62, sz * 0.55)
			var leg_rot := Vector3(0.32 if sz < 0.0 else -0.32, 0.0, 0.0)
			_add_frame_box(frame, Vector3(0.12, 3.45, 0.12), leg_pos, steel_m, leg_rot, not has_swing_glb)
	swing_root.add_child(frame)

	var seat_m := _mat("pg_seat", Color(0.14, 0.46, 0.86), 0.55, 0.1)
	var chain_m := _mat("pg_chain", Color(0.55, 0.58, 0.62), 0.35, 0.78)
	for si: int in 2:
		var sx: float = -0.95 if si == 0 else 0.95
		var seat := RigidBody3D.new()
		seat.name = "SwingSeat_%d" % si
		seat.mass = 22.0
		seat.angular_damp = 0.35
		seat.linear_damp = 0.20
		seat.collision_layer = 1 << 1
		seat.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4)
		seat.position = Vector3(sx, 0.72, 0.0)
		seat.add_to_group(&"playground_props")

		var scs := CollisionShape3D.new()
		var sbx := BoxShape3D.new()
		sbx.size = Vector3(0.75, 0.12, 0.44)
		scs.shape = sbx
		seat.add_child(scs)

		var smi := MeshInstance3D.new()
		smi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/playground_swing_seat.glb",
			"", Vector3.ONE, false, true, true)
		smi.material_override = seat_m
		seat.add_child(smi)

		for cx: float in [-0.30, 0.30]:
			var chain := MeshInstance3D.new()
			chain.mesh = SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/props/playground_chain_rod.glb",
				"", Vector3.ONE, false, false, true)
			chain.material_override = chain_m
			chain.position = Vector3(cx, 1.24, 0.0)
			seat.add_child(chain)

		var push_cb := Callable(PlaygroundBuilder, "_on_swing_interact").bind(seat)
		seat.set_meta(&"on_interact", push_cb)
		swing_root.add_child(seat)

		var hinge := HingeJoint3D.new()
		hinge.name = "SwingHinge_%d" % si
		hinge.position = Vector3(sx, 3.25, 0.0)
		hinge.rotation.y = PI * 0.5
		hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-68.0))
		hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(68.0))
		swing_root.add_child(hinge)
		hinge.node_a = frame.get_path()
		hinge.node_b = seat.get_path()


static func _on_swing_interact(player: Node3D, seat: RigidBody3D) -> void:
	if seat == null or not is_instance_valid(seat):
		return
	var dir: Vector3 = -seat.global_transform.basis.z
	if player != null:
		dir = -player.global_transform.basis.z
		dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	seat.apply_central_impulse(dir.normalized() * 145.0 + Vector3(0.0, 24.0, 0.0))
	AudioDirector.play_at(&"melee_swing", seat.global_position, 0.55, 0.92)


static func _build_seesaw(root: Node3D, local_pos: Vector3) -> void:
	var seesaw := Node3D.new()
	seesaw.name = "SeesawRig"
	seesaw.position = local_pos
	root.add_child(seesaw)

	var base := StaticBody3D.new()
	base.name = "SeesawFulcrum"
	base.collision_layer = 1
	base.collision_mask = 0
	_add_frame_box(base, Vector3(0.70, 0.72, 0.52), Vector3(0.0, 0.36, 0.0),
		_mat("pg_fulcrum", Color(0.28, 0.30, 0.34), 0.75, 0.45))
	seesaw.add_child(base)

	var plank := RigidBody3D.new()
	plank.name = "SeesawPlank"
	plank.mass = 42.0
	plank.angular_damp = 0.65
	plank.collision_layer = 1 << 1
	plank.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4)
	plank.position = Vector3(0.0, 0.80, 0.0)
	plank.add_to_group(&"playground_props")

	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(4.6, 0.16, 0.52)
	cs.shape = bx
	plank.add_child(cs)

	var glb: Node3D = _load_glb(PLANK_GLB)
	if glb != null:
		glb.scale = Vector3(1.21, 1.1, 1.4)
		plank.add_child(glb)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/wall_box_uv01.glb",
			"", bx.size, false, false, true)
		mi.material_override = _mat("pg_plank", Color(0.92, 0.62, 0.14), 0.68, 0.08)
		plank.add_child(mi)
		for hx: float in [-1.9, 1.9]:
			var seat_box := MeshInstance3D.new()
			seat_box.mesh = SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/buildings/wall_box_uv01.glb",
				"", Vector3(0.45, 0.18, 0.48), false, false, true)
			seat_box.material_override = _mat("pg_handle", Color(0.86, 0.20, 0.18), 0.5, 0.2)
			seat_box.position = Vector3(hx, 0.15, 0.0)
			plank.add_child(seat_box)

	var tip_cb := Callable(PlaygroundBuilder, "_on_seesaw_interact").bind(plank)
	plank.set_meta(&"on_interact", tip_cb)
	seesaw.add_child(plank)

	var hinge := HingeJoint3D.new()
	hinge.name = "SeesawHinge"
	hinge.position = Vector3(0.0, 0.80, 0.0)
	hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, deg_to_rad(-28.0))
	hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(28.0))
	seesaw.add_child(hinge)
	hinge.node_a = base.get_path()
	hinge.node_b = plank.get_path()


static func _on_seesaw_interact(player: Node3D, plank: RigidBody3D) -> void:
	if plank == null or not is_instance_valid(plank):
		return
	var offset: Vector3 = Vector3(1.8, 0.0, 0.0)
	if player != null:
		var lp: Vector3 = plank.to_local(player.global_position)
		offset = Vector3(-1.8 if lp.x < 0.0 else 1.8, 0.0, 0.0)
	plank.apply_impulse(Vector3(0.0, -180.0, 0.0), offset)
	AudioDirector.play_at(&"melee_swing", plank.global_position, 0.55, 0.85)


static func _build_carousel(root: Node3D, local_pos: Vector3) -> void:
	var car_root := Node3D.new()
	car_root.name = "CarouselRig"
	car_root.position = local_pos
	root.add_child(car_root)

	var hub := StaticBody3D.new()
	hub.name = "CarouselHub"
	hub.collision_layer = 1
	hub.collision_mask = 0
	_add_frame_box(hub, Vector3(0.32, 0.35, 0.32), Vector3(0.0, 0.17, 0.0),
		_mat("pg_steel", Color(0.84, 0.22, 0.16), 0.42, 0.55))
	car_root.add_child(hub)

	var disc := RigidBody3D.new()
	disc.name = "CarouselDisc"
	disc.mass = 85.0
	disc.angular_damp = 0.22
	disc.collision_layer = (1 << 0) | (1 << 1)
	disc.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4)
	disc.position = Vector3(0.0, 0.28, 0.0)
	disc.add_to_group(&"playground_props")

	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 1.85
	cy.height = 0.16
	cs.shape = cy
	disc.add_child(cs)

	var car_vis: Node3D = _load_glb(CAROUSEL_GLB)
	if car_vis != null:
		car_vis.scale = Vector3(1.34, 1.12, 1.34)
		car_vis.position = Vector3(0.0, -0.08, 0.0)
		disc.add_child(car_vis)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
			"", Vector3(1.85, 0.16, 1.85), false, false, true)
		mi.material_override = _mat("pg_carousel", Color(0.22, 0.72, 0.46), 0.55, 0.15)
		disc.add_child(mi)

		var bar_m := _mat("pg_steel", Color(0.84, 0.22, 0.16), 0.42, 0.55)
		for ri: int in 4:
			var ang: float = float(ri) * PI * 0.5
			var post := MeshInstance3D.new()
			post.mesh = SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
				"", Vector3(0.045, 0.95, 0.045), false, false, true)
			post.material_override = bar_m
			post.position = Vector3(cos(ang) * 1.45, 0.52, sin(ang) * 1.45)
			disc.add_child(post)

	disc.set_meta(&"on_interact", Callable(PlaygroundBuilder, "_on_carousel_interact").bind(disc))
	car_root.add_child(disc)

	var hinge := HingeJoint3D.new()
	hinge.name = "CarouselHinge"
	hinge.position = Vector3(0.0, 0.28, 0.0)
	hinge.rotation.x = PI * 0.5
	car_root.add_child(hinge)
	hinge.node_a = hub.get_path()
	hinge.node_b = disc.get_path()


static func _on_carousel_interact(_player: Node3D, disc: RigidBody3D) -> void:
	if disc == null or not is_instance_valid(disc):
		return
	disc.apply_torque_impulse(Vector3(0.0, 560.0, 0.0))
	AudioDirector.play_at(&"melee_swing", disc.global_position, 0.6, 1.1)


static func build_bouncer_pad(parent: Node3D, local_pos: Vector3) -> StaticBody3D:
	var pad := StaticBody3D.new()
	pad.name = "BouncerPad"
	pad.collision_layer = 1
	pad.collision_mask = 0
	pad.position = local_pos
	pad.add_to_group(&"playground_props")

	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 1.05
	cy.height = 0.36
	cs.shape = cy
	cs.position = Vector3(0.0, 0.18, 0.0)
	pad.add_child(cs)

	var glb: Node3D = _load_glb(BOUNCER_GLB)
	if glb != null:
		glb.scale = Vector3.ONE * 1.35
		pad.add_child(glb)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
			"", Vector3(1.10, 0.32, 1.10), false, false, true)
		mi.material_override = _mat("pg_bounce", Color(0.95, 0.24, 0.56), 0.4, 0.15)
		mi.position = Vector3(0.0, 0.16, 0.0)
		pad.add_child(mi)

	var area := Area3D.new()
	area.name = "BounceTrigger"
	area.collision_layer = 0
	area.collision_mask = (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4)
	area.monitoring = true
	var acs := CollisionShape3D.new()
	var acy := CylinderShape3D.new()
	acy.radius = 1.08
	acy.height = 0.62
	acs.shape = acy
	acs.position = Vector3(0.0, 0.42, 0.0)
	area.add_child(acs)
	area.body_entered.connect(func(body: Node3D) -> void:
		_bounce_body(pad, body))
	pad.add_child(area)
	parent.add_child(pad)
	return pad


static func _bounce_body(pad: Node3D, body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	var triggered: bool = false
	if body is CharacterBody3D:
		var cb := body as CharacterBody3D
		if cb is HumanoidActor:
			var actor := cb as HumanoidActor
			actor.knock_down(Vector3.UP, {"impulse": 28.0}, true, 2.2)
			var pb: PhysicalBone3D = actor.get_physical_bone(HumanoidActor.BONE_PELVIS)
			if pb != null:
				pb.apply_central_impulse(Vector3(randf_range(-2.0, 2.0), 13.5, randf_range(-2.0, 2.0)) * pb.mass)
		else:
			cb.velocity.y = maxf(cb.velocity.y, 14.5)
		triggered = true
	elif body is RigidBody3D and not (body as RigidBody3D).freeze:
		var rb := body as RigidBody3D
		rb.apply_central_impulse(Vector3(0.0, rb.mass * 12.8, 0.0))
		triggered = true
	if triggered:
		AudioDirector.play_at(&"boing_spring", pad.global_position, 0.72, randf_range(0.92, 1.10))


static func _build_slide_tower(root: Node3D, local_pos: Vector3) -> void:
	var slide := StaticBody3D.new()
	slide.name = "SlideTower"
	slide.collision_layer = 1
	slide.collision_mask = 0
	slide.position = local_pos
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.04
	slide.physics_material_override = pmat
	var yellow_m := _mat("pg_slide_y", Color(0.96, 0.78, 0.12), 0.35, 0.1)
	var wood_m := _mat("pg_wood", Color(0.48, 0.32, 0.18), 0.85, 0.0)
	var slide_vis: Node3D = _load_glb(SLIDE_GLB)
	if slide_vis != null:
		slide_vis.position = Vector3(0.0, 0.0, 1.9)
		slide.add_child(slide_vis)
	_add_frame_box(slide, Vector3(1.5, 0.14, 1.5), Vector3(0.0, 2.1, 0.0), wood_m)
	for px: float in [-0.65, 0.65]:
		for pz: float in [-0.65, 0.65]:
			_add_frame_box(slide, Vector3(0.14, 2.2, 0.14), Vector3(px, 1.1, pz), wood_m)
	_add_frame_box(slide, Vector3(0.88, 0.12, 3.6), Vector3(0.0, 1.05, 1.9),
		yellow_m, Vector3(0.56, 0.0, 0.0), slide_vis == null)
	var ladder: Node3D = _load_glb(LADDER_GLB)
	if ladder != null:
		ladder.position = Vector3(0.0, 0.0, -0.82)
		ladder.scale = Vector3(0.9, 1.1, 0.9)
		slide.add_child(ladder)
	root.add_child(slide)


static func _add_frame_box(body: StaticBody3D, sz: Vector3, pos: Vector3,
		mat: Material, rot: Vector3 = Vector3.ZERO, with_visual: bool = true) -> void:
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = sz
	cs.shape = bx
	cs.position = pos
	cs.rotation = rot
	body.add_child(cs)
	if with_visual:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/wall_box_uv01.glb",
			"", sz, false, false, true)
		mi.material_override = mat
		mi.position = pos
		mi.rotation = rot
		body.add_child(mi)
