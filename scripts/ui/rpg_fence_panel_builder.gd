class_name RpgFencePanelBuilder
extends RefCounted
## Hehler-Panel: Verkaufsangebote, Geldwaesche, Späti-Vorrat und Munition.

var _title_lbl: Label = null
var _sub_lbl: Label = null
var _scroll_body: VBoxContainer = null
var _status_lbl: Label = null
var _fence_id: String = ""
var _refresh_callback: Callable = Callable()


func configure(title_lbl: Label, sub_lbl: Label, scroll_body: VBoxContainer,
		status_lbl: Label, fence_id: String, refresh_callback: Callable) -> void:
	_title_lbl = title_lbl
	_sub_lbl = sub_lbl
	_scroll_body = scroll_body
	_status_lbl = status_lbl
	_fence_id = fence_id
	_refresh_callback = refresh_callback


func render() -> void:
	var fs: FenceSystem = GameState.fence_sys
	var def: Dictionary = fs.fence_def(_fence_id)
	var inv: ContrabandInventory = GameState.inventory
	var tags: Array[String] = GameState.wardrobe.milieu_tags()
	_title_lbl.text = String(def.get("name", _fence_id))
	var access: Dictionary = fs.can_trade(_fence_id, GameState.wanted_level,
		GameState.factions, tags)
	_sub_lbl.text = "Sauber: %d EUR  |  Schwarz: %d EUR  |  Kategorie: %s" % [
		GameState.money, inv.dirty_cash, String(def.get("kind", "Hehler"))]
	if not bool(access.get("ok", false)):
		var warn := Label.new()
		warn.text = String(access.get("reason", "Kein Deal moeglich"))
		warn.modulate = Color(0.95, 0.35, 0.30)
		_scroll_body.add_child(warn)
		return
	for iid: Variant in inv.loot_bag.keys():
		var i_str: String = String(iid)
		var qty: int = int(inv.loot_bag[iid])
		var q_dirty: int = fs.quote_item(_fence_id, i_str, false, inv, GameState.factions, tags)
		var q_clean: int = fs.quote_item(_fence_id, i_str, true, inv, GameState.factions, tags)
		if q_dirty <= 0:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(260, 0)
		lbl.text = "%s (x%d)" % [String(inv.item_def(i_str).get("name", i_str)), qty]
		row.add_child(lbl)
		var b_d := Button.new()
		b_d.text = "Schwarz +%d EUR" % q_dirty
		b_d.pressed.connect(sell_loot.bind(i_str, 1, false))
		row.add_child(b_d)
		var b_c := Button.new()
		b_c.text = "Sauber +%d EUR" % q_clean
		b_c.pressed.connect(sell_loot.bind(i_str, 1, true))
		row.add_child(b_c)
		_scroll_body.add_child(row)
	if inv.dirty_cash >= 20:
		var l_btn := Button.new()
		l_btn.text = "Schwarzgeld waschen (%d EUR -> Sauber)" % inv.dirty_cash
		l_btn.pressed.connect(launder_all)
		_scroll_body.add_child(l_btn)
	if GameState.loot_inventory != null:
		var fac_id: String = String(def.get("faction_id", ""))
		var f_mult: float = GameState.factions.price_multiplier(fac_id, tags) if not fac_id.is_empty() else 1.0
		var d_rate: float = float(def.get("base_rate", 0.72)) * maxf(f_mult, 0.5)
		var grid_val: int = 0
		var has_grid_items: bool = false
		for item: InventoryItem in GameState.loot_inventory.items():
			if item.get_prototype() == null:
				continue
			var pid: String = item.get_prototype().get_prototype_id()
			var cat: String = LootDatabase.item_category(pid)
			if cat != "contraband" and cat != "valuable":
				continue
			if not has_grid_items:
				var grid_hdr := Label.new()
				grid_hdr.text = "— Beute im Rucksack (Einzeldeal) —"
				_scroll_body.add_child(grid_hdr)
				has_grid_items = true
			var idef: Dictionary = LootDatabase.item_def(pid)
			var dirty_v: int = maxi(1, int(roundf(float(idef.get("dirty_eur", 0)) * d_rate)))
			var clean_v: int = maxi(1, int(roundf(float(idef.get("clean_eur", dirty_v)) * d_rate * 0.85)))
			grid_val += int(idef.get("dirty_eur", 0)) * item.get_stack_size()
			var g_row := HBoxContainer.new()
			g_row.add_theme_constant_override("separation", 6)
			var g_lbl := Label.new()
			g_lbl.custom_minimum_size = Vector2(260, 0)
			g_lbl.text = "%s (x%d)" % [LootDatabase.item_name(pid), item.get_stack_size()]
			g_row.add_child(g_lbl)
			var b_gd := Button.new()
			b_gd.text = "Schwarz +%d EUR" % dirty_v
			b_gd.pressed.connect(sell_grid_item.bind(item, false, d_rate))
			g_row.add_child(b_gd)
			var b_gc := Button.new()
			b_gc.text = "Sauber +%d EUR" % clean_v
			b_gc.pressed.connect(sell_grid_item.bind(item, true, d_rate * 0.85))
			g_row.add_child(b_gc)
			_scroll_body.add_child(g_row)
		if grid_val > 0:
			var clean_pct: float = clampf(d_rate * 0.85, 0.50, 0.96)
			var btn_grid := Button.new()
			btn_grid.text = "Alle Rucksack-Heissware sauber verkaufen (~+%d EUR)" % int(round(float(grid_val) * clean_pct))
			btn_grid.pressed.connect(func() -> void:
				var res: Dictionary = GameState.loot_inventory.sell_fenceable_items(clean_pct)
				var payout: int = int(res.get("clean_eur", 0))
				if payout > 0:
					GameState.add_money(payout)
					GameState.change_faction_rep(String(def.get("faction_id", "syndikat")), 2.0, true)
					AudioDirector.play_ui(&"ui_confirm", 0.55)
					_status_lbl.text = "%d Teile verhoekert -> +%d EUR sauber!" % [int(res.get("sold_items", 0)), payout]
				_refresh_callback.call()
			)
			_scroll_body.add_child(btn_grid)
	var sh_hdr := Label.new()
	sh_hdr.text = "— Späti / Vorrat & Munition kaufen —"
	_scroll_body.add_child(sh_hdr)
	var stock_list: Array = def.get("sells_substances", ["bandage", "spaeti_water", "beer_spaeti"])
	for sid_var: Variant in stock_list:
		var sid: String = String(sid_var)
		var sdef: Dictionary = GameState.body_status.substance_def(sid)
		if sdef.is_empty():
			continue
		var b_buy := Button.new()
		b_buy.text = "%s (%d EUR) [%s]" % [
			String(sdef.get("name", sid)),
			int(sdef.get("price_eur", 20)),
			String(sdef.get("category", ""))]
		b_buy.pressed.connect(buy_substance.bind(sid))
		_scroll_body.add_child(b_buy)
	for ammo_offer: Array in [
		["pistol", 15, 65, "9mm Patronen-Box (15x)"],
		["shotgun", 6, 85, "12-Gauge Schrotpatronen (6x)"],
		["smg", 30, 110, "SMG-Magazin-Pack (30x)"],
		["grenade", 2, 140, "Splitter-/Blendgranaten (2x)"],
	]:
		var b_ammo := Button.new()
		b_ammo.text = "%s (%d EUR) [Munition]" % [String(ammo_offer[3]), int(ammo_offer[2])]
		b_ammo.pressed.connect(buy_ammo.bind(
			String(ammo_offer[0]), int(ammo_offer[1]), int(ammo_offer[2])))
		_scroll_body.add_child(b_ammo)


func sell_loot(item_id: String, qty: int, clean: bool) -> void:
	var res: Dictionary = GameState.sell_loot_at_fence(_fence_id, item_id, qty, clean)
	_status_lbl.text = String(res.get("reason", ""))
	AudioDirector.play_ui(&"ui_confirm" if bool(res.get("ok", false)) else &"ui_error", 0.48)
	_refresh_callback.call()


func sell_grid_item(item: InventoryItem, take_clean: bool, rate: float) -> void:
	if GameState.loot_inventory == null:
		return
	var res: Dictionary = GameState.loot_inventory.sell_single_item(item, take_clean, rate)
	if not bool(res.get("ok", false)):
		AudioDirector.play_ui(&"ui_error", 0.45)
		_status_lbl.text = String(res.get("reason", "Deal fehlgeschlagen"))
		_refresh_callback.call()
		return
	var payout: int = int(res.get("payout", 0))
	if take_clean:
		GameState.add_money(payout)
		_status_lbl.text = "+%d EUR sauber ausgezahlt!" % payout
	else:
		GameState.inventory.add_dirty_cash(payout)
		_status_lbl.text = "+%d EUR Schwarzgeld erhalten!" % payout
	var def: Dictionary = GameState.fence_sys.fence_def(_fence_id)
	GameState.change_faction_rep(String(def.get("faction_id", "syndikat")), 1.2, true)
	AudioDirector.play_ui(&"ui_confirm", 0.50)
	_refresh_callback.call()


func launder_all() -> void:
	var res: Dictionary = GameState.launder_at_fence(_fence_id, GameState.inventory.dirty_cash)
	_status_lbl.text = "%s (+%d EUR sauber)" % [String(res.get("reason", "")), int(res.get("clean_received", 0))]
	_refresh_callback.call()


func buy_substance(sub_id: String) -> void:
	var res: Dictionary = GameState.buy_substance_at_spaeti(sub_id)
	_status_lbl.text = String(res.get("reason", ""))
	AudioDirector.play_ui(&"ui_confirm" if bool(res.get("ok", false)) else &"ui_error", 0.45)
	_refresh_callback.call()


func buy_ammo(weapon_id: String, ammo_count: int, cost: int) -> void:
	var res: Dictionary = GameState.buy_ammo_at_spaeti(weapon_id, ammo_count, cost)
	_status_lbl.text = String(res.get("reason", ""))
	AudioDirector.play_ui(&"ui_confirm" if bool(res.get("ok", false)) else &"ui_error", 0.45)
	_refresh_callback.call()
