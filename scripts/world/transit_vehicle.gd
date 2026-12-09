class_name TransitVehicle
extends Node3D
## Echtzeit-OePNV-Fahrzeug fuer Berlin & Brandenburg:
## BVG-Bus (Doppeldecker/Linienbus), MetroTram, S-Bahn (BR 481),
## U-Bahn sowie Regionalexpress (DB Regio Doppelstockzug bis Brandenburg).
##
## Features:
##  * Sanfte Beschleunigung & Bremskurve exakt bis zum Halteschild
##  * Sich oeffnende Tueren mit akustischem Tuersignal & Stationsdurchsage
##  * Sitzende Fahrgast-NPCs im Innenraum (wechseln an Haltestellen)
##  * Sicheres Einsteigen/Mitfahren als Fahrgast ([F]), Haltewunsch ([E]),
##    Express-Vorsprung im RE ([T]), Aussteigen ohne Durchfallen ([F])
##  * Echtzeit-`linear_velocity` fuer Lasso-/Seil-Schleppphysik!

signal player_boarded(vehicle: TransitVehicle)
signal player_alighted(vehicle: TransitVehicle, stop_name: String)
signal arrived_at_stop(vehicle: TransitVehicle, stop: Dictionary)
signal stop_requested_changed(requested: bool)

enum Kind { BUS, TRAM, SBAHN, UBAHN, REGIO }

const DOOR_CHIME_MAP := {
	Kind.BUS: &"bus_doors",
	Kind.TRAM: &"tram_bell",
	Kind.SBAHN: &"s_bahn_chime",
	Kind.UBAHN: &"s_bahn_chime",
	Kind.REGIO: &"re_horn",
}

var kind: Kind = Kind.BUS
var line_id: String = "100"
var line_name: String = "BVG Bus 100"
var line_color: Color = Color(0.96, 0.80, 0.12)
var direction_label: String = "Alexanderplatz"
var stops: Array[Dictionary] = []
var stop_index: int = 0
var segment_t: float = 0.0
var cruise_speed: float = 15.0
var accel_rate: float = 4.2
var decel_rate: float = 5.4
var current_speed: float = 0.0
var doors_open: bool = true
var dwell_timer: float = 3.2
var stop_requested: bool = false
var rider: Node3D = null
var linear_velocity: Vector3 = Vector3.ZERO
var express_mode: bool = false
var seat_local_offset: Vector3 = Vector3(0.45, 0.95, -0.5)
var door_exit_offset: Vector3 = Vector3(2.35, 0.15, 0.0)
var body_size: Vector3 = Vector3(2.55, 3.6, 10.6)

var _door_nodes: Array[Node3D] = []
var _door_open_offset: float = 0.85
var _passengers: Array[Node3D] = []
var _dest_labels: Array[Label3D] = []
var _collider_body: StaticBody3D = null
var _glass_panes: Array[DestructibleGlassPane] = []
var _interior_root: Node3D = null
var _exterior_model: Node3D = null
var _rng := RandomNumberGenerator.new()
var _announce_cooldown: float = 0.0
var _taillight_mat: StandardMaterial3D = null
var _headlight_mat: StandardMaterial3D = null

static var _shared_mats: Dictionary = {}
static var _glb_cache: Dictionary = {}
static var _train_tex: Texture2D = null


func setup(cfg: Dictionary) -> void:
	kind = int(cfg.get("kind", Kind.BUS)) as Kind
	line_id = String(cfg.get("line_id", "100"))
	line_name = String(cfg.get("line_name", "BVG Bus 100"))
	if kind == Kind.TRAM:
		line_color = Color(0.92, 0.24, 0.20)
	elif kind == Kind.SBAHN:
		line_color = Color(0.20, 0.72, 0.36)
	elif kind == Kind.REGIO:
		line_color = Color(0.88, 0.16, 0.26)
	else:
		line_color = Color(0.96, 0.80, 0.12)
	direction_label = String(cfg.get("direction", "Alexanderplatz"))
	cruise_speed = float(cfg.get("speed", 14.5))
	accel_rate = float(cfg.get("accel", 4.2))
	decel_rate = float(cfg.get("decel", 5.4))
	stops.clear()
	for s: Variant in cfg.get("stops", []):
		if s is Dictionary:
			stops.append((s as Dictionary).duplicate())
	stop_index = clampi(int(cfg.get("start_stop", 0)), 0, maxi(stops.size() - 1, 0))
	segment_t = float(cfg.get("start_t", 0.0))
	_rng.seed = hash(line_id) ^ int(cfg.get("unit_idx", 0))
	name = "Transit_%s_%d" % [line_id.replace(" ", "_"), int(cfg.get("unit_idx", 0))]
	add_to_group(&"transit_vehicles")
	_configure_dimensions()
	_build_vehicle_mesh()
	_build_passengers()
	_snap_to_initial_pose()


func _configure_dimensions() -> void:
	match kind:
		Kind.BUS:
			body_size = Vector3(2.55, 3.85, 10.8)
			seat_local_offset = Vector3(0.55, 1.05, -0.8)
			door_exit_offset = Vector3(2.45, 0.15, 1.8)
		Kind.TRAM:
			body_size = Vector3(2.45, 3.25, 16.4)
			seat_local_offset = Vector3(0.50, 0.95, -1.2)
			door_exit_offset = Vector3(2.35, 0.15, 2.2)
		Kind.SBAHN:
			body_size = Vector3(2.90, 3.55, 23.5)
			seat_local_offset = Vector3(0.65, 1.05, -2.0)
			door_exit_offset = Vector3(2.60, 0.15, 2.8)
		Kind.UBAHN:
			body_size = Vector3(2.65, 3.15, 18.0)
			seat_local_offset = Vector3(0.55, 0.95, -1.4)
			door_exit_offset = Vector3(2.40, 0.15, 2.0)
		Kind.REGIO:
			body_size = Vector3(3.05, 4.45, 28.0)
			seat_local_offset = Vector3(0.70, 2.45, -3.2)
			door_exit_offset = Vector3(2.75, 0.15, 3.6)


static func _mat(key: String, col: Color, rough: float = 0.55,
		metallic: float = 0.15, alpha: float = 1.0, emit: bool = false) -> StandardMaterial3D:
	if _shared_mats.has(key):
		return _shared_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = rough
	m.metallic = metallic
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 2.0
	_shared_mats[key] = m
	return m


func _colors_for_kind() -> Dictionary:
	match kind:
		Kind.BUS:
			return {"main": Color(0.95, 0.77, 0.09), "stripe": Color(0.14, 0.15, 0.18), "key": "bus"}
		Kind.TRAM:
			return {"main": Color(0.96, 0.80, 0.12), "stripe": Color(0.18, 0.18, 0.20), "key": "tram"}
		Kind.SBAHN:
			return {"main": Color(0.90, 0.72, 0.13), "stripe": Color(0.72, 0.14, 0.13), "key": "sbahn"}
		Kind.UBAHN:
			return {"main": Color(0.92, 0.74, 0.14), "stripe": Color(0.22, 0.22, 0.24), "key": "ubahn"}
		Kind.REGIO:
			return {"main": Color(0.84, 0.12, 0.14), "stripe": Color(0.93, 0.94, 0.96), "key": "regio"}
	return {"main": Color(0.9, 0.75, 0.15), "stripe": Color(0.2, 0.2, 0.2), "key": "def"}


func _build_vehicle_mesh() -> void:
	var cinfo: Dictionary = _colors_for_kind()
	var ckey: String = String(cinfo["key"])
	var main_mat: StandardMaterial3D = _mat("tv_main_" + ckey, cinfo["main"] as Color, 0.42, 0.28)
	var stripe_mat: StandardMaterial3D = _mat("tv_stripe_" + ckey, cinfo["stripe"] as Color, 0.48, 0.22)
	var floor_mat: StandardMaterial3D = _mat("tv_floor", Color(0.14, 0.15, 0.17), 0.86, 0.05)
	var glass_mat: StandardMaterial3D = _mat("tv_glass", Color(0.32, 0.46, 0.56), 0.14, 0.15, 0.42)
	var seat_mat: StandardMaterial3D = _mat("tv_seat", Color(0.14, 0.28, 0.46), 0.78, 0.05)

	var w: float = body_size.x
	var h: float = body_size.y
	var l: float = body_size.z

	var built_glb: bool = _build_exterior_glb(w, h, l, cinfo["main"] as Color, cinfo["stripe"] as Color)
	if not built_glb:
		# Bodenplatte & Unterbau (Fallback)
		_add_box("Floor", Vector3(w, 0.26, l), Vector3(0.0, 0.42, 0.0), floor_mat)
		_add_box("Skirt", Vector3(w * 0.98, 0.68, l), Vector3(0.0, 0.88, 0.0), stripe_mat)
		# Dach + Oberdeck-Streifen
		_add_box("Roof", Vector3(w, 0.24, l), Vector3(0.0, h - 0.12, 0.0), main_mat)
		if kind == Kind.BUS or kind == Kind.REGIO:
			_add_box("UpperBand", Vector3(w * 0.98, 0.56, l * 0.98), Vector3(0.0, h - 0.50, 0.0), main_mat)
		# Front & Heck
		_add_box("FrontLower", Vector3(w, h * 0.42, 0.34), Vector3(0.0, h * 0.25, -l * 0.5 + 0.17), main_mat)
		_add_box("BackWall", Vector3(w, h * 0.86, 0.34), Vector3(0.0, h * 0.48, l * 0.5 - 0.17), main_mat)
		# Seitenwaende unterhalb der Fenster
		_add_box("LeftWallLow", Vector3(0.14, h * 0.28, l - 0.6), Vector3(-w * 0.5 + 0.07, 1.18, 0.0), main_mat)
		_add_box("RightWallLow", Vector3(0.14, h * 0.28, l - 2.6), Vector3(w * 0.5 - 0.07, 1.18, -0.6), main_mat)

	# Zerstoerbare Panoramascheiben
	_add_transit_glass("GlassLeft", Vector2(l - 0.8, h * 0.44), Vector3(-w * 0.5 + 0.05, h * 0.62, 0.0), Vector3(0, -PI * 0.5, 0))
	_add_transit_glass("GlassRight", Vector2(l - 2.8, h * 0.44), Vector3(w * 0.5 - 0.05, h * 0.62, -0.6), Vector3(0, PI * 0.5, 0))
	_add_transit_glass("Windshield", Vector2(w * 0.90, h * 0.38), Vector3(0.0, h * 0.64, -l * 0.5 + 0.08), Vector3.ZERO)

	# Schiebetueren auf Bahnsteig-/Gehwegseite (+X)
	for di: int in 2:
		var side_z: float = 1.65 + (0.62 if di == 1 else -0.62)
		var door := _add_box("Door_%d" % di, Vector3(0.10, h * 0.62, 1.15),
			Vector3(w * 0.5 - 0.04, h * 0.40, side_z), stripe_mat)
		door.visibility_range_end = 220.0
		door.set_meta(&"base_z", side_z)
		door.set_meta(&"dir_z", 1.0 if di == 1 else -1.0)
		_door_nodes.append(door)

	# Innensitze + kompletter Fahrgast-/Fahrerraum (Cockpit, Haltestangen, Beleuchtung)
	var num_rows: int = clampi(int(l / 2.6), 3, 8)
	for ri: int in num_rows:
		var sz: float = -l * 0.36 + float(ri) * (l * 0.68 / float(num_rows))
		var sl := _add_box("SeatL_%d" % ri, Vector3(0.75, 0.56, 0.55), Vector3(-w * 0.27, 0.82, sz), seat_mat)
		var sr := _add_box("SeatR_%d" % ri, Vector3(0.75, 0.56, 0.55), Vector3(w * 0.25, 0.82, sz), seat_mat)
		sl.visibility_range_end = 75.0
		sr.visibility_range_end = 75.0
	_build_transit_interior(w, h, l, seat_mat, stripe_mat, glass_mat)

	# Scheinwerfer, Ruecklichter + LED-Linienanzeige
	_headlight_mat = _mat("tv_headlight", Color(1.0, 0.94, 0.78), 0.2, 0.1, 1.0, true).duplicate() as StandardMaterial3D
	_taillight_mat = StandardMaterial3D.new()
	_taillight_mat.albedo_color = Color(0.72, 0.06, 0.06)
	_taillight_mat.roughness = 0.25
	_taillight_mat.emission_enabled = true
	_taillight_mat.emission = Color(1.0, 0.12, 0.10)
	_taillight_mat.emission_energy_multiplier = 2.6
	for sx: float in [-w * 0.34, w * 0.34]:
		var hl := _add_box("HeadL_%d" % int(signf(sx)), Vector3(0.32, 0.18, 0.08),
			Vector3(sx, 0.82, -l * 0.5 - 0.01), _headlight_mat)
		hl.visibility_range_end = 180.0
		var tl := _add_box("TailL_%d" % int(signf(sx)), Vector3(0.32, 0.18, 0.08),
			Vector3(sx, 0.82, l * 0.5 + 0.01), _taillight_mat)
		tl.visibility_range_end = 180.0
	var dest := Label3D.new()
	dest.name = "DestSignFront"
	dest.text = "%s  %s" % [line_id, direction_label]
	dest.position = Vector3(0.0, h - 0.42, -l * 0.5 - 0.04)
	dest.font_size = 38
	dest.pixel_size = 0.008
	dest.visibility_range_end = 36.0
	dest.modulate = Color(1.0, 0.84, 0.24)
	dest.no_depth_test = false
	add_child(dest)
	_dest_labels.append(dest)

	var dest_side := Label3D.new()
	dest_side.name = "DestSignSide"
	dest_side.text = "%s -> %s" % [line_id, direction_label]
	dest_side.position = Vector3(w * 0.5 + 0.04, h * 0.80, -0.5)
	dest_side.rotation.y = PI * 0.5
	dest_side.font_size = 30
	dest_side.pixel_size = 0.007
	dest_side.visibility_range_end = 36.0
	dest_side.modulate = Color(1.0, 0.84, 0.24)
	add_child(dest_side)
	_dest_labels.append(dest_side)

	# Physik-Kollisionskoerper (Layer 5 = Fahrzeuge, damit Schuesse, Autos & 2-Punkt-Lasso greifen!)
	_collider_body = StaticBody3D.new()
	_collider_body.name = "TransitCollider"
	_collider_body.collision_layer = (1 << 0) | (1 << 4)
	_collider_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(w, h * 0.76, l)
	cs.shape = bx
	cs.position = Vector3(0.0, h * 0.46, 0.0)
	_collider_body.add_child(cs)
	_collider_body.set_meta(&"transit_vehicle", self)
	_collider_body.set_meta(&"on_interact", Callable(self, "on_interact"))
	add_child(_collider_body)


func _add_box(bname: String, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = bname
	mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", sz, false, false, true)
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _add_box_to(parent: Node3D, bname: String, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = bname
	mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", sz, false, false, true)
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_transit_glass(gname: String, size_xy: Vector2, pos: Vector3, rot: Vector3) -> void:
	var gp := DestructibleGlassPane.new()
	gp.name = gname
	gp.position = pos
	gp.rotation = rot
	gp.pane_visibility_range_end = 110.0
	gp.setup_pane(size_xy, true, Color(0.42, 0.62, 0.72, 0.32), 45.0, self)
	add_child(gp)
	_glass_panes.append(gp)


func _build_transit_interior(w: float, h: float, l: float,
		seat_mat: Material, dark_mat: Material, glass_mat: Material) -> void:
	_interior_root = Node3D.new()
	_interior_root.name = "TransitInterior"
	add_child(_interior_root)
	var pole_mat: StandardMaterial3D = _mat("tv_pole", Color(0.96, 0.80, 0.12), 0.35, 0.35)
	var lamp_mat: StandardMaterial3D = _mat("tv_lamp", Color(0.95, 0.96, 0.88), 0.2, 0.0, 1.0, true)
	var screen_mat: StandardMaterial3D = _mat("tv_screen", Color(0.18, 0.62, 0.96), 0.2, 0.1, 1.0, true)
	var front_z: float = -l * 0.5 + 0.65

	# Fahrerkabine / Cockpit-Konsole vorne
	_add_box_to(_interior_root, "CabDesk", Vector3(w * 0.82, 0.42, 0.58),
		Vector3(0.0, 1.24, front_z), dark_mat)
	_add_box_to(_interior_root, "CabDriverSeat", Vector3(0.54, 0.72, 0.50),
		Vector3(-0.35, 1.28, front_z + 0.72), seat_mat)
	_add_box_to(_interior_root, "CabPartition", Vector3(w * 0.48, h * 0.42, 0.04),
		Vector3(-w * 0.22, 1.55, front_z + 1.15), glass_mat)

	if kind == Kind.BUS:
		# Grosses Bus-Lenkrad + Fahrschein-Drucker
		var sw_scene: PackedScene = _load_scene("res://assets/vehicles/cockpit/steering_wheel.glb")
		if sw_scene != null:
			var sw_inst: Node3D = sw_scene.instantiate() as Node3D
			if sw_inst != null:
				sw_inst.name = "BusSteeringWheel"
				sw_inst.position = Vector3(-0.35, 1.48, front_z + 0.24)
				sw_inst.rotation = Vector3(deg_to_rad(28.0), 0.0, 0.0)
				sw_inst.scale = Vector3.ONE * 1.18
				for mi: MeshInstance3D in sw_inst.find_children("*", "MeshInstance3D", true, false):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_interior_root.add_child(sw_inst)
		if _interior_root.get_node_or_null("BusSteeringWheel") == null:
			var wheel_mi := MeshInstance3D.new()
			wheel_mi.name = "BusSteeringWheel"
			wheel_mi.mesh = SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/vehicles/transit_steering_wheel_fb.glb",
				"", Vector3.ONE, false, false, true)
			wheel_mi.position = Vector3(-0.35, 1.48, front_z + 0.24)
			wheel_mi.rotation = Vector3(deg_to_rad(28.0), 0.0, 0.0)
			wheel_mi.material_override = dark_mat
			_interior_root.add_child(wheel_mi)
		_add_box_to(_interior_root, "Farebox", Vector3(0.24, 0.34, 0.24),
			Vector3(0.22, 1.42, front_z + 0.12), dark_mat)
	else:
		# Zug-/Tram-Fahrschalter & Bremshebel
		var lever := _add_box_to(_interior_root, "TractionMasterLever", Vector3(0.07, 0.26, 0.07),
			Vector3(-0.46, 1.54, front_z + 0.08), pole_mat)
		lever.rotation.x = -0.25
	# Beleuchteter Tacho & Haltestellen-Monitor innen
	var speedo := MeshInstance3D.new()
	speedo.name = "CabSpeedoDial"
	speedo.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/window_quad_unit.glb",
		"", Vector3(0.18, 0.18, 1.0), false, false, true)
	speedo.position = Vector3(-0.35, 1.48, front_z - 0.14)
	speedo.rotation.x = -0.25
	var smat := StandardMaterial3D.new()
	smat.albedo_texture = ProceduralTextures.speedo_dial_tex(128, false)
	smat.normal_enabled = true
	smat.normal_texture = ProceduralTextures.radial_ridge_normal(128, "dial_norm")
	smat.emission_enabled = true
	smat.emission_texture = smat.albedo_texture
	smat.emission_energy_multiplier = 0.8
	speedo.material_override = smat
	_interior_root.add_child(speedo)

	var daisy_mat: StandardMaterial3D = screen_mat
	const DAISY_PATH: String = "res://assets/textures/shared/signs/bvg_daisy_display.png"
	if ResourceLoader.exists(DAISY_PATH):
		var dtex: Texture2D = load(DAISY_PATH) as Texture2D
		if dtex != null:
			daisy_mat = StandardMaterial3D.new()
			daisy_mat.albedo_texture = dtex
			daisy_mat.emission_enabled = true
			daisy_mat.emission_texture = dtex
			daisy_mat.emission_energy_multiplier = 1.35
	_add_box_to(_interior_root, "InteriorRouteMonitor", Vector3(0.56, 0.24, 0.04),
		Vector3(0.0, h - 0.56, front_z + 1.35), daisy_mat)

	# Gelbe Haltestangen & Decken-Lichtbaender im Fahrgastraum
	var pole_count: int = clampi(int(l / 3.5), 2, 6)
	for pi: int in range(pole_count):
		var pz: float = -l * 0.30 + float(pi) * (l * 0.58 / float(pole_count))
		for sx: float in [-w * 0.18, w * 0.18]:
			_add_box_to(_interior_root, "GrabPole_%d_%d" % [pi, int(signf(sx))],
				Vector3(0.04, h - 0.72, 0.04), Vector3(sx, h * 0.50, pz), pole_mat)
	_add_box_to(_interior_root, "CeilingLightStrip", Vector3(0.18, 0.04, l * 0.82),
		Vector3(0.0, h - 0.26, 0.0), lamp_mat)
	for mi: MeshInstance3D in _interior_root.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 70.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func get_driver_head_local_pos() -> Vector3:
	return seat_local_offset + Vector3(0.0, 1.25, 0.0)


func set_interior_view(enabled: bool) -> void:
	if _exterior_model != null and is_instance_valid(_exterior_model) and kind != Kind.BUS:
		_exterior_model.visible = not enabled


static func _load_scene(path: String) -> PackedScene:
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = _glb_cache.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_glb_cache[path] = ps
	return ps


func _build_exterior_glb(w: float, h: float, l: float, main_col: Color, _stripe_col: Color) -> bool:
	if kind == Kind.BUS:
		var ps: PackedScene = _load_scene("res://assets/vehicles/models/bvg_doubledecker.glb")
		if ps == null:
			return false
		var inst: Node3D = ps.instantiate() as Node3D
		if inst == null:
			return false
		inst.name = "ExteriorGLB"
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 280.0
		add_child(inst)
		_exterior_model = inst
		return true

	var paths: Array[String] = []
	var raw_w: float = 1.13
	var raw_h: float = 2.12
	var raw_l: float = 2.69
	match kind:
		Kind.TRAM:
			paths = [
				"res://assets/vehicles/train/train-tram-modern.glb",
				"res://assets/vehicles/train/train-tram-modern.glb",
			]
			raw_w = 1.13
			raw_h = 2.12
			raw_l = 2.69
		Kind.SBAHN:
			paths = [
				"res://assets/vehicles/train/train-electric-city-a.glb",
				"res://assets/vehicles/train/train-electric-city-b.glb",
				"res://assets/vehicles/train/train-electric-city-c.glb",
			]
			raw_w = 1.10
			raw_h = 2.04
			raw_l = 2.40
		Kind.UBAHN:
			paths = [
				"res://assets/vehicles/train/train-electric-subway-a.glb",
				"res://assets/vehicles/train/train-electric-subway-b.glb",
				"res://assets/vehicles/train/train-electric-subway-c.glb",
			]
			raw_w = 1.35
			raw_h = 1.93
			raw_l = 2.60
		Kind.REGIO:
			paths = [
				"res://assets/vehicles/train/train-electric-double-a.glb",
				"res://assets/vehicles/train/train-electric-double-b.glb",
				"res://assets/vehicles/train/train-electric-double-c.glb",
			]
			raw_w = 1.28
			raw_h = 2.28
			raw_l = 2.50

	if paths.is_empty():
		return false
	if _train_tex == null and ResourceLoader.exists("res://assets/vehicles/train/Textures/colormap.png"):
		_train_tex = load("res://assets/vehicles/train/Textures/colormap.png") as Texture2D

	var root := Node3D.new()
	root.name = "ExteriorGLB"
	var car_count: int = paths.size()
	var car_len: float = l / float(car_count)
	var scl := Vector3(w / raw_w, h / raw_h, car_len / raw_l)
	var any_car: bool = false
	for ci: int in range(car_count):
		var cps: PackedScene = _load_scene(paths[ci])
		if cps == null:
			continue
		var cinst: Node3D = cps.instantiate() as Node3D
		if cinst == null:
			continue
		any_car = true
		cinst.scale = scl
		var z_off: float = -l * 0.5 + car_len * (float(ci) + 0.5)
		cinst.position = Vector3(0.0, 0.36 * scl.y, z_off)
		if ci == car_count - 1 and car_count > 1:
			cinst.rotation.y = PI
		for mi: MeshInstance3D in cinst.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 280.0
			if mi.mesh != null:
				for s: int in mi.mesh.get_surface_count():
					var mat: Material = mi.get_active_material(s)
					if mat is StandardMaterial3D:
						var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						if _train_tex != null and sm.albedo_texture == null:
							sm.albedo_texture = _train_tex
						sm.albedo_color = sm.albedo_color.lerp(main_col, 0.25)
						mi.set_surface_override_material(s, sm)
		root.add_child(cinst)
	if not any_car:
		root.queue_free()
		return false
	add_child(root)
	_exterior_model = root
	return true


func _build_passengers() -> void:
	var coats: Array[Color] = [
		Color(0.24, 0.34, 0.52), Color(0.52, 0.22, 0.24),
		Color(0.26, 0.44, 0.32), Color(0.36, 0.32, 0.44),
	]
	var count: int = _rng.randi_range(2, 4)
	for i: int in count:
		var root := Node3D.new()
		root.name = "Passenger_%d" % i
		var pass_mat: StandardMaterial3D = _mat("tv_pcoat_%d" % i, coats[i % coats.size()], 0.85)
		var guest: Node3D = SharedMaterials.instantiate_glb(
			"res://assets/models/generated/props/club_guest_fallback.glb")
		if guest != null:
			guest.scale = Vector3(0.85, 0.65, 0.85)
			for mi: MeshInstance3D in guest.find_children("*", "MeshInstance3D", true, false):
				mi.material_override = pass_mat
				mi.visibility_range_end = 75.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(guest)
		var sx: float = -body_size.x * 0.27 if i % 2 == 0 else body_size.x * 0.25
		var sz: float = -body_size.z * 0.28 + float(i) * 1.9
		root.position = Vector3(sx, 0.86, sz)
		add_child(root)
		_passengers.append(root)


func _snap_to_initial_pose() -> void:
	if stops.is_empty():
		return
	var a: Dictionary = stops[stop_index]
	var b: Dictionary = stops[(stop_index + 1) % stops.size()]
	var pa: Vector3 = a.get("pos", Vector3.ZERO) as Vector3
	var pb: Vector3 = b.get("pos", Vector3.ZERO) as Vector3
	var pos: Vector3 = pa.lerp(pb, clampf(segment_t, 0.0, 1.0))
	var d: Vector3 = pb - pa
	d.y = 0.0
	if is_inside_tree():
		global_position = pos
		if d.length_squared() > 0.05:
			look_at(pos + d.normalized(), Vector3.UP)
	else:
		position = pos
		if d.length_squared() > 0.05:
			transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), pos)
	_update_dest_signs()


func _update_dest_signs() -> void:
	if stops.is_empty():
		return
	var next_i: int = (stop_index + 1) % stops.size()
	var next_name: String = String(stops[next_i].get("name", direction_label))
	for lbl: Label3D in _dest_labels:
		if is_instance_valid(lbl):
			lbl.text = "%s -> %s" % [line_id, next_name]


func _physics_process(delta: float) -> void:
	if stops.size() < 2:
		return
	if _announce_cooldown > 0.0:
		_announce_cooldown = maxf(_announce_cooldown - delta, 0.0)
	var prev_pos: Vector3 = global_position
	_step_transit_motion(delta)
	linear_velocity = (global_position - prev_pos) / maxf(delta, 0.0001)
	_animate_doors(delta)
	_sync_rider()


func _step_transit_motion(delta: float) -> void:
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = lerpf(0.65, 2.8, GameState.night_factor())
	if doors_open:
		current_speed = move_toward(current_speed, 0.0, decel_rate * 2.0 * delta)
		dwell_timer -= delta
		if _taillight_mat != null:
			_taillight_mat.emission_energy_multiplier = 3.2
		if dwell_timer <= 0.0:
			_close_doors_and_depart()
		return
	var a_dict: Dictionary = stops[stop_index]
	var next_idx: int = (stop_index + 1) % stops.size()
	var b_dict: Dictionary = stops[next_idx]
	var pa: Vector3 = a_dict.get("pos", Vector3.ZERO) as Vector3
	var pb: Vector3 = b_dict.get("pos", Vector3.ZERO) as Vector3
	var seg_len: float = maxf(pa.distance_to(pb), 1.0)
	var rem_dist: float = seg_len * (1.0 - segment_t)
	var brake_dist: float = (current_speed * current_speed) / maxf(2.0 * decel_rate, 0.5)
	var target_v: float = cruise_speed * (1.45 if express_mode else 1.0)
	if rem_dist <= brake_dist + 4.0:
		target_v = clampf(sqrt(maxf(2.0 * decel_rate * rem_dist, 0.0)), 1.8, cruise_speed)
	var rate: float = accel_rate if target_v > current_speed else decel_rate
	var prev_speed: float = current_speed
	current_speed = move_toward(current_speed, target_v, rate * delta)
	if _taillight_mat != null:
		var braking_tv: bool = target_v < prev_speed - 0.35 or current_speed < 0.8
		_taillight_mat.emission_energy_multiplier = 3.2 if braking_tv else 0.95
	if _exterior_model != null and is_instance_valid(_exterior_model):
		var accel_v: float = (current_speed - prev_speed) / maxf(delta, 0.001)
		var target_pitch: float = clampf(accel_v * 0.0028, -0.022, 0.016)
		_exterior_model.rotation.x = lerpf(_exterior_model.rotation.x, target_pitch, clampf(delta * 5.0, 0.0, 1.0))
	segment_t = minf(segment_t + (current_speed * delta) / seg_len, 1.0)
	var pos: Vector3 = pa.lerp(pb, segment_t)
	if kind == Kind.BUS or kind == Kind.TRAM:
		pos.y = maxf(pos.y, WorldBuilder.ground_height(pos.x, pos.z))
	global_position = pos
	var dir: Vector3 = pb - pa
	dir.y = 0.0
	if dir.length_squared() > 0.05:
		var tb: Basis = Basis.looking_at(dir.normalized(), Vector3.UP)
		global_transform.basis = global_transform.basis.slerp(tb, clampf(delta * 4.5, 0.0, 1.0))
	if segment_t >= 0.999:
		_arrive_at_stop(next_idx)


func _arrive_at_stop(next_idx: int) -> void:
	stop_index = next_idx
	segment_t = 0.0
	current_speed = 0.0
	doors_open = true
	stop_requested = false
	var st: Dictionary = stops[stop_index]
	dwell_timer = float(st.get("wait_sec", 4.5 if kind == Kind.REGIO else 3.5))
	_update_dest_signs()
	_rotate_passengers()
	arrived_at_stop.emit(self, st)
	if rider != null:
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("record_stat"):
			gs.call("record_stat", "transit_stops_ridden", 1)
		_emit_stop_announcement("Halt: %s — Türen offen!" % String(st.get("name", "")))
	_play_line_sound(0.55)


func _close_doors_and_depart() -> void:
	doors_open = false
	express_mode = false
	_play_line_sound(0.45)
	if rider != null:
		var next_st: Dictionary = stops[(stop_index + 1) % stops.size()]
		_emit_stop_announcement("Abfahrt %s · Nächster Halt: %s" % [
			line_id, String(next_st.get("name", ""))])


func _play_line_sound(vol: float) -> void:
	if _announce_cooldown > 0.0:
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var p: Node3D = tree.get_first_node_in_group(&"player") as Node3D
	if p == null or global_position.distance_to(p.global_position) > 75.0:
		return
	_announce_cooldown = 1.2
	var snd: StringName = DOOR_CHIME_MAP.get(kind, &"bus_doors") as StringName
	AudioDirector.play_at(snd, global_position, vol, randf_range(0.96, 1.04))


func _emit_stop_announcement(msg: String) -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("emit_subtitle"):
		gs.call("emit_subtitle", line_name, msg, "transit_announce", 2.8, global_position)


func _rotate_passengers() -> void:
	for i: int in _passengers.size():
		if _rng.randf() < 0.35:
			_passengers[i].visible = _rng.randf() > 0.20


func _animate_doors(delta: float) -> void:
	var open_k: float = 1.0 if doors_open else 0.0
	for d: Node3D in _door_nodes:
		if not is_instance_valid(d):
			continue
		var base_z: float = float(d.get_meta(&"base_z", 0.0))
		var dir_z: float = float(d.get_meta(&"dir_z", 1.0))
		var target_z: float = base_z + dir_z * _door_open_offset * open_k
		d.position.z = lerpf(d.position.z, target_z, clampf(delta * 8.0, 0.0, 1.0))


func _sync_rider() -> void:
	if rider == null or not is_instance_valid(rider):
		rider = null
		return
	rider.global_position = to_global(seat_local_offset)
	if "velocity" in rider:
		rider.set("velocity", Vector3.ZERO)


func is_public_transit() -> bool:
	return true


func on_interact(player: Node3D) -> void:
	if rider == player:
		request_stop()
	else:
		board_player(player)


func board_player(player: Node3D) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if rider != null and rider != player:
		return false
	rider = player
	player.set("current_vehicle", self)
	if player is CollisionObject3D:
		(player as CollisionObject3D).collision_layer = 0
		(player as CollisionObject3D).collision_mask = 0
	player.visible = true
	player.global_position = to_global(seat_local_offset)
	_play_line_sound(0.65)
	_emit_stop_announcement("Willkommen in %s! Nächster Halt: %s" % [
		line_name, get_next_stop_name()])
	player_boarded.emit(self)
	return true


func leave_player() -> void:
	if rider == null or not is_instance_valid(rider):
		rider = null
		return
	var p: Node3D = rider
	rider = null
	var st_name: String = get_current_stop_name()
	var exit_world: Vector3 = to_global(door_exit_offset)
	var gy: float = WorldBuilder.ground_height(exit_world.x, exit_world.z)
	if kind == Kind.SBAHN or (kind == Kind.REGIO and global_position.y > 2.5):
		exit_world.y = global_position.y + 0.15
	else:
		exit_world.y = maxf(exit_world.y, gy + 0.15)
	p.set("current_vehicle", null)
	if p is CollisionObject3D:
		(p as CollisionObject3D).collision_layer = 1 << 2
		(p as CollisionObject3D).collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	p.visible = true
	p.global_position = exit_world
	if "velocity" in p:
		p.set("velocity", Vector3.ZERO)
	_play_line_sound(0.55)
	player_alighted.emit(self, st_name)


func exit_driver() -> Vector3:
	var exit_world: Vector3 = to_global(door_exit_offset)
	var gy: float = WorldBuilder.ground_height(exit_world.x, exit_world.z)
	if kind == Kind.SBAHN or (kind == Kind.REGIO and global_position.y > 2.5):
		exit_world.y = global_position.y + 0.15
	else:
		exit_world.y = maxf(exit_world.y, gy + 0.15)
	var st_name: String = get_current_stop_name()
	if rider != null:
		rider = null
		_play_line_sound(0.55)
		player_alighted.emit(self, st_name)
	return exit_world


func request_stop() -> bool:
	stop_requested = true
	stop_requested_changed.emit(true)
	AudioDirector.play_ui(&"ui_click", 0.42)
	return true


func trigger_express_hop() -> Dictionary:
	if stops.size() < 2:
		return {}
	if doors_open:
		dwell_timer = 0.0
		_close_doors_and_depart()
	var target_idx: int = (stop_index + 1) % stops.size()
	_arrive_at_stop(target_idx)
	var st: Dictionary = stops[target_idx]
	global_position = st.get("pos", global_position) as Vector3
	_sync_rider()
	return st


func warp_to_stop(target_idx: int) -> void:
	if stops.is_empty():
		return
	stop_index = clampi(target_idx, 0, stops.size() - 1)
	segment_t = 0.0
	current_speed = 0.0
	doors_open = true
	dwell_timer = 4.2
	_snap_to_initial_pose()
	_update_dest_signs()


func get_current_stop_name() -> String:
	if stops.is_empty():
		return direction_label
	return String(stops[clampi(stop_index, 0, stops.size() - 1)].get("name", direction_label))


func get_next_stop_name() -> String:
	if stops.is_empty():
		return direction_label
	return String(stops[(stop_index + 1) % stops.size()].get("name", direction_label))


func get_transit_hud_line() -> String:
	var kmh: float = current_speed * 3.6
	var cur: String = get_current_stop_name()
	var nxt: String = get_next_stop_name()
	var status: String = "TÜREN OFFEN" if doors_open else ("HALTEWUNSCH" if stop_requested else "%.0f km/h" % kmh)
	var hint: String = "[F] Aussteigen · [E] Stopp"
	if kind == Kind.REGIO or kind == Kind.SBAHN:
		hint += " · [T] Nächste Station"
	return "%s (%s) · %s → %s  |  %s" % [line_name, status, cur, nxt, hint]


func get_interact_prompt() -> String:
	if rider != null:
		return get_transit_hud_line()
	return "[F] In %s einsteigen (Richtung %s)" % [line_name, get_next_stop_name()]


func handle_passenger_input(p_node: Node3D, _delta: float) -> void:
	if p_node == null:
		return
	var hud_n: Variant = p_node.get("_hud")
	if Input.is_action_just_pressed("interact") and request_stop():
		if hud_n is Node and (hud_n as Node).has_method("show_toast"):
			(hud_n as Node).call("show_toast",
				"Haltewunsch: Nächster Halt %s" % get_next_stop_name(), 2.0)
	if Input.is_action_just_pressed("cycle_fuel"):
		var st_d: Dictionary = trigger_express_hop()
		var stop_nm: String = String(st_d.get("name", ""))
		if not stop_nm.is_empty() and hud_n is Node and (hud_n as Node).has_method("show_toast"):
			(hud_n as Node).call("show_toast", "Express-Halt: %s" % stop_nm, 2.2)
