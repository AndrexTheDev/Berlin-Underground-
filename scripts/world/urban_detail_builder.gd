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
var _sign_mesh: BoxMesh = null
var _sticker_mesh: QuadMesh = null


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

	_sign_mesh = BoxMesh.new()
	_sign_mesh.size = Vector3(0.68, 0.16, 0.04)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.92, 0.95, 0.92)
	sm.roughness = 0.45
	sm.normal_enabled = true
	sm.normal_texture = ProceduralTextures.panel_normal(64)
	sm.normal_scale = 0.22
	_sign_mesh.material = sm

	_sticker_mesh = QuadMesh.new()
	_sticker_mesh.size = Vector2(0.46, 0.58)
	var stm := StandardMaterial3D.new()
	stm.vertex_color_use_as_albedo = true
	stm.cull_mode = BaseMaterial3D.CULL_DISABLED
	stm.roughness = 0.52
	_sticker_mesh.material = stm


func build_for_chunk(chunk_node: Node3D, coord: Vector2i) -> void:
	if chunk_node == null or not is_instance_valid(chunk_node):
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
			var ppos := Vector3(pt.x, gy + 1.32, pt.z)
			pillar_xf.append(Transform3D(Basis.IDENTITY, ppos))
			# Drei Plakat-Bahnen um die Litfasssaeule herum.
			for a_i: int in range(3):
				var ang: float = float(a_i) * (TAU / 3.0) + rng.randf_range(-0.2, 0.2)
				var s_pos := ppos + Vector3(cos(ang) * 0.59, rng.randf_range(-0.35, 0.45), sin(ang) * 0.59)
				var basis := Basis(Vector3.UP, -ang + PI * 0.5)
				sticker_xf.append(Transform3D(basis, s_pos))
				sticker_cols.append(STICKER_COLORS[(k + a_i) % STICKER_COLORS.size()])
		elif k % 2 == 1:
			var rot_y: float = rng.randf_range(0.0, TAU)
			var b_pos := Vector3(pt.x, gy + 0.57, pt.z)
			box_xf.append(Transform3D(Basis(Vector3.UP, rot_y), b_pos))
			sticker_xf.append(Transform3D(Basis(Vector3.UP, rot_y), b_pos + Vector3(cos(rot_y) * 0.22, 0.12, sin(rot_y) * 0.22)))
			sticker_cols.append(STICKER_COLORS[rng.randi_range(0, STICKER_COLORS.size() - 1)])
		else:
			var s_pos := Vector3(pt.x, gy + 2.45, pt.z)
			sign_xf.append(Transform3D(Basis(Vector3.UP, float(k % 2) * PI * 0.5), s_pos))

	var root := Node3D.new()
	root.name = "UrbanDetails"
	_add_mm(root, "Litfasssaeulen", _pillar_mesh, pillar_xf, [])
	_add_mm(root, "Stromkaesten", _box_mesh, box_xf, [])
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
	parent.add_child(mmi)
