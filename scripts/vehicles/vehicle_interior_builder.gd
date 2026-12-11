class_name VehicleInteriorBuilder
extends Node3D
## Baut echte 3D-Fahrzeug-Innenraeume (Cockpits, Sitze, Armaturenbrett,
## mitdrehendes Lenkrad, Tacho-/Drehzahl-Nadeln, Mittelkonsole, Pedale,
## Rueckspiegel, A/B-Saeulen + zerstoerbare Front-/Heck-/Seitenscheiben)
## fuer ALLE 20 Fahrzeugtypen in `VehicleController`.
##
## In der Ego-Ansicht (`set_interior_view(true)`) schaltet die Aussenkarosserie
## auf `CULL_BACK`, sodass die Motorhaube und Strasse frei sichtbar bleiben,
## waehrend dieses Innenraum-Cockpit den kompletten Fahrerraum bildet.

const VehicleInteriorCatalog := preload("res://scripts/vehicles/vehicle_interior_catalog.gd")
const VehicleInteriorParts := preload("res://scripts/vehicles/vehicle_interior_parts.gd")


static func _load_cockpit_glb(fname: String) -> Node3D:
	return VehicleInteriorCatalog.load_cockpit_glb(fname)

var vehicle: RigidBody3D = null
var skin: StringName = &"civilian"
var interior_view_active: bool = false
var driver_head_local: Vector3 = Vector3(-0.34, 0.74, 0.08)
var wheel_pivot_local: Vector3 = Vector3(-0.34, 0.44, -0.34)
var is_motorcycle: bool = false

var _steering_pivot: Node3D = null
var _speed_needle: Node3D = null
var _rpm_needle: Node3D = null
var _gas_pedal: Node3D = null
var _brake_pedal: Node3D = null
var _driver_headrest: Node3D = null
var _glass_panes: Array[DestructibleGlassPane] = []
var _body_meshes_cached: Array[Dictionary] = []


func build_for(owner_vehicle: RigidBody3D, body_visual: Node3D,
		veh_skin: StringName) -> void:
	vehicle = owner_vehicle
	skin = veh_skin
	is_motorcycle = (skin == &"motorcycle")
	_cache_body_materials(body_visual)
	var spec: Dictionary = _spec_for_skin(skin)
	driver_head_local = spec["head"] as Vector3
	wheel_pivot_local = spec["wheel"] as Vector3

	if is_motorcycle:
		_build_motorcycle_cockpit(spec)
	else:
		_build_cabin_interior(spec)
		_build_destructible_windows(spec)
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi.visibility_range_end <= 0.0:
			mi.visibility_range_end = 55.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _cache_body_materials(body_visual: Node3D) -> void:
	_body_meshes_cached.clear()
	if body_visual == null:
		return
	for mi: MeshInstance3D in body_visual.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var n_low: String = String(mi.name).to_lower()
		if n_low.begins_with("wheel"):
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(s)
			if mat is BaseMaterial3D:
				_body_meshes_cached.append({
					"mesh": mi,
					"surface": s,
					"orig_mat": mat,
					"orig_cull": (mat as BaseMaterial3D).cull_mode,
				})


func set_interior_view(enabled: bool) -> void:
	interior_view_active = enabled
	for entry: Dictionary in _body_meshes_cached:
		var mi: MeshInstance3D = entry["mesh"] as MeshInstance3D
		if mi == null or not is_instance_valid(mi):
			continue
		var s: int = int(entry["surface"])
		var orig_mat: BaseMaterial3D = entry["orig_mat"] as BaseMaterial3D
		if enabled:
			var ego_mat := orig_mat.duplicate() as BaseMaterial3D
			ego_mat.cull_mode = BaseMaterial3D.CULL_BACK
			mi.set_surface_override_material(s, ego_mat)
		else:
			mi.set_surface_override_material(s, orig_mat)
	if _driver_headrest != null and is_instance_valid(_driver_headrest):
		_driver_headrest.visible = not enabled


func tick(delta: float, steer: float, throttle: float, brake: float,
		speed_kmh: float, top_speed: float) -> void:
	if _steering_pivot != null and is_instance_valid(_steering_pivot):
		if is_motorcycle:
			_steering_pivot.rotation.y = lerpf(_steering_pivot.rotation.y, steer * 0.48, clampf(delta * 12.0, 0.0, 1.0))
		else:
			_steering_pivot.rotation.z = lerpf(_steering_pivot.rotation.z, steer * 2.15, clampf(delta * 12.0, 0.0, 1.0))
	if _speed_needle != null and is_instance_valid(_speed_needle):
		var spd_frac: float = clampf(speed_kmh / maxf(top_speed, 60.0), 0.0, 1.0)
		var target_z: float = lerpf(deg_to_rad(125.0), deg_to_rad(-125.0), spd_frac)
		_speed_needle.rotation.z = lerpf(_speed_needle.rotation.z, target_z, clampf(delta * 8.0, 0.0, 1.0))
	if _rpm_needle != null and is_instance_valid(_rpm_needle):
		var rpm_frac: float = clampf(0.16 + absf(throttle) * 0.45 + fmod(speed_kmh * 0.025, 0.52), 0.08, 0.96)
		var rpm_z: float = lerpf(deg_to_rad(125.0), deg_to_rad(-125.0), rpm_frac)
		_rpm_needle.rotation.z = lerpf(_rpm_needle.rotation.z, rpm_z, clampf(delta * 10.0, 0.0, 1.0))
	if _gas_pedal != null and is_instance_valid(_gas_pedal):
		_gas_pedal.rotation.x = lerpf(0.35, 0.02, clampf(throttle, 0.0, 1.0))
	if _brake_pedal != null and is_instance_valid(_brake_pedal):
		_brake_pedal.rotation.x = lerpf(0.35, 0.02, clampf(brake, 0.0, 1.0))


func shatter_windshield(impact_speed: float = 20.0) -> void:
	for gp: DestructibleGlassPane in _glass_panes:
		if is_instance_valid(gp) and gp.name == "FrontWindshield" and not gp.is_broken():
			gp.damage_glass(maxf(impact_speed * 2.5, 45.0), gp.global_position,
				vehicle.global_transform.basis.z if vehicle != null else Vector3.BACK)


func repair_all_glass() -> void:
	for gp: DestructibleGlassPane in _glass_panes:
		if is_instance_valid(gp):
			gp.repair()


func get_glass_panes() -> Array[DestructibleGlassPane]:
	return _glass_panes


func get_steering_world_center() -> Vector3:
	if _steering_pivot != null and is_instance_valid(_steering_pivot) and _steering_pivot.is_inside_tree():
		return _steering_pivot.global_position
	return vehicle.to_global(wheel_pivot_local) if vehicle != null else global_position


func _spec_for_skin(s: StringName) -> Dictionary:
	return VehicleInteriorCatalog.spec_for_skin(s)


func _build_motorcycle_cockpit(spec: Dictionary) -> void:
	var chrome := VehicleInteriorParts.create_material(Color(0.76, 0.78, 0.82), 0.25, 0.85)
	var rubber := VehicleInteriorParts.create_material(Color(0.08, 0.08, 0.09), 0.88, 0.05)
	var dash_m := VehicleInteriorParts.create_material(spec["trim"] as Color, 0.65, 0.2)
	var accent := VehicleInteriorParts.create_material(spec["accent"] as Color, 0.35, 0.3, true, 1.3)

	_steering_pivot = Node3D.new()
	_steering_pivot.name = "HandlebarPivot"
	_steering_pivot.position = wheel_pivot_local
	add_child(_steering_pivot)

	var hb_glb: Node3D = _load_cockpit_glb("moto_handlebar.glb")
	if hb_glb != null:
		_steering_pivot.add_child(hb_glb)
	else:
		# Gabelbruecke & Lenkerstange (Fallback)
		VehicleInteriorParts.add_box_part(_steering_pivot, "TripleClamp", Vector3(0.24, 0.04, 0.08), Vector3(0, 0.0, 0), chrome)
		VehicleInteriorParts.add_cylinder_part(_steering_pivot, "HandlebarBar", 0.018, 0.66, Vector3(0, 0.04, 0.02), chrome, Vector3(0, 0, PI * 0.5))
		for sx: float in [-0.28, 0.28]:
			VehicleInteriorParts.add_cylinder_part(_steering_pivot, "Grip_%d" % int(signf(sx)), 0.024, 0.14, Vector3(sx, 0.04, 0.02), rubber, Vector3(0, 0, PI * 0.5))
			VehicleInteriorParts.add_box_part(_steering_pivot, "BrakeLever_%d" % int(signf(sx)), Vector3(0.11, 0.012, 0.02), Vector3(sx * 0.82, 0.03, -0.03), chrome)
			VehicleInteriorParts.add_cylinder_part(_steering_pivot, "MirrorArm_%d" % int(signf(sx)), 0.008, 0.14, Vector3(sx * 0.76, 0.12, 0.0), chrome)
			VehicleInteriorParts.add_box_part(_steering_pivot, "MirrorHead_%d" % int(signf(sx)), Vector3(0.11, 0.06, 0.02), Vector3(sx * 0.84, 0.19, 0.0), dash_m)
			VehicleInteriorParts.add_box_part(_steering_pivot, "MirrorGlass_%d" % int(signf(sx)), Vector3(0.095, 0.045, 0.005), Vector3(sx * 0.84, 0.19, 0.012), chrome)

	# Runder Tacho direkt ueber der Gabelbruecke
	_build_gauge_pod(_steering_pivot, Vector3(0, 0.06, -0.07), true)
	# Tankdeckel & Cockpitverkleidung
	var tank_cap := MeshInstance3D.new()
	tank_cap.name = "TankCap"
	tank_cap.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/vehicles/cockpit_moto_tank.glb",
		"", Vector3.ONE, false, true, true)
	tank_cap.position = Vector3(0, 0.35, -0.10)
	tank_cap.material_override = chrome
	tank_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tank_cap)
	VehicleInteriorParts.add_box_part(self, "DisplayLED", Vector3(0.04, 0.012, 0.012), Vector3(0, 0.58, -0.40), accent)


func _build_cabin_interior(spec: Dictionary) -> void:
	var w: float = float(spec["width"])
	var dash_z: float = float(spec["dash_z"])
	var dash_y: float = float(spec["dash_y"])
	var wind_z: float = float(spec["wind_z"])
	var rear_z: float = float(spec["rear_z"])
	var cab_top: float = float(spec["cab_top"])
	var center_seat: bool = bool(spec.get("center_seat", false))

	var trim_m := VehicleInteriorParts.create_material(spec["trim"] as Color, 0.78, 0.08)
	var dark_m := VehicleInteriorParts.create_material(Color(0.07, 0.08, 0.09), 0.85, 0.05)
	var seat_m := VehicleInteriorParts.create_material((spec["trim"] as Color).lightened(0.08), 0.82, 0.04)
	var metal_m := VehicleInteriorParts.create_material(Color(0.62, 0.65, 0.70), 0.30, 0.78)
	var accent_m := VehicleInteriorParts.create_material(spec["accent"] as Color, 0.32, 0.25, true, 1.1)

	# Bodenplatte & Armaturenbrett
	VehicleInteriorParts.add_box_part(self, "CabinFloor", Vector3(w * 0.92, 0.05, rear_z - wind_z + 0.12),
		Vector3(0, 0.05, (wind_z + rear_z) * 0.5), dark_m)
	VehicleInteriorParts.add_box_part(self, "DashboardMain", Vector3(w * 0.92, 0.24, 0.28),
		Vector3(0, dash_y, dash_z), trim_m)
	VehicleInteriorParts.add_box_part(self, "DashboardUpperHood", Vector3(w * 0.92, 0.05, 0.30),
		Vector3(0, dash_y + 0.13, dash_z - 0.02), dark_m)
	VehicleInteriorParts.add_box_part(self, "CenterConsole", Vector3(0.24, 0.22, 0.62),
		Vector3(0, dash_y - 0.16, dash_z + 0.36), trim_m)
	var shifter_glb: Node3D = _load_cockpit_glb("gear_shifter.glb")
	if shifter_glb != null:
		shifter_glb.position = Vector3(0.02, dash_y - 0.06, dash_z + 0.34)
		add_child(shifter_glb)
	else:
		VehicleInteriorParts.add_box_part(self, "GearShifter", Vector3(0.035, 0.16, 0.035),
			Vector3(0.02, dash_y - 0.02, dash_z + 0.34), metal_m, Vector3(0.15, 0, 0))
		VehicleInteriorParts.add_box_part(self, "ShifterKnob", Vector3(0.055, 0.055, 0.055),
			Vector3(0.02, dash_y + 0.06, dash_z + 0.32), dark_m)

	# Tacho & Drehzahlmesser hinter dem Lenkrad
	var driver_x: float = 0.0 if center_seat else wheel_pivot_local.x
	_build_gauge_pod(self, Vector3(driver_x, dash_y + 0.09, dash_z + 0.145), false)

	# Lenksaeule & mitdrehendes Lenkrad
	VehicleInteriorParts.add_cylinder_part(self, "SteeringColumn", 0.032, 0.20,
		wheel_pivot_local + Vector3(0, -0.02, -0.10), dark_m, Vector3(deg_to_rad(68.0), 0, 0))
	_steering_pivot = Node3D.new()
	_steering_pivot.name = "SteeringWheelPivot"
	_steering_pivot.position = wheel_pivot_local
	_steering_pivot.rotation = Vector3(deg_to_rad(-22.0), 0, 0)
	add_child(_steering_pivot)
	_build_steering_wheel(_steering_pivot, dark_m, metal_m, accent_m)

	# Gas- & Bremspedal
	_gas_pedal = Node3D.new()
	_gas_pedal.position = Vector3(driver_x + 0.08, 0.12, dash_z + 0.08)
	add_child(_gas_pedal)
	VehicleInteriorParts.add_box_part(_gas_pedal, "GasPedalPad", Vector3(0.05, 0.11, 0.02), Vector3(0, 0.04, 0), metal_m)
	_brake_pedal = Node3D.new()
	_brake_pedal.position = Vector3(driver_x - 0.05, 0.12, dash_z + 0.08)
	add_child(_brake_pedal)
	VehicleInteriorParts.add_box_part(_brake_pedal, "BrakePedalPad", Vector3(0.08, 0.09, 0.02), Vector3(0, 0.04, 0), dark_m)

	# Sitze (Fahrer + Beifahrer)
	var seat_xs: Array[float] = [0.0]
	if not center_seat:
		seat_xs = [driver_x, -driver_x]
	for s_idx: int in range(seat_xs.size()):
		var sx: float = seat_xs[s_idx]
		var sz: float = driver_head_local.z + 0.06
		var seat_glb: Node3D = _load_cockpit_glb("car_seat.glb")
		if seat_glb != null:
			seat_glb.name = "CarSeat_%d" % s_idx
			seat_glb.position = Vector3(sx, 0.18, sz)
			add_child(seat_glb)
		else:
			VehicleInteriorParts.add_box_part(self, "SeatCushion_%d" % s_idx, Vector3(0.46, 0.10, 0.46), Vector3(sx, 0.24, sz - 0.10), seat_m)
			VehicleInteriorParts.add_box_part(self, "SeatBack_%d" % s_idx, Vector3(0.44, 0.48, 0.10),
				Vector3(sx, 0.50, sz + 0.14), seat_m, Vector3(deg_to_rad(-10.0), 0, 0))
		var hr := VehicleInteriorParts.add_box_part(self, "Headrest_%d" % s_idx, Vector3(0.22, 0.16, 0.09),
			Vector3(sx, 0.82, sz + 0.18), seat_m)
		if s_idx == 0:
			_driver_headrest = hr

	# Tueroberkanten / Armlehnen
	for side: float in [-1.0, 1.0]:
		VehicleInteriorParts.add_box_part(self, "DoorPanel_%d" % int(side), Vector3(0.07, 0.34, rear_z - wind_z - 0.15),
			Vector3(side * (w * 0.46), dash_y - 0.02, (wind_z + rear_z) * 0.5), trim_m)
		VehicleInteriorParts.add_box_part(self, "DoorArmrest_%d" % int(side), Vector3(0.09, 0.05, 0.48),
			Vector3(side * (w * 0.42), dash_y - 0.06, driver_head_local.z - 0.08), dark_m)

	# A-Saeulen, Dachhimmel, Sonnenblenden & Rueckspiegel
	if bool(spec.get("has_roof", true)):
		var wind_mid_z: float = (wind_z + dash_z) * 0.5 + 0.04
		var wind_h: float = cab_top - (dash_y + 0.12)
		var tilt: float = atan2(wind_mid_z - dash_z, maxf(wind_h, 0.2))
		for side: float in [-1.0, 1.0]:
			VehicleInteriorParts.add_box_part(self, "APillar_%d" % int(side), Vector3(0.055, wind_h + 0.06, 0.06),
				Vector3(side * (w * 0.45), dash_y + 0.12 + wind_h * 0.5, wind_mid_z),
				trim_m, Vector3(-tilt * 0.55, 0, 0))
			VehicleInteriorParts.add_box_part(self, "BPillar_%d" % int(side), Vector3(0.06, wind_h + 0.22, 0.08),
				Vector3(side * (w * 0.46), dash_y + wind_h * 0.5, driver_head_local.z + 0.24), trim_m)
		VehicleInteriorParts.add_box_part(self, "WindshieldHeader", Vector3(w * 0.90, 0.06, 0.10),
			Vector3(0, cab_top - 0.03, wind_mid_z + 0.12), trim_m)
		VehicleInteriorParts.add_box_part(self, "RoofLiner", Vector3(w * 0.88, 0.04, rear_z - wind_mid_z),
			Vector3(0, cab_top - 0.01, (wind_mid_z + rear_z) * 0.5), trim_m)
		# Sonnenblende & Rueckspiegel
		VehicleInteriorParts.add_box_part(self, "SunVisorDriver", Vector3(0.36, 0.10, 0.02),
			Vector3(driver_x, cab_top - 0.08, wind_mid_z + 0.18), dark_m, Vector3(0.28, 0, 0))
		var mir_glb: Node3D = _load_cockpit_glb("rear_mirror.glb")
		if mir_glb != null:
			mir_glb.position = Vector3(0, cab_top - 0.12, wind_mid_z + 0.15)
			add_child(mir_glb)
		else:
			VehicleInteriorParts.add_box_part(self, "RearviewMirrorMount", Vector3(0.03, 0.07, 0.03),
				Vector3(0, cab_top - 0.08, wind_mid_z + 0.14), dark_m)
			VehicleInteriorParts.add_box_part(self, "RearviewMirrorBody", Vector3(0.22, 0.06, 0.025),
				Vector3(0, cab_top - 0.12, wind_mid_z + 0.15), dark_m)
			VehicleInteriorParts.add_box_part(self, "RearviewMirrorGlass", Vector3(0.20, 0.048, 0.006),
				Vector3(0, cab_top - 0.12, wind_mid_z + 0.165), metal_m)
	elif skin == &"race":
		# Offenes Cockpit: Ueberrollbuegel & Frontstrebe
		for side: float in [-0.36, 0.36]:
			VehicleInteriorParts.add_cylinder_part(self, "RollHoop_%d" % int(signf(side)), 0.026, 0.52,
				Vector3(side, 0.58, 0.36), accent_m)
		VehicleInteriorParts.add_cylinder_part(self, "RollTop", 0.026, 0.72, Vector3(0, 0.82, 0.36), accent_m, Vector3(0, 0, PI * 0.5))

	# Fahrzeug-spezifische Ausstattung (Polizei-MDT, Taxi-Taxameter, Sport-Navi)
	_build_skin_specialty_equipment(spec, dark_m, metal_m, accent_m)


func _build_steering_wheel(pivot: Node3D, rim_m: Material, spoke_m: Material, accent_m: Material) -> void:
	var sw_glb: Node3D = _load_cockpit_glb("steering_wheel.glb")
	if sw_glb != null:
		var scl: float = 1.18 if (skin == &"truck" or skin == &"bvg") else 1.0
		sw_glb.scale = Vector3.ONE * scl
		pivot.add_child(sw_glb)
		return
	var r: float = 0.175 if skin != &"truck" and skin != &"bvg" else 0.21
	var segs: int = 12
	for i: int in range(segs):
		var a: float = TAU * float(i) / float(segs)
		var seg_len: float = TAU * r / float(segs) + 0.01
		VehicleInteriorParts.add_box_part(pivot, "Rim_%d" % i, Vector3(seg_len, 0.028, 0.028),
			Vector3(cos(a) * r, sin(a) * r, 0.0), rim_m, Vector3(0, 0, a + PI * 0.5))
	# Speichen & Nabe + Top-Markierung
	VehicleInteriorParts.add_box_part(pivot, "WheelHub", Vector3(0.11, 0.09, 0.04), Vector3(0, 0, 0), rim_m)
	VehicleInteriorParts.add_box_part(pivot, "SpokeL", Vector3(r * 0.9, 0.032, 0.02), Vector3(-r * 0.45, -0.01, 0), spoke_m)
	VehicleInteriorParts.add_box_part(pivot, "SpokeR", Vector3(r * 0.9, 0.032, 0.02), Vector3(r * 0.45, -0.01, 0), spoke_m)
	VehicleInteriorParts.add_box_part(pivot, "SpokeB", Vector3(0.036, r * 0.9, 0.02), Vector3(0, -r * 0.45, 0), spoke_m)
	VehicleInteriorParts.add_box_part(pivot, "TopStripe", Vector3(0.032, 0.032, 0.032), Vector3(0, r, 0), accent_m)


func _build_gauge_pod(parent: Node3D, pos: Vector3, single_pod: bool) -> void:
	var pod := Node3D.new()
	pod.name = "GaugeCluster"
	pod.position = pos
	parent.add_child(pod)
	if not single_pod:
		var dash_glb: Node3D = _load_cockpit_glb("dash_cluster.glb")
		if dash_glb != null:
			dash_glb.position = Vector3(0.0, -0.06, -0.068)
			pod.add_child(dash_glb)
	var bezel := VehicleInteriorParts.create_material(Color(0.06, 0.07, 0.08), 0.6, 0.2)
	var needle_m := VehicleInteriorParts.create_material(Color(0.98, 0.28, 0.16), 0.3, 0.1, true, 1.8)
	var dial_tex: Texture2D = ProceduralTextures.speedo_dial_tex(128, false)
	var red_tex: Texture2D = ProceduralTextures.speedo_dial_tex(128, true)

	var offsets: Array[float] = [0.0]
	if not single_pod:
		offsets = [-0.065, 0.065]
	for idx: int in range(offsets.size()):
		var ox: float = offsets[idx]
		var dial := MeshInstance3D.new()
		dial.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/window_quad_unit.glb",
			"", Vector3.ONE, false, false, true)
		dial.scale = Vector3(0.11, 0.11, 1.0)
		dial.position = Vector3(ox, 0.0, 0.008)
		var dm := StandardMaterial3D.new()
		dm.albedo_texture = red_tex if idx == 1 else dial_tex
		dm.normal_enabled = true
		dm.normal_texture = ProceduralTextures.radial_ridge_normal(128, "dial_norm")
		dm.emission_enabled = true
		dm.emission_texture = dm.albedo_texture
		dm.emission_energy_multiplier = 0.75
		dm.roughness = 0.2
		dial.material_override = dm
		pod.add_child(dial)
		var bezel_mi := MeshInstance3D.new()
		bezel_mi.name = "GaugeBezel_%d" % idx
		bezel_mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/vehicles/cockpit_gauge_bezel.glb",
			"", Vector3.ONE, false, false, true)
		bezel_mi.position = Vector3(ox, 0, 0)
		bezel_mi.material_override = bezel
		bezel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pod.add_child(bezel_mi)
		var np := Node3D.new()
		np.position = Vector3(ox, 0, 0.013)
		pod.add_child(np)
		var needle_mi := MeshInstance3D.new()
		needle_mi.name = "Needle_%d" % idx
		needle_mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/vehicles/cockpit_gauge_needle.glb",
			"", Vector3.ONE, false, false, true)
		needle_mi.material_override = needle_m
		needle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		np.add_child(needle_mi)
		if idx == 0:
			_speed_needle = np
		else:
			_rpm_needle = np


func _build_skin_specialty_equipment(spec: Dictionary, dark_m: Material,
		metal_m: Material, accent_m: Material) -> void:
	var dz: float = float(spec["dash_z"])
	var dy: float = float(spec["dash_y"])
	if skin == &"police":
		# Polizei Berlin MDT Bordcomputer & Blaulicht-Konsole
		VehicleInteriorParts.add_box_part(self, "PoliceMDTArm", Vector3(0.03, 0.18, 0.03), Vector3(0.10, dy + 0.12, dz + 0.14), metal_m)
		VehicleInteriorParts.add_box_part(self, "PoliceMDTFrame", Vector3(0.24, 0.17, 0.02),
			Vector3(0.12, dy + 0.24, dz + 0.18), dark_m, Vector3(-0.18, -0.35, 0))
		var scr_m := VehicleInteriorParts.create_material(Color(0.14, 0.44, 0.88), 0.2, 0.1, true, 1.4)
		VehicleInteriorParts.add_box_part(self, "PoliceMDTScreen", Vector3(0.21, 0.14, 0.006),
			Vector3(0.12, dy + 0.24, dz + 0.192), scr_m, Vector3(-0.18, -0.35, 0))
		VehicleInteriorParts.add_box_part(self, "SirenControlBar", Vector3(0.18, 0.05, 0.06), Vector3(0.0, dy + 0.06, dz + 0.16), accent_m)
	elif skin == &"taxi":
		# Berliner Digital-Taxameter am Armaturenbrett
		VehicleInteriorParts.add_box_part(self, "TaxameterBox", Vector3(0.16, 0.08, 0.05), Vector3(0.02, dy + 0.15, dz + 0.10), dark_m)
		var tax_m := VehicleInteriorParts.create_material(Color(0.24, 0.92, 0.36), 0.2, 0.1, true, 1.5)
		VehicleInteriorParts.add_box_part(self, "TaxameterLED", Vector3(0.12, 0.045, 0.008), Vector3(0.02, dy + 0.15, dz + 0.128), tax_m)
	elif skin in [&"ambulance", &"firetruck"]:
		var em_m := VehicleInteriorParts.create_material(Color(0.95, 0.25, 0.18), 0.2, 0.1, true, 1.4)
		VehicleInteriorParts.add_box_part(self, "EmergencyConsole", Vector3(0.22, 0.12, 0.05), Vector3(0.04, dy + 0.12, dz + 0.15), dark_m)
		VehicleInteriorParts.add_box_part(self, "EmergencyLED", Vector3(0.18, 0.06, 0.008), Vector3(0.04, dy + 0.12, dz + 0.178), em_m)
	else:
		# Infotainment / Radio-Display in Mittelkonsole
		VehicleInteriorParts.add_box_part(self, "RadioDisplay", Vector3(0.18, 0.10, 0.02), Vector3(0.0, dy + 0.06, dz + 0.145), dark_m)
		VehicleInteriorParts.add_box_part(self, "RadioGlow", Vector3(0.15, 0.07, 0.006), Vector3(0.0, dy + 0.06, dz + 0.156), accent_m)


func _build_destructible_windows(spec: Dictionary) -> void:
	_glass_panes.clear()
	var w: float = float(spec["width"])
	var dash_z: float = float(spec["dash_z"])
	var dash_y: float = float(spec["dash_y"])
	var wind_z: float = float(spec["wind_z"])
	var rear_z: float = float(spec["rear_z"])
	var cab_top: float = float(spec["cab_top"])
	var wind_h: float = maxf(cab_top - (dash_y + 0.10), 0.34)
	var wind_mid_z: float = (wind_z + dash_z) * 0.5 + 0.03
	var tilt: float = atan2(wind_mid_z - dash_z, wind_h) * 0.65

	# 1. Frontscheibe (auch beim offenen `race`-Wagen als kleine Windschutzscheibe)
	var front := DestructibleGlassPane.new()
	front.name = "FrontWindshield"
	front.position = Vector3(0.0, dash_y + 0.12 + wind_h * 0.5, wind_mid_z)
	front.rotation = Vector3(-tilt, 0.0, 0.0)
	front.pane_visibility_range_end = 95.0
	front.setup_pane(Vector2(w * 0.86, wind_h * 1.04), true, VehicleInteriorCatalog.CAR_WINDOW_TINT, 34.0, vehicle)
	add_child(front)
	_glass_panes.append(front)

	if not bool(spec.get("has_roof", true)):
		return

	# 2. Heckscheibe
	var rear := DestructibleGlassPane.new()
	rear.name = "RearWindow"
	rear.position = Vector3(0.0, dash_y + 0.14 + wind_h * 0.46, rear_z)
	rear.rotation = Vector3(0.28, PI, 0.0)
	rear.pane_visibility_range_end = 95.0
	rear.setup_pane(Vector2(w * 0.82, wind_h * 0.90), true, VehicleInteriorCatalog.CAR_WINDOW_TINT, 34.0, vehicle)
	add_child(rear)
	_glass_panes.append(rear)

	# 3. Seitenscheiben links & rechts
	var side_len: float = maxf(rear_z - wind_mid_z - 0.16, 0.72)
	var side_center_z: float = (wind_mid_z + rear_z) * 0.5
	for side_idx: int in range(2):
		var sx: float = -1.0 if side_idx == 0 else 1.0
		var pane := DestructibleGlassPane.new()
		pane.name = "LeftWindow" if side_idx == 0 else "RightWindow"
		pane.position = Vector3(sx * (w * 0.46), dash_y + 0.12 + wind_h * 0.46, side_center_z)
		pane.rotation = Vector3(0.0, -sx * PI * 0.5, 0.0)
		pane.pane_visibility_range_end = 95.0
		pane.setup_pane(Vector2(side_len, wind_h * 0.88), true, VehicleInteriorCatalog.CAR_WINDOW_TINT, 30.0, vehicle)
		add_child(pane)
		_glass_panes.append(pane)
