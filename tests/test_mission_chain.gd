extends GutTest
## Abnahme: Die Missionskette haelt ihre eigenen Regeln ein.
##
## Zwei gemessene Fehler in `MissionSystem`:
##   1. `start_mission()` ignorierte `requires` und gab `true` zurueck —
##      "kotti_prophet" liess sich ohne Vorquest starten. Die Vorbedingungen
##      standen also nur im JSON und hatten keine Wirkung.
##   2. `report_event()` zaehlte den Fortschritt, schloss die Mission aber
##      nicht ab. Der Abschluss haing an `tick()`, das im Test (und in jeder
##      Szene, die tick nicht aufruft) nie lief: Zielzahl erreicht, Mission
##      blieb aktiv, Belohnung wurde nie gutgeschrieben.

var _world: Node3D
var _system: MissionSystem


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	var player := PlayerController.new()
	_world.add_child(player)
	player.global_position = Vector3(0, 0.1, 0)
	await get_tree().physics_frame
	_system = MissionSystem.new()
	_world.add_child(_system)
	_system.setup(player)
	GameState.reset_session()
	_system.call("load_missions")


func after_each() -> void:
	GameState.reset_session()


func _start(id: String) -> bool:
	return bool(_system.call("start_mission", id))


func test_only_the_first_mission_is_available_at_the_start() -> void:
	assert_eq((_system.call("available_missions") as Array).size(), 1,
		"am Anfang ist genau eine Mission freigeschaltet")
	assert_eq(String((_system.call("available_missions") as Array)[0]["id"]),
		"alex_first_look", "und das ist die Einstiegsmission")


func test_locked_mission_cannot_be_started() -> void:
	assert_false(_start("kotti_prophet"),
		"Mission mit unerfuellter Vorbedingung startet NICHT")
	assert_true((_system.get("active_mission") as Dictionary).is_empty(),
		"und wird auch nicht aktiv")
	assert_false(_start("fernsehturm_heist"), "auch die letzte Mission bleibt zu")


func test_requirement_unlocks_the_next_mission() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("kotti_prophet"), "mit erfuellter Vorbedingung startet sie")
	assert_eq(String((_system.get("active_mission") as Dictionary)["id"]), "kotti_prophet")


func test_event_objective_completes_and_pays_out() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("kotti_prophet"))
	var money_before: int = GameState.money
	var target: int = int((_system.get("active_mission") as Dictionary)["objective_value"])
	for i in target:
		_system.call("report_event", "dismember_count", 1)
	assert_true(_system.call("is_completed", "kotti_prophet"),
		"Mission ist nach Erreichen der Zielzahl abgeschlossen")
	assert_eq(GameState.money, money_before + 780, "Belohnung wurde gutgeschrieben")
	assert_true((_system.get("active_mission") as Dictionary).is_empty(),
		"danach ist keine Mission mehr aktiv")


func test_steal_vehicle_objective_completes() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("taxi_wars"))
	_system.call("report_event", "steal_vehicle", 1)
	assert_true(_system.call("is_completed", "taxi_wars"),
		"Diebstahl-Mission schliesst nach einem Diebstahl ab")


func test_reach_objective_completes_in_tick() -> void:
	assert_true(_start("alex_first_look"))
	var player: Node3D = _world.get_child(0) as Node3D
	player.global_position = Vector3(0, 1.0, 0)
	_system.call("tick", 0.016)
	assert_true(_system.call("is_completed", "alex_first_look"),
		"Erreichen des Ziels schliesst die Mission ab")


func test_starting_a_second_mission_abandons_the_first() -> void:
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("kotti_prophet"))
	assert_true(_start("taxi_wars"), "zweite Mission startet")
	assert_eq(String((_system.get("active_mission") as Dictionary)["id"]), "taxi_wars",
		"die neue Mission ist die aktive")
	assert_false(_system.call("is_completed", "kotti_prophet"),
		"die abgebrochene Mission gilt nicht als abgeschlossen")


# --- Die gelieferten Missionsdaten ------------------------------------------
# Die sieben Tests oben bauen ihre Missionen im Setup und pruefen damit die
# Mechanik. Was nie geprueft wurde: die Daten in `data/missions.json` selbst.
# Eine Mission mit unbekanntem `requires` waere fuer immer gesperrt (die Kette
# ist dann nicht durchspielbar), ein Ziel ausserhalb der Welt waere
# unerreichbar — beides faellt in keinem Mechanik-Test auf.

const MISSIONS_PATH := "res://data/missions.json"
const OBJECTIVES := ["reach", "dismember_count", "kill_count", "steal_vehicle",
	"ride_transit", "recruit_gang", "survive_wanted", "earn_money"]


func _mission_data() -> Array:
	var doc: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(MISSIONS_PATH))
	if doc == null or not doc is Dictionary:
		return []
	return (doc as Dictionary).get("missions", [])


func test_missionsdatei_ist_lesbar_und_gefuellt() -> void:
	assert_true(FileAccess.file_exists(MISSIONS_PATH), "data/missions.json existiert")
	var missions: Array = _mission_data()
	assert_gte(missions.size(), 4,
		"mindestens 4 Missionen sind ausgeliefert (sind %d)" % missions.size())


func test_jede_mission_hat_vollstaendige_felder() -> void:
	# Seit Roadmap 3.6 darf eine Mission statt eines einzelnen Objectives
	# eine Liste `stages` haben. Dann muessen die Pflichtfelder in JEDER
	# Etappe stehen — eine Etappe ohne `objective_value` wuerde sonst still
	# als Ziel 1 gelten und sofort erfuellen.
	var fehlend: Array[String] = []
	for m: Variant in _mission_data():
		var mission: Dictionary = m
		for key: String in ["id", "title", "briefing", "reward_eur"]:
			if not mission.has(key):
				fehlend.append("%s ohne %s" % [mission.get("id", "?"), key])
		var stages: Array = mission.get("stages", [])
		if stages.is_empty():
			for key: String in ["objective", "objective_value", "target_pos",
					"target_radius"]:
				if not mission.has(key):
					fehlend.append("%s ohne %s" % [mission.get("id", "?"), key])
			if mission.has("objective") \
					and not OBJECTIVES.has(String(mission["objective"])):
				fehlend.append("%s hat unbekanntes objective '%s'"
					% [mission["id"], mission["objective"]])
			continue
		for i in stages.size():
			var stage: Dictionary = stages[i]
			for key: String in ["objective", "objective_value"]:
				if not stage.has(key):
					fehlend.append("%s Etappe %d ohne %s"
						% [mission.get("id", "?"), i, key])
			if stage.has("objective") \
					and not OBJECTIVES.has(String(stage["objective"])):
				fehlend.append("%s Etappe %d hat unbekanntes objective '%s'"
					% [mission["id"], i, stage["objective"]])
			# Ein `reach`-Ziel ohne Position ist nicht erfuellbar.
			if String(stage.get("objective", "")) == "reach" \
					and not stage.has("target_pos"):
				fehlend.append("%s Etappe %d ist reach ohne target_pos"
					% [mission["id"], i])
	assert_eq(fehlend.size(), 0, "unvollstaendige Missionen: %s" % str(fehlend))


func test_missionen_liegen_in_der_spielwelt() -> void:
	# Frueher war die Welt 1500 m breit, und der Test verglich gegen eine harte
	# Kante von 750 m. Bei 1:1 ist die Grenze die Stadtgrenze — geprueft wird,
	# ob das Ziel in einem gueltigen Chunk liegt (nicht im Wald, nicht im See).
	var draussen: Array[String] = []
	for m: Variant in _mission_data():
		var mission: Dictionary = m
		var target: Array = mission["target_pos"]
		var x: float = float(target[0])
		var z: float = float(target[2])
		var c: Vector2i = WorldBuilder.world_to_chunk(Vector3(x, 0.0, z))
		if not WorldBuilder.is_valid_chunk(c.x, c.y):
			draussen.append("%s bei (%.0f, %.0f) in Chunk %s"
				% [mission["id"], x, z, str(c)])
	assert_eq(draussen.size(), 0,
		"Ziele ausserhalb der Stadt: %s" % str(draussen))


func test_missionskette_ist_durchspielbar() -> void:
	# Jedes `requires` muss auf eine existierende Mission zeigen, und es darf
	# keinen Zyklus geben — sonst ist die Kette fuer immer gesperrt.
	var missions: Array = _mission_data()
	var ids: Dictionary = {}
	for m: Variant in missions:
		ids[String((m as Dictionary)["id"])] = true
	var broken: Array[String] = []
	var requires: Dictionary = {}
	for m: Variant in missions:
		var mission: Dictionary = m
		var id: String = String(mission["id"])
		var req: Array = mission.get("requires", [])
		requires[id] = req
		for r: Variant in req:
			if not ids.has(String(r)):
				broken.append("%s braucht unbekanntes '%s'" % [id, r])
	assert_eq(broken.size(), 0, "kaputte Vorbedingungen: %s" % str(broken))
	# Genau eine Mission ohne Vorbedingung: der Einstieg.
	var ohne: int = 0
	for id: String in requires:
		if (requires[id] as Array).is_empty():
			ohne += 1
	assert_eq(ohne, 1, "genau eine Einstiegsmission ohne Vorbedingung (sind %d)" % ohne)
	# Von der Einstiegsmission muss jede andere erreichbar sein.
	var start: String = ""
	for id: String in requires:
		if (requires[id] as Array).is_empty():
			start = id
	var erreicht: Dictionary = {}
	var offen: Array[String] = [start]
	while not offen.is_empty():
		var cur: String = offen.pop_back()
		if erreicht.has(cur):
			continue
		erreicht[cur] = true
		for id: String in requires:
			if (requires[id] as Array).has(cur) and not erreicht.has(id):
				offen.append(id)
	var unerreichbar: Array[String] = []
	for id: String in requires:
		if not erreicht.has(id):
			unerreichbar.append(id)
	assert_eq(unerreichbar.size(), 0,
		"alle Missionen von '%s' aus erreichbar, sonst gesperrt: %s"
			% [start, str(unerreichbar)])


func _alle_missionen() -> Array:
	var missions: Array = []
	var f := FileAccess.open("res://data/missions.json", FileAccess.READ)
	if f == null:
		return missions
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		missions = (parsed as Dictionary).get("missions", [])
	return missions


func test_erste_mission_ist_beim_spawn_nicht_schon_erfuellt() -> void:
	# Gemessen: der Spieler spawnt bei (12, 1.2, 26), `alex_first_look` hatte
	# `target_pos [0,1,0]` und `target_radius 26.0` — Distanz 28,6 m. Also
	# 2,6 m vor der Ziellinie: ein Schritt nach vorn, und die erste Mission
	# des Spiels schloss sich ab, ohne dass man den Brunnen gesehen hatte.
	# Jetzt Radius 12 m (= 16,6 m Fussweg), Radius bleibt groesser als der
	# Brunnen, damit das Ziel nicht auf den Punkt genau getroffen werden muss.
	var missions: Array = _alle_missionen()
	assert_gt(missions.size(), 0, "missions.json hat Eintraege")
	var m: Dictionary = missions[0]
	var tp: Array = m.get("target_pos", [0, 1, 0])
	var ziel := Vector3(float(tp[0]), float(tp[1]), float(tp[2]))
	var radius: float = float(m.get("target_radius", 6.0))
	var spawn := WorldBuilder.player_spawn()
	assert_gt(spawn.distance_to(ziel), radius,
		"Startposition liegt ausserhalb des Ziels von '%s' (%.1f m Distanz, %.1f m Radius)"
			% [String(m.get("id", "?")), spawn.distance_to(ziel), radius])
	assert_lt(spawn.distance_to(ziel), 60.0,
		"die erste Mission bleibt in Sichtweite des Spawns (war: %.1f m)"
			% spawn.distance_to(ziel))
	assert_gte(radius, 8.0,
		"Radius ist kein Punktziel — man muss den Brunnen nicht millimetergenau treffen")


func test_abgeschlossene_mission_ist_nicht_wiederholbar() -> void:
	# `available_missions()` filtert erledigte Auftraege aus dem Menue — aber
	# `start_mission()` prueft ihn nicht. Ein direkter Aufruf (oder ein alter
	# Spielstand) konnte dieselbe Mission erneut starten und `_complete()`
	# schrieb die Belohnung jedes Mal gut.
	assert_true(_start("alex_first_look"), "erster Start")
	_system.set("progress", 1)
	_system.call("_complete")
	var geld: int = GameState.money
	assert_true(_system.call("is_completed", "alex_first_look"), "abgeschlossen")
	assert_false(_start("alex_first_look"), "zweiter Start wird abgelehnt")
	assert_eq(GameState.money, geld, "keine zweite Belohnung")
	assert_eq((_system.get("active_mission") as Dictionary).size(), 0,
		"abgelehnter Start laesst keine Mission aktiv")


func test_ziele_liegen_nicht_abseits_der_fahrbahn() -> void:
	# Frueher lagen die Routen auf jeder zweiten Chunkkante eines 150-m-Rasters
	# und der Test rechnete dieses Raster nach. Bei 1:1 fahren die Fahrzeuge
	# auf den ECHTEN Hauptachsen (`TrafficManager._build_routes()` ->
	# `StreetGrid.majors()`), also wird gegen genau die gemessen.
	var missions: Array = _alle_missionen()
	assert_gt(missions.size(), 0, "missions.json hat Eintraege")
	var achsen: Array = StreetGrid.majors()
	assert_gte(achsen.size(), 40, "Hauptnetz ist aufgebaut")
	for m: Dictionary in missions:
		var tp: Array = m.get("target_pos", [0, 1, 0])
		var radius: float = float(m.get("target_radius", 6.0))
		var nah: Vector2 = StreetGrid.nearest_street_point(
			float(tp[0]), float(tp[2]), achsen)
		var abstand: float = Vector2(float(tp[0]), float(tp[2])).distance_to(nah)
		if String(m.get("objective", "")) == "steal_vehicle":
			assert_lt(abstand, radius,
				"'%s' (steal_vehicle) muss auf einer befahrenen Achse liegen — "
					% String(m.get("id", "?"))
					+ "Ziel ist %.1f m von der naechsten Achse weg, Radius nur %.1f m"
					% [abstand, radius])
		else:
			assert_lt(abstand, 200.0,
				"'%s' liegt %.1f m abseits der Fahrbahnen"
					% [String(m.get("id", "?")), abstand])


# --- Roadmap 3.6: mehrstufige Ketten (Heists) --------------------------------
#
# Abnahme: eine Mission mit `stages` laeuft die Etappen STRENG der Reihe nach
# ab. Vorher gab es nur ein Objective pro Mission — "hinfahren, Wachen
# raeumen, rauskommen" haette in einem Zaehler gestanden und waere in
# beliebiger Reihenfolge erfuellbar gewesen.

## Ziel der ersten Etappe des Heists als Weltposition. Aus den DATEN gelesen,
## nicht wiederholt: als die Turmposition von (4, 1, -6) auf die echte
## (-279, 1, 79) korrigiert wurde, stand die Kopie in vier Tests und alle
## vier wurden rot.
func _heist_ziel() -> Vector3:
	var stages: Array = _heist().get("stages", [])
	if stages.is_empty():
		return Vector3(0, 1, 0)
	var tp: Array = (stages[0] as Dictionary).get("target_pos", [0, 1, 0])
	return Vector3(float(tp[0]), float(tp[1]), float(tp[2]))


func _heist() -> Dictionary:
	var net := MissionSystem.new()
	add_child_autofree(net)
	net.call("load_missions")
	for m: Variant in (net.get("missions") as Array):
		if String((m as Dictionary).get("id", "")) == "fernsehturm_heist":
			return m as Dictionary
	return {}


func test_heist_hat_drei_etappen_in_fester_reihenfolge() -> void:
	var m: Dictionary = _heist()
	assert_false(m.is_empty(), "fernsehturm_heist existiert")
	var stages: Array = m.get("stages", [])
	assert_eq(stages.size(), 3, "drei Etappen")
	assert_eq(String((stages[0] as Dictionary)["objective"]), "reach")
	assert_eq(String((stages[1] as Dictionary)["objective"]), "kill_count")
	assert_eq(String((stages[2] as Dictionary)["objective"]), "survive_wanted")


func test_etappe_eins_braucht_anwesenheit_und_gibt_dann_frei() -> void:
	(_system.get("completed") as Dictionary)["kotti_prophet"] = true
	assert_true(_start("fernsehturm_heist"), "Heist startet")
	assert_eq(int(_system.get("stage_index")), 0, "beginnt bei Etappe 0")
	var advanced: Array = []
	_system.stage_advanced.connect(func(_id: String, i: int, _t: int) -> void:
		advanced.append(i))
	# Weit weg vom Turm: Etappe 0 bleibt offen, auch wenn Ereignisse kommen.
	_system.call("report_event", "kill_count", 4)
	assert_eq(int(_system.get("stage_index")), 0,
		"Wachen zaehlen NICHT, solange Etappe 0 offen ist")
	# Zum Turm laufen (Ziel 4,1,-6, Radius 40).
	var player: Node3D = _system.get("player") as Node3D
	player.global_position = _heist_ziel()
	_system.call("tick", 0.016)
	assert_eq(int(_system.get("stage_index")), 1, "Etappe 0 erfuellt -> Etappe 1")
	assert_eq(advanced.size(), 1, "stage_advanced genau einmal gefeuert")
	assert_false(_system.call("is_completed", "fernsehturm_heist"),
		"Mission ist NICHT fertig, nur weil man am Ziel steht")


func test_ereignisse_vor_der_etappe_zaehlen_nicht() -> void:
	# Der Kern der Startwerte: die Zaehler laufen ueber die ganze Mission
	# weiter, sonst verliert ein Spieler Geld, das er fuer die letzte Etappe
	# schon verdient hat. Gleichzeitig darf die Vorgeschichte die NAECHSTE
	# Etappe nicht vorab erfuellen. Beides zusammen geht nur mit einem
	# Startwert je Etappe (`_stage_base`).
	(_system.get("completed") as Dictionary)["kotti_prophet"] = true
	assert_true(_start("fernsehturm_heist"))
	var player: Node3D = _system.get("player") as Node3D
	player.global_position = _heist_ziel()
	_system.call("tick", 0.016)
	assert_eq(int(_system.get("stage_index")), 1, "Etappe 1 ist offen")
	# Vier Wachen fuer Etappe 1 — das schaltet Etappe 2 frei.
	_system.call("report_event", "kill_count", 4)
	assert_eq(int(_system.get("stage_index")), 2, "Etappe 2 ist offen")
	# Die vier Wachen stehen noch in `counter_events`, duerfen Etappe 2 aber
	# nicht erfuellen: sie braucht ein `survive_wanted`, nicht `kill_count`.
	assert_eq(int(_system.call("objective_progress")), 0,
		"Etappe 2 startet bei 0, nicht bei der Vorgeschichte")
	# Und `kill_count` loest Etappe 2 auch nicht aus.
	_system.call("report_event", "kill_count", 4)
	assert_eq(int(_system.get("stage_index")), 2,
		"weitere Wachen schieben Etappe 2 nicht vor")
	assert_false(_system.call("is_completed", "fernsehturm_heist"),
		"Mission bleibt offen")


func test_letzte_etappe_schliesst_die_mission_ab() -> void:
	(_system.get("completed") as Dictionary)["kotti_prophet"] = true
	assert_true(_start("fernsehturm_heist"))
	var player: Node3D = _system.get("player") as Node3D
	player.global_position = _heist_ziel()
	_system.call("tick", 0.016)
	assert_eq(int(_system.get("stage_index")), 1)
	_system.call("report_event", "kill_count", 4)
	assert_eq(int(_system.get("stage_index")), 2, "Etappe 2 ist die letzte")
	assert_false(_system.call("is_completed", "fernsehturm_heist"),
		"noch nicht abgeschlossen")
	var geld: int = GameState.money
	_system.call("report_event", "survive_wanted", 1)
	assert_true(_system.call("is_completed", "fernsehturm_heist"),
		"nach der letzten Etappe ist die Mission fertig")
	assert_eq(GameState.money, geld + 1450, "Belohnung genau einmal")
	assert_eq(int(_system.get("stage_index")), 0, "Etappenzaehler zurueckgesetzt")


func test_mission_ohne_etappen_verhaelt_sich_wie_vorher() -> void:
	# Rueckwaertskompatibilitaet: sieben der acht Missionen haben keine
	# `stages`. Sie duerfen sich durch den Umbau NICHT anders verhalten.
	(_system.get("completed") as Dictionary)["alex_first_look"] = true
	assert_true(_start("kotti_prophet"))
	assert_eq(int(_system.call("stage_count")), 1, "eine Etappe")
	var player: Node3D = _system.get("player") as Node3D
	player.global_position = Vector3(0, 0.1, 0)   # Startposition
	_system.call("tick", 0.016)
	assert_false(_system.call("is_completed", "kotti_prophet"),
		"tick allein schliesst nicht ab")
	_system.call("report_event", "dismember_count", 1)
	assert_true(_system.call("is_completed", "kotti_prophet"),
		"ein Ereignis schliesst die einstuffige Mission ab")


func test_etappenstand_ueberlebt_speichern_und_laden() -> void:
	# Ein Heist in Etappe 3 darf nach F9 nicht wieder bei Etappe 1 stehen.
	(_system.get("completed") as Dictionary)["kotti_prophet"] = true
	assert_true(_start("fernsehturm_heist"))
	var player: Node3D = _system.get("player") as Node3D
	player.global_position = _heist_ziel()
	_system.call("tick", 0.016)
	_system.call("report_event", "kill_count", 4)
	assert_eq(int(_system.get("stage_index")), 2, "Etappe 3 laeuft")
	assert_eq(int(GameState.active_mission_stage.get("index", -1)), 2,
		"GameState kennt die Etappe")
	assert_eq(String(GameState.active_mission_stage.get("id", "")),
		"fernsehturm_heist")
	# Laden simulieren: der Zustand kommt aus `GameState`, nicht aus dem System.
	_system.set("stage_index", 0)
	_system.call("restore_from_game_state")
	assert_eq(int(_system.get("stage_index")), 2,
		"nach dem Laden steht die Etappe wieder auf 3")


func test_etappe_wird_nicht_wiederhergestellt_wenn_die_mission_fertig_ist() -> void:
	GameState.missions["fernsehturm_heist"] = "completed"
	GameState.set_mission_stage("fernsehturm_heist", 2)
	_system.set("stage_index", 0)
	_system.call("restore_from_game_state")
	assert_eq(int(_system.get("stage_index")), 0,
		"eine abgeschlossene Mission hat keine offene Etappe")


func test_ziele_liegen_an_der_echten_stelle() -> void:
	# `fernsehturm_heist` hiess "Turmwache" und die Etappe "Zum Turm" — das
	# Ziel stand aber bei (4, 1, -6), also 283 m daneben auf dem Alex. Aufgefallen
	# ist das erst beim Nachrechnen der echten Turmkoordinaten (52.520815,
	# 13.409419) gegen die Projektion aus der README, weil kein Test die Ziele
	# gegen die echte Lage prueft. Genau das tut dieser Test jetzt.
	var lat0: float = 52.521522
	var lon0: float = 13.413537
	var furm_lat: float = 52.520815
	var turm_lon: float = 13.409419
	var turm_x: float = (turm_lon - lon0) * cos(deg_to_rad(lat0)) * 111320.0
	var turm_z: float = -(furm_lat - lat0) * 111320.0
	var m: Dictionary = _heist()
	assert_false(m.is_empty(), "fernsehturm_heist existiert")
	var stages: Array = m.get("stages", [])
	assert_gte(stages.size(), 1, "hat Etappen")
	var ziel: Array = (stages[0] as Dictionary).get("target_pos", [0, 0, 0])
	var d: float = Vector2(float(ziel[0]), float(ziel[2])).distance_to(
		Vector2(turm_x, turm_z))
	assert_lt(d, 5.0,
		"Etappe 1 liegt am echten Fernsehturm (%.1f m daneben, soll %.0f, %.0f)"
		% [d, turm_x, turm_z])
	# Und das Ziel der Mission selbst muss dasselbe sein, sonst zeigen Karte
	# und Etappe an zwei verschiedene Orte.
	var top: Array = m.get("target_pos", [0, 0, 0])
	assert_lt(Vector2(float(top[0]), float(top[2])).distance_to(
		Vector2(float(ziel[0]), float(ziel[2]))), 1.0,
		"Missionziel und erstes Etappenziel stimmen ueberein")
