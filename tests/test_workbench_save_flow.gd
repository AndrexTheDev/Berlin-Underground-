extends GutTest
## End-to-End ueber den echten Spielweg: Werkbank benutzen, F5 speichern,
## neuer Sitzungsstart, F9 laden. Die Unit-Tests pruefen die Bausteine, dieser
## Test prueft, ob sie im Spiel zusammenhaengen (genau da sassen die Fehler
## dieser Runde: E tat nichts, Werkbank war zu weit weg).

const MAIN := "res://scenes/main.tscn"


func _neue_sitzung() -> Node:
	# Frischer Spielstand, damit der Startzustand nicht von einem frueheren
	# Lauf abhaengt.
	SaveSystem.delete_save("slot1")
	GameState.reset_session()
	var main: Node = load(MAIN).instantiate()
	add_child_autofree(main)
	for i in 90:
		await get_tree().process_frame
	return main


func after_each() -> void:
	SaveSystem.delete_save("slot1")
	await get_tree().process_frame
	await get_tree().process_frame


func test_gebaute_waffe_und_aufsatz_ueberleben_f5_und_f9() -> void:
	var main: Node = await _neue_sitzung()
	var wb: Workbench = main.get("workbench") as Workbench
	var player: CharacterBody3D = main.get("player") as CharacterBody3D
	assert_not_null(wb, "Werkbank in der Szene")
	assert_not_null(player, "Spieler in der Szene")
	if wb == null or player == null:
		return

	GameState.money = 5000
	# 1) Kombi bauen und Aufsatz montieren — ueber die Werkbank, nicht am Modell.
	var speer: Dictionary = wb.craft_combo("part_broom", "part_knife")
	assert_false(speer.is_empty(), "Speer gebaut")
	var speer_id: String = String(speer["id"])
	assert_true(wb.mount("pistol", "muzzle_suppressor"), "Daempfer montiert")
	assert_almost_eq(float(GameState.weapon_by_id("pistol")["noise_radius"]), 0.0, 0.001,
		"Pistole ist lautlos, bevor gespeichert wird")

	# 2) F5: der echte Spielweg ueber `main._save_game()`.
	main.call("_save_game")
	assert_true(SaveSystem.has_save("slot1"), "F5 hat geschrieben")

	# 3) Neuer Start: alles, was nicht im Spielstand steht, ist weg.
	GameState.reset_session()
	assert_true(GameState.weapon_by_id(speer_id).is_empty(),
		"nach dem Reset ist die Kombi aus dem Rad")
	assert_almost_eq(float(GameState.weapon_by_id("pistol")["noise_radius"]),
		GameState.DEFAULT_NOISE_RADIUS, 0.001, "und die Pistole ist wieder laut")

	# 4) F9 im laufenden Spiel.
	main.call("_load_game")
	assert_false(GameState.weapon_by_id(speer_id).is_empty(),
		"F9 holt die gebaute Waffe zurueck")
	assert_almost_eq(float(GameState.weapon_by_id("pistol")["noise_radius"]), 0.0, 0.001,
		"F9 holt den Daempfer zurueck (Werte wie vor dem Speichern)")
	assert_eq(String((wb.mounted.get("pistol", {}) as Dictionary).get("muzzle", "")),
		"muzzle_suppressor", "die Werkbank kennt den montierten Aufsatz wieder")
	var waffe: Dictionary = GameState.weapon_by_id(speer_id)
	assert_gt(float(waffe.get("reach", 0.0)), 2.0,
		"und die Kombi hat ihre Reichweite behalten (%.2f m)" % float(waffe.get("reach", 0.0)))


func test_zweimal_laden_stapelt_keine_waffen() -> void:
	var main: Node = await _neue_sitzung()
	var wb: Workbench = main.get("workbench") as Workbench
	if wb == null:
		assert_true(false, "keine Werkbank")
		return
	var waffe: Dictionary = wb.craft_combo("part_bat", "part_nails")
	assert_false(waffe.is_empty(), "Kombi gebaut")
	main.call("_save_game")
	var vorher: int = GameState.WEAPONS.size()
	main.call("_load_game")
	main.call("_load_game")
	assert_eq(GameState.WEAPONS.size(), vorher,
		"zweimal F9 ergibt keine doppelten Waffen (%d)" % vorher)
	var treffer: int = 0
	for w: Dictionary in GameState.WEAPONS:
		if String(w.get("id", "")) == String(waffe["id"]):
			treffer += 1
	assert_eq(treffer, 1, "die Kombi steht genau einmal im Rad")
