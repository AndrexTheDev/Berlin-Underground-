extends GutTest
## Tests fuer Paket 24-26:
## - SwearSystem (6 GTA-5 Fluch-/Gestenstile, Simlish-Klartext, Polizei/Gang/Zivilist-Reaktionen)
## - NpcActionLibrary Taunt-Posen & NpcBehaviorController Strassen-Schlaegerei / Panik-Timer
## - KenneyIcons Font & GtaRadialWheel (Waffenrad mit Zeitlupe + Fluchrad)
## - GTA-5 HUD-Layout, rechteckiges Radar, 6-Tab PauseMenuPanel & CityMapPanel Schnell-GPS


func _spawn_hud_root() -> GameHUD:
	var hud := GameHUD.new()
	add_child_autofree(hud)
	return hud


func _spawn_mock_player(pos: Vector3 = Vector3.ZERO) -> Node3D:
	var p := Node3D.new()
	p.name = "MockPlayer"
	p.position = pos
	p.add_to_group(&"player")
	add_child_autofree(p)
	return p


func test_swear_styles_and_taunt_simlish_are_pure() -> void:
	assert_eq(SwearSystem.STYLES.size(), 6, "6 GTA-5 Fluch-/Gestenstile")
	for st: Dictionary in SwearSystem.STYLES:
		var act: String = String(st.get("action", ""))
		var mood: String = String(st.get("mood", ""))
		assert_true(NpcActionLibrary.ACTIONS.has(act), "Action %s bekannt" % act)
		var utt: Dictionary = SimlishVoice.generate_utterance(42, mood)
		assert_false(String(utt.get("text", "")).is_empty(), "Simlish fuer %s vorhanden" % mood)
		assert_true(SimlishVoice.is_pure_simlish(String(utt.get("text", ""))),
			"Reines Simlish ohne echte Woerter fuer %s" % mood)
		assert_false(String(utt.get("translation", "")).is_empty(),
			"Klartext-Uebersetzung fuer %s vorhanden" % mood)


func test_swear_taunt_actions_evaluate_and_prop_middle_finger_valid() -> void:
	for act_id: String in ["flip_off_bird", "taunt_aggro", "dismiss_spit", "flex_hood"]:
		var res: Dictionary = NpcActionLibrary.evaluate(act_id, 0.35, 0.2)
		var bones: Dictionary = res.get("bones", {}) as Dictionary
		assert_false(bones.is_empty(), "Pose %s erzeugt Knochenwinkel" % act_id)
		assert_true(bool(res.get("upper_only", false)), "%s ist Oberkoerper-Overlay" % act_id)


func test_swear_reactions_cover_cops_gang_and_panic_crowd() -> void:
	GameState.reset_session()
	GameState.set_wanted(0)
	var player_node: Node3D = _spawn_mock_player(Vector3.ZERO)
	var sw := SwearSystem.new()
	player_node.add_child(sw)
	sw.setup(player_node)

	var cop := HumanoidActor.new()
	cop.is_police = true
	cop.position = Vector3(0, 0, -4)
	add_child_autofree(cop)
	cop.add_to_group(&"police_officers")

	var gang := HumanoidActor.new()
	gang.name = "GangMember_0"
	gang.max_health = 100.0
	gang.health = 70.0
	gang.set_meta(&"gang_member", true)
	gang.position = Vector3(2, 0, -3)
	add_child_autofree(gang)
	gang.add_to_group(&"gang_members")

	var civ := HumanoidActor.new()
	civ.position = Vector3(-2, 0, -4)
	add_child_autofree(civ)
	civ.add_to_group(&"pedestrians")

	var res_cop: Dictionary = sw.perform_swear("cop_bait")
	assert_true(bool(res_cop.get("ok", false)))
	assert_gte(int(res_cop.get("police_wanted", 0)), 1, "Bullen-Koeder loest Polizei-Reaktion aus")
	assert_gte(GameState.wanted_level, 1, "Bullen-Koeder erhoeht Fahndungssterne")

	var res_gang: Dictionary = sw.perform_swear("flex_hood")
	assert_gte(int(res_gang.get("gang_cheered", 0)), 1, "Kiez-Ansage pusht eigene Gang")
	assert_gt(gang.health, 70.0, "Kiez-Ansage heilt Gang-Moral/HP leicht")

	var res_panic: Dictionary = sw.perform_swear("panic_yell")
	assert_gte(int(res_panic.get("panicked", 0)), 1, "Chaos-Schrei versetzt Passanten in Panik")
	assert_true(civ.is_panicked, "Passant ist im Panikzustand")
	assert_gte(int(GameState.stats.get("swears_uttered", 0)), 3, "Statistik zaehlt Flueche mit")


func test_faction_swear_aggro_holds_hostile_tier() -> void:
	GameState.ensure_rpg_systems()
	var player_node: Node3D = _spawn_mock_player(Vector3(0, 0, 0))
	var fd := FactionDirector.new()
	add_child_autofree(fd)
	fd.player = player_node
	var actor := HumanoidActor.new()
	actor.position = Vector3(0, 0, 50)
	add_child_autofree(actor)
	actor.set_meta(&"faction_id", "arab_clan")
	actor.set_meta(&"swear_aggro_until", Time.get_ticks_msec() + 12000)
	fd._tick_actor_behavior(actor, "arab_clan", "neutral", 0.25)
	assert_true(actor.is_hostile, "Fraktionsmitglied bleibt nach Beleidigung feindlich")


func test_kenney_icons_and_gta_radial_wheels_and_slowmo() -> void:
	Engine.time_scale = 1.0
	var lbl := Label.new()
	add_child_autofree(lbl)
	KenneyIcons.apply_to_label(lbl, KenneyIcons.STAR, 20, Color.GOLD, "★")
	assert_eq(lbl.text, KenneyIcons.STAR, "Kenney-Glyph gesetzt")
	assert_not_null(KenneyIcons.get_font(), "Kenney Icon Font geladen")

	var wheel := GtaRadialWheel.new()
	add_child_autofree(wheel)
	var chosen: Array = []
	wheel.item_chosen.connect(func(idx: int, id: String) -> void:
		chosen.append([idx, id]))

	wheel.open_weapons(GameState.weapon_index)
	assert_true(wheel.visible, "Waffenrad geoeffnet")
	assert_lt(Engine.time_scale, 0.5, "Waffenrad aktiviert GTA-5-Zeitlupe")
	assert_eq(wheel.get_item_count(), GameState.WEAPONS.size(), "Alle Waffen im Rad")
	wheel.close_wheel(true)
	assert_false(wheel.visible, "Waffenrad geschlossen")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Zeitlupe nach Schliessen sauber auf 1.0")
	assert_eq(chosen.size(), 1, "Auswahl-Signal beim Bestaetigen emittiert")

	chosen.clear()
	wheel.open_swears(1)
	assert_true(wheel.visible, "Fluchrad geoeffnet")
	assert_almost_eq(Engine.time_scale, 1.0, 0.001, "Fluchrad behaelt Echtzeit (1.0)")
	assert_eq(wheel.get_item_count(), 6, "6 Gesten im Fluchrad")
	wheel.close_wheel(true)
	assert_eq(chosen.size(), 1, "Fluchrad-Signal beim Bestaetigen emittiert")


func test_hud_gta5_layout_wheels_and_pause_map_bridge() -> void:
	GameState.reset_session()
	var hud: GameHUD = _spawn_hud_root()
	var minimap: Control = hud.get("_minimap") as Control
	assert_not_null(minimap)
	assert_gt(minimap.size.x, minimap.size.y, "GTA-5 Radar ist breiter als hoch (rechteckig)")
	assert_not_null(hud.get("_swear_label"), "Fluch-/Gesten-Badge im HUD sichtbar")

	hud.open_weapon_wheel()
	var ww: GtaRadialWheel = hud.get("_weapon_wheel") as GtaRadialWheel
	assert_not_null(ww)
	assert_true(ww.visible, "HUD oeffnet Waffenrad")
	hud.close_weapon_wheel(false)
	assert_false(ww.visible)

	hud.open_swear_wheel()
	var sw_wheel: GtaRadialWheel = hud.get("_swear_wheel") as GtaRadialWheel
	assert_not_null(sw_wheel)
	assert_true(sw_wheel.visible, "HUD oeffnet Fluchrad")
	hud.close_swear_wheel(false)
	assert_false(sw_wheel.visible)

	hud.toggle_pause()
	var pause_p: PauseMenuPanel = hud.get("_pause_panel") as PauseMenuPanel
	assert_not_null(pause_p)
	assert_eq(pause_p.tabs_bar.get_child_count(), 6, "6 horizontale GTA-5 Pause-Tabs")
	pause_p.open_map_requested.emit()
	assert_false(hud.paused, "Pause geschlossen beim Wechsel in Karte")
	assert_true(hud.is_city_map_open(), "CityMapPanel ueber Pause-KARTE geoeffnet")
	hud.close_city_map()
	get_tree().paused = false


func test_project_has_swear_and_weapon_wheel_inputs() -> void:
	assert_true(InputMap.has_action("swear_taunt"), "Input-Aktion swear_taunt registriert")
	assert_true(InputMap.has_action("weapon_wheel"), "Input-Aktion weapon_wheel registriert")
	assert_false(InputMap.action_get_events("swear_taunt").is_empty())
	assert_false(InputMap.action_get_events("weapon_wheel").is_empty())
