extends Node
## GorePoolManager — strikt gedeckelte Action-Film-Blut-/Gib-Pools.
##
## Designentscheidungen (Low-End / Compatibility-Fallback):
##  * Blutspritzer & Blutlachen = flach auf Boden/Wand ausgerichtete QuadMeshes
##    mit prozeduralem Shader (shaders/blood_splat.gdshader) statt Decal-Node.
##    Laeuft in ALLEN Renderern (Mobile, Compatibility, Forward+).
##  * Decals leben in einem Ring-Buffer (MAX_DECALS = 50): aeltester Spritzer wird
##    recycelt, nie mehr Nodes als das Limit.
##  * Gibs (abgetrennte Koerperteile / Organe / Knochen) = Ring-Buffer (MAX_GIBS = 25)
##    mit Blutspur waehrend des Flugs und Freeze-Automatik.
##  * Blut-Partikel = CPUParticles3D (keine GPUParticles3D!), mit geschwindigkeits-
##    ausgerichteten Bluttropfen fuer actionfilmreife Fontaenen.

signal gore_budget_exhausted

const MAX_DECALS: int = 50
const MAX_BULLET_DECALS: int = 48
const MAX_GIBS: int = 25
const MAX_BLOOD_PARTICLES: int = 8
const DECAL_FADE_START: float = 18.0
const DECAL_LIFETIME: float = 34.0
const GIB_SLEEP_AFTER: float = 22.0
const POOL_GROW_TIME: float = 2.1
const BULLET_DECAL_TEX_PATH: String = "res://assets/textures/decal_bullet_hole.png"
const BLOOD_DECAL_TEX_PATH: String = "res://assets/textures/decal_blood_splat.png"

## Öffentlich lesbar fuer Tests (test_dismemberment_and_pooling.gd).
var active_decals: int = 0
var active_gibs: int = 0
var total_decals_requested: int = 0
var total_gibs_requested: int = 0

var _decals: Array[Node3D] = []
var _decal_ages: PackedFloat32Array = PackedFloat32Array()
var _decal_is_pool: Array[bool] = []
var _decal_shaders: Array[ShaderMaterial] = []
var _decal_cursor: int = 0

var _bullet_decals: Array[Node3D] = []
var _bullet_decal_ages: PackedFloat32Array = PackedFloat32Array()
var _bullet_cursor: int = 0

var _gibs: Array[RigidBody3D] = []
var _gib_ages: PackedFloat32Array = PackedFloat32Array()
var _gib_trail_cd: PackedFloat32Array = PackedFloat32Array()
var _gib_cursor: int = 0

var _particles: Array[CPUParticles3D] = []
var _particle_cursor: int = 0
var _particle_cooldown: float = 0.0

var _decal_mesh: QuadMesh
var _decal_shader: Shader
var _bullet_decal_tex: Texture2D
var _blood_decal_tex: Texture2D
var _particle_mat: StandardMaterial3D
var _container: Node3D
var _root_ready: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_decal_shader = load("res://shaders/blood_splat.gdshader") as Shader
	if ResourceLoader.exists(BULLET_DECAL_TEX_PATH):
		_bullet_decal_tex = load(BULLET_DECAL_TEX_PATH) as Texture2D
	if ResourceLoader.exists(BLOOD_DECAL_TEX_PATH):
		_blood_decal_tex = load(BLOOD_DECAL_TEX_PATH) as Texture2D
	_decal_mesh = QuadMesh.new()
	_decal_mesh.size = Vector2.ONE
	# FACE_Y: Quad liegt flach in XZ mit Normale +Y -> passt direkt zu Basis(right, normal, fwd)
	_decal_mesh.orientation = PlaneMesh.FACE_Y
	set_process(true)


## Wird von der Welt aufgerufen, sobald die 3D-Szene existiert.
func bind_world(root: Node3D) -> void:
	if _container != null and is_instance_valid(_container):
		_container.queue_free()
	_container = Node3D.new()
	_container.name = "GoreContainer"
	root.add_child(_container)
	_root_ready = true


func _ensure_world() -> bool:
	if _root_ready and _container != null and is_instance_valid(_container):
		return true
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	if tree.current_scene is Node3D:
		bind_world(tree.current_scene as Node3D)
		return true
	return false


func _process(delta: float) -> void:
	_particle_cooldown = maxf(_particle_cooldown - delta, 0.0)
	_tick_decals(delta)
	_tick_gibs(delta)


func _tick_decals(delta: float) -> void:
	for i in _decals.size():
		if _decals[i] == null or not is_instance_valid(_decals[i]):
			continue
		_decal_ages[i] += delta
		var age: float = _decal_ages[i]
		var mat: ShaderMaterial = _decal_shaders[i]
		if mat != null:
			if i < _decal_is_pool.size() and _decal_is_pool[i]:
				var prog: float = clampf(0.22 + (age / POOL_GROW_TIME) * 0.78, 0.22, 1.0)
				mat.set_shader_parameter(&"pool_progress", prog)
			if age > DECAL_FADE_START:
				var dry: float = clampf((age - DECAL_FADE_START) / (DECAL_LIFETIME - DECAL_FADE_START), 0.0, 1.0)
				mat.set_shader_parameter(&"dryness", dry)
		if age >= DECAL_LIFETIME:
			_decals[i].visible = false
	for j in _bullet_decals.size():
		if _bullet_decals[j] == null or not is_instance_valid(_bullet_decals[j]):
			continue
		_bullet_decal_ages[j] += delta
		if _bullet_decal_ages[j] >= DECAL_LIFETIME:
			_bullet_decals[j].visible = false


func _tick_gibs(delta: float) -> void:
	for i in _gibs.size():
		if _gibs[i] == null:
			continue
		_gib_ages[i] += delta
		var gib: RigidBody3D = _gibs[i]
		if not is_instance_valid(gib) or gib.is_queued_for_deletion():
			_gibs[i] = null
			continue
		# Fliegende Gibs tropfen Blut auf die Strasse darunter
		if not gib.freeze and _gib_ages[i] < 1.15 and i < _gib_trail_cd.size():
			_gib_trail_cd[i] -= delta
			if _gib_trail_cd[i] <= 0.0:
				_gib_trail_cd[i] = 0.22
				if gib.linear_velocity.length_squared() > 2.0 and gib.is_inside_tree():
					_drop_floor_blood(gib.global_position, randf_range(0.32, 0.58))
		if _gib_ages[i] > 1.35 and not gib.freeze:
			gib.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			gib.freeze = true
		if _gib_ages[i] > GIB_SLEEP_AFTER:
			gib.visible = false


func _drop_floor_blood(from_pos: Vector3, size: float) -> void:
	if _container == null or not _container.is_inside_tree():
		return
	var space := _container.get_world_3d().direct_space_state
	if space == null:
		return
	var q := PhysicsRayQueryParameters3D.create(from_pos + Vector3.UP * 0.25, from_pos + Vector3.DOWN * 3.5)
	q.collision_mask = (1 << 0) | (1 << 1)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		spawn_decal(hit["position"] as Vector3, hit["normal"] as Vector3, size)


# ---------------------------------------------------------------- Blut-Decals
## Setzt einen Blutspritzer an eine Weltposition (mit Normale + Skalierung).
func spawn_decal(world_pos: Vector3, normal: Vector3, size: float = 1.0,
		tint: Color = Color(0.46, 0.02, 0.02), pool_mode: bool = false) -> Node3D:
	total_decals_requested += 1
	if not _ensure_world():
		return null
	if _decal_shader == null:
		gore_budget_exhausted.emit()
		return null

	var mat := ShaderMaterial.new()
	mat.shader = _decal_shader
	mat.set_shader_parameter(&"tint", tint)
	mat.set_shader_parameter(&"dryness", 0.0)
	mat.set_shader_parameter(&"seed", randf() * 100.0)
	mat.set_shader_parameter(&"splat_scale", (0.95 + randf() * 0.55) if not pool_mode else 1.25)
	mat.set_shader_parameter(&"is_pool", 1.0 if pool_mode else 0.0)
	mat.set_shader_parameter(&"pool_progress", 0.22 if pool_mode else 1.0)
	mat.set_shader_parameter(&"billboard_mode", 0.0)

	var node: MeshInstance3D
	if _decals.size() < MAX_DECALS:
		node = MeshInstance3D.new()
		node.mesh = _decal_mesh
		node.layers = 1 << 2
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_decal_shaders.append(mat)
		_decal_ages.append(0.0)
		_decal_is_pool.append(pool_mode)
		_decals.append(node)
		_container.add_child(node)
		active_decals = _decals.size()
	else:
		var idx: int = _decal_cursor
		if not is_instance_valid(_decals[idx]) or _decals[idx] is DecalCompatibility:
			if is_instance_valid(_decals[idx]):
				_decals[idx].queue_free()
			node = MeshInstance3D.new()
			node.mesh = _decal_mesh
			node.layers = 1 << 2
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_container.add_child(node)
			_decals[idx] = node
		else:
			node = _decals[idx] as MeshInstance3D
		_decal_shaders[idx] = mat
		_decal_ages[idx] = 0.0
		_decal_is_pool[idx] = pool_mode
		_decal_cursor = (_decal_cursor + 1) % MAX_DECALS
		node.visible = true

	node.material_override = mat
	var up: Vector3 = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	node.global_position = world_pos + up * (0.015 if not pool_mode else 0.018)
	var base_scale: float = size * (0.7 + randf() * 0.45)
	if pool_mode:
		node.scale = Vector3(base_scale, 1.0, base_scale * randf_range(0.85, 1.15))
	else:
		node.scale = Vector3(base_scale * randf_range(0.85, 1.35), 1.0, base_scale)
	var right: Vector3 = up.cross(Vector3.FORWARD)
	if right.length_squared() < 0.001:
		right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd: Vector3 = right.cross(up).normalized()
	node.global_transform.basis = Basis(right, up, fwd).rotated(up, randf() * TAU)
	return node


## Expandierende Blutlache direkt auf dem Boden unter einer Wunde/Leiche.
func spawn_blood_pool(world_pos: Vector3, size: float = 1.65) -> Node3D:
	if not _ensure_world():
		return null
	var floor_pos: Vector3 = world_pos
	var floor_norm: Vector3 = Vector3.UP
	if _container.is_inside_tree():
		var space := _container.get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(
				world_pos + Vector3.UP * 0.6,
				world_pos + Vector3.DOWN * 3.5)
			q.collision_mask = (1 << 0) | (1 << 1)
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				floor_pos = hit["position"] as Vector3
				floor_norm = hit["normal"] as Vector3
			else:
				var wb: Node = get_tree().root.get_node_or_null(NodePath("WorldBuilder"))
				if wb != null and wb.has_method("ground_height"):
					floor_pos.y = float(wb.call("ground_height", world_pos.x, world_pos.z))
	return spawn_decal(floor_pos, floor_norm, size, Color(0.36, 0.012, 0.012), true)


## Projiziert ein Einschussloch per `DecalCompatibility` (MeshInstance3D,
## kompatibel mit Mobile/Compatibility ohne native Decal-Nodes).
func spawn_bullet_decal(world_pos: Vector3, normal: Vector3, size: float = 0.22) -> Node3D:
	if not _ensure_world():
		total_decals_requested += 1
		return null
	if _bullet_decal_tex == null:
		return spawn_decal(world_pos, normal, size * 0.6, Color(0.24, 0.22, 0.20, 0.85))
	total_decals_requested += 1
	var node: DecalCompatibility
	if _bullet_decals.size() < MAX_BULLET_DECALS:
		node = DecalCompatibility.new()
		node.layers = 1 << 2
		node.texture = _bullet_decal_tex
		node.enable_fade = false
		_bullet_decals.append(node)
		_bullet_decal_ages.append(0.0)
		_container.add_child(node)
	else:
		var idx: int = _bullet_cursor
		if not is_instance_valid(_bullet_decals[idx]):
			node = DecalCompatibility.new()
			node.layers = 1 << 2
			node.texture = _bullet_decal_tex
			node.enable_fade = false
			_container.add_child(node)
			_bullet_decals[idx] = node
		else:
			node = _bullet_decals[idx] as DecalCompatibility
		_bullet_decal_ages[idx] = 0.0
		_bullet_cursor = (_bullet_cursor + 1) % MAX_BULLET_DECALS
		node.visible = true
	active_decals = mini(_decals.size() + _bullet_decals.size(), MAX_DECALS)
	var sz: float = clampf(size, 0.12, 0.45)
	node.size = Vector3(sz, 0.24, sz)
	node.modulate = Color(1.0, 1.0, 1.0, 0.94)
	var up: Vector3 = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	node.global_position = world_pos + up * 0.01
	var right: Vector3 = up.cross(Vector3.FORWARD)
	if right.length_squared() < 0.001:
		right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd: Vector3 = right.cross(up).normalized()
	node.global_transform.basis = Basis(right, up, fwd).rotated(up, randf() * TAU)
	return node


## Action-Film-Austrittswunde: spritzt Blutflecken an dahinterliegende Waende UND Boden.
func spawn_hit_splatter(hit_pos: Vector3, direction: Vector3, power: float = 1.0) -> void:
	if not _ensure_world():
		return
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.FORWARD
	var placed_wall: bool = false
	if _container.is_inside_tree():
		var space := _container.get_world_3d().direct_space_state
		if space != null:
			# Wand / Boden in Schussrichtung hinter dem Opfer treffen
			var q_wall := PhysicsRayQueryParameters3D.create(
				hit_pos + dir * 0.15,
				hit_pos + dir * 4.2)
			q_wall.collision_mask = (1 << 0) | (1 << 1)
			var w_hit: Dictionary = space.intersect_ray(q_wall)
			if not w_hit.is_empty():
				var wn: Vector3 = w_hit["normal"] as Vector3
				var wp: Vector3 = w_hit["position"] as Vector3
				var wsz: float = randf_range(0.95, 1.75) * clampf(power, 0.7, 1.6)
				if _blood_decal_tex != null and absf(wn.y) < 0.75:
					_spawn_projected_blood(wp, wn, wsz)
				else:
					spawn_decal(wp, wn, wsz)
				placed_wall = true
			# Bodenspritzer unterhalb der Austrittswunde
			var q_floor := PhysicsRayQueryParameters3D.create(
				hit_pos + dir * 0.45 + Vector3.UP * 0.25,
				hit_pos + dir * 0.65 + Vector3.DOWN * 3.5)
			q_floor.collision_mask = (1 << 0) | (1 << 1)
			var f_hit: Dictionary = space.intersect_ray(q_floor)
			if not f_hit.is_empty():
				spawn_decal(
					f_hit["position"] as Vector3,
					f_hit["normal"] as Vector3,
					randf_range(0.85, 1.45) * clampf(power, 0.7, 1.5))
				return
	if not placed_wall:
		spawn_decal(hit_pos + dir * -0.3, Vector3.UP, randf_range(0.75, 1.25))


# ---------------------------------------------------------------- Blut-Partikel
func spawn_blood_burst(world_pos: Vector3, direction: Vector3, amount: float = 1.0) -> void:
	if _particle_cooldown > 0.0:
		return
	if not _ensure_world():
		return
	_particle_cooldown = 0.016
	var p: CPUParticles3D
	if _particles.size() < MAX_BLOOD_PARTICLES:
		p = _make_blood_particles()
		_particles.append(p)
		_container.add_child(p)
	else:
		p = _particles[_particle_cursor]
		_particle_cursor = (_particle_cursor + 1) % MAX_BLOOD_PARTICLES
	if p == null or not is_instance_valid(p):
		return
	p.global_position = world_pos
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	var power: float = clampf(amount, 0.6, 2.4)
	p.direction = dir
	p.initial_velocity_min = 3.0 * power
	p.initial_velocity_max = 8.8 * power
	p.emitting = true
	p.restart()


func _make_blood_particles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 34
	p.lifetime = 0.95
	p.one_shot = true
	p.explosiveness = 0.92
	p.spread = 26.0
	p.gravity = Vector3(0, -11.5, 0)
	p.scale_amount_min = 0.045
	p.scale_amount_max = 0.13
	# Geschwindigkeitsausgerichtete Bluttropfen -> echte Spruehstrahlen!
	p.particle_flag_align_y = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.055, 0.24)
	if _particle_mat == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.48, 0.018, 0.018, 0.92)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.disable_receive_shadows = true
		_particle_mat = mat
	mesh.material = _particle_mat
	p.mesh = mesh
	return p


# ------------------------------------------------------------------- Gibs
func register_gib(gib: RigidBody3D) -> bool:
	total_gibs_requested += 1
	if not _ensure_world():
		return false
	if gib.get_parent() == null:
		_container.add_child(gib)
	if _gibs.size() < MAX_GIBS:
		_gibs.append(gib)
		_gib_ages.append(0.0)
		_gib_trail_cd.append(0.12)
		active_gibs = _gibs.size()
		return true
	var idx: int = _gib_cursor
	var old: RigidBody3D = _gibs[idx]
	_gib_cursor = (_gib_cursor + 1) % MAX_GIBS
	if old != null and is_instance_valid(old):
		old.queue_free()
	_gibs[idx] = gib
	_gib_ages[idx] = 0.0
	_gib_trail_cd[idx] = 0.12
	return true


func get_active_gib_nodes() -> Array[RigidBody3D]:
	return _gibs.duplicate()


func _spawn_projected_blood(world_pos: Vector3, normal: Vector3, size: float) -> Node3D:
	total_decals_requested += 1
	var dc := DecalCompatibility.new()
	dc.layers = 1 << 2
	dc.texture = _blood_decal_tex
	dc.enable_fade = false
	dc.modulate = Color(0.85, 0.85, 0.85, 0.92)
	var sz: float = clampf(size, 0.45, 2.1)
	dc.size = Vector3(sz, 0.35, sz)
	if _decals.size() < MAX_DECALS:
		_decals.append(dc)
		_decal_shaders.append(null)
		_decal_ages.append(0.0)
		_decal_is_pool.append(false)
		_container.add_child(dc)
		active_decals = _decals.size()
	else:
		var idx: int = _decal_cursor
		if _decals[idx] != null and is_instance_valid(_decals[idx]):
			_decals[idx].queue_free()
		_decals[idx] = dc
		_decal_shaders[idx] = null
		_decal_ages[idx] = 0.0
		_decal_is_pool[idx] = false
		_decal_cursor = (_decal_cursor + 1) % MAX_DECALS
		_container.add_child(dc)
	var up: Vector3 = normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	dc.global_position = world_pos + up * 0.015
	var right: Vector3 = up.cross(Vector3.FORWARD)
	if right.length_squared() < 0.001:
		right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd: Vector3 = right.cross(up).normalized()
	dc.global_transform.basis = Basis(right, up, fwd).rotated(up, randf() * TAU)
	return dc


func clear_all() -> void:
	for d in _decals:
		if d != null and is_instance_valid(d):
			d.queue_free()
	for bd in _bullet_decals:
		if bd != null and is_instance_valid(bd):
			bd.queue_free()
	for g in _gibs:
		if g != null and is_instance_valid(g):
			g.queue_free()
	for p in _particles:
		if p != null and is_instance_valid(p):
			p.queue_free()
	_particles.clear()
	_particle_cursor = 0
	_particle_cooldown = 0.0
	_decals.clear()
	_bullet_decals.clear()
	_bullet_decal_ages.clear()
	_decal_shaders.clear()
	_decal_ages.clear()
	_decal_is_pool.clear()
	_gibs.clear()
	_gib_ages.clear()
	_gib_trail_cd.clear()
	active_decals = 0
	active_gibs = 0
	_decal_cursor = 0
	_bullet_cursor = 0
	_gib_cursor = 0
	total_decals_requested = 0
	total_gibs_requested = 0
