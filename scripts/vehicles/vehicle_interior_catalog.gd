class_name VehicleInteriorCatalog
extends RefCounted
## Vehicle-specific cockpit specifications and optional imported cockpit assets.

const CAR_WINDOW_TINT := Color(0.56, 0.76, 0.86, 0.22)
const COCKPIT_DIR := "res://assets/vehicles/cockpit/"

static var _cockpit_cache: Dictionary = {}


static func load_cockpit_glb(fname: String) -> Node3D:
	var path: String = COCKPIT_DIR + fname
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = _cockpit_cache.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_cockpit_cache[path] = ps
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate() as Node3D
	if inst != null:
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


static func spec_for_skin(s: StringName) -> Dictionary:
	match s:
		&"motorcycle":
			return {
				"head": Vector3(0.0, 0.88, 0.14),
				"wheel": Vector3(0.0, 0.56, -0.34),
				"dash_z": -0.44,
				"dash_y": 0.48,
				"width": 0.72,
				"trim": Color(0.14, 0.15, 0.17),
				"accent": Color(0.82, 0.22, 0.18),
				"has_roof": false,
			}
		&"race":
			return {
				"head": Vector3(0.0, 0.58, 0.16),
				"wheel": Vector3(0.0, 0.34, -0.22),
				"dash_z": -0.34,
				"dash_y": 0.30,
				"width": 1.05,
				"cab_top": 0.74,
				"wind_z": -0.40,
				"rear_z": 0.48,
				"trim": Color(0.10, 0.10, 0.12),
				"accent": Color(0.95, 0.22, 0.14),
				"has_roof": false,
				"center_seat": true,
			}
		&"truck", &"delivery", &"delivery_flat", &"garbage", &"firetruck", &"loader", &"truck_green", &"truck_red":
			var forward_cab: float = -0.36 if s in [&"delivery", &"garbage", &"firetruck"] else -0.18
			return {
				"head": Vector3(-0.38, 0.96, forward_cab + 0.14),
				"wheel": Vector3(-0.38, 0.58, forward_cab - 0.28),
				"dash_z": forward_cab - 0.42,
				"dash_y": 0.54,
				"width": 1.56,
				"cab_top": 1.24,
				"wind_z": forward_cab - 0.52,
				"rear_z": forward_cab + 0.52,
				"trim": Color(0.14, 0.15, 0.16),
				"accent": Color(0.92, 0.56, 0.14),
				"has_roof": true,
				"heavy": true,
			}
		&"bvg", &"van", &"ambulance":
			return {
				"head": Vector3(-0.36, 0.88, -0.14),
				"wheel": Vector3(-0.36, 0.52, -0.52),
				"dash_z": -0.66,
				"dash_y": 0.48,
				"width": 1.54,
				"cab_top": 1.16,
				"wind_z": -0.76,
				"rear_z": 0.78,
				"trim": Color(0.16, 0.17, 0.19),
				"accent": Color(0.96, 0.78, 0.12) if s == &"bvg" else Color(0.90, 0.24, 0.20),
				"has_roof": true,
			}
		&"suv", &"luxury_suv":
			return {
				"head": Vector3(-0.35, 0.80, 0.06),
				"wheel": Vector3(-0.35, 0.46, -0.32),
				"dash_z": -0.48,
				"dash_y": 0.42,
				"width": 1.50,
				"cab_top": 1.06,
				"wind_z": -0.58,
				"rear_z": 0.74,
				"trim": Color(0.16, 0.12, 0.10) if s == &"luxury_suv" else Color(0.14, 0.15, 0.17),
				"accent": Color(0.76, 0.58, 0.30) if s == &"luxury_suv" else Color(0.28, 0.66, 0.94),
				"has_roof": true,
			}
		_:
			var ac := Color(0.28, 0.66, 0.94)
			var tr := Color(0.12, 0.13, 0.15)
			if s == &"taxi":
				ac = Color(0.92, 0.80, 0.24)
				tr = Color(0.20, 0.18, 0.15)
			elif s == &"police":
				ac = Color(0.22, 0.54, 1.0)
			elif s == &"sports" or s == &"hatchback":
				ac = Color(0.95, 0.24, 0.18)
			return {
				"head": Vector3(-0.34, 0.72, 0.08),
				"wheel": Vector3(-0.34, 0.42, -0.30),
				"dash_z": -0.44,
				"dash_y": 0.36,
				"width": 1.44,
				"cab_top": 0.96,
				"wind_z": -0.52,
				"rear_z": 0.66,
				"trim": tr,
				"accent": ac,
				"has_roof": true,
			}
