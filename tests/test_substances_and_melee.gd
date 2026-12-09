extends GutTest
## Verifiziert das Ab-18 Substanzsystem (Tabak, Alkohol, Cannabis, Kokain,
## Ecstasy): Katalog, Konsum, BodyStatus-Werte, Animationen/Props, Sounds,
## Rausch-Shader-Parameter und Inventar-Abgleich.


func before_each() -> void:
	GameState.reset_session()


func after_each() -> void:
	for c: Node in get_children():
		if String(c.name).begins_with("ThrownMelee"):
			c.free()
	if get_tree() != null and get_tree().root != null:
		for c: Node in get_tree().root.get_children():
			if String(c.name).begins_with("ThrownMelee"):
				c.free()
	GameState.reset_session()


func test_all_adult_substances_exist_and_have_effects() -> void:
	var bs: BodyStatusSystem = GameState.body_status
	assert_not_null(bs, "BodyStatusSystem initialisiert")
	for sid: String in [
		"tobacco_cigarette", "cannabis_joint", "cocaine_line",
		"ecstasy_pill", "vodka_shot", "beer_spaeti",
	]:
		var d: Dictionary = bs.substance_def(sid)
		assert_false(d.is_empty(), "Substanz %s im Katalog" % sid)
		assert_true(NpcActionLibrary.has_action(String(d.get("anim", ""))),
			"Animation fuer %s existiert in NpcActionLibrary" % sid)

	# 1) Tabak
	var r_tab: Dictionary = GameState.consume_substance_id("tobacco_cigarette")
	assert_true(bool(r_tab.get("ok", false)), "Tabak konsumiert")
	assert_gt(bs.tobacco_level, 0.4, "Nikotin-Level aktiv")

	# 2) Cannabis
	var r_weed: Dictionary = GameState.consume_substance_id("cannabis_joint")
	assert_true(bool(r_weed.get("ok", false)), "Joint konsumiert")
	assert_gt(bs.weed_level, 0.5, "Cannabis-Rausch aktiv")
	assert_lt(bs.speed_multiplier(), 1.0, "Cannabis verlangsamt leicht")

	# 3) Kokain
	var r_coke: Dictionary = GameState.consume_substance_id("cocaine_line")
	assert_true(bool(r_coke.get("ok", false)), "Kokain konsumiert")
	assert_gt(bs.stim_level, 0.7, "Kokain-Stimulanz stark aktiv")
	assert_gt(bs.melee_damage_multiplier(), 1.20, "Kokain pusht Nahkampfschaden")

	# 4) Ecstasy
	var r_mdma: Dictionary = GameState.consume_substance_id("ecstasy_pill")
	assert_true(bool(r_mdma.get("ok", false)), "Ecstasy konsumiert")
	assert_gt(bs.ecstasy_level, 0.6, "Ecstasy-Level aktiv")

	# 5) Alkohol (Wodka — isoliert gemessen ohne Beruhiger-Stack)
	GameState.reset_session()
	var r_alc: Dictionary = GameState.consume_substance_id("vodka_shot")
	assert_true(bool(r_alc.get("ok", false)), "Wodka konsumiert")
	assert_gt(bs.alc_level, 0.4, "Alkohol-Pegel aktiv")
	assert_gt(bs.aim_spread_rad(), 0.012, "Alkohol erhoeht Streuung")


func test_substance_props_sounds_and_shader_compile() -> void:
	for prop_id: String in ["cigarette", "joint", "vodka_bottle", "rolled_note", "pill_bag"]:
		var act: String = {
			"cigarette": "smoke_cigarette",
			"joint": "smoke_joint",
			"vodka_bottle": "drink_alcohol",
			"rolled_note": "snort_cocaine",
			"pill_bag": "swallow_pill",
		}[prop_id]
		var pose: Dictionary = NpcActionLibrary.evaluate(act, 0.4, 0.0)
		assert_eq(String(pose.get("prop", "")), prop_id, "Pose %s nutzt Prop %s" % [act, prop_id])
		assert_false((pose.get("bones", {}) as Dictionary).is_empty(), "Pose %s bewegt Knochen" % act)

	for sname: StringName in [&"lighter_flick", &"snort_inhale", &"pill_swallow", &"cough", &"smoke_inhale"]:
		assert_true(AudioDirector._streams.has(sname), "Synthetischer Sound %s vorhanden" % String(sname))

	var sh: Shader = load("res://shaders/intoxication.gdshader")
	assert_not_null(sh, "Rausch-Shader ladbar")
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter(&"weed_intensity", 0.65)
	mat.set_shader_parameter(&"ecstasy_intensity", 0.70)
	var rect := ColorRect.new()
	rect.material = mat
	add_child_autofree(rect)
	await get_tree().process_frame
	assert_eq(rect.material, mat, "Erweiterter Intox-Shader bleibt gueltig")


func test_body_status_save_roundtrip_preserves_new_levels() -> void:
	GameState.consume_substance_id("tobacco_cigarette")
	GameState.consume_substance_id("cannabis_joint")
	GameState.consume_substance_id("ecstasy_pill")
	var d: Dictionary = GameState.body_status.to_dict()
	var restored := BodyStatusSystem.new()
	restored.from_dict(d)
	assert_almost_eq(restored.tobacco_level, GameState.body_status.tobacco_level, 0.001, "Tabak gespeichert")
	assert_almost_eq(restored.weed_level, GameState.body_status.weed_level, 0.001, "Cannabis gespeichert")
	assert_almost_eq(restored.ecstasy_level, GameState.body_status.ecstasy_level, 0.001, "Ecstasy gespeichert")


func test_melee_combo_block_parry_dodge_and_grapple() -> void:
	var p := PlayerController.new()
	add_child_autofree(p)
	p.global_position = Vector3(0.0, 0.2, 0.0)
	var foe := HumanoidActor.new()
	foe.role = HumanoidActor.Role.GUARD
	foe.is_hostile = true
	add_child_autofree(foe)
	foe.global_position = Vector3(0.0, 0.2, -1.25)
	await get_tree().physics_frame

	assert_not_null(p.melee_combat, "MeleeCombatSystem am PlayerController")
	var mc: MeleeCombatSystem = p.melee_combat

	# 1) Block & Perfektes Parieren
	mc.set_blocking(true)
	assert_true(mc.blocking, "Block aktiviert")
	var parry_res: Dictionary = mc.absorb_incoming_hit({
		"damage": 20.0, "source": &"fists", "attacker": foe,
	})
	assert_true(bool(parry_res.get("parried", false)), "Fruehes Blocken triggert Perfektes Parieren")
	assert_lt(float(parry_res.get("damage", 20.0)), 3.0, "Parade drueckt Schaden auf 10%")
	assert_gt(mc.counter_timer, 0.5, "Konterfenster nach Parade geoeffnet")
	assert_true(foe.is_knocked_down(), "Parierter Angreifer kurz gestunnt")
	foe.get_up(true)

	# 2) Ausweichrolle I-Frames
	assert_true(mc.try_dodge(Vector3.LEFT), "Ausweichrolle erfolgreich")
	var dodge_res: Dictionary = mc.absorb_incoming_hit({"damage": 50.0, "source": &"fists", "attacker": foe})
	assert_true(bool(dodge_res.get("evaded", false)), "Ausweichrolle hat kurze I-Frames")
	assert_almost_eq(float(dodge_res.get("damage", 1.0)), 0.0, 0.001, "Kein Schaden waehrend Ausweichrolle")

	# 3) 3-Schlag-Kombo
	var fists: Dictionary = GameState.weapon_by_id("fists")
	var hp_start: float = foe.health
	mc.perform_attack(fists, false)
	assert_eq(mc.combo_step, 1, "Kombo-Stufe 1 nach Jab")
	mc.perform_attack(fists, false)
	assert_eq(mc.combo_step, 2, "Kombo-Stufe 2 nach Hook")
	mc.perform_attack(fists, false)
	assert_eq(mc.combo_step, 0, "Kombo zurueckgesetzt nach Finisher")
	assert_lt(foe.health, hp_start, "3-Hit-Kombo schaedigt Gegner spuerbar")
	foe.get_up(true)

	# 4) Clinch/Griff & Wegstossen
	foe.global_position = Vector3(0.0, 0.2, -1.25)
	assert_true(mc.try_grapple_or_shove(), "Clinch packt nahen Gegner")
	assert_eq(mc.grappled_actor, foe, "Gegner im Griff gespeichert")
	assert_true(mc.try_grapple_or_shove(), "Zweiter Druck stoesst gegriffenen Gegner weg")
	assert_null(mc.grappled_actor, "Griff nach Stoss geloest")

	# 5) Flasche werfen
	var bottle: Dictionary = GameState.weapon_by_id("bottle")
	assert_true(mc.throw_melee_weapon(bottle), "Bierflasche ballistisch geworfen")
	for sname: StringName in [&"melee_block", &"melee_counter", &"bottle_smash", &"grapple_grab", &"hostage_grab", &"police_standoff"]:
		assert_true(AudioDirector._streams.has(sname), "Nahkampf/Geisel-Sound %s vorhanden" % String(sname))


func test_hostage_shield_witness_panic_and_standoff() -> void:
	var p := PlayerController.new()
	add_child_autofree(p)
	p.global_position = Vector3(0.0, 0.2, 0.0)
	var hostage := HumanoidActor.new()
	hostage.role = HumanoidActor.Role.CIVILIAN
	add_child_autofree(hostage)
	hostage.global_position = Vector3(0.0, 0.2, -1.1)
	var witness := HumanoidActor.new()
	witness.role = HumanoidActor.Role.CIVILIAN
	witness.add_to_group(&"pedestrians")
	add_child_autofree(witness)
	witness.global_position = Vector3(6.0, 0.2, -4.0)
	var cop_dir := PoliceDirector.new()
	add_child_autofree(cop_dir)
	cop_dir.setup(p)
	await get_tree().physics_frame

	assert_not_null(p.hostage_system, "HostageSystem am PlayerController")
	var hs: HostageSystem = p.hostage_system
	assert_true(hs.try_toggle_hostage(), "Geiselnahme packt nahen Zivilisten")
	assert_true(hs.is_holding_hostage(), "Geisel aktiv gehalten")
	assert_true(witness.is_panicked, "Zeuge in 20m Umkreis geraet sofort in Panik")
	assert_gte(GameState.wanted_level, 1, "Geiselnahme loest Fahndung aus")

	# Schutzschild faengt Frontalschuss auf Geisel ab
	var p_hp: float = p.health
	var h_hp: float = hostage.health
	p.apply_hit({"damage": 25.0, "source": &"police", "direction": Vector3(0.0, 0.0, 1.0)})
	assert_almost_eq(p.health, p_hp, 0.1, "Geiselschild fängt Frontalschuss auf Spieler ab")
	assert_lt(hostage.health, h_hp, "Geisel nimmt Treffer als Schild")

	# Freilassen beendet Geiselnahme sauber
	hs.release_hostage(false)
	assert_false(hs.is_holding_hostage(), "Geisel sauber freigelassen")

	# Zweite Runde: Exekution toetet Geisel und eskaliert Wanted
	hostage.health = 100.0
	hostage.global_position = Vector3(0.0, 0.2, -0.9)
	assert_true(hs.grab_hostage(hostage), "Erneut Geisel genommen")
	var w_before: int = GameState.wanted_level
	assert_true(hs.execute_hostage(), "Exekution der Geisel moeglich")
	assert_true(hostage.dead, "Geisel nach Exekution tot")
	assert_gt(GameState.wanted_level, w_before, "Exekution eskaliert Fahndungslevel")
	cop_dir.reset()


func test_side_contracts_and_adult_simlish_moods() -> void:
	var sc: SideContractsSystem = GameState.side_contracts
	assert_not_null(sc, "SideContractsSystem initialisiert")
	assert_gte(sc.all_contracts().size(), 6, "Mindestens 6 Kiez-Nebenauftraege vorhanden")
	assert_true(sc.start_contract("sc_rausch_kurier"), "Nebenauftrag startet")
	var m_before: int = GameState.money
	GameState.consume_substance_id("cannabis_joint")
	GameState.consume_substance_id("tobacco_cigarette")
	assert_eq(sc.active_id, "", "Nebenauftrag nach Abschluss abgeschlossen")
	assert_gt(GameState.money, m_before, "Nebenauftrag schuettet sauberes Geld aus")
	assert_gt(GameState.inventory.dirty_cash, 0, "Nebenauftrag schuettet Schwarzgeld aus")

	for mood: String in ["high", "hostage", "threat", "deal"]:
		var utt: Dictionary = SimlishVoice.generate_utterance(42, mood)
		assert_true(SimlishVoice.is_pure_simlish(String(utt.get("text", ""))),
			"Neuer Simlish-Mood %s bleibt reines Simlish" % mood)



