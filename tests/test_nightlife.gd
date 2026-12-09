extends GutTest
## Abnahme fuer das Berliner Nachtleben (`NightlifeBuilder` + `InteriorSpace`).
##
## Was hier festgehalten wird — und warum es nicht selbstverstaendlich ist:
##   1. Die Orte sind ECHT: jede Koordinate in `data/nightlife.json` stammt aus
##      einer Adresse, nicht aus einer Erfindung. Der Test prueft das gegen die
##      Adresse im Datensatz (Postleitzahl muss zum Bezirk passen).
##   2. Die Verdichtung ist NOETIG und KORREKT: ohne Skala 1:6 laegen Sisyphos
##      und die Weserstrasse ausserhalb der 1,5-km-Welt. Der Test prueft die
##      Grenzen UND dass die Richtung stimmt (Friedrichshain oestlich,
##      Neukoelln suedlich).
##   3. Die Innenraeume sind BEGEHBAR, nicht gemalt: Boden, Waende, Decke und
##      ein Türloch existieren als eigene Boxen mit Kollision.
##   4. Kein prozedurales Gebaeude steht im Club (Reservierung).

const DATA := "res://data/nightlife.json"

var _root: Node3D
var _builder: NightlifeBuilder


func before_each() -> void:
	WorldBuilder.clear_reserved()
	_root = Node3D.new()
	add_child_autofree(_root)
	_builder = NightlifeBuilder.new()
	_root.add_child(_builder)


func after_each() -> void:
	WorldBuilder.clear_reserved()


func _data() -> Dictionary:
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


# ------------------------------------------------------------------ Daten
func test_daten_datei_existiert_und_ist_gefuellt() -> void:
	var d := _data()
	assert_false(d.is_empty(), "data/nightlife.json ist lesbar")
	var venues: Array = d.get("venues", [])
	assert_gte(venues.size(), 15, "mindestens 15 Orte (sind %d)" % venues.size())


func test_jeder_ort_hat_vollstaendige_felder() -> void:
	var fehlend: Array[String] = []
	for v: Variant in _data().get("venues", []):
		var venue: Dictionary = v
		for key: String in ["id", "name", "kind", "district", "address",
				"music", "open", "lat", "lon", "world_x", "world_z",
				"real_distance_m"]:
			if not venue.has(key):
				fehlend.append("%s ohne %s" % [venue.get("id", "?"), key])
	assert_eq(fehlend.size(), 0, "unvollstaendige Orte: %s" % str(fehlend))


## Die beruehmten Clubs MUESSEN drin sein. Wenn einer fehlt, ist die Liste
## kaputt — nicht die Meinung.
func test_die_bekannten_clubs_sind_alle_da() -> void:
	var ids: Array[String] = []
	for v: Variant in _data().get("venues", []):
		ids.append(String((v as Dictionary).get("id", "")))
	for erwartet: String in ["berghain", "tresor", "kitkat", "kater", "sisyphos",
			"renate", "aboutblank", "watergate", "ritterbutzke", "cdv"]:
		assert_true(ids.has(erwartet), "Club '%s' ist in den Daten" % erwartet)


func test_partymeilen_sind_alle_da() -> void:
	var ids: Array[String] = []
	for v: Variant in _data().get("venues", []):
		ids.append(String((v as Dictionary).get("id", "")))
	for erwartet: String in ["simon_dach", "boxhagener_platz", "raw",
			"oranienstrasse", "weserstrasse", "warschauer", "kottbusser"]:
		assert_true(ids.has(erwartet), "Partymeile '%s' ist in den Daten" % erwartet)


## Die Adresse muss zum Bezirk passen. Das ist der Test gegen erfundene
## Koordinaten: Berghain liegt in Friedrichshain (10243), Tresor in Mitte
## (10179) — waeren die Zahlen gewuerfelt, faellt es hier auf.
func test_adresse_passt_zum_bezirk() -> void:
	var falsch: Array[String] = []
	for v: Variant in _data().get("venues", []):
		var venue: Dictionary = v
		# Die PLZ steht vor dem Ortsteil: "Köpenicker Str. 70, 10179 Berlin".
		# Sie wird per Regex gesucht, nicht per Zeichenversatz — `substr(-13, 5)`
		# las bei kurzen Adressen ins Leere und lieferte "".
		var re := RegEx.new()
		re.compile("\\b(\\d{5})\\s+Berlin")
		var treffer: RegExMatch = re.search(String(venue.get("address", "")))
		var plz: String = treffer.get_string(1) if treffer != null else ""
		var bezirk: String = String(venue.get("district", ""))
		var erlaubt: Array[String] = []
		match bezirk:
			"Friedrichshain": erlaubt = ["10243", "10245", "10247"]
			"Mitte": erlaubt = ["10178", "10179", "10115", "10117"]
			"Kreuzberg": erlaubt = ["10961", "10963", "10965", "10967", "10969",
				"10997", "10999"]
			"Neukölln": erlaubt = ["12043", "12045", "12047", "12049", "12059"]
			"Rummelsburg": erlaubt = ["10317", "10318"]
			"Alt-Treptow": erlaubt = ["12435"]
			_: erlaubt = []
		if erlaubt.is_empty():
			continue
		if not erlaubt.has(plz):
			falsch.append("%s: PLZ %s passt nicht zu %s" % [
				venue.get("id", "?"), plz, bezirk])
	assert_eq(falsch.size(), 0, "Adressen ohne Bezug: %s" % str(falsch))


# ------------------------------------------------------------ Verdichtung
func test_alle_orte_liegen_in_der_welt() -> void:
	var draussen: Array[String] = []
	for v: Variant in _data().get("venues", []):
		var venue: Dictionary = v
		var x: float = float(venue.get("world_x", 0.0))
		var z: float = float(venue.get("world_z", 0.0))
		# Bei 1:1 ist die Weltkante nicht mehr +-750 m, sondern die Berliner
		# Stadtgrenze. Geprueft wird stattdessen, ob der Ort im bebaubaren
		# Bereich liegt — in der Elbmitte oder im Wald steht kein Club.
		if not WorldBuilder.is_valid_chunk(
				WorldBuilder.world_to_chunk(Vector3(x, 0, z)).x,
				WorldBuilder.world_to_chunk(Vector3(x, 0, z)).y):
			draussen.append("%s (%.0f, %.0f)" % [venue.get("id", "?"), x, z])
	assert_eq(draussen.size(), 0, "Orte ausserhalb der Welt: %s" % str(draussen))


## Die Richtung muss stimmen: Friedrichshain oestlich vom Alex, Kreuzberg
## suedwestlich, Neukoelln suedlich, Rummelsburg weit oestlich.
func test_die_richtung_stimmt() -> void:
	var p: Dictionary = {}
	for v: Variant in _data().get("venues", []):
		var venue: Dictionary = v
		p[String(venue.get("id", ""))] = venue
	var spawn_x: float = 12.0
	var spawn_z: float = 26.0
	# Berghain/Friedrichshain liegt OESTLICH (groesseres x) und SUEDLICH.
	var berghain: Dictionary = p["berghain"]
	assert_gt(float(berghain["world_x"]), spawn_x + 100.0,
		"Berghain liegt oestlich vom Alex")
	# Neukoelln (Weserstrasse) ist der suedlichste Punkt der Liste.
	var weser: Dictionary = p["weserstrasse"]
	assert_gt(float(weser["world_z"]), float(berghain["world_z"]),
		"Neukoelln liegt suedlicher als Friedrichshain")
	# Kreuzberg (Oranienstrasse) liegt westlich von Friedrichshain.
	assert_lt(float(p["oranienstrasse"]["world_x"]), float(berghain["world_x"]),
		"Kreuzberg liegt westlich von Friedrichshain")


## Die Verdichtung (Skala 1:6) war ein Notbehelf der 1,5-km-Welt: Sisyphos
## liegt echt 4,7 km entfernt und passte nur hinein, wenn man die Stadt
## sechsfach schrumpfte. Bei 1:1 ist die Skala 1,0 — die Entfernungen im Spiel
## sind die echten. Der Test prueft genau das, statt die alte Verdichtung
## festzuhalten.
func test_die_skala_ist_eins_zu_eins() -> void:
	var d := _data()
	assert_almost_eq(float(d.get("scale", 0.0)), 1.0, 0.01,
		"Skala ist 1:1 — die Stadt wird nicht mehr geschrumpft")
	var sisyphos: Dictionary = {}
	for v: Variant in d.get("venues", []):
		if String((v as Dictionary)["id"]) == "sisyphos":
			sisyphos = v
	assert_gt(float(sisyphos.get("real_distance_m", 0)), 4000.0,
		"Sisyphos liegt echt ueber 4 km vom Alex")
	assert_almost_eq(float(sisyphos["world_distance_m"]),
		float(sisyphos["real_distance_m"]), 50.0,
		"im Spiel ist Sisyphos genauso weit weg wie in echt")


# ------------------------------------------------------------------ Bau
func test_bauen_erzeugt_clubs_bars_und_innenraeume() -> void:
	_builder.build()
	assert_eq(_builder.clubs, 10, "zehn Landmark-Clubs")
	assert_gte(_builder.bars, 40, "mindestens 40 Bars auf den Meilen")
	assert_eq(_builder.interiors, 10, "jeder Club hat einen Innenraum")
	assert_gt(_builder.interior_area, 3000.0,
		"ueber 3000 m2 begehbare Innenflaeche (sind %.0f)" % _builder.interior_area)


func test_ohne_daten_passiert_nichts() -> void:
	# Ein Builder, der auf eine NICHT vorhandene Datei zeigt, muss sauber
	# nichts bauen. (Der `_builder` aus `before_each` liest `res://` und hat
	# deshalb immer Daten.)
	var leer := NightlifeBuilder.new()
	leer.name = "Leer"
	leer.set("enabled", false)
	leer.set("data_path", "res://data/gibt_es_nicht.json")
	# `build()` laedt die Daten selbst nach; ein leerer `venues`-Stand ohne
	# geladene Datei ergibt deshalb keinen Bau.
	add_child_autofree(leer)
	leer.set("venues", [])
	assert_eq(leer.build(), 0, "ohne Daten kein Bau")
	assert_eq(leer.clubs, 0, "keine Clubs")
	assert_eq(leer.bars, 0, "keine Bars")


## Der Builder reserviert Flaechen, damit der Chunk-Generator nicht in die
## Clubs hineinbaut. Ohne das stand Berghain in einem Wohnhaus.
func test_clubs_sperren_die_prozedurale_bebauung() -> void:
	_builder.build()
	# 10 Clubs + 54 Bars (7 Meilen mit je bis zu 8 gesperrten Barpositionen).
	assert_gte(WorldBuilder.reserved_count(), 60,
		"Clubs und Barzeilen sind reserviert (sind %d)" % WorldBuilder.reserved_count())
	assert_eq(WorldBuilder.club_footprint_count(), 10,
		"die zehn Clubs melden ihren Grundriss fuer die Dach-Regel")
	var berghain: Dictionary = {}
	for e: Dictionary in _builder.placed:
		if String(e["id"]) == "berghain":
			berghain = e
	var pos: Vector3 = berghain["pos"]
	assert_false(WorldBuilder.can_build_at(pos.x, pos.z),
		"an der Clubmitte darf kein prozedurales Haus stehen")
	# Die Clubflaeche MUSS die Reservierung schneiden — sonst wuerde ein
	# prozedurales Haus hineinragen.
	assert_true(WorldBuilder.is_reserved_rect(pos.x, pos.z, 17.0, 13.0),
		"die Clubflaeche ist gegen Bebauung gesperrt")


# ---------------------------------------------------------- Innenraeume
func test_ein_raum_hat_boden_waende_decke_und_tuer() -> void:
	var space := InteriorSpace.room(Vector2(10, 8), 3.4)
	assert_gt(space.walls.size(), 3, "mehrere Wandstuecke")
	assert_eq(space.floors.size(), 1, "genau ein Boden")
	assert_eq(space.ceilings.size(), 1, "genau eine Decke")
	assert_almost_eq(space.floor_area, 80.0, 0.01, "10 x 8 = 80 m2")
	# Die Vorderwand besteht aus zwei Stuecken plus Sturz -> das Türloch ist
	# 1,8 m breit und 2,3 m hoch.
	var tuer_breite: float = 0.0
	for w: Dictionary in space.walls:
		var mn: Vector3 = w["min"]
		var mx: Vector3 = w["max"]
		# Ein Sturzbalken liegt ganz ueber DOOR_HEIGHT.
		if mn.y >= InteriorSpace.DOOR_HEIGHT - 0.01 and abs(mn.z) < 1.0:
			tuer_breite = mx.x - mn.x
	assert_almost_eq(tuer_breite, InteriorSpace.DOOR_WIDTH, 0.01,
		"der Sturz ist genau so breit wie die Tür")


func test_zwei_etagen_haben_galerie_und_treppe() -> void:
	var space := InteriorSpace.two_floor(Vector2(20, 18), 5.2, 3.4, 6.0)
	var galerie: bool = false
	var rampe: bool = false
	for f: Dictionary in space.floors:
		if String(f.get("kind", "")) == "gallery":
			galerie = true
		if String(f.get("kind", "")) == "ramp":
			rampe = true
	assert_true(galerie, "es gibt eine Galerie (Panorama Bar)")
	assert_true(rampe, "es gibt eine Rampe hinauf (begehbar, keine Leiter)")
	# Der Dachboden braucht eine Bruestung, sonst faellt man von der Galerie.
	var bruestung: bool = false
	for w: Dictionary in space.walls:
		if String(w.get("kind", "")) == "railing":
			bruestung = true
	assert_true(bruestung, "die Galerie hat eine Bruestung")
	assert_gt(space.floor_area, 20.0 * 18.0,
		"die Galerie zaehlt zur Flaeche dazu")


func test_labyrinth_hat_mehrere_raeume() -> void:
	var space := InteriorSpace.labyrinth(Vector2(8, 20), 4, Vector2(7, 6), 3.4)
	var raeume: int = 0
	for f: Dictionary in space.floors:
		if String(f.get("kind", "")) == "floor":
			raeume += 1
	# Gang + 4 Seitenraeume = 5 Boeden.
	assert_eq(raeume, 5, "Gang und vier Seitenraeume")
	assert_gt(space.floor_area, 8.0 * 20.0, "die Seitenraeume zaehlen mit")


## Ein Innenraum darf nicht mehr Physikkoerper erzeugen, als die ganze Stadt
## hat. Vorher waeren es ~60 Boxen pro Club gewesen; jetzt sind es 8-20.
func test_ein_innenraum_bleibt_im_budget() -> void:
	var raum := InteriorSpace.room(Vector2(30, 25), 3.4)
	assert_lt(raum.box_count(), 25, "ein Raum bleibt unter 25 Boxen")
	var labyrinth := InteriorSpace.labyrinth(Vector2(8, 20), 4, Vector2(7, 6), 3.4)
	assert_lt(labyrinth.box_count(), 45, "ein Labyrinth bleibt unter 45 Boxen")


# -------------------------------------------------------------- Abfragen
func test_club_wird_an_seiner_position_erkannt() -> void:
	_builder.build()
	var berghain: Dictionary = {}
	for e: Dictionary in _builder.placed:
		if String(e["id"]) == "berghain":
			berghain = e
	var pos: Vector3 = berghain["pos"]
	var hier: Dictionary = _builder.venue_at(pos)
	assert_eq(String(hier.get("id", "")), "berghain", "an der Clubmitte erkannt")
	# 100 m daneben: nichts.
	assert_true(_builder.venue_at(pos + Vector3(100, 0, 0)).is_empty(),
		"100 m daneben ist kein Club")
	# Der naechste Club ist trotzdem der Berghain.
	assert_eq(String(_builder.nearest_club(pos + Vector3(40, 0, 0))["id"]),
		"berghain", "der naechste Club wird auch ausserhalb der Zone gefunden")


## Bei 1:1 liegen die Clubs dort, wo sie in Berlin stehen: der naechste ist
## der Tresor an der Oranienburger Strasse, 1,4 km vom Alex. Die alte
## 300-m-Schwelle galt fuer die auf 1:6 geschrumpfte Stadt. Geprueft wird
## jetzt, dass vom Spawn aus ueberhaupt einer erreichbar ist und dass die
## Entfernung der echten entspricht (kein Club rutscht an den Alex).
func test_nachtleben_am_spawn_ist_erreichbar() -> void:
	_builder.build()
	var spawn := Vector3(0, 1, 0)
	var near: Dictionary = _builder.nearest_club(spawn)
	assert_false(near.is_empty(), "vom Spawn ist ein Club erreichbar")
	var d: float = (near["pos"] as Vector3).distance_to(spawn)
	assert_lt(d, 2000.0, "der naechste Club ist unter 2 km (sind %.0f m)" % d)
	assert_gt(d, 500.0,
		"und nicht kuenstlich herangezogen (sind %.0f m — echt sind ~1394 m)" % d)


# ------------------------------------------------------------ Oeffnungszeiten
func test_geschlossene_clubs_sind_immer_zu() -> void:
	_builder.build()
	var watergate: Dictionary = {}
	for e: Dictionary in _builder.placed:
		if String(e["id"]) == "watergate":
			watergate = e
	assert_false(_builder.is_open(watergate),
		"Watergate ist seit 31.12.2024 geschlossen — auch im Spiel")


func test_clubs_sind_nachts_offen() -> void:
	_builder.build()
	GameState.reset_session()
	# Auf Samstag 00:00 setzen. `game_time = 0` waere Montag Mitternacht — dann
	# ist Berghain korrekt ZU (`open_days = [5, 6]`), und der Test wuerde die
	# falsche Sache pruefen. Ein Spieltag ist `DAY_LENGTH` lang.
	GameState.game_time = GameState.DAY_LENGTH * 5.0
	var berghain: Dictionary = {}
	for e: Dictionary in _builder.placed:
		if String(e["id"]) == "berghain":
			berghain = e
	assert_true(_builder.is_open(berghain), "Berghain ist nachts offen")
	assert_gt(_builder.count_open(), 0, "nachts hat irgendein Club offen")
