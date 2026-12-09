class_name WeatherSystem
extends Node3D
## Vollwertiges Berliner Wettersystem:
##   * 7 Zustaende: clear, overcast, drizzle, rain, storm, snow, fog
##   * Sanftes Ueberblenden von Nebel, Strassen-Naesse & Windvektor
##   * Echte Gewitterblitze (Lichtblitz + zeitverzoegerter Donner) & Bodenspritzer
##   * Gameplay-Kopplung: Fahrzeug-Grip, Polizei-Sichtweite, Feuer-Loeschen,
##     Strassen-Reflexionen (`ChunkGenerator.apply_wetness`), NPC-Schirme & HUD.
##   * Deterministisch ueber `seed_value`, sodass Spielstaende & Tests
##     reproduzierbar sind.

signal weather_changed(kind: String)
signal lightning_struck(strength: float)

enum Kind { CLEAR, OVERCAST, DRIZZLE, RAIN, STORM, SNOW, FOG }

const KIND_NAMES: Array[String] = [
	"clear", "overcast", "drizzle", "rain", "storm", "snow", "fog"
]
const KIND_LABELS_DE := {
	"clear": "Klar",
	"overcast": "Bewölkt",
	"drizzle": "Nieselregen",
	"rain": "Regen",
	"storm": "Gewitter",
	"snow": "Schneefall",
	"fog": "Dichter Nebel",
}
const MIN_HOLD: float = 90.0
const MAX_HOLD: float = 240.0
const AREA_XZ: float = 40.0
const AREA_Y: float = 24.0

@export var automatic: bool = true
@export var start_kind: String = "clear"
@export var seed_value: int = 2026
@export var follow_target: NodePath

var kind: String = "clear"
var wind_vector: Vector3 = Vector3(1.2, 0.0, 0.4)
var current_wetness: float = 0.0
var target_wetness: float = 0.0
var _current_fog: float = 0.0028
var _target_fog: float = 0.0028
var _current_fog_col: Color = Color(0.62, 0.64, 0.66)
var _target_fog_col: Color = Color(0.62, 0.64, 0.66)

var _rng := RandomNumberGenerator.new()
var _hold_left: float = 0.0
var _rain: GPUParticles3D = null
var _snow: GPUParticles3D = null
var _splashes: GPUParticles3D = null
var _precip_mm: MultiMeshInstance3D = null
var _precip_mat: ShaderMaterial = null
var force_multimesh_precip: bool = false
var _target: Node3D = null
var _flash_light: DirectionalLight3D = null
var _flash_energy: float = 0.0
var _lightning_cd: float = 7.5
var _thunder_wait: float = -1.0
var _rain_audio: AudioStreamPlayer = null
var _cached_env: Environment = null


func _ready() -> void:
	add_to_group(&"weather_system")
	_rng.seed = seed_value
	set_process(true)
	_build_emitters()
	_build_lightning_and_audio()
	apply_kind(start_kind, false)


func _process(delta: float) -> void:
	var needs_step: bool = _flash_energy > 0.01 or _thunder_wait > 0.0 or kind == "storm" \
		or absf(current_wetness - target_wetness) > 0.002 \
		or absf(_current_fog - _target_fog) > 0.00005
	if needs_step:
		_step_atmosphere(delta)
	if not automatic:
		return
	_hold_left -= delta
	if _hold_left <= 0.0:
		_roll_next()


func _step_atmosphere(delta: float) -> void:
	var k_blend: float = clampf(delta * 0.45, 0.0, 1.0)
	current_wetness = lerpf(current_wetness, target_wetness, k_blend)
	_current_fog = lerpf(_current_fog, _target_fog, k_blend)
	_current_fog_col = _current_fog_col.lerp(_target_fog_col, k_blend)
	if _cached_env == null or not is_instance_valid(_cached_env):
		_cached_env = _environment()
	if _cached_env != null:
		_cached_env.fog_density = _current_fog
		_cached_env.fog_light_color = _current_fog_col
	if _flash_energy > 0.01:
		_flash_energy = maxf(0.0, _flash_energy - delta * 7.5)
		if _flash_light != null:
			_flash_light.light_energy = _flash_energy
			_flash_light.visible = _flash_energy > 0.02
	if kind == "storm":
		_lightning_cd -= delta
		if _lightning_cd <= 0.0:
			_lightning_cd = _rng.randf_range(5.5, 14.0)
			force_lightning()
	if _thunder_wait > 0.0:
		_thunder_wait -= delta
		if _thunder_wait <= 0.0:
			_thunder_wait = -1.0
			var pos: Vector3 = _target.global_position if _target != null and is_instance_valid(_target) else global_position
			if is_inside_tree():
				AudioDirector.play_at(&"thunder", pos + Vector3(18.0, 12.0, -14.0), 0.72, _rng.randf_range(0.86, 1.08))


func force_lightning() -> void:
	_flash_energy = _rng.randf_range(2.2, 3.8)
	if _flash_light != null:
		_flash_light.visible = true
		_flash_light.light_energy = _flash_energy
	_thunder_wait = _rng.randf_range(0.25, 1.25)
	lightning_struck.emit(_flash_energy)


## Setzt das Wetter. `announce = false` beim Initialaufbau.
func apply_kind(next: String, announce: bool = true) -> void:
	if not KIND_NAMES.has(next):
		push_warning("WeatherSystem: unbekanntes Wetter '%s'" % next)
		next = "clear"
	kind = next
	var rain_on: bool = next in ["drizzle", "rain", "storm"]
	if _rain != null:
		_rain.emitting = rain_on
		_rain.visible = rain_on
		match next:
			"storm":
				_rain.amount_ratio = 1.0
			"rain":
				_rain.amount_ratio = 0.60
			"drizzle":
				_rain.amount_ratio = 0.28
			_:
				_rain.amount_ratio = 0.60
		var pm := _rain.process_material as ParticleProcessMaterial
		if pm != null:
			var wx: float = 5.2 if next == "storm" else (1.8 if next == "rain" else 0.4)
			wind_vector = Vector3(wx, 0.0, wx * 0.35)
			pm.gravity = Vector3(wx * 1.4, -19.5 if next == "storm" else -17.5, wx * 0.5)
	if _splashes != null:
		_splashes.emitting = next == "rain" or next == "storm"
		_splashes.visible = _splashes.emitting
		_splashes.amount_ratio = 1.0 if next == "storm" else 0.55
	if _snow != null:
		_snow.emitting = next == "snow"
		_snow.visible = _snow.emitting
		if next == "snow":
			wind_vector = Vector3(1.1, 0.0, 0.6)
	if not rain_on and next != "snow":
		wind_vector = Vector3(0.4, 0.0, 0.15)
	_sync_precip_multimesh(next)
	_apply_targets(next)
	_apply_fog_instant_if_headless()
	_sync_rain_audio(next)
	if announce:
		weather_changed.emit(kind)


func _apply_targets(next: String) -> void:
	match next:
		"fog":
			target_wetness = 0.20
			_target_fog = 0.022
			_target_fog_col = Color(0.72, 0.74, 0.76)
		"storm":
			target_wetness = 1.0
			_target_fog = 0.0095
			_target_fog_col = Color(0.46, 0.49, 0.56)
		"rain":
			target_wetness = 0.85
			_target_fog = 0.0065
			_target_fog_col = Color(0.60, 0.63, 0.67)
		"drizzle":
			target_wetness = 0.45
			_target_fog = 0.0046
			_target_fog_col = Color(0.64, 0.66, 0.68)
		"overcast":
			target_wetness = 0.10
			_target_fog = 0.0038
			_target_fog_col = Color(0.60, 0.62, 0.64)
		"snow":
			target_wetness = 0.35
			_target_fog = 0.012
			_target_fog_col = Color(0.82, 0.84, 0.88)
		_:
			target_wetness = 0.0
			_target_fog = 0.0028
			_target_fog_col = Color(0.62, 0.64, 0.66)


func _apply_fog_instant_if_headless() -> void:
	_current_fog = _target_fog
	_current_fog_col = _target_fog_col
	if not is_inside_tree():
		return
	var env: Environment = _environment()
	if env != null:
		env.fog_density = _target_fog
		env.fog_light_color = _target_fog_col


func _sync_rain_audio(next: String) -> void:
	if _rain_audio == null:
		return
	if next in ["drizzle", "rain", "storm"] and is_inside_tree():
		var st: AudioStream = AudioDirector.stream_for(&"rain_ambience") if AudioDirector != null else null
		if st != null:
			_rain_audio.stream = st
			_rain_audio.volume_db = -14.0 if next == "drizzle" else (-7.5 if next == "rain" else -3.5)
			if not _rain_audio.playing:
				_rain_audio.play()
	elif _rain_audio.playing:
		_rain_audio.stop()


func wetness() -> float:
	return maxf(current_wetness, target_wetness * 0.7)


func grip_multiplier() -> float:
	var g: float = 1.0
	match kind:
		"storm":
			g = 0.65
		"rain":
			g = 0.74
		"snow":
			g = 0.76
		"drizzle":
			g = 0.88
	return g


func sight_multiplier() -> float:
	var s: float = 1.0
	match kind:
		"fog":
			s = 0.50
		"storm":
			s = 0.68
		"snow":
			s = 0.78
		"rain":
			s = 0.82
	return s


func is_precipitating() -> bool:
	return kind in ["drizzle", "rain", "storm", "snow"]


func label_de() -> String:
	return String(KIND_LABELS_DE.get(kind, "Klar"))


func temperature_c() -> int:
	var t: int = 20
	match kind:
		"snow":
			t = -1
		"storm":
			t = 11
		"rain":
			t = 13
		"drizzle":
			t = 14
		"fog":
			t = 8
		"overcast":
			t = 16
	return t


func forecast_summary() -> String:
	return "%s (%d°C)" % [label_de(), temperature_c()]


func apply_from_save(saved_kind: String, saved_seed: int = 2026) -> void:
	seed_value = saved_seed
	_rng.seed = seed_value
	apply_kind(saved_kind, true)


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


## Wetterwechsel nach Ablauf der Haltezeit. Berliner Gewichtung.
func _roll_next() -> void:
	_hold_left = _rng.randf_range(MIN_HOLD, MAX_HOLD)
	var roll: float = _rng.randf()
	var next: String = "clear"
	if roll < 0.22:
		next = "overcast"
	elif roll < 0.34:
		next = "drizzle"
	elif roll < 0.52:
		next = "rain"
	elif roll < 0.62:
		next = "storm"
	elif roll < 0.72:
		next = "snow"
	elif roll < 0.82:
		next = "fog"
	if next != kind:
		apply_kind(next)


func _build_emitters() -> void:
	_rain = _make_emitter("Rain", _box_mesh(Vector3(0.012, 0.35, 0.012)), _mat_color(Color(0.72, 0.78, 0.86, 0.45)), 600)
	_snow = _make_emitter("Snow", _box_mesh(Vector3(0.045, 0.045, 0.045)), _mat_color(Color(0.94, 0.95, 0.98, 0.85)), 400)
	_splashes = _make_emitter("RainSplashes", _box_mesh(Vector3(0.06, 0.015, 0.06)), _mat_color(Color(0.78, 0.84, 0.92, 0.42)), 180)
	_splashes.position = Vector3(0.0, 0.3, 0.0)
	_splashes.lifetime = 0.28
	var spm := _splashes.process_material as ParticleProcessMaterial
	if spm != null:
		spm.emission_box_extents = Vector3(14.0, 0.2, 14.0)
		spm.direction = Vector3(0.0, 1.0, 0.0)
		spm.spread = 35.0
		spm.gravity = Vector3(0.0, -9.8, 0.0)
		spm.initial_velocity_min = 1.6
		spm.initial_velocity_max = 2.8
	_build_precip_multimesh()


static func _box_mesh(sz: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = sz
	return m


static func _mat_color(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	return m


func _should_use_precip_sheet() -> bool:
	if force_multimesh_precip:
		return true
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _build_precip_multimesh() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.024, 0.44)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = 160
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x517cc
	for i: int in 160:
		var rx: float = rng.randf_range(-16.0, 16.0)
		var rz: float = rng.randf_range(-16.0, 16.0)
		var yaw: float = rng.randf_range(0.0, PI)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.rotated(Vector3.UP, yaw), Vector3(rx, -4.0, rz)))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0.0, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WeatherPrecipSheet"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = false
	if ResourceLoader.exists("res://shaders/weather_precip.gdshader"):
		var sh: Shader = load("res://shaders/weather_precip.gdshader") as Shader
		if sh != null:
			_precip_mat = ShaderMaterial.new()
			_precip_mat.shader = sh
			mmi.material_override = _precip_mat
	add_child(mmi)
	_precip_mm = mmi


func _sync_precip_multimesh(next: String) -> void:
	if _precip_mm == null or not is_instance_valid(_precip_mm):
		return
	var active: bool = next in ["drizzle", "rain", "storm", "snow"]
	_precip_mm.visible = active and _should_use_precip_sheet()
	if _precip_mat != null and active:
		var snow: bool = next == "snow"
		var spd: float = 2.6 if snow else (21.0 if next == "storm" else (16.0 if next == "rain" else 11.5))
		var alpha: float = 0.72 if snow else (0.58 if next == "storm" else (0.44 if next == "rain" else 0.28))
		var col := Vector3(0.94, 0.96, 0.99) if snow else Vector3(0.75, 0.82, 0.90)
		_precip_mat.set_shader_parameter(&"wind_xz", Vector2(wind_vector.x, wind_vector.z))
		_precip_mat.set_shader_parameter(&"fall_speed", spd)
		_precip_mat.set_shader_parameter(&"is_snow", 1.0 if snow else 0.0)
		_precip_mat.set_shader_parameter(&"precip_alpha", alpha)
		_precip_mat.set_shader_parameter(&"precip_color", col)


func _build_lightning_and_audio() -> void:
	_flash_light = DirectionalLight3D.new()
	_flash_light.name = "LightningFlash"
	_flash_light.light_color = Color(0.84, 0.90, 1.0)
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	_flash_light.visible = false
	_flash_light.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	add_child(_flash_light)
	_rain_audio = AudioStreamPlayer.new()
	_rain_audio.name = "RainAudio"
	_rain_audio.bus = AudioDirector.AMBIENCE_BUS
	add_child(_rain_audio)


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
