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
