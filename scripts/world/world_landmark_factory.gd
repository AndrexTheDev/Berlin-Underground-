class_name WorldLandmarkFactory
extends RefCounted
## Cached materials, meshes, imported props, and reusable landmark geometry.

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _wreck_glbs: Dictionary = {}

static func _mat(key: String, col: Color, rough: float = 0.85,
		metal: float = 0.0, normal_kind: String = "panel") -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.normal_enabled = true
	match normal_kind:
		"brick":
			m.albedo_texture = ProceduralTextures.cobblestone(128)
			m.normal_texture = ProceduralTextures.cobblestone_normal(128)
			m.normal_scale = 0.80
		"plaster":
			m.albedo_texture = ProceduralTextures.plaster(128)
			m.normal_texture = ProceduralTextures.plaster_normal(128)
			m.normal_scale = 0.65
		"asphalt":
			m.normal_texture = ProceduralTextures.asphalt_normal(128)
			m.normal_scale = 0.70
		_:
			m.normal_texture = ProceduralTextures.panel_normal(64)
			m.normal_scale = 0.45
	_mats[key] = m
	return m

static func _beacon_mat(key: String, col: Color, hz: float = 1.25,
		min_emit: float = 0.25, max_emit: float = 3.8) -> Material:
	if _mats.has(key):
		return _mats[key] as Material
	var mat: Material = null
	if ResourceLoader.exists("res://shaders/beacon_blink.gdshader"):
		var sh: Shader = load("res://shaders/beacon_blink.gdshader") as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter(&"light_color", Vector3(col.r, col.g, col.b))
			sm.set_shader_parameter(&"blink_hz", hz)
			sm.set_shader_parameter(&"min_emit", min_emit)
			sm.set_shader_parameter(&"max_emit", max_emit)
			mat = sm
	if mat == null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = col
		fallback.emission_enabled = true
		fallback.emission = col
		fallback.emission_energy_multiplier = max_emit * 0.6
		mat = fallback
	_mats[key] = mat
	return mat

static func _box_mesh(key: String, size: Vector3) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var am: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", size, false, false, true)
	_meshes[key] = am
	return am

static func _cyl_mesh(key: String, r_top: float, r_bot: float, h: float) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var rad: float = maxf(r_top, r_bot)
	var am: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
		"", Vector3(rad, h, rad), false, false, true)
	_meshes[key] = am
	return am

static func _glb_mesh(key: String, path: String, scl: Vector3 = Vector3.ONE) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key] as ArrayMesh
	var am: ArrayMesh = SharedMaterials.load_glb_array_mesh(path, "", scl, false, false, true)
	_meshes[key] = am
	return am

static func _load_scene(path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = _wreck_glbs.get(path) as PackedScene
	if packed == null:
		packed = load(path) as PackedScene
		if packed != null:
			_wreck_glbs[path] = packed
	return packed


static func _strip_wheels_and_char(root: Node, rust_mat: StandardMaterial3D) -> void:
	for n: Node in root.find_children("*", "Node", true, false):
		if String(n.name).to_lower().contains("wheel"):
			if n is Node3D:
				(n as Node3D).visible = false
		elif n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.material_override = rust_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 95.0

static func _place_prop_glb(parent: Node3D, path: String, pos: Vector3,
		rot: Vector3, scl: Vector3, vis_end: float = 95.0,
		keep_shadow: bool = false) -> bool:
	var ps := _load_scene(path)
	if ps == null:
		return false
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return false
	inst.position = pos
	inst.rotation = rot
	inst.scale = scl
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = vis_end
		if not keep_shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return true

static func _ladder_mesh() -> ArrayMesh:
	return _glb_mesh("th_ladder_combined",
		"res://assets/models/generated/props/landmark_ladder_unit.glb")

static func _add_box_mesh(parent: Node3D, node_name: String, mesh: Mesh,
		mat: Material, pos: Vector3, rot: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 95.0
	parent.add_child(mi)

static func _add_solid_box(parent: Node3D, node_name: String, size: Vector3,
		mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO,
		with_visual: bool = true) -> void:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = pos
	sb.rotation = rot
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	sb.add_child(cs)
	if with_visual:
		var mi := MeshInstance3D.new()
		mi.mesh = _box_mesh("%s_%s" % [node_name, str(size)], size)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 95.0
		sb.add_child(mi)
	parent.add_child(sb)

static func _add_solid_cyl(parent: Node3D, node_name: String, r_top: float,
		r_bot: float, h: float, mat: Material, pos: Vector3,
		glb_path: String = "", unit_scale: bool = false) -> void:
	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = maxf(r_top, r_bot)
	cyl.height = h
	cs.shape = cyl
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	if glb_path != "":
		mi.mesh = _glb_mesh("%s_glb" % node_name, glb_path)
		if unit_scale:
			mi.position = Vector3(0.0, -h * 0.5, 0.0)
	else:
		mi.mesh = _cyl_mesh("%s_%.2f_%.2f" % [node_name, r_top, h], r_top, r_bot, h)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 1800.0 if unit_scale else 95.0
	sb.add_child(mi)
	parent.add_child(sb)
