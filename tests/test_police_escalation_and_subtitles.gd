extends GutTest
## Tests fuer Paket 21 & 22:
##   1. Live HUD-Untertitel-Leiste zeigt Simlish-Uebersetzungen verstaendlich an.
##   2. Polizei-Eskalation (K9-Spuerhunde ab 3 Sternen, Strassensperren ab 4, SEK ab 5).


func before_each() -> void:
	GameState.reset_session()


func test_hud_subtitle_bar_displays_near_translation_and_filters_far_npcs() -> void:
	var hud := GameHUD.new()
	var p := Node3D.new()
	p.position = Vector3.ZERO
	add_child_autofree(p)
	add_child_autofree(hud)
	await get_tree().process_frame
	hud.setup(p, null, null)

	# Weit entfernter Passant (> 24 m) soll das HUD nicht zuspammen
	GameState.emit_subtitle("Kiez-Bewohner", "Zu weit weg", "chat", 2.0, Vector3(60, 0, 0))
	assert_eq(hud.current_subtitle_text(), "", "Entfernte NPCs erzeugen keinen HUD-Untertitel")

	# Naher Polizist erscheint sofort lesbar im HUD-Untertitel
	GameState.emit_subtitle("Polizei", "Polizeikontrolle — sofort stehen bleiben!",
		"police", 2.5, Vector3(0, 0, 12))
	var shown: String = hud.current_subtitle_text()
	assert_true(shown.contains("Polizei"), "Untertitel nennt Sprecher")
	assert_true(shown.contains("Polizeikontrolle"), "Untertitel zeigt klare deutsche Aussage")


func test_npc_speak_simlish_emits_translated_hud_subtitle() -> void:
	var hud := GameHUD.new()
	var p := Node3D.new()
	p.position = Vector3.ZERO
	var npc := HumanoidActor.new()
	npc.is_police = true
	npc.position = Vector3(0, 0, 8)
	add_child_autofree(p)
	add_child_autofree(hud)
	add_child_autofree(npc)
	await get_tree().process_frame
	hud.setup(p, null, null)

	var utt: Dictionary = npc.speak_simlish("police", 2.0)
	var trans: String = String(utt.get("translation", ""))
	assert_false(trans.is_empty(), "NPC liefert deutsche Uebersetzung")
	assert_true(hud.current_subtitle_text().contains(trans),
		"HUD-Untertitel zeigt exakt die gesprochene Uebersetzung des NPC")


func test_police_escalation_spawns_k9_roadblocks_and_sek_and_cleans_up() -> void:
	var pd := PoliceDirector.new()
	var p := Node3D.new()
	p.position = Vector3.ZERO
	add_child_autofree(p)
	add_child_autofree(pd)
	await get_tree().process_frame
	pd.setup(p)

	GameState.set_wanted(3)
	pd._ensure_strength()
	assert_eq(pd.k9_count(), 1, "Ab 3 Sternen spawnt 1 K9-Polizeihund")
	assert_eq(pd.roadblock_count(), 0, "Bei 3 Sternen noch keine Strassensperre")

	# K9-Hund nimmt Treffer entgegen und stirbt bei 0 HP
	var k9: PoliceK9Unit = pd.k9_units[0]
	k9.apply_hit({"damage": 100.0})
	assert_true(k9.dead, "K9-Hund kann im Gefecht ausgeschaltet werden")

	GameState.set_wanted(4)
	pd._ensure_strength()
	assert_gte(pd.roadblock_count(), 1, "Ab 4 Sternen steht mindestens 1 Polizei-Strassensperre")

	GameState.set_wanted(5)
	pd._ensure_strength()
	assert_eq(pd.k9_count(), 2, "Bei 5 Sternen laufen 2 K9-Polizeihunde")
	var has_sek: bool = false
	for off: HumanoidActor in pd.officers:
		if off != null and is_instance_valid(off) and bool(off.get_meta(&"sek_unit", false)):
			has_sek = true
			assert_gte(off.max_health, 250.0, "SEK-Einheit traegt Panzerung")
	assert_true(has_sek, "Bei 5 Sternen ruecken SEK-Einheiten aus")

	GameState.set_wanted(0)
	await get_tree().process_frame
	assert_eq(pd.officer_count(), 0, "Beamte werden bei 0 Sternen abgebaut")
	assert_eq(pd.k9_count(), 0, "K9-Einheiten werden bei 0 Sternen abgebaut")
	assert_eq(pd.roadblock_count(), 0, "Strassensperren werden bei 0 Sternen abgebaut")
