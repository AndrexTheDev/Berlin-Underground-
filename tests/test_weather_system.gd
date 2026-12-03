extends GutTest
## Berliner Wetter (Roadmap 3.3) — eigener Code, sieben Addons geprueft und
## verworfen (Lite-Versionen sind Teaser mit Bezahlstufe).

var _weather: WeatherSystem = null


func before_each() -> void:
	_weather = WeatherSystem.new()
	_weather.automatic = false
	add_child_autofree(_weather)
	await get_tree().process_frame


func test_emitter_gebaut() -> void:
	assert_not_null(_weather.get_node_or_null("Rain"), "Regen-Emitter")
	assert_not_null(_weather.get_node_or_null("Snow"), "Schnee-Emitter")
	var rain := _weather.get_node_or_null("Rain") as GPUParticles3D
	assert_gt(rain.amount, 0, "Partikelanzahl gesetzt")
	# `GPUParticles3D` hat kein `mesh`-Property: die Geometrie MUSS in
	# `draw_pass_1` stehen, sonst rendert der Emitter nichts (gemessen:
	# "Invalid assignment of property 'mesh'").
	assert_not_null(rain.draw_pass_1, "Geometrie in draw_pass_1")


func test_trocken_kostet_nichts() -> void:
	# Im trockenen Zustand darf kein Partikel-Emitter sichtbar sein — sonst
	# zahlt man die Partikel dauerhaft fuer nichts.
	_weather.apply_kind("clear", false)
	var rain := _weather.get_node_or_null("Rain") as GPUParticles3D
	var snow := _weather.get_node_or_null("Snow") as GPUParticles3D
	assert_false(rain.visible, "Regen unsichtbar")
	assert_false(rain.emitting, "Regen emittiert nicht")
	assert_false(snow.visible, "Schnee unsichtbar")


func test_zustaende_schalten_sich_aus() -> void:
	var rain := _weather.get_node_or_null("Rain") as GPUParticles3D
	var snow := _weather.get_node_or_null("Snow") as GPUParticles3D
	_weather.apply_kind("rain")
	assert_true(rain.visible, "Regen an")
	assert_false(snow.visible, "Schnee aus")
	_weather.apply_kind("snow")
	assert_false(rain.visible, "Regen aus")
	assert_true(snow.visible, "Schnee an")
	_weather.apply_kind("fog")
	assert_false(rain.visible, "Nebel: kein Regen")
	assert_false(snow.visible, "Nebel: kein Schnee")


func test_sturm_hat_mehr_regen_als_regen() -> void:
	var rain := _weather.get_node_or_null("Rain") as GPUParticles3D
	_weather.apply_kind("rain")
	var normal: float = rain.amount_ratio
	_weather.apply_kind("storm")
	assert_gt(rain.amount_ratio, normal, "Sturm ist dichter als Regen")


func test_deterministisch() -> void:
	# Gleicher Seed -> gleiche Wetterfolge. Damit ist ein Spielstand spaeter
	# auf den Seed reduzierbar und Tests sind reproduzierbar.
	var other := WeatherSystem.new()
	other.automatic = false
	other.seed_value = _weather.seed_value
	add_child_autofree(other)
	var first: Array[String] = []
	for i in 5:
		_weather._roll_next()
		first.append(_weather.kind)
	var second: Array[String] = []
	for i in 5:
		other._roll_next()
		second.append(other.kind)
	assert_eq(first, second, "gleicher Seed, gleiche Folge")


func test_unbekanntes_wetter_wird_abgefangen() -> void:
	_weather.apply_kind("hagelsturm", false)
	assert_eq(_weather.kind, "clear", "unbekannt -> clear statt Absturz")
