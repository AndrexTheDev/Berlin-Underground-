class_name SharedMaterials
extends RefCounted
## Zentraler Shared-Material-Pool (`assets/materials/shared/*.tres`) und
## gemeinsamer `.glb`-Mesh-Loader fuer alle migrierten Blender-Assets.

const SHARED_DIR := "res://assets/materials/shared/"

const MATERIAL_SLOTS: Array[String] = [
	"mat_asphalt_road",
	"mat_sidewalk_concrete",
	"mat_road_marking",
	"mat_building_plaster",
	"mat_building_brick",
	"mat_roof_tar",
	"mat_vehicle_body",
	"mat_vehicle_rubber_tire",
	"mat_glass_windows",
	"mat_metal_props",
	"mat_wood_props",
	"mat_foliage_bark",
	"mat_foliage_leaves",
	"mat_ground_park",
	"mat_emissive_lamp",
]

static var _cache: Dictionary = {}
static var _tint_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}


static func get_material(slot_name: String) -> StandardMaterial3D:
	if _cache.has(slot_name):
		return _cache[slot_name] as StandardMaterial3D
	var path: String = "%s%s.tres" % [SHARED_DIR, slot_name]
	if ResourceLoader.exists(path):
		var loaded: StandardMaterial3D = ResourceLoader.load(path) as StandardMaterial3D
		if loaded != null:
			_cache[slot_name] = loaded
			return loaded
	var fallback := StandardMaterial3D.new()
	fallback.resource_name = slot_name
	fallback.roughness = 0.78
	_cache[slot_name] = fallback
	return fallback


static func tinted_variant(slot_name: String, tint: Color, emission_strength: float = -1.0) -> StandardMaterial3D:
	var key: String = "%s_%s_%.2f" % [slot_name, tint.to_html(true), emission_strength]
	if _tint_cache.has(key):
		return _tint_cache[key] as StandardMaterial3D
	var base: StandardMaterial3D = get_material(slot_name)
	var dup: StandardMaterial3D = base.duplicate(false) as StandardMaterial3D
	dup.albedo_color = tint
	if emission_strength >= 0.0:
		dup.emission_enabled = emission_strength > 0.0
		dup.emission = tint
		dup.emission_energy_multiplier = emission_strength
	_tint_cache[key] = dup
	return dup


static func apply_to_mesh(mesh: Mesh, overrides: Dictionary = {}) -> void:
	if mesh == null:
		return
	for s in mesh.get_surface_count():
		var cur: Material = mesh.surface_get_material(s)
		if cur == null:
			continue
		var slot: String = cur.resource_name
		if overrides.has(slot) and overrides[slot] is Material:
			mesh.surface_set_material(s, overrides[slot] as Material)
		elif slot in MATERIAL_SLOTS:
			mesh.surface_set_material(s, get_material(slot))


static func apply_to_tree(root: Node, overrides: Dictionary = {}) -> void:
	if root == null:
		return
	if root is MeshInstance3D:
		apply_to_mesh((root as MeshInstance3D).mesh, overrides)
	for child: Node in root.find_children("*", "MeshInstance3D", true, false):
		apply_to_mesh((child as MeshInstance3D).mesh, overrides)


## Instanziiert eine `.glb`-Szene und bindet alle Oberflaechen auf Shared-`.tres`-Materialien.
static func instantiate_glb(path: String, overrides: Dictionary = {}) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = _scene_cache.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_scene_cache[path] = ps
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate() as Node3D
	if inst != null:
		apply_to_tree(inst, overrides)
	return inst


## Extrahiert ein einzelnes `ArrayMesh` (optional gefiltert nach Node-Namen) aus
## einer `.glb`-Datei, entindexiert auf Dreieckslisten (`non_indexed=true`) und
## skaliert Geometrie/UVs sauber. Ergebnisse werden gecacht.
static func load_glb_array_mesh(path: String, node_filter: String = "",
		scale_vec: Vector3 = Vector3.ONE, center_to_zero: bool = false,
		preserve_vertex_colors: bool = true, merge_surfaces: bool = true,
		local_basis: Basis = Basis.IDENTITY) -> ArrayMesh:
	var cache_key: String = "%s|%s|%s|%s|%s|%s|%s" % [
		path, node_filter, str(scale_vec), str(center_to_zero),
		str(preserve_vertex_colors), str(merge_surfaces), str(local_basis)]
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = _scene_cache.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_scene_cache[path] = ps
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	if inst == null:
		return null
	var nodes: Array[MeshInstance3D] = []
	for child: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh == null:
			continue
		if not node_filter.is_empty() and not String(mi.name).to_lower().contains(node_filter.to_lower()):
			continue
		nodes.append(mi)
	if nodes.is_empty():
		inst.free()
		return null

	var out := ArrayMesh.new()
	var basis_xf := Transform3D(local_basis, Vector3.ZERO)
	if merge_surfaces:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var first_mat: Material = null
		for mi: MeshInstance3D in nodes:
			var xf: Transform3D = basis_xf * (_local_transform_until(mi, inst) if node_filter.is_empty() else Transform3D.IDENTITY)
			for s in mi.mesh.get_surface_count():
				if first_mat == null:
					first_mat = _resolve_surface_mat(mi, s)
				_append_surface(st, mi.mesh, s, xf, scale_vec, preserve_vertex_colors)
		out = st.commit()
		if first_mat != null and out.get_surface_count() > 0:
			out.surface_set_material(0, first_mat)
	else:
		for mi: MeshInstance3D in nodes:
			var xf: Transform3D = basis_xf * (_local_transform_until(mi, inst) if node_filter.is_empty() else Transform3D.IDENTITY)
			for s in mi.mesh.get_surface_count():
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				_append_surface(st, mi.mesh, s, xf, scale_vec, preserve_vertex_colors)
				var mat: Material = _resolve_surface_mat(mi, s)
				var part: ArrayMesh = st.commit()
				if part.get_surface_count() > 0:
					out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(0))
					if mat != null:
						out.surface_set_material(out.get_surface_count() - 1, mat)
	inst.free()
	if center_to_zero:
		out = _center_mesh_to_origin(out)
	_mesh_cache[cache_key] = out
	return out


static func _local_transform_until(node: Node3D, stop: Node) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != stop:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _resolve_surface_mat(mi: MeshInstance3D, s: int) -> Material:
	var mat: Material = mi.get_active_material(s)
	if mat != null and mat.resource_name in MATERIAL_SLOTS:
		return get_material(mat.resource_name)
	return mat


static func _append_surface(st: SurfaceTool, mesh: Mesh, s: int, xf: Transform3D,
		scale_vec: Vector3, preserve_vertex_colors: bool) -> void:
	var arr: Array = mesh.surface_get_arrays(s)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return
	var norms_v: Variant = arr[Mesh.ARRAY_NORMAL]
	var uvs_v: Variant = arr[Mesh.ARRAY_TEX_UV]
	var cols_v: Variant = arr[Mesh.ARRAY_COLOR]
	var idx_v: Variant = arr[Mesh.ARRAY_INDEX]
	var norms: PackedVector3Array = (norms_v as PackedVector3Array) if norms_v is PackedVector3Array else PackedVector3Array()
	var uvs: PackedVector2Array = (uvs_v as PackedVector2Array) if uvs_v is PackedVector2Array else PackedVector2Array()
	var cols: PackedColorArray = (cols_v as PackedColorArray) if cols_v is PackedColorArray else PackedColorArray()
	var indices: PackedInt32Array = (idx_v as PackedInt32Array) if idx_v is PackedInt32Array else PackedInt32Array()

	var mat: Material = mesh.surface_get_material(s)
	var fallback_col: Color = Color.WHITE
	if mat is StandardMaterial3D and cols.is_empty():
		fallback_col = (mat as StandardMaterial3D).albedo_color
	var normal_xf: Basis = xf.basis.inverse().transposed()
	var n_tris_idx: int = indices.size() if not indices.is_empty() else verts.size()
	for k in n_tris_idx:
		var vi: int = indices[k] if not indices.is_empty() else k
		if not norms.is_empty():
			st.set_normal((normal_xf * norms[vi]).normalized())
		if not uvs.is_empty():
			st.set_uv(uvs[vi])
		if preserve_vertex_colors:
			st.set_color(cols[vi] if not cols.is_empty() else fallback_col)
		var p: Vector3 = xf * verts[vi]
		st.add_vertex(Vector3(p.x * scale_vec.x, p.y * scale_vec.y, p.z * scale_vec.z))


static func _center_mesh_to_origin(mesh: ArrayMesh) -> ArrayMesh:
	if mesh == null or mesh.get_surface_count() == 0:
		return mesh
	var bb := AABB()
	var has_pt: bool = false
	for s in mesh.get_surface_count():
		var v: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for p: Vector3 in v:
			if not has_pt:
				bb = AABB(p, Vector3.ZERO)
				has_pt = true
			else:
				bb = bb.expand(p)
	if not has_pt:
		return mesh
	var shift: Vector3 = bb.get_center()
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] -= shift
		arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


static func clear_cache() -> void:
	_cache.clear()
	_tint_cache.clear()
	_scene_cache.clear()
	_mesh_cache.clear()
