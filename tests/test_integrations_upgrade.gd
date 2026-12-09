extends GutTest
## Regressions-Suite fuer alle Integrationen (Werkbank 3D, UI-Audio, GLoot-Deal/Konfiszierung,
## neue Fahrzeuge, U-Bahn-Zugmodelle, Park-Brunnen/Buesche, Nachtleben-Moebel, HUD-Kompass/Slots).

const TEST_SLOT: String = "gut_upgrade_slot"


func before_each() -> void:
	GameState.reset_session()
	SaveSystem.delete_save(TEST_SLOT)
	AudioDirector.set_bus_linear(&"Master", 1.0)
	AudioDirector.set_bus_linear(&"SFX", 1.0)
	get_tree().paused = false


func after_each() -> void:
	get_tree().paused = false
	SaveSystem.delete_save(TEST_SLOT)
	AudioDirector.set_bus_linear(&"Master", 1.0)
	AudioDirector.set_bus_linear(&"SFX", 1.0)
	GameState.reset_session()


func test_weapon_builder_attaches_sockets_and_combo() -> void:
	var gun: Node3D = WeaponBuilder.build_firearm("pistol", true, 2, false)
	add_child_autofree(gun)
	var optic_sock: Node = gun.get_node_or_null("Socket_Optic")
	var muzzle_sock: Node = gun.get_node_or_null("Socket_Muzzle")
	assert_not_null(optic_sock, "Socket_Optic existiert")
	assert_not_null(muzzle_sock, "Socket_Muzzle existiert")
	var att: Node3D = WeaponBuilder.build_attachment("optic_reddot")
	optic_sock.add_child(att)
	assert_gt(optic_sock.get_child_count(), 0, "Optic-Aufsatz wird gebaut")
	assert_true(WeaponBuilder.uses_built_in_silencer("pistol", true, 2),
		"Silencer-Variante wird gewaehlt")

	var combo: Node3D = WeaponBuilder.build_combo(
		{"id": "part_bat", "role": "handle"}, {"id": "part_knife", "role": "head"})
	add_child_autofree(combo)
	assert_gt(combo.get_child_count(), 0, "Kombi-Waffe enthaelt 3D-Geometrie")


func test_workbench_panel_has_3d_preview_and_tabs() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	var panel := WorkbenchPanel.new()
	add_child_autofree(panel)
	panel.open_with(wb)
	await get_tree().process_frame
	assert_true(panel.visible, "WorkbenchPanel oeffnet sichtbar")
	var pivot: Node3D = panel.get("_preview_pivot") as Node3D
	var slot: Node3D = panel.get("_weapon_slot") as Node3D
	assert_not_null(pivot, "SubViewport 3D-Pivot gebaut")
	assert_not_null(slot, "SubViewport Waffen-Slot gebaut")
	assert_gt(slot.get_child_count(), 0, "3D-Vorschau zeigt Waffe")
	panel.set_tab("combos")
	await get_tree().process_frame
	assert_eq(panel.current_tab, "combos", "Reiter wechselt auf combos")
	panel.close_panel()
	get_tree().paused = false


func test_audio_director_ui_and_bus_volume() -> void:
	AudioDirector.play_ui(&"ui_click", 0.5)
	AudioDirector.set_bus_linear(&"SFX", 0.42)
	assert_almost_eq(AudioDirector.get_bus_linear(&"SFX"), 0.42, 0.03,
		"SFX-Bus uebernimmt lineare Lautstaerke")
	AudioDirector.set_bus_linear(&"SFX", 1.0)
	assert_almost_eq(AudioDirector.get_bus_linear(&"SFX"), 1.0, 0.03,
		"SFX-Bus laesst sich wiederherstellen")


func test_loot_grid_sell_single_item_and_confiscate_street() -> void:
	var inv := LootGridInventory.new()
	add_child_autofree(inv)
	inv.setup("TestUpgradeInv", 6, 5, 25.0)
	var add_res: Dictionary = inv.try_add_item("copper_cable", 1)
	assert_gt(int(add_res.get("added", 0)), 0, "copper_cable passt ins Raster")
	var list: Array = inv.items()
	assert_gt(list.size(), 0, "Item im Inventar")
	var res: Dictionary = inv.sell_single_item(list[0], true, 0.8)
	assert_true(bool(res.get("ok", false)), "Einzelverkauf erfolgreich")
	assert_gt(int(res.get("payout", 0)), 0, "Einzelverkauf liefert Erloes")

	assert_gt(int(inv.try_add_item("stolen_phone", 1).get("added", 0)), 0,
		"stolen_phone passt ins Raster")
	var removed: int = inv.confiscate_street_items(1.0)
	assert_gt(removed, 0, "Strassenware wird konfisziert")


func test_vehicle_new_racing_skins_preserve_width_and_build_models() -> void:
	for skin: StringName in [&"motorcycle", &"truck_green", &"truck_red"]:
		var vc := VehicleController.new()
		vc.skin = skin
		add_child_autofree(vc)
		await get_tree().process_frame
		assert_almost_eq(vc.chassis_size.x, 1.85, 0.02,
			"Spurbreite bleibt normiert fuer %s" % String(skin))
		var model: Node = vc.get_node_or_null("Body")
		assert_not_null(model, "Fahrzeugmodell gebaut fuer %s" % String(skin))
		assert_gt(model.get_child_count(), 0, "3D-Modell befuellt fuer %s" % String(skin))


func test_transit_ride_builds_train_cars() -> void:
	var ride := TransitRide.new()
	add_child_autofree(ride)
	ride.call("_build_car")
	var car: Node3D = ride.get("_car") as Node3D
	assert_not_null(car, "U-Bahn-Zugknoten erstellt")
	assert_gt(car.get_child_count(), 0, "U-Bahn-Zug enthaelt Wagenmodelle")


func test_park_builder_adds_shrubs_and_fountains() -> void:
	var pb := ParkBuilder.new()
	add_child_autofree(pb)
	await get_tree().process_frame
	var shrubs_found: int = 0
	var fountains_found: int = 0
	for pnode: Node in pb.get_children():
		if pnode.get_node_or_null("ParkShrubs") != null:
			shrubs_found += 1
		if pnode.get_node_or_null("ParkFountain") != null:
			fountains_found += 1
	assert_gt(shrubs_found, 0, "Parks erhalten Grass/Busch-MultiMeshes")
	assert_gt(fountains_found, 0, "Wasserfreie Plaetze/Parks erhalten Brunnen")


func test_nightlife_crowd_builds_furnishings_and_music_player() -> void:
	var builder := NightlifeBuilder.new()
	add_child_autofree(builder)
	var crowd := NightlifeCrowd.new()
	add_child_autofree(crowd)
	crowd.setup(builder)
	await get_tree().process_frame
	assert_not_null(crowd.get_node_or_null("ClubFurnishings"),
		"ClubFurnishings-Gruppe unter NightlifeCrowd gebaut")
	assert_not_null(crowd.get_node_or_null("ClubTechnoPlayer"),
		"ClubTechnoPlayer gebaut")


func test_hud_compass_and_multi_slot_pause_signals() -> void:
	var hud := GameHUD.new()
	add_child_autofree(hud)
	var p := Node3D.new()
	p.position = Vector3(10.0, 1.0, 10.0)
	add_child_autofree(p)
	var missions := MissionSystem.new()
	add_child_autofree(missions)
	missions.setup(p)
	missions.start_mission("alex_first_look")
	hud.setup(p, missions, null)
	await get_tree().process_frame
	var compass: Label = hud.get("_compass_label") as Label
	assert_not_null(compass, "Kompass-Label existiert")
	assert_true(compass.text.contains("Ziel:"),
		"Kompass zeigt aktives Missionsziel (%s)" % compass.text)

	hud.set_save_slots_status({"slot1": true, "slot2": true, "slot3": false})
	assert_true(hud.toggle_pause(), "Pause oeffnet")
	var btns: Dictionary = hud.get("_pause_load_btns") as Dictionary
	assert_false((btns["slot2"] as Button).disabled, "Slot 2 Laden aktiv wenn vorhanden")
	assert_true((btns["slot3"] as Button).disabled, "Slot 3 Laden gesperrt wenn leer")
	var captured: Array = []
	hud.pause_save_slot_requested.connect(func(s: String) -> void: captured.append(s))
	hud.pause_save_slot_requested.emit("slot2")
	assert_eq(captured.size(), 1, "Multi-Slot Save Signal ausloesbar")
	assert_eq(captured[0], "slot2", "Slot-ID uebergeben")
	hud.toggle_pause()
	get_tree().paused = false


func test_city_map_panel_and_gps_waypoint() -> void:
	var hud := GameHUD.new()
	add_child_autofree(hud)
	var p := Node3D.new()
	p.position = Vector3(20.0, 1.0, -15.0)
	add_child_autofree(p)
	hud.setup(p, null, null)
	assert_true(hud.toggle_city_map(), "Stadtplan [M] oeffnet")
	assert_true(hud.is_city_map_open(), "CityMapPanel ist sichtbar")
	hud.city_map.waypoint_changed.emit(Vector3(350.0, 1.0, -400.0))
	assert_ne(hud.custom_waypoint, Vector3.INF, "GPS-Wegpunkt im HUD uebernommen")
	var compass: Label = hud.get("_compass_label") as Label
	assert_true(compass.text.contains("GPS:"),
		"Kompass zeigt GPS-Entfernung (%s)" % compass.text)
	hud.close_city_map()
	await get_tree().process_frame
	assert_false(hud.is_city_map_open(), "Stadtplan schliesst sauber")
	get_tree().paused = false


func test_vehicle_headlights_radio_siren_damage_and_hud() -> void:
	var vc := VehicleController.new()
	vc.skin = &"police"
	add_child_autofree(vc)
	await get_tree().process_frame
	assert_true(vc.toggle_headlights(), "Scheinwerfer schalten ein")
	assert_false(vc.toggle_headlights(), "Scheinwerfer schalten aus")
	assert_eq(vc.cycle_radio(), "90er Berlin Underground", "Radio Sender 1")
	assert_eq(vc.cycle_radio(), "Berlin Techno 130 BPM", "Radio Sender 2")
	assert_eq(vc.cycle_radio(), "Kreuzberg Dancehall", "Radio Sender 3")
	assert_true(vc.cycle_radio().begins_with("Kiez-Tape"), "Radio Sender 4")
	assert_eq(vc.cycle_radio(), "Aus", "Radio wieder aus")
	vc.honk()
	assert_true(vc.siren_on, "Polizeisirene aktiviert per Hupe")
	vc.take_vehicle_damage(75.0)
	assert_almost_eq(vc.vehicle_health, 25.0, 0.1, "Fahrzeugschaden abgezogen")
	assert_not_null(vc.get_node_or_null("DamageSmoke"), "Schadensrauch aktiv unter 35 HP")
	var streams_ok: bool = AudioDirector.get_stream(&"jump_b") != null \
		and AudioDirector.get_stream(&"enemy_attack") != null \
		and AudioDirector.get_stream(&"car_horn") != null \
		and AudioDirector.get_stream(&"radio_techno") != null
	assert_true(streams_ok, "Neue Jump/Attack/Horn/Radio AudioStreams vorhanden")


func test_street_props_tactical_loot_and_spaeti_counter() -> void:
	var cg := ChunkGenerator.new()
	add_child_autofree(cg)
	cg.generate(Vector2i(5, 5))
	assert_not_null(cg.call("_lamp_double_mesh"), "Doppellaterne gebacken")
	assert_not_null(cg.call("_sign_mesh", "res://assets/props/street/Sign_NoParking.glb", "t_np"),
		"Halteverbotsschild gebacken")
	assert_not_null(cg.call("_sign_mesh", "res://assets/props/street/Sign_Triangle.glb", "t_tri"),
		"Warndreieckschild gebacken")

	for pid: String in ["ammo_heavy", "tactical_flash", "tactical_smoke", "flamer_nozzle"]:
		var def: Dictionary = LootDatabase.item_def(pid)
		assert_false(def.is_empty(), "Taktik-Item '%s' vorhanden" % pid)
		assert_true(ResourceLoader.exists(String(def.get("mesh", ""))), "GLB fuer '%s' vorhanden" % pid)

	var pistol_before: int = int(GameState.weapon_by_id("pistol")["ammo"])
	GameState.money = 500
	var buy_res: Dictionary = GameState.buy_ammo_at_spaeti("pistol", 15, 65)
	assert_true(bool(buy_res["ok"]), "Munition am Spaeti gekauft")
	assert_eq(int(GameState.weapon_by_id("pistol")["ammo"]), pistol_before + 15, "Pistolen-Munition erhoeht")

	var opened_fid: Array[String] = []
	var ib := InteriorBuilder.new()
	ib.spaeti_interact_cb = func(_by: Node, fid: String) -> void:
		opened_fid.append(fid)
	add_child_autofree(ib)
	ib.update_streaming(ib.resolved_positions["int_alex_spaeti"] as Vector3)
	var node: Node3D = ib.active_nodes["int_alex_spaeti"] as Node3D
	var counter_body: Node = node.find_child("Interact_counter_bar", true, false)
	assert_not_null(counter_body, "Spaeti-Tresen ist per [E] interaktiv")
	var cb: Callable = counter_body.get_meta(&"on_interact") as Callable
	cb.call(null)
	assert_eq(opened_fid, ["fence_alex_alley"], "Spaeti-Tresen oeffnet passenden Kiosk/Hehler")


func test_expanded_berlin_missions_and_city_map_waypoints() -> void:
	var ms := MissionSystem.new()
	add_child_autofree(ms)
	ms.load_missions()
	assert_eq(ms.missions.size(), 12, "Alle 12 Berliner Missionen geladen")
	var found_finale: Dictionary = {}
	for m: Dictionary in ms.missions:
		if String(m.get("id", "")) == "unter_den_linden_finale":
			found_finale = m
	assert_false(found_finale.is_empty(), "Unter-den-Linden-Finale vorhanden")
	assert_eq((found_finale.get("stages", []) as Array).size(), 3, "Finale hat 3 Etappen")


func test_tactical_grenades_repair_and_ui_audio() -> void:
	var vc := VehicleController.new()
	add_child_autofree(vc)
	await get_tree().process_frame
	vc.take_vehicle_damage(75.0)
	assert_lt(vc.vehicle_health, 30.0, "Fahrzeug stark beschaedigt")
	assert_true(vc.repair_vehicle(), "Fahrzeugreparatur erfolgreich")
	assert_almost_eq(vc.vehicle_health, 100.0, 0.1, "Fahrzeug voll repariert")
	assert_not_null(AudioDirector.get_stream(&"ui_rotate"), "UI Rotate Sound geladen")
	assert_not_null(AudioDirector.get_stream(&"ui_place"), "UI Place Sound geladen")
	assert_not_null(AudioDirector.get_stream(&"ui_remove"), "UI Remove Sound geladen")
	assert_not_null(AudioDirector.get_stream(&"taser_zap"), "Flashbang/Taser Sound geladen")
	assert_eq(TacticalGrenade.glb_path_for("flash"), "res://assets/weapons/grenadeFlash.glb", "Blendgranate GLB")
	assert_eq(TacticalGrenade.glb_path_for("smoke"), "res://assets/weapons/grenadeSmoke.glb", "Nebelgranate GLB")


func test_career_stats_rank_save_and_transit_status() -> void:
	GameState.reset_session()
	GameState.record_stat("missions_completed", 2)
	GameState.record_stat("enemies_defeated", 5)
	GameState.record_stat("vehicles_repaired", 1)
	var rank_before: Dictionary = GameState.underworld_rank()
	assert_gte(int(rank_before["score"]), 600, "Kiez-Rangpunkte berechnet")
	assert_true(SaveSystem.save_game("gut_career"))
	GameState.reset_session()
	assert_eq(int(GameState.stats["missions_completed"]), 0, "Stats nach Reset 0")
	assert_true(SaveSystem.load_game("gut_career", Callable()))
	assert_eq(int(GameState.stats["missions_completed"]), 2, "Missionsstatistik wiederhergestellt")
	assert_eq(int(GameState.stats["enemies_defeated"]), 5, "Gegnerstatistik wiederhergestellt")
	SaveSystem.delete_save("gut_career")

	var tr := TransitRide.new()
	add_child_autofree(tr)
	var net := TransitNetwork.new()
	net.enabled = false
	net.platforms = [
		{"line": "U2", "name": "Alexanderplatz", "center": Vector2(0, 0), "depth": 8.0, "axis": Vector2.RIGHT},
		{"line": "U2", "name": "Klosterstrasse", "center": Vector2(40, 0), "depth": 8.0, "axis": Vector2.RIGHT},
	]
	add_child_autofree(net)
	tr.setup(net)
	tr.current_line = "U2"
	tr.stop_index = 0
	var line_txt: String = tr.status_line()
	assert_true(line_txt.contains("Alexanderplatz"), "Aktuelle Station im U-Bahn-Text")
	assert_true(line_txt.contains("Klosterstrasse"), "Naechster Halt im U-Bahn-Text")

	var panels := RpgPanels.new()
	add_child_autofree(panels)
	panels.call("_set_rpg_tab", "career")
	assert_true(panels._title_lbl.text.contains("Untergrund-Akte"), "Kiez-Akte Tab gerendert")


func test_remaining_weapon_and_workshop_models() -> void:
	for wid_tier: Array in [
		["rifle", 2],
		["launcher", 1],
		["knife", 1],
		["knife", 2],
		["grenade", 2],
		["shotgun", 3],
	]:
		var p: String = WeaponBuilder.variant_model_path(String(wid_tier[0]), false, int(wid_tier[1]), false)
		assert_true(ResourceLoader.exists(p), "Waffen-Variante existiert: %s" % p)
	var mag_ext: Node3D = WeaponBuilder.build_attachment("magazine_extended")
	var mag_quick: Node3D = WeaponBuilder.build_attachment("magazine_quick")
	var machete_part: Node3D = WeaponBuilder.build_melee_part({"id": "part_machete", "role": "head"})
	assert_gt(mag_ext.find_children("*", "MeshInstance3D", true, false).size(), 0, "Sniper-Magazin-Mesh gebaut")
	assert_gt(mag_quick.find_children("*", "MeshInstance3D", true, false).size(), 0, "Schnelllade-Magazin-Mesh gebaut")
	assert_gt(machete_part.find_children("*", "MeshInstance3D", true, false).size(), 0, "Macheten-GLB gebaut")
	mag_ext.free()
	mag_quick.free()
	machete_part.free()
	for pid: String in [
		"tactical_knife", "vintage_grenade", "sniper_ammo",
		"rocket_ammo", "heavy_flamer_barrel", "drum_mag_standard", "drum_mag_mil",
	]:
		var def: Dictionary = LootDatabase.item_def(pid)
		assert_false(def.is_empty(), "Neues Loot-Item '%s' vorhanden" % pid)
		assert_true(ResourceLoader.exists(String(def.get("mesh", ""))), "GLB fuer '%s' existiert" % pid)
	assert_true(ResourceLoader.exists("res://assets/vehicles/models/wheel-default.glb"),
		"Werkstatt-Ersatzrad GLB vorhanden")
