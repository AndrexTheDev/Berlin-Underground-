class_name ChunkPropSpawner
extends RefCounted
## Deterministische Prop-Platzierung pro Weltchunk (aus `main.gd` ausgelagert).
##
## Haelt Prop-Meshes und Materialien im Cache, vermeidet U-Bahn-Zugangsgraben
## sowie Gebaeude-Grundflaechen des Chunks und stattet Metall/Holz-Fallback-
## Materialien mit prozeduralen Normalmaps aus.

const PROPS_PER_CHUNK_MIN: int = 10
const PROPS_PER_CHUNK_MAX: int = 16

const PROP_KINDS: Array[Dictionary] = [
	{"id": &"crate", "size": Vector3(0.7, 0.7, 0.7), "mass": 18.0, "material": &"wood", "color": Color(0.45, 0.32, 0.18), "model": "res://assets/props/quaternius/Crate.glb"},
	{"id": &"bin", "size": Vector3(0.62, 1.0, 0.62), "mass": 26.0, "material": &"metal", "color": Color(0.16, 0.22, 0.20), "model": "res://assets/props/city/lixeira.glb"},
	{"id": &"barrel", "size": Vector3(0.55, 0.95, 0.55), "mass": 34.0, "material": &"metal", "color": Color(0.55, 0.42, 0.10), "explosive": true, "model": "res://assets/props/quaternius/Barrel.glb"},
	{"id": &"chair", "size": Vector3(0.5, 0.9, 0.5), "mass": 6.0, "material": &"plastic", "color": Color(0.30, 0.10, 0.10), "model": "res://assets/props/quaternius/Chair_1.glb"},
	{"id": &"bike", "size": Vector3(0.4, 1.0, 1.7), "mass": 12.0, "material": &"metal", "color": Color(0.12, 0.12, 0.16), "model": "res://assets/props/city/bicicleta.glb"},
	{"id": &"sign", "size": Vector3(0.9, 1.6, 0.1), "mass": 9.0, "material": &"metal", "color": Color(0.75, 0.72, 0.35), "model": "res://assets/props/street/Sign_Stop.glb", "rot_y": -PI * 0.5},
	{"id": &"canister", "size": Vector3(0.34, 0.46, 0.22), "mass": 5.0, "material": &"metal", "color": Color(0.72, 0.22, 0.10), "model": "res://assets/props/survival/GasCan.glb"},
]

static var _prop_materials: Dictionary = {}
static var _prop_meshes: Dictionary = {}


static func prop_material(kind: Dictionary) -> StandardMaterial3D:
	var id: StringName = kind["id"]
	if _prop_materials.has(id):
		return _prop_materials[id] as StandardMaterial3D
	var mesh: Mesh = prop_mesh(kind)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.72
	mat.metallic = 0.25 if kind["material"] == &"metal" else 0.0
	if kind["material"] == &"metal":
		mat.normal_enabled = true
		mat.normal_texture = ProceduralTextures.panel_normal(64)
		mat.normal_scale = 0.35
	_prop_materials[id] = mat
	return mat


static func prop_mesh(kind: Dictionary) -> Mesh:
	var id: StringName = kind["id"]
	if _prop_meshes.has(id):
		return _prop_meshes[id] as Mesh
	var model_path: String = String(kind.get("model", ""))
	if not model_path.is_empty():
		var rot_y: float = float(kind.get("rot_y", 0.0))
		var baked: Mesh = StreetFurniture.bake_glb(
			model_path, float((kind["size"] as Vector3).y),
			"prop_" + String(id), rot_y, true, true)
		if baked != null:
			_prop_meshes[id] = baked
			return baked
	var fb: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/loot_crate_fallback.glb",
		"", Vector3.ONE, true, false, true)
	_prop_meshes[id] = fb
	return fb


static func prop_radius(kind: Dictionary) -> float:
	var size: Vector3 = kind["size"]
	return Vector2(size.x, size.z).length() * 0.5


static func populate_chunk(chunk_node: Node3D, coord: Vector2i,
		transit: TransitNetwork, player: Node3D) -> int:
	if chunk_node == null:
		return 0
	var origin: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(coord) ^ 0x1B0B
	var count: int = rng.randi_range(PROPS_PER_CHUNK_MIN, PROPS_PER_CHUNK_MAX)
	var spawned: int = 0
	var footprints: Array[AABB] = chunk_footprints(chunk_node)
	if footprints.is_empty() and WorldBuilder.can_build_at(origin.x, origin.z):
		push_warning("Chunk %s: keine Gebaeude-Grundflaechen fuer Prop-Platzierung" % chunk_node.name)
	var attempts: int = 0
	var max_attempts: int = count * 8
	var spread: float = WorldBuilder.get_chunk_size() * 0.46
	while spawned < count and attempts < max_attempts:
		attempts += 1
		var kind: Dictionary = PROP_KINDS[rng.randi() % PROP_KINDS.size()]
		var pos: Vector3 = origin + Vector3(
			rng.randf_range(-spread, spread), 0.0, rng.randf_range(-spread, spread))
		if WorldBuilder.is_river_only(pos.x, pos.z):
			continue
		var rad: float = prop_radius(kind)
		if transit != null and inside_transit_carve(transit, pos, rad):
			continue
		if overlaps_footprint(footprints, pos, rad):
			continue
		pos.y = WorldBuilder.ground_height(pos.x, pos.z) + float(kind["size"].y) * 0.5 + 0.05
		spawn_prop(kind, pos, chunk_node, player)
		spawned += 1
	return spawned


static func chunk_footprints(chunk_node: Node3D) -> Array[AABB]:
	var out: Array[AABB] = []
	if chunk_node == null:
		return out
	var chunk_pos: Vector3 = chunk_node.global_transform.origin \
		if chunk_node.is_inside_tree() else chunk_node.position
	for body in chunk_node.find_children("*", "StaticBody3D", true, false):
		var body3d := body as StaticBody3D
		if String(body3d.name).begins_with("GroundBody") \
				or String(body3d.name).begins_with("WaterBody"):
			continue
		for child in body3d.get_children():
			if not (child is CollisionShape3D):
				continue
			var shape := (child as CollisionShape3D).shape
			if not (shape is BoxShape3D):
				continue
			var size: Vector3 = (shape as BoxShape3D).size
			if size.y <= 0.01:
				continue
			var center: Vector3 = body3d.position + chunk_pos
			out.append(AABB(
				Vector3(center.x - size.x * 0.5, 0.0, center.z - size.z * 0.5),
				Vector3(size.x, 0.0, size.z)))
	return out


static func overlaps_footprint(footprints: Array[AABB], pos: Vector3, margin: float) -> bool:
	for box: AABB in footprints:
		if pos.x >= box.position.x - margin and pos.x <= box.position.x + box.size.x + margin \
				and pos.z >= box.position.z - margin and pos.z <= box.position.z + box.size.z + margin:
			return true
	return false


static func inside_transit_carve(transit: TransitNetwork, pos: Vector3, radius: float) -> bool:
	if transit == null:
		return false
	for rect: Rect2 in transit.carve_rects:
		if rect.grow(radius).has_point(Vector2(pos.x, pos.z)):
			return true
	return false


static func make_interactive(prop: PhysicsProp3D, player: Node3D) -> void:
	prop.set_meta(&"interactive", true)
	var picker: Callable = func(_who: Node3D) -> void:
		if player != null and is_instance_valid(player) and player.has_method("pickup_canister"):
			player.call("pickup_canister")
		prop.queue_free()
	prop.set_meta(&"on_interact", picker)


static func spawn_prop(kind: Dictionary, pos: Vector3, parent: Node3D,
		player: Node3D = null) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	prop.prop_id = kind["id"]
	prop.material_hint = kind["material"]
	prop.mass = kind["mass"]
	prop.explosive = bool(kind.get("explosive", false))
	var size: Vector3 = kind["size"]
	var mi := MeshInstance3D.new()
	mi.mesh = prop_mesh(kind)
	mi.material_override = prop_material(kind)
	mi.visibility_range_end = 115.0
	mi.visibility_range_end_margin = 8.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	prop.add_child(cs)
	parent.add_child(prop)
	if prop.is_inside_tree():
		prop.global_position = pos
	else:
		prop.position = pos
	if kind["id"] == &"canister":
		make_interactive(prop, player)
	return prop
