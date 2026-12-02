class_name TrafficManager
extends Node3D
## Dual-Mode-KI-Verkehr (Muster: Seerban/godot-vehicle).
##
##   * Maximal MAX_LIVE_ACTIVE Fahrzeuge im Spieler-Grid.
##   * Standard: kinematisch entlang vorgegebener Routen (billig, keine Solver-Last).
##   * Umschaltung in volle Raycast-Physik bei Diebstahl oder schwerer Kollision.
##   * Fahrzeuge ausserhalb des Radius werden recycelt (nicht neu instanziiert).

signal vehicle_activated(vehicle: VehicleController)
signal vehicle_deactivated(vehicle: VehicleController)
signal vehicle_stolen(vehicle: VehicleController)

const MAX_LIVE_ACTIVE: int = 14
const SPAWN_RADIUS: float = 190.0
const DESPAWN_RADIUS: float = 320.0
const POLICE_SHARE: float = 0.18
const SKINS: Array[StringName] = [&"civilian", &"civilian", &"taxi", &"bvg", &"police"]

var player: Node3D = null
var active_vehicles: Array[VehicleController] = []
var _parked: Array[VehicleController] = []
var _respawn_timer: float = 0.0
var _route_cache: Array[PackedVector3Array] = []
var _rng := RandomNumberGenerator.new()


func setup(p: Node3D) -> void:
	player = p
	_rng.seed = 0x5EED
	_build_routes()


func _build_routes() -> void:
	# Routen entlang der Hauptstrassen (Chunk-Kanten) — geschlossene Schleifen.
	var half: float = WorldBuilder.get_chunk_size() * float(WorldBuilder.get_grid_dim()) * 0.5
	var step: float = WorldBuilder.get_chunk_size()
	var count: int = int((half * 2.0) / step)
	for i in range(0, count, 2):
		var z: float = -half + float(i) * step
		var east: PackedVector3Array = PackedVector3Array()
		var west: PackedVector3Array = PackedVector3Array()
		for j in count + 1:
			var x: float = -half + float(j) * step
			east.append(Vector3(x, 0.4, z + 3.4))
			west.append(Vector3(-x, 0.4, z - 3.4))
		_route_cache.append(east)
		_route_cache.append(west)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_respawn_timer -= delta
	_cull_distant()
	if _respawn_timer <= 0.0 and active_vehicles.size() < MAX_LIVE_ACTIVE:
		_respawn_timer = 0.35
		_spawn_one()


func _cull_distant() -> void:
	var to_remove: Array[VehicleController] = []
	for v in active_vehicles:
		if v == null or not is_instance_valid(v):
			to_remove.append(v)
			continue
		if v.has_driver():
			continue  # Spieler-Fahrzeug niemals entladen
		if v.global_position.distance_to(player.global_position) > DESPAWN_RADIUS:
			to_remove.append(v)
	for v in to_remove:
		if v == null or not is_instance_valid(v):
			active_vehicles.erase(v)
			continue
		_park_vehicle(v)


func _spawn_one() -> void:
	var route: PackedVector3Array = _route_cache[_rng.randi() % _route_cache.size()]
	var start_idx: int = _rng.randi() % route.size()
	var spawn: Vector3 = route[start_idx]
	# Nur in Spielernaehe spawnen, aber nicht direkt im Sichtfeld-Mittelpunkt.
	if spawn.distance_to(player.global_position) > SPAWN_RADIUS:
		return
	if spawn.distance_to(player.global_position) < 18.0:
		return
	var vehicle: VehicleController = _take_parked()
	if vehicle == null:
		vehicle = _create_vehicle(_pick_skin())
	else:
		vehicle.set_kinematic_traffic(false)
		vehicle.global_position = spawn
	vehicle.set_route(_rotate_route(route, start_idx), _rng.randf_range(7.0, 12.0))
	vehicle.set_kinematic_traffic(true)
	active_vehicles.append(vehicle)
	vehicle_activated.emit(vehicle)


func _rotate_route(route: PackedVector3Array, start: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in route.size():
		out.append(route[(start + i) % route.size()])
	# Rueckweg, damit die Route geschlossen ist.
	for i in range(route.size() - 2, 0, -1):
		out.append(route[(start + i) % route.size()])
	return out


func _pick_skin() -> StringName:
	if _rng.randf() < POLICE_SHARE:
		return &"police"
	return SKINS[_rng.randi() % 3]


func _create_vehicle(skin_id: StringName) -> VehicleController:
	var v := VehicleController.new()
	v.skin = skin_id
	v.name = "Vehicle_%s_%d" % [String(skin_id), _rng.randi() % 9999]
	add_child(v)
	# Kollisionen mit Props/Charakteren im Physikmodus anschliessen.
	v.crashed.connect(_on_vehicle_crashed)
	return v


func _take_parked() -> VehicleController:
	while not _parked.is_empty():
		var v: VehicleController = _parked.pop_back()
		if v != null and is_instance_valid(v):
			return v
	return null


func _park_vehicle(v: VehicleController) -> void:
	active_vehicles.erase(v)
	v.set_kinematic_traffic(true)
	v.visible = false
	v.set_physics_process(false)
	_parked.append(v)
	vehicle_deactivated.emit(v)


func _on_vehicle_crashed(_speed: float, _other: Object) -> void:
	# Bei schwerer Kollision bleibt das Fahrzeug in Physik (kein Umschalten).
	pass


## Wird vom Spieler beim Diebstahl aufgerufen.
func on_vehicle_stolen(vehicle: VehicleController) -> void:
	if vehicle == null:
		return
	vehicle.set_kinematic_traffic(false)
	if not active_vehicles.has(vehicle):
		active_vehicles.append(vehicle)
	vehicle_stolen.emit(vehicle)


func get_active_count() -> int:
	return active_vehicles.size()


func get_parked_count() -> int:
	return _parked.size()


func reset() -> void:
	for v in active_vehicles:
		if v != null and is_instance_valid(v):
			v.queue_free()
	active_vehicles.clear()
	for v in _parked:
		if v != null and is_instance_valid(v):
			v.queue_free()
	_parked.clear()
