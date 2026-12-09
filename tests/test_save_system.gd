extends GutTest
## Spielstand (Roadmap 3.2) — eigener Code statt Addon, JSON statt .tres.

const SLOT: String = "gut_test"


func before_each() -> void:
	GameState.reset_session()
	SaveSystem.delete_save(SLOT)


func after_each() -> void:
	SaveSystem.delete_save(SLOT)
	GameState.reset_session()


func test_roundtrip_aller_werte() -> void:
	GameState.money = 4711
	GameState.escalate_wanted(3)
	GameState.select_weapon(4)
	GameState.game_time = 123.5
	GameState.set_mission_state("m1", "active")
	GameState.consume_ammo("pistol", 10)
	var pistol_ammo: int = int(GameState.WEAPONS[3]["ammo"])
	assert_true(SaveSystem.save_game(SLOT, Vector3(1.5, 2.0, -3.5)), "Speichern klappt")
	assert_true(SaveSystem.has_save(SLOT), "Datei existiert")

	GameState.reset_session()
	assert_eq(GameState.money, 750, "zurueckgesetzt vor dem Laden")

	# Closure-Capture: ein `var pos` im Testkörper wird NICHT mitgeschrieben,
	# ein Array-Element schon (gemessen: kam als Vector3.INF zurueck).
	var got: Array = [Vector3.INF]
	var ok: bool = SaveSystem.load_game(SLOT, func(p: Vector3) -> void: got[0] = p)
	assert_true(ok, "Laden klappt")
	assert_eq(GameState.money, 4711, "Geld")
	assert_eq(GameState.wanted_level, 3, "Fahndung")
	assert_eq(GameState.weapon_index, 4, "Waffe")
	assert_almost_eq(GameState.game_time, 123.5, 0.01, "Spielzeit")
	assert_eq(GameState.missions.get("m1", ""), "active", "Mission")
	assert_eq(int(GameState.WEAPONS[3]["ammo"]), pistol_ammo, "Munition")
	assert_almost_eq((got[0] as Vector3).x, 1.5, 0.001, "Spielerposition X")


func test_position_ohne_spieler() -> void:
	# Ohne Spielerposition darf kein Unsinn gespeichert werden.
	assert_true(SaveSystem.save_game(SLOT), "Speichern ohne Position")
	var got: Array = [Vector3.ZERO]
	SaveSystem.load_game(SLOT, func(p: Vector3) -> void: got[0] = p)
	assert_eq(got[0], Vector3.INF, "keine Position -> INF, keine (0,0,0)")


func test_kaputte_datei_stuerzt_nicht_ab() -> void:
	DirAccess.make_dir_recursive_absolute(SaveSystem.SAVE_DIR)
	var file := FileAccess.open(SaveSystem.save_path(SLOT), FileAccess.WRITE)
	file.store_string("{ das ist kein json")
	file.close()
	GameState.money = 999
	assert_false(SaveSystem.load_game(SLOT), "kaputte Datei wird abgelehnt")
	assert_eq(GameState.money, 999, "Zustand bleibt unangetastet")


func test_zukunftsversion_wird_abgelehnt() -> void:
	DirAccess.make_dir_recursive_absolute(SaveSystem.SAVE_DIR)
	var file := FileAccess.open(SaveSystem.save_path(SLOT), FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 99, "money": 5}))
	file.close()
	assert_true(SaveSystem.read_save(SLOT).is_empty(), "unbekannte Version -> leer")


func test_manipulierte_werte_werden_begrenzt() -> void:
	DirAccess.make_dir_recursive_absolute(SaveSystem.SAVE_DIR)
	var file := FileAccess.open(SaveSystem.save_path(SLOT), FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 1, "money": -99999, "wanted_level": 42, "weapon_index": 99,
		"game_time": -5.0, "ammo": {"pistol": 99999999},
	}))
	file.close()
	assert_true(SaveSystem.load_game(SLOT), "laedt trotzdem")
	assert_eq(GameState.money, 0, "negatives Geld -> 0")
	assert_eq(GameState.wanted_level, GameState.WANTED_MAX, "Fahndung gedeckelt")
	assert_lt(GameState.weapon_index, GameState.WEAPONS.size(), "Waffenindex gueltig")
	assert_gte(GameState.game_time, 0.0, "keine negative Spielzeit")


func test_loeschen() -> void:
	SaveSystem.save_game(SLOT)
	assert_true(SaveSystem.delete_save(SLOT), "loeschen")
	assert_false(SaveSystem.has_save(SLOT), "danach weg")


## Der Ladevorgang im echten Spiel: `main.gd::_load_game()` setzt die Position
## auf einen Punkt, dessen Chunk noch nicht geladen ist. Ohne
## `ChunkStreamer.force_load_at()` faellt der Spieler danach ins Nichts.
##
## Die Unit-Tests oben pruefen nur `SaveSystem` gegen den GameState — der
## Zusammenspiel-Pfad (Position setzen + Chunk nachladen + Boden halten) wurde
## nie geprueft. Gemessen fuers Testziel (600, 5, -600): Chunk (9,0) wird
## geladen, der Spieler sinkt von 4,96 m auf 0,00 m und bleibt oben.

func test_laden_setzt_spieler_auf_geladenen_boden() -> void:
	# Sonst traegt der Autoload die Buchhaltung der vorherigen Szene (Props, die
	# mit ihr gestorben sind) und der Batcher laeuft ueber Leichen. Gemessen:
	# 8 Warnungen aus `_sync_batches`, die GUT diesem Test zuschreibt.
	ChunkStreamer.reset()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child_autofree(main)
	for i in 120:
		await get_tree().process_frame
	var player: CharacterBody3D = main.get("player") as CharacterBody3D
	assert_not_null(player, "Spieler existiert")
	if player == null:
		return
	player.global_position = Vector3(600, 5, -600)
	for i in 5:
		await get_tree().physics_frame
	main.call("_save_game")
	assert_true(SaveSystem.has_save("slot1"), "Spielstand liegt auf der Platte")

	# Weg vom Ziel, damit der Unterschied messbar ist.
	player.global_position = Vector3(0, 5, 0)
	for i in 20:
		await get_tree().process_frame
	main.call("_load_game")
	await get_tree().process_frame
	var geladen: Vector3 = player.global_position
	assert_almost_eq(geladen.x, 600.0, 1.0, "x kommt aus dem Spielstand")
	assert_almost_eq(geladen.z, -600.0, 1.0, "z kommt aus dem Spielstand")

	# Entscheidend: haelt der Boden nach dem Sprung in einen noch nicht
	# gestreamten Bereich? Ohne Nachladen faellt der Spieler hier durch.
	var tiefster: float = 9999.0
	for i in 120:
		await get_tree().physics_frame
		tiefster = minf(tiefster, player.global_position.y)
	assert_gt(tiefster, -5.0,
		"Spieler faellt nach dem Laden nicht ins Nichts (tiefster Punkt %.2f)"
			% tiefster)
	assert_lt(absf(player.global_position.y), 2.0,
		"und steht auf dem Boden (y = %.2f)" % player.global_position.y)
	# Aufraeumen wie in test_chunk_collision: die Chunks haengen am Autoload,
	# nicht an der Testszene. Bleiben sie stehen, laeuft der Renderer beim
	# Abbau ueber freigegebene Meshes ("Parameter m is null").
	ChunkStreamer.reset()
	for i in 3:
		await get_tree().process_frame


func test_abgeschlossene_missionen_ueberleben_das_laden() -> void:
	# `SaveSystem` schrieb `GameState.missions` und las es zurueck — aber
	# `MissionSystem.completed` ist ein eigener Zustand und wurde nie daraus
	# gefuellt. Gemessen: nach F9 waren alle Auftraege wieder offen und die
	# Belohnung erneut kassierbar.
	GameState.reset_session()
	var sys := MissionSystem.new()
	add_child_autofree(sys)
	sys.load_missions()
	assert_true(sys.start_mission("alex_first_look"), "Mission startet")
	sys.report_event("kill_count", 0)   # kein Einfluss, nur Reihenfolge pruefen
	sys.set("progress", 1)
	sys.call("_complete")
	assert_true(sys.is_completed("alex_first_look"), "Mission abgeschlossen")
	assert_eq(String(GameState.missions.get("alex_first_look", "")), "completed",
		"GameState kennt den Abschluss")
	# Nach `alex_first_look` sind die Auftraege offen, deren `requires`
	# erfuellt ist — das ist seit der Missionserweiterung (8 statt 4) eine
	# andere Zahl. Der Test prueft die REGEL, nicht die Zahl: mindestens
	# einer, und alle ohne offene Vorbedingung.
	var offen: Array = sys.available_missions()
	assert_gt(offen.size(), 0, "nach alex_first_look sind Auftraege offen")
	for m: Variant in offen:
		var reqs: Array = (m as Dictionary).get("requires", [])
		for r: Variant in reqs:
			assert_has(sys.completed, String(r),
				"offener Auftrag '%s' hat nur erfuellte Vorbedingungen" % (m as Dictionary)["id"])
	assert_true(SaveSystem.save_game("gut_mission"))
	# Frisches System simulieren: Zustand weg, dann laden.
	sys.load_missions()
	sys.set("completed", {})
	sys.set("active_mission", {})
	assert_false(sys.is_completed("alex_first_look"), "vor dem Laden ist nichts abgeschlossen")
	assert_true(SaveSystem.load_game("gut_mission", Callable()))
	sys.restore_from_game_state()
	assert_true(sys.is_completed("alex_first_look"),
		"nach dem Laden ist die Mission wieder abgeschlossen")
	assert_eq(sys.available_missions().size(), offen.size(),
		"und nicht wieder anwaehlbar (keine doppelte Belohnung)")
	assert_false(sys.start_mission("alex_first_look"),
		"eine bezahlte Mission laesst sich nicht erneut starten")
	SaveSystem.delete_save("gut_mission")


func test_laden_ueberschreibt_nur_die_munition_nicht_das_ganze_wafficht() -> void:
	# `_apply_ammo()` ersetzte das komplette Dictionary je Waffe durch eine
	# Kopie aus dem Spielstand — inklusive `damage`, `dismember_chance` und
	# (seit die Feuerrate dort steht) `cooldown`. Ein Balance-Update waere von
	# jedem alten Speicherstand ueberschrieben worden.
	GameState.reset_session()
	var vorher: Dictionary = GameState.current_weapon().duplicate()
	assert_true(SaveSystem.save_game("gut_ammo"))
	# Waffe "nachbalanced" simulieren und Munition veraendern.
	GameState.WEAPONS[0]["damage"] = 99.0
	GameState.WEAPONS[0]["ammo"] = 7
	assert_true(SaveSystem.load_game("gut_ammo", Callable()))
	assert_eq(int(GameState.WEAPONS[0]["ammo"]), int(vorher["ammo"]),
		"Munition kommt aus dem Spielstand")
	assert_almost_eq(float(GameState.WEAPONS[0]["damage"]), 99.0, 0.001,
		"Schaden bleibt der aktuelle Code-Wert, nicht der aus dem Spielstand")
	assert_almost_eq(float(GameState.WEAPONS[0]["dismember_chance"]),
		float(vorher["dismember_chance"]), 0.001,
		"auch die Abtrenn-Chance wird nicht ueberschrieben")
	SaveSystem.delete_save("gut_ammo")
