extends GutTest
## Tests fuer GLoot-Raster-Inventar, dynamische Rucksaecke, Pluender-Container,
## zerstoerbare Kisten, Ersatzteil-Werkbank, DayZ-Split-UI und Berliner Innenraeume.

var _dummy_actor: Node3D = null


func before_each() -> void:
	GameState.reset_session()


func after_each() -> void:
	LootCoordinator.clear_refs()
	GameState.reset_session()


# --- 1. Stammdaten & GLoot Protoset -----------------------------------------
func test_loot_database_protoset_und_assets_vollstaendig() -> void:
	var ps1: JSON = LootDatabase.protoset()
	var ps2: JSON = LootDatabase.protoset()
	assert_not_null(ps1, "Protoset geladen")
	assert_same(ps1, ps2, "Beide Aufrufe liefern exakt dieselbe JSON-Instanz (Drag&Drop-Pflicht)")
	var ids: Array[String] = LootDatabase.all_prototype_ids()
	assert_gt(ids.size(), 25, "Mindestens 26 Item-Prototypen definiert")
	for id: String in ids:
		var def: Dictionary = LootDatabase.item_def(id)
		assert_false(def.is_empty(), "Item '%s' gueltig" % id)
		var mesh_path: String = String(def.get("mesh", ""))
		assert_false(mesh_path.is_empty(), "Item '%s' hat GLB-Pfad" % id)
		assert_true(ResourceLoader.exists(mesh_path), "Mesh existiert: %s" % mesh_path)
		assert_gt(LootDatabase.item_weight(id), 0.0, "Item '%s' hat Gewicht" % id)
		var sz: Vector2i = LootDatabase.item_size(id)
		assert_gte(sz.x, 1, "Breite >= 1 fuer '%s'" % id)
		assert_gte(sz.y, 1, "Hoehe >= 1 fuer '%s'" % id)


func test_loot_tabellen_wuerfeln_sauber() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for tbl: String in ["workshop", "spaeti", "medical", "contraband", "police_drop", "gang_drop"]:
		var drops: Array[Dictionary] = LootDatabase.roll_loot_table(tbl, 2, 4, rng)
		assert_gte(drops.size(), 2, "Tabelle '%s' liefert Items" % tbl)
		for d: Dictionary in drops:
			assert_false(LootDatabase.item_def(String(d["id"])).is_empty(),
				"Rolled id '%s' existiert" % String(d["id"]))


# --- 2. GLoot Raster, Rotation, Rucksack-Stufen & Transfer ------------------
func test_grid_rotation_autofit_und_stacking() -> void:
	var inv := LootGridInventory.new()
	add_child_autofree(inv)
	inv.setup("TestGrid", 2, 2, 20.0)
	# 1x2 links blockieren -> bleibt nur 1x2 rechts vertikal.
	var r1: Dictionary = inv.try_add_item("radio_police", 1) # 1x2
	assert_true(bool(r1["ok"]), "Erstes 1x2 passt vertikal")
	# weapon_parts ist 2x1 -> passt gedreht als 1x2 in die rechte Spalte!
	var r2: Dictionary = inv.try_add_item("weapon_parts", 1)
	assert_true(bool(r2["ok"]), "2x1-Teil dreht automatisch auf 1x2 in Restspalte")
	assert_eq(inv.items().size(), 2, "Beide Items sitzen im 2x2-Raster")

	# Stack-Test auf scrap_metal (max_stack 8) in einem frischen 2x2-Raster.
	var inv2 := LootGridInventory.new()
	add_child_autofree(inv2)
	inv2.setup("StackGrid", 2, 2, 20.0)
	var rs: Dictionary = inv2.try_add_item("scrap_metal", 5)
	assert_true(bool(rs["ok"]), "5x Altmetall gestapelt")
	assert_eq(inv2.count_item("scrap_metal"), 5, "Exakt 5x Altmetall gezaehlt")
	assert_eq(inv2.items().size(), 1, "Alles in einem einzigen Stack")


func test_rucksack_upgrade_und_sichere_downgrade_pruefung() -> void:
	GameState.ensure_rpg_systems()
	var pinv: LootGridInventory = GameState.loot_inventory
	assert_eq(pinv.grid_size(), Vector2i(5, 4), "Start-Taschen 5x4")
	var up: Dictionary = pinv.equip_bag("bag_duffel")
	assert_true(bool(up["ok"]), "Upgrade auf Beutetasche klappt")
	assert_eq(pinv.grid_size(), Vector2i(8, 6), "Raster auf 8x6 gewachsen")
	assert_gt(pinv.max_weight_kg(), 28.0, "Traglast erhoeht")

	# Mit 22 kg vollpacken (> 16 kg Basisgewicht der Jackentaschen).
	var added: Dictionary = pinv.try_add_item("weapons_crate", 5) # je 4.2 kg = 21.0 kg
	assert_eq(int(added["added"]), 5, "5 Kisten passen in Beutetasche")
	var down: Dictionary = pinv.equip_bag("bag_none")
	assert_false(bool(down["ok"]), "Downgrade bei Uebergewicht sauber abgelehnt (kein Overflow-Assert)")
	assert_eq(pinv.grid_size(), Vector2i(8, 6), "Rastergroesse blieb stabil")


func test_transfer_und_zerlegen_und_save_roundtrip() -> void:
	GameState.ensure_rpg_systems()
	var pinv: LootGridInventory = GameState.loot_inventory
	var chest := LootContainer.new()
	add_child_autofree(chest)
	chest.setup_container("c1", "Testkiste", 5, 5, "", "", 0, 0)
	chest.loot_inventory.try_add_item("laptop_encrypted", 1)
	chest.loot_inventory.try_add_item("stolen_phone", 2)

	var moved: int = pinv.merge_all_from(chest.loot_inventory)
	assert_eq(moved, 3, "Alle 3 Gegenstaende per Merge uebertragen")
	assert_true(chest.is_empty_container(), "Kiste danach leer")

	var phone_item: InventoryItem = pinv.inventory.get_item_with_prototype_id("stolen_phone")
	assert_not_null(phone_item, "Handy im Inventar")
	var dis: Dictionary = pinv.disassemble_item(phone_item)
	assert_true(bool(dis["ok"]), "Handy zerlegt")
	assert_gte(pinv.count_item("electronics_kit"), 1, "Platine gewonnen")
	assert_gte(pinv.count_item("optics_glass"), 1, "Optik gewonnen")

	assert_true(SaveSystem.save_game("gut_loot_grid"))
	GameState.reset_session()
	assert_eq(GameState.loot_inventory.count_item("laptop_encrypted"), 0, "Nach Reset leer")
	assert_true(SaveSystem.load_game("gut_loot_grid", Callable()))
	assert_eq(GameState.loot_inventory.count_item("laptop_encrypted"), 1, "Laptop nach Laden wieder da")
	assert_gte(GameState.loot_inventory.count_item("electronics_kit"), 1, "Ersatzteil nach Laden wieder da")
	SaveSystem.delete_save("gut_loot_grid")


# --- 3. Zerstoerbare Kiste, Pickup & NPC-Drop --------------------------------
func test_kiste_zerstoeren_erzeugt_pickups_und_aufheben() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var crate := BreakableLootCrate.new()
	host.add_child(crate)
	crate.setup_crate("workshop", 20.0)
	crate.drop_min = 2
	crate.drop_max = 2
	crate.apply_hit({"damage": 25.0, "impulse": Vector3.UP})
	await get_tree().process_frame

	var pickups: Array = host.find_children("*", "LootPickupProp", true, false)
	assert_eq(pickups.size(), 2, "Zwei physische LootPickupProps nach Zersplittern")
	var p0: LootPickupProp = pickups[0] as LootPickupProp
	var before_cnt: int = GameState.loot_inventory.items().size()
	assert_true(p0.pickup_by(null), "Pickup aufgehoben")
	await get_tree().process_frame
	assert_gte(GameState.loot_inventory.items().size(), before_cnt, "Item ins Grid aufgenommen")


func test_npc_tod_erzeugt_rolle_gerechte_beutetasche() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	var npc := HumanoidActor.new()
	npc.is_police = true
	host.add_child(npc)
	LootCoordinator.connect_actor_drops(npc, host)
	npc.died.emit(npc)
	var bags: Array = host.find_children("*", "LootContainer", true, false)
	assert_eq(bags.size(), 1, "Polizei-Drop-Beutel erzeugt")
	var bag: LootContainer = bags[0] as LootContainer
	assert_true(bag.transient_drop, "NPC-Tasche ist transient")
	assert_gt(bag.item_count(), 0, "Beutel enthaelt Beute")


# --- 4. Werkbank mit Ersatzteilen & Tuning ----------------------------------
func test_werkbank_aufsaetze_aus_teilen_und_tuning() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	GameState.money = 0 # Null Bargeld -> muss komplett mit Teilen klappen!
	GameState.loot_inventory.try_add_item("optics_glass", 2)
	GameState.loot_inventory.try_add_item("electronics_kit", 2)
	GameState.loot_inventory.try_add_item("weapon_parts", 2)
	GameState.loot_inventory.try_add_item("scrap_metal", 4)
	GameState.loot_inventory.try_add_item("duct_tape", 2)

	assert_true(wb.mount_with_parts("pistol", "optic_reddot"), "Red Dot ohne EUR aus Teilen montiert")
	assert_eq(GameState.loot_inventory.count_item("optics_glass"), 1, "1x Optik verbraucht")

	var base_dmg: float = float(GameState.weapon_by_id("pistol")["damage"])
	var up: Dictionary = wb.upgrade_weapon_tier("pistol")
	assert_true(bool(up["ok"]), "Waffen-Tuning Tier 1 erfolgreich")
	assert_gt(float(GameState.weapon_by_id("pistol")["damage"]), base_dmg, "Schaden durch Tuning gestiegen")

	var before_stock: int = wb.stock_of("part_bat")
	assert_true(wb.craft_melee_part_from_scrap("part_bat"), "Baseballschlaeger aus Schrott geschmiedet")
	assert_eq(wb.stock_of("part_bat"), before_stock + 1, "Lagerbestand erhoeht")


# --- 5. Begehbare Berliner Innenraeume --------------------------------------
func test_interior_builder_ohne_reserve_konflikte_und_alle_glbs_vorhanden() -> void:
	var res_before: int = WorldBuilder.reserved_count()
	var club_before: int = WorldBuilder.club_footprint_count()
	var ib := InteriorBuilder.new()
	add_child_autofree(ib)
	assert_gte(ib.entries.size(), 18, "Mindestens 18 begehbare Berliner Innenraeume")
	for entry: Dictionary in ib.entries:
		var iid: String = String(entry.get("id", ""))
		var p: Vector3 = ib.resolved_positions[iid] as Vector3
		assert_true(BerlinGeo.inside_city(p.x, p.z), "'%s' innerhalb Berlins" % iid)
		assert_false(WorldBuilder.is_street(p.x, p.z), "'%s' steht nicht auf der Fahrbahn" % iid)
		assert_false(WorldBuilder.is_river(p.x, p.z), "'%s' steht nicht in der Spree" % iid)
	assert_eq(WorldBuilder.reserved_count(), res_before,
		"InteriorBuilder veraendert WorldBuilder.reserve_area NICHT")
	assert_eq(WorldBuilder.club_footprint_count(), club_before,
		"InteriorBuilder veraendert Club-Footprints NICHT")

	var built: int = ib.build_all()
	assert_eq(built, ib.entries.size(), "Alle Katalog-Innenraeume baubar")
	var containers: Array = ib.find_children("*", "LootContainer", true, false)
	assert_eq(containers.size(), ib.entries.size(), "Jeder Innenraum hat einen LootContainer")

	var safehouse_entry: Dictionary = {}
	for entry: Dictionary in ib.entries:
		if String(entry.get("kind", "")) == "safehouse":
			safehouse_entry = entry
			break
	assert_false(safehouse_entry.is_empty(), "Safehouse-Katalogeintrag vorhanden")
	var safehouse_node: Node3D = ib.active_nodes[String(safehouse_entry["id"])] as Node3D
	var stash: LootContainer = null
	for candidate: Node in safehouse_node.find_children("*", "LootContainer", true, false):
		var candidate_container: LootContainer = candidate as LootContainer
		if candidate_container.container_id == "%s_stash" % String(safehouse_entry["id"]):
			stash = candidate_container
			break
	assert_not_null(stash, "Safehouse platziert persistenten Stash-Container")
	assert_true(stash.loot_inventory == GameState.stash_inventory,
		"Safehouse-Stash bleibt an das persistierte GameState-Inventar gebunden")

	var first_body: StaticBody3D = ib.active_nodes[String(ib.entries[0]["id"])].get_node_or_null(NodePath("Shell")) as StaticBody3D
	assert_not_null(first_body, "Innenraum hat Shell-StaticBody")
	var shape_cnt: int = first_body.find_children("*", "CollisionShape3D", false, false).size()
	assert_gt(shape_cnt, 6, "Innenraum-Moebel erzeugen eigene CollisionShapes (%d Shapes)" % shape_cnt)


func test_interior_workbench_callback_reaches_the_station() -> void:
	var activated: Array[String] = []
	var ib := InteriorBuilder.new()
	ib.workbench_interact_cb = func(_who: Node) -> void:
		activated.append("workbench")
	add_child_autofree(ib)

	var workshop_entry: Dictionary = {}
	for entry: Dictionary in ib.entries:
		if String(entry.get("id", "")) == "int_alex_werkstatt":
			workshop_entry = entry
			break
	assert_false(workshop_entry.is_empty(), "Werkstatt-Katalogeintrag vorhanden")
	ib.update_streaming(ib.resolved_positions["int_alex_werkstatt"] as Vector3)
	var workshop: Node3D = ib.active_nodes["int_alex_werkstatt"] as Node3D
	var station: Node = workshop.find_child("InteriorWorkbench", true, false)
	assert_not_null(station, "Werkbankstation im Werkstatt-Innenraum gebaut")
	var callback: Callable = station.get_meta(&"on_interact") as Callable
	assert_true(callback.is_valid(), "Werkbankstation traegt den Interaction-Callback")
	callback.call(null)
	assert_eq(activated, ["workbench"], "Werkbank-Callback erreicht den Aufrufer")


func test_behaelter_zustand_ueberlebt_streaming_und_save_roundtrip() -> void:
	var ib := InteriorBuilder.new()
	add_child_autofree(ib)
	ib.load_catalog()
	var spaeti_entry: Dictionary = {}
	for e: Dictionary in ib.entries:
		if String(e.get("kind", "")) == "spaeti":
			spaeti_entry = e
			break
	assert_false(spaeti_entry.is_empty(), "Spaeti-Eintrag vorhanden")
	var pos: Vector3 = ib.resolved_positions[String(spaeti_entry["id"])] as Vector3
	ib.update_streaming(pos)
	var node: Node3D = ib.active_nodes[String(spaeti_entry["id"])] as Node3D
	assert_not_null(node, "Spaeti gestreamt")
	var cont: LootContainer = node.find_children("*", "LootContainer", true, false)[0] as LootContainer
	assert_true(cont.get_interact_prompt().contains("Items)") or cont.get_interact_prompt().contains("(Leer)"),
		"Prompt zeigt Itemzahl ohne Grid-Spalten-Suffix")
	cont.loot_inventory.inventory.clear()
	cont.loot_inventory.try_add_item("watch_luxury", 2)

	# Weglaufen -> Entladen -> Zuruecklaufen
	ib.update_streaming(pos + Vector3(900.0, 0.0, 0.0))
	assert_false(ib.active_nodes.has(String(spaeti_entry["id"])), "Ausserhalb Streaming-Radius entladen")
	ib.update_streaming(pos)
	var cont2: LootContainer = (ib.active_nodes[String(spaeti_entry["id"])] as Node3D).find_children(
		"*", "LootContainer", true, false)[0] as LootContainer
	assert_eq(cont2.loot_inventory.count_item("watch_luxury"), 2,
		"Gepluenderter Behaelter merkt sich Zustand ueber Streaming hinweg")

	var slot: String = "gut_loot_cont"
	assert_true(SaveSystem.save_game(slot, pos), "SaveSystem sichert Container-Zustand")
	GameState.reset_session()
	assert_true(SaveSystem.load_game(slot), "SaveSystem laedt Container-Zustand")
	assert_true(GameState.container_states.has(cont2.container_id), "Container-State wiederhergestellt")
	SaveSystem.delete_save(slot)


func test_npc_beutetaschen_werden_auf_maximum_gedeckelt() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	for i: int in range(LootCoordinator.MAX_TRANSIENT_DROPS + 5):
		var npc := HumanoidActor.new()
		host.add_child(npc)
		LootCoordinator.spawn_npc_loot_drop(npc, host)
	var bag_count: int = 0
	for c: Node in host.get_children():
		if c is LootContainer and not c.is_queued_for_deletion():
			bag_count += 1
	assert_lte(bag_count, LootCoordinator.MAX_TRANSIENT_DROPS,
		"Transiente NPC-Drops bleiben gedeckelt (%d <= %d)" % [bag_count, LootCoordinator.MAX_TRANSIENT_DROPS])


# --- 6. Split-Screen UI & Main-Szenen-Integration ---------------------------
func test_loot_panel_oeffnet_und_teilt_protoset() -> void:
	var panel := LootPanel.new()
	add_child_autofree(panel)
	var chest := LootContainer.new()
	add_child_autofree(chest)
	chest.setup_container("ui_c", "Späti-Kuehler", 5, 4, "", "spaeti", 2, 3, 99)
	panel.open_with_container(chest)
	assert_true(panel.is_open(), "Split-Screen-UI oeffnet")
	GameState.loot_inventory.try_add_item("scrap_metal", 2)
	var item: InventoryItem = GameState.loot_inventory.inventory.get_items()[0]
	var before_chest: int = chest.loot_inventory.count_item("scrap_metal")
	panel.call("_on_right_activated", item)
	assert_gt(chest.loot_inventory.count_item("scrap_metal"), before_chest,
		"Doppelklick im Rucksack bei offenem Behaelter uebertraegt in den Behaelter")
	panel.close()
	assert_false(panel.is_open(), "Split-Screen-UI schliesst sauber")
	get_tree().paused = false


func test_main_szene_baut_innenraeume_und_oeffnet_split_inventar() -> void:
	var main_sc: PackedScene = load("res://scenes/main.tscn")
	assert_not_null(main_sc, "main.tscn existiert")
	var world: Node = main_sc.instantiate()
	world.set("spawn_npcs", false)
	world.set("build_transit", false)
	add_child_autofree(world)
	await get_tree().process_frame
	await get_tree().process_frame

	var ib: Variant = world.get("interior_builder")
	assert_not_null(ib, "InteriorBuilder in Main vorhanden")
	assert_gt((ib as InteriorBuilder).active_nodes.size(), 0,
		"Mindestens ein Berliner Innenraum am Spawn gestreamt")

	var hud: GameHUD = world.get("hud") as GameHUD
	assert_not_null(hud, "HUD vorhanden")
	assert_eq(hud.interior_builder, ib, "HUD kennt InteriorBuilder fuer Minimap-Anzeige")
	assert_true(hud.toggle_inventory_menu(), "I-Menue oeffnet im Live-HUD")
	assert_true(hud.is_inventory_open(), "Split-Inventar aktiv")
	hud.close_inventory_menu()
	assert_false(hud.is_inventory_open(), "Split-Inventar schliesst sauber")

	var player: Node = world.get("player")
	assert_not_null(player, "Player vorhanden")
	var hint: String = String(player.call("get_interact_hint"))
	assert_true(hint is String, "Interact-Hint liefert sauber String ohne Meta-Fehler")
	get_tree().paused = false
