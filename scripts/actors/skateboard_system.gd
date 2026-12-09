class_name SkateboardSystem
extends Node3D
## Postal-2-Mechanik "Skateboard" inkl. Anhaengen an fahrende Autos (Skit).
##
## Warum ein eigener Zustand und nicht noch ein `if`:
## `PlayerController._physics_process()` hat schon drei Faelle (zu Fuss, im
## Fahrzeug, tot). Ein vierter als weiteres `if` macht die Funktion
## unwartbar — deshalb ist das Board ein eigener Knoten mit eigenem Zustand:
##
##   OFF      — Board liegt in der Welt (RigidBody), Spieler steht daneben.
##   RIDING   — Spieler steht auf dem Board: hoehere Grundgeschwindigkeit und
##              groessere Traegheit (Kurvenradius), Bremsen per Taste.
##   TOWED    — am Heck eines fahrenden Autos: Position folgt per FEDERKRAFT
##              (wie `GravityCarryComponent`), niemals per Teleport.
##
## Skit-Mechanik: in der Naehe eines fahrenden Fahrzeugs (Layer 5) Taste halten
## -> das Board haengt sich ans Heck (~2,2 m dahinter) und der Spieler wird
## mitgezogen. Bei einer Kollision mit 30 % der Zuggeschwindigkeit ist man
## abgehaengt (Ragdoll ueber die vorhandene `HumanoidActor`-Kette, ohne Tod).
## Anhaengen an ein Polizeiauto = Straftat (+1 Stern).
##
## Kein neues Asset: das Board ist eine flache Box mit vier Rollen (Basis
## MeshInstance3D), die Feder ist derselbe PD-Regler wie beim Tragen.

signal board_mounted
signal board_dismounted
signal tow_started(vehicle: Node3D)
signal tow_ended(crashed: bool)

enum State { OFF, RIDING, TOWED }

## Grundgeschwindigkeit auf dem Board relativ zur Fussgeschwindigkeit.
const SPEED_FACTOR: float = 1.8
## Auf dem Board ist man traeger: weniger Luftkontrolle, laengere Beschleunigung.
const RIDE_ACCEL_FACTOR: float = 0.55
## Ab dieser Entfernung zum Heck wird angehaengt.
const HOOK_MAX_DISTANCE: float = 3.2
## Soll-Abstand hinter dem Heck beim Ziehen.
const TOW_DISTANCE: float = 2.2
## Federparameter (PD): weich genug, dass es nach Abschleppen aussieht, straff
## genug, dass der Spieler nicht durch die Wand gezogen wird.
const SPRING_STIFFNESS: float = 9.0
const SPRING_DAMPING: float = 4.2
const MAX_TOW_ACCEL: float = 42.0
## Ab diesem Tempo gilt ein Fahrzeug als "faehrt" (m/s).
const MIN_TOW_SPEED: float = 1.2
## Absturz: ab dieser Kollisionsgeschwindigkeit ist man abgehaengt.
const CRASH_SPEED: float = 7.0
## Reissleine: ab dieser Entfernung zum Heck ist man abgehaengt (das Auto ist
## zu schnell weggezogen). Ohne Grenze wuerde man quer durch die Stadt fliegen.
const TOW_BREAK_DISTANCE: float = 7.0
## Man wird hoechstens so viel schneller als das ziehende Fahrzeug (m/s).
const TOW_SPEED_MARGIN: float = 2.0
## Schonfrist nach dem Anhaengen, in der die Reissleine nicht greift (s).
const TOW_GRACE_TIME: float = 1.5

var player: Node3D = null
var state: State = State.OFF
var board: RigidBody3D = null
var towed_vehicle: Node3D = null
## Fuer Tests/HUD lesbar.
var top_speed_reached: float = 0.0

var _ride_speed: float = 0.0
var _was_riding: bool = false
var _crash_cooldown: float = 0.0
var _roll_sound_t: float = 0.0
var _board_visual: Node3D = null
## Sekunden seit dem Anhaengen. Die Reissleine greift erst danach: beim
## Anfahren holt die Feder den Spieler erst ein und das Auto zieht weg
## (gemessen: Seil riss nach 0,4 s, das Anhaengen hielt nie).
var _towed_time: float = 0.0


func setup(p: Node3D) -> void:
	player = p
	_spawn_board()


## Echtes 3D-Modell (Kenney „Mini Skate", CC0, `assets/vehicles/skate/`)
## mit prozeduralem Rueckfall fuer das Thin-Repo.
const SKATEBOARD_MODELL: String = "res://assets/vehicles/skate/skateboard.glb"


## Board in der Welt abstellen (RigidBody3D, damit es physikalisch liegt).
func _spawn_board() -> void:
	board = RigidBody3D.new()
	board.name = "Skateboard"
	board.mass = 3.2
	board.collision_layer = 1 << 1
	board.collision_mask = (1 << 0) | (1 << 1) | (1 << 4)
	board.freeze = true
	board.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	var geladen: bool = false
	if ResourceLoader.exists(SKATEBOARD_MODELL):
		var ps: PackedScene = load(SKATEBOARD_MODELL) as PackedScene
		if ps != null:
			var modell: Node3D = ps.instantiate() as Node3D
			if modell != null:
				modell.name = "Modell"
				# Die GLB hat ihre Rollenunterkante bei y = 0; die Kollisionsbox
				# ist 0,10 m hoch und steht auf `ground_y + 0,05` -> Versatz -0,05
				# setzt die Rollen exakt auf den Asphalt.
				modell.position = Vector3(0.0, -0.05, 0.0)
				modell.scale = Vector3.ONE * 1.1
				board.add_child(modell)
				_board_visual = modell
				geladen = true
	if not geladen:
		var fb_board: Node3D = SharedMaterials.instantiate_glb(
			"res://assets/models/generated/props/skateboard_fallback.glb")
		if fb_board != null:
			fb_board.name = "Modell"
			fb_board.position = Vector3(0.0, -0.05, 0.0)
			board.add_child(fb_board)
			_board_visual = fb_board
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.26, 0.10, 0.80)
	cs.shape = shape
	board.add_child(cs)
	add_child(board)


func _ready() -> void:
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_crash_cooldown = maxf(_crash_cooldown - delta, 0.0)
	# Historie JEDEN Frame fuellen, in JEDEM Zustand: `_is_really_moving()`
	# braucht Proben (sonst meldet der erste Aufruf beim Anhaengen immer
	# "steht"), und der Geschwindigkeitsdeckel beim Ziehen braucht sie ebenfalls
	# — ohne Proben im Zustand TOWED blieb die gemessene Fahrzeuggeschwindigkeit
	# auf dem alten Wert stehen und der Deckel bremste den Spieler aus (gemessen:
	# 6,5 statt 9 m/s, Abstand wuchs auf 6 m).
	_sample_vehicles()
	match state:
		State.RIDING:
			_tick_riding(delta)
		State.TOWED:
			_tick_towed(delta)
		State.OFF:
			pass


# ------------------------------------------------------------------ Besteigen
## Board besteigen (Taste). Setzt voraus, dass der Spieler daneben steht.
func mount() -> bool:
	if state != State.OFF or board == null or player == null:
		return false
	if board.global_position.distance_to(player.global_position) > 2.5:
		return false
	state = State.RIDING
	_was_riding = true
	# Board wird kinematisch mit dem Spieler gefuehrt: ein RigidBody unter den
	# Fuessen wuerde die CharacterBody-Kollision stoeren.
	board.freeze = true
	board.collision_layer = 0
	board.collision_mask = 0
	AudioDirector.play_at(&"skateboard_ollie", board.global_position, 0.55, 1.05)
	board_mounted.emit()
	return true


## Absteigen. Board bleibt an der Stelle liegen, wo man absteigt.
func dismount() -> void:
	if state == State.OFF:
		return
	var was_towed: bool = state == State.TOWED
	if was_towed:
		_release_tow(false)
	state = State.OFF
	_was_riding = false
	if board != null:
		board.freeze = false
		board.collision_layer = 1 << 1
		board.collision_mask = (1 << 0) | (1 << 1) | (1 << 4)
		board.angular_velocity = Vector3.ZERO
		board.linear_velocity = Vector3.ZERO
	board_dismounted.emit()


# ------------------------------------------------------------------ Fahren
## Bodenhoehe unter einer Position (Raycast nach unten). Faellt auf die
## Spielerhoehe zurueck, wenn nichts getroffen wird (in der Luft).
func _ground_height_under(pos: Vector3) -> float:
	if player == null or not player.is_inside_tree():
		return pos.y
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var from: Vector3 = pos + Vector3(0, 0.6, 0)
	var params := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 2.0)
	params.collision_mask = 1 << 0
	var body := player as CollisionObject3D
	if body != null:
		params.exclude = [body.get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	if hit.is_empty():
		return pos.y
	return (hit["position"] as Vector3).y


func _tick_riding(delta: float) -> void:
	if board == null or player == null:
		return
	# Board unter den Fuessen: Position folgt dem Spieler, Ausrichtung der Blickachse.
	# Das Deck liegt UNTER den Fuessen. Der CharacterBody-Ursprung ist die
	# Fusssohle; die Kollisionskapsel reicht von y=0 (Fuss) bis 1,8 m. Das Board
	# steht auf dem Boden direkt unter dem Spieler, NICHT auf seiner Hoehe —
	# sonst schwebt es 5 cm ueber dem Buergersteig.
	var ground_y: float = _ground_height_under(player.global_position)
	board.global_position = Vector3(player.global_position.x, ground_y + 0.05, player.global_position.z)
	var fwd: Vector3 = -player.global_transform.basis.z
	var prev_yaw: float = board.rotation.y
	board.global_transform.basis = Basis.looking_at(fwd, Vector3.UP)
	var carve_rate: float = wrapf(board.rotation.y - prev_yaw, -PI, PI) / maxf(delta, 0.016)
	if _board_visual != null and is_instance_valid(_board_visual):
		_board_visual.rotation.z = lerpf(_board_visual.rotation.z, clampf(-carve_rate * 0.06, -0.18, 0.18), clampf(delta * 10.0, 0.0, 1.0))
		_board_visual.rotation.x = lerpf(_board_visual.rotation.x, -0.08 if not (player as CharacterBody3D).is_on_floor() else 0.0, clampf(delta * 10.0, 0.0, 1.0))
	# Geschwindigkeit messen (fuer HUD/Bremse/Tests).
	_ride_speed = ((player as CharacterBody3D).velocity * Vector3(1, 0, 1)).length()
	top_speed_reached = maxf(top_speed_reached, _ride_speed)
	_roll_sound_t -= delta
	if _ride_speed > 2.2 and _roll_sound_t <= 0.0:
		_roll_sound_t = 0.28
		AudioDirector.play_at(&"skateboard_roll", player.global_position,
			clampf(_ride_speed / 12.0, 0.15, 0.48), randf_range(0.92, 1.12))


## Geschwindigkeitsfaktor fuer den Spieler (auf dem Board schneller).
func speed_factor() -> float:
	if state == State.OFF:
		return 1.0
	if state == State.TOWED:
		return 1.0  # gezogen wird per Feder, nicht per Eigenantrieb
	return SPEED_FACTOR


## Beschleunigungsfaktor: auf dem Board traeger (groesserer Kurvenradius).
func accel_factor() -> float:
	if state != State.RIDING:
		return 1.0
	return RIDE_ACCEL_FACTOR


# ------------------------------------------------------------------ Anhaengen
## Sucht in der Naehe des Boards ein fahrendes Fahrzeug und haengt sich an.
func try_attach() -> bool:
	if state != State.RIDING or board == null:
		return false
	var vehicle: Node3D = _nearest_moving_vehicle()
	if vehicle == null:
		return false
	towed_vehicle = vehicle
	state = State.TOWED
	_towed_time = 0.0
	AudioDirector.play_at(&"metal", board.global_position, 0.5, 1.3)
	# Anhaengen an ein Polizeiauto ist eine Straftat.
	if _is_police_vehicle(vehicle):
		GameState.escalate_wanted(1)
	tow_started.emit(vehicle)
	return true


## Loest das Anhaengen. `crashed` unterscheidet freiwilliges Loesen von einem
## Sturz durch Kollision.
func _release_tow(crashed: bool) -> void:
	var vehicle: Node3D = towed_vehicle
	towed_vehicle = null
	if state == State.TOWED:
		state = State.RIDING
	if vehicle != null and is_instance_valid(vehicle) and vehicle.has_method("release_towed_board"):
		vehicle.call("release_towed_board")
	tow_ended.emit(crashed)


## Freiwillig loesen (Taste loslassen / erneut druecken).
func detach() -> void:
	if state != State.TOWED:
		return
	_release_tow(false)


func _tick_towed(delta: float) -> void:
	_towed_time += delta
	if towed_vehicle == null or not is_instance_valid(towed_vehicle):
		_release_tow(false)
		return
	if player == null or not is_instance_valid(player):
		_release_tow(false)
		return
	var body_pre := player as CharacterBody3D
	# Absturz ZUERST pruefen, mit den Kollisionen des letzten Frames: faellt man
	# an der Wand ab, reisst naemlich im selben Frame auch die Reissleine (das
	# Auto zieht weiter) und der Sturz wuerde als "freiwillig geloest" gemeldet.
	if _crash_cooldown <= 0.0 and _hit_a_wall(body_pre):
		_crash_cooldown = 1.0
		_release_tow(true)
		return
	var hook: Vector3
	if towed_vehicle.has_method("get_tow_hook"):
		hook = towed_vehicle.call("get_tow_hook") as Vector3
	else:
		hook = towed_vehicle.global_position + Vector3(0, 0.5, 0)
	var to_target: Vector3 = _tow_target_point(towed_vehicle) - player.global_position
	to_target.y = 0.0
	# Reissleine: gemessen wird die Abweichung vom SOLLPUNKT, nicht die Distanz
	# zum Heck. Das Heck liegt je nach Fahrzeug 0,6-2,8 m hinter dem Ursprung —
	# eine Heck-Distanz-Grenze riss das Seil beim Anfahren sofort (gemessen:
	# Abbruch nach 0,1 s bei nur 4,4 m Heckabstand).
	if _towed_time > TOW_GRACE_TIME and to_target.length() > TOW_BREAK_DISTANCE:
		_release_tow(false)
		return
	var body := player as CharacterBody3D
	# Federkraft wie beim Tragen: Zielgeschwindigkeit aus der Luecke, dann
	# PD-Regler. Das ist ABSICHTLICH keine Positionssetzung — der Spieler wird
	# gezogen und kann dabei gegen Waende laufen.
	var desired: Vector3 = to_target * SPRING_STIFFNESS
	var current: Vector3 = Vector3(body.velocity.x, 0.0, body.velocity.z)
	var accel: Vector3 = (desired - current) * SPRING_DAMPING
	accel = accel.limit_length(MAX_TOW_ACCEL)
	body.velocity += accel * delta
	# Deckel: schneller als das ziehende Fahrzeug wird man nicht. Ohne diesen
	# Deckel schiesst die Feder den Spieler beim Anfahren ueber das Auto hinaus
	# (gemessen: 30 m Abstand nach 3 s, Seil riss nach 0,1 s) und er wird
	# quer durch die Stadt geschleift.
	var vehicle_speed: float = _vehicle_speed(towed_vehicle)
	if vehicle_speed > 0.1:
		var cap: float = vehicle_speed + TOW_SPEED_MARGIN
		var hvel: Vector3 = Vector3(body.velocity.x, 0.0, body.velocity.z)
		if hvel.length() > cap:
			hvel = hvel.normalized() * cap
			body.velocity.x = hvel.x
			body.velocity.z = hvel.z

	# `move_and_slide` selbst aufrufen: der Spieler ueberspringt seinen eigenen
	# Schritt, solange er gezogen wird (`is_towed()`), sonst ginge die Bewegung
	# verloren bzw. wuerde doppelt ausgefuehrt.
	body.move_and_slide()
	var after_speed: float = Vector3(body.velocity.x, 0.0, body.velocity.z).length()
	top_speed_reached = maxf(top_speed_reached, after_speed)
	if board != null:
		var gy: float = _ground_height_under(player.global_position)
		board.global_position = Vector3(player.global_position.x, gy + 0.05, player.global_position.z)
		board.global_transform.basis = Basis.looking_at(-body.velocity.normalized() if after_speed > 0.5 else -player.global_transform.basis.z, Vector3.UP)

## Steht der Spieler gerade an einer senkrechten Wand? `move_and_slide()` legt
## die Kollisionen des letzten Schritts ab.
func _hit_a_wall(body: CharacterBody3D) -> bool:
	if body == null or top_speed_reached < CRASH_SPEED * 0.6:
		return false
	for i in body.get_slide_collision_count():
		var col: KinematicCollision3D = body.get_slide_collision(i)
		var other: Object = col.get_collider()
		if other == null or other == towed_vehicle:
			continue
		if absf(col.get_normal().y) < 0.6 and other is StaticBody3D:
			return true
	return false


## Naechstes fahrendes Fahrzeug in Reichweite (Layer 5, echte Physik).
func _nearest_moving_vehicle() -> Node3D:
	var best: Node3D = null
	var best_dist: float = HOOK_MAX_DISTANCE
	for node in get_tree().get_nodes_in_group(&"vehicles"):
		if not is_instance_valid(node):
			continue
		var v := node as Node3D
		if v == null or v == towed_vehicle:
			continue
		# "Faehrt" wird an der TATSAECHLICHEN Bewegung gemessen, nicht an
		# `get_speed_mps()`: ein kinematisch verschobenes oder im Test per
		# `global_position` bewegtes Fahrzeug hat keine RigidBody-Geschwindigkeit.
		# Gemessen war genau das der Grund, warum das Anhaengen nie klappte.
		if not _is_really_moving(v):
			continue
		# Gemessen wird die NAECHSTE Stelle des Fahrzeugs (Heck ODER Ursprung):
		# ein 4,35 m langes Auto hat sein Heck 2,78 m hinter dem Ursprung, ein
		# zu strenger Heck-Abstand verhinderte das Anhaengen (gemessen 6,45 m
		# Heckabstand bei 3,7 m Fahrzeugabstand).
		# Reichweite gemessen am naechsten Punkt des Fahrzeugs (Heck ODER
		# Ursprung). Der SOLLPUNKT waere zu streng: er liegt weitere 2,2 m hinter
		# dem Heck (gemessen 10,2 m statt 3,2 m Reichweite — Anhaengen klappte
		# damit nie).
		var anchor: Vector3 = v.global_position
		if v.has_method("get_tow_hook"):
			var hook: Vector3 = v.call("get_tow_hook") as Vector3
			if hook.distance_to(player.global_position) < anchor.distance_to(player.global_position):
				anchor = hook
		var d: float = anchor.distance_to(player.global_position)
		if d < best_dist:
			best_dist = d
			best = v
	return best


## Probt die Positionen aller Fahrzeuge fuer die Bewegungsmessung.
func _sample_vehicles() -> void:
	for node in get_tree().get_nodes_in_group(&"vehicles"):
		if is_instance_valid(node):
			_is_really_moving(node as Node3D)


## Geschwindigkeit des ziehenden Fahrzeugs in m/s (gemessen, nicht aus dem
## RigidBody gelesen — kinematischer Verkehr hat keine lineare Geschwindigkeit).
func _vehicle_speed(v: Node3D) -> float:
	if v == null or not is_instance_valid(v):
		return 0.0
	# Fahrzeuggeschwindigkeit = Bewegung des Fahrzeugs. Gemessen ueber die
	# Positionshistorie UND die RigidBody-Geschwindigkeit; die Historie der
	# letzten Frames ist der zuverlaessigere Wert bei kinematischem Verkehr.
	var measured: float = 0.0
	var h: Variant = _vehicle_hist.get(v.get_instance_id())
	if h != null:
		measured = float((h as Dictionary).get("speed", 0.0))
	return maxf(measured, _phys_speed(v))


## Punkt, an dem das Board beim Ziehen haengen soll: TOW_DISTANCE hinter dem
## Heck, auf Bodenhoehe des Heckpunkts.
func _tow_target_point(v: Node3D) -> Vector3:
	if v == null or not is_instance_valid(v):
		return Vector3.ZERO
	var hook: Vector3 = v.global_position
	if v.has_method("get_tow_hook"):
		hook = v.call("get_tow_hook") as Vector3
	# Ruhelage: hinter dem Heck, entgegen der Fahrtrichtung des Fahrzeugs.
	var back: Vector3 = (hook - v.global_position)
	back.y = 0.0
	if back.length() < 0.05:
		back = v.global_transform.basis.z * -1.0
	back = back.normalized()
	return hook + back * TOW_DISTANCE


func _phys_speed(v: Node3D) -> float:
	if v.has_method("get_speed_mps"):
		return float(v.call("get_speed_mps"))
	return 0.0


## Positionshistorie je Fahrzeug. `get_speed_mps()` ist bei kinematischem
## Verkehr und bei im Test geschobenen Koerpern 0 — gemessen war genau das der
## Grund, warum das Anhaengen nie klappte. Deshalb wird die TATSAECHLICHE
## Bewegung ueber die letzten Frames gemessen.
var _vehicle_hist: Dictionary = {}


func _is_really_moving(v: Node3D) -> bool:
	if v == null or not is_instance_valid(v):
		return false
	var key: int = v.get_instance_id()
	# Zeitbasis ist die PHYSIK-Zeit, nicht die Wanduhr: in Tests laufen die
	# Frames ohne Echtzeit (gemessen meldete die Wanduhr bei synchron gefahrenem
	# Auto Werte wie 0,03 oder 12000 m/s, je nach Rechenlast).
	var now: float = float(Engine.get_physics_frames()) / maxf(
		float(Engine.physics_ticks_per_second), 1.0)
	var hist: Variant = _vehicle_hist.get(key)
	if hist == null:
		_vehicle_hist[key] = {"samples": [{"t": now, "pos": v.global_position}], "speed": 0.0}
		return false
	var h: Dictionary = hist
	var samples: Array = h["samples"]
	# Geschwindigkeit ueber ein FENSTER von ~2 Frames messen, nicht ueber den
	# letzten einzelnen Schritt: ein Fahrzeug, das nur jeden zweiten Frame
	# bewegt wird (kinematischer Verkehr/Test), liefert im Einzelschritt sonst
	# abwechselnd 9 m/s und 0 m/s — gemessen scheiterte das Anhaengen an genau
	# diesen Null-Frames.
	var measured: float = float(h.get("speed", 0.0))
	var newest: Dictionary = {"t": now, "pos": v.global_position}
	for i in range(samples.size() - 1, -1, -1):
		var older: Dictionary = samples[i]
		var span: float = now - float(older["t"])
		if span >= 0.02:
			measured = (newest["pos"] as Vector3).distance_to(older["pos"] as Vector3) / span
			break
	samples.append(newest)
	while samples.size() > 8:
		samples.pop_front()
	h["speed"] = measured
	if v.has_method("get_speed_mps"):
		measured = maxf(measured, float(v.call("get_speed_mps")))
	return measured >= MIN_TOW_SPEED


func _is_police_vehicle(vehicle: Node3D) -> bool:
	return String(vehicle.get("skin")) == "police"


# ------------------------------------------------------------------ Zustand
func is_riding() -> bool:
	return state == State.RIDING


func is_towed() -> bool:
	return state == State.TOWED


func get_state_name() -> String:
	match state:
		State.RIDING:
			return "RIDING"
		State.TOWED:
			return "TOWED"
		_:
			return "OFF"


func reset() -> void:
	if state != State.OFF:
		dismount()


func stow_for_vehicle(in_vehicle: bool) -> void:
	if board == null or not is_instance_valid(board):
		return
	if in_vehicle:
		if state != State.OFF:
			dismount()
		board.visible = false
		board.freeze = true
		board.collision_layer = 0
		board.collision_mask = 0
	else:
		board.visible = true
		board.freeze = true
		board.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		board.collision_layer = 1 << 1
		board.collision_mask = (1 << 0) | (1 << 1) | (1 << 4)
		if player != null and is_instance_valid(player):
			board.global_position = player.global_position + Vector3(0.8, 0.05, 0.0)
	towed_vehicle = null
	state = State.OFF
	_ride_speed = 0.0
	top_speed_reached = 0.0
	_crash_cooldown = 0.0
