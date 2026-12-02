class_name PoliceDirector
extends Node3D
## Fahndungs- & Polizei-KI.
##
## GTA-Regeln, nur guenstiger:
##   * Wanted-Level bestimmt Anzahl aktiver Einheiten (1 Stern = 1 Wagen, 5 = 4 Wagen + 6 Beamte).
##   * Verfolgung laeuft ueber direkte Vektor-Steering-Bewegung plus
##     NavigationAgent3D, sobald ein NavigationMesh vorhanden ist.
##     (Kein NavMesh-Bake im ersten Build -> Fallback: Strassen-Snap-Steering.)
##   * Sichtkontakt-Cooldown: verliert der Spieler die Sicht 18 s lang,
##     sinkt das Wanted-Level.
##   * Ordnungskraefte tragen eine Pistole; ab 4 Sternen Schrotflinte.

signal officer_spawned(officer: Node3D)
signal pursuit_started(level: int)

const RANGER_PER_STAR: Array[int] = [0, 1, 1, 2, 3, 4]
const OFFICERS_PER_STAR: Array[int] = [0, 2, 3, 4, 6, 8]
const SPAWN_DISTANCE: float = 95.0
const CONTACT_COOLDOWN: float = 18.0
const DISMEMBER_CHANCE_PISTOL: float = 0.12
const DISMEMBER_CHANCE_SHOTGUN: float = 0.8

var player: Node3D = null
var officers: Array[HumanoidActor] = []
var police_cars: Array[VehicleController] = []
var contact_timer: float = 0.0
var _spawn_cooldown: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"police_director")


func setup(p: Node3D) -> void:
	player = p
	_rng.seed = 0xC0FFEE
	if GameState.wanted_level_changed.is_connected(_on_wanted_changed) == false:
		GameState.wanted_level_changed.connect(_on_wanted_changed)


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_spawn_cooldown = maxf(_spawn_cooldown - delta, 0.0)
	_prune()
	if GameState.wanted_level == 0:
		return
	_update_contact(delta)
	if _spawn_cooldown <= 0.0:
		_spawn_cooldown = 1.5
		_ensure_strength()
	_tick_officers(delta)
	_tick_cars(delta)


func _prune() -> void:
	var kept: Array[HumanoidActor] = []
	for o in officers:
		if o != null and is_instance_valid(o) and not o.is_dead():
			kept.append(o)
	officers = kept
	var kept_cars: Array[VehicleController] = []
	for c in police_cars:
		if c != null and is_instance_valid(c):
			kept_cars.append(c)
	police_cars = kept_cars


func _update_contact(delta: float) -> void:
	if _has_sight_on_player():
		contact_timer = 0.0
		return
	contact_timer += delta
	if contact_timer > CONTACT_COOLDOWN:
		contact_timer = 0.0
		GameState.set_wanted(maxi(GameState.wanted_level - 1, 0))


func _has_sight_on_player() -> bool:
	if player == null:
		return false
	for o in officers:
		if o == null or not is_instance_valid(o) or o.is_dead():
			continue
		if o.global_position.distance_to(player.global_position) < 45.0:
			return true
	return false


func _ensure_strength() -> void:
	var level: int = GameState.wanted_level
	var target_officers: int = OFFICERS_PER_STAR[level]
	var target_cars: int = RANGER_PER_STAR[level]
	while officers.size() < target_officers:
		_spawn_officer(level)
	while police_cars.size() < target_cars:
		_spawn_car()


func _spawn_point() -> Vector3:
	var angle: float = _rng.randf() * TAU
	var p: Vector3 = player.global_position + Vector3(cos(angle), 0, sin(angle)) * SPAWN_DISTANCE
	return WorldBuilder.nearest_street_point(p) + Vector3(0, 1.0, 0)


func _spawn_officer(level: int) -> void:
	var officer := HumanoidActor.new()
	officer.is_police = true
	officer.max_health = 130.0 + float(level) * 25.0
	officer.health = officer.max_health
	officer.body_tint = Color(0.12, 0.18, 0.30)
	officer.name = "Officer_%d" % (_rng.randi() % 9999)
	# Eigene Gruppe fuer Zeugen-Abfragen (Feuer, HUD): wer in der Naehe ist,
	# ohne durch den Director zu greifen.
	officer.add_to_group(&"police_officers")
	add_child(officer)
	officer.global_position = _spawn_point()
	officers.append(officer)
	officer_spawned.emit(officer)
	if officers.size() == 1:
		pursuit_started.emit(level)
	AudioDirector.play_at(&"siren", officer.global_position, 0.6, 1.0)


func _spawn_car() -> void:
	var car := VehicleController.new()
	car.skin = &"police"
	car.name = "PoliceCar_%d" % (_rng.randi() % 9999)
	car.add_to_group(&"police_cars")
	add_child(car)
	car.global_position = _spawn_point()
	police_cars.append(car)


## Sichtlinie vom Beamten zum Spieler (Wand dazwischen?).
func _clear_line_to_player(from: Vector3) -> bool:
	var space := (Engine.get_main_loop() as SceneTree).root.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		from + Vector3(0, 1.4, 0), player.global_position + Vector3(0, 1.2, 0))
	q.collision_mask = 1 << 0  # nur StaticWorld (Gebaeude/Boden)
	return space.intersect_ray(q).is_empty()


func _tick_officers(_delta: float) -> void:
	for o in officers:
		if o == null or not is_instance_valid(o) or o.is_dead():
			continue
		var to_player: Vector3 = player.global_position - o.global_position
		var dist: float = to_player.length()
		var sees_player: bool = dist < SPAWN_DISTANCE and _clear_line_to_player(o.global_position)
		if dist > 3.0:
			# Frueher setzte die Polizei `o.global_position` direkt — die Beamten
			# glitten mit 7 m/s durch Waende und Gebaeude. Jetzt laufen sie
			# dieselbe Physik wie jeder Buerger.
			var want: Vector3
			if sees_player:
				want = player.global_position
			else:
				# Keine Sichtlinie: der optimalen Route ueber die Strasse folgen
				# statt in die Fassade zu laufen.
				want = WorldBuilder.nearest_street_point(player.global_position, 12.0)
			var move_dir: Vector3 = want - o.global_position
			move_dir.y = 0.0
			if move_dir.length() > 0.5:
				# Beamte sind schneller als Buerger (sonst holen sie nie auf).
				o.set_nav_direction(move_dir.normalized(), 1.55)
			else:
				o.clear_nav_direction()
		# Schuesse: Reichweite 22 m, Feuerrate 1.2 s — nur mit Sichtlinie.
		if sees_player and dist < 22.0 and _rng.randf() < _delta * 0.85:
			var shotgun: bool = GameState.wanted_level >= 4
			player.call("apply_hit", {
				"damage": 14.0 if not shotgun else 34.0,
				"position": player.global_position + Vector3.UP,
				"direction": to_player.normalized(),
				"source": &"police",
				"dismember": false,
			})
			AudioDirector.play_at(&"gunshot_pistol" if not shotgun else &"gunshot_shotgun", o.global_position, 0.7, 1.0)
		# Verletzt der Spieler einen Beamten, eskaliert die Fahndung.
		if not o.damaged.is_connected(_on_officer_damaged):
			o.damaged.connect(_on_officer_damaged)


func _tick_cars(_delta: float) -> void:
	for c in police_cars:
		if c == null or not is_instance_valid(c):
			continue
		var to_player: Vector3 = player.global_position - c.global_position
		if to_player.length() < 4.0:
			continue
		var dir: Vector3 = WorldBuilder.nearest_street_point(c.global_position + to_player.normalized() * 30.0) - c.global_position
		dir.y = 0
		if dir.length() > 0.5:
			c.global_position = c.global_position + dir.normalized() * 14.0 * _delta
			c.look_at(c.global_position + dir.normalized(), Vector3.UP)


func _on_officer_damaged(_amount: float, _source: StringName) -> void:
	GameState.escalate_wanted(1)


func _on_wanted_changed(level: int) -> void:
	if level == 0:
		for o in officers:
			if o != null and is_instance_valid(o) and not o.is_dead():
				o.queue_free()
		officers.clear()
		for c in police_cars:
			if c != null and is_instance_valid(c):
				c.queue_free()
		police_cars.clear()
		contact_timer = 0.0


func officer_count() -> int:
	return officers.size()


func reset() -> void:
	for o in officers:
		if o != null and is_instance_valid(o):
			o.queue_free()
	for c in police_cars:
		if c != null and is_instance_valid(c):
			c.queue_free()
	officers.clear()
	police_cars.clear()
	contact_timer = 0.0
