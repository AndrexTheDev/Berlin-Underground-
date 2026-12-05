extends GutTest
## Abnahme fuer den benutzbaren OePNV (`TransitRide`).
##
## Vorher war das U-Bahn-Netz reine Kulisse: `TransitNetwork` baute Tunnel,
## Bahnsteige und Schaechte, aber es gab keine Funktion zum Einsteigen oder
## Fahren. Diese Datei haelt fest, dass:
##   1. die Linien aus den echten Bahnsteigen kommen (keine erfundenen Halte),
##   2. Einsteigen, Fahren und Aussteigen in der richtigen Reihenfolge laufen,
##   3. der Zug am Bahnsteig anhaelt und nicht daran vorbeifaehrt,
##   4. ohne Netz (keine Bahnsteige) nichts kaputtgeht.

const NETWORK_PATH := "res://scripts/world/transit_network.gd"

var _root: Node3D
var _network: Node
var _ride: TransitRide


func before_each() -> void:
	GameState.reset_session()
	_root = Node3D.new()
	add_child_autofree(_root)
	_network = load(NETWORK_PATH).new()
	_network.name = "Transit"
	_network.set("enabled", false)
	_root.add_child(_network)
	# Echte Daten bauen: die Bahnsteige kommen aus `data/transit_stops.json`.
	_network.call("build")


func _make_ride() -> TransitRide:
	_ride = TransitRide.new()
	_root.add_child(_ride)
	_ride.setup(_network)
	return _ride


func _make_player() -> PlayerController:
	var player := PlayerController.new()
	_root.add_child(player)
	player.global_position = Vector3(0, 1, 0)
	return player


# ------------------------------------------------------------------ Aufbau
func test_linien_kommen_aus_den_gebauten_bahnsteigen() -> void:
	_make_ride()
	var platforms: Array = _network.get("platforms")
	if platforms.is_empty():
		pending("Keine Bahnsteige in den Daten — Netz nicht gebaut")
		return
	assert_gt(_ride.lines.size(), 0, "mindestens eine Linie aus den Bahnsteigen")
	# Jeder Halt muss ein echter Bahnsteig sein, kein erfundener Punkt.
	for line: Variant in _ride.lines.keys():
		for station: Dictionary in _ride.lines[line]:
			assert_true(platforms.has(station),
				"Halt der Linie %s ist ein gebauter Bahnsteig" % line)


func test_linien_sind_nach_achse_sortiert() -> void:
	_make_ride()
	for line: Variant in _ride.lines.keys():
		var stops: Array = _ride.lines[line]
		if stops.size() < 2:
			continue
		# Die Reihenfolge muss entlang EINER Richtung monoton sein. Welche das
		# ist, gibt `setup()` als `ride_axis` je Halt mit — die `axis` der
		# einzelnen Bahnsteige taugt nicht, sie zeigt je Station anders.
		var dir: Vector2 = (stops[0] as Dictionary).get("ride_axis", Vector2.RIGHT)
		var last: float = -INF
		for station: Dictionary in stops:
			var projection: float = (station["center"] as Vector2).dot(dir)
			assert_gte(projection, last - 0.001,
				"Halte der Linie %s liegen in Fahrtrichtung" % line)
			last = projection


## Ohne Bahnsteige darf `setup()` nicht abstuerzen und `board()` muss
## ablehnen — der Thin-Repo-Fall ohne `transit_stops.json` ist der Normalfall
## in einem frischen Klon.
func test_ohne_netz_ist_einsteigen_unmoeglich() -> void:
	var leer := Node.new()
	add_child_autofree(leer)
	var ride := TransitRide.new()
	_root.add_child(ride)
	assert_eq(ride.setup(leer), 0, "kein Netz -> keine Linie")
	var player := _make_player()
	assert_false(ride.board(player), "ohne Halt kein Einsteigen")
	assert_null(ride.rider, "niemand sitzt im Zug")


# -------------------------------------------------------------- Einsteigen
func test_einsteigen_setzt_spieler_in_den_zug() -> void:
	var ride := _make_ride()
	if ride.lines.is_empty():
		pending("Keine Bahnsteige — Netz nicht gebaut")
		return
	var line: String = String((ride.lines.keys() as Array)[0])
	var station: Dictionary = (ride.lines[line] as Array)[0]
	var player := _make_player()
	player.global_position = Vector3(
		(station["center"] as Vector2).x, -float(station["depth"]),
		(station["center"] as Vector2).y)
	var ok: bool = ride.board(player, station)
	assert_true(ok, "Einsteigen am Bahnsteig klappt")
	assert_eq(ride.rider, player, "Spieler ist der Fahrgast")
	assert_eq(ride.state, "dwell", "Zug steht am Bahnsteig")
	assert_eq(player.get_parent(), ride, "Spieler faehrt als Kind des Zuges mit")


func test_zweites_einsteigen_wird_abgelehnt() -> void:
	var ride := _make_ride()
	if ride.lines.is_empty():
		pending("Keine Bahnsteige")
		return
	var line: String = String((ride.lines.keys() as Array)[0])
	var station: Dictionary = (ride.lines[line] as Array)[0]
	var a := _make_player()
	assert_true(ride.board(a, station))
	assert_false(ride.board(a, station), "zwei Fahrgaeste gleichzeitig gibt es nicht")


# ------------------------------------------------------------------ Fahren
func test_fahrt_haelt_am_naechsten_bahnsteig() -> void:
	var ride := _make_ride()
	if ride.lines.is_empty():
		pending("Keine Bahnsteige")
		return
	var line: String = ""
	for l: Variant in ride.lines.keys():
		if (ride.lines[l] as Array).size() >= 2:
			line = String(l)
			break
	if line.is_empty():
		pending("Keine Linie mit mindestens zwei Halten")
		return
	var station: Dictionary = (ride.lines[line] as Array)[0]
	var player := _make_player()
	ride.board(player, station)
	assert_true(ride.depart(), "Abfahrt startet")
	assert_eq(ride.state, "moving", "Zug faehrt")
	# Fahrt durchrechnen: bei SPEED 13 m/s und Abschnitten unter 1 km reichen
	# 200 s Simulationszeit sicher. `_process` wird hier direkt gerufen, weil
	# im Test kein echter Frametakt laeuft.
	var restlauf: float = 400.0
	while ride.state == "moving" and restlauf > 0.0:
		ride._process(0.1)
		restlauf -= 0.1
	assert_eq(ride.state, "dwell", "Zug haelt am Zielbahnsteig")
	var ziel: Dictionary = (ride.lines[line] as Array)[ride.stop_index]
	var ziel_pos := Vector3((ziel["center"] as Vector2).x, -float(ziel["depth"]),
		(ziel["center"] as Vector2).y)
	assert_almost_eq(ride.global_position.distance_to(ziel_pos), 0.0, 0.05,
		"Zug steht GENAU am Bahnsteig, nicht davor")


func test_fahrt_zaehlt_als_station_fuer_missionen() -> void:
	var ride := _make_ride()
	if ride.lines.is_empty():
		pending("Keine Bahnsteige")
		return
	var line: String = String((ride.lines.keys() as Array)[0])
	if (ride.lines[line] as Array).size() < 2:
		pending("Linie hat nur einen Halt")
		return
	var player := _make_player()
	ride.board(player, (ride.lines[line] as Array)[0])
	var angekommen: Array = []
	ride.arrived.connect(func(s: Dictionary) -> void: angekommen.append(s))
	ride.depart()
	var restlauf: float = 400.0
	while ride.state == "moving" and restlauf > 0.0:
		ride._process(0.1)
		restlauf -= 0.1
	assert_eq(angekommen.size(), 1, "genau eine Ankunft gemeldet")


func test_am_linienende_wird_gewendet() -> void:
	var ride := _make_ride()
	var line: String = ""
	for l: Variant in ride.lines.keys():
		if (ride.lines[l] as Array).size() >= 2:
			line = String(l)
			break
	if line.is_empty():
		pending("Keine Linie mit zwei Halten")
		return
	ride.current_line = line
	ride.stop_index = (ride.lines[line] as Array).size() - 1
	assert_eq(ride.next_stop(), 0,
		"am letzten Halt geht es zurueck zum ersten (keine Sackgasse)")


# ---------------------------------------------------------------- Aussteigen
func test_aussteigen_setzt_spieler_auf_den_bahnsteig() -> void:
	var ride := _make_ride()
	if ride.lines.is_empty():
		pending("Keine Bahnsteige")
		return
	var line: String = String((ride.lines.keys() as Array)[0])
	var station: Dictionary = (ride.lines[line] as Array)[0]
	var player := _make_player()
	ride.board(player, station)
	ride.leave(player)
	assert_null(ride.rider, "kein Fahrgast mehr")
	assert_eq(ride.state, "idle", "Zug steht")
	assert_eq(player.get_parent(), _root, "Spieler haengt wieder in der Welt")
	assert_null(player.get("current_vehicle"), "Spieler gilt nicht mehr als im Fahrzeug")
	var erwartet := Vector3((station["center"] as Vector2).x,
		-float(station["depth"]) + 0.1, (station["center"] as Vector2).y)
	assert_almost_eq(player.global_position.distance_to(erwartet), 0.0, 0.3,
		"Spieler steht am Bahnsteig")


func test_linie_an_position_findet_die_richtige() -> void:
	var ride := _make_ride()
	if ride.lines.is_empty():
		pending("Keine Bahnsteige")
		return
	var line: String = String((ride.lines.keys() as Array)[0])
	var station: Dictionary = (ride.lines[line] as Array)[0]
	var pos := Vector3((station["center"] as Vector2).x, -float(station["depth"]),
		(station["center"] as Vector2).y)
	assert_eq(ride.line_at(pos), line, "Linie am Bahnsteig erkannt")
	# Weit draussen: keine Linie.
	assert_eq(ride.line_at(Vector3(5000, 0, 5000), 50.0), "",
		"ohne Halt in Reichweite keine Linie")
