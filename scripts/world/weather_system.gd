class_name WeatherSystem
extends Node3D
## Berliner Wetter (Roadmap 3.3) — Regen, Schnee, Sturm, Nebelbänke.
##
## Warum eigener Code statt `seloc0des/godot-weather-lite`: dessen README sagt
## selbst, dass gewichtete Übergänge, Forecast, Save-Unterstützung und die
## Gameplay-Hooks ("Schnee bremst den Spieler") nur in der Bezahlversion
## stecken. Für 0 Sterne und einen Teaser lohnt keine Abhängigkeit.
##
## Performance (Ziel: 8 GB RAM, Onboard-GPU):
##   * EIN `GPUParticles3D` mit `emitting = false` im Trockenen — kostet nichts.
##   * Partikel folgen der Kamera: kein 1,5-km-Emitter, nur eine 40-m-Box.
##   * Kein Post-Processing, keine zusätzlichen Materialien, keine Draw Calls
##     im trockenen Zustand.
##   * Wechsel über `weather_changed`, damit HUD/Audio reagieren können.
##
## Das Wetter ist DETERMINISTISCH: derselbe Seed ergibt dieselbe Folge. Damit
## sind Tests reproduzierbar und ein Spielstand könnte später nur den Seed
## speichern.

signal weather_changed(kind: String)

enum Kind { CLEAR, RAIN, STORM, SNOW, FOG }

const KIND_NAMES: Array[String] = ["clear", "rain", "storm", "snow", "fog"]
## Wie lange ein Wetterzustand im Durchschnitt hält (Sekunden, ±50 %).
const MIN_HOLD: float = 90.0
const MAX_HOLD: float = 240.0
## Partikelbox um die Kamera (m): 40 x 24 x 40 reicht für Sichtweite 40.
const AREA_XZ: float = 40.0
const AREA_Y: float = 24.0

## Wetterautomatik an/aus. Aus = immer `start_kind`.
@export var automatic: bool = true
@export var start_kind: String = "clear"
@export var seed_value: int = 2026
## Kamera, an die die Partikelbox gebunden wird (sonst Hauptkamera).
@export var follow_target: NodePath

var kind: String = "clear"
var _rng := RandomNumberGenerator.new()
var _hold_left: float = 0.0
var _rain: GPUParticles3D = null
var _snow: GPUParticles3D = null
var _target: Node3D = null


func _ready() -> void:
	_rng.seed = seed_value
	set_process(automatic)
	_build_emitters()
	apply_kind(start_kind, false)


func _process(delta: float) -> void:
	if not automatic:
		return
	_hold_left -= delta
	if _hold_left <= 0.0:
		_roll_next()


## Setzt das Wetter. `announce = false` beim Initialaufbau.
func apply_kind(next: String, announce: bool = true) -> void:
	if not KIND_NAMES.has(next):
		push_warning("WeatherSystem: unbekanntes Wetter '%s'" % next)
		next = "clear"
	kind = next
	if _rain != null:
		_rain.emitting = next == "rain" or next == "storm"
		# Sturm: schneller und schräger; Regen: senkrecht.
		_rain.amount_ratio = 1.0 if next == "storm" else 0.6
		_rain.visible = _rain.emitting
	if _snow != null:
		_snow.emitting = next == "snow"
		_snow.visible = _snow.emitting
	_apply_fog(next)
	if announce:
		weather_changed.emit(kind)


## Nasse Straße, Sichtweite, Himmelston. Wirkt auf das vorhandene Environment —
## es wird kein zweites angelegt.
func _apply_fog(next: String) -> void:
	var env: Environment = _environment()
	if env == null:
		return
	match next:
		"fog":
			env.fog_density = 0.020
			env.fog_light_color = Color(0.72, 0.74, 0.76)
		"storm":
			env.fog_density = 0.009
			env.fog_light_color = Color(0.55, 0.57, 0.62)
		"rain":
			env.fog_density = 0.006
			env.fog_light_color = Color(0.64, 0.66, 0.68)
		"snow":
			env.fog_density = 0.012
			env.fog_light_color = Color(0.82, 0.84, 0.88)
		_:
			# Trocken: die Werte aus `WorldEnvironmentSetup.create_environment()`.
			env.fog_density = 0.0028
			env.fog_light_color = Color(0.62, 0.64, 0.66)


func _environment() -> Environment:
	var tree := get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group(&"sky3d"):
		if node is WorldEnvironment:
			return (node as WorldEnvironment).environment
	var main: Node = tree.current_scene
	if main != null:
		var we := main.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null:
			return we.environment
	return null


## Wetterwechsel nach Ablauf der Haltezeit. Gewichtung: meist klar, Regen
## häufiger als Schnee (Berlin).
func _roll_next() -> void:
	_hold_left = _rng.randf_range(MIN_HOLD, MAX_HOLD)
	var roll: float = _rng.randf()
	var next: String = "clear"
	if roll < 0.34:
		next = "rain"
	elif roll < 0.46:
		next = "storm"
	elif roll < 0.58:
		next = "snow"
	elif roll < 0.70:
		next = "fog"
	# Kein Wechsel auf dasselbe Wetter: das sähe wie ein Aussetzer aus.
	if next != kind:
		apply_kind(next)


func _build_emitters() -> void:
	_rain = _make_emitter("Rain", _rain_mesh(), _rain_material(), 600)
	_snow = _make_emitter("Snow", _snow_mesh(), _snow_material(), 400)


## Ein Partikel-Emitter, der der Kamera folgt. `local_coords = false` sorgt
## dafür, dass die Partikel in der Welt bleiben, während die Box mitwandert.
func _make_emitter(label: String, mesh: Mesh, material: Material,
		amount: int) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.name = label
	node.amount = amount
	node.lifetime = 1.6
	node.local_coords = false
	node.emitting = false
	node.visible = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	# Godot 4: `GPUParticles3D` hat KEIN `mesh`-Property (gemessen:
	# "Invalid assignment of property 'mesh'"). Geometrie kommt ueber
	# `draw_pass_1`, in Godot 3 hiess das noch anders.
	node.draw_pass_1 = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = material.albedo_color if material is StandardMaterial3D \
		else Color.WHITE
	node.material_override = mat

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(AREA_XZ * 0.5, 1.0, AREA_XZ * 0.5)
	process.direction = Vector3(0.0, -1.0, 0.0)
	process.spread = 4.0
	process.gravity = Vector3(0.0, -18.0, 0.0)
	process.initial_velocity_min = 12.0 if label == "Rain" else 1.6
	process.initial_velocity_max = 16.0 if label == "Rain" else 2.4
	node.process_material = process

	node.position = Vector3(0.0, AREA_Y * 0.5, 0.0)
	add_child(node)
	return node


func _rain_mesh() -> Mesh:
	var mesh := BoxMesh.new()
	# Ein Tropfen ist ein 4 cm langes, 1 cm breites Rechteck — ohne Textur.
	mesh.size = Vector3(0.012, 0.35, 0.012)
	return mesh


func _rain_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.78, 0.86, 0.45)
	return mat


func _snow_mesh() -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.045, 0.045, 0.045)
	return mesh


func _snow_material() -> Material:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.94, 0.95, 0.98, 0.85)
	return mat


## Emitter-Box folgt der Kamera. Ohne das regnet es nur über dem Ursprung.
func _process_follow() -> void:
	if _target == null:
		_target = _find_target()
	if _target == null:
		return
	var p: Vector3 = _target.global_position
	global_position = Vector3(p.x, p.y - AREA_Y * 0.35, p.z)


func _find_target() -> Node3D:
	if not follow_target.is_empty():
		return get_node_or_null(follow_target) as Node3D
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera


func _physics_process(_delta: float) -> void:
	_process_follow()
