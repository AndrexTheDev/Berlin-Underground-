class_name GoreAnatomy
extends RefCounted
## Anatomische Gore-Meshes & CC0-Knochen fuer ueberzeugende Verletzungen,
## Stumpf-Knochen, sichtbare Rippen/Eingeweide und detaillierte Gibs.
##
## Nutzt ausschliesslich CC0-Komponenten (`assets/gore/{Skull,Bones,Bones2}.glb`,
## Quaternius CC0-1.0) und geteilte prozedurale Meshes — alle einmalig gecacht,
## damit auch 100 gleichzeitige Treffer nahezu null Allokationen erzeugen.

const SKULL_PATH := "res://assets/gore/Skull.glb"
const BONES_PATH := "res://assets/gore/Bones.glb"
const BONES2_PATH := "res://assets/gore/Bones2.glb"
const STUMP_CAP_PATH := "res://assets/gore/limb_stump_cap.glb"
const ORGAN_HEART_PATH := "res://assets/gore/organ_heart.glb"
const ORGAN_RIBS_PATH := "res://assets/gore/organ_ribs.glb"

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func _blood_flesh_mat() -> StandardMaterial3D:
	if _mat_cache.has("flesh"):
		return _mat_cache["flesh"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.025, 0.025)
	m.roughness = 0.26
	m.metallic_specular = 0.72
	_mat_cache["flesh"] = m
	return m


static func _viscera_mat() -> StandardMaterial3D:
	if _mat_cache.has("viscera"):
		return _mat_cache["viscera"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.06, 0.08)
	m.roughness = 0.14
	m.metallic = 0.05
	m.metallic_specular = 0.88
	_mat_cache["viscera"] = m
	return m


static func _bone_mat() -> StandardMaterial3D:
	if _mat_cache.has("bone"):
		return _mat_cache["bone"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.79, 0.68)
	m.roughness = 0.42
	m.metallic_specular = 0.48
	_mat_cache["bone"] = m
	return m


static func _bloody_bone_mat() -> StandardMaterial3D:
	if _mat_cache.has("bloody_bone"):
		return _mat_cache["bloody_bone"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.76, 0.44, 0.38)
	m.roughness = 0.30
	m.metallic_specular = 0.60
	_mat_cache["bloody_bone"] = m
	return m


## Laedt ein CC0-GLB und normiert es zentriert auf `target_extent` (Meter).
static func _load_normalized_glb(path: String, target_extent: float, key: String) -> Mesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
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
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	var count: int = 0
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf: Transform3D = mi.transform
		var pnode: Node = mi.get_parent()
		while pnode != null and pnode != inst:
			if pnode is Node3D:
				xf = (pnode as Node3D).transform * xf
			pnode = pnode.get_parent()
		for surf in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(surf)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var order: PackedInt32Array = idx if idx.size() > 0 else PackedInt32Array(range(verts.size()))
			for k: int in order:
				var p: Vector3 = xf * verts[k]
				var n: Vector3 = (xf.basis * norms[k]).normalized() if norms.size() > k else Vector3.UP
				st.set_normal(n)
				st.add_vertex(p)
				lo = lo.min(p)
				hi = hi.max(p)
				count += 1
	inst.free()
	if count == 0:
		return null
	var mesh: ArrayMesh = st.commit()
	var span: Vector3 = hi - lo
	var max_dim: float = maxf(span.x, maxf(span.y, span.z))
	if max_dim > 0.0001:
		var scale_f: float = target_extent / max_dim
		var center: Vector3 = (lo + hi) * 0.5
		var arr: Array = mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] = (v[i] - center) * scale_f
		arr[Mesh.ARRAY_VERTEX] = v
		var out_mesh := ArrayMesh.new()
		out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh = out_mesh
	_mesh_cache[key] = mesh
	return mesh


static func skull_mesh() -> Mesh:
	var m: Mesh = _load_normalized_glb(SKULL_PATH, 0.24, "skull")
	if m != null:
		return m
	if _mesh_cache.has("skull_fb"):
		return _mesh_cache["skull_fb"]
	var s := SphereMesh.new()
	s.radius = 0.11
	s.height = 0.22
	_mesh_cache["skull_fb"] = s
	return s


static func bones_mesh(variant: int = 0) -> Mesh:
	var path: String = BONES_PATH if (variant % 2 == 0) else BONES2_PATH
	var key: String = "bones_%d" % (variant % 2)
	var m: Mesh = _load_normalized_glb(path, 0.25, key)
	if m != null:
		return m
	return _bone_shaft_mesh()


static func _bone_shaft_mesh() -> Mesh:
	if _mesh_cache.has("bone_shaft"):
		return _mesh_cache["bone_shaft"]
	var c := CylinderMesh.new()
	c.top_radius = 0.022
	c.bottom_radius = 0.032
	c.height = 0.14
	c.radial_segments = 8
	_mesh_cache["bone_shaft"] = c
	return c


static func _flesh_chunk_mesh() -> Mesh:
	if _mesh_cache.has("flesh_chunk"):
		return _mesh_cache["flesh_chunk"]
	var s := SphereMesh.new()
	s.radius = 0.085
	s.height = 0.12
	s.radial_segments = 8
	s.rings = 5
	_mesh_cache["flesh_chunk"] = s
	return s


static func _viscera_coil_mesh() -> Mesh:
	var m: Mesh = _load_normalized_glb(ORGAN_HEART_PATH, 0.13, "organ_heart")
	if m != null:
		return m
	if _mesh_cache.has("viscera_coil"):
		return _mesh_cache["viscera_coil"]
	var t := TorusMesh.new()
	t.inner_radius = 0.030
	t.outer_radius = 0.068
	t.rings = 10
	t.ring_segments = 6
	_mesh_cache["viscera_coil"] = t
	return t


static func _rib_arc_mesh() -> Mesh:
	var m: Mesh = _load_normalized_glb(ORGAN_RIBS_PATH, 0.22, "organ_ribs")
	if m != null:
		return m
	if _mesh_cache.has("rib_arc"):
		return _mesh_cache["rib_arc"]
	var t := TorusMesh.new()
	t.inner_radius = 0.075
	t.outer_radius = 0.095
	t.rings = 10
	t.ring_segments = 6
	_mesh_cache["rib_arc"] = t
	return t


static func _stump_cap_mesh() -> Mesh:
	return _load_normalized_glb(STUMP_CAP_PATH, 0.20, "stump_cap")


## Stumpf-Kappe: zerrissener blutiger Fleischkragen + herausragender weisser Knochen.
## Gibt ein MeshInstance3D ("Stump_<parent>") zurueck (Testvertrag!).
static func create_stump_node(parent_bone: StringName, bone_size: Vector3) -> MeshInstance3D:
	var stump := MeshInstance3D.new()
	stump.name = "Stump_%s" % String(parent_bone)
	var base_r: float = clampf(maxf(bone_size.x, bone_size.z) * 0.85, 0.055, 0.15)
	var cap_m: Mesh = _stump_cap_mesh()
	if cap_m != null:
		stump.mesh = cap_m
		var sf: float = (base_r * 2.0) / 0.20
		stump.scale = Vector3.ONE * sf
	else:
		var collar := SphereMesh.new()
		collar.radius = base_r
		collar.height = base_r * 1.4
		collar.radial_segments = 8
		collar.rings = 5
		stump.mesh = collar
	stump.material_override = _blood_flesh_mat()
	stump.visibility_range_end = 55.0
	stump.visibility_range_end_margin = 8.0

	# Herausragender Knochenstumpf
	var marrow := MeshInstance3D.new()
	marrow.name = "MarrowBone"
	marrow.mesh = _bone_shaft_mesh()
	marrow.material_override = _bone_mat()
	var dir_y: float = -1.0 if String(parent_bone) in ["upperarm_l", "upperarm_r", "thigh_l", "thigh_r", "chest"] else 1.0
	if cap_m != null:
		marrow.position = Vector3(0.0, dir_y * 0.065, 0.0)
		marrow.scale = Vector3(0.95, 0.9, 0.95)
	else:
		marrow.position = Vector3(0.0, dir_y * base_r * 0.65, 0.0)
		marrow.scale = Vector3(base_r * 9.5, 0.9, base_r * 9.5)
	marrow.visibility_range_end = 55.0
	stump.add_child(marrow)
	return stump


## Sichtbare Torso-/Bauchwunde mit freiliegenden Rippen und Eingeweiden.
static func create_torso_wound() -> Node3D:
	var root := Node3D.new()
	root.name = "Wound_torso_viscera"

	var crater := MeshInstance3D.new()
	crater.mesh = _flesh_chunk_mesh()
	crater.material_override = _blood_flesh_mat()
	crater.scale = Vector3(1.5, 1.35, 0.45)
	crater.position = Vector3(0.0, 0.02, 0.115)
	crater.visibility_range_end = 55.0
	root.add_child(crater)

	var ribs_glb: Mesh = _load_normalized_glb(ORGAN_RIBS_PATH, 0.22, "organ_ribs")
	if ribs_glb != null:
		var rib_cage := MeshInstance3D.new()
		rib_cage.mesh = ribs_glb
		rib_cage.material_override = _bloody_bone_mat()
		rib_cage.position = Vector3(0.0, 0.02, 0.095)
		rib_cage.visibility_range_end = 55.0
		root.add_child(rib_cage)
	else:
		# Fallback: 3 Paare gebogener Rippen im aufgerissenen Brustkorb
		for i in 3:
			var rib := MeshInstance3D.new()
			rib.mesh = _rib_arc_mesh()
			rib.material_override = _bloody_bone_mat()
			rib.scale = Vector3(1.15 - float(i) * 0.08, 0.85, 0.45)
			rib.rotation_degrees = Vector3(84.0, 0.0, 0.0)
			rib.position = Vector3(0.0, 0.075 - float(i) * 0.048, 0.105)
			rib.visibility_range_end = 55.0
			root.add_child(rib)

	# Glaenzendes Organ / Herz / Eingeweide in der Wunde
	var heart_glb: Mesh = _load_normalized_glb(ORGAN_HEART_PATH, 0.13, "organ_heart")
	if heart_glb != null:
		var organ := MeshInstance3D.new()
		organ.mesh = heart_glb
		organ.material_override = _viscera_mat()
		organ.position = Vector3(0.02, 0.02, 0.118)
		organ.visibility_range_end = 55.0
		root.add_child(organ)
	for j in 2:
		var gut := MeshInstance3D.new()
		gut.mesh = _viscera_coil_mesh()
		gut.material_override = _viscera_mat()
		gut.scale = Vector3(0.95, 0.85, 0.70)
		gut.rotation_degrees = Vector3(25.0 + float(j) * 35.0, float(j) * 48.0, 15.0)
		gut.position = Vector3((-0.03 if j == 0 else 0.03), -0.02 - float(j) * 0.035, 0.125)
		gut.visibility_range_end = 55.0
		root.add_child(gut)
	return root


## Sichtbarer Schaedelsplitter / Gehirnwunde bei schweren Kopftreffern.
static func create_head_wound() -> Node3D:
	var root := Node3D.new()
	root.name = "Wound_head_skull"
	var cranium := MeshInstance3D.new()
	cranium.mesh = skull_mesh()
	cranium.material_override = _bloody_bone_mat()
	cranium.scale = Vector3(0.62, 0.62, 0.62)
	cranium.position = Vector3(0.02, 0.05, 0.04)
	cranium.visibility_range_end = 55.0
	root.add_child(cranium)
	var gore := MeshInstance3D.new()
	gore.mesh = _flesh_chunk_mesh()
	gore.material_override = _viscera_mat()
	gore.scale = Vector3(0.7, 0.5, 0.7)
	gore.position = Vector3(0.03, 0.08, 0.03)
	gore.visibility_range_end = 55.0
	root.add_child(gore)
	return root


## Baut das anatomische Gib-Visual fuer ein abgetrenntes Koerperteil oder Organ.
static func create_gib_visual(kind: StringName, bone_size: Vector3) -> Node3D:
	var holder := Node3D.new()
	var s_kind: String = String(kind)
	if s_kind == "head":
		var sk := MeshInstance3D.new()
		sk.mesh = skull_mesh()
		sk.material_override = _bloody_bone_mat()
		sk.scale = Vector3(1.15, 1.15, 1.15)
		holder.add_child(sk)
		var neck_meat := MeshInstance3D.new()
		neck_meat.mesh = _flesh_chunk_mesh()
		neck_meat.material_override = _blood_flesh_mat()
		neck_meat.position = Vector3(0.0, -0.09, 0.0)
		neck_meat.scale = Vector3(0.85, 0.6, 0.85)
		holder.add_child(neck_meat)
		return holder

	if s_kind == "organ" or s_kind == "chest" or s_kind == "spine":
		var organ := MeshInstance3D.new()
		organ.mesh = _viscera_coil_mesh() if s_kind == "organ" else _rib_arc_mesh()
		organ.material_override = _viscera_mat() if s_kind == "organ" else _bloody_bone_mat()
		organ.scale = Vector3(1.25, 1.15, 1.1)
		holder.add_child(organ)
		var meat := MeshInstance3D.new()
		meat.mesh = _flesh_chunk_mesh()
		meat.material_override = _blood_flesh_mat()
		meat.position = Vector3(0.03, -0.02, 0.0)
		meat.scale = Vector3(0.9, 0.75, 0.85)
		holder.add_child(meat)
		return holder

	# Gliedmassen-Gib: blutiges Fleischstueck + Quaternius-Knochenende
	var meat_limb := MeshInstance3D.new()
	meat_limb.mesh = _flesh_chunk_mesh()
	meat_limb.material_override = _blood_flesh_mat()
	var extent: float = clampf(maxf(bone_size.x, maxf(bone_size.y, bone_size.z)) * 1.4, 0.08, 0.22)
	meat_limb.scale = Vector3(extent * 9.0, extent * 13.0, extent * 9.0)
	holder.add_child(meat_limb)

	var bone_piece := MeshInstance3D.new()
	bone_piece.mesh = bones_mesh(1 if s_kind.ends_with("_r") else 0)
	bone_piece.material_override = _bone_mat()
	bone_piece.position = Vector3(0.0, extent * 0.75, 0.0)
	bone_piece.scale = Vector3(0.75, 0.75, 0.75)
	holder.add_child(bone_piece)
	return holder
