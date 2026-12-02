extends Node
## GorePoolManager — strikt gedeckelte Blut-/Gib-Pools (RAM- & Draw-Call-schonend).
##
## Designentscheidungen (Low-End / Compatibility-Fallback):
##  * Blutspritzer = einzelne QuadMesh-Instanzen mit Billboard-Shader statt Decal-Node.
##    Der Decal-Node rendert in Mobile nicht und in Compatibility nur eingeschraenkt;
##    ein QuadMesh + Shader laeuft in ALLEN Renderern (siehe shaders/blood_splat.gdshader).
##  * Decals leben in einem Ring-Buffer (MAX_DECALS = 50): aeltester Spritzer wird
##    recycelt, nie mehr Nodes als das Limit.
##  * Gibs (abgetrennte Koerperteile) = eigener Ring-Buffer (MAX_GIBS = 25) mit
##    Freeze-Automatik: erst kurz full physics, dann schlafen legen und ausblenden.
##  * Blut-Partikel = CPUParticles3D (nicht GPUParticles3D!) — GPUParticles3D ist im
##    Compatibility-Renderer derzeit nicht verfuegbar, CPUParticles3D schon.

signal gore_budget_exhausted

const MAX_DECALS: int = 50
const MAX_GIBS: int = 25
const MAX_BLOOD_PARTICLES: int = 8
const DECAL_FADE_START: float = 18.0   ## Sekunden, bevor Decals zu trocknen beginnen
const DECAL_LIFETIME: float = 34.0
const GIB_SLEEP_AFTER: float = 22.0

## Öffentlich lesbar fuer Tests (test_dismemberment_and_pooling.gd).
var active_decals: int = 0
var active_gibs: int = 0
var total_decals_requested: int = 0
var total_gibs_requested: int = 0

var _decals: Array[Node3D] = []
var _decal_ages: PackedFloat32Array = PackedFloat32Array()
var _decal_shaders: Array[ShaderMaterial] = []
var _decal_cursor: int = 0

var _gibs: Array[RigidBody3D] = []
var _gib_ages: PackedFloat32Array = PackedFloat32Array()
var _gib_cursor: int = 0

var _particles: Array[CPUParticles3D] = []
var _particle_cursor: int = 0
var _particle_cooldown: float = 0.0

var _decal_mesh: QuadMesh
var _decal_shader: Shader
var _container: Node3D
var _root_ready: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_decal_shader = load("res://shaders/blood_splat.gdshader") as Shader
	_decal_mesh = QuadMesh.new()
	_decal_mesh.size = Vector2.ONE
	_decal_mesh.orientation = PlaneMesh.FACE_Z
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
	# Fallback: irgendwo in den aktuellen Szenenbaum haengen.
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	# tree.root ist ein Window (kein Node3D) -> nur akzeptieren, wenn es eine 3D-Szene ist.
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
		if _decals[i] == null:
			continue
		_decal_ages[i] += delta
		var age: float = _decal_ages[i]
		var mat: ShaderMaterial = _decal_shaders[i]
		if age > DECAL_FADE_START and mat != null:
			var dry: float = clampf((age - DECAL_FADE_START) / (DECAL_LIFETIME - DECAL_FADE_START), 0.0, 1.0)
			mat.set_shader_parameter(&"dryness", dry)
		if age >= DECAL_LIFETIME:
			_decals[i].visible = false


func _tick_gibs(delta: float) -> void:
	for i in _gibs.size():
		if _gibs[i] == null:
			continue
		_gib_ages[i] += delta
		var gib: RigidBody3D = _gibs[i]
		if not is_instance_valid(gib) or gib.is_queued_for_deletion():
			_gibs[i] = null
			continue
		if _gib_ages[i] > 1.2 and not gib.freeze:
			# Gibs nach kurzer Physikphase einfrieren -> keine Dauer-Simulation.
			gib.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			gib.freeze = true
		if _gib_ages[i] > GIB_SLEEP_AFTER:
			gib.visible = false


# ---------------------------------------------------------------- Blut-Decals
## Setzt einen Blutspritzer an eine Weltposition (mit Normale + Skalierung).
func spawn_decal(world_pos: Vector3, normal: Vector3, size: float = 1.0, tint: Color = Color(0.42, 0.03, 0.03)) -> Node3D:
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
	mat.set_shader_parameter(&"splat_scale", 0.85 + randf() * 0.5)

	var node: MeshInstance3D
	if _decals.size() < MAX_DECALS:
		node = MeshInstance3D.new()
		node.mesh = _decal_mesh
		node.layers = 1 << 2  # Render-Layer 3 "Gore"
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_decal_shaders.append(mat)
		_decal_ages.append(0.0)
		_decals.append(node)
		_container.add_child(node)
		active_decals = _decals.size()
	else:
		# Ring-Buffer: aeltesten Spritzer recyceln (kein neuer Node, keine Allokation).
		var idx: int = _decal_cursor
		# Ein Decal kann mit seiner Szene gestorben sein (Test, Szenenwechsel),
		# steht aber noch im Puffer — die Instanz-ID bleibt in `_decals`.
		# `_decals[idx] as MeshInstance3D` auf eine Leiche wirft dann
		# "Trying to cast a freed object" (gemessen ueber das Feuersystem, das
		# viele Decals in kurzer Zeit anfordert). In dem Fall neu aufbauen.
		if not is_instance_valid(_decals[idx]):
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
		_decal_cursor = (_decal_cursor + 1) % MAX_DECALS
		node.visible = true
	node.material_override = mat
	node.global_position = world_pos + normal.normalized() * 0.012
	node.scale = Vector3.ONE * size * (0.5 + randf() * 0.4)
	# Ausrichtung der Flaeche entlang der getroffenen Normale.
	var up: Vector3 = normal.normalized()
	var right: Vector3 = up.cross(Vector3.FORWARD)
	if right.length_squared() < 0.001:
		right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd: Vector3 = right.cross(up).normalized()
	node.global_transform.basis = Basis(right, up, fwd).rotated(up, randf() * TAU)
	return node


# ---------------------------------------------------------------- Blut-Partikel
func spawn_blood_burst(world_pos: Vector3, direction: Vector3, amount: float = 1.0) -> void:
	if _particle_cooldown > 0.0:
		return
	if not _ensure_world():
		return
	_particle_cooldown = 0.02  # harte Obergrenze pro Frame
	var p: CPUParticles3D
	if _particles.size() < MAX_BLOOD_PARTICLES:
		p = _make_blood_particles()
		_particles.append(p)
		_container.add_child(p)
	else:
		p = _particles[_particle_cursor]
		_particle_cursor = (_particle_cursor + 1) % MAX_BLOOD_PARTICLES
	if p == null:
		return
	p.global_position = world_pos
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	p.direction = dir
	p.initial_velocity_min = 1.4 * clampf(amount, 0.5, 2.0)
	p.initial_velocity_max = 4.2 * clampf(amount, 0.5, 2.0)
	p.emitting = true
	p.restart()


func _make_blood_particles() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 1.1
	p.one_shot = true
	p.explosiveness = 0.9
	p.spread = 32.0
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.09
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.06, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.02, 0.02)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.disable_receive_shadows = true
	mesh.material = mat
	p.mesh = mesh
	return p


# ------------------------------------------------------------------- Gibs
## Meldet ein neues Gib-Teil an. Gibt false zurueck, wenn das Budget voll ist
## UND der Ring-Buffer nicht recyceln konnte (dann muss der Aufrufer den Node
## selbst freigeben).
func register_gib(gib: RigidBody3D) -> bool:
	total_gibs_requested += 1
	if not _ensure_world():
		return false
	if gib.get_parent() == null:
		_container.add_child(gib)
	if _gibs.size() < MAX_GIBS:
		_gibs.append(gib)
		_gib_ages.append(0.0)
		active_gibs = _gibs.size()
		return true
	# Recycle den aeltesten Gib: BUDGET HART BLEIBT BEI MAX_GIBS.
	var idx: int = _gib_cursor
	var old: RigidBody3D = _gibs[idx]
	_gib_cursor = (_gib_cursor + 1) % MAX_GIBS
	if old != null and is_instance_valid(old):
		old.queue_free()
	_gibs[idx] = gib
	_gib_ages[idx] = 0.0
	return true


func get_active_gib_nodes() -> Array[RigidBody3D]:
	return _gibs.duplicate()


func clear_all() -> void:
	for d in _decals:
		if d != null and is_instance_valid(d):
			d.queue_free()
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
	_decal_shaders.clear()
	_decal_ages.clear()
	_gibs.clear()
	_gib_ages.clear()
	active_decals = 0
	active_gibs = 0
	_decal_cursor = 0
	_gib_cursor = 0
	total_decals_requested = 0
	total_gibs_requested = 0
