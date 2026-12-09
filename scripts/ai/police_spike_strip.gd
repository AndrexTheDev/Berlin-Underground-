class_name PoliceSpikeStrip
extends Area3D
## Polizei-Nagelband fuer Fahndungen ab 3 Sternen.
## Durchsticht ueberfahrende Fahrzeugreifen ueber `VehicleController.damage_tire()`
## (inkl. Kenney-Debris, Felgenfunken & Aufwecken kinematischer Fahrzeuge).

signal triggered(vehicle: Node3D)

var durability: float = 48.0
var used_count: int = 0
var _hit_vehicles: Dictionary = {}
var _spikes_root: Node3D = null


func _ready() -> void:
	collision_layer = 1 << 5  # Layer 6 CombatHitboxes (beschiessbar)
	collision_mask = 1 << 4   # Layer 5 Fahrzeuge
	monitoring = true
	monitorable = true
	_build_visual_and_shape()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _build_visual_and_shape() -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.8, 0.55, 0.65)
	cs.shape = box
	cs.position = Vector3(0.0, 0.22, 0.0)
	add_child(cs)

	_spikes_root = Node3D.new()
	_spikes_root.name = "SpikesVisual"
	add_child(_spikes_root)

	const STRIP_GLB: String = "res://assets/props/berlin_details/spike_strip.glb"
	if ResourceLoader.exists(STRIP_GLB):
		var ps: PackedScene = load(STRIP_GLB) as PackedScene
		if ps != null:
			var inst: Node3D = ps.instantiate() as Node3D
			if inst != null:
				inst.scale = Vector3(1.10, 1.15, 1.15)
				_spikes_root.add_child(inst)
				return

	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.14, 0.15, 0.17)
	rail_mat.roughness = 0.65
	rail_mat.metallic = 0.45

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.95, 0.78, 0.08)
	cap_mat.emission_enabled = true
	cap_mat.emission = Color(0.95, 0.65, 0.05)
	cap_mat.emission_energy_multiplier = 0.75

	var spike_mat := StandardMaterial3D.new()
	spike_mat.albedo_color = Color(0.80, 0.84, 0.88)
	spike_mat.metallic = 0.90
	spike_mat.roughness = 0.22

	var rail := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(4.6, 0.06, 0.26)
	rail.mesh = rm
	rail.position = Vector3(0.0, 0.03, 0.0)
	rail.material_override = rail_mat
	_spikes_root.add_child(rail)

	for sx: float in [-2.28, 2.28]:
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.24, 0.11, 0.34)
		cap.mesh = cm
		cap.position = Vector3(sx, 0.055, 0.0)
		cap.material_override = cap_mat
		_spikes_root.add_child(cap)

	var spike_mesh := CylinderMesh.new()
	spike_mesh.top_radius = 0.005
	spike_mesh.bottom_radius = 0.022
	spike_mesh.height = 0.14
	spike_mesh.radial_segments = 6
	for idx: int in range(15):
		var sp := MeshInstance3D.new()
		sp.mesh = spike_mesh
		sp.position = Vector3(-2.05 + float(idx) * (4.1 / 14.0), 0.11, 0.0)
		sp.material_override = spike_mat
		_spikes_root.add_child(sp)


func _on_body_entered(body: Node3D) -> void:
	if used_count >= 2 or not (body is VehicleController):
		return
	var vc := body as VehicleController
	var vid: int = vc.get_instance_id()
	if _hit_vehicles.has(vid):
		return
	var spd: float = vc.linear_velocity.length() if not vc.kinematic_mode else vc._route_speed
	if spd < 1.2 and vc.driver == null:
		return
	_hit_vehicles[vid] = true
	used_count += 1
	var fwd: Vector3 = -vc.global_transform.basis.z.normalized()
	if vc.damage_system != null and vc.wheel_points.size() >= 4:
		var pop_front: bool = not vc.damage_system.is_wheel_blown(0) or not vc.damage_system.is_wheel_blown(1)
		var indices: Array[int] = [0, 1]
		if not pop_front:
			indices = [2, 3]
		for wi: int in indices:
			vc.call_deferred(&"damage_tire", wi, 68.0, global_position, fwd)
	else:
		vc.call_deferred(&"damage_tire", 0, 68.0, global_position, fwd)
		vc.call_deferred(&"damage_tire", 1, 68.0, global_position, fwd)
	AudioDirector.play_at(&"car_crash", global_position, 0.55, 1.35)
	if vc.driver != null and vc.driver.is_in_group(&"player"):
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("emit_subtitle"):
			gs.call("emit_subtitle", "Polizei", "Nagelband getroffen — Reifen zerfetzt!",
				"police", 2.4, global_position)
	triggered.emit(vc)
	if used_count >= 2:
		if _spikes_root != null:
			_spikes_root.scale.y = 0.25
		set_deferred(&"monitoring", false)


func apply_hit(info: Dictionary) -> void:
	durability -= float(info.get("damage", 20.0))
	AudioDirector.play_at(&"concrete", global_position, 0.45, 1.25)
	if durability <= 0.0:
		queue_free()


static func spawn_ahead_of(host: Node, player: Node3D, rng: RandomNumberGenerator) -> PoliceSpikeStrip:
	var angle: float = rng.randf_range(-0.45, 0.45)
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized().rotated(Vector3.UP, angle)
	var spot: Vector3 = WorldBuilder.nearest_street_point(player.global_position + fwd * 48.0)
	spot.y = WorldBuilder.ground_height(spot.x, spot.z)
	var strip := PoliceSpikeStrip.new()
	strip.name = "PoliceSpikeStrip_%d" % (rng.randi() % 9999)
	host.add_child(strip)
	strip.global_position = spot
	strip.look_at(spot + fwd, Vector3.UP)
	return strip


static func spawn_roadblock(host: Node, player: Node3D, rng: RandomNumberGenerator, barrier_glb: String) -> StaticBody3D:
	var angle: float = rng.randf_range(-0.65, 0.65)
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized().rotated(Vector3.UP, angle)
	var spot: Vector3 = WorldBuilder.nearest_street_point(player.global_position + fwd * 62.0)
	spot.y = WorldBuilder.ground_height(spot.x, spot.z)
	var rb := StaticBody3D.new()
	rb.name = "PoliceRoadblock_%d" % (rng.randi() % 9999)
	rb.collision_layer = 1
	rb.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7.2, 1.15, 0.9)
	col.shape = box
	col.position = Vector3(0.0, 0.58, 0.0)
	rb.add_child(col)
	const CONSTR_BARRIER: String = "res://assets/props/berlin_city/city_roads/construction-barrier.glb"
	const CONSTR_CONE: String = "res://assets/props/berlin_city/city_roads/construction-cone.glb"
	var placed_glb: bool = false
	if ResourceLoader.exists(CONSTR_BARRIER):
		var cps: PackedScene = load(CONSTR_BARRIER) as PackedScene
		if cps != null:
			for sx: float in [-2.2, 0.0, 2.2]:
				var ci: Node3D = cps.instantiate() as Node3D
				if ci != null:
					ci.position = Vector3(sx, 0.0, 0.0)
					ci.scale = Vector3.ONE * 8.5
					rb.add_child(ci)
					placed_glb = true
	if ResourceLoader.exists(CONSTR_CONE):
		var kps: PackedScene = load(CONSTR_CONE) as PackedScene
		if kps != null:
			for sx: float in [-3.1, -1.1, 1.1, 3.1]:
				var ki: Node3D = kps.instantiate() as Node3D
				if ki != null:
					ki.position = Vector3(sx, 0.0, -0.55)
					ki.scale = Vector3.ONE * 8.5
					rb.add_child(ki)
	if not placed_glb:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(7.0, 0.95, 0.45)
		bar.mesh = bm
		bar.position = Vector3(0.0, 0.52, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.14, 0.28, 0.76)
		mat.roughness = 0.45
		bar.material_override = mat
		rb.add_child(bar)
		var stripe := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(7.04, 0.22, 0.48)
		stripe.mesh = sm
		stripe.position = Vector3(0.0, 0.66, 0.0)
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.95, 0.96, 0.98)
		smat.emission_enabled = true
		smat.emission = Color(0.18, 0.48, 1.0)
		smat.emission_energy_multiplier = 1.4
		stripe.material_override = smat
		rb.add_child(stripe)
	if ResourceLoader.exists(barrier_glb):
		var fps: PackedScene = load(barrier_glb) as PackedScene
		if fps != null:
			for sx: float in [-2.2, 2.2]:
				var fi: Node3D = fps.instantiate() as Node3D
				if fi != null:
					fi.position = Vector3(sx, 0.0, 0.55)
					rb.add_child(fi)
	host.add_child(rb)
	rb.global_position = spot
	rb.look_at(spot + fwd, Vector3.UP)
	return rb
