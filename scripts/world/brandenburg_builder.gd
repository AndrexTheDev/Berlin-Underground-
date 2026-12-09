class_name BrandenburgBuilder
extends RefCounted
## Brandenburger Umland & gemeinsame CC0-Vegetations-Bibliothek:
##  * Baut Chunks ausserhalb von `BerlinGeo.inside_city()` (Felder, Wiesen,
##    Sandwege, Doerfer/Hoefe mit Hauskollision und maerkische Waelder).
##  * Liefert normierte MultiMesh-Gruppen fuer saemtliche 26 CC0-Vegetations-
##    und 8 Brandenburg-GLBs (inkl. Berliner Park-Unterholz & Seerosen).

const VEG_DIR: String = "res://assets/props/vegetation/"
const BB_DIR: String = "res://assets/props/brandenburg/"

const TREE_CATALOG: Array[Dictionary] = [
	{"key": "birch_1", "file": "BirchTree_1.glb", "height": 11.5, "biome": "all"},
	{"key": "birch_2", "file": "BirchTree_2.glb", "height": 12.2, "biome": "all"},
	{"key": "common_1", "file": "CommonTree_1.glb", "height": 10.5, "biome": "all"},
	{"key": "common_2", "file": "CommonTree_2.glb", "height": 11.8, "biome": "all"},
	{"key": "common_3", "file": "CommonTree_3.glb", "height": 12.6, "biome": "all"},
	{"key": "pine_1", "file": "PineTree_1.glb", "height": 12.8, "biome": "forest"},
	{"key": "pine_2", "file": "PineTree_2.glb", "height": 14.2, "biome": "forest"},
	{"key": "pine_3", "file": "PineTree_3.glb", "height": 13.5, "biome": "forest"},
	{"key": "willow_1", "file": "Willow_1.glb", "height": 10.2, "biome": "water"},
	{"key": "willow_2", "file": "Willow_2.glb", "height": 11.4, "biome": "water"},
]

const UNDERBRUSH_CATALOG: Array[Dictionary] = [
	{"key": "bush_1", "file": "Bush_1.glb", "height": 1.65},
	{"key": "bush_2", "file": "Bush_2.glb", "height": 1.50},
	{"key": "bush_berries", "file": "BushBerries_1.glb", "height": 1.75},
	{"key": "grass", "file": "Grass.glb", "height": 0.90},
	{"key": "grass_short", "file": "Grass_Short.glb", "height": 0.48},
	{"key": "flowers", "file": "Flowers.glb", "height": 0.72},
	{"key": "plant_1", "file": "Plant_1.glb", "height": 0.75},
	{"key": "plant_2", "file": "Plant_2.glb", "height": 1.35},
	{"key": "mushroom_1", "file": "Mushroom_1.glb", "height": 0.28},
	{"key": "mushroom_2", "file": "Mushroom_2.glb", "height": 0.34},
	{"key": "rock_moss", "file": "Rock_Moss_1.glb", "height": 1.25},
	{"key": "tree_stump", "file": "TreeStump.glb", "height": 0.78},
	{"key": "wood_log", "file": "WoodLog.glb", "height": 0.72},
]

const CROP_CATALOG: Array[Dictionary] = [
	{"key": "wheat_1", "file": "Wheat_1.glb", "height": 1.25},
	{"key": "corn_3", "file": "Corn_3.glb", "height": 2.15},
]

const BUILDING_CATALOG: Array[Dictionary] = [
	{"key": "bb_1story", "file": "1Story_Mat.glb", "height": 4.8, "footprint": Vector3(6.8, 4.8, 6.8)},
	{"key": "bb_1gable", "file": "1Story_GableRoof_Mat.glb", "height": 5.4, "footprint": Vector3(6.6, 5.4, 7.2)},
	{"key": "bb_2gable", "file": "2Story_GableRoof_Mat.glb", "height": 7.8, "footprint": Vector3(6.8, 7.8, 7.2)},
	{"key": "bb_barn", "file": "BarnHouse_1.glb", "height": 7.4, "footprint": Vector3(5.8, 7.4, 7.2)},
	{"key": "bb_inn", "file": "VillageInn.glb", "height": 8.6, "footprint": Vector3(10.5, 8.6, 10.5)},
]

const FARM_PROP_CATALOG: Array[Dictionary] = [
	{"key": "bb_cart", "file": "Cart.glb", "height": 1.35},
	{"key": "bb_hay", "file": "Hay.glb", "height": 1.25},
	{"key": "bb_well", "file": "Well.glb", "height": 2.10},
]

static var _shared_mats: Dictionary = {}


static func mat_vertex(key: String, rough: float = 0.86) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.roughness = rough
	mat.metallic = 0.0
	_shared_mats[key] = mat
	return mat


static func veg_mesh(key: String, file: String, target_h: float, is_bb: bool = false) -> Mesh:
	var dir: String = BB_DIR if is_bb else VEG_DIR
	return StreetFurniture.bake_glb(dir + file, target_h, "veg_" + key, 0.0, true, false)


static func add_multimesh(parent: Node3D, node_name: String, mesh: Mesh,
		transforms: Array[Transform3D], vis_end: float = 0.0,
		cast_shadow: bool = false) -> void:
	if mesh == null or transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat_vertex("bb_vcol")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
		if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
	parent.add_child(mmi)


static func build_brandenburg_chunk(chunk_root: Node3D, coord: Vector2i,
		world_origin: Vector3) -> int:
	var size: float = WorldBuilder.CHUNK_SIZE
	_build_meadow_ground(chunk_root, coord, world_origin, size)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(coord.x * 131 + 17, coord.y * 97 + 53))
	var count: int = 0
	count += _build_village_cluster(chunk_root, rng, size)
	count += _build_crop_fields(chunk_root, rng, size)
	count += _build_brandenburg_woods(chunk_root, rng, size)
	return count


static func _build_meadow_ground(chunk_root: Node3D, coord: Vector2i,
		_world_origin: Vector3, size: float) -> void:
	var ground := MeshInstance3D.new()
	ground.name = "BrandenburgGround"
	ground.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/floor_quad_y_unit.glb",
		"", Vector3(size, 1.0, size), false, false, true)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.24, 0.34, 0.16) if ((coord.x + coord.y) % 2 == 0) \
		else Color(0.27, 0.36, 0.18)
	gmat.roughness = 0.94
	ground.material_override = gmat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(ground)

	# Maerkischer Sand-Feldweg durch den Chunk
	var road := MeshInstance3D.new()
	road.name = "CountryTrack"
	road.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/floor_quad_y_unit.glb",
		"", Vector3(6.5, 1.0, size), false, false, true)
	road.position = Vector3(0.0, 0.02, 0.0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.46, 0.39, 0.27)
	rmat.roughness = 0.95
	road.material_override = rmat
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(road)

	var body := StaticBody3D.new()
	body.name = "GroundBody_BB_%d_%d" % [coord.x, coord.y]
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size, 2.0, size)
	cs.shape = box
	cs.position = Vector3(0.0, -1.0, 0.0)
	body.add_child(cs)
	chunk_root.add_child(body)


static func _build_village_cluster(chunk_root: Node3D, rng: RandomNumberGenerator,
		size: float) -> int:
	if rng.randf() > 0.65:
		return 0
	var placed: int = 0
	var bodies := Node3D.new()
	bodies.name = "BrandenburgVillage"
	chunk_root.add_child(bodies)
	var num_houses: int = rng.randi_range(2, 4)
	var half: float = size * 0.36
	for i: int in range(num_houses):
		var spec: Dictionary = BUILDING_CATALOG[rng.randi() % BUILDING_CATALOG.size()]
		var mesh: Mesh = veg_mesh(String(spec["key"]), String(spec["file"]),
			float(spec["height"]), true)
		if mesh == null:
			continue
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var px: float = side * rng.randf_range(16.0, half)
		var pz: float = rng.randf_range(-half, half)
		var yaw: float = (PI * 0.5) if side < 0.0 else (-PI * 0.5)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [String(spec["key"]), i]
		mi.mesh = mesh
		mi.material_override = mat_vertex("bb_vcol")
		mi.position = Vector3(px, 0.0, pz)
		mi.rotation.y = yaw
		bodies.add_child(mi)
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bshape := BoxShape3D.new()
		var fp: Vector3 = spec["footprint"] as Vector3
		bshape.size = fp
		cs.shape = bshape
		cs.position = Vector3(0.0, fp.y * 0.5, 0.0)
		sb.position = Vector3(px, 0.0, pz)
		sb.rotation.y = yaw
		sb.add_child(cs)
		bodies.add_child(sb)
		placed += 1
	for fspec: Dictionary in FARM_PROP_CATALOG:
		var fmesh: Mesh = veg_mesh(String(fspec["key"]), String(fspec["file"]),
			float(fspec["height"]), true)
		var fx: float = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(9.0, 22.0)
		var fz: float = rng.randf_range(-40.0, 40.0)
		add_multimesh(chunk_root, "BB_" + String(fspec["key"]), fmesh,
			[Transform3D(Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU), Vector3(fx, 0.0, fz))], 180.0)
		placed += 1
	return placed


static func _build_crop_fields(chunk_root: Node3D, rng: RandomNumberGenerator,
		size: float) -> int:
	var half: float = size * 0.42
	var total: int = 0
	for c_idx: int in range(CROP_CATALOG.size()):
		var spec: Dictionary = CROP_CATALOG[c_idx]
		var mesh: Mesh = veg_mesh(String(spec["key"]), String(spec["file"]), float(spec["height"]))
		var xfs: Array[Transform3D] = []
		var patch_x: float = (-32.0 if c_idx == 0 else 32.0) + rng.randf_range(-10.0, 10.0)
		var patch_z: float = rng.randf_range(-half * 0.4, half * 0.4)
		for row: int in range(6):
			for col: int in range(6):
				var p := Vector3(patch_x + float(row - 3) * 2.4, 0.0, patch_z + float(col - 3) * 2.4)
				if absf(p.x) < 7.0:
					continue
				xfs.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU), p))
		add_multimesh(chunk_root, "Crop_" + String(spec["key"]), mesh, xfs, 160.0)
		total += xfs.size()
	return total


static func _build_brandenburg_woods(chunk_root: Node3D, rng: RandomNumberGenerator,
		size: float) -> int:
	var half: float = size * 0.46
	var total: int = 0
	for ti: int in range(TREE_CATALOG.size()):
		var tspec: Dictionary = TREE_CATALOG[ti]
		var mesh: Mesh = veg_mesh(String(tspec["key"]), String(tspec["file"]), float(tspec["height"]))
		var xfs: Array[Transform3D] = []
		var num: int = rng.randi_range(3, 7)
		for k: int in range(num):
			var px: float = rng.randf_range(-half, half)
			if absf(px) < 9.0:
				px += 14.0 if px >= 0.0 else -14.0
			var pz: float = rng.randf_range(-half, half)
			var sc: float = rng.randf_range(0.85, 1.25)
			xfs.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc),
				Vector3(px, 0.0, pz)))
		add_multimesh(chunk_root, "BBTree_" + String(tspec["key"]), mesh, xfs, 420.0)
		total += xfs.size()
	for ui: int in range(UNDERBRUSH_CATALOG.size()):
		var uspec: Dictionary = UNDERBRUSH_CATALOG[ui]
		var umesh: Mesh = veg_mesh(String(uspec["key"]), String(uspec["file"]), float(uspec["height"]))
		var uxfs: Array[Transform3D] = []
		var num_u: int = rng.randi_range(4, 10)
		for k: int in range(num_u):
			var px: float = rng.randf_range(-half, half)
			if absf(px) < 6.0:
				continue
			var pz: float = rng.randf_range(-half, half)
			uxfs.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, rng.randf() * TAU),
				Vector3(px, 0.0, pz)))
		add_multimesh(chunk_root, "BBUnder_" + String(uspec["key"]), umesh, uxfs, 140.0)
		total += uxfs.size()
	return total
