class_name WorkbenchPartsTab
extends RefCounted
## UI-Aufbau fuer den Tab "Ersatzteile & Tuning" in `WorkbenchPanel`.


static func build_tab(body: VBoxContainer, status: Label, wb: Workbench,
		on_upgrade_cb: Callable, on_craft_cb: Callable, on_disassemble_cb: Callable) -> void:
	GameState.ensure_rpg_systems()
	var pinv: LootGridInventory = GameState.loot_inventory
	var weapon: Dictionary = GameState.current_weapon()
	var id: String = String(weapon.get("id", ""))
	var inv_lbl := Label.new()
	inv_lbl.add_theme_font_size_override("font_size", 14)
	inv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if pinv != null:
		inv_lbl.text = "Rucksack-Teile: Metall %d | Tape %d | W-Teil %d | Optik %d | Elektro %d | Daempfer %d" % [
			pinv.count_item("scrap_metal"), pinv.count_item("duct_tape"),
			pinv.count_item("weapon_parts"), pinv.count_item("optics_glass"),
			pinv.count_item("electronics_kit"), pinv.count_item("suppressor_core")]
	body.add_child(inv_lbl)

	if wb.is_gunsmith_weapon(id):
		var cur_tier: int = wb.upgrade_tier_of(id)
		var nxt: Dictionary = wb.next_upgrade_def(id)
		var up_btn := Button.new()
		up_btn.custom_minimum_size = Vector2(430, 32)
		if nxt.is_empty():
			up_btn.text = "%s: Tuning MAX (Tier 3)" % String(weapon.get("name", id))
			up_btn.disabled = true
		else:
			var cost: Dictionary = nxt.get("cost", {}) as Dictionary
			up_btn.text = "Tuning Tier %d (%s) — %s" % [
				cur_tier + 1, String(nxt.get("label", "")), format_cost(cost)]
			up_btn.disabled = pinv == null or not pinv.has_items(cost)
			up_btn.pressed.connect(on_upgrade_cb.bind(id))
		body.add_child(up_btn)

	var sub_hdr := Label.new()
	sub_hdr.text = "— Nahkampf-Rohlinge aus Schrott schmieden —"
	body.add_child(sub_hdr)
	for part_id: String in ["part_bat", "part_pipe", "part_knife", "part_machete",
			"part_hatchet", "part_nails", "part_taser"]:
		var rec: Dictionary = LootDatabase.melee_part_recipe(part_id)
		if rec.is_empty():
			continue
		var pdef: Dictionary = wb.database.part(part_id)
		var b := Button.new()
		b.custom_minimum_size = Vector2(430, 28)
		b.text = "%s (Bestand: %d)  <- %s" % [
			String(pdef.get("name", part_id)), wb.stock_of(part_id), format_cost(rec)]
		b.disabled = pinv == null or not pinv.has_items(rec)
		b.pressed.connect(on_craft_cb.bind(part_id))
		body.add_child(b)

	if pinv != null:
		var dis_hdr := Label.new()
		dis_hdr.text = "— Beute im Rucksack zerlegen —"
		body.add_child(dis_hdr)
		for item: InventoryItem in pinv.items():
			if item.get_prototype() == null:
				continue
			var pid: String = item.get_prototype().get_prototype_id()
			var d_rec: Dictionary = LootDatabase.disassemble_recipe(pid)
			if d_rec.is_empty():
				continue
			var db := Button.new()
			db.custom_minimum_size = Vector2(430, 28)
			db.text = "Zerlegen: %s -> %s" % [LootDatabase.item_name(pid), format_cost(d_rec)]
			db.pressed.connect(on_disassemble_cb.bind(item))
			body.add_child(db)
	status.text = "Ersatzteile aus Berlin-Werkstaetten sparen Bargeld & schalten Tuning frei."


static func format_cost(cost: Dictionary) -> String:
	var chunks: PackedStringArray = []
	for k: Variant in cost.keys():
		chunks.append("%dx %s" % [int(cost[k]), LootDatabase.item_short(String(k))])
	return ", ".join(chunks)
