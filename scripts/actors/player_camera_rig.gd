class_name PlayerCameraRig
extends Node
## GTA-5-Kamerasystem fuer Fussgaenger und Fahrzeuge:
##   * Mode 0 (`TP_CLOSE`): Nah / Schulterkamera (-2.25 m zu Fuss, -4.2 m Auto)
##   * Mode 1 (`TP_MEDIUM`): Standard-Verfolgung (-3.40 m zu Fuss, -5.8 m Auto)
##   * Mode 2 (`TP_FAR`): Weitwinkel (-5.20 m zu Fuss, -8.4 m Auto)
##   * Mode 3 (`FIRST_PERSON`): GTA-5-Ego-Perspektive (zu Fuss & volles Cockpit im Auto)
##
## Nutzt ratenunabhaengige Exponential-Glaettung (`1 - pow(0.5, delta / half_life)`)
## angelehnt an gamespice-platform/camera (`GSCameraSmoothing`, MIT-Lizenz).

signal camera_mode_changed(mode: int, mode_label: String)

enum CameraMode { TP_CLOSE, TP_MEDIUM, TP_FAR, FIRST_PERSON }

const MODE_LABELS: Array[String] = [
	"Nah",
	"Mittel",
	"Fern",
	"Ego-Perspektive",
]

const FOOT_SPRING_LENGTHS: Array[float] = [-2.25, -3.40, -5.20, 0.0]
const FOOT_SHOULDER_OFFSETS: Array[Vector3] = [
	Vector3(0.30, 0.04, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.20, 0.0),
	Vector3(0.0, 0.0, 0.0),
]
const FOOT_FOVS: Array[float] = [72.0, 74.0, 78.0, 76.0]

const VEH_SPRING_LENGTHS: Array[float] = [-4.20, -5.80, -8.40, 0.0]
const VEH_PIVOT_HEIGHTS: Array[float] = [1.40, 1.78, 2.35, 0.0]
const VEH_FOVS: Array[float] = [74.0, 76.0, 80.0, 78.0]

const FOOT_BASE_PIVOT_Y: float = 1.55

var player: Node3D = null
var camera_pivot: Node3D = null
var spring_arm: SpringArm3D = null
var camera: Camera3D = null

var current_mode: CameraMode = CameraMode.TP_MEDIUM
var last_third_person_mode: CameraMode = CameraMode.TP_MEDIUM
var vehicle_orbit_yaw: float = 0.0
var vehicle_orbit_pitch: float = -0.14
var _idle_orbit_timer: float = 0.0
var _active_vehicle_ref: Node3D = null
var _parkour_tilt: float = 0.0
var _parkour_dip: float = 0.0
var _recoil_pitch: float = 0.0
var _recoil_yaw: float = 0.0
var _bob_phase: float = 0.0


func trigger_recoil(pitch_rad: float = 0.028, yaw_rad: float = 0.008) -> void:
	_recoil_pitch = clampf(_recoil_pitch + pitch_rad, -0.05, 0.14)
	_recoil_yaw = clampf(_recoil_yaw + yaw_rad, -0.06, 0.06)


func setup(owner_player: Node3D, pivot: Node3D, arm: SpringArm3D, cam: Camera3D) -> void:
	player = owner_player
	camera_pivot = pivot
	spring_arm = arm
	camera = cam
	apply_mode(CameraMode.TP_MEDIUM, true)


static func damp(current: float, target: float, half_life: float, delta: float) -> float:
	if half_life <= 0.0:
		return target
	return lerpf(current, target, 1.0 - pow(0.5, maxf(delta, 0.0) / half_life))


static func damp_vec3(current: Vector3, target: Vector3, half_life: float, delta: float) -> Vector3:
	if half_life <= 0.0:
		return target
	return current.lerp(target, 1.0 - pow(0.5, maxf(delta, 0.0) / half_life))


static func damp_angle(current: float, target: float, half_life: float, delta: float) -> float:
	if half_life <= 0.0:
		return target
	return lerp_angle(current, target, 1.0 - pow(0.5, maxf(delta, 0.0) / half_life))


func cycle_mode() -> CameraMode:
	var next_idx: int = (int(current_mode) + 1) % 4
	set_mode(next_idx as CameraMode)
	return current_mode


func set_mode(mode: CameraMode, silent: bool = false) -> void:
	if mode != CameraMode.FIRST_PERSON:
		last_third_person_mode = mode
	current_mode = mode
	apply_mode(mode, true)
	if not silent:
		camera_mode_changed.emit(int(mode), get_mode_label())


func set_first_person(enabled: bool) -> void:
	if enabled:
		set_mode(CameraMode.FIRST_PERSON, true)
	else:
		var restore: CameraMode = last_third_person_mode
		if restore == CameraMode.FIRST_PERSON:
			restore = CameraMode.TP_MEDIUM
		set_mode(restore, true)


func is_first_person() -> bool:
	return current_mode == CameraMode.FIRST_PERSON


func get_mode_label() -> String:
	var idx: int = clampi(int(current_mode), 0, MODE_LABELS.size() - 1)
	return MODE_LABELS[idx]


func apply_mode(mode: CameraMode, immediate: bool = false) -> void:
	var in_veh: bool = _in_vehicle()
	var idx: int = clampi(int(mode), 0, 3)
	var is_fp: bool = (mode == CameraMode.FIRST_PERSON)
	if spring_arm != null:
		var target_len: float = VEH_SPRING_LENGTHS[idx] if in_veh else FOOT_SPRING_LENGTHS[idx]
		spring_arm.spring_length = target_len
		spring_arm.collision_mask = 0 if is_fp else ((1 << 0) | (1 << 1) | (1 << 5))
	if camera != null and immediate:
		camera.near = 0.05
		if not in_veh:
			camera.position.x = FOOT_SHOULDER_OFFSETS[idx].x
			camera.position.y = FOOT_SHOULDER_OFFSETS[idx].y
		else:
			camera.position.x = 0.0
			camera.position.y = 0.0
			if is_fp:
				vehicle_orbit_pitch = 0.0
			elif absf(vehicle_orbit_pitch) < 0.01:
				vehicle_orbit_pitch = -0.10
		if is_fp:
			camera.position.z = 0.0
		camera.fov = VEH_FOVS[idx] if in_veh else FOOT_FOVS[idx]
	_sync_vehicle_interior_flag()


func on_entered_vehicle(vehicle: Node3D) -> void:
	_active_vehicle_ref = vehicle
	if spring_arm != null and vehicle is CollisionObject3D:
		spring_arm.add_excluded_object((vehicle as CollisionObject3D).get_rid())
	vehicle_orbit_yaw = 0.0
	vehicle_orbit_pitch = -0.10 if current_mode != CameraMode.FIRST_PERSON else 0.0
	_idle_orbit_timer = 0.0
	apply_mode(current_mode, true)


func on_exited_vehicle(vehicle: Node3D) -> void:
	if vehicle != null and is_instance_valid(vehicle):
		if vehicle.has_method("set_interior_view"):
			vehicle.call("set_interior_view", false)
		if spring_arm != null and vehicle is CollisionObject3D:
			spring_arm.remove_excluded_object((vehicle as CollisionObject3D).get_rid())
	_active_vehicle_ref = null
	if camera_pivot != null:
		camera_pivot.position = Vector3(0.0, FOOT_BASE_PIVOT_Y, 0.0)
		camera_pivot.rotation.y = 0.0
	apply_mode(current_mode, true)


func handle_vehicle_mouse_motion(rel: Vector2, sens: float) -> void:
	vehicle_orbit_yaw -= rel.x * sens
	vehicle_orbit_pitch = clampf(vehicle_orbit_pitch - rel.y * sens, deg_to_rad(-42.0), deg_to_rad(36.0))
	if current_mode == CameraMode.FIRST_PERSON:
		vehicle_orbit_yaw = clampf(vehicle_orbit_yaw, deg_to_rad(-118.0), deg_to_rad(118.0))
	else:
		vehicle_orbit_yaw = wrapf(vehicle_orbit_yaw, -PI, PI)
	_idle_orbit_timer = 0.0


func tick(delta: float, cur_vehicle: Node3D, action_id: String, action_k: float,
		special_fov_add: float, sub_fov_add: float) -> void:
	if camera_pivot == null or camera == null or player == null:
		return
	var idx: int = clampi(int(current_mode), 0, 3)
	var is_fp: bool = (current_mode == CameraMode.FIRST_PERSON)

	# Fahrzeug-Kameramodus (3x Third-Person + Fahrer-Cockpit Ego)
	if cur_vehicle != null and is_instance_valid(cur_vehicle) and not (cur_vehicle is TransitVehicle):
		_tick_vehicle_camera(delta, cur_vehicle, idx, is_fp)
		return
	if cur_vehicle is TransitVehicle:
		_tick_transit_camera(delta, cur_vehicle as TransitVehicle, idx, is_fp)
		return

	# Zu-Fuss-Kameramodus: Glaettung von Schulterversatz (nur X/Y, Z gehoert SpringArm3D!), FOV & Parkour-Neigung
	var target_shoulder: Vector3 = FOOT_SHOULDER_OFFSETS[idx]
	camera.position.x = damp(camera.position.x, target_shoulder.x, 0.06, delta)
	camera.position.y = damp(camera.position.y, target_shoulder.y, 0.06, delta)

	var target_tilt: float = 0.0
	var spd: float = Vector2(float(player.get("velocity").x), float(player.get("velocity").z)).length()
	var is_crouched: bool = bool(player.get("is_crouching")) if "is_crouching" in player else false
	var target_dip: float = -0.52 if is_crouched else 0.0
	if is_fp:
		if action_id == "hood_slide":
			var arc: float = sin(clampf(action_k, 0.0, 1.0) * PI)
			target_tilt = -0.24 * arc
			target_dip = -0.22 * arc
		elif action_id == "dive_forward":
			var fl: float = sin(clampf(action_k, 0.0, 1.0) * PI)
			target_tilt = 0.12 * fl
			target_dip = -0.45 * fl
		elif action_id == "sprint_slide" or action_id == "belly_crawl":
			target_dip = -0.58
		elif action_id == "dodge_roll_left":
			target_tilt = 0.35 * sin(clampf(action_k, 0.0, 1.0) * PI)
			target_dip = -0.35 * sin(clampf(action_k, 0.0, 1.0) * PI)
		elif action_id == "dodge_roll_right":
			target_tilt = -0.35 * sin(clampf(action_k, 0.0, 1.0) * PI)
			target_dip = -0.35 * sin(clampf(action_k, 0.0, 1.0) * PI)
	_parkour_tilt = damp(_parkour_tilt, target_tilt, 0.05, delta)
	_parkour_dip = damp(_parkour_dip, target_dip, 0.05, delta)
	_recoil_pitch = damp(_recoil_pitch, 0.0, 0.055, delta)
	_recoil_yaw = damp(_recoil_yaw, 0.0, 0.055, delta)
	var bob_y: float = 0.0
	if spd > 1.4 and player.has_method("is_on_floor") and bool(player.call("is_on_floor")):
		_bob_phase += delta * clampf(spd * 1.45, 5.0, 12.0)
		bob_y = sin(_bob_phase) * (0.018 if is_fp else 0.009)
	camera_pivot.position.y = FOOT_BASE_PIVOT_Y + _parkour_dip + bob_y
	camera.rotation.x = _recoil_pitch
	camera.rotation.y = _recoil_yaw
	if absf(_parkour_tilt) > 0.001:
		camera.rotation.z += _parkour_tilt

	var base_fov: float = FOOT_FOVS[idx] - (3.0 if is_crouched else 0.0)
	var speed_boost: float = clampf((spd - 5.0) / 8.0, 0.0, 1.0) * 4.5
	var desired_fov: float = base_fov + speed_boost + special_fov_add + sub_fov_add
	camera.fov = damp(camera.fov, clampf(desired_fov, 60.0, 98.0), 0.08, delta)


func _tick_vehicle_camera(delta: float, veh: Node3D, idx: int, is_fp: bool) -> void:
	_idle_orbit_timer += delta
	var spd_kmh: float = float(veh.get("current_speed_kmh")) if "current_speed_kmh" in veh else 0.0
	if is_fp:
		var head_local: Vector3 = Vector3(-0.34, 0.74, 0.08)
		if veh.has_method("get_driver_head_local_pos"):
			head_local = veh.call("get_driver_head_local_pos") as Vector3
		player.global_transform = veh.global_transform
		camera_pivot.global_position = veh.to_global(head_local)
		camera_pivot.global_transform.basis = veh.global_transform.basis \
			* Basis.from_euler(Vector3(vehicle_orbit_pitch, vehicle_orbit_yaw, 0.0))
		camera.position = Vector3.ZERO
		camera.fov = damp(camera.fov, VEH_FOVS[3] + clampf(spd_kmh / 180.0, 0.0, 1.0) * 6.0, 0.08, delta)
	else:
		if _idle_orbit_timer > 1.6 and spd_kmh > 8.0:
			vehicle_orbit_yaw = damp_angle(vehicle_orbit_yaw, 0.0, 0.35, delta)
		player.global_position = veh.global_position
		var veh_yaw: float = atan2(-veh.global_transform.basis.z.x, -veh.global_transform.basis.z.z)
		camera_pivot.global_position = veh.global_position + Vector3(0.0, VEH_PIVOT_HEIGHTS[idx], 0.0)
		camera_pivot.global_rotation = Vector3(vehicle_orbit_pitch, veh_yaw + vehicle_orbit_yaw, 0.0)
		camera.position.x = 0.0
		camera.position.y = 0.0
		var desired_fov: float = VEH_FOVS[idx] + clampf(spd_kmh / 170.0, 0.0, 1.0) * 7.5
		camera.fov = damp(camera.fov, desired_fov, 0.08, delta)


func _tick_transit_camera(delta: float, tv: TransitVehicle, idx: int, is_fp: bool) -> void:
	if is_fp:
		camera_pivot.global_position = tv.to_global(tv.get_driver_head_local_pos())
		camera.position = Vector3.ZERO
		camera.fov = damp(camera.fov, 78.0, 0.08, delta)
	else:
		camera_pivot.position = Vector3(0.0, VEH_PIVOT_HEIGHTS[idx], 0.0)
		camera.position.x = 0.0
		camera.position.y = 0.0
		camera.fov = damp(camera.fov, VEH_FOVS[idx], 0.08, delta)


func _in_vehicle() -> bool:
	return player != null and player.get("current_vehicle") != null


func _sync_vehicle_interior_flag() -> void:
	var veh: Node3D = _active_vehicle_ref
	if veh == null and player != null:
		veh = player.get("current_vehicle") as Node3D
	if veh != null and is_instance_valid(veh) and veh.has_method("set_interior_view"):
		veh.call("set_interior_view", current_mode == CameraMode.FIRST_PERSON)
