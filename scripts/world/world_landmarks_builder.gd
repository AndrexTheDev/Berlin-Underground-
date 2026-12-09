class_name WorldLandmarksBuilder
extends RefCounted
## Prozedurale & Asset-gestuetzte Berliner Welt-Requisiten pro Chunk und Park:
##  * Kriegs-/Industrieruinen mit Backstein-Normalmap & begehbarem Schutt
##  * Kaputte / ausgebrannte Autowracks (aus echten Fahrzeug-GLBs, ohne Raeder,
##    mit rostiger/verrusster Optik & plünderbarem Kofferraum [E])
##  * Begehbare Baumhaeuser auf Plattform + Pfosten + Dach + Leiter [E] + Kiste
##  * Baustellen-Container, Skate-Rampen, Graffiti-Waende & Sperrmuellhaufen

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}
static var _wreck_glbs: Dictionary = {}

const WRECK_SKINS: Array[String] = [
	"res://assets/vehicles/models/sedan.glb",
	"res://assets/vehicles/models/van.glb",
	"res://assets/vehicles/models/taxi.glb",
	"res://assets/vehicles/models/suv.glb",
	"res://assets/vehicles/models/truck.glb",
]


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


static func build_for_chunk(chunk_node: Node3D, coord: Vector2i,
		footprints: Array[AABB], transit: TransitNetwork) -> int:
	if chunk_node == null or not is_instance_valid(chunk_node):
		return 0
	var root := Node3D.new()
	root.name = "WorldLandmarks"
	chunk_node.add_child(root)

	if coord == Vector2i(-1, 0):
		var tx: float = -278.9
		var tz: float = 78.7
		var ty: float = WorldBuilder.ground_height(tx, tz)
		var local_turm: Vector3 = Vector3(tx, ty, tz) - _chunk_origin(chunk_node)
		build_fernsehturm(root, local_turm)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, 9104))
	var origin: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var spread: float = WorldBuilder.get_chunk_size() * 0.42
	var built: int = 0
	var placed: Array[Vector2] = []
	var target_count: int = 2 if ((abs(coord.x + coord.y) % 2) == 0) else 1

	for attempt: int in range(18):
		if built >= target_count:
			break
		var px: float = origin.x + rng.randf_range(-spread, spread)
		var pz: float = origin.z + rng.randf_range(-spread, spread)
		var pos := Vector3(px, 0.0, pz)
		if not _is_spot_clear(pos, 5.2, footprints, transit, placed):
			continue
		pos.y = WorldBuilder.ground_height(px, pz)
		var local_pos: Vector3 = pos - _chunk_origin(chunk_node)
		var kind_roll: int = (abs(coord.x * 7 + coord.y * 13) + attempt) % 6
		match kind_roll:
			0:
				build_car_wreck(root, local_pos, rng.randf_range(0.0, TAU), rng.randi())
			1:
				build_ruin(root, local_pos, rng.randf_range(0.0, TAU), rng)
			2:
				build_construction_site(root, local_pos, rng.randf_range(0.0, TAU))
			3:
				build_junk_pile(root, local_pos, rng.randf_range(0.0, TAU))
			4:
				if WorldBuilder.is_park(px, pz) or (abs(coord.x + coord.y) % 2 == 0):
					build_treehouse_at(root, local_pos, rng.randf_range(0.0, TAU))
				else:
					build_skate_ramp(root, local_pos, rng.randf_range(0.0, TAU))
			5:
				build_berlin_wall_remnant(root, local_pos, rng.randf_range(0.0, TAU))
		placed.append(Vector2(px, pz))
		built += 1
	return built


static func _chunk_origin(chunk_node: Node3D) -> Vector3:
	return chunk_node.global_transform.origin if chunk_node.is_inside_tree() else chunk_node.position


static func _is_spot_clear(pos: Vector3, radius: float, footprints: Array[AABB],
		transit: TransitNetwork, placed: Array[Vector2]) -> bool:
	if WorldBuilder.is_river(pos.x, pos.z) or WorldBuilder.is_street(pos.x, pos.z):
		return false
	if WorldBuilder.is_reserved(pos.x, pos.z):
		return false
	if transit != null and ChunkPropSpawner.inside_transit_carve(transit, pos, radius):
		return false
	if ChunkPropSpawner.overlaps_footprint(footprints, pos, radius):
		return false
	var p2 := Vector2(pos.x, pos.z)
	for existing: Vector2 in placed:
		if existing.distance_to(p2) < 18.0:
			return false
	return true


## 1. Verrostetes / ausgebranntes Autowrack mit durchsuchbarem Kofferraum ([E]).
static func build_car_wreck(parent: Node3D, local_pos: Vector3, yaw: float,
		seed_val: int = 0) -> Node3D:
	var wreck := Node3D.new()
	wreck.name = "CarWreck_%d" % abs(seed_val % 9999)
	wreck.position = local_pos
	wreck.rotation = Vector3(0.06, yaw, -0.09)
	parent.add_child(wreck)

	var body := StaticBody3D.new()
	body.name = "WreckInteract_%d" % abs(seed_val % 9999)
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.85, 1.05, 4.10)
	cs.shape = box
	cs.position = Vector3(0.0, 0.45, 0.0)
	body.add_child(cs)
	body.set_meta(&"interactive", true)
	body.set_meta(&"on_interact", Callable(WorldLandmarksBuilder, "_on_wreck_searched").bind(body))
	wreck.add_child(body)

	var rust_mat := _mat("wreck_rust", Color(0.24, 0.16, 0.12), 0.92, 0.35, "panel")
	var model_path: String = WRECK_SKINS[abs(seed_val) % WRECK_SKINS.size()]
	var used_glb: bool = false
	if ResourceLoader.exists(model_path):
		var ps: PackedScene = _wreck_glbs.get(model_path, null) as PackedScene
		if ps == null:
			ps = load(model_path) as PackedScene
			if ps != null:
				_wreck_glbs[model_path] = ps
		if ps != null:
			var vis := ps.instantiate() as Node3D
			if vis != null:
				vis.scale = Vector3.ONE * 1.22
				vis.position = Vector3(0.0, -0.18, 0.0)
				_strip_wheels_and_char(vis, rust_mat)
				wreck.add_child(vis)
				used_glb = true
	if not used_glb:
		_add_box_mesh(wreck, "Hull", _box_mesh("wreck_hull", Vector3(1.80, 0.68, 4.00)),
			rust_mat, Vector3(0.0, 0.34, 0.0), Vector3.ZERO)
		_add_box_mesh(wreck, "Cabin", _box_mesh("wreck_cab", Vector3(1.56, 0.56, 1.95)),
			rust_mat, Vector3(0.0, 0.88, -0.15), Vector3(0.0, 0.0, 0.04))
	# Ausgebrannte Motorhaube / Achsbruch-Requisit neben dem Wrack.
	_add_box_mesh(wreck, "HoodLoose", _box_mesh("wreck_hood", Vector3(1.35, 0.06, 1.15)),
		_mat("wreck_char", Color(0.11, 0.11, 0.12), 0.94, 0.25, "panel"),
		Vector3(0.42, 0.72, 1.38), Vector3(-0.38, 0.20, 0.12))
	return wreck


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


static func _on_wreck_searched(who: Node3D, body: Node) -> void:
	if body == null or not is_instance_valid(body):
		return
	var hud: Variant = who.get("_hud") if who != null else null
	if body.get_meta(&"looted", false):
		if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
			hud.call("show_toast", "Autowrack ist bereits ausgeschlachtet.", 1.8)
		return
	body.set_meta(&"looted", true)
	var gs: Node = _resolve_gamestate(body)
	var added_scrap: bool = false
	if gs != null:
		var loot_inv: Variant = gs.get("loot_inventory")
		if loot_inv != null and loot_inv.has_method("add_item_by_id"):
			added_scrap = bool(loot_inv.call("add_item_by_id", "scrap_metal", 1))
		if not added_scrap and gs.has_method("add_money"):
			gs.call("add_money", 28)
	if body is Node3D and (body as Node3D).is_inside_tree():
		AudioDirector.play_at(&"metal", (body as Node3D).global_position, 0.55, 0.88)
	if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
		hud.call("show_toast",
			"Wrack gepluendert: +1 Altmetall" if added_scrap else "Wrack gepluendert: +28 EUR", 2.2)


## 2. Berliner Kriegs-/Industrieruine mit Backsteinmauern, Fensterbruch & Trümmern.
static func build_ruin(parent: Node3D, local_pos: Vector3, yaw: float,
		rng: RandomNumberGenerator) -> Node3D:
	var ruin := Node3D.new()
	ruin.name = "UrbanRuin"
	ruin.position = local_pos
	ruin.rotation.y = yaw
	parent.add_child(ruin)

	var brick := _mat("ruin_brick", Color(0.54, 0.33, 0.25), 0.90, 0.0, "brick")
	var concrete := _mat("ruin_conc", Color(0.42, 0.43, 0.42), 0.92, 0.0, "asphalt")
	var steel := _mat("ruin_steel", Color(0.32, 0.21, 0.16), 0.82, 0.45, "panel")

	_add_solid_box(ruin, "WallNorth", Vector3(5.6, 3.2, 0.45), brick, Vector3(0.0, 1.6, -2.2))
	_add_solid_box(ruin, "WallWest", Vector3(0.45, 2.5, 4.4), brick, Vector3(-2.6, 1.25, 0.0))
	_add_solid_box(ruin, "WallEastStump", Vector3(0.45, 1.35, 2.6), brick, Vector3(2.6, 0.675, -0.9))
	_add_box_mesh(ruin, "BeamFallen", _box_mesh("ruin_beam", Vector3(4.6, 0.22, 0.22)),
		steel, Vector3(0.3, 1.45, -0.4), Vector3(0.18, 0.24, -0.52))
	_add_solid_box(ruin, "RubbleHeap", Vector3(2.6, 0.65, 2.2), concrete,
		Vector3(rng.randf_range(-0.6, 0.6), 0.32, 0.9))
	_place_prop_glb(ruin, "res://assets/props/berlin_city/retro_urban/wall-broken-type-a.glb",
		Vector3(1.2, 0.0, 2.1), Vector3(0.0, 0.15, 0.0), Vector3.ONE * 3.0)
	_place_prop_glb(ruin, "res://assets/props/berlin_city/retro_urban/detail-barrier-strong-damaged.glb",
		Vector3(-1.4, 0.0, 2.2), Vector3(0.0, -0.25, 0.0), Vector3.ONE * 2.5)
	return ruin


## 3. Begehbares Baumhaus mit Plattform, Gelaender, Dach, Leiter [E] & Kiste.
static func build_treehouse_at(parent: Node3D, local_pos: Vector3, yaw: float = 0.0) -> Node3D:
	var th := Node3D.new()
	th.name = "Treehouse"
	th.position = local_pos
	th.rotation.y = yaw
	parent.add_child(th)

	var bark := _mat("th_bark", Color(0.30, 0.21, 0.13), 0.92, 0.0, "plaster")
	var wood := _mat("th_wood", Color(0.56, 0.40, 0.22), 0.80, 0.0, "plaster")
	var leaf := _mat("th_leaf", Color(0.19, 0.38, 0.16), 0.88, 0.0, "plaster")
	var tin := _mat("th_tin", Color(0.34, 0.42, 0.36), 0.72, 0.30, "panel")

	# Stuetzender grosser Parkbaum + Krone
	_add_solid_cyl(th, "Trunk", 0.48, 0.62, 6.2, bark, Vector3(-1.35, 3.1, -1.2),
		"res://assets/models/generated/props/landmark_tree_trunk.glb")
	_add_box_mesh(th, "CanopyMain",
		_glb_mesh("th_canopy", "res://assets/models/generated/props/landmark_tree_canopy.glb"),
		leaf, Vector3(-0.8, 6.3, -0.8), Vector3(0.04, 0.35, -0.05))
	# Plattform in 3.2 m Hoehe + 4 Eckpfosten
	_add_solid_box(th, "Deck", Vector3(3.4, 0.22, 3.4), wood, Vector3(0.0, 3.2, 0.0))
	for sx: float in [-1.5, 1.5]:
		for sz: float in [-1.5, 1.5]:
			_add_solid_box(th, "Post_%d_%d" % [int(sx * 10), int(sz * 10)],
				Vector3(0.18, 3.2, 0.18), wood, Vector3(sx, 1.6, sz))
	var has_cabin: bool = _place_prop_glb(th,
		"res://assets/props/berlin_details/treehouse_cabin.glb",
		Vector3(0.0, 3.30, 0.0), Vector3.ZERO, Vector3.ONE)
	if not has_cabin:
		# Fallback Bruestung + schraeges Wellblechdach
		_add_solid_box(th, "RailBack", Vector3(3.4, 0.95, 0.14), wood, Vector3(0.0, 3.78, -1.62))
		_add_solid_box(th, "RailLeft", Vector3(0.14, 0.95, 3.2), wood, Vector3(-1.62, 3.78, 0.0))
		_add_solid_box(th, "RailRight", Vector3(0.14, 0.95, 3.2), wood, Vector3(1.62, 3.78, 0.0))
		_add_box_mesh(th, "Roof", _box_mesh("th_roof", Vector3(3.7, 0.14, 3.8)),
			tin, Vector3(0.0, 5.15, 0.0), Vector3(0.18, 0.0, 0.0))
	else:
		_add_solid_box(th, "RailBack", Vector3(3.4, 0.95, 0.14), wood, Vector3(0.0, 3.78, -1.62), Vector3.ZERO, false)
		_add_solid_box(th, "RailLeft", Vector3(0.14, 0.95, 3.2), wood, Vector3(-1.62, 3.78, 0.0), Vector3.ZERO, false)
		_add_solid_box(th, "RailRight", Vector3(0.14, 0.95, 3.2), wood, Vector3(1.62, 3.78, 0.0), Vector3.ZERO, false)

	# Leiter an der Vorderseite (+Z): Holme + Sprossen als 1 gemeinsames ArrayMesh.
	var ladder_mi := MeshInstance3D.new()
	ladder_mi.name = "LadderMesh"
	ladder_mi.mesh = _ladder_mesh()
	ladder_mi.material_override = wood
	ladder_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ladder_mi.visibility_range_end = 95.0
	th.add_child(ladder_mi)

	_attach_ladder_interact(th, "LadderUp_Treehouse", Vector3(0.0, 1.1, 1.95), Vector3(0.0, 3.45, 0.4))
	_attach_ladder_interact(th, "LadderDown_Treehouse", Vector3(0.0, 3.65, 1.48), Vector3(0.0, 0.25, 2.35))
	_attach_treehouse_crate(th, Vector3(-0.95, 3.31, -0.95))
	return th


static func _attach_treehouse_crate(th: Node3D, local_pos: Vector3) -> void:
	var crate := StaticBody3D.new()
	crate.name = "TreehouseCrate"
	crate.position = local_pos
	crate.collision_layer = 1
	crate.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.68, 0.48, 0.52)
	cs.shape = box
	cs.position = Vector3(0.0, 0.24, 0.0)
	crate.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = _glb_mesh("th_crate", "res://assets/models/generated/props/loot_crate_fallback.glb",
		Vector3(0.76, 0.74, 0.86))
	mi.material_override = _mat("th_crate_mat", Color(0.50, 0.34, 0.16), 0.78, 0.0, "plaster")
	mi.position = Vector3(0.0, 0.24, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 95.0
	crate.add_child(mi)
	crate.set_meta(&"interactive", true)
	crate.set_meta(&"on_interact", Callable(WorldLandmarksBuilder, "_on_treehouse_crate_looted").bind(crate))
	th.add_child(crate)


static func _on_treehouse_crate_looted(who: Node3D, crate: Node) -> void:
	if crate == null or not is_instance_valid(crate):
		return
	var hud: Variant = who.get("_hud") if who != null else null
	if crate.get_meta(&"looted", false):
		if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
			hud.call("show_toast", "Baumhaus-Kiste ist leer.", 1.6)
		return
	crate.set_meta(&"looted", true)
	var gs: Node = _resolve_gamestate(crate)
	var item_ok: bool = false
	if gs != null:
		var loot_inv: Variant = gs.get("loot_inventory")
		if loot_inv != null and loot_inv.has_method("add_item_by_id"):
			item_ok = bool(loot_inv.call("add_item_by_id", "bandage", 1))
		if gs.has_method("add_money"):
			gs.call("add_money", 35)
	if crate is Node3D and (crate as Node3D).is_inside_tree():
		AudioDirector.play_at(&"wood", (crate as Node3D).global_position, 0.55, 1.04)
	if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
		hud.call("show_toast",
			"Baumhaus-Kiste: +1 Verband & +35 EUR" if item_ok else "Baumhaus-Kiste: +35 EUR", 2.2)


static func _attach_ladder_interact(th: Node3D, node_name: String,
		pos: Vector3, dest_local: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.55
	cs.shape = sph
	body.add_child(cs)
	body.set_meta(&"interactive", true)
	body.set_meta(&"on_interact", func(who: Node3D) -> void:
		if who == null or not is_instance_valid(who):
			return
		if who.has_method("play_action"):
			who.call("play_action", "climb_ladder", 0.95)
		who.global_position = th.to_global(dest_local)
		if who is CharacterBody3D:
			(who as CharacterBody3D).velocity = Vector3.ZERO
		if who.is_inside_tree():
			AudioDirector.play_at(&"wood", who.global_position, 0.50, 1.05))
	th.add_child(body)


## 4. Baustellen-Container + Warnbake + Rohrstapel.
static func build_construction_site(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var site := Node3D.new()
	site.name = "ConstructionSite"
	site.position = local_pos
	site.rotation.y = yaw
	parent.add_child(site)
	var blue := _mat("site_cont", Color(0.16, 0.34, 0.52), 0.72, 0.35, "panel")
	var warn := _mat("site_warn", Color(0.90, 0.42, 0.12), 0.65, 0.0, "panel")
	_add_solid_box(site, "Container", Vector3(2.4, 2.5, 5.2), blue, Vector3(0.0, 1.25, 0.0))
	var has_bar: bool = _place_prop_glb(site,
		"res://assets/props/berlin_city/city_roads/construction-barrier.glb",
		Vector3(2.1, 0.0, -1.2), Vector3(0.0, PI * 0.5, 0.0), Vector3.ONE * 8.5)
	_place_prop_glb(site,
		"res://assets/props/berlin_city/city_roads/construction-barrier.glb",
		Vector3(2.1, 0.0, 1.2), Vector3(0.0, PI * 0.5, 0.0), Vector3.ONE * 8.5)
	_place_prop_glb(site,
		"res://assets/props/berlin_city/city_roads/construction-cone.glb",
		Vector3(2.5, 0.0, 0.0), Vector3.ZERO, Vector3.ONE * 8.5)
	_place_prop_glb(site,
		"res://assets/props/berlin_city/retro_urban/pallet.glb",
		Vector3(-2.1, 0.0, 0.8), Vector3.ZERO, Vector3.ONE * 1.25)
	_place_prop_glb(site,
		"res://assets/props/berlin_city/retro_urban/scaffolding-structure.glb",
		Vector3(0.0, 2.5, 0.0), Vector3.ZERO, Vector3(2.4, 2.8, 5.0))
	_add_solid_box(site, "BarrierA", Vector3(1.8, 0.95, 0.16), warn, Vector3(2.1, 0.48, -1.2), Vector3.ZERO, not has_bar)
	_add_solid_box(site, "BarrierB", Vector3(1.8, 0.95, 0.16), warn, Vector3(2.1, 0.48, 1.2), Vector3.ZERO, not has_bar)
	var beacon := MeshInstance3D.new()
	beacon.name = "ConstructionBeacon"
	beacon.mesh = _cyl_mesh("site_beacon", 0.16, 0.16, 0.28)
	beacon.material_override = _beacon_mat("beacon_amber", Color(1.0, 0.62, 0.08), 1.85, 0.20, 3.2)
	beacon.position = Vector3(1.05, 2.66, 2.35)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.visibility_range_end = 160.0
	site.add_child(beacon)
	return site


## 5. Fahrbare Kiez-Skate-Rampe mit Stahl-Coping.
static func build_skate_ramp(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var ramp := Node3D.new()
	ramp.name = "SkateRamp"
	ramp.position = local_pos
	ramp.rotation.y = yaw
	parent.add_child(ramp)
	var ply := _mat("ramp_ply", Color(0.58, 0.44, 0.28), 0.78, 0.0, "plaster")
	var steel := _mat("ramp_steel", Color(0.62, 0.64, 0.68), 0.45, 0.75, "panel")
	var has_ramp: bool = _place_prop_glb(ramp,
		"res://assets/props/berlin_details/skate_ramp.glb",
		Vector3(0.0, 0.0, -0.45), Vector3.ZERO, Vector3(1.15, 0.92, 1.35))
	_add_solid_box(ramp, "Slope", Vector3(3.2, 0.18, 3.0), ply,
		Vector3(0.0, 0.55, 0.0), Vector3(-0.34, 0.0, 0.0), not has_ramp)
	_add_solid_box(ramp, "DeckTop", Vector3(3.2, 1.05, 1.2), ply,
		Vector3(0.0, 0.525, -1.9), Vector3.ZERO, not has_ramp)
	if not has_ramp:
		_add_box_mesh(ramp, "Coping", _cyl_mesh("ramp_coping", 0.045, 0.045, 3.22),
			steel, Vector3(0.0, 1.07, -1.32), Vector3(0.0, 0.0, PI * 0.5))
	return ramp


## 6. Berliner Sperrmuell- & Graffiti-Mauer-Insel.
static func build_junk_pile(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var pile := Node3D.new()
	pile.name = "KiezJunkPile"
	pile.position = local_pos
	pile.rotation.y = yaw
	parent.add_child(pile)
	var wall_mat := _mat("junk_wall", Color(0.56, 0.58, 0.56), 0.88, 0.0, "plaster")
	var sofa_mat := _mat("junk_sofa", Color(0.48, 0.24, 0.22), 0.90, 0.0, "plaster")
	var tire_mat := _mat("junk_tire", Color(0.12, 0.12, 0.14), 0.85, 0.0, "asphalt")
	_add_solid_box(pile, "GraffitiWall", Vector3(3.8, 2.2, 0.28), wall_mat, Vector3(0.0, 1.1, -1.1))
	var has_couch: bool = _place_prop_glb(pile,
		"res://assets/props/berlin_city/quaternius_detail/Couch_Medium1.glb",
		Vector3(-0.3, 0.0, 0.2), Vector3(0.0, 0.15, 0.0), Vector3.ONE)
	_add_solid_box(pile, "OldSofa", Vector3(1.85, 0.72, 0.85), sofa_mat, Vector3(-0.3, 0.36, 0.2), Vector3.ZERO, not has_couch)
	_place_prop_glb(pile,
		"res://assets/props/berlin_city/retro_urban/detail-dumpster-open.glb",
		Vector3(1.4, 0.0, -0.35), Vector3(0.0, -0.4, 0.0), Vector3.ONE * 2.5)
	_add_solid_cyl(pile, "TireStack", 0.38, 0.38, 0.56, tire_mat, Vector3(1.15, 0.28, 0.45),
		"res://assets/models/generated/props/tire_stack.glb")
	return pile


## 7. Berliner Mauerrest-Segment mit L-Fuss, Betonpatina & Graffitistreifen.
static func build_berlin_wall_remnant(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var wall := Node3D.new()
	wall.name = "BerlinWallRemnant"
	wall.position = local_pos
	wall.rotation.y = yaw
	parent.add_child(wall)
	var conc := _mat("wall_conc", Color(0.56, 0.56, 0.54), 0.90, 0.0, "asphalt")
	var pipe := _mat("wall_pipe", Color(0.68, 0.66, 0.62), 0.65, 0.15, "panel")
	var art := _mat("wall_art", Color(0.22, 0.64, 0.78), 0.82, 0.0, "plaster")
	var has_wall: bool = false
	for wx: float in [-1.2, 0.0, 1.2]:
		if _place_prop_glb(wall, "res://assets/props/berlin_details/berlin_wall.glb",
				Vector3(wx, 0.0, 0.0), Vector3.ZERO, Vector3(1.15, 1.0, 1.0)):
			has_wall = true
	_add_solid_box(wall, "WallBase", Vector3(3.6, 0.30, 1.3), conc, Vector3(0.0, 0.15, 0.0), Vector3.ZERO, not has_wall)
	_add_solid_box(wall, "WallSlab", Vector3(3.6, 3.25, 0.24), conc, Vector3(0.0, 1.78, 0.0), Vector3.ZERO, not has_wall)
	if not has_wall:
		_add_box_mesh(wall, "WallTopPipe", _cyl_mesh("wall_top_pipe", 0.16, 0.16, 3.62),
			pipe, Vector3(0.0, 3.45, 0.0), Vector3(0.0, 0.0, PI * 0.5))
		_add_box_mesh(wall, "WallMuralBand", _box_mesh("wall_mural", Vector3(3.2, 1.35, 0.04)),
			art, Vector3(0.0, 1.65, 0.14), Vector3.ZERO)
	return wall


## 8. Berliner Fernsehturm am echten Alexanderplatz-Standort (-278.9, 78.7).
static func build_fernsehturm(parent: Node3D, local_pos: Vector3) -> Node3D:
	var turm := Node3D.new()
	turm.name = "Fernsehturm"
	turm.position = local_pos
	parent.add_child(turm)
	var body := StaticBody3D.new()
	body.name = "FernsehturmCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs_base := CollisionShape3D.new()
	var cy_base := CylinderShape3D.new()
	cy_base.radius = 17.5
	cy_base.height = 14.0
	cs_base.shape = cy_base
	cs_base.position = Vector3(0.0, 7.0, 0.0)
	body.add_child(cs_base)
	var cs_shaft := CollisionShape3D.new()
	var cy_shaft := CylinderShape3D.new()
	cy_shaft.radius = 5.4
	cy_shaft.height = 200.0
	cs_shaft.shape = cy_shaft
	cs_shaft.position = Vector3(0.0, 100.0, 0.0)
	body.add_child(cs_shaft)
	turm.add_child(body)
	var placed: bool = _place_prop_glb(turm,
		"res://assets/props/berlin_details/fernsehturm_hi.glb",
		Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 1800.0, true)
	if not placed:
		_add_solid_cyl(turm, "FernsehturmShaftFB", 5.2, 7.0, 210.0,
			_mat("turm_conc", Color(0.76, 0.77, 0.78), 0.78, 0.05, "plaster"),
			Vector3(0.0, 105.0, 0.0),
			"res://assets/models/generated/props/fernsehturm_fallback.glb", true)
	var spire_beacon := MeshInstance3D.new()
	spire_beacon.name = "FernsehturmAviationBeacon"
	spire_beacon.mesh = _cyl_mesh("turm_spire_beacon", 1.15, 1.15, 2.4)
	spire_beacon.material_override = _beacon_mat("beacon_red", Color(1.0, 0.12, 0.08), 1.25, 0.25, 4.4)
	spire_beacon.position = Vector3(0.0, 218.2, 0.0)
	spire_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spire_beacon.visibility_range_end = 1800.0
	turm.add_child(spire_beacon)
	var cafe_ring := MeshInstance3D.new()
	cafe_ring.name = "FernsehturmPanoramaRing"
	cafe_ring.mesh = _cyl_mesh("turm_cafe_ring", 15.85, 15.85, 4.4)
	cafe_ring.material_override = _beacon_mat("beacon_gold", Color(1.0, 0.84, 0.48), 0.12, 0.95, 1.45)
	cafe_ring.position = Vector3(0.0, 156.5, 0.0)
	cafe_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cafe_ring.visibility_range_end = 1800.0
	turm.add_child(cafe_ring)
	return turm


static func _place_prop_glb(parent: Node3D, path: String, pos: Vector3,
		rot: Vector3, scl: Vector3, vis_end: float = 95.0,
		keep_shadow: bool = false) -> bool:
	if not ResourceLoader.exists(path):
		return false
	var ps: PackedScene = _wreck_glbs.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_wreck_glbs[path] = ps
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


static func _resolve_gamestate(node: Node) -> Node:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().root.get_node_or_null("GameState")
