class_name PoliceHelicopter
extends Node3D
## Berliner Bundespolizei-Hubschrauber fuer Fahndungen ab 4 Sternen.
## Kreist mit Suchscheinwerfer & Rotor-Animation ueber dem Spieler, meldet
## Sichtkontakt an `PoliceDirector`, gibt Warnschuesse ab und stuerzt bei
## Abschuss rauchend/explodierend ab.

signal crashed_at(pos: Vector3)

class HeliHitbox:
	extends StaticBody3D
	var owner_heli: PoliceHelicopter = null

	func apply_hit(info: Dictionary) -> void:
		if owner_heli != null and is_instance_valid(owner_heli):
			owner_heli.apply_hit(info)


var health: float = 260.0
var max_health: float = 260.0
var crashing: bool = false
var destroyed: bool = false

var _orbit_angle: float = 0.0
var _fire_cd: float = 2.4
var _announce_cd: float = 4.0
var _beacon_t: float = 0.0
var _crash_t: float = 0.0
var _crash_vel: Vector3 = Vector3.ZERO
var _main_rotor: Node3D = null
var _tail_rotor: Node3D = null
var _searchlight: SpotLight3D = null
var _beacon_light: OmniLight3D = null
var _smoke: CPUParticles3D = null
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"police_helicopters")
	_rng.seed = hash(name) ^ 0x4E11
	_orbit_angle = _rng.randf_range(0.0, TAU)
	_build_visual()


func _build_visual() -> void:
	const HELI_GLB: String = "res://assets/vehicles/models/police_helicopter.glb"
	var use_glb: bool = false
	if ResourceLoader.exists(HELI_GLB):
		var ps: PackedScene = load(HELI_GLB) as PackedScene
		if ps != null:
			var inst: Node3D = ps.instantiate() as Node3D
			if inst != null:
				inst.name = "HelicopterModel"
				add_child(inst)
				for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_main_rotor = inst.find_child("MainRotor", true, false) as Node3D
				_tail_rotor = inst.find_child("TailRotor", true, false) as Node3D
				use_glb = true

	if not use_glb:
		_build_fallback_hull()

	# Rotes Blinklicht & Suchscheinwerfer
	_beacon_light = OmniLight3D.new()
	_beacon_light.position = Vector3(0.0, 2.85, 5.38) if use_glb else Vector3(0.0, 1.85, 5.5)
	_beacon_light.light_color = Color(1.0, 0.16, 0.12)
	_beacon_light.omni_range = 10.0
	_beacon_light.light_energy = 2.8
	_beacon_light.shadow_enabled = false
	add_child(_beacon_light)

	_searchlight = SpotLight3D.new()
	_searchlight.name = "Searchlight"
	_searchlight.position = Vector3(0.0, 0.55, -1.70) if use_glb else Vector3(0.0, -0.2, -1.9)
	_searchlight.spot_range = 56.0
	_searchlight.spot_angle = 26.0
	_searchlight.light_color = Color(0.95, 0.97, 1.0)
	_searchlight.light_energy = 5.5
	_searchlight.shadow_enabled = false
	add_child(_searchlight)

	# Rauch bei kritischem Schaden
	_smoke = CPUParticles3D.new()
	_smoke.position = Vector3(0.0, 1.9, 1.4) if use_glb else Vector3(0.0, 0.9, 1.4)
	_smoke.amount = 16
	_smoke.lifetime = 1.2
	_smoke.emitting = false
	_smoke.gravity = Vector3(0.0, 2.6, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.8, 0.8)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.14, 0.14, 0.16, 0.72)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = sm
	_smoke.mesh = qm
	add_child(_smoke)

	# Hitbox auf Layer 6 (beschiessbar durch alle Waffen)
	var hb := HeliHitbox.new()
	hb.name = "HeliHitbox"
	hb.owner_heli = self
	hb.collision_layer = 1 << 5
	hb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2.4, 2.2, 5.4)
	cs.shape = bx
	cs.position = Vector3(0.0, 1.35 if use_glb else 0.65, 0.0)
	hb.add_child(cs)
	add_child(hb)


func _build_fallback_hull() -> void:
	var blue_mat := StandardMaterial3D.new()
	blue_mat.albedo_color = Color(0.09, 0.20, 0.46)
	blue_mat.roughness = 0.38
	blue_mat.metallic = 0.35

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.92, 0.94, 0.96)
	white_mat.roughness = 0.32

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.14, 0.15, 0.18)
	dark_mat.metallic = 0.65
	dark_mat.roughness = 0.40

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.28, 0.50, 0.68, 0.55)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.1

	# Rumpf + Cockpit
	_add_box("Fuselage", Vector3(1.85, 1.45, 4.2), Vector3(0.0, 0.55, 0.0), blue_mat)
	_add_box("Stripe", Vector3(1.90, 0.28, 3.4), Vector3(0.0, 0.42, 0.1), white_mat)
	_add_box("Canopy", Vector3(1.62, 0.95, 1.45), Vector3(0.0, 0.62, -1.85), glass_mat)
	# Heckausleger & Seitenflosse
	_add_box("TailBoom", Vector3(0.42, 0.42, 3.8), Vector3(0.0, 0.85, 3.8), blue_mat)
	_add_box("TailFin", Vector3(0.14, 1.05, 0.75), Vector3(0.0, 1.32, 5.5), white_mat)
	# Landekufen
	for sx: float in [-0.88, 0.88]:
		_add_box("Skid_%d" % int(signf(sx)), Vector3(0.12, 0.12, 3.4), Vector3(sx, -0.45, -0.2), dark_mat)
		for sz: float in [-0.95, 0.75]:
			_add_box("Strut_%d_%d" % [int(signf(sx)), int(signf(sz))],
				Vector3(0.10, 0.55, 0.10), Vector3(sx * 0.92, -0.22, sz), dark_mat)

	# Hauptrotor
	_main_rotor = Node3D.new()
	_main_rotor.name = "MainRotor"
	_main_rotor.position = Vector3(0.0, 1.55, 0.0)
	add_child(_main_rotor)
	_add_box_to(_main_rotor, "BladeA", Vector3(7.6, 0.05, 0.24), Vector3.ZERO, dark_mat)
	_add_box_to(_main_rotor, "BladeB", Vector3(0.24, 0.05, 7.6), Vector3.ZERO, dark_mat)

	# Heckrotor
	_tail_rotor = Node3D.new()
	_tail_rotor.name = "TailRotor"
	_tail_rotor.position = Vector3(0.26, 1.35, 5.55)
	add_child(_tail_rotor)
	_add_box_to(_tail_rotor, "TailBlade", Vector3(0.05, 1.35, 0.14), Vector3.ZERO, white_mat)


func _add_box(nm: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
	_add_box_to(self, nm, sz, pos, mat)


func _add_box_to(parent: Node3D, nm: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func tick(delta: float, player: Node3D, clear_sight: bool, can_shoot: bool) -> bool:
	if destroyed:
		return false
	_beacon_t += delta
	if _main_rotor != null:
		_main_rotor.rotation.y += delta * (9.0 if crashing else 24.0)
	if _tail_rotor != null:
		_tail_rotor.rotation.x += delta * (12.0 if crashing else 36.0)
	if _beacon_light != null:
		_beacon_light.light_energy = 3.2 if fmod(_beacon_t, 0.7) < 0.32 else 0.2
	if crashing:
		_tick_crash(delta)
		return false
	if player == null or not is_instance_valid(player):
		return false

	_orbit_angle = wrapf(_orbit_angle + delta * 0.42, 0.0, TAU)
	var target_xz := Vector3(
		player.global_position.x + cos(_orbit_angle) * 26.0,
		0.0,
		player.global_position.z + sin(_orbit_angle) * 26.0)
	var g_y: float = WorldBuilder.ground_height(target_xz.x, target_xz.z)
	var want_pos := Vector3(target_xz.x, maxf(player.global_position.y, g_y) + 27.0, target_xz.z)
	var to_want: Vector3 = want_pos - global_position
	var max_step: float = 34.0 * delta
	if to_want.length() > max_step:
		global_position += to_want.normalized() * max_step
	else:
		global_position = want_pos

	var look_pt := Vector3(player.global_position.x, global_position.y, player.global_position.z)
	if global_position.distance_squared_to(look_pt) > 0.25:
		var tb: Basis = Basis.looking_at((look_pt - global_position).normalized(), Vector3.UP)
		global_transform.basis = global_transform.basis.slerp(tb, clampf(delta * 3.2, 0.0, 1.0))

	if _searchlight != null and _searchlight.is_inside_tree():
		_searchlight.visible = true
		var aim_pt: Vector3 = player.global_position + Vector3(0.0, 0.8, 0.0)
		if _searchlight.global_position.distance_squared_to(aim_pt) > 1.0:
			_searchlight.look_at(aim_pt, Vector3.UP)

	_announce_cd = maxf(_announce_cd - delta, 0.0)
	_fire_cd = maxf(_fire_cd - delta, 0.0)
	if clear_sight and _announce_cd <= 0.0:
		_announce_cd = 11.0
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("emit_subtitle"):
			gs.call("emit_subtitle", "Polizei-Hubschrauber",
				"Zielperson im Suchscheinwerfer erfasst — Zugriff freigegeben!",
				"police", 2.8, global_position)
	if can_shoot and clear_sight and _fire_cd <= 0.0:
		_fire_cd = 2.7
		AudioDirector.play_at(&"gunshot_rifle", global_position, 0.72, randf_range(0.92, 1.06))
		if _rng.randf() < 0.72 and player.has_method("apply_hit"):
			var hit_dir: Vector3 = (player.global_position - global_position).normalized()
			player.call("apply_hit", {
				"damage": 12.0,
				"position": player.global_position + Vector3.UP,
				"direction": hit_dir,
				"source": &"police_heli",
				"dismember": false,
			})
	return clear_sight


func _tick_crash(delta: float) -> void:
	_crash_t += delta
	_crash_vel.y -= 16.0 * delta
	global_position += _crash_vel * delta
	rotation.y += delta * 6.5
	rotation.z = sin(_crash_t * 5.0) * 0.55
	var g_y: float = WorldBuilder.ground_height(global_position.x, global_position.z)
	if global_position.y <= g_y + 1.2 or _crash_t >= 2.5:
		destroyed = true
		var impact := Vector3(global_position.x, g_y + 0.3, global_position.z)
		AudioDirector.play_at(&"explosion", impact, 1.0, 0.85)
		GorePool.spawn_decal(impact, Vector3.UP, 3.6, Color(0.10, 0.09, 0.09))
		GameState.record_stat("helicopters_downed", 1)
		crashed_at.emit(impact)
		queue_free()


func apply_hit(info: Dictionary) -> void:
	if crashing or destroyed:
		return
	var dmg: float = float(info.get("damage", 20.0))
	health = maxf(0.0, health - dmg)
	if _smoke != null and health < max_health * 0.45:
		_smoke.emitting = true
	if health <= 0.0:
		crashing = true
		_crash_vel = Vector3(_rng.randf_range(-6.0, 6.0), -2.5, _rng.randf_range(-6.0, 6.0))
		if _smoke != null:
			_smoke.emitting = true
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("emit_subtitle"):
			gs.call("emit_subtitle", "Polizeifunk",
				"Hubschrauber getroffen — Absturz im Sektor!", "police", 3.0, global_position)


static func spawn_above(host: Node, player: Node3D, rng: RandomNumberGenerator) -> PoliceHelicopter:
	var heli := PoliceHelicopter.new()
	heli.name = "PoliceHelicopter_%d" % (rng.randi() % 9999)
	host.add_child(heli)
	var ang: float = rng.randf() * TAU
	var p: Vector3 = player.global_position + Vector3(cos(ang) * 42.0, 32.0, sin(ang) * 42.0)
	heli.global_position = p
	return heli
