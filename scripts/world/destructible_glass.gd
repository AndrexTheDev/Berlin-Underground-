class_name DestructibleGlassPane
extends Node3D
## Physikalisch zerstoerbare Glasscheibe fuer Fahrzeuge (Front-/Heck-/Seitenscheiben),
## OePNV-Haltestellen, Schaufenster & Gebaeude.
##
## Baut auf dem MIT-Addon `BreakableGlassCustom` (Stand43/godot_breakable_glass_custom)
## auf und ergaenzt:
##   * Zweistufige Zerstoerung: Riss-Textur (`CRACKED`) -> Splittern (`SHATTERED`)
##   * Global gedeckeltes Shard-Budget (`MAX_ACTIVE_SHARDS = 48`) fuer 60-Hz-iGPUs
##   * Fahrzeug-Modus (`is_vehicle_glass = true`, Layer 6 ohne Eigenkollision)
##   * Welt-Modus (`is_vehicle_glass = false`, Layer 1+6, nach Bruch begehbar/durchschiessbar)
##   * Reparatur (`repair()`), damit Werkstatt/Auto-Reparatur Scheiben wiederherstellt.

signal cracked(hit_pos: Vector3)
signal shattered(hit_pos: Vector3)

enum State { INTACT, CRACKED, SHATTERED }

const BREAKABLE_GLASS_SCRIPT := preload("res://addons/BreakableGlassCustom/breakable_glass_custom.gd")
const MAX_ACTIVE_SHARDS := 48

static var _active_shards: Array[RigidBody3D] = []

@export var pane_size: Vector2 = Vector2(1.4, 0.9)
@export var pane_depth: float = 0.03
@export var max_hp: float = 36.0
@export var is_vehicle_glass: bool = false
@export var tint_color: Color = Color(0.58, 0.78, 0.88, 0.24)
@export var shard_despawn_sec: float = 5.5
@export var ring_count: int = 3
@export var pane_visibility_range_end: float = 0.0

var state: State = State.INTACT
var current_hp: float = 36.0
var owner_vehicle: Node = null

var _pane_mesh: MeshInstance3D = null
var _hit_area: Area3D = null
var _world_body: StaticBody3D = null
var _mat_intact: StandardMaterial3D = null
var _mat_cracked: StandardMaterial3D = null


func _ready() -> void:
	current_hp = max_hp
	_build_pane()


func setup_pane(size_xy: Vector2, vehicle_mode: bool,
		color: Color = Color(0.58, 0.78, 0.88, 0.24),
		hp: float = 36.0, vehicle_ref: Node = null) -> void:
	pane_size = size_xy
	is_vehicle_glass = vehicle_mode
	tint_color = color
	max_hp = hp
	current_hp = hp
	owner_vehicle = vehicle_ref
	if is_inside_tree():
		_rebuild_pane()


func _rebuild_pane() -> void:
	for ch: Node in get_children():
		remove_child(ch)
		ch.queue_free()
	_pane_mesh = null
	_hit_area = null
	_world_body = null
	_build_pane()


func _build_pane() -> void:
	if _pane_mesh != null:
		return
	_mat_intact = StandardMaterial3D.new()
	_mat_intact.albedo_color = tint_color
	_mat_intact.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_intact.roughness = 0.08
	_mat_intact.metallic = 0.35
	_mat_intact.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_intact.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	_mat_cracked = StandardMaterial3D.new()
	_mat_cracked.albedo_color = Color(0.88, 0.94, 0.98, maxf(tint_color.a + 0.34, 0.56))
	_mat_cracked.albedo_texture = ProceduralTextures.glass_crack_tex(128)
	_mat_cracked.normal_enabled = true
	_mat_cracked.normal_texture = ProceduralTextures.radial_ridge_normal(128, "crack_norm")
	_mat_cracked.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cracked.roughness = 0.18
	_mat_cracked.metallic = 0.25
	_mat_cracked.cull_mode = BaseMaterial3D.CULL_DISABLED

	_pane_mesh = MeshInstance3D.new()
	_pane_mesh.name = "PaneMesh"
	var quad := QuadMesh.new()
	quad.size = pane_size
	_pane_mesh.mesh = quad
	_pane_mesh.material_override = _mat_intact
	_pane_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if pane_visibility_range_end > 0.0:
		_pane_mesh.visibility_range_end = pane_visibility_range_end
	add_child(_pane_mesh)

	var box := BoxShape3D.new()
	box.size = Vector3(pane_size.x, pane_size.y, maxf(pane_depth, 0.05))

	# Treffer-Area auf Layer 6 (CombatHitboxes) fuer Kugeln & Nahkampf
	_hit_area = Area3D.new()
	_hit_area.name = "GlassHitbox"
	_hit_area.collision_layer = 1 << 5
	_hit_area.collision_mask = 0
	_hit_area.monitorable = true
	_hit_area.monitoring = false
	_hit_area.set_meta(&"destructible_glass", self)
	var acs := CollisionShape3D.new()
	acs.shape = box
	_hit_area.add_child(acs)
	add_child(_hit_area)

	# Welt-Scheiben blockieren auch Durchgehen bis zum Bruch
	if not is_vehicle_glass:
		_world_body = StaticBody3D.new()
		_world_body.name = "GlassStaticBody"
		_world_body.collision_layer = 1 | (1 << 5)
		_world_body.collision_mask = 0
		_world_body.set_meta(&"destructible_glass", self)
		var wcs := CollisionShape3D.new()
		wcs.shape = box
		_world_body.add_child(wcs)
		add_child(_world_body)


func apply_hit(info: Dictionary) -> void:
	if state == State.SHATTERED:
		return
	var dmg: float = float(info.get("damage", 25.0))
	var hit_pos: Vector3 = info.get("position", global_position) as Vector3
	var hit_dir: Vector3 = info.get("direction", -global_transform.basis.z) as Vector3
	damage_glass(dmg, hit_pos, hit_dir)


func damage_glass(amount: float, hit_pos: Vector3 = Vector3.ZERO,
		hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if state == State.SHATTERED or amount <= 0.0:
		return false
	var pt: Vector3 = global_position if hit_pos == Vector3.ZERO else hit_pos
	current_hp = maxf(0.0, current_hp - amount)
	if current_hp > 0.0:
		if state == State.INTACT:
			state = State.CRACKED
			if _pane_mesh != null:
				_pane_mesh.material_override = _mat_cracked
			if is_inside_tree():
				AudioDirector.play_at(&"glass_crack", pt, 0.65, randf_range(0.94, 1.08))
			cracked.emit(pt)
		return false
	shatter(pt, hit_dir)
	return true


func shatter(hit_pos: Vector3 = Vector3.ZERO, hit_dir: Vector3 = Vector3.ZERO) -> void:
	if state == State.SHATTERED:
		return
	state = State.SHATTERED
	current_hp = 0.0
	var pt: Vector3 = global_position if hit_pos == Vector3.ZERO else hit_pos
	if _pane_mesh != null:
		_pane_mesh.visible = false
	if _hit_area != null:
		_hit_area.set_deferred(&"collision_layer", 0)
		_hit_area.set_deferred(&"monitorable", false)
	if _world_body != null:
		_world_body.set_deferred(&"collision_layer", 0)
	if is_inside_tree():
		AudioDirector.play_at(&"glass_shatter", pt, 0.85, randf_range(0.90, 1.12))
		_spawn_voronoi_shards(pt, hit_dir)
	shattered.emit(pt)


func repair() -> void:
	state = State.INTACT
	current_hp = max_hp
	if _pane_mesh != null:
		_pane_mesh.visible = true
		_pane_mesh.material_override = _mat_intact
	if _hit_area != null:
		_hit_area.set_deferred(&"collision_layer", 1 << 5)
		_hit_area.set_deferred(&"monitorable", true)
	if _world_body != null:
		_world_body.set_deferred(&"collision_layer", 1 | (1 << 5))


func is_broken() -> bool:
	return state == State.SHATTERED


func is_cracked() -> bool:
	return state == State.CRACKED


func _spawn_voronoi_shards(hit_pos: Vector3, hit_dir: Vector3) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var target_parent: Node = tree.current_scene
	if target_parent == null:
		target_parent = get_parent()
	if target_parent == null:
		return
	_prune_shard_pool()

	var hw: float = pane_size.x * 0.5
	var hh: float = pane_size.y * 0.5
	var poly := PackedVector2Array([
		Vector2(-hw, -hh), Vector2(hw, -hh),
		Vector2(hw, hh), Vector2(-hw, hh),
	])
	var local_3d: Vector3 = to_local(hit_pos)
	var impact := Vector2(clampf(local_3d.x, -hw, hw), clampf(local_3d.y, -hh, hh))

	# Nutzt den Ring-/Radial-Voronoi-Schnittalgorithmus von BreakableGlassCustom (MIT)
	var helper: CSGPolygon3D = BREAKABLE_GLASS_SCRIPT.new() as CSGPolygon3D
	helper.polygon = poly
	helper.depth = pane_depth
	helper.ring_count = clampi(ring_count, 2, 4)
	helper.min_angle_deg = 28.0
	helper.max_angle_deg = 62.0
	var shard_polys: Array[PackedVector2Array] = _compute_shard_polys(poly, impact, helper.ring_count)
	var base_vel: Vector3 = Vector3.ZERO
	if owner_vehicle is RigidBody3D:
		base_vel = (owner_vehicle as RigidBody3D).linear_velocity
	var push_dir: Vector3 = hit_dir.normalized() if hit_dir.length_squared() > 0.01 else global_transform.basis.z
	var shard_mat := _mat_intact.duplicate() as StandardMaterial3D
	shard_mat.albedo_color.a = maxf(shard_mat.albedo_color.a, 0.42)

	var spawned: int = 0
	for sp: PackedVector2Array in shard_polys:
		if spawned >= 12:
			break
		if _active_shards.size() >= MAX_ACTIVE_SHARDS:
			var oldest: RigidBody3D = _active_shards.pop_front()
			if oldest != null and is_instance_valid(oldest):
				oldest.queue_free()
		var mesh: ArrayMesh = helper._poly_to_mesh(sp, maxf(pane_depth, 0.02))
		if mesh == null:
			continue
		var rb := RigidBody3D.new()
		rb.mass = 0.25
		rb.collision_layer = 1 << 7
		rb.collision_mask = 1
		rb.global_transform = global_transform
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = shard_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rb.add_child(mi)
		var faces: PackedVector3Array = mesh.get_faces()
		if faces.size() >= 4:
			var cs := CollisionShape3D.new()
			var hull := ConvexPolygonShape3D.new()
			hull.points = faces
			cs.shape = hull
			rb.add_child(cs)
		target_parent.add_child(rb)
		rb.linear_velocity = base_vel
		var c2 := Vector2.ZERO
		for p: Vector2 in sp:
			c2 += p
		c2 /= float(sp.size())
		var radial: Vector3 = global_transform.basis * Vector3(c2.x - impact.x, c2.y - impact.y, 0.0)
		rb.apply_central_impulse(radial * 2.2 + push_dir * randf_range(1.6, 3.8) + Vector3(0, 0.9, 0))
		rb.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		_active_shards.append(rb)
		spawned += 1
		var despawn_t := Timer.new()
		despawn_t.wait_time = shard_despawn_sec
		despawn_t.one_shot = true
		despawn_t.autostart = true
		despawn_t.timeout.connect(rb.queue_free)
		rb.add_child(despawn_t)
	helper.free()


func _compute_shard_polys(poly: PackedVector2Array, impact: Vector2, rings: int) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var max_dist: float = maxf(pane_size.x, pane_size.y) * 1.35
	var ring_dists: Array[float] = []
	for r: int in range(rings):
		var t: float = pow(float(r + 1) / float(rings + 1), 0.85)
		ring_dists.append(t * max_dist)
	var angles: Array[float] = []
	var cur: float = rng.randf_range(0.0, TAU)
	var tot: float = 0.0
	while tot < TAU:
		angles.append(wrapf(cur, 0.0, TAU))
		var step: float = deg_to_rad(rng.randf_range(34.0, 64.0))
		if tot + step > TAU:
			break
		cur += step
		tot += step
	angles.sort()
	for i: int in range(angles.size()):
		var a0: float = angles[i]
		var a1: float = angles[(i + 1) % angles.size()]
		if a1 < a0:
			a1 += TAU
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var prev_r: float = 0.0
		for rd_idx: int in range(ring_dists.size() + 1):
			var next_r: float = max_dist * 1.4 if rd_idx == ring_dists.size() else ring_dists[rd_idx]
			var quad := PackedVector2Array([
				impact + d0 * prev_r,
				impact + d0 * next_r,
				impact + d1 * next_r,
				impact + d1 * prev_r,
			])
			for clipped: PackedVector2Array in Geometry2D.intersect_polygons(quad, poly):
				if clipped.size() >= 3:
					out.append(clipped)
			prev_r = next_r
	return out


static func _prune_shard_pool() -> void:
	var kept: Array[RigidBody3D] = []
	for rb: RigidBody3D in _active_shards:
		if rb != null and is_instance_valid(rb):
			kept.append(rb)
	_active_shards = kept
