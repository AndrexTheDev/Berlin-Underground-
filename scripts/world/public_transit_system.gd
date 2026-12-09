class_name PublicTransitSystem
extends Node3D
## Berliner & Brandenburger Voll-OePNV:
##  * BVG Bus 100 & MetroBus M48 (BVG-Gelb, Doppeldecker, Haltestellen)
##  * MetroTram M10
##  * Berliner S-Bahn S5 Stadtbahn & S41 Ringbahn
##  * Regionalexpress RE1 (Berlin <-> Brandenburger Umland: Erkner, Bernau, Nauen)
##
## Ergaenzt `TransitNetwork`/`TransitRide` (U-Bahn) und `TrainSurfSystem`
## (Dach-Surfen) um real einsteigbare Fahrgast-Linien mit Haltestellen-Takt,
## Tueren, Fahrgast-NPCs & Express-Umlandfahrt bis nach Brandenburg.

signal route_built(line_count: int, stop_count: int)
signal station_arrived(vehicle: TransitVehicle, stop_name: String, outside_berlin: bool)

var player: Node3D = null
var vehicles: Array[TransitVehicle] = []
var stop_posts: Array[Dictionary] = []

static var _shared_mats: Dictionary = {}


func setup(p: Node3D) -> void:
	player = p
	name = "PublicTransitSystem"
	add_to_group(&"public_transit_system")
	_build_all_lines()


static func _mat(key: String, col: Color, rough: float = 0.72) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	_shared_mats[key] = m
	return m


func _line_specs() -> Array[Dictionary]:
	return [
		{
			"kind": TransitVehicle.Kind.BUS,
			"line_id": "Bus 100",
			"line_name": "BVG Bus 100",
			"direction": "Zoologischer Garten",
			"speed": 14.5,
			"accel": 4.2,
			"decel": 5.8,
			"stops": [
				{"name": "Alexanderplatz (S+U)", "pos": Vector3(26.0, 0.0, -18.0), "wait_sec": 4.0},
				{"name": "Rotes Rathaus", "pos": Vector3(26.0, 0.0, 145.0), "wait_sec": 3.0},
				{"name": "Berliner Dom / Lustgarten", "pos": Vector3(-165.0, 0.0, -24.0), "wait_sec": 3.0},
				{"name": "Unter den Linden / Friedrichstr.", "pos": Vector3(-520.0, 0.0, -24.0), "wait_sec": 3.5},
				{"name": "Brandenburger Tor", "pos": Vector3(-920.0, 0.0, -24.0), "wait_sec": 3.5},
				{"name": "Siegessäule / Tiergarten", "pos": Vector3(-1540.0, 0.0, -24.0), "wait_sec": 3.5},
				{"name": "Zoologischer Garten", "pos": Vector3(-2450.0, 0.0, 120.0), "wait_sec": 4.0},
			],
		},
		{
			"kind": TransitVehicle.Kind.BUS,
			"line_id": "Bus M48",
			"line_name": "BVG MetroBus M48",
			"direction": "Kreuzberg / Mehringdamm",
			"speed": 14.0,
			"accel": 4.0,
			"decel": 5.6,
			"stops": [
				{"name": "Alex / Memhardstraße", "pos": Vector3(-22.0, 0.0, -280.0), "wait_sec": 3.5},
				{"name": "Alex / Karl-Liebknecht-Str.", "pos": Vector3(-22.0, 0.0, 8.0), "wait_sec": 4.0},
				{"name": "Spittelmarkt", "pos": Vector3(-22.0, 0.0, 320.0), "wait_sec": 3.5},
				{"name": "Potsdamer Platz", "pos": Vector3(-620.0, 0.0, 320.0), "wait_sec": 3.5},
				{"name": "Kreuzberg / Mehringdamm", "pos": Vector3(-22.0, 0.0, 840.0), "wait_sec": 4.0},
			],
		},
		{
			"kind": TransitVehicle.Kind.TRAM,
			"line_id": "Tram M10",
			"line_name": "BVG MetroTram M10",
			"direction": "Warschauer Straße",
			"speed": 15.5,
			"accel": 3.8,
			"decel": 5.0,
			"stops": [
				{"name": "Tram Alex / Mollstraße", "pos": Vector3(12.0, 0.0, -42.0), "wait_sec": 3.8},
				{"name": "Rosa-Luxemburg-Platz", "pos": Vector3(12.0, 0.0, -260.0), "wait_sec": 3.2},
				{"name": "Eberswalder Straße", "pos": Vector3(12.0, 0.0, -680.0), "wait_sec": 3.5},
				{"name": "Frankfurter Tor / Boxi", "pos": Vector3(680.0, 0.0, 85.0), "wait_sec": 3.5},
				{"name": "Warschauer Straße", "pos": Vector3(920.0, 0.0, 380.0), "wait_sec": 4.0},
			],
		},
		{
			"kind": TransitVehicle.Kind.SBAHN,
			"line_id": "S5",
			"line_name": "S-Bahn S5 Stadtbahn",
			"direction": "Spandau <-> Ostkreuz",
			"speed": 25.0,
			"accel": 4.6,
			"decel": 6.2,
			"stops": [
				{"name": "S Alexanderplatz (Viadukt)", "pos": Vector3(-36.0, 5.2, -38.0), "wait_sec": 4.0},
				{"name": "S Hackescher Markt", "pos": Vector3(-380.0, 5.2, -38.0), "wait_sec": 3.2},
				{"name": "S Friedrichstraße", "pos": Vector3(-760.0, 5.2, -38.0), "wait_sec": 3.5},
				{"name": "S Zoologischer Garten", "pos": Vector3(-2450.0, 5.2, -38.0), "wait_sec": 3.5},
				{"name": "S Ostkreuz", "pos": Vector3(1850.0, 5.2, -38.0), "wait_sec": 4.0},
			],
		},
		{
			"kind": TransitVehicle.Kind.SBAHN,
			"line_id": "S41",
			"line_name": "S-Bahn S41 Ringbahn",
			"direction": "Ring Ostkreuz -> Südkreuz",
			"speed": 27.0,
			"accel": 4.6,
			"decel": 6.2,
			"stops": [
				{"name": "S Gesundbrunnen", "pos": Vector3(-160.0, 5.2, -2600.0), "wait_sec": 3.5},
				{"name": "S Ostkreuz Ring", "pos": Vector3(2600.0, 5.2, 200.0), "wait_sec": 3.5},
				{"name": "S Südkreuz", "pos": Vector3(-420.0, 5.2, 3100.0), "wait_sec": 3.5},
				{"name": "S Westkreuz", "pos": Vector3(-3800.0, 5.2, 220.0), "wait_sec": 3.5},
			],
		},
		{
			"kind": TransitVehicle.Kind.REGIO,
			"line_id": "RE1",
			"line_name": "Regionalexpress RE1 Brandenburg",
			"direction": "Erkner / Bernau / Nauen (Brandenburg)",
			"speed": 65.0,
			"accel": 7.5,
			"decel": 9.5,
			"stops": [
				{"name": "RE1 Alex Fernbahnsteig", "pos": Vector3(18.0, 5.2, -56.0), "wait_sec": 4.5},
				{"name": "RE1 Ostkreuz Regional", "pos": Vector3(2400.0, 5.2, -56.0), "wait_sec": 3.5},
				{"name": "RE1 Erkner-Heide (Brandenburg)", "pos": Vector3(21600.0, 0.2, -56.0), "wait_sec": 5.0},
				{"name": "RE1 Bernau-Dorf (Brandenburg)", "pos": Vector3(1800.0, 0.2, -18200.0), "wait_sec": 5.0},
				{"name": "RE1 Berlin-Spandau", "pos": Vector3(-12400.0, 0.2, -56.0), "wait_sec": 3.5},
				{"name": "RE1 Nauen-Felder (Brandenburg)", "pos": Vector3(-23400.0, 0.2, -56.0), "wait_sec": 5.0},
			],
		},
	]


func _build_all_lines() -> void:
	var specs: Array[Dictionary] = _line_specs()
	for spec: Dictionary in specs:
		var raw_stops: Array = spec.get("stops", []) as Array
		var kind_v: TransitVehicle.Kind = int(spec.get("kind", 0)) as TransitVehicle.Kind
		var unit := TransitVehicle.new()
		var ucfg: Dictionary = spec.duplicate(true)
		ucfg["unit_idx"] = 0
		ucfg["start_stop"] = 0
		ucfg["start_t"] = 0.0
		add_child(unit)
		unit.setup(ucfg)
		unit.arrived_at_stop.connect(func(v: TransitVehicle, st_d: Dictionary) -> void:
			var p3: Vector3 = st_d.get("pos", Vector3.ZERO) as Vector3
			station_arrived.emit(v, String(st_d.get("name", "")), not BerlinGeo.inside_city(p3.x, p3.z)))
		vehicles.append(unit)
		for si: int in raw_stops.size():
			var st: Dictionary = raw_stops[si] as Dictionary
			_spawn_stop_post(unit, si, st, kind_v)
	route_built.emit(specs.size(), stop_posts.size())


func _spawn_stop_post(veh: TransitVehicle, stop_idx: int, st: Dictionary,
		kind: TransitVehicle.Kind) -> void:
	var pos: Vector3 = st.get("pos", Vector3.ZERO) as Vector3
	var sname: String = String(st.get("name", "Halt"))
	var gy: float = WorldBuilder.ground_height(pos.x, pos.z)
	var base_y: float = pos.y if pos.y > 2.0 else gy
	# Haltestellen-Stele leicht neben der Fahrspur (+3.4 m seitlich)
	var post_pos := Vector3(pos.x + 3.4, base_y, pos.z + 1.2)

	if base_y < 2.2:
		_build_glass_shelter(post_pos, veh.line_id, stop_idx)

	var post := StaticBody3D.new()
	post.name = "Stop_%s_%d" % [veh.line_id.replace(" ", "_"), stop_idx]
	post.collision_layer = 1
	post.collision_mask = 0
	post.position = post_pos
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.4, 2.6, 1.4)
	cs.shape = bx
	cs.position = Vector3(0.0, 1.3, 0.0)
	post.add_child(cs)

	# BVG / DB Mast + Gelbes H-Schild
	const POLE_GLB: String = "res://assets/props/berlin_details/bvg_stop_pole.glb"
	var sign_col: Color = Color(0.84, 0.14, 0.16) if kind == TransitVehicle.Kind.REGIO \
		else (Color(0.22, 0.62, 0.34) if kind == TransitVehicle.Kind.SBAHN else Color(0.95, 0.78, 0.10))
	var placed_pole: bool = false
	if ResourceLoader.exists(POLE_GLB):
		var pps: PackedScene = load(POLE_GLB) as PackedScene
		if pps != null:
			var pinst: Node3D = pps.instantiate() as Node3D
			if pinst != null:
				for mi: MeshInstance3D in pinst.find_children("*", "MeshInstance3D", true, false):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_end = 130.0
				post.add_child(pinst)
				placed_pole = true
	if not placed_pole:
		var fb_pole: Node3D = SharedMaterials.instantiate_glb(
			"res://assets/models/generated/props/bvg_stop_pole_fallback.glb")
		if fb_pole != null:
			for mi: MeshInstance3D in fb_pole.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 130.0
			post.add_child(fb_pole)

	var h_tex_path: String = "res://assets/textures/shared/signs/bvg_stop_sign.png"
	if ResourceLoader.exists(h_tex_path):
		var h_sign := MeshInstance3D.new()
		h_sign.name = "BvgStopDisc"
		h_sign.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/window_quad_unit.glb",
			"", Vector3(0.46, 0.46, 1.0), false, false, true)
		h_sign.position = Vector3(0.0, 2.95, 0.0)
		var h_mat: StandardMaterial3D = _shared_mats.get("bvg_h_disc") as StandardMaterial3D
		if h_mat == null:
			h_mat = StandardMaterial3D.new()
			h_mat.albedo_texture = load(h_tex_path) as Texture2D
			h_mat.normal_enabled = true
			h_mat.normal_texture = ProceduralTextures.panel_normal(64)
			h_mat.normal_scale = 0.25
			h_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			h_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			h_mat.roughness = 0.38
			_shared_mats["bvg_h_disc"] = h_mat
		h_sign.material_override = h_mat
		h_sign.visibility_range_end = 130.0
		h_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		post.add_child(h_sign)

	var lbl := Label3D.new()
	lbl.text = "H  %s\n%s\n[F] Einsteigen" % [veh.line_id, sname]
	lbl.position = Vector3(0.0, 3.45 if placed_pole else 3.25, 0.0)
	lbl.font_size = 24
	lbl.pixel_size = 0.007
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.visibility_range_end = 18.0
	lbl.modulate = Color(1.0, 0.92, 0.45)
	post.add_child(lbl)

	var handler := Callable(self, "_on_stop_interacted").bind(veh, stop_idx)
	post.set_meta(&"on_interact", handler)
	add_child(post)
	stop_posts.append({
		"line_id": veh.line_id,
		"line_name": veh.line_name,
		"kind": int(kind),
		"name": sname,
		"pos": post_pos,
		"vehicle": veh,
		"stop_idx": stop_idx,
		"brandenburg": not BerlinGeo.inside_city(pos.x, pos.z),
	})


func _build_glass_shelter(post_pos: Vector3, line_tag: String, stop_idx: int) -> void:
	var shelter := Node3D.new()
	shelter.name = "Shelter_%s_%d" % [line_tag.replace(" ", "_"), stop_idx]
	shelter.position = post_pos + Vector3(1.6, 0.0, 0.0)
	add_child(shelter)
	var frame_inst: Node3D = SharedMaterials.instantiate_glb(
		"res://assets/models/generated/props/bvg_shelter_frame.glb")
	if frame_inst != null:
		frame_inst.name = "ShelterFrame"
		for mi: MeshInstance3D in frame_inst.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 115.0
		shelter.add_child(frame_inst)

	var gp_back := DestructibleGlassPane.new()
	gp_back.name = "ShelterGlassBack"
	gp_back.position = Vector3(0.0, 1.22, -0.65)
	gp_back.setup_pane(Vector2(2.82, 2.18), false, Color(0.56, 0.78, 0.88, 0.26), 34.0)
	for mi: MeshInstance3D in gp_back.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 115.0
	shelter.add_child(gp_back)

	var gp_side := DestructibleGlassPane.new()
	gp_side.name = "ShelterGlassSide"
	gp_side.position = Vector3(1.45, 1.22, -0.05)
	gp_side.rotation.y = PI * 0.5
	gp_side.setup_pane(Vector2(1.12, 2.18), false, Color(0.56, 0.78, 0.88, 0.26), 34.0)
	for mi: MeshInstance3D in gp_side.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 115.0
	shelter.add_child(gp_side)

	const DAISY_PATH: String = "res://assets/textures/shared/signs/bvg_daisy_display.png"
	if ResourceLoader.exists(DAISY_PATH):
		var daisy := MeshInstance3D.new()
		daisy.name = "DaisyDisplay"
		daisy.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/window_quad_unit.glb",
			"", Vector3(1.36, 0.34, 1.0), false, false, true)
		daisy.position = Vector3(0.0, 2.16, -0.58)
		var d_mat: StandardMaterial3D = _shared_mats.get("bvg_daisy_mat") as StandardMaterial3D
		if d_mat == null:
			var dtex: Texture2D = load(DAISY_PATH) as Texture2D
			d_mat = StandardMaterial3D.new()
			d_mat.albedo_texture = dtex
			d_mat.normal_enabled = true
			d_mat.normal_texture = ProceduralTextures.panel_normal(64)
			d_mat.normal_scale = 0.22
			d_mat.emission_enabled = true
			d_mat.emission_texture = dtex
			d_mat.emission_energy_multiplier = 1.4
			d_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			_shared_mats["bvg_daisy_mat"] = d_mat
		daisy.material_override = d_mat
		daisy.visibility_range_end = 115.0
		daisy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shelter.add_child(daisy)

	const BENCH_GLB: String = "res://assets/props/berlin_city/retro_urban/detail-bench.glb"
	if ResourceLoader.exists(BENCH_GLB):
		var bps: PackedScene = load(BENCH_GLB) as PackedScene
		if bps != null:
			var bench: Node3D = bps.instantiate() as Node3D
			if bench != null:
				bench.position = Vector3(0.0, 0.0, -0.32)
				bench.scale = Vector3.ONE * 1.45
				for mi: MeshInstance3D in bench.find_children("*", "MeshInstance3D", true, false):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_end = 75.0
				shelter.add_child(bench)


func _on_stop_interacted(player_node: Node3D, veh: TransitVehicle, stop_idx: int) -> void:
	if veh == null or not is_instance_valid(veh):
		return
	if veh.global_position.distance_to(player_node.global_position) > 16.0:
		veh.warp_to_stop(stop_idx)
	veh.board_player(player_node)


func try_board_nearest(p: Node3D = null, max_radius: float = 6.8) -> bool:
	var who: Node3D = p if p != null else player
	if who == null or not is_instance_valid(who):
		return false
	var best_v: TransitVehicle = null
	var best_vd: float = max_radius
	for v: TransitVehicle in vehicles:
		if not is_instance_valid(v):
			continue
		var d: float = who.global_position.distance_to(v.global_position)
		if d < best_vd:
			best_vd = d
			best_v = v
	if best_v != null:
		return best_v.board_player(who)
	var best_stop: Dictionary = {}
	var best_sd: float = max_radius
	for st: Dictionary in stop_posts:
		var sp: Vector3 = st.get("pos", Vector3.ZERO) as Vector3
		var d: float = who.global_position.distance_to(sp)
		if d < best_sd:
			best_sd = d
			best_stop = st
	if best_stop.is_empty():
		return false
	var sv: TransitVehicle = best_stop.get("vehicle") as TransitVehicle
	if sv == null or not is_instance_valid(sv):
		return false
	sv.warp_to_stop(int(best_stop.get("stop_idx", 0)))
	return sv.board_player(who)


func get_map_stops() -> Array[Dictionary]:
	return stop_posts


func get_nearest_prompt(world_pos: Vector3, max_radius: float = 7.2) -> String:
	var best_v: TransitVehicle = null
	var best_vd: float = max_radius
	for v: TransitVehicle in vehicles:
		if is_instance_valid(v):
			var d: float = world_pos.distance_to(v.global_position)
			if d < best_vd:
				best_vd = d
				best_v = v
	if best_v != null:
		return best_v.get_interact_prompt()
	var best_st: Dictionary = {}
	var best_sd: float = max_radius
	for st: Dictionary in stop_posts:
		var sp: Vector3 = st.get("pos", Vector3.ZERO) as Vector3
		var d: float = world_pos.distance_to(sp)
		if d < best_sd:
			best_sd = d
			best_st = st
	if not best_st.is_empty():
		return "[F] %s · %s einsteigen" % [String(best_st.get("line_id", "")), String(best_st.get("name", ""))]
	return ""


func get_map_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v: TransitVehicle in vehicles:
		if not is_instance_valid(v):
			continue
		var mapped_stops: Array = []
		for st: Dictionary in v.stops:
			var sp: Vector3 = st.get("pos", Vector3.ZERO) as Vector3
			var item: Dictionary = st.duplicate()
			item["outside_berlin"] = not BerlinGeo.inside_city(sp.x, sp.z)
			mapped_stops.append(item)
		out.append({
			"name": v.line_id,
			"full_name": v.line_name,
			"color": v.line_color,
			"stops": mapped_stops,
		})
	return out


func get_vehicle_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v: TransitVehicle in vehicles:
		if not is_instance_valid(v):
			continue
		out.append({
			"line_id": v.line_id,
			"kind": int(v.kind),
			"pos": v.global_position,
			"next_stop": v.get_next_stop_name(),
		})
	return out
