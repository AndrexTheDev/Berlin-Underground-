class_name TransitRide
extends Node3D
## Benutzbarer OePNV: ein Zug, in den man einsteigt, der faehrt und aus dem man
## an der naechsten Station aussteigt (Roadmap 3.1, Ausbaustufe).
##
## Vorher war das U-Bahn-Netz reine Kulisse: `TransitNetwork` baute Tunnel,
## Bahnsteige und Schaechte, aber es gab keine einzige Funktion zum Einsteigen
## oder Fahren (`grep -Ei "\bboard|\bride|\bpassenger"` = 0 Treffer). Der
## Spieler konnte eine Treppe hinunterlaufen und stand dann auf einem Bahnsteig
## ohne Zug.
##
## Aufbau, bewusst datengetrieben:
##
##   * Die **Haltestellen** kommen aus `TransitNetwork.platforms` — dieselben
##     Achsen, die schon als Geometrie existieren. Ein Zug haelt folglich genau
##     dort, wo ein Bahnsteig gebaut ist, und nicht an erfundenen Punkten.
##   * Die **Reihenfolge** der Halte ergibt sich aus der Linie (`line`): alle
##     Bahnsteige derselben Linie werden nach ihrer Lage entlang der Achse
##     sortiert. Das ist die einzige Ableitung, die der Datensatz zulaesst —
##     er hat keine Fahrplandaten. Sie ist deshalb als Annahme markiert.
##   * Der **Zug** ist prozedural (Boxen, keine Fremd-Assets) und faehrt
##     kinematisch: `position` wird interpoliert, es gibt keinen RigidBody, den
##     die Kollision der Tunnelwaende zerren koennte.
##
## Warum der Spieler als Kind des Zugs sitzt: die Kamera haengt am Spieler. Wird
## der Spieler zum Kind des Zuges, faehrt die Ansicht mit, ohne dass die Kamera
## in jeder Station neu gesetzt werden muss. Beim Aussteigen wird er wieder ins
## Hauptlevel gehaengt und am Bahnsteig abgesetzt.

## Wird ausgeloest, wenn der Spieler einsteigt.
signal boarded(station: Dictionary)
## Jede Station, an der der Zug haelt.
signal arrived(station: Dictionary)
## Ausgestiegen (freiwillig oder am Ziel).
signal alighted(station: Dictionary)

## Geschwindigkeit im Fahrbetrieb (m/s). Eine echte U-Bahn faehrt 60-80 km/h;
## 13 m/s (47 km/h) ist schnell genug, dass die Fahrt kurz bleibt, und
## langsam genug, dass man die Stationen als Stationen erkennt.
const SPEED: float = 13.0
## Beschleunigung/Bremsen (m/s²). 4,5 m/s² ist eine bequeme U-Bahn-Bremse.
const ACCEL: float = 4.5
## Wartezeit am Bahnsteig (s) — Tueren auf, Tueren zu.
const DWELL: float = 3.0
## Ab diesem Abstand zum Bahnsteigmittelpunkt gilt der Halt als erreicht (m).
const STOP_RADIUS: float = 2.5
## Hoehe der Zugachse ueber dem Bahnsteigboden (m). Der Bahnsteigboden liegt
## auf `depth`, der Wagenkasten soll buendig mit ihm abschliessen.
const CAR_HEIGHT: float = 2.9
## Halbe Wagenbreite und -laenge (m). Berliner Kleinprofil: 2,65 m breit.
const CAR_HALF_WIDTH: float = 1.32
const CAR_HALF_LENGTH: float = 8.0
## Laenge der Fahrgastkabine (m) — der Bereich, in dem der Spieler stehen kann.
const CABIN_LENGTH: float = 14.0

## Alle Haltestellen nach Linie: {line: [station, ...]} in Fahrtrichtung.
var lines: Dictionary = {}
## Die aktuell benutzte Linie ("" = keine).
var current_line: String = ""
## Index des aktuellen Halts in `lines[current_line]`.
var stop_index: int = 0
## Zustaende: "idle" (kein Zug unterwegs), "dwell" (haelt), "moving".
var state: String = "idle"
## Restzeit des Halts (s), nur in "dwell" sinnvoll.
var dwell_left: float = 0.0
## Aktuelle Geschwindigkeit (m/s) — fuer HUD und Tests.
var speed: float = 0.0

## Der Spieler, solange er im Zug sitzt (sonst null).
var rider: Node3D = null
## Wurzel des Wagenmodells (wird je Fahrt neu gebaut).
var _car: Node3D = null
## Zielhalt (Index); -1 = noch nicht gesetzt.
var _target_index: int = -1
## Zurueckgelegte Strecke bis zum naechsten Halt (m).
var _travelled: float = 0.0
## Laenge des aktuellen Abschnitts (m).
var _segment: float = 0.0
## Der Haltepunkt links/rechts der Fahrt (fuer Tests/HUD).
var _from_pos: Vector3 = Vector3.ZERO
var _to_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	set_process(false)


## Baut die Linien aus einem `TransitNetwork`. Gibt die Zahl der Linien zurueck.
## Ohne Netz (0 Bahnsteige) bleibt `lines` leer und `board()` schlaegt fehl —
## das ist der Fall in Tests ohne Welt.
func setup(network: Node) -> int:
	lines.clear()
	if network == null:
		return 0
	# Ein Knoten OHNE `platforms` (Test mit leerem Node) liefert hier `null`,
	# nicht `[]`. Die typisierte Zuweisung warf dann "Trying to assign value of
	# type 'Nil' to a variable of type 'Array'" — der Test hat es gefunden.
	var roh: Variant = network.get("platforms")
	var platforms: Array = roh if roh is Array else []
	for record: Variant in platforms:
		if not record is Dictionary:
			continue
		var station: Dictionary = record
		var line: String = String(station.get("line", ""))
		if line.is_empty():
			continue
		if not lines.has(line):
			lines[line] = []
		(lines[line] as Array).append(station)
	# Sortieren: entlang EINER gemeinsamen Richtung je Linie. Die `axis` der
	# einzelnen Bahnsteige taugt dafuer NICHT — sie kommt je Station aus den
	# beiden Gleispunkten und zeigt mal so, mal so (gemessen: U2-Halte bei
	# -195 und +48 auf derselben Projektion, also unsortiert). Die gemeinsame
	# Richtung ist die Verbindung vom ersten zum entferntesten Halt; das ist
	# die einzige Richtung, die der Datensatz hergibt.
	for line: Variant in lines.keys():
		var stops: Array = lines[line]
		if stops.size() < 2:
			continue
		var first: Vector2 = (stops[0] as Dictionary).get("center", Vector2.ZERO)
		var far: Vector2 = first
		var far_d: float = 0.0
		for station: Dictionary in stops:
			var c: Vector2 = station.get("center", Vector2.ZERO)
			var d: float = c.distance_to(first)
			if d > far_d:
				far_d = d
				far = c
		if far_d < 1.0:
			continue
		var dir: Vector2 = (far - first).normalized()
		stops.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ca: Vector2 = a.get("center", Vector2.ZERO)
			var cb: Vector2 = b.get("center", Vector2.ZERO)
			return ca.dot(dir) < cb.dot(dir))
		# Fahrtrichtung fuer die Geometrie: der Wagen soll laengs der
		# Stationsverbindung stehen, nicht quer.
		for station: Dictionary in stops:
			station["ride_axis"] = dir
	return lines.size()


## Welche Linie haelt an dieser Weltposition? Nimmt die naechste Haltestelle
## innerhalb von `radius` und gibt deren Linie zurueck ("" = keine).
func line_at(pos: Vector3, radius: float = 90.0) -> String:
	var best: String = ""
	var best_d: float = radius
	for line: Variant in lines.keys():
		for station: Dictionary in lines[line]:
			var d: float = _station_position(station).distance_to(pos)
			if d < best_d:
				best_d = d
				best = String(line)
	return best


## Position eines Halts in der Welt: Bahnsteigmitte auf Bahnsteighoehe.
func _station_position(station: Dictionary) -> Vector3:
	var center: Vector2 = station.get("center", Vector2.ZERO)
	var depth: float = float(station.get("depth", 9.0))
	return Vector3(center.x, -depth, center.y)


## Einsteigen. `station` ist der Bahnsteig-Datensatz, an dem der Spieler steht;
## ohne Angabe wird der naechste genommen. Gibt false zurueck, wenn keine Linie
## in Reichweite ist oder schon jemand faehrt.
func board(player: Node3D, station: Dictionary = {}) -> bool:
	if player == null or rider != null:
		return false
	if station.is_empty():
		var line: String = line_at(player.global_position)
		if line.is_empty():
			return false
		station = _nearest_station_on(line, player.global_position)
	if station.is_empty():
		return false
	var line: String = String(station.get("line", ""))
	if not lines.has(line):
		return false
	current_line = line
	stop_index = _index_of(station)
	rider = player
	_build_car()
	# Der Spieler wird Kind des Zuges, damit die Kamera mitfaehrt. Die
	# Weltposition bleibt erhalten (reparent erhaelt `global_position` nur,
	# wenn man sie vorher merkt — `reparent()` in Godot 4 tut das selbst).
	player.reparent(self, true)
	player.set("current_vehicle", self)
	player.velocity = Vector3.ZERO
	state = "dwell"
	dwell_left = DWELL
	_place_at_station(stop_index)
	set_process(true)
	boarded.emit(station)
	return true


## Aussteigen. Setzt den Spieler neben den Wagen auf den Bahnsteig.
func leave(player: Node3D = null) -> void:
	var who: Node3D = rider if player == null else player
	if who == null:
		return
	var station: Dictionary = _station_now()
	who.reparent(get_parent(), true)
	who.set("current_vehicle", null)
	var base: Vector3 = _station_position(station) if not station.is_empty() else global_position
	who.global_position = base + Vector3(0.0, 0.1, 0.0)
	who.velocity = Vector3.ZERO
	rider = null
	state = "idle"
	speed = 0.0
	set_process(false)
	if _car != null:
		_car.queue_free()
		_car = null
	alighted.emit(station)


## Faehrt der Zug gerade?
func is_moving() -> bool:
	return state == "moving"


## Aktueller Halt als Datensatz ({} = keiner).
func _station_now() -> Dictionary:
	if not lines.has(current_line):
		return {}
	var stops: Array = lines[current_line]
	if stop_index < 0 or stop_index >= stops.size():
		return {}
	return stops[stop_index]


func _station_label(st: Dictionary, idx: int) -> String:
	if st.is_empty():
		return "Station"
	var custom: String = String(st.get("name", ""))
	if not custom.is_empty():
		return custom
	var c: Vector2 = st.get("center", Vector2.ZERO)
	var dist: String = "Berlin"
	if GameState.factions != null:
		dist = GameState.factions.district_at(Vector3(c.x, 0.0, c.y)).capitalize()
	return "%s Halt %d" % [dist, maxi(idx + 1, 1)]


func current_station_name() -> String:
	return _station_label(_station_now(), stop_index)


func next_station_name() -> String:
	var stops: Array = lines.get(current_line, [])
	if stops.is_empty():
		return "Endstation"
	var nxt: int = next_stop()
	if nxt < 0 or nxt >= stops.size():
		return "Endstation"
	return _station_label(stops[nxt] as Dictionary, nxt)


func status_line() -> String:
	var l_txt: String = current_line if not current_line.is_empty() else "U-Bahn"
	var cur_n: String = current_station_name()
	var nxt_n: String = next_station_name()
	var st_txt: String = "%.0f km/h" % (speed * 3.6) if state == "moving" else "Halt %.0fs" % maxf(dwell_left, 0.0)
	return "U-Bahn %s: %s -> %s (%s)  [F] Aussteigen" % [l_txt, cur_n, nxt_n, st_txt]


func _nearest_station_on(line: String, pos: Vector3) -> Dictionary:
	if not lines.has(line):
		return {}
	var best: Dictionary = {}
	var best_d: float = INF
	for station: Dictionary in lines[line]:
		var d: float = _station_position(station).distance_to(pos)
		if d < best_d:
			best_d = d
			best = station
	return best


func _index_of(station: Dictionary) -> int:
	if not lines.has(current_line):
		return -1
	var stops: Array = lines[current_line]
	for i: int in range(stops.size()):
		if stops[i] == station:
			return i
	return -1


func _place_at_station(index: int) -> void:
	var stops: Array = lines.get(current_line, [])
	if index < 0 or index >= stops.size():
		return
	var station: Dictionary = stops[index]
	# Der Wagen steht MITTIG auf dem Bahnsteig — ein Versatz wuerde bei 14 m
	# Wagenlaenge den vorderen Teil ueber die Bahnsteigkante schieben.
	# `_station_position()` liefert Bahnsteigmitte auf Bahnsteighoehe (-depth);
	# der Wagenkasten (2,9 m) reicht von dort nach oben, der Bahnsteigboden
	# liegt also unter dem Wagen und man steigt auf gleicher Hoehe ein.
	global_position = _station_position(station)
	# Die Bahnsteigachse zeigt in Fahrtrichtung; der Wagen steht parallel dazu.
	# `axis` ist (x, z) — `atan2(x, z)` ergibt die Godot-Y-Drehung fuer eine
	# Box, deren Laengsachse Z ist.
	var axis: Vector2 = station.get("ride_axis", station.get("axis", Vector2.RIGHT))
	rotation = Vector3(0.0, atan2(axis.x, axis.y), 0.0)


## Naechster Halt in Fahrtrichtung. Am Linienende wird gewendet (die Berliner
## U-Bahn wendet an den Endstationen — ein Einweg-Linienende waere eine
## Sackgasse, aus der der Spieler nicht mehr herauskaeme).
func next_stop() -> int:
	var stops: Array = lines.get(current_line, [])
	if stops.size() < 2:
		return stop_index
	return (stop_index + 1) % stops.size()


## Fahrt zum naechsten Halt starten (vom HUD oder per Taste).
func depart() -> bool:
	if rider == null or state == "moving":
		return false
	var stops: Array = lines.get(current_line, [])
	if stops.size() < 2:
		return false
	_from_pos = global_position
	_target_index = next_stop()
	var target_station: Dictionary = stops[_target_index]
	_to_pos = _station_position(target_station)
	_segment = _from_pos.distance_to(_to_pos)
	_travelled = 0.0
	state = "moving"
	return true


func _process(delta: float) -> void:
	if rider == null:
		return
	match state:
		"dwell":
			dwell_left -= delta
			if dwell_left <= 0.0:
				depart()
		"moving":
			_advance(delta)


## Ein Schritt der Fahrt: erst beschleunigen, dann bremsen, damit der Zug nicht
## ruckartig anhaelt. Die Sollgeschwindigkeit folgt aus dem Restweg:
##   v = min(SPEED, sqrt(2 * ACCEL * restweg))
## Das ist die Bremsformel — bei genug Weg faehrt der Zug voll, am Ende
## bremst er genau so ab, dass er mit 0 am Bahnsteig steht.
func _advance(delta: float) -> void:
	var rest: float = maxf(_segment - _travelled, 0.0)
	var v_max: float = sqrt(2.0 * ACCEL * rest)
	var v_target: float = minf(SPEED, v_max)
	speed = move_toward(speed, v_target, ACCEL * delta)
	_travelled += speed * delta
	if rest <= STOP_RADIUS or _travelled >= _segment:
		speed = 0.0
		global_position = _to_pos
		stop_index = _target_index
		state = "dwell"
		dwell_left = DWELL
		GameState.record_stat("transit_stops_ridden", 1)
		arrived.emit(_station_now())
		return
	var t: float = clampf(_travelled / maxf(_segment, 0.001), 0.0, 1.0)
	global_position = _from_pos.lerp(_to_pos, t)


# --------------------------------------------------------------- Wagenmodell
## Baut den Wagen: Wanne, Dach, Fensterband, Tueren, Frontscheinwerfer.
## Bewusst prozedural (Boxen) — ein Berliner Kleinprofil-Wagen ist eine
## abgerundete Kiste, und ein Fremdmodell waere eine weitere Lizenzfrage.
func _build_car() -> void:
	if _car != null:
		_car.queue_free()
	_car = Node3D.new()
	_car.name = "Car"
	add_child(_car)
	if not _build_train_models():
		var gelb := Color(0.92, 0.75, 0.13)     # BVG-Gelb
		var dunkel := Color(0.10, 0.11, 0.13)
		var glas := Color(0.22, 0.32, 0.38, 0.55)
		_box(_car, Vector3(CAR_HALF_WIDTH * 2, CAR_HEIGHT, CAR_HALF_LENGTH * 2),
			Vector3(0, CAR_HEIGHT * 0.5, 0), gelb)
		_box(_car, Vector3(CAR_HALF_WIDTH * 2.1, 0.18, CAR_HALF_LENGTH * 2.05),
			Vector3(0, CAR_HEIGHT + 0.09, 0), dunkel)
		for side: float in [-1.0, 1.0]:
			_box(_car, Vector3(0.06, 0.85, CABIN_LENGTH),
				Vector3(side * (CAR_HALF_WIDTH + 0.02), CAR_HEIGHT * 0.68, 0), glas)
		for side: float in [-1.0, 1.0]:
			for z: float in [-4.0, 4.0]:
				_box(_car, Vector3(0.05, 1.9, 1.5),
					Vector3(side * (CAR_HALF_WIDTH + 0.03), 0.95, z), dunkel)
	for side: float in [-1.0, 1.0]:
		_box(_car, Vector3(0.5, 0.22, 0.1),
			Vector3(side * 0.8, 0.9, -CAR_HALF_LENGTH - 0.05), Color(1, 0.96, 0.85))
		_box(_car, Vector3(0.4, 0.18, 0.1),
			Vector3(side * 0.8, 0.9, CAR_HALF_LENGTH + 0.05), Color(0.9, 0.2, 0.15))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.93, 0.78)
	light.light_energy = 1.6
	light.omni_range = 18.0
	light.position = Vector3(0, CAR_HEIGHT * 0.9, 0)
	_car.add_child(light)


func _build_train_models() -> bool:
	const PATH_A := "res://assets/vehicles/train/train-electric-city-a.glb"
	const PATH_B := "res://assets/vehicles/train/train-electric-city-b.glb"
	if not ResourceLoader.exists(PATH_A) or not ResourceLoader.exists(PATH_B):
		return false
	var ps_a: PackedScene = load(PATH_A) as PackedScene
	var ps_b: PackedScene = load(PATH_B) as PackedScene
	if ps_a == null or ps_b == null:
		return false
	var slots: Array = [
		[ps_a, Vector3(0.0, 0.0, -4.75), 0.0],
		[ps_b, Vector3(0.0, 0.0, 0.0), 0.0],
		[ps_a, Vector3(0.0, 0.0, 4.75), PI],
	]
	var tex: Texture2D = load("res://assets/vehicles/train/Textures/colormap.png") as Texture2D
	for entry: Array in slots:
		var inst: Node3D = (entry[0] as PackedScene).instantiate() as Node3D
		if inst == null:
			return false
		inst.scale = Vector3(1.28, 1.42, 1.88)
		inst.position = entry[1] as Vector3
		inst.rotation.y = float(entry[2])
		if tex != null:
			for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				if mi.mesh == null:
					continue
				for s in mi.mesh.get_surface_count():
					var mat: Material = mi.get_active_material(s)
					if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture == null:
						var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						dup.albedo_texture = tex
						if dup.normal_texture == null:
							dup.normal_enabled = true
							dup.normal_texture = ProceduralTextures.panel_normal(64)
							dup.normal_scale = 0.24
						mi.set_surface_override_material(s, dup)
		_car.add_child(inst)
	return true


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", size, false, false, true)
	mesh.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = color
	mat.roughness = 0.55
	mat.metallic = 0.1
	mesh.material_override = mat
	parent.add_child(mesh)
