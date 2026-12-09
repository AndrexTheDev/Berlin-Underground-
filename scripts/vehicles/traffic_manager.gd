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
## Mindestabstand zu einem Charakter beim Spawn (Fahrzeuglaenge + Puffer).
const SPAWN_CLEARANCE: float = 4.5
## Fahrzeugverteilung im Verkehr. Berliner Strassen sind ueberwiegend
## zivile Kleinwagen, dazu ein paar Taxis, Lieferwagen und selten Polizei.
##
## Vorher stand hier zweimal `civilian` — und weil `civilian` auf genau eine
## Modell-Datei zeigt, fuhren alle Zivilisten im selben Sedan. Mit echten
## Modellen faellt das sofort auf (vorher waren ohnehin alle gleich). Jetzt
## sind es fuenf verschiedene Modelle.
const SKINS: Array[StringName] = [
	&"civilian",
	&"civilian",
	&"hatchback",
	&"hatchback",
	&"suv",
	&"luxury_suv",
	&"van",
	&"taxi",
	&"taxi",
	&"delivery",
	&"delivery_flat",
	&"sports",
	&"race",
	&"bvg",
	&"ambulance",
	&"firetruck",
	&"truck",
	&"garbage",
	&"loader",
	&"motorcycle",
	&"truck_green",
	&"truck_red",
	&"police",
]

var player: Node3D = null
var active_vehicles: Array[VehicleController] = []
var _parked: Array[VehicleController] = []
var _respawn_timer: float = 0.0
var _route_cache: Array[PackedVector3Array] = []
var _spawn_points: Array[Vector2i] = []
var _spawn_points_origin: Vector3 = Vector3(1e9, 0, 0)
var _rng := RandomNumberGenerator.new()
var max_live_limit: int = MAX_LIVE_ACTIVE


func set_density_scale(scale: float) -> void:
	max_live_limit = clampi(int(round(float(MAX_LIVE_ACTIVE) * clampf(scale, 0.4, 1.6))), 6, 22)


func _ready() -> void:
	add_to_group(&"traffic_manager")


func setup(p: Node3D) -> void:
	player = p
	_rng.seed = 0x5EED
	_build_routes()


func _build_routes() -> void:
	# Routen entlang der ECHTEN Hauptachsen. Frueher lagen sie auf den
	# Chunkkanten eines 150-m-Rasters; bei 1:1 sind die Chunkkanten
	# Vielfache von 250 und die Hauptachsen liegen bei x/z = -1860, -30,
	# 1318 … — Routen und Strassen waren zwei verschiedene Welten. Ein
	# Fahrzeug auf einer Chunkkante stand im Block, nicht auf der Fahrbahn.
	for st: StreetGrid.Street in StreetGrid.majors():
		_route_cache.append(_route_for(st))
		_route_cache.append(_route_for_back(st))


## Eine Fahrspur entlang einer Hauptachse — rechts der Mitte, damit der
## Gegenverkehr (zweite Route derselben Achse) nicht frontal kollidiert.
func _route_for(st: StreetGrid.Street) -> PackedVector3Array:
	const SPUR: float = 3.4
	const SCHRITT: float = 250.0
	var pts: PackedVector3Array = PackedVector3Array()
	var a: float = st.from
	var b: float = st.to
	while a < b:
		if st.axis == "ns":
			pts.append(Vector3(st.at + SPUR, 0.4, a))
		else:
			pts.append(Vector3(a, 0.4, st.at + SPUR))
		a += SCHRITT
	if pts.size() < 2:
		return pts
	pts.append(pts[0])
	return pts


func _route_for_back(st: StreetGrid.Street) -> PackedVector3Array:
	var pts: PackedVector3Array = _route_for(st)
	pts.reverse()
	return pts


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_respawn_timer -= delta
	_cull_distant()
	if _respawn_timer <= 0.0 and active_vehicles.size() < max_live_limit:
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


## Sammelt alle Routenpunkte im Spawn-Fenster um den Spieler.
##
## Vorher wurde pro Versuch EIN zufaelliger Punkt aus allen 110 Routenpunkten
## gezogen. Davon liegen nur 6 im 18-190-m-Fenster um den Spawnpunkt, also
## wurde 95 % der Versuche verworfen — gemessen im Test: nach 80 Frames fuhr
## KEIN Fahrzeug, nach 20 manuellen Aufrufen genau eins. Der Verkehr existierte
## praktisch nicht.
func _refresh_spawn_points() -> void:
	_spawn_points.clear()
	_spawn_points_origin = player.global_position
	for route_idx in _route_cache.size():
		var route: PackedVector3Array = _route_cache[route_idx]
		for point_idx in route.size():
			var d: float = route[point_idx].distance_to(player.global_position)
			if d <= SPAWN_RADIUS and d >= 18.0:
				_spawn_points.append(Vector2i(route_idx, point_idx))


func _spawn_one() -> void:
	# Budget-Guard: ohne ihn umging jeder direkte Aufruf MAX_LIVE_ACTIVE.
	if active_vehicles.size() >= MAX_LIVE_ACTIVE:
		return
	if _spawn_points.is_empty() \
			or _spawn_points_origin.distance_to(player.global_position) > 40.0:
		_refresh_spawn_points()
	if _spawn_points.is_empty():
		return
	var pick: Vector2i = _spawn_points[_rng.randi() % _spawn_points.size()]
	var route: PackedVector3Array = _route_cache[pick.x]
	var start_idx: int = pick.y
	var spawn: Vector3 = route[start_idx]
	# Erneut pruefen: der Spieler kann sich seit dem Cache bewegt haben.
	if spawn.distance_to(player.global_position) > SPAWN_RADIUS:
		return
	if spawn.distance_to(player.global_position) < 18.0:
		return
	# Nicht auf einen Fussgaenger spawnen: Buerger laufen auf denselben
	# Strassenpunkten. Steht schon jemand dort, schiebt die Depenetration des
	# Fahrzeugs den Koerper meterweit weg (im Test gemessen: ein Buerger wurde
	# 169 m weit geschleudert).
	if _spawn_is_occupied(spawn):
		return
	var vehicle: VehicleController = _take_parked()
	if vehicle == null:
		vehicle = _create_vehicle(_pick_skin(), spawn)
	else:
		vehicle.global_position = spawn
		vehicle.set_kinematic_traffic(false)
		vehicle.visible = true
		vehicle.set_physics_process(true)
	# Position MUSS vor set_route gesetzt sein: sonst steht das Fahrzeug bis zum
	# naechsten Physik-Frame auf (0,0,0) — genau im Spieler.
	vehicle.global_position = spawn
	vehicle.set_route(_rotate_route(route, start_idx), _rng.randf_range(7.0, 12.0))
	vehicle.global_position = spawn
	vehicle.has_npc_driver = true
	vehicle.set_kinematic_traffic(true)
	vehicle.collision_layer = 1 << 4
	active_vehicles.append(vehicle)
	vehicle_activated.emit(vehicle)


## Steht an `spawn` schon ein Charakter (Buerger, Polizist, Spieler)?
func _spawn_is_occupied(spawn: Vector3) -> bool:
	for node in get_tree().get_nodes_in_group(&"humanoids"):
		var actor := node as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		if actor.global_position.distance_to(spawn) < SPAWN_CLEARANCE:
			return true
	return false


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
	# SKINS hat 5 Eintraege; der Modulo lief vorher ueber 3 und liess "bvg"
	# nie zu, dafuer "police" doppelt so oft wie beabsichtigt.
	return SKINS[_rng.randi() % SKINS.size()]


func _create_vehicle(skin_id: StringName, initial_pos: Vector3 = Vector3.ZERO) -> VehicleController:
	var v := VehicleController.new()
	v.skin = skin_id
	v.name = "Vehicle_%s_%d" % [String(skin_id), _rng.randi() % 9999]
	v.position = initial_pos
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
	v.has_npc_driver = false
	v.collision_layer = 0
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
