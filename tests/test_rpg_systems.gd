extends GutTest
## Umfassende Abnahme-Suite fuer das modulare RPG- und Kriminalitaetssystem:
## Fraktionen, Hehlerei/Schwarzgeld, Klamotten, Koerper/Rausch, Waffenbalance,
## Safehouses, Fahndung und SaveSystem v2 + Rausch-Shader.

const SAVE_SLOT := "gut_rpg_v2"
const INTOX_SHADER := "res://shaders/intoxication.gdshader"


func before_each() -> void:
	GameState.reset_session()
	SaveSystem.delete_save(SAVE_SLOT)


func after_each() -> void:
	if get_tree() != null:
		get_tree().paused = false
	SaveSystem.delete_save(SAVE_SLOT)
	GameState.reset_session()


func test_factions_load_and_spillover_dynamics() -> void:
	var fs: FactionSystem = GameState.factions
	assert_not_null(fs, "FactionSystem initialisiert")
	assert_eq(fs.all_ids().size(), 3, "Drei Kernfraktionen geladen")
	var start_left: float = fs.reputation_of("linksautonome")
	var start_clan: float = fs.reputation_of("arab_clan")
	GameState.change_faction_rep("neo_nazis", 40.0, true)
	assert_almost_eq(fs.reputation_of("neo_nazis"), 30.0, 0.01, "Neo-Nazis steigen")
	assert_lte(fs.reputation_of("linksautonome"), start_left - 20.0,
		"Linksautonome sinken durch Rivalen-Spillover")
	assert_lt(fs.reputation_of("arab_clan"), start_clan,
		"Clan sinkt leicht durch Gegenpol")
	GameState.change_faction_rep("neo_nazis", -500.0, false)
	assert_almost_eq(fs.reputation_of("neo_nazis"), FactionSystem.REP_MIN, 0.01,
		"Ruf klemmt sauber bei -100")


func test_wardrobe_slots_milieu_tags_and_armor() -> void:
	var w: WardrobeSystem = GameState.wardrobe
	assert_eq(WardrobeSystem.SLOTS.size(), 5, "5 modulare Slots")
	var base_sig: String = w.outfit_signature()
	GameState.money = 5000
	var r1: Dictionary = GameState.equip_or_buy_clothing("balaclava")
	assert_true(bool(r1.get("ok", false)), "Sturmhaube gekauft")
	assert_true(w.is_masked(), "Maskierung erkannt")
	assert_gt(w.concealment(), 0.35, "Tarnung durch Sturmhaube steigt")
	assert_ne(w.outfit_signature(), base_sig, "Outfit-Signatur geaendert")

	var r2: Dictionary = GameState.equip_or_buy_clothing("vest_light")
	assert_true(bool(r2.get("ok", false)), "Stichschutzweste gekauft")
	assert_gt(w.melee_armor(), 0.15, "Nahkampfschutz aktiv")

	# Fuer klaren Milieu-Wechsel Kopf/Accessoire ablegen und Bomberjacke anziehen
	GameState.equip_or_buy_clothing("none_head")
	GameState.equip_or_buy_clothing("none_acc")
	var r3: Dictionary = GameState.equip_or_buy_clothing("jacket_bomber_black")
	assert_true(bool(r3.get("ok", false)), "Bomberjacke gekauft")
	var aff_right: int = GameState.factions.effective_attitude("neo_nazis", w.milieu_tags())
	var aff_left: int = GameState.factions.effective_attitude("linksautonome", w.milieu_tags())
	assert_gt(aff_right, int(GameState.factions.reputation_of("neo_nazis")),
		"Szene-Outfit hebt Haltung der Rechten")
	assert_lt(aff_left, int(GameState.factions.reputation_of("linksautonome")),
		"Rechte Szene-Kleidung senkt Haltung der Linken")


func test_contraband_fencing_and_laundering_loop() -> void:
	var inv: ContrabandInventory = GameState.inventory
	assert_true(inv.add_loot("stolen_phone", 2, 0.0), "Smartphones eingepackt")
	assert_true(inv.add_loot("watch_luxury", 1, 0.0), "Luxusuhr eingepackt")
	assert_gt(inv.current_weight_kg(), 0.0, "Gewicht steigt")

	# Zu viel Fahndung -> Hehler verweigert
	GameState.set_wanted(4)
	var blocked: Dictionary = GameState.sell_loot_at_fence("fence_alex_alley", "stolen_phone", 1, false)
	assert_false(bool(blocked.get("ok", false)), "Bei 4 Sternen lehnt Alex-Hehler ab")

	# Unter Wanted-Limit -> Schwarzverkauf & Geldwaesche
	GameState.set_wanted(1)
	var money_before: int = GameState.money
	var sold: Dictionary = GameState.sell_loot_at_fence("fence_alex_alley", "stolen_phone", 1, false)
	assert_true(bool(sold.get("ok", false)), "Verkauf fuer Schwarzgeld klappt")
	assert_gt(inv.dirty_cash, 0, "Schwarzgeld im Beutel")
	assert_eq(GameState.money, money_before, "Sauberes Geld noch unveraendert")

	var laundered: Dictionary = GameState.launder_at_fence("fence_alex_alley", inv.dirty_cash)
	assert_true(bool(laundered.get("ok", false)), "Geldwaesche klappt")
	assert_eq(inv.dirty_cash, 0, "Schwarzgeld gewaschen")
	assert_gt(GameState.money, money_before, "Sauberes Geld gestiegen")


func test_fence_panel_sale_button_uses_trade_flow() -> void:
	var inv: ContrabandInventory = GameState.inventory
	assert_true(inv.add_loot("stolen_phone", 1, 0.0), "Smartphone fuer den Hehler eingepackt")
	GameState.set_wanted(1)
	var panels := RpgPanels.new()
	add_child_autofree(panels)
	panels.open_fence("fence_alex_alley")

	var sale_button: Button = null
	for candidate: Node in panels.find_children("*", "Button", true, false):
		var button: Button = candidate as Button
		if button.text.begins_with("Schwarz +"):
			sale_button = button
			break
	assert_not_null(sale_button, "Hehler-Panel zeigt den Schwarzverkauf")
	var dirty_cash_before: int = inv.dirty_cash
	sale_button.pressed.emit()
	assert_eq(inv.loot_count("stolen_phone"), 0, "Button verkauft die Beute")
	assert_gt(inv.dirty_cash, dirty_cash_before, "Verkauf zahlt Schwarzgeld aus")
	assert_false(panels._status_lbl.text.is_empty(), "Ergebnis erscheint im Panelstatus")
	panels.close()


func test_body_status_injuries_substances_and_hangover() -> void:
	var bs: BodyStatusSystem = GameState.body_status
	var base_spd: float = bs.speed_multiplier()
	bs.apply_hit_zone("leg", 65.0, 0.0)
	assert_gt(bs.leg_injury, 0.5, "Beinverletzung spuerbar")
	assert_lt(bs.speed_multiplier(), base_spd - 0.10, "Humpeln bremst Tempo")

	bs.apply_hit_zone("arm", 65.0, 0.0)
	assert_gt(bs.aim_spread_rad(), 0.015, "Armtreffer erzeugt Zielstreuung")

	# Pep uebertuenscht Schmerz kurzfristig & gibt Tempo
	GameState.inventory.add_substance("speed_pep", 1)
	var use_res: Dictionary = GameState.consume_substance("speed_pep")
	assert_true(bool(use_res.get("ok", false)), "Pep konsumiert")
	assert_gt(bs.stim_level, 0.5, "Stimulanz aktiv")
	assert_gt(bs.speed_multiplier(), 0.95, "Pep unterdrueckt Beinschmerz beim Laufen")

	# Verband stoppt Blutung & heilt ohne Hard-Lock
	GameState.inventory.add_substance("bandage", 1)
	bs.apply_hit_zone("torso", 55.0, 0.0)
	assert_gt(bs.bleeding, 0.1, "Blutung aktiv")
	GameState.consume_substance("bandage")
	assert_lt(bs.bleeding, 0.01, "Verband stoppt Blutung")


func test_heat_tracker_outfit_swap_and_safehouse_loop() -> void:
	GameState.money = 25000
	var stars: int = GameState.report_crime_event(30.0, Vector3(10, 0, 10))
	assert_gte(stars, 2, "Schwere Straftat erzeugt Fahndung")
	var old_sig: String = GameState.wardrobe.outfit_signature()

	GameState.equip_or_buy_clothing("hoodie_red")
	var swapped: bool = GameState.heat.notify_outfit_changed(
		GameState.wardrobe.outfit_signature(), true, GameState.wardrobe.concealment())
	assert_true(swapped, "Outfitwechsel ausser Sichtweite senkt Hitze")
	assert_ne(GameState.wardrobe.outfit_signature(), old_sig, "Neue Signatur aktiv")

	# Immobilie kaufen, Ware einlagern, Abtauchen loescht Hitze
	var buy_sh: Dictionary = GameState.buy_safehouse("sh_kreuzberg_keller")
	assert_true(bool(buy_sh.get("ok", false)), "Safehouse gekauft")
	assert_true(GameState.inventory.add_loot("watch_luxury", 1, 0.0), "Beute eingepackt")
	var st_res: Dictionary = GameState.safehouses.store_item(
		"sh_kreuzberg_keller", "watch_luxury", 1, GameState.inventory)
	assert_true(bool(st_res.get("ok", false)), "Beute im Versteck gelagert")
	assert_eq(GameState.inventory.loot_count("watch_luxury"), 0, "Beutel danach leer")

	GameState.rest_in_safehouse("sh_kreuzberg_keller")
	assert_eq(GameState.wanted_level, 0, "Abtauchen im Safehouse loescht Fahndung")
	assert_almost_eq(GameState.heat.heat_points, 0.0, 0.01, "Hitze auf 0")


func test_melee_improvised_weapons_and_save_v2_roundtrip() -> void:
	assert_ne(GameState.weapon_index_of("bottle"), -1, "Bierflasche im Waffenrad")
	assert_ne(GameState.weapon_index_of("pipe"), -1, "Eisenrohr im Waffenrad")
	assert_eq(GameState.weapon_index_of("pistol"), 3, "Bestehende Waffenindizes 0..6 unveraendert")

	var bottle_mesh: Node3D = WeaponBuilder.build_melee_part({"id": "part_bottle", "role": "head"})
	assert_not_null(bottle_mesh, "Flaschen-Mesh baubar")
	bottle_mesh.free()

	GameState.money = 12345
	GameState.change_faction_rep("arab_clan", 35.0, false)
	GameState.inventory.add_dirty_cash(420)
	GameState.inventory.add_loot("car_parts", 2, 0.0)
	GameState.equip_or_buy_clothing("beanie_grey")
	GameState.buy_safehouse("sh_neukoelln_bude")
	assert_true(SaveSystem.save_game(SAVE_SLOT, Vector3(25.0, 1.0, -15.0)), "v2 Save klappt")

	GameState.reset_session()
	assert_eq(GameState.inventory.dirty_cash, 0, "Reset leert Schwarzgeld")
	assert_false(GameState.safehouses.is_owned("sh_neukoelln_bude"), "Reset leert Immobilien")

	assert_true(SaveSystem.load_game(SAVE_SLOT), "v2 Load klappt")
	assert_almost_eq(GameState.factions.reputation_of("arab_clan"), 35.0, 0.01, "Fraktion geladen")
	assert_eq(GameState.inventory.dirty_cash, 420, "Schwarzgeld geladen")
	assert_eq(GameState.inventory.loot_count("car_parts"), 2, "Beute geladen")
	assert_true(GameState.wardrobe.is_owned("beanie_grey"), "Kleidung geladen")
	assert_true(GameState.safehouses.is_owned("sh_neukoelln_bude"), "Safehouse geladen")


func test_intoxication_shader_compiles_for_current_renderer() -> void:
	var sh: Shader = load(INTOX_SHADER)
	assert_not_null(sh, "Rausch-Shader ladbar")
	if sh == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter(&"stim_intensity", 0.5)
	mat.set_shader_parameter(&"alc_intensity", 0.4)
	mat.set_shader_parameter(&"bleed_intensity", 0.3)
	var rect := ColorRect.new()
	rect.material = mat
	add_child_autofree(rect)
	await get_tree().process_frame
	assert_eq(rect.material, mat, "ShaderMaterial bleibt gueltig im Renderer")


func test_world_spots_and_rpg_panels_smoke() -> void:
	var spots := WorldSpots.new()
	add_child_autofree(spots)
	spots.setup()
	assert_eq(spots.fence_nodes.size(), 5, "5 Hehler-Spots in der Welt gebaut")
	assert_eq(spots.safehouse_nodes.size(), 4, "4 Safehouse-Tueren in der Welt gebaut")
	assert_eq(spots.loot_nodes.size(), 6, "6 Beute-Kisten in der Welt gebaut")

	var panels := RpgPanels.new()
	add_child_autofree(panels)
	assert_true(panels.toggle_rpg_menu(), "RPG-Menue oeffnet")
	panels.open_fence("fence_alex_alley")
	assert_true(panels.is_open(), "Hehler-Panel oeffnet")
	panels.open_safehouse("sh_alex_unterschlupf")
	assert_true(panels.is_open(), "Safehouse-Panel oeffnet")
	panels.close()
	assert_false(panels.is_open(), "Panel schliesst sauber")
	get_tree().paused = false


func test_gang_discount_and_police_concealment_cooldown() -> void:
	var dummy_root := Node3D.new()
	add_child_autofree(dummy_root)
	var dummy_player := Node3D.new()
	dummy_player.position = Vector3.ZERO
	add_child_autofree(dummy_player)

	var gang := GangSystem.new()
	add_child_autofree(gang)
	gang.setup(dummy_player, dummy_root)
	assert_eq(gang.effective_cost(), GangSystem.COST, "Neutraler Ruf -> Standardpreis 700 EUR")

	GameState.change_faction_rep("arab_clan", 30.0, false)
	assert_eq(gang.effective_cost(), 560, "Respektierter Ruf beim Clan -> 20% Rabatt (560 EUR)")

	# Polizei-Cooldown beschleunigt sich durch Tarnung und Outfitwechsel
	var pol := PoliceDirector.new()
	add_child_autofree(pol)
	pol.setup(dummy_player)
	GameState.report_crime_event(25.0, Vector3.ZERO)
	GameState.money = 1000
	GameState.equip_or_buy_clothing("balaclava")
	pol._update_contact(1.0)
	assert_gt(pol.contact_timer, 1.5, "Tarnung + Outfitwechsel beschleunigt Fahndungsabbau")

