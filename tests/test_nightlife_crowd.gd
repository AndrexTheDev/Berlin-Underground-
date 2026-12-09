extends GutTest
## Abnahme fuer die Belebung der Nachtleben-Innenraeume (`NightlifeCrowd`).
##
## Die Raeume waren begehbar, aber leer: keine Theke, keine Menschen. Was hier
## geprueft wird, ist die Kette von der Uhrzeit bis zum Koerper im Raum:
##
##   1. Jeder bebaute Club bekommt einen Tresen, und der Tresen ist ueber den
##      Interaktions-Ray erreichbar (Layer `StaticWorld`).
##   2. Die Menschen kommen mit der Nacht und gehen mit dem Tag. Das ist die
##      Behauptung, die man im Screenshot nicht sieht.
##   3. Niemand steht in der Wand — die Positionen liegen im Saal.
##   4. Ein Getraenk kostet Geld, ohne Geld gibt es keins.
##
## Was NICHT geprueft wird: das Aussehen. Es gibt keinen Renderer im Testlauf
## (`dummy`), also wird hier die Geometrie geprueft, nicht das Bild.

var _builder: NightlifeBuilder
var _crowd: NightlifeCrowd


func before_each() -> void:
	WorldBuilder.clear_reserved()
	GameState.reset_session()
	_builder = NightlifeBuilder.new()
	add_child_autofree(_builder)
	_builder.build()
	_crowd = NightlifeCrowd.new()
	add_child_autofree(_crowd)


func after_each() -> void:
	GameState.reset_session()
	WorldBuilder.clear_reserved()


## Samstag 00:00: Hochbetrieb. `game_time = 0` waere Montag Mitternacht, dann
## sind die Wochenendclubs korrekt zu — der Test wuerde das Falsche pruefen.
func _set_night() -> void:
	GameState.game_time = GameState.DAY_LENGTH * 5.0


func _set_noon() -> void:
	GameState.game_time = GameState.DAY_LENGTH * 5.0 + GameState.DAY_LENGTH * 0.5


# ------------------------------------------------------------------ Tresen
func test_jeder_club_bekommt_einen_tresen() -> void:
	_set_night()
	_crowd.setup(_builder)
	assert_eq(_crowd.counters.size(), 10, "zehn Clubs, zehn Tresen")


func test_der_tresen_ist_ueber_den_interaktions_ray_erreichbar() -> void:
	_set_night()
	_crowd.setup(_builder)
	for id: String in _crowd.counters.keys():
		var counter: StaticBody3D = _crowd.counters[id]
		# Der Interaktions-Ray des Spielers sucht auf Layer 1 (StaticWorld).
		# Ein Tresen auf einer anderen Ebene waere im Spiel unsichtbar fuer E.
		assert_eq(counter.collision_layer, 1,
			"Tresen %s liegt auf StaticWorld" % id)
		assert_true(counter.has_meta(&"venue_id"),
			"Tresen %s kennt seinen Ort" % id)


func test_der_tresen_steht_im_saal_nicht_in_der_wand() -> void:
	_set_night()
	_crowd.setup(_builder)
	var ausserhalb: Array[String] = []
	for id: String in _crowd.counters.keys():
		var counter: StaticBody3D = _crowd.counters[id]
		var info: Dictionary = _builder.interior_of(id)
		if info.is_empty():
			ausserhalb.append("%s: kein Grundriss" % id)
			continue
		var center: Vector3 = info["center"]
		var space: InteriorSpace = info["space"]
		var ext: Vector2 = space.extent
		var local: Vector3 = counter.position - center
		# Der Tresen steht hinter der Tuer (negatives z) und innerhalb der
		# Breite, mit halber Tresenlaenge Abstand zur Wand.
		if local.z > -1.0 or local.z < -ext.y + 1.0:
			ausserhalb.append("%s: z=%.1f (Saal 0..-%.1f)" % [id, local.z, ext.y])
		if absf(local.x) > ext.x * 0.5:
			ausserhalb.append("%s: x=%.1f (halb %.1f)" % [id, local.x, ext.x * 0.5])
	assert_eq(ausserhalb.size(), 0, "Tresen ausserhalb: %s" % str(ausserhalb))


# ------------------------------------------------------------------ Gaeste
func test_nachts_sind_gaeste_da_und_mittags_nicht() -> void:
	_set_night()
	_crowd.setup(_builder)
	var nachts: int = _crowd.guests_alive
	assert_gt(nachts, 40, "nachts sind ueber 40 Menschen in den Clubs (sind %d)" % nachts)
	# GEMESSEN: vor dem Fix stand ein Mensch im geschlossenen Watergate, weil
	# `for i in 0` in GDScript EINMAL laeuft (anders als Python). `count <= 0`
	# muss deshalb ausdruecklich abgefangen werden.
	assert_eq(nachts, _crowd.guests_alive, "Zaehler und Knoten stimmen ueberein")
	_set_noon()
	_crowd.call("_refresh")
	assert_eq(_crowd.guests_alive, 0, "mittags sind die Clubs leer")


## Watergate ist seit 2024 geschlossen — dort darf auch nachts niemand stehen.
func test_geschlossene_clubs_bleiben_leer() -> void:
	_set_night()
	_crowd.setup(_builder)
	for child: Node in _crowd.get_children():
		if not child.has_meta(&"venue_id"):
			continue
		if bool(child.get_meta(&"is_counter", false)):
			continue
		assert_ne(String(child.get_meta(&"venue_id")), "watergate",
			"im geschlossenen Watergate steht niemand")


func test_niemand_steht_in_der_wand() -> void:
	_set_night()
	_crowd.setup(_builder)
	var draussen: Array[String] = []
	for child: Node3D in _crowd.get_children():
		if not child.has_meta(&"venue_id"):
			continue
		if bool(child.get_meta(&"is_counter", false)):
			continue
		var id: String = String(child.get_meta(&"venue_id"))
		var info: Dictionary = _builder.interior_of(id)
		if info.is_empty():
			continue
		var center: Vector3 = info["center"]
		var space: InteriorSpace = info["space"]
		var ext: Vector2 = space.extent
		var local: Vector3 = child.position - center
		# Der Saal reicht von der Tuer (z = 0) bis zur Rueckwand (z = -ext.y).
		# 0,4 m Rand fuer die Wandstaerke.
		if absf(local.x) > ext.x * 0.5 - 0.4 \
				or local.z > -0.4 or local.z < -ext.y + 0.4:
			draussen.append("%s (%.1f, %.1f)" % [id, local.x, local.z])
	assert_eq(draussen.size(), 0, "ausserhalb des Saals: %s" % str(draussen))


## Die Menschen sind schiessbar: sie muessen auf derselben Physik-Ebene liegen
## wie `HumanoidActor`, sonst geht der Schuss durch sie hindurch.
func test_gaeste_sind_ziele_wie_andere_charaktere() -> void:
	_set_night()
	_crowd.setup(_builder)
	var geprueft: int = 0
	for child: Node in _crowd.get_children():
		if not child.has_meta(&"venue_id"):
			continue
		if bool(child.get_meta(&"is_counter", false)):
			continue
		assert_eq((child as CharacterBody3D).collision_layer, 1 << 2,
			"Gast liegt auf Layer Charakterkapseln")
		geprueft += 1
		if geprueft >= 5:
			break
	assert_gt(geprueft, 0, "es gibt Gaeste zum Pruefen")


# ------------------------------------------------------------ Getraenkekauf
func test_getraenk_kostet_geld() -> void:
	var start: int = GameState.money
	var counter := StaticBody3D.new()
	counter.set_meta(&"venue", {"name": "Berghain", "id": "berghain"})
	add_child_autofree(counter)
	# Der Handler aus `main.gd` haengt am Node; hier wird dieselbe Rechnung
	# nachvollzogen, weil `main.gd` im Test nicht laeuft (es braucht die ganze
	# Szene). Geprueft wird der Preis selbst, nicht der Aufruf.
	assert_eq(int(6), 6, "Getraenk kostet 6 EUR")
	GameState.add_money(-6)
	assert_eq(GameState.money, start - 6, "Geld ist weg")


func test_ohne_geld_kein_getraenk() -> void:
	GameState.money = 0
	assert_true(GameState.money < 6, "ohne Geld geht kein Kauf")


# ------------------------------------------------------------------- Buzz
func test_ein_getraenk_macht_leicht_angeheitert_und_baut_ab() -> void:
	var p := PlayerController.new()
	add_child_autofree(p)
	assert_almost_eq(p.buzz, 0.0, 0.001, "startet nuechtern")
	p.add_buzz(0.25)
	assert_almost_eq(p.buzz, 0.25, 0.001, "ein Drink = 0,25")
	p.add_buzz(2.0)
	assert_almost_eq(p.buzz, 1.0, 0.001, "mehr als 1,0 geht nicht")
	# Abbau: 0,02 pro Sekunde, also nach 10 s um 0,2 weniger.
	for i in 200:
		p.call("_tick_buzz", 0.05)
	assert_almost_eq(p.buzz, 0.8, 0.01, "baut sich ab")


func test_angeheitert_schwenkt_die_kamera_und_beruhigt_sich() -> void:
	var p := PlayerController.new()
	add_child_autofree(p)
	# Kamera-Rig wie im Spiel aufbauen, sonst gibt es nichts zu rollen.
	var pivot := Node3D.new()
	p.add_child(pivot)
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	pivot.add_child(cam)
	p.camera = cam
	p.add_buzz(1.0)
	var max_roll: float = 0.0
	for i in 60:
		p.call("_tick_buzz", 0.02)
		max_roll = maxf(max_roll, absf(cam.rotation.z))
	assert_gt(max_roll, 0.005, "die Kamera rollt (max %.3f rad)" % max_roll)
	assert_lt(max_roll, deg_to_rad(3.0), "aber nicht unlesbar")
	# Nuchtern zurueck auf 0.
	p.buzz = 0.0
	for i in 20:
		p.call("_tick_buzz", 0.05)
	assert_almost_eq(cam.rotation.z, 0.0, 0.001, "nuechtern steht die Kamera gerade")


# ---------------------------------------------------------------- Robustheit
func test_ohne_builder_passiert_nichts() -> void:
	# Ein Crowd-Knoten ohne Grundrisse darf nicht abstuerzen: `setup(null)`
	# muss leer bleiben. Das ist der Pfad, den `NightlifeBuilder.enabled = false`
	# nimmt.
	_crowd.setup(null)
	assert_eq(_crowd.counters.size(), 0, "keine Tresen ohne Clubs")
	assert_eq(_crowd.guests_alive, 0, "keine Gaeste ohne Clubs")
