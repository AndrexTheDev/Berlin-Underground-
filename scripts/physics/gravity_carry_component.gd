class_name GravityCarryComponent
extends Node3D
## Half-Life-2 "Gravity Gun"-Tragen, ohne die Physik zu betruegen.
##
## Der Prop bleibt ein vollwertiger RigidBody3D und damit kollisionsfaehig mit
## Waenden, NPCs und Fahrzeugen. Statt Teleport wird eine gedämpfte Federkraft
## (PD-Regler) auf den Koerper angewendet, waehrend die Schwerkraft aufgehoben
## wird (gravity_scale = 0). Beim Loslassen/Werfen wird der letzte
## Federimpuls in einen echten Wurfimpuls umgerechnet.
##
## Steuerung: interact (E) = aufheben/ablegen, fire = werfen.

signal prop_grabbed(prop: PhysicsProp3D)
signal prop_released(prop: PhysicsProp3D, thrown: bool)

@export var carry_distance: float = 2.6
@export var max_carry_mass: float = 60.0
@export var grab_range: float = 6.0
@export var spring_stiffness: float = 42.0
@export var spring_damping: float = 9.5
@export var max_force: float = 4200.0
@export var throw_speed: float = 19.0
@export var hold_offset: Vector3 = Vector3(0.0, -0.15, 0.0)

var held_prop: PhysicsProp3D = null
var _ray: RayCast3D
var _camera: Camera3D
var _owner_body: CollisionObject3D = null
var _restore_gravity_scale: float = 1.0
var _restore_angular_damp: float = 0.0


func setup(camera: Camera3D, owner_body: CollisionObject3D = null) -> void:
	_camera = camera
	_ray = RayCast3D.new()
	_ray.enabled = true
	_ray.target_position = Vector3(0, 0, -grab_range)
	_ray.collision_mask = (1 << 0) | (1 << 1) | (1 << 3) | (1 << 4)
	_ray.collide_with_areas = false
	# Der Strahl startet hinter dem Spieler (SpringArm) -> eigenen Koerper
	# ausschliessen, sonst trifft er immer die eigene Kapsel.
	_owner_body = owner_body
	if owner_body != null:
		_ray.add_exception(owner_body)
	# Und zwar EXPLIZIT: `add_exception()` erwartet einen Node, die
	# `params.exclude`-Variante dagegen eine RID. Hier stand vorher nur die
	# RID-Variante im manuellen Raycast — mit dem Effekt, dass der Greif-Ray im
	# Spiel immer den Spieler traf und NIEMALS einen Prop. Gemessen: Ray
	# colliding=true, collider=Player.
	add_child(_ray)


func is_holding() -> bool:
	return held_prop != null and is_instance_valid(held_prop)


func get_target_prop() -> PhysicsProp3D:
	if _ray == null:
		return null
	_ray.force_raycast_update()
	if not _ray.is_colliding():
		return null
	var collider: Object = _ray.get_collider()
	if collider is PhysicsProp3D:
		return collider
	return null


func try_grab() -> bool:
	if is_holding():
		release(false)
		return false
	return grab_prop(get_target_prop())


## Deterministischer Einstiegspunkt fuer Tests und alternative Steuerung:
## Raycast entlang einer beliebigen Achse (Kamera, Schulteransicht, NPC).
func try_grab_along(origin: Vector3, direction: Vector3, range_m: float = -1.0) -> bool:
	var space := get_world_3d().direct_space_state
	var params := PhysicsRayQueryParameters3D.create(
		origin, origin + direction.normalized() * (range_m if range_m > 0.0 else grab_range))
	params.collision_mask = (1 << 0) | (1 << 1) | (1 << 3) | (1 << 4)
	params.collide_with_areas = false
	# Der Strahl startet hinter dem Spieler (SpringArm) -> eigenen Koerper ausschliessen.
	if _owner_body != null:
		params.exclude = [_owner_body.get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	var prop: PhysicsProp3D = null
	if not hit.is_empty() and hit.get("collider") is PhysicsProp3D:
		prop = hit["collider"] as PhysicsProp3D
	return grab_prop(prop)


func grab_prop(prop: PhysicsProp3D) -> bool:
	if prop == null or not is_instance_valid(prop) or prop.mass > max_carry_mass:
		return false
	if is_holding():
		release(false)
	held_prop = prop
	_restore_gravity_scale = prop.gravity_scale
	_restore_angular_damp = prop.angular_damp
	prop.gravity_scale = 0.0
	prop.angular_damp = 4.0
	prop.carried = true
	prop.thrown_by_player.connect(_on_prop_thrown, CONNECT_ONE_SHOT)
	prop_grabbed.emit(prop)
	return true


func release(thrown: bool) -> void:
	if not is_holding():
		return
	var prop: PhysicsProp3D = held_prop
	held_prop = null
	prop.gravity_scale = _restore_gravity_scale
	prop.angular_damp = _restore_angular_damp
	prop.carried = false
	if thrown:
		var dir: Vector3 = -(_camera.global_transform.basis.z if _camera else global_transform.basis.z)
		# Massennormalisierter Wurf: Ziel ist eine Austrittsgeschwindigkeit, nicht ein
		# fester Impuls. So fliegt eine leichte Kiste weit und ein Fass traeger,
		# ohne dass die Wurfweite mit der Masse explodiert.
		var target_speed: float = throw_speed * clampf(14.0 / maxf(prop.mass, 1.0), 0.45, 1.4)
		prop.set_meta(&"thrown_by", _owner_body)
		prop.launch(dir * prop.mass * target_speed)
	if prop.thrown_by_player.is_connected(_on_prop_thrown):
		prop.thrown_by_player.disconnect(_on_prop_thrown)
	prop_released.emit(prop, thrown)


func _on_prop_thrown(_p: PhysicsProp3D) -> void:
	# Prop wurde durch Kollision "verloren" (z. B. aus der Reichweite gerissen).
	if is_holding():
		release(false)


func _physics_process(_delta: float) -> void:
	if not is_holding():
		return
	var prop: PhysicsProp3D = held_prop
	var cam_xform: Transform3D = _camera.global_transform if _camera else global_transform
	var target: Vector3 = cam_xform.origin + (-cam_xform.basis.z * carry_distance) + cam_xform.basis.x * hold_offset.x + Vector3.UP * hold_offset.y
	var delta_pos: Vector3 = target - prop.global_position
	# Notbremse: zu weit weg (Wand dazwischen, Auto hat es gerammt) -> fallen lassen.
	if delta_pos.length() > grab_range * 2.2:
		release(false)
		return
	var desired_vel: Vector3 = delta_pos * spring_stiffness * 0.35
	var corrective: Vector3 = (desired_vel - prop.linear_velocity) * prop.mass * spring_damping
	corrective = corrective.limit_length(max_force)
	prop.apply_central_force(corrective)
	# Rotation sanft zur Kamera ausrichten, damit getragene Objekte nicht trudeln.
	var target_basis: Basis = cam_xform.basis.orthonormalized()
	var current: Basis = prop.global_transform.basis.orthonormalized()
	var rot_err: Vector3 = (target_basis * current.inverse()).get_euler()
	prop.apply_torque(rot_err * 6.0 * prop.mass)
