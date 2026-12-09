class_name VehicleDamageSystem
extends Node
## Physikalische Reifen- & Fahrzeugzerstoerung fuer alle Fahrzeuge.
##
## Features:
##   * 4 einzeln zerstoerbare Reifen-Hitboxen (FL, FR, RL, RR; bei Motorrad 2)
##     auf Layer 6 (`CombatHitboxes`), reagieren auf Schuesse, Messer/Schlag
##     und Stacheldraht/Baerenfallen.
##   * Bei Reifenplatzer: `tire_blowout`-Knall + Zischlaut, CC0-Reifentruemmer
##     (`debris-tire.glb`), geschrumpfte/eiernde Felge, -0.14 m Federbein-Absacken,
##     Funkenflug (`CPUParticles3D`) + `rim_scrape`-Kratzen ab 16 km/h, starker
##     Lenkzug zur platten Seite & Grip-Verlust / Driften.
##   * Schaltet kinematische KI-Autos beim Reifenschuss sofort auf echte Physik!

signal tire_damaged(wheel_idx: int, remaining_hp: float)
signal tire_blown_out(wheel_idx: int)
signal all_repaired()

const TIRE_MAX_HP: float = 32.0
const BLOWN_REST_DROP: float = 0.14
const DEBRIS_TIRE_PATH := "res://assets/vehicles/models/debris-tire.glb"
const RIM_WHEEL_PATH := "res://assets/vehicles/models/wheel-dark.glb"

static var _debris_scene: PackedScene = null
static var _debris_checked: bool = false
static var _rim_scene: PackedScene = null
static var _rim_checked: bool = false

var vehicle: RigidBody3D = null
var tire_health: Array[float] = [TIRE_MAX_HP, TIRE_MAX_HP, TIRE_MAX_HP, TIRE_MAX_HP]
var tire_blown: Array[bool] = [false, false, false, false]
var _tire_hitboxes: Array[Area3D] = []
var _wheel_visuals: Array[Array] = [[], [], [], []]
var _rim_overlays: Array[Node3D] = [null, null, null, null]
var _spark_emitters: Array[CPUParticles3D] = [null, null, null, null]
var _rim_scrape_cooldown: float = 0.0
var _wobble_phase: float = 0.0


func setup(owner_vehicle: RigidBody3D, rad_knoten: Array[Node3D],
		fallback_wheels: Array[MeshInstance3D], wheel_points: Array[Vector3]) -> void:
	vehicle = owner_vehicle
	tire_health = [TIRE_MAX_HP, TIRE_MAX_HP, TIRE_MAX_HP, TIRE_MAX_HP]
	tire_blown = [false, false, false, false]
	_wheel_visuals = [[], [], [], []]
	_map_wheel_visuals(rad_knoten, fallback_wheels)
	_build_tire_hitboxes(wheel_points)


func _map_wheel_visuals(rad_knoten: Array[Node3D],
		fallback_wheels: Array[MeshInstance3D]) -> void:
	var skin_name: StringName = vehicle.get("skin") if vehicle != null else &"civilian"
	for rk: Node3D in rad_knoten:
		if rk == null or not is_instance_valid(rk):
			continue
		var n: String = String(rk.name).to_lower()
		var idx: int = _wheel_index_from_name(n, skin_name)
		if idx >= 0 and idx < 4:
			if not rk.has_meta(&"orig_scale"):
				rk.set_meta(&"orig_scale", rk.scale)
			if not rk.has_meta(&"orig_pos"):
				rk.set_meta(&"orig_pos", rk.position)
			_wheel_visuals[idx].append(rk)
	for i: int in mini(fallback_wheels.size(), 4):
		var fw: MeshInstance3D = fallback_wheels[i]
		if fw != null and is_instance_valid(fw):
			if not fw.has_meta(&"orig_scale"):
				fw.set_meta(&"orig_scale", fw.scale)
			if not fw.has_meta(&"orig_pos"):
				fw.set_meta(&"orig_pos", fw.position)
			_wheel_visuals[i].append(fw)


func _wheel_index_from_name(n: String, skin_name: StringName) -> int:
	if skin_name == &"motorcycle":
		return 0 if n.contains("front") else 2
	var is_front: bool = n.contains("front")
	var is_back: bool = n.contains("back") or n.contains("rear")
	var is_left: bool = n.contains("left")
	var is_right: bool = n.contains("right")
	if is_front and is_left:
		return 0
	if is_front and is_right:
		return 1
	if is_back and is_left:
		return 2
	if is_back and is_right:
		return 3
	return -1


func _build_tire_hitboxes(wheel_points: Array[Vector3]) -> void:
	for hb: Area3D in _tire_hitboxes:
		if is_instance_valid(hb):
			hb.queue_free()
	_tire_hitboxes.clear()
	if vehicle == null:
		return
	var rest_len: float = float(vehicle.get("rest_length"))
	for i: int in range(mini(wheel_points.size(), 4)):
		var pos: Vector3 = wheel_points[i] + Vector3(0.0, -rest_len * 0.55, 0.0)
		var arr: Array = _wheel_visuals[i]
		if not arr.is_empty():
			var first_n: Node3D = arr[0] as Node3D
			if first_n != null and first_n.is_inside_tree() and vehicle.is_inside_tree():
				var cand: Vector3 = vehicle.to_local(first_n.global_position)
				if (absf(cand.x) > 0.3 or absf(cand.z) > 0.5) and cand.y <= 0.15:
					pos = cand
		var area := Area3D.new()
		area.name = "TireHitbox_%d" % i
		area.position = pos
		area.collision_layer = 1 << 5  # Layer 6 CombatHitboxes
		area.collision_mask = 0
		area.monitorable = true
		area.monitoring = false
		area.set_meta(&"vehicle_tire_idx", i)
		area.set_meta(&"vehicle_damage_sys", self)
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.42
		cs.shape = sph
		area.add_child(cs)
		vehicle.add_child(area)
		_tire_hitboxes.append(area)


func handle_hitbox_hit(wheel_idx: int, info: Dictionary) -> void:
	var dmg: float = float(info.get("damage", 24.0))
	var pos: Vector3 = info.get("position", vehicle.global_position if vehicle != null else Vector3.ZERO) as Vector3
	var hit_dir: Vector3 = info.get("direction", Vector3.UP) as Vector3
	damage_tire(wheel_idx, dmg, pos, hit_dir)


func damage_tire(wheel_idx: int, amount: float, hit_pos: Vector3 = Vector3.ZERO,
		hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if wheel_idx < 0 or wheel_idx >= 4 or amount <= 0.0:
		return false
	if tire_blown[wheel_idx]:
		return false
	# Kinematisches KI-Auto bei Beschuss sofort auf echte Jolt-Physik schalten!
	if vehicle != null and vehicle.get("kinematic_mode") == true and vehicle.has_method("set_kinematic_traffic"):
		vehicle.call("set_kinematic_traffic", false)
		if vehicle.has_method("react_to_player_swear"):
			vehicle.call("react_to_player_swear", "aggro_curse", null)
	tire_health[wheel_idx] = maxf(0.0, tire_health[wheel_idx] - amount)
	tire_damaged.emit(wheel_idx, tire_health[wheel_idx])
	if tire_health[wheel_idx] <= 0.0:
		blow_tire(wheel_idx, hit_pos, hit_dir)
		return true
	if vehicle != null and vehicle.is_inside_tree():
		var pt: Vector3 = vehicle.global_position if hit_pos == Vector3.ZERO else hit_pos
		AudioDirector.play_at(&"impact_metal", pt, 0.45, randf_range(0.95, 1.15))
	return false


func blow_tire(wheel_idx: int, hit_pos: Vector3 = Vector3.ZERO,
		hit_dir: Vector3 = Vector3.ZERO) -> void:
	if wheel_idx < 0 or wheel_idx >= 4 or tire_blown[wheel_idx]:
		return
	tire_blown[wheel_idx] = true
	tire_health[wheel_idx] = 0.0
	var world_pt: Vector3 = hit_pos
	if world_pt == Vector3.ZERO and wheel_idx < _tire_hitboxes.size() and is_instance_valid(_tire_hitboxes[wheel_idx]):
		world_pt = _tire_hitboxes[wheel_idx].global_position
	elif world_pt == Vector3.ZERO and vehicle != null:
		world_pt = vehicle.global_position

	# 1. Akustik & Drehimpuls beim Platzen
	if vehicle != null and vehicle.is_inside_tree():
		AudioDirector.play_at(&"tire_blowout", world_pt, 0.92, randf_range(0.92, 1.08))
		if not vehicle.get("kinematic_mode"):
			var side: float = -1.0 if (wheel_idx % 2 == 0) else 1.0
			var spd: float = vehicle.linear_velocity.length()
			vehicle.apply_torque_impulse(vehicle.global_transform.basis.y * side * clampf(spd * 42.0, 120.0, 950.0))
			vehicle.apply_impulse(Vector3(0.0, -vehicle.mass * 0.45, 0.0), world_pt - vehicle.global_position)
		_spawn_tire_debris(world_pt, hit_dir)
		_spawn_tire_burst_smoke(world_pt)

	# 2. Visuelles Rad auf blanke/platte Felge wechseln + Funken-Emitter anhaengen
	_apply_blown_wheel_visual(wheel_idx)
	_ensure_spark_emitter(wheel_idx)
	tire_blown_out.emit(wheel_idx)


func _apply_blown_wheel_visual(wheel_idx: int) -> void:
	for node_v: Variant in _wheel_visuals[wheel_idx]:
		var n := node_v as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var orig_s: Vector3 = n.get_meta(&"orig_scale", Vector3.ONE) as Vector3
		var orig_p: Vector3 = n.get_meta(&"orig_pos", n.position) as Vector3
		# Reifen gummilos flach/klein auf Felgenkern druecken
		n.scale = Vector3(orig_s.x, orig_s.y * 0.64, orig_s.z * 0.64)
		n.position = orig_p + Vector3(0.0, -0.07, 0.0)
	if vehicle == null or _rim_overlays[wheel_idx] != null:
		return
	var rim_scene: PackedScene = _load_rim_scene()
	if rim_scene != null and not _wheel_visuals[wheel_idx].is_empty():
		var host: Node3D = _wheel_visuals[wheel_idx][0] as Node3D
		if host != null and is_instance_valid(host):
			var rim := rim_scene.instantiate() as Node3D
			if rim != null:
				rim.name = "BlownRim_%d" % wheel_idx
				rim.scale = Vector3.ONE * 0.72
				host.add_child(rim)
				_rim_overlays[wheel_idx] = rim


func _ensure_spark_emitter(wheel_idx: int) -> void:
	if vehicle == null or _spark_emitters[wheel_idx] != null:
		return
	if wheel_idx >= _tire_hitboxes.size() or not is_instance_valid(_tire_hitboxes[wheel_idx]):
		return
	var sparks := CPUParticles3D.new()
	sparks.name = "RimSparks_%d" % wheel_idx
	sparks.position = _tire_hitboxes[wheel_idx].position + Vector3(0.0, -0.18, 0.0)
	sparks.amount = 16
	sparks.lifetime = 0.24
	sparks.explosiveness = 0.35
	sparks.spread = 38.0
	sparks.direction = Vector3(0.0, 0.4, 1.0)
	sparks.gravity = Vector3(0.0, -14.0, 0.0)
	sparks.initial_velocity_min = 3.0
	sparks.initial_velocity_max = 7.5
	sparks.particle_flag_align_y = true
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var qm := QuadMesh.new()
	qm.size = Vector2(0.025, 0.14)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.76, 0.22)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.62, 0.14)
	smat.emission_energy_multiplier = 3.0
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.material = smat
	sparks.mesh = qm
	sparks.emitting = false
	vehicle.add_child(sparks)
	_spark_emitters[wheel_idx] = sparks


func tick(delta: float, wheels_grounded: Array[bool], speed_kmh: float,
		rad_knoten: Array[Node3D]) -> void:
	_rim_scrape_cooldown = maxf(_rim_scrape_cooldown - delta, 0.0)
	_wobble_phase += delta * clampf(speed_kmh * 0.45, 4.0, 32.0)
	var any_scraping: bool = false
	for i: int in range(4):
		if not tire_blown[i]:
			continue
		var grounded: bool = i < wheels_grounded.size() and wheels_grounded[i]
		var fast_enough: bool = speed_kmh >= 14.0 and grounded
		if fast_enough:
			any_scraping = true
		var sp: CPUParticles3D = _spark_emitters[i]
		if sp != null and is_instance_valid(sp):
			sp.emitting = fast_enough
		# Eiern der Felge bei Fahrt
		for node_v: Variant in _wheel_visuals[i]:
			var n := node_v as Node3D
			if n != null and is_instance_valid(n) and rad_knoten.has(n):
				n.rotation.z = sin(_wobble_phase + float(i) * 1.4) * 0.16
	if any_scraping and _rim_scrape_cooldown <= 0.0 and vehicle != null and vehicle.is_inside_tree():
		_rim_scrape_cooldown = 0.28
		AudioDirector.play_at(&"rim_scrape", vehicle.global_position,
			clampf(speed_kmh / 80.0, 0.25, 0.70), randf_range(0.92, 1.12))


func blown_count() -> int:
	var c: int = 0
	for b: bool in tire_blown:
		if b:
			c += 1
	return c


func is_wheel_blown(wheel_idx: int) -> bool:
	if wheel_idx >= 0 and wheel_idx < tire_blown.size():
		return tire_blown[wheel_idx]
	return false


func get_tire_hitboxes() -> Array[Area3D]:
	return _tire_hitboxes


func wheel_rest_offset(wheel_idx: int) -> float:
	if wheel_idx >= 0 and wheel_idx < 4 and tire_blown[wheel_idx]:
		return -BLOWN_REST_DROP
	return 0.0


func lateral_grip_multiplier(wheel_idx: int) -> float:
	if wheel_idx >= 0 and wheel_idx < 4 and tire_blown[wheel_idx]:
		return 0.26
	return 1.0


func drive_force_multiplier() -> float:
	return clampf(1.0 - float(blown_count()) * 0.16, 0.34, 1.0)


func top_speed_multiplier() -> float:
	return clampf(1.0 - float(blown_count()) * 0.15, 0.38, 1.0)


func steer_pull_offset() -> float:
	# Positiv = nach links ziehen, Negativ = nach rechts ziehen
	var pull: float = 0.0
	if tire_blown[0]:
		pull += 0.34
	if tire_blown[1]:
		pull -= 0.34
	if tire_blown[2]:
		pull += 0.14
	if tire_blown[3]:
		pull -= 0.14
	return pull


func check_crash_tire_damage(impact_speed: float) -> void:
	if impact_speed >= 20.0:
		var idx: int = randi() % 2
		damage_tire(idx, impact_speed * 0.85)


func repair_all() -> void:
	tire_health = [TIRE_MAX_HP, TIRE_MAX_HP, TIRE_MAX_HP, TIRE_MAX_HP]
	tire_blown = [false, false, false, false]
	for i: int in range(4):
		for node_v: Variant in _wheel_visuals[i]:
			var n := node_v as Node3D
			if n == null or not is_instance_valid(n):
				continue
			n.scale = n.get_meta(&"orig_scale", Vector3.ONE) as Vector3
			n.position = n.get_meta(&"orig_pos", n.position) as Vector3
			n.rotation.z = 0.0
		if _rim_overlays[i] != null and is_instance_valid(_rim_overlays[i]):
			_rim_overlays[i].queue_free()
		_rim_overlays[i] = null
		if _spark_emitters[i] != null and is_instance_valid(_spark_emitters[i]):
			_spark_emitters[i].emitting = false
	all_repaired.emit()


func _spawn_tire_debris(world_pt: Vector3, hit_dir: Vector3) -> void:
	var tree: SceneTree = vehicle.get_tree() if vehicle != null else null
	if tree == null or tree.current_scene == null:
		return
	var rb := RigidBody3D.new()
	rb.name = "BlownTireDebris"
	rb.mass = 8.0
	rb.collision_layer = 1 << 1
	rb.collision_mask = 1
	rb.global_position = world_pt + Vector3(0.0, 0.12, 0.0)
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.22
	cs.shape = sph
	rb.add_child(cs)
	var scene: PackedScene = _load_debris_scene()
	if scene != null:
		var vis := scene.instantiate() as Node3D
		if vis != null:
			vis.scale = Vector3.ONE * 1.1
			rb.add_child(vis)
	else:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.35, 0.14, 0.28)
		mi.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.09, 0.09, 0.10)
		mi.material_override = mat
		rb.add_child(mi)
	tree.current_scene.add_child(rb)
	var push: Vector3 = hit_dir.normalized() if hit_dir.length_squared() > 0.01 else Vector3(randf_range(-1, 1), 0.5, randf_range(-1, 1)).normalized()
	rb.apply_central_impulse(push * 22.0 + Vector3(0.0, 26.0, 0.0))
	rb.angular_velocity = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
	var despawn_t := Timer.new()
	despawn_t.wait_time = 7.0
	despawn_t.one_shot = true
	despawn_t.autostart = true
	despawn_t.timeout.connect(rb.queue_free)
	rb.add_child(despawn_t)


func _spawn_tire_burst_smoke(world_pt: Vector3) -> void:
	var tree: SceneTree = vehicle.get_tree() if vehicle != null else null
	if tree == null or tree.current_scene == null:
		return
	var puff := CPUParticles3D.new()
	puff.amount = 10
	puff.lifetime = 0.55
	puff.one_shot = true
	puff.explosiveness = 0.95
	puff.spread = 80.0
	puff.initial_velocity_min = 1.4
	puff.initial_velocity_max = 3.8
	puff.gravity = Vector3(0.0, 1.5, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.45, 0.45)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.18, 0.18, 0.20, 0.72)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = sm
	puff.mesh = qm
	puff.global_position = world_pt
	tree.current_scene.add_child(puff)
	puff.emitting = true
	var despawn_t := Timer.new()
	despawn_t.wait_time = 1.2
	despawn_t.one_shot = true
	despawn_t.autostart = true
	despawn_t.timeout.connect(puff.queue_free)
	puff.add_child(despawn_t)


static func _load_debris_scene() -> PackedScene:
	if not _debris_checked:
		_debris_checked = true
		if ResourceLoader.exists(DEBRIS_TIRE_PATH):
			_debris_scene = load(DEBRIS_TIRE_PATH) as PackedScene
	return _debris_scene


static func _load_rim_scene() -> PackedScene:
	if not _rim_checked:
		_rim_checked = true
		if ResourceLoader.exists(RIM_WHEEL_PATH):
			_rim_scene = load(RIM_WHEEL_PATH) as PackedScene
	return _rim_scene


func spawn_carjacked_driver(skin_id: StringName, attacker: Node3D = null) -> Node3D:
	if vehicle == null or not vehicle.is_inside_tree():
		return null
	var tree: SceneTree = vehicle.get_tree()
	var host: Node = tree.current_scene if tree != null and tree.current_scene != null else vehicle.get_parent()
	if host == null:
		return null
	var npc := HumanoidActor.new()
	npc.name = "CarjackedDriver_%d" % (abs(vehicle.get_instance_id()) % 10000)
	npc.is_police = (skin_id == &"police")
	npc.is_hostile = (skin_id == &"police")
	npc.has_gun = (skin_id == &"police")
	host.add_child(npc)
	var left_dir: Vector3 = -vehicle.global_transform.basis.x
	left_dir.y = 0.0
	if left_dir.length_squared() < 0.01:
		left_dir = Vector3.LEFT
	left_dir = left_dir.normalized()
	var drop_pos: Vector3 = vehicle.global_position + left_dir * 2.1
	drop_pos.y = WorldBuilder.ground_height(drop_pos.x, drop_pos.z) + 0.1
	npc.global_position = drop_pos
	npc.play_action("stumble", 0.9, false)
	npc.speak_simlish("scared" if not npc.is_hostile else "police", 2.2)
	var flee_dir: Vector3 = left_dir
	if attacker != null and is_instance_valid(attacker):
		var away: Vector3 = drop_pos - attacker.global_position
		away.y = 0.0
		if away.length_squared() > 0.01:
			flee_dir = away.normalized()
	npc.set_nav_direction(flee_dir if not npc.is_hostile else -flee_dir, 1.45)
	return npc
