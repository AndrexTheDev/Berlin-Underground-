class_name UrinationSystem
extends Node3D
## Postal-2-Mechanik "Pinkeln" — harmlos, aber die Stadt reagiert:
##  * Strahl folgt Blickwinkel (Kamera-Pitch) bis zum ersten Hindernis
##  * Loescht brennende Spuren (`FireSystem.extinguish_near`) mit Zisch-Sound
##  * Getroffene Passanten reagieren angewidert / fliehen
##  * Oeffentlich = Fahndung (max. 1 Stern pro Minute), nicht im Park/Fluss.

signal urination_started
signal urination_finished(public_offense: bool)
signal witness_reacted(actor: Node3D)
signal fire_extinguished(segments: int)
signal npc_soaked(actor: Node3D)

const DURATION: float = 2.5
const MAX_HOLD_DURATION: float = 6.0
const WANTED_COOLDOWN: float = 60.0
const RANGE: float = 3.2
const WITNESS_RADIUS: float = 14.0
const PUDDLE_STEPS: int = 4
const BEAM_RADIUS: float = 0.08

var player: Node3D = null
var fire_system: FireSystem = null
var active: bool = false
var _time_left: float = 0.0
var _elapsed: float = 0.0
var _held: bool = false
var _cooldown_left: float = 0.0
var _hit_point: Vector3 = Vector3.ZERO
var _hit_normal: Vector3 = Vector3.UP
var _hit_collider: Object = null
var _beam: MeshInstance3D = null
var _puddle_count: int = 0
var _wanted_granted: bool = false
var _steps_done: int = 0
var _public: bool = false
var _soaked_ids: Dictionary = {}

var total_uses: int = 0
var total_wanted_grants: int = 0
var total_fires_extinguished: int = 0
var last_witnesses: int = 0


func setup(p: Node3D, fire: FireSystem = null) -> void:
	player = p
	fire_system = fire
	_build_beam()


func _build_beam() -> void:
	_beam = MeshInstance3D.new()
	_beam.name = "UrineBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.045
	cyl.height = 1.0
	cyl.radial_segments = 6
	_beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.86, 0.42, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam.material_override = mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)


func set_hold(held: bool) -> void:
	_held = held
	if active and not held and _elapsed >= DURATION:
		_finish()


func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	if not active:
		return
	_elapsed += delta
	_time_left -= delta
	_update_beam()
	_check_interactions()
	var progress: float = 1.0 - clampf(_time_left / DURATION, 0.0, 1.0)
	var step: int = int(progress * float(PUDDLE_STEPS))
	if step > _steps_done and _hit_point != Vector3.ZERO:
		_steps_done = step
		_spawn_puddle(0.35 + 0.14 * float(step))
		AudioDirector.play_at(&"urine_stream", _hit_point, 0.42, randf_range(0.95, 1.06))
	if _time_left <= 0.0:
		if _held and _elapsed < MAX_HOLD_DURATION:
			_time_left = 0.15
		else:
			_finish()


func try_start() -> bool:
	if active or player == null or not is_instance_valid(player):
		return false
	if player.get("current_vehicle") != null:
		return false
	active = true
	_elapsed = 0.0
	_time_left = DURATION
	_steps_done = 0
	_puddle_count = 0
	_wanted_granted = false
	_public = false
	_soaked_ids.clear()
	total_uses += 1
	last_witnesses = 0
	_update_beam()
	if _hit_point == Vector3.ZERO:
		active = false
		return false
	_beam.visible = true
	_spawn_puddle(0.3)
	AudioDirector.play_at(&"zipper", player.global_position, 0.50, 1.0)
	_check_interactions()
	urination_started.emit()
	return true


func cancel() -> void:
	if not active:
		return
	active = false
	_held = false
	_beam.visible = false
	_time_left = 0.0


func _finish() -> void:
	active = false
	_held = false
	_beam.visible = false
	_spawn_puddle(1.0)
	AudioDirector.play_at(&"zipper", player.global_position, 0.48, 0.90)
	_public = _is_public()
	if _public:
		_react_witnesses()
		_grant_wanted()
	urination_finished.emit(_public)


func _update_beam() -> void:
	var from: Vector3 = player.global_position + Vector3(0, 0.95, 0)
	var aim: Vector3 = -player.global_transform.basis.z
	var cam: Variant = player.get("camera")
	var dir: Vector3
	if cam is Camera3D and is_instance_valid(cam):
		var cam_fwd: Vector3 = -(cam as Camera3D).global_transform.basis.z
		dir = (cam_fwd + Vector3.DOWN * 0.42).normalized()
	else:
		dir = (aim + Vector3.DOWN * 0.55).normalized()
	var space := player.get_world_3d().direct_space_state
	var params := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE)
	params.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4)
	if player is CollisionObject3D:
		params.exclude = [(player as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	if hit.is_empty():
		_hit_point = Vector3.ZERO
		_hit_normal = Vector3.UP
		_hit_collider = null
		_beam.visible = false
		return
	_hit_point = hit["position"]
	_hit_normal = hit.get("normal", Vector3.UP)
	_hit_collider = hit.get("collider")
	var length: float = from.distance_to(_hit_point)
	var mid: Vector3 = from + dir * (length * 0.5)
	_beam.global_position = mid
	var up: Vector3 = dir.normalized()
	var right: Vector3 = up.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd: Vector3 = right.cross(up).normalized()
	_beam.global_transform.basis = Basis(right, up, fwd) * Basis.from_scale(Vector3(1, maxf(length, 0.05), 1))


func _check_interactions() -> void:
	if _hit_point == Vector3.ZERO:
		return
	var fs: FireSystem = fire_system
	if fs == null and get_tree() != null:
		fs = get_tree().get_first_node_in_group(&"fire_system") as FireSystem
	if fs != null:
		var cleared: int = fs.extinguish_near(_hit_point, 1.85)
		if cleared > 0:
			total_fires_extinguished += cleared
			fire_extinguished.emit(cleared)
	if _hit_collider != null and is_instance_valid(_hit_collider) and _hit_collider is HumanoidActor:
		var aid: int = _hit_collider.get_instance_id()
		if not _soaked_ids.has(aid):
			_soaked_ids[aid] = true
			NpcStatusHelper.trigger_disgust_flee(_hit_collider as Node3D, player.global_position)
			npc_soaked.emit(_hit_collider as Node3D)


func _spawn_puddle(size: float) -> void:
	if _hit_point == Vector3.ZERO:
		return
	GorePool.spawn_decal(_hit_point, _hit_normal, size, Color(0.78, 0.72, 0.30, 0.75))
	if size >= 1.0:
		AudioDirector.play_at(&"piss", _hit_point, 0.6, randf_range(0.9, 1.1))
	_puddle_count += 1


func _is_public() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var pos: Vector3 = player.global_position
	if WorldBuilder.is_river_only(pos.x, pos.z):
		return false
	if WorldBuilder.is_park_at(pos.x, pos.z):
		return false
	if WorldBuilder.is_on_bridge(pos.x, pos.z):
		return false
	if WorldBuilder.is_outside_city(pos.x, pos.z):
		return false
	return true


func _grant_wanted() -> void:
	if _cooldown_left > 0.0:
		return
	_cooldown_left = WANTED_COOLDOWN
	_wanted_granted = true
	total_wanted_grants += 1
	GameState.escalate_wanted(1)


func _react_witnesses() -> void:
	var n: int = 0
	for actor in get_tree().get_nodes_in_group(&"humanoids"):
		if not is_instance_valid(actor):
			continue
		var a := actor as Node3D
		if a == null:
			continue
		if a.global_position.distance_to(player.global_position) > WITNESS_RADIUS:
			continue
		n += 1
		if a.global_position.distance_to(player.global_position) < 6.0:
			NpcStatusHelper.trigger_disgust_flee(a, player.global_position)
		else:
			AudioDirector.play_at(&"voice_comment", a.global_position, 0.5, randf_range(0.9, 1.1))
		witness_reacted.emit(a)
	last_witnesses = n


func is_public_position() -> bool:
	return _is_public()


func puddle_count() -> int:
	return _puddle_count


func cooldown_left() -> float:
	return _cooldown_left


func progress_ratio() -> float:
	if not active:
		return 0.0
	return clampf(_elapsed / DURATION, 0.0, 1.0)
