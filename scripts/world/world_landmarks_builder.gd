class_name WorldLandmarksBuilder
extends RefCounted

const LandmarkFactory := preload("res://scripts/world/world_landmark_factory.gd")
const LandmarkInteractions := preload("res://scripts/world/world_landmark_interactions.gd")
## Prozedurale & Asset-gestuetzte Berliner Welt-Requisiten pro Chunk und Park:
##  * Kriegs-/Industrieruinen mit Backstein-Normalmap & begehbarem Schutt
##  * Kaputte / ausgebrannte Autowracks (aus echten Fahrzeug-GLBs, ohne Raeder,
##    mit rostiger/verrusster Optik & plünderbarem Kofferraum [E])
##  * Begehbare Baumhaeuser auf Plattform + Pfosten + Dach + Leiter [E] + Kiste
##  * Baustellen-Container, Skate-Rampen, Graffiti-Waende & Sperrmuellhaufen

const WRECK_SKINS: Array[String] = [
	"res://assets/vehicles/models/sedan.glb",
	"res://assets/vehicles/models/van.glb",
	"res://assets/vehicles/models/taxi.glb",
	"res://assets/vehicles/models/suv.glb",
	"res://assets/vehicles/models/truck.glb",
]

static func build_for_chunk(chunk_node: Node3D, coord: Vector2i,
		footprints: Array[AABB], transit: TransitNetwork) -> int:
	if chunk_node == null or not is_instance_valid(chunk_node):
		return 0
	var world_builder := LandmarkInteractions._get_autoload("WorldBuilder")
	if world_builder == null:
		return 0
	var root := Node3D.new()
	root.name = "WorldLandmarks"
	chunk_node.add_child(root)

	if coord == Vector2i(-1, 0):
		var tx: float = -278.9
		var tz: float = 78.7
		var ty: float = float(world_builder.call("ground_height", tx, tz))
		var local_turm: Vector3 = Vector3(tx, ty, tz) - _chunk_origin(chunk_node)
		build_fernsehturm(root, local_turm)

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(coord.x, coord.y, 9104))
	var origin: Vector3 = world_builder.call("chunk_to_world", coord.x, coord.y)
	var spread: float = float(world_builder.call("get_chunk_size")) * 0.42
	var built: int = 0
	var placed: Array[Vector2] = []
	var target_count: int = 2 if ((abs(coord.x + coord.y) % 2) == 0) else 1

	for attempt: int in range(18):
		if built >= target_count:
			break
		var px: float = origin.x + rng.randf_range(-spread, spread)
		var pz: float = origin.z + rng.randf_range(-spread, spread)
		var pos := Vector3(px, 0.0, pz)
		if not _is_spot_clear(pos, 5.2, footprints, transit, placed, world_builder):
			continue
		pos.y = float(world_builder.call("ground_height", px, pz))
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
				if bool(world_builder.call("is_park", px, pz)) or (abs(coord.x + coord.y) % 2 == 0):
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
		transit: TransitNetwork, placed: Array[Vector2], world_builder: Node) -> bool:
	if bool(world_builder.call("is_river", pos.x, pos.z)) or bool(world_builder.call("is_street", pos.x, pos.z)):
		return false
	if bool(world_builder.call("is_reserved", pos.x, pos.z)):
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
	body.set_meta(&"on_interact", Callable(LandmarkInteractions, "_on_wreck_searched").bind(body))
	wreck.add_child(body)

	var rust_mat := LandmarkFactory._mat("wreck_rust", Color(0.24, 0.16, 0.12), 0.92, 0.35, "panel")
	var model_path: String = WRECK_SKINS[abs(seed_val) % WRECK_SKINS.size()]
	var used_glb: bool = false
	var packed: PackedScene = LandmarkFactory._load_scene(model_path)
	if packed != null:
		var vis := packed.instantiate() as Node3D
		if vis != null:
			vis.scale = Vector3.ONE * 1.22
			vis.position = Vector3(0.0, -0.18, 0.0)
			LandmarkFactory._strip_wheels_and_char(vis, rust_mat)
			wreck.add_child(vis)
			used_glb = true
	if not used_glb:
		LandmarkFactory._add_box_mesh(wreck, "Hull", LandmarkFactory._box_mesh("wreck_hull", Vector3(1.80, 0.68, 4.00)),
			rust_mat, Vector3(0.0, 0.34, 0.0), Vector3.ZERO)
		LandmarkFactory._add_box_mesh(wreck, "Cabin", LandmarkFactory._box_mesh("wreck_cab", Vector3(1.56, 0.56, 1.95)),
			rust_mat, Vector3(0.0, 0.88, -0.15), Vector3(0.0, 0.0, 0.04))
	# Ausgebrannte Motorhaube / Achsbruch-Requisit neben dem Wrack.
	LandmarkFactory._add_box_mesh(wreck, "HoodLoose", LandmarkFactory._box_mesh("wreck_hood", Vector3(1.35, 0.06, 1.15)),
		LandmarkFactory._mat("wreck_char", Color(0.11, 0.11, 0.12), 0.94, 0.25, "panel"),
		Vector3(0.42, 0.72, 1.38), Vector3(-0.38, 0.20, 0.12))
	return wreck

## 2. Berliner Kriegs-/Industrieruine mit Backsteinmauern, Fensterbruch & Trümmern.
static func build_ruin(parent: Node3D, local_pos: Vector3, yaw: float,
		rng: RandomNumberGenerator) -> Node3D:
	var ruin := Node3D.new()
	ruin.name = "UrbanRuin"
	ruin.position = local_pos
	ruin.rotation.y = yaw
	parent.add_child(ruin)

	var brick := LandmarkFactory._mat("ruin_brick", Color(0.54, 0.33, 0.25), 0.90, 0.0, "brick")
	var concrete := LandmarkFactory._mat("ruin_conc", Color(0.42, 0.43, 0.42), 0.92, 0.0, "asphalt")
	var steel := LandmarkFactory._mat("ruin_steel", Color(0.32, 0.21, 0.16), 0.82, 0.45, "panel")

	LandmarkFactory._add_solid_box(ruin, "WallNorth", Vector3(5.6, 3.2, 0.45), brick, Vector3(0.0, 1.6, -2.2))
	LandmarkFactory._add_solid_box(ruin, "WallWest", Vector3(0.45, 2.5, 4.4), brick, Vector3(-2.6, 1.25, 0.0))
	LandmarkFactory._add_solid_box(ruin, "WallEastStump", Vector3(0.45, 1.35, 2.6), brick, Vector3(2.6, 0.675, -0.9))
	LandmarkFactory._add_box_mesh(ruin, "BeamFallen", LandmarkFactory._box_mesh("ruin_beam", Vector3(4.6, 0.22, 0.22)),
		steel, Vector3(0.3, 1.45, -0.4), Vector3(0.18, 0.24, -0.52))
	LandmarkFactory._add_solid_box(ruin, "RubbleHeap", Vector3(2.6, 0.65, 2.2), concrete,
		Vector3(rng.randf_range(-0.6, 0.6), 0.32, 0.9))
	LandmarkFactory._place_prop_glb(ruin, "res://assets/props/berlin_city/retro_urban/wall-broken-type-a.glb",
		Vector3(1.2, 0.0, 2.1), Vector3(0.0, 0.15, 0.0), Vector3.ONE * 3.0)
	LandmarkFactory._place_prop_glb(ruin, "res://assets/props/berlin_city/retro_urban/detail-barrier-strong-damaged.glb",
		Vector3(-1.4, 0.0, 2.2), Vector3(0.0, -0.25, 0.0), Vector3.ONE * 2.5)
	return ruin

## 3. Begehbares Baumhaus mit Plattform, Gelaender, Dach, Leiter [E] & Kiste.
static func build_treehouse_at(parent: Node3D, local_pos: Vector3, yaw: float = 0.0) -> Node3D:
	var th := Node3D.new()
	th.name = "Treehouse"
	th.position = local_pos
	th.rotation.y = yaw
	parent.add_child(th)

	var bark := LandmarkFactory._mat("th_bark", Color(0.30, 0.21, 0.13), 0.92, 0.0, "plaster")
	var wood := LandmarkFactory._mat("th_wood", Color(0.56, 0.40, 0.22), 0.80, 0.0, "plaster")
	var leaf := LandmarkFactory._mat("th_leaf", Color(0.19, 0.38, 0.16), 0.88, 0.0, "plaster")
	var tin := LandmarkFactory._mat("th_tin", Color(0.34, 0.42, 0.36), 0.72, 0.30, "panel")

	# Stuetzender grosser Parkbaum + Krone
	LandmarkFactory._add_solid_cyl(th, "Trunk", 0.48, 0.62, 6.2, bark, Vector3(-1.35, 3.1, -1.2),
		"res://assets/models/generated/props/landmark_tree_trunk.glb")
	LandmarkFactory._add_box_mesh(th, "CanopyMain",
		LandmarkFactory._glb_mesh("th_canopy", "res://assets/models/generated/props/landmark_tree_canopy.glb"),
		leaf, Vector3(-0.8, 6.3, -0.8), Vector3(0.04, 0.35, -0.05))
	# Plattform in 3.2 m Hoehe + 4 Eckpfosten
	LandmarkFactory._add_solid_box(th, "Deck", Vector3(3.4, 0.22, 3.4), wood, Vector3(0.0, 3.2, 0.0))
	for sx: float in [-1.5, 1.5]:
		for sz: float in [-1.5, 1.5]:
			LandmarkFactory._add_solid_box(th, "Post_%d_%d" % [int(sx * 10), int(sz * 10)],
				Vector3(0.18, 3.2, 0.18), wood, Vector3(sx, 1.6, sz))
	var has_cabin: bool = LandmarkFactory._place_prop_glb(th,
		"res://assets/props/berlin_details/treehouse_cabin.glb",
		Vector3(0.0, 3.30, 0.0), Vector3.ZERO, Vector3.ONE)
	if not has_cabin:
		# Fallback Bruestung + schraeges Wellblechdach
		LandmarkFactory._add_solid_box(th, "RailBack", Vector3(3.4, 0.95, 0.14), wood, Vector3(0.0, 3.78, -1.62))
		LandmarkFactory._add_solid_box(th, "RailLeft", Vector3(0.14, 0.95, 3.2), wood, Vector3(-1.62, 3.78, 0.0))
		LandmarkFactory._add_solid_box(th, "RailRight", Vector3(0.14, 0.95, 3.2), wood, Vector3(1.62, 3.78, 0.0))
		LandmarkFactory._add_box_mesh(th, "Roof", LandmarkFactory._box_mesh("th_roof", Vector3(3.7, 0.14, 3.8)),
			tin, Vector3(0.0, 5.15, 0.0), Vector3(0.18, 0.0, 0.0))
	else:
		LandmarkFactory._add_solid_box(th, "RailBack", Vector3(3.4, 0.95, 0.14), wood, Vector3(0.0, 3.78, -1.62), Vector3.ZERO, false)
		LandmarkFactory._add_solid_box(th, "RailLeft", Vector3(0.14, 0.95, 3.2), wood, Vector3(-1.62, 3.78, 0.0), Vector3.ZERO, false)
		LandmarkFactory._add_solid_box(th, "RailRight", Vector3(0.14, 0.95, 3.2), wood, Vector3(1.62, 3.78, 0.0), Vector3.ZERO, false)

	# Leiter an der Vorderseite (+Z): Holme + Sprossen als 1 gemeinsames ArrayMesh.
	var ladder_mi := MeshInstance3D.new()
	ladder_mi.name = "LadderMesh"
	ladder_mi.mesh = LandmarkFactory._ladder_mesh()
	ladder_mi.material_override = wood
	ladder_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ladder_mi.visibility_range_end = 95.0
	th.add_child(ladder_mi)

	LandmarkInteractions._attach_ladder_interact(th, "LadderUp_Treehouse", Vector3(0.0, 1.1, 1.95), Vector3(0.0, 3.45, 0.4))
	LandmarkInteractions._attach_ladder_interact(th, "LadderDown_Treehouse", Vector3(0.0, 3.65, 1.48), Vector3(0.0, 0.25, 2.35))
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
	mi.mesh = LandmarkFactory._glb_mesh("th_crate", "res://assets/models/generated/props/loot_crate_fallback.glb",
		Vector3(0.76, 0.74, 0.86))
	mi.material_override = LandmarkFactory._mat("th_crate_mat", Color(0.50, 0.34, 0.16), 0.78, 0.0, "plaster")
	mi.position = Vector3(0.0, 0.24, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 95.0
	crate.add_child(mi)
	crate.set_meta(&"interactive", true)
	crate.set_meta(&"on_interact", Callable(LandmarkInteractions, "_on_treehouse_crate_looted").bind(crate))
	th.add_child(crate)

## 4. Baustellen-Container + Warnbake + Rohrstapel.
static func build_construction_site(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var site := Node3D.new()
	site.name = "ConstructionSite"
	site.position = local_pos
	site.rotation.y = yaw
	parent.add_child(site)
	var blue := LandmarkFactory._mat("site_cont", Color(0.16, 0.34, 0.52), 0.72, 0.35, "panel")
	var warn := LandmarkFactory._mat("site_warn", Color(0.90, 0.42, 0.12), 0.65, 0.0, "panel")
	LandmarkFactory._add_solid_box(site, "Container", Vector3(2.4, 2.5, 5.2), blue, Vector3(0.0, 1.25, 0.0))
	var has_bar: bool = LandmarkFactory._place_prop_glb(site,
		"res://assets/props/berlin_city/city_roads/construction-barrier.glb",
		Vector3(2.1, 0.0, -1.2), Vector3(0.0, PI * 0.5, 0.0), Vector3.ONE * 8.5)
	LandmarkFactory._place_prop_glb(site,
		"res://assets/props/berlin_city/city_roads/construction-barrier.glb",
		Vector3(2.1, 0.0, 1.2), Vector3(0.0, PI * 0.5, 0.0), Vector3.ONE * 8.5)
	LandmarkFactory._place_prop_glb(site,
		"res://assets/props/berlin_city/city_roads/construction-cone.glb",
		Vector3(2.5, 0.0, 0.0), Vector3.ZERO, Vector3.ONE * 8.5)
	LandmarkFactory._place_prop_glb(site,
		"res://assets/props/berlin_city/retro_urban/pallet.glb",
		Vector3(-2.1, 0.0, 0.8), Vector3.ZERO, Vector3.ONE * 1.25)
	LandmarkFactory._place_prop_glb(site,
		"res://assets/props/berlin_city/retro_urban/scaffolding-structure.glb",
		Vector3(0.0, 2.5, 0.0), Vector3.ZERO, Vector3(2.4, 2.8, 5.0))
	LandmarkFactory._add_solid_box(site, "BarrierA", Vector3(1.8, 0.95, 0.16), warn, Vector3(2.1, 0.48, -1.2), Vector3.ZERO, not has_bar)
	LandmarkFactory._add_solid_box(site, "BarrierB", Vector3(1.8, 0.95, 0.16), warn, Vector3(2.1, 0.48, 1.2), Vector3.ZERO, not has_bar)
	var beacon := MeshInstance3D.new()
	beacon.name = "ConstructionBeacon"
	beacon.mesh = LandmarkFactory._cyl_mesh("site_beacon", 0.16, 0.16, 0.28)
	beacon.material_override = LandmarkFactory._beacon_mat("beacon_amber", Color(1.0, 0.62, 0.08), 1.85, 0.20, 3.2)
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
	var ply := LandmarkFactory._mat("ramp_ply", Color(0.58, 0.44, 0.28), 0.78, 0.0, "plaster")
	var steel := LandmarkFactory._mat("ramp_steel", Color(0.62, 0.64, 0.68), 0.45, 0.75, "panel")
	var has_ramp: bool = LandmarkFactory._place_prop_glb(ramp,
		"res://assets/props/berlin_details/skate_ramp.glb",
		Vector3(0.0, 0.0, -0.45), Vector3.ZERO, Vector3(1.15, 0.92, 1.35))
	LandmarkFactory._add_solid_box(ramp, "Slope", Vector3(3.2, 0.18, 3.0), ply,
		Vector3(0.0, 0.55, 0.0), Vector3(-0.34, 0.0, 0.0), not has_ramp)
	LandmarkFactory._add_solid_box(ramp, "DeckTop", Vector3(3.2, 1.05, 1.2), ply,
		Vector3(0.0, 0.525, -1.9), Vector3.ZERO, not has_ramp)
	if not has_ramp:
		LandmarkFactory._add_box_mesh(ramp, "Coping", LandmarkFactory._cyl_mesh("ramp_coping", 0.045, 0.045, 3.22),
			steel, Vector3(0.0, 1.07, -1.32), Vector3(0.0, 0.0, PI * 0.5))
	return ramp

## 6. Berliner Sperrmuell- & Graffiti-Mauer-Insel.
static func build_junk_pile(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var pile := Node3D.new()
	pile.name = "KiezJunkPile"
	pile.position = local_pos
	pile.rotation.y = yaw
	parent.add_child(pile)
	var wall_mat := LandmarkFactory._mat("junk_wall", Color(0.56, 0.58, 0.56), 0.88, 0.0, "plaster")
	var sofa_mat := LandmarkFactory._mat("junk_sofa", Color(0.48, 0.24, 0.22), 0.90, 0.0, "plaster")
	var tire_mat := LandmarkFactory._mat("junk_tire", Color(0.12, 0.12, 0.14), 0.85, 0.0, "asphalt")
	LandmarkFactory._add_solid_box(pile, "GraffitiWall", Vector3(3.8, 2.2, 0.28), wall_mat, Vector3(0.0, 1.1, -1.1))
	var has_couch: bool = LandmarkFactory._place_prop_glb(pile,
		"res://assets/props/berlin_city/quaternius_detail/Couch_Medium1.glb",
		Vector3(-0.3, 0.0, 0.2), Vector3(0.0, 0.15, 0.0), Vector3.ONE)
	LandmarkFactory._add_solid_box(pile, "OldSofa", Vector3(1.85, 0.72, 0.85), sofa_mat, Vector3(-0.3, 0.36, 0.2), Vector3.ZERO, not has_couch)
	LandmarkFactory._place_prop_glb(pile,
		"res://assets/props/berlin_city/retro_urban/detail-dumpster-open.glb",
		Vector3(1.4, 0.0, -0.35), Vector3(0.0, -0.4, 0.0), Vector3.ONE * 2.5)
	LandmarkFactory._add_solid_cyl(pile, "TireStack", 0.38, 0.38, 0.56, tire_mat, Vector3(1.15, 0.28, 0.45),
		"res://assets/models/generated/props/tire_stack.glb")
	return pile

## 7. Berliner Mauerrest-Segment mit L-Fuss, Betonpatina & Graffitistreifen.
static func build_berlin_wall_remnant(parent: Node3D, local_pos: Vector3, yaw: float) -> Node3D:
	var wall := Node3D.new()
	wall.name = "BerlinWallRemnant"
	wall.position = local_pos
	wall.rotation.y = yaw
	parent.add_child(wall)
	var conc := LandmarkFactory._mat("wall_conc", Color(0.56, 0.56, 0.54), 0.90, 0.0, "asphalt")
	var pipe := LandmarkFactory._mat("wall_pipe", Color(0.68, 0.66, 0.62), 0.65, 0.15, "panel")
	var art := LandmarkFactory._mat("wall_art", Color(0.22, 0.64, 0.78), 0.82, 0.0, "plaster")
	var has_wall: bool = false
	for wx: float in [-1.2, 0.0, 1.2]:
		if LandmarkFactory._place_prop_glb(wall, "res://assets/props/berlin_details/berlin_wall.glb",
				Vector3(wx, 0.0, 0.0), Vector3.ZERO, Vector3(1.15, 1.0, 1.0)):
			has_wall = true
	LandmarkFactory._add_solid_box(wall, "WallBase", Vector3(3.6, 0.30, 1.3), conc, Vector3(0.0, 0.15, 0.0), Vector3.ZERO, not has_wall)
	LandmarkFactory._add_solid_box(wall, "WallSlab", Vector3(3.6, 3.25, 0.24), conc, Vector3(0.0, 1.78, 0.0), Vector3.ZERO, not has_wall)
	if not has_wall:
		LandmarkFactory._add_box_mesh(wall, "WallTopPipe", LandmarkFactory._cyl_mesh("wall_top_pipe", 0.16, 0.16, 3.62),
			pipe, Vector3(0.0, 3.45, 0.0), Vector3(0.0, 0.0, PI * 0.5))
		LandmarkFactory._add_box_mesh(wall, "WallMuralBand", LandmarkFactory._box_mesh("wall_mural", Vector3(3.2, 1.35, 0.04)),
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
	var placed: bool = LandmarkFactory._place_prop_glb(turm,
		"res://assets/props/berlin_details/fernsehturm_hi.glb",
		Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 1800.0, true)
	if not placed:
		LandmarkFactory._add_solid_cyl(turm, "FernsehturmShaftFB", 5.2, 7.0, 210.0,
			LandmarkFactory._mat("turm_conc", Color(0.76, 0.77, 0.78), 0.78, 0.05, "plaster"),
			Vector3(0.0, 105.0, 0.0),
			"res://assets/models/generated/props/fernsehturm_fallback.glb", true)
	var spire_beacon := MeshInstance3D.new()
	spire_beacon.name = "FernsehturmAviationBeacon"
	spire_beacon.mesh = LandmarkFactory._cyl_mesh("turm_spire_beacon", 1.15, 1.15, 2.4)
	spire_beacon.material_override = LandmarkFactory._beacon_mat("beacon_red", Color(1.0, 0.12, 0.08), 1.25, 0.25, 4.4)
	spire_beacon.position = Vector3(0.0, 218.2, 0.0)
	spire_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spire_beacon.visibility_range_end = 1800.0
	turm.add_child(spire_beacon)
	var cafe_ring := MeshInstance3D.new()
	cafe_ring.name = "FernsehturmPanoramaRing"
	cafe_ring.mesh = LandmarkFactory._cyl_mesh("turm_cafe_ring", 15.85, 15.85, 4.4)
	cafe_ring.material_override = LandmarkFactory._beacon_mat("beacon_gold", Color(1.0, 0.84, 0.48), 0.12, 0.95, 1.45)
	cafe_ring.position = Vector3(0.0, 156.5, 0.0)
	cafe_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cafe_ring.visibility_range_end = 1800.0
	turm.add_child(cafe_ring)
	return turm
