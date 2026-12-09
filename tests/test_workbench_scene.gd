extends GutTest
## Integrationstest der Werkbank in der echten Szene: steht sie im Unterschlupf,
## findet der Interaktions-Ray sie, oeffnet E das Menue, und aendert ein Aufsatz
## das Sichtmodell in der Hand?

const MAIN := "res://scenes/main.tscn"


func _spawn_main() -> Node:
	# Der Spielstand aus einem frueheren Testlauf wuerde beim Start geladen
	# (F5/F9-Schnellspeichern schreibt `slot1`) und die Waffenwerte
	# ueberschreiben: gemessen startete die Pistole im Test mit 0 m Laerm und
	# 34 Schaden, weil ein vorheriger Test einen Daempfer montiert und
	# gespeichert hatte. Fuer einen sauberen Start muss `slot1` weg sein —
	# `reset_session()` allein reicht nicht, `main.gd` laedt von der Platte.
	SaveSystem.delete_save("slot1")
	GameState.reset_session()
	var main: Node = load(MAIN).instantiate()
	add_child_autofree(main)
	for i in 90:
		await get_tree().process_frame
	return main


func test_werkbank_steht_im_unterschlupf_und_ist_erreichbar() -> void:
	var main: Node = await _spawn_main()
	var station: Node3D = main.get("workbench_station") as Node3D
	var player: Node3D = main.get("player") as Node3D
	assert_not_null(station, "Werkbank ist in der Szene")
	assert_not_null(player, "Spieler ist da")
	if station == null or player == null:
		return
	var distanz: float = station.global_position.distance_to(player.global_position)
	# Der Interaktions-Ray reicht 3,4 m. Steht die Werkbank weiter weg, findet
	# der Spieler sie nie — dann ist sie Dekoration.
	assert_lt(distanz, 3.4, "Werkbank steht in Reichweite (%.2f m, Ray 3,4 m)" % distanz)
	assert_gt(distanz, 0.9, "aber nicht im Spieler (%.2f m)" % distanz)


func test_e_oeffnet_das_werkbank_menue_ueber_den_echten_ray() -> void:
	# Wichtig: ueber `_try_interact()` und den Interaktions-Ray, nicht ueber
	# einen direkten Methodenaufruf. Erste Fassung dieses Tests rief
	# `_on_workbench_used()` direkt und war gruen, obwohl E im Spiel nichts
	# getan haette (das Meta hing nur an der Wurzel, der Ray trifft aber den
	# StaticBody — siehe `_call_meta_interact`).
	var main: Node = await _spawn_main()
	var wb: Workbench = main.get("workbench") as Workbench
	var player: Node3D = main.get("player") as Node3D
	assert_not_null(wb, "Werkbank-Logik ist da")
	if wb == null or player == null:
		return
	assert_false(wb.is_open, "startet geschlossen")
	# Spieler schaut die Werkbank an: Kapselmitte (1 m) ueber dem Boden,
	# Werkbank-Oberkante bei 1,0 m.
	var station: Node3D = main.get("workbench_station") as Node3D
	player.look_at(Vector3(station.global_position.x,
		player.global_position.y + 1.0, station.global_position.z), Vector3.UP)
	assert_true(player.call("_call_meta_interact", _body_of(station)),
		"der StaticBody der Werkbank kennt einen Interaktions-Handler")
	player.call("_try_interact")
	assert_true(wb.is_open, "E (ueber den Ray) oeffnet die Werkbank")
	main.call("_on_workbench_used", player)
	assert_false(wb.is_open, "E schliesst sie wieder")


## Gut freit seine Kinder per `free()`; `queue_free()`-Reste wuerden als
## Orphans gemeldet. Ein Frame am Testende raeumt sie weg, damit die
## Orphan-Zahl weiter eine Warnung bleibt und kein Rauschen wird.
func after_each() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## Aufraeumen: der Test schreibt `slot1` beim Speichern-Test nicht, aber
## `SaveSystem.delete_save` im Spielerstart loescht den echten Schnellspeicher
## des Nutzers nicht — der Pfad liegt in `user://`, nicht im Repo. Hier wird
## nur aufgeraeumt, was dieser Test selbst angelegt hat.
func after_all() -> void:
	SaveSystem.delete_save("slot1")


func _body_of(station: Node3D) -> Node:
	return station.get_node_or_null(NodePath("Body"))


func test_aufsatz_erscheint_am_sichtmodell() -> void:
	var main: Node = await _spawn_main()
	var wb: Workbench = main.get("workbench") as Workbench
	var player: Node3D = main.get("player") as Node3D
	assert_not_null(wb, "Werkbank da")
	assert_not_null(player, "Spieler da")
	if wb == null or player == null:
		return
	# Pistole in die Hand.
	var pistole: int = GameState.weapon_index_of("pistol")
	assert_gt(pistole, -1, "Pistole im Rad")
	GameState.select_weapon(pistole)
	GameState.money = 5000
	var holder: Node3D = player.get("weapon_holder") as Node3D
	assert_eq(holder.get_child_count(), 1, "genau ein Sichtmodell in der Hand")
	var meshes_vorher: int = _count_meshes(holder)
	assert_true(wb.mount("pistol", "muzzle_suppressor"), "Daempfer montiert")
	main.call("_refresh_player_view_model")
	assert_eq(holder.get_child_count(), 1,
		"nach dem Neuaufbau immer noch genau ein Modell (kein Stapeln)")
	var meshes_nachher: int = _count_meshes(holder)
	assert_gt(meshes_nachher, meshes_vorher,
		"Aufsatz hat Geometrie am Modell hinzugefuegt (%d -> %d)" % [meshes_vorher, meshes_nachher])


func test_waffe_wechseln_laesst_kein_altes_modell_zurueck() -> void:
	# `queue_free()` allein nimmt das alte Modell erst am Frameende aus dem
	# Baum: gemessen standen nach einem Wechsel zwei Waffen in der Hand, und
	# die Mesh-Kinder des alten Modells blieben als Orphans haengen.
	var main: Node = await _spawn_main()
	var player: Node3D = main.get("player") as Node3D
	if player == null:
		assert_true(false, "kein Spieler")
		return
	var holder: Node3D = player.get("weapon_holder") as Node3D
	for runde in 4:
		GameState.select_weapon(runde % GameState.WEAPONS.size())
		assert_eq(holder.get_child_count(), 1,
			"Runde %d: genau ein Modell in der Hand" % runde)


func test_gebauter_speer_landet_in_der_hand() -> void:
	var main: Node = await _spawn_main()
	var wb: Workbench = main.get("workbench") as Workbench
	var player: Node3D = main.get("player") as Node3D
	if wb == null or player == null:
		assert_true(false, "Szene unvollstaendig")
		return
	var speer: Dictionary = wb.craft_combo("part_broom", "part_knife")
	assert_false(speer.is_empty(), "Speer gebaut")
	var idx: int = GameState.weapon_index_of(String(speer["id"]))
	assert_gt(idx, -1, "Speer ist im Waffenrad")
	GameState.select_weapon(idx)
	var holder: Node3D = player.get("weapon_holder") as Node3D
	assert_eq(holder.get_child_count(), 1, "ein Modell in der Hand")
	var kombi: Node = holder.get_child(0)
	assert_not_null(_find_named(kombi, "Combo_"), "in der Hand steckt die Kombi-Geometrie")


func test_schalldaempfer_verhindert_die_fahndung() -> void:
	# Der eigentliche Nutzen des Daempfers. Vorher stieg die Fahndung bei
	# jedem Schuss, auch mit Aufsatz — der Daempfer war reine Anzeige.
	var main: Node = await _spawn_main()
	var wb: Workbench = main.get("workbench") as Workbench
	var player: CharacterBody3D = main.get("player") as CharacterBody3D
	if wb == null or player == null:
		assert_true(false, "Szene unvollstaendig")
		return
	GameState.select_weapon(GameState.weapon_index_of("pistol"))
	GameState.money = 5000
	# Nach unten schauen, damit der Schuss den Boden trifft: die Fahndung
	# steigt nur bei einem Treffer (so war das System schon vorher).
	player.look_at(player.global_position + Vector3(0.0, -3.0, 0.5), Vector3.UP)
	var vorher: int = GameState.wanted_level
	# Cooldown auf 0: der vorherige Frame kann noch einen Schuss abgegeben
	# haben, und `_process` feuert waehrend des `await` weiter. Gemessen war
	# der ungedaempfte Schuss ein stiller Nichtschuss (Cooldown > 0), was im
	# Test wie "Daempfer wirkt" aussah.
	player.set("_weapon_cooldown", 0.0)
	player.call("_fire")
	var laut: int = GameState.wanted_level
	gut.p("Fahndung ungedaempft: %d -> %d" % [vorher, laut])
	assert_gt(laut, vorher, "ungedaempfter Schuss auf den Boden erhoeht die Fahndung (%d -> %d)" % [vorher, laut])

	GameState.set_wanted(0)
	assert_true(wb.mount("pistol", "muzzle_suppressor"), "Daempfer montiert")
	player.set("_weapon_cooldown", 0.0)
	player.call("_fire")
	assert_eq(GameState.wanted_level, 0,
		"gedaempfter Schuss loest KEINE Fahndung aus (noise_radius 0)")


func test_hud_werkbank_menue_ist_bedienbar() -> void:
	var main: Node = await _spawn_main()
	var wb: Workbench = main.get("workbench") as Workbench
	var hud: Node = main.get("hud") as Node
	if wb == null or hud == null:
		assert_true(false, "Werkbank oder HUD fehlt")
		return
	GameState.money = 5000
	GameState.select_weapon(GameState.weapon_index_of("pistol"))
	assert_true(bool(hud.call("toggle_workbench_menu", wb)), "HUD oeffnet das Menue")
	var panel: Node = hud.get("_wb_panel") as Node
	assert_not_null(panel, "Panel wurde gebaut")
	if panel != null:
		assert_true((panel as CanvasItem).visible, "Panel ist sichtbar")
	var vorher: float = float(GameState.weapon_by_id("pistol")["damage"])
	# Der Klickpfad des Menues, nicht die Werkbank direkt.
	hud.call("_on_wb_mount", "pistol", "muzzle_suppressor")
	assert_lt(float(GameState.weapon_by_id("pistol")["damage"]), vorher,
		"Montage ueber das HUD aendert die Waffe")
	hud.call("_set_wb_tab", "combo")
	assert_eq(String(hud.get("_wb_tab")), "combo", "Reiter Kombi laesst sich waehlen")
	var speer: Dictionary = wb.craft_combo("part_broom", "part_knife")
	assert_false(speer.is_empty(), "Kombi ueber die Werkbank")
	assert_false(bool(hud.call("toggle_workbench_menu", wb)), "HUD schliesst das Menue wieder")


func _find_named(node: Node, part: String) -> Node:
	if String(node.name).begins_with(part):
		return node
	for child: Node in node.get_children():
		var hit: Node = _find_named(child, part)
		if hit != null:
			return hit
	return null


func _count_meshes(node: Node) -> int:
	var n: int = 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		n += 1
	for child: Node in node.get_children():
		n += _count_meshes(child)
	return n
