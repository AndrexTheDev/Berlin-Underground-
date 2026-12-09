class_name TrainSurfSystem
extends Node3D
## Berliner S-Bahn & MetroTram Netz zum Dach-Surfen:
##  * S5 Stadtbahn auf aufgestaendertem Viadukt (y = 5.4 m) mit 3-Wagen-Zug
##    und begehbaren Bahnhof-Steigen am Alexanderplatz / Hackescher Markt / Jannowitzbruecke.
##  * Tram M10 auf Strassenebene (y = 0.06 m) als gelbe 2-Wagen-Strassenbahn.
##  * Begehbare Dach-Kollision (`StaticBody3D`) + sanftes Plattform-Mitfahren
##    fuer Spieler (zu Fuss oder auf dem Skateboard) sowie `[E]` Aufspringen.

signal surf_started(line_name: String)
signal surf_ended(distance_m: float)

const TRAM_MODEL: String = "res://assets/vehicles/train/train-tram-modern.glb"
const CAB_MODEL: String = "res://assets/vehicles/train/train-electric-city-a.glb"
const MID_MODEL: String = "res://assets/vehicles/train/train-electric-city-b.glb"
const TRACK_MODEL: String = "res://assets/vehicles/train/railroad-straight.glb"
const PILLAR_MODEL: String = "res://assets/props/berlin_city/city_roads/bridge-pillar-wide.glb"
const TEX_PATH: String = "res://assets/vehicles/train/Textures/colormap.png"

const SCALE_SBAHN: float = 2.65
const SCALE_TRAM: float = 2.15

var player: Node3D = null
var is_surfing: bool = false
var current_line_name: String = ""
var current_speed_kmh: float = 0.0
var total_surf_distance: float = 0.0

var _trains: Array[Dictionary] = []
var _tram_scene: PackedScene = null
var _cab_scene: PackedScene = null
var _mid_scene: PackedScene = null
var _track_scene: PackedScene = null
var _pillar_scene: PackedScene = null
var _tex: Texture2D = null
var _active_train_idx: int = -1
var _last_car_pos: Vector3 = Vector3.ZERO
var _bell_cooldown: float = 0.0


func setup(p: Node3D) -> void:
	player = p
	name = "TrainSurfSystem"
	add_to_group(&"train_surf_system")
	if ResourceLoader.exists(TRAM_MODEL):
		_tram_scene = load(TRAM_MODEL) as PackedScene
	if ResourceLoader.exists(CAB_MODEL):
		_cab_scene = load(CAB_MODEL) as PackedScene
	if ResourceLoader.exists(MID_MODEL):
		_mid_scene = load(MID_MODEL) as PackedScene
	if ResourceLoader.exists(TRACK_MODEL):
		_track_scene = load(TRACK_MODEL) as PackedScene
	if ResourceLoader.exists(PILLAR_MODEL):
		_pillar_scene = load(PILLAR_MODEL) as PackedScene
	if ResourceLoader.exists(TEX_PATH):
		_tex = load(TEX_PATH) as Texture2D
	_build_routes()


func _build_routes() -> void:
	# 1) Tram M10 Schleife auf Strassenebene durch Alex / Torstr / Karl-Liebknecht
	var tram_pts := PackedVector3Array([
		Vector3(16.0, 0.08, -220.0),
		Vector3(16.0, 0.08, 0.0),
		Vector3(16.0, 0.08, 220.0),
		Vector3(230.0, 0.08, 220.0),
		Vector3(230.0, 0.08, -220.0),
	])
	_spawn_track_visuals(tram_pts, false)
	_spawn_boarding_platform(Vector3(21.5, 0.0, 12.0), "Tram M10 · Alexanderplatz")
	_spawn_boarding_platform(Vector3(21.5, 0.0, -180.0), "Tram M10 · Rosa-Luxemburg-Pl")
	_spawn_train("Tram M10", tram_pts, 2, SCALE_TRAM, 11.5, Color(0.95, 0.78, 0.14), false)

	# 2) S-Bahn S5 Viadukt aufgestaendert auf y = 5.2 m (mit Treppen-Rampe zum Dach-Zugang!)
	var sbahn_pts := PackedVector3Array([
		Vector3(-420.0, 5.2, -32.0),
		Vector3(-40.0, 5.2, -32.0),
		Vector3(280.0, 5.2, -32.0),
		Vector3(280.0, 5.2, 260.0),
		Vector3(-420.0, 5.2, 260.0),
	])
	_spawn_track_visuals(sbahn_pts, true)
	_spawn_viaduct_station(Vector3(-40.0, 0.0, -39.5), "S5 Alexanderplatz Viadukt")
	_spawn_train("S5 Stadtbahn", sbahn_pts, 3, SCALE_SBAHN, 15.5, Color(0.88, 0.72, 0.16), true)


func _spawn_track_visuals(pts: PackedVector3Array, elevated: bool) -> void:
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.36, 0.37, 0.39)
	pillar_mat.roughness = 0.88
	var track_xforms: Array[Transform3D] = []
	var pillar_xforms: Array[Transform3D] = []
	for i: int in pts.size():
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % pts.size()]
		var span: Vector3 = b - a
		var len_m: float = span.length()
		if len_m < 1.0:
			continue
		var mid: Vector3 = (a + b) * 0.5
		var deck_size := Vector3(4.2 if elevated else 2.4, 0.55 if elevated else 0.08, len_m)
		var deck := MeshInstance3D.new()
		deck.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/viaduct_deck_segment.glb" if elevated \
				else "res://assets/models/generated/roads/tram_track_bed.glb",
			"", Vector3.ONE, false, true, true)
		deck.position = mid - Vector3(0.0, 0.35 if elevated else 0.02, 0.0)
		var look_b: Vector3 = b - Vector3(0.0, 0.35 if elevated else 0.02, 0.0)
		var deck_basis := Basis.looking_at(look_b - deck.position, Vector3.UP)
		deck.transform = Transform3D(deck_basis.scaled(deck_size), deck.position)
		deck.visibility_range_end = 340.0
		deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(deck)
		if elevated:
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			var bshape := BoxShape3D.new()
			bshape.size = deck_size
			cs.shape = bshape
			body.add_child(cs)
			body.transform = Transform3D(deck_basis.orthonormalized(), deck.position)
			add_child(body)
			var steps: int = maxi(int(len_m / 28.0), 1)
			for s: int in steps:
				var pt: Vector3 = a.lerp(b, float(s) / float(steps))
				var pscl := Vector3(8.5, maxf((pt.y - 0.55) / 0.5, 1.0), 8.5) if _pillar_scene != null else Vector3(1.4, pt.y, 1.4)
				var ppos := Vector3(pt.x, 0.0 if _pillar_scene != null else pt.y * 0.5 - 0.3, pt.z)
				pillar_xforms.append(Transform3D(Basis.IDENTITY.scaled(pscl), ppos))
		if _track_scene != null:
			var t_steps: int = maxi(int(len_m / 12.0), 1)
			var dir_seg: Vector3 = span.normalized()
			var look_dir: Vector3 = dir_seg if absf(dir_seg.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			var t_basis := Basis.looking_at(-look_dir, Vector3.UP).scaled(
				Vector3(2.2 if elevated else 1.85, 1.0, (len_m / float(t_steps)) / 4.0))
			for ts: int in t_steps:
				var t_pos: Vector3 = a.lerp(b, float(ts) / float(t_steps)) + Vector3(0.0, -0.05 if elevated else 0.01, 0.0)
				track_xforms.append(Transform3D(t_basis, t_pos))
	_emit_track_multimesh("ViaductPillarsMultiMesh" if elevated else "GroundPillars",
		_pillar_scene, pillar_xforms, pillar_mat, 300.0)
	_emit_track_multimesh("TrackSegmentsMultiMesh_%s" % ("S" if elevated else "T"),
		_track_scene, track_xforms, null, 260.0)


func _emit_track_multimesh(node_name: String, scene: PackedScene, xforms: Array[Transform3D],
		fb_mat: Material, vis_end: float) -> void:
	if xforms.is_empty():
		return
	var mesh: Mesh = null
	var mat: Material = fb_mat
	var sub_xf := Transform3D.IDENTITY
	if scene != null:
		var inst := scene.instantiate() as Node3D
		if inst != null:
			var mis := inst.find_children("*", "MeshInstance3D", true, false)
			if not mis.is_empty():
				var src := mis[0] as MeshInstance3D
				mesh = src.mesh
				sub_xf = src.transform
				if src.get_active_material(0) != null:
					mat = src.get_active_material(0)
			inst.free()
	if mesh == null:
		mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/unit_box_beveled.glb",
			"", Vector3.ONE, false, true, true)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for idx: int in xforms.size():
		mm.set_instance_transform(idx, xforms[idx] * sub_xf)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.visibility_range_end = vis_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _spawn_boarding_platform(pos: Vector3, title: String) -> void:
	var body := StaticBody3D.new()
	body.name = "TramStop_" + title.replace(" ", "_")
	body.collision_layer = 1
	body.collision_mask = 0
	var gy: float = WorldBuilder.ground_height(pos.x, pos.z)
	body.position = Vector3(pos.x, gy, pos.z)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2.8, 0.45, 14.0)
	cs.shape = bx
	cs.position = Vector3(0.0, 0.22, 0.0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/tram_boarding_platform.glb",
		"", Vector3.ONE, false, true, true)
	mi.position = cs.position
	mi.visibility_range_end = 220.0
	body.add_child(mi)
	body.add_child(_surf_label(title + "\n(Springe / [E] aufs Tram-Dach!)", Vector3(0.0, 2.4, 0.0), 24, 0.007, Color(1.0, 0.88, 0.28)))
	add_child(body)


func _surf_label(txt: String, pos: Vector3, sz: int, px: float, col: Color) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = txt
	lbl.position = pos
	lbl.font_size = sz
	lbl.pixel_size = px
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.visibility_range_end = 28.0
	lbl.modulate = col
	return lbl


func _spawn_viaduct_station(pos: Vector3, title: String) -> void:
	var root := StaticBody3D.new()
	root.name = "SBahnStation_" + title.replace(" ", "_")
	root.collision_layer = 1
	root.collision_mask = 0
	root.position = pos
	# Bahnsteig auf y=5.3 m + schraege Lauf-Rampe von Boden y=0 auf y=5.3 m!
	var plat_cs := CollisionShape3D.new()
	var plat_bx := BoxShape3D.new()
	plat_bx.size = Vector3(4.2, 0.5, 22.0)
	plat_cs.shape = plat_bx
	plat_cs.position = Vector3(0.0, 5.2, 0.0)
	root.add_child(plat_cs)
	var plat_mi := MeshInstance3D.new()
	plat_mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/sbahn_viaduct_station.glb",
		"", Vector3.ONE, false, true, true)
	plat_mi.position = plat_cs.position
	plat_mi.visibility_range_end = 240.0
	root.add_child(plat_mi)

	var ramp_cs := CollisionShape3D.new()
	var ramp_bx := BoxShape3D.new()
	ramp_bx.size = Vector3(2.8, 0.4, 15.0)
	ramp_cs.shape = ramp_bx
	ramp_cs.position = Vector3(-4.0, 2.6, 8.0)
	ramp_cs.rotation = Vector3(-0.36, 0.0, 0.0)
	root.add_child(ramp_cs)
	var ramp_mi := MeshInstance3D.new()
	ramp_mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/sbahn_access_ramp.glb",
		"", Vector3.ONE, false, true, true)
	ramp_mi.transform = ramp_cs.transform
	ramp_mi.visibility_range_end = 220.0
	root.add_child(ramp_mi)
	root.add_child(_surf_label(title + "\n[E] / Sprung auf S-Bahn-Dach", Vector3(0.0, 7.6, 0.0), 26, 0.008, Color(0.32, 0.92, 0.45)))
	add_child(root)


func _spawn_train(line_name: String, pts: PackedVector3Array, car_count: int,
		scale_f: float, speed: float, accent: Color, elevated: bool) -> void:
	var root := Node3D.new()
	root.name = "SurfTrain_" + line_name.replace(" ", "_")
	add_child(root)
	var car_spacing: float = (2.82 if not elevated else 2.75) * scale_f
	var roof_y: float = (2.10 if not elevated else 2.02) * scale_f
	var cars: Array[Node3D] = []
	for ci: int in car_count:
		var car := Node3D.new()
		car.name = "Car_%d" % ci
		var ps: PackedScene = _tram_scene if (not elevated and _tram_scene != null) else (
			_cab_scene if (ci == 0 or ci == car_count - 1) else _mid_scene)
		if ps != null:
			var vis: Node3D = ps.instantiate() as Node3D
			if vis != null:
				vis.scale = Vector3.ONE * scale_f
				vis.position.y = 0.36 * scale_f
				_tint_train_model(vis, accent, elevated)
				AssetStyleHarmonizer.harmonize_tree(vis, 0.65)
				car.add_child(vis)
		else:
			var box := MeshInstance3D.new()
			box.mesh = SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/vehicles/train_car_fallback.glb",
				"", Vector3.ONE, false, true, true)
			box.scale = Vector3.ONE * scale_f
			box.visibility_range_end = 260.0 if elevated else 210.0
			car.add_child(box)

		# Begehbare Dach-Kollision (`StaticBody3D` ohne sync_to_physics overhead).
		var deck := StaticBody3D.new()
		deck.name = "RoofDeck"
		deck.collision_layer = 1
		deck.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.25 * scale_f, 0.36, 2.65 * scale_f)
		cs.shape = sh
		cs.position = Vector3(0.0, roof_y - 0.16, 0.0)
		deck.add_child(cs)
		deck.set_meta(&"on_interact", Callable(self, "mount_nearest_train_roof"))
		car.add_child(deck)
		root.add_child(car)
		cars.append(car)

	var train_data: Dictionary = {
		"line": line_name,
		"pts": pts,
		"seg_idx": 0,
		"seg_t": 0.0,
		"speed": speed,
		"dwell": 1.2,
		"cars": cars,
		"spacing": car_spacing,
		"roof_y": roof_y,
		"elevated": elevated,
		"history": PackedVector3Array(),
	}
	_trains.append(train_data)
	_place_train_initial(train_data)


func _tint_train_model(vis: Node3D, accent: Color, elevated: bool = false) -> void:
	for mi: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 260.0 if elevated else 210.0
		mi.visibility_range_end_margin = 12.0
		var mname: String = String(mi.name).to_lower()
		if mname.contains("wheel") or mname.contains("collector"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			if mat is StandardMaterial3D:
				var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				if _tex != null and sm.albedo_texture == null:
					sm.albedo_texture = _tex
					if sm.normal_texture == null:
						sm.normal_enabled = true
						sm.normal_texture = ProceduralTextures.panel_normal(64)
						sm.normal_scale = 0.24
				sm.albedo_color = sm.albedo_color.lerp(accent, 0.18)
				mi.set_surface_override_material(s, sm)


func _place_train_initial(tr: Dictionary) -> void:
	var pts: PackedVector3Array = tr["pts"] as PackedVector3Array
	if pts.size() < 2:
		return
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	var dir: Vector3 = (p1 - p0).normalized()
	var cars: Array = tr["cars"] as Array
	var sp: float = float(tr["spacing"])
	for ci: int in cars.size():
		var c: Node3D = cars[ci] as Node3D
		c.global_position = p0 - dir * (float(ci) * sp)
		c.look_at(c.global_position + dir, Vector3.UP)


func _physics_process(delta: float) -> void:
	if _bell_cooldown > 0.0:
		_bell_cooldown = maxf(_bell_cooldown - delta, 0.0)
	var surf_hit: int = -1
	for ti: int in _trains.size():
		var tr: Dictionary = _trains[ti]
		var prev_head: Vector3 = (tr["cars"][0] as Node3D).global_position
		_advance_train(tr, delta)
		if player != null and is_instance_valid(player) and player.get("current_vehicle") == null:
			var d_vec: Vector3 = _check_player_on_roof(tr)
			if d_vec != Vector3.INF:
				surf_hit = ti
				player.global_position += d_vec
				var sk: Variant = player.get("skateboard")
				if sk != null and sk.has_method("is_riding") and bool(sk.call("is_riding")):
					var bd: Node3D = sk.get("board") as Node3D
					if bd != null and is_instance_valid(bd):
						bd.global_position += d_vec
				var step_d: float = Vector2(d_vec.x, d_vec.z).length()
				if step_d > 0.001:
					total_surf_distance += step_d
				current_speed_kmh = float(tr["speed"]) * 3.6 if float(tr["dwell"]) <= 0.0 else 0.0

	if surf_hit >= 0:
		var line: String = String(_trains[surf_hit]["line"])
		if not is_surfing or _active_train_idx != surf_hit:
			is_surfing = true
			_active_train_idx = surf_hit
			current_line_name = line
			surf_started.emit(line)
	elif is_surfing:
		is_surfing = false
		_active_train_idx = -1
		current_line_name = ""
		current_speed_kmh = 0.0
		surf_ended.emit(total_surf_distance)


func _advance_train(tr: Dictionary, delta: float) -> void:
	var dwell: float = float(tr["dwell"])
	if dwell > 0.0:
		tr["dwell"] = maxf(dwell - delta, 0.0)
		return
	var pts: PackedVector3Array = tr["pts"] as PackedVector3Array
	var idx: int = int(tr["seg_idx"])
	var a: Vector3 = pts[idx]
	var b: Vector3 = pts[(idx + 1) % pts.size()]
	var seg_len: float = maxf(a.distance_to(b), 1.0)
	var t: float = float(tr["seg_t"]) + (float(tr["speed"]) * delta) / seg_len
	if t >= 1.0:
		idx = (idx + 1) % pts.size()
		tr["seg_idx"] = idx
		tr["seg_t"] = 0.0
		if idx == 1 or idx == 0:
			tr["dwell"] = 3.5
			if _bell_cooldown <= 0.0 and player != null and is_instance_valid(player):
				var head: Node3D = tr["cars"][0] as Node3D
				if head.global_position.distance_to(player.global_position) < 60.0:
					AudioDirector.play_at(&"train_bell", head.global_position, 0.55, 1.0)
					if bool(tr.get("elevated", false)):
						AudioDirector.play_at(&"train_horn", head.global_position, 0.42, randf_range(0.95, 1.04))
					_bell_cooldown = 2.0
		a = pts[idx]
		b = pts[(idx + 1) % pts.size()]
		t = 0.0
	else:
		tr["seg_t"] = t
	var head_pos: Vector3 = a.lerp(b, t)
	var dir: Vector3 = (b - a).normalized()
	var cars: Array = tr["cars"] as Array
	var sp: float = float(tr["spacing"])
	tr["last_delta"] = head_pos - (cars[0] as Node3D).global_position
	for ci: int in cars.size():
		var c: Node3D = cars[ci] as Node3D
		var cp: Vector3 = _sample_back_along_loop(pts, idx, t, float(ci) * sp)
		var cp_ahead: Vector3 = _sample_back_along_loop(pts, idx, t, maxf(float(ci) * sp - 0.8, 0.0))
		c.global_position = cp
		var look_dir: Vector3 = (cp_ahead - cp)
		if look_dir.length_squared() < 0.001:
			look_dir = dir
		c.look_at(cp + look_dir.normalized(), Vector3.UP)


func _sample_back_along_loop(pts: PackedVector3Array, seg_idx: int, seg_t: float, dist_back: float) -> Vector3:
	var cur: int = seg_idx
	var a: Vector3 = pts[cur]
	var b: Vector3 = pts[(cur + 1) % pts.size()]
	var seg_len: float = maxf(a.distance_to(b), 0.1)
	var pos_along: float = seg_t * seg_len - dist_back
	var guard: int = 0
	while pos_along < 0.0 and guard < pts.size():
		guard += 1
		cur = (cur - 1 + pts.size()) % pts.size()
		a = pts[cur]
		b = pts[(cur + 1) % pts.size()]
		seg_len = maxf(a.distance_to(b), 0.1)
		pos_along += seg_len
	return a.lerp(b, clampf(pos_along / seg_len, 0.0, 1.0))


func _check_player_on_roof(tr: Dictionary) -> Vector3:
	var roof_y: float = float(tr["roof_y"])
	var scale_f: float = SCALE_SBAHN if bool(tr["elevated"]) else SCALE_TRAM
	var half_w: float = 0.72 * scale_f
	var half_l: float = 1.42 * scale_f
	var cars: Array = tr["cars"] as Array
	for c: Node3D in cars:
		var local_p: Vector3 = c.to_local(player.global_position)
		if absf(local_p.x) <= half_w and absf(local_p.z) <= half_l \
				and local_p.y >= roof_y - 0.55 and local_p.y <= roof_y + 1.1:
			return tr.get("last_delta", Vector3.ZERO) as Vector3
	return Vector3.INF


## [E] Aufspringen / Klettern auf das Dach eines nahen Zuges.
func mount_nearest_train_roof(who: Node3D = null) -> bool:
	var p: Node3D = who if who != null else player
	if p == null or not is_instance_valid(p):
		return false
	var best_car: Node3D = null
	var best_roof: float = 0.0
	var best_dist: float = 6.5
	for tr: Dictionary in _trains:
		var roof_y: float = float(tr["roof_y"])
		for c: Node3D in tr["cars"] as Array:
			var d: float = p.global_position.distance_to(c.global_position + Vector3(0.0, roof_y * 0.5, 0.0))
			if d < best_dist:
				best_dist = d
				best_car = c
				best_roof = roof_y
	if best_car == null:
		return false
	p.global_position = best_car.global_position + Vector3(0.0, best_roof + 0.15, 0.0)
	if p is CharacterBody3D:
		(p as CharacterBody3D).velocity = Vector3.ZERO
	AudioDirector.play_at(&"jump", p.global_position, 0.65, 1.0)
	return true


func get_hud_status() -> String:
	if not is_surfing:
		return ""
	return "DACH-SURFEN: %s  ·  %.0f km/h  (%.0f m)" % [current_line_name, current_speed_kmh, total_surf_distance]
