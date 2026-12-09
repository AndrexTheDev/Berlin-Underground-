class_name UrbanDetailBuilder
extends RefCounted
## Berliner Kiez-Mikrodetails pro Chunk (separat von `StreetFurniture`, damit
## deren 7-Kind-MultiMesh-Vertrag unangetastet bleibt):
##  * Litfasssaeulen mit bunten Club-/Konzertplakaten
##  * Stromkaesten & Verteilerkaesten mit Warn- & Sticker-Texturen
##  * Berliner Strassenschilder (weiss/tuerkis) an Kreuzungsecken
##  * Plakat- & Sticker-Tafeln an Laternen / Waenden (via MultiMesh)

const STICKER_COLORS: Array[Color] = [
	Color(0.95, 0.28, 0.24),
	Color(0.96, 0.80, 0.18),
	Color(0.22, 0.78, 0.92),
	Color(0.32, 0.90, 0.45),
	Color(0.92, 0.40, 0.85),
	Color(0.96, 0.96, 0.92),
]

var _shared_built: bool = false
var _pillar_mesh: CylinderMesh = null
var _box_mesh: BoxMesh = null
var _pillar_render_mesh: Mesh = null
var _box_render_mesh: Mesh = null
var _sign_mesh: Mesh = null
var _sticker_mesh: Mesh = null


func _ensure_meshes() -> void:
	if _shared_built:
		return
	_shared_built = true
	_pillar_mesh = CylinderMesh.new()
	_pillar_mesh.top_radius = 0.56
	_pillar_mesh.bottom_radius = 0.58
	_pillar_mesh.height = 2.65
	_pillar_mesh.radial_segments = 12
	var pm := StandardMaterial3D.new()
	pm.albedo_texture = ProceduralTextures.plaster(128)
	pm.normal_enabled = true
	pm.normal_texture = ProceduralTextures.plaster_normal(128)
	pm.normal_scale = 0.50
	pm.albedo_color = Color(0.82, 0.78, 0.70)
	pm.roughness = 0.72
	_pillar_mesh.material = pm

	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3(0.75, 1.15, 0.42)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.56, 0.58, 0.54)
	bm.roughness = 0.78
	bm.normal_enabled = true
	bm.normal_texture = ProceduralTextures.panel_normal(64)
	bm.normal_scale = 0.35
	_box_mesh.material = bm

	var sign_arr: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/berlin_street_sign.glb",
		"", Vector3.ONE, false, true, true)
	if sign_arr != null:
		var sm := StandardMaterial3D.new()
		const SIGN_TEX_PATH: String = "res://assets/textures/shared/signs/berlin_street_sign.png"
		if ResourceLoader.exists(SIGN_TEX_PATH):
			sm.albedo_texture = load(SIGN_TEX_PATH) as Texture2D
			sm.vertex_color_use_as_albedo = false
		else:
			sm.vertex_color_use_as_albedo = true
		sm.albedo_color = Color.WHITE
		sm.roughness = 0.45
		sm.normal_enabled = true
		sm.normal_texture = ProceduralTextures.panel_normal(64)
		sm.normal_scale = 0.22
		var sign_copy := ArrayMesh.new()
		sign_copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sign_arr.surface_get_arrays(0))
		sign_copy.surface_set_material(0, sm)
		_sign_mesh = sign_copy

	var st_arr: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/kiez_sticker_quad.glb",
		"", Vector3.ONE, false, false, true)
	if st_arr != null:
		var stm := StandardMaterial3D.new()
		stm.vertex_color_use_as_albedo = true
		stm.cull_mode = BaseMaterial3D.CULL_DISABLED
		stm.roughness = 0.52
		var st_copy := ArrayMesh.new()
		st_copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st_arr.surface_get_arrays(0))
		st_copy.surface_set_material(0, stm)
		_sticker_mesh = st_copy

	_pillar_render_mesh = _bake_glb_mesh(
		"res://assets/props/berlin_details/litfass_pillar.glb", 3.3,
		ProceduralTextures.plaster_normal(128), 0.45)
	_box_render_mesh = _bake_glb_mesh(
		"res://assets/props/berlin_details/utility_cabinet.glb", 1.48,
		ProceduralTextures.panel_normal(64), 0.32)


static func _bake_glb_mesh(path: String, target_h: float, norm_tex: Texture2D,
		norm_scale: float) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path) as PackedScene
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	if inst == null:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo_y: float = 1e9
	var hi_y: float = -1e9
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.transform
		var pnode: Node = mi.get_parent()
		while pnode != null and pnode != inst:
			if pnode is Node3D:
				xf = (pnode as Node3D).transform * xf
			pnode = pnode.get_parent()
		for surf: int in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(surf)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var mat: Material = mi.get_active_material(surf)
			var c := Color(1, 1, 1)
			if mat is StandardMaterial3D:
				c = (mat as StandardMaterial3D).albedo_color
			var order: PackedInt32Array = idx if idx.size() > 0 else PackedInt32Array(range(verts.size()))
			for k: int in order:
				var p: Vector3 = xf * verts[k]
				var n: Vector3 = (xf.basis * norms[k]).normalized() if norms.size() > k else Vector3.UP
				st.set_color(c)
				st.set_normal(n)
				st.add_vertex(p)
				lo_y = minf(lo_y, p.y)
				hi_y = maxf(hi_y, p.y)
	inst.free()
	var out: ArrayMesh = st.commit()
	if out == null or out.get_surface_count() == 0:
		return null
	var h: float = hi_y - lo_y
	if h > 0.0001 and target_h > 0.0:
		var f: float = target_h / h
		var arr: Array = out.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i: int in v.size():
			v[i] = Vector3(v[i].x * f, (v[i].y - lo_y) * f, v[i].z * f)
		arr[Mesh.ARRAY_VERTEX] = v
		var scaled := ArrayMesh.new()
		scaled.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out = scaled
	var mm := StandardMaterial3D.new()
	mm.vertex_color_use_as_albedo = true
	mm.roughness = 0.72
	if norm_tex != null:
		mm.normal_enabled = true
		mm.normal_texture = norm_tex
		mm.normal_scale = norm_scale
	out.surface_set_material(0, mm)
	return out


func build_for_chunk(chunk_node: Node3D, coord: Vector2i) -> void:
	if chunk_node == null or not is_instance_valid(chunk_node):
		return
	if chunk_node.get_node_or_null("UrbanDetails") != null:
		return
	_ensure_meshes()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, 707))
	var cs: float = WorldBuilder.get_chunk_size()
	var origin: Vector3 = Vector3(float(coord.x) * cs, 0.0, float(coord.y) * cs)

	var pillar_xf: Array[Transform3D] = []
	var box_xf: Array[Transform3D] = []
	var sign_xf: Array[Transform3D] = []
	var sticker_xf: Array[Transform3D] = []
	var sticker_cols: Array[Color] = []

	for k: int in range(6):
		var sx: float = origin.x + rng.randf_range(-cs * 0.42, cs * 0.42)
		var sz: float = origin.z + rng.randf_range(-cs * 0.42, cs * 0.42)
		var pt: Vector3 = WorldBuilder.sidewalk_point_near(Vector3(sx, 0.0, sz), k, rng)
		if WorldBuilder.is_river(pt.x, pt.z) or WorldBuilder.is_street(pt.x, pt.z):
			continue
		var gy: float = WorldBuilder.ground_height(pt.x, pt.z) + WorldBuilder.SIDEWALK_Y
		if k % 3 == 0 and pillar_xf.size() < 2:
			var ppos := Vector3(pt.x, gy if _pillar_render_mesh != null else gy + 1.32, pt.z)
			pillar_xf.append(Transform3D(Basis.IDENTITY, ppos))
			# Drei Plakat-Bahnen um die Litfasssaeule herum.
			var rad: float = 0.69 if _pillar_render_mesh != null else 0.59
			var base_py: float = gy + 1.55 if _pillar_render_mesh != null else ppos.y
			for a_i: int in range(3):
				var ang: float = float(a_i) * (TAU / 3.0) + rng.randf_range(-0.2, 0.2)
				var s_pos := Vector3(pt.x + cos(ang) * rad, base_py + rng.randf_range(-0.35, 0.45), pt.z + sin(ang) * rad)
				var basis := Basis(Vector3.UP, -ang + PI * 0.5)
				sticker_xf.append(Transform3D(basis, s_pos))
				sticker_cols.append(STICKER_COLORS[(k + a_i) % STICKER_COLORS.size()])
		elif k % 2 == 1:
			var rot_y: float = rng.randf_range(0.0, TAU)
			var b_pos := Vector3(pt.x, gy if _box_render_mesh != null else gy + 0.57, pt.z)
			var st_y: float = gy + 0.86 if _box_render_mesh != null else b_pos.y + 0.12
			box_xf.append(Transform3D(Basis(Vector3.UP, rot_y), b_pos))
			sticker_xf.append(Transform3D(Basis(Vector3.UP, rot_y),
				Vector3(pt.x + cos(rot_y) * 0.27, st_y, pt.z + sin(rot_y) * 0.27)))
			sticker_cols.append(STICKER_COLORS[rng.randi_range(0, STICKER_COLORS.size() - 1)])
		else:
			var s_pos := Vector3(pt.x, gy + 2.45, pt.z)
			sign_xf.append(Transform3D(Basis(Vector3.UP, float(k % 2) * PI * 0.5), s_pos))

	var root := Node3D.new()
	root.name = "UrbanDetails"
	_add_mm(root, "Litfasssaeulen",
		_pillar_render_mesh if _pillar_render_mesh != null else _pillar_mesh, pillar_xf, [])
	_add_mm(root, "Stromkaesten",
		_box_render_mesh if _box_render_mesh != null else _box_mesh, box_xf, [])
	_add_mm(root, "Strassenschilder", _sign_mesh, sign_xf, [])
	_add_mm(root, "PlakateSticker", _sticker_mesh, sticker_xf, sticker_cols)
	chunk_node.add_child(root)


func _add_mm(parent: Node3D, node_name: String, mesh: Mesh, xfs: Array[Transform3D], cols: Array[Color]) -> void:
	if xfs.is_empty():
		return
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if i < cols.size():
			mm.set_instance_color(i, cols[i])
	mmi.multimesh = mm
	mmi.visibility_range_end = 95.0
	if node_name == "Strassenschilder" or node_name == "PlakateSticker":
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
