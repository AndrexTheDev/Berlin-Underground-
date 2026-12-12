class_name RpgPanels
extends Control
## Modale RPG-Panels (K: Charakter/Kleidung/Beutel/Fraktionen/Immobilien,
## E am Hehler: Verkauf/Geldwaesche/Spaeti, E am Safehouse: Versteck/Stash/Kauf).

const RpgFencePanelBuilderScript := preload("res://scripts/ui/rpg_fence_panel_builder.gd")

signal save_requested()
signal panel_toggled(open: bool)

var _panel: ColorRect = null
var _title_lbl: Label = null
var _sub_lbl: Label = null
var _tabs_box: HBoxContainer = null
var _scroll_body: VBoxContainer = null
var _status_lbl: Label = null

var _mode: String = "rpg"         ## "rpg", "fence", "safehouse"
var _rpg_tab: String = "wardrobe" ## "wardrobe", "bag", "factions", "estates"
var _active_fence_id: String = ""
var _active_safehouse_id: String = ""
var _player: Node = null
var _fence_panel_builder: RpgFencePanelBuilder = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_shell()


func setup(p: Node) -> void:
	_player = p


func is_open() -> bool:
	return _panel != null and _panel.visible


func close() -> void:
	if _panel != null and _panel.visible:
		_panel.visible = false
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		panel_toggled.emit(false)


func toggle_rpg_menu() -> bool:
	if is_open() and _mode == "rpg":
		close()
		return false
	_mode = "rpg"
	_open_with_refresh()
	return true


func open_fence(fence_id: String) -> void:
	_mode = "fence"
	_active_fence_id = fence_id
	_open_with_refresh()


func open_safehouse(safehouse_id: String) -> void:
	_mode = "safehouse"
	_active_safehouse_id = safehouse_id
	_open_with_refresh()


func open_wardrobe() -> void:
	_mode = "rpg"
	_rpg_tab = "wardrobe"
	_open_with_refresh()


func _open_with_refresh() -> void:
	if _panel == null:
		_build_shell()
	_panel.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	panel_toggled.emit(true)


func _build_shell() -> void:
	_panel = ColorRect.new()
	_panel.name = "RpgModalBg"
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.color = Color(0.02, 0.02, 0.03, 0.82)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	add_child(_panel)

	var card := PanelContainer.new()
	card.position = Vector2(260, 52)
	card.custom_minimum_size = Vector2(760, 616)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.05, 0.065, 0.09, 0.96)
	csb.border_color = Color(0.24, 0.62, 0.96, 0.85)
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(6)
	csb.content_margin_left = 20
	csb.content_margin_right = 20
	csb.content_margin_top = 16
	csb.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", csb)
	_panel.add_child(card)

	var frame := VBoxContainer.new()
	frame.custom_minimum_size = Vector2(720, 580)
	frame.add_theme_constant_override("separation", 8)
	card.add_child(frame)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 26)
	frame.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.add_theme_font_size_override("font_size", 14)
	_sub_lbl.modulate = Color(0.84, 0.84, 0.76)
	frame.add_child(_sub_lbl)

	_tabs_box = HBoxContainer.new()
	_tabs_box.add_theme_constant_override("separation", 6)
	frame.add_child(_tabs_box)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 410)
	frame.add_child(scroll)

	_scroll_body = VBoxContainer.new()
	_scroll_body.custom_minimum_size = Vector2(700, 0)
	_scroll_body.add_theme_constant_override("separation", 5)
	scroll.add_child(_scroll_body)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.modulate = Color(0.95, 0.86, 0.45)
	frame.add_child(_status_lbl)

	var close_btn := Button.new()
	close_btn.text = "Schliessen (K / ESC)"
	close_btn.custom_minimum_size = Vector2(720, 34)
	close_btn.pressed.connect(close)
	frame.add_child(close_btn)


func _clear_container(box: Control) -> void:
	for c: Node in box.get_children():
		c.queue_free()


func _refresh() -> void:
	GameState.ensure_rpg_systems()
	_clear_container(_tabs_box)
	_clear_container(_scroll_body)
	match _mode:
		"fence":
			_render_fence()
		"safehouse":
			_render_safehouse()
		_:
			_render_rpg_tabs()


func _render_rpg_tabs() -> void:
	for tab_def: Array in [
		["Kleidung", "wardrobe"],
		["Beutel", "bag"],
		["Deals", "contracts"],
		["Kieze", "factions"],
		["Verstecke", "estates"],
		["Kiez-Akte", "career"],
	]:
		var btn := Button.new()
		btn.text = String(tab_def[0])
		btn.custom_minimum_size = Vector2(114, 32)
		btn.disabled = _rpg_tab == String(tab_def[1])
		btn.pressed.connect(_set_rpg_tab.bind(String(tab_def[1])))
		_tabs_box.add_child(btn)

	match _rpg_tab:
		"bag":
			_render_bag_tab()
		"contracts":
			_render_contracts_tab()
		"factions":
			_render_factions_tab()
		"estates":
			_render_estates_tab()
		"career":
			_render_career_tab()
		_:
			_render_wardrobe_tab()


func _set_rpg_tab(tab_name: String) -> void:
	_rpg_tab = tab_name
	_refresh()


func _render_wardrobe_tab() -> void:
	var w: WardrobeSystem = GameState.wardrobe
	_title_lbl.text = "Kleiderschrank & Identitaet"
	_sub_lbl.text = "Tarnung: %.0f %%  |  Nahkampfschutz: %.0f %%  |  Wetter: %.0f %%  |  Tags: %s" % [
		w.concealment() * 100.0,
		w.melee_armor() * 100.0,
		w.weather_resist() * 100.0,
		", ".join(w.milieu_tags()) if not w.milieu_tags().is_empty() else "neutral",
	]
	for slot: String in WardrobeSystem.SLOTS:
		var hdr := Label.new()
		hdr.text = "— Slot: %s —" % slot.capitalize()
		hdr.add_theme_font_size_override("font_size", 16)
		_scroll_body.add_child(hdr)
		for item: Dictionary in w.items_for_slot(slot):
			var iid: String = String(item.get("id", ""))
			var is_eq: bool = String(w.equipped.get(slot, "")) == iid
			var is_own: bool = w.is_owned(iid)
			var price: int = int(item.get("price_eur", 0))
			var btn := Button.new()
			var tag_txt: String = ", ".join(item.get("milieu_tags", []))
			var action_txt: String = "Aktiv" if is_eq else ("Anlegen" if is_own else "Kaufen %d EUR" % price)
			btn.text = "%s [%s]  (%s)" % [String(item.get("name", iid)), action_txt, tag_txt]
			btn.disabled = is_eq
			btn.custom_minimum_size = Vector2(680, 30)
			btn.pressed.connect(_on_cloth_pressed.bind(iid))
			_scroll_body.add_child(btn)


func _on_cloth_pressed(item_id: String) -> void:
	var res: Dictionary = GameState.equip_or_buy_clothing(item_id)
	_status_lbl.text = String(res.get("reason", ""))
	_refresh()


func _render_bag_tab() -> void:
	var inv: ContrabandInventory = GameState.inventory
	var bonus_kg: float = GameState.wardrobe.carry_bonus_kg()
	_title_lbl.text = "Beutel & Substanzen"
	_sub_lbl.text = "Sauber: %d EUR  |  Schwarzgeld: %d EUR  |  Gewicht: %.1f / %.1f kg" % [
		GameState.money, inv.dirty_cash, inv.current_weight_kg(), inv.max_capacity_kg(bonus_kg)]
	var h1 := Label.new()
	h1.text = "Verbrauchsmittel (Hotkeys 1/2/3):"
	_scroll_body.add_child(h1)
	for sid: Variant in inv.substances.keys():
		var s_str: String = String(sid)
		var qty: int = int(inv.substances[sid])
		var sdef: Dictionary = GameState.body_status.substance_def(s_str)
		var btn := Button.new()
		btn.text = "%s (x%d) — [%s] [Benutzen]" % [
			String(sdef.get("name", s_str)), qty, String(sdef.get("category", ""))]
		btn.custom_minimum_size = Vector2(680, 30)
		btn.pressed.connect(_on_use_substance.bind(s_str))
		_scroll_body.add_child(btn)
	var h2 := Label.new()
	h2.text = "Illegale Beute (beim Hehler absetzen):"
	_scroll_body.add_child(h2)
	if inv.loot_bag.is_empty():
		var empty_l := Label.new()
		empty_l.text = "  Keine Beute im Beutel."
		_scroll_body.add_child(empty_l)
	for iid: Variant in inv.loot_bag.keys():
		var i_str: String = String(iid)
		var qty: int = int(inv.loot_bag[iid])
		var idef: Dictionary = inv.item_def(i_str)
		var row := Label.new()
		row.text = "  %s x%d  (Schwarz ~%d EUR / Sauber ~%d EUR)" % [
			String(idef.get("name", i_str)), qty,
			int(idef.get("base_value_dirty", 0)),
			int(idef.get("base_value_clean", 0)),
		]
		_scroll_body.add_child(row)


func _on_use_substance(sub_id: String) -> void:
	var res: Dictionary = GameState.consume_substance(sub_id, _player)
	_status_lbl.text = String(res.get("name", res.get("reason", "")))
	_refresh()


func _render_contracts_tab() -> void:
	var sc: SideContractsSystem = GameState.side_contracts
	_title_lbl.text = "Berliner Untergrund-Deals (Nebenauftraege)"
	if sc == null:
		return
	var act_c: Dictionary = sc.contract_def(sc.active_id)
	if not act_c.is_empty():
		_sub_lbl.text = "Aktiv: %s (%d/%d) — Lohn: +%d EUR sauber / +%d EUR schwarz" % [
			String(act_c.get("title", "")), sc.progress, int(act_c.get("target", 1)),
			int(act_c.get("reward_clean", 0)), int(act_c.get("reward_dirty", 0))]
	else:
		_sub_lbl.text = "Kein Nebenauftrag aktiv. Waehle einen schmutzigen Kiez-Deal:"
	for c: Dictionary in sc.all_contracts():
		var cid: String = String(c.get("id", ""))
		var is_act: bool = sc.active_id == cid
		var done_cnt: int = int(sc.completed_ids.get(cid, 0))
		var hdr := Label.new()
		hdr.text = "%s  (+%d/%d EUR · erledigt %dx) — %s" % [
			String(c.get("title", cid)), int(c.get("reward_clean", 0)),
			int(c.get("reward_dirty", 0)), done_cnt, String(c.get("briefing", ""))]
		hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hdr.custom_minimum_size = Vector2(680, 0)
		_scroll_body.add_child(hdr)
		var btn := Button.new()
		btn.text = "Aktiv (%d/%d)" % [sc.progress, int(c.get("target", 1))] if is_act else "Deal annehmen"
		btn.disabled = is_act
		btn.custom_minimum_size = Vector2(680, 28)
		btn.pressed.connect(func() -> void:
			sc.start_contract(cid)
			_status_lbl.text = "Nebenauftrag gestartet: %s" % String(c.get("title", cid))
			_refresh()
		)
		_scroll_body.add_child(btn)


func _render_factions_tab() -> void:
	var fs: FactionSystem = GameState.factions
	var tags: Array[String] = GameState.wardrobe.milieu_tags()
	_title_lbl.text = "Berliner Kiez-Fraktionen"
	_sub_lbl.text = "Outfit-Wirkung wird dynamisch auf deinen Ruf gerechnet."
	for fid: String in fs.all_ids():
		var base_r: float = fs.reputation_of(fid)
		var eff_r: int = fs.effective_attitude(fid, tags)
		var tier: String = fs.tier_of(fid, tags)
		var lbl := Label.new()
		lbl.text = "%s:  Basis %.0f  |  Mit Outfit %d  [%s]" % [
			fs.faction_name(fid), base_r, eff_r, tier.to_upper()]
		lbl.add_theme_font_size_override("font_size", 16)
		_scroll_body.add_child(lbl)


func _render_estates_tab() -> void:
	var sh: SafehouseSystem = GameState.safehouses
	_title_lbl.text = "Immobilien & Verstecke"
	_sub_lbl.text = "Verstecke loeschen Fahndung, lagern Ware und heilen komplett."
	for s: Dictionary in sh.all_safehouses():
		var sid: String = String(s.get("id", ""))
		var owned: bool = sh.is_owned(sid)
		var price: int = int(s.get("price_eur", 0))
		var slots: int = sh.stash_capacity(sid)
		var btn := Button.new()
		btn.text = "%s (%s) — Lager %d/%d — %s" % [
			String(s.get("name", sid)),
			String(s.get("district", "")).capitalize(),
			sh.stash_count(sid), slots,
			"Im Besitz" if owned else "Kaufen (%d EUR)" % price,
		]
		btn.disabled = owned
		btn.custom_minimum_size = Vector2(680, 32)
		btn.pressed.connect(_on_buy_estate.bind(sid))
		_scroll_body.add_child(btn)


func _render_career_tab() -> void:
	var r: Dictionary = GameState.underworld_rank()
	var st: Dictionary = GameState.stats
	_title_lbl.text = "Untergrund-Akte: %s (Rang %d)" % [
		String(r.get("title", "Kiez-Neuling")), int(r.get("level", 1))]
	_sub_lbl.text = "Rufpunkte: %d  |  Naechster Rang: %s (%d Pkt)" % [
		int(r.get("score", 0)), String(r.get("next_title", "")), int(r.get("next_score", 0))]
	var lines_txt: Array[String] = [
		"Bargeld: %d EUR   |   Schwarzgeld: %d EUR   |   Gesamtverdienst: %d EUR" % [
			GameState.money, GameState.inventory.dirty_cash, int(st.get("cash_earned_total", 0))],
		"Auftraege abgeschlossen: %d" % int(st.get("missions_completed", 0)),
		"Gegner ausgeschaltet: %d" % int(st.get("enemies_defeated", 0)),
		"Fahrzeuge geklaut: %d   |   Repariert: %d" % [
			int(st.get("vehicles_stolen", 0)), int(st.get("vehicles_repaired", 0))],
		"Verstecke & Kisten gepluendert: %d   |   Teile zerlegt: %d" % [
			int(st.get("containers_looted", 0)), int(st.get("items_disassembled", 0))],
		"U-Bahn-Stationen gefahren: %d   |   Eigene Verstecke: %d" % [
			int(st.get("transit_stops_ridden", 0)), GameState.safehouses.owned_ids.size()],
	]
	for line: String in lines_txt:
		var lbl := Label.new()
		lbl.text = line
		lbl.add_theme_font_size_override("font_size", 16)
		_scroll_body.add_child(lbl)


func _on_buy_estate(sid: String) -> void:
	var res: Dictionary = GameState.buy_safehouse(sid)
	_status_lbl.text = String(res.get("reason", ""))
	_refresh()


func _get_fence_panel_builder() -> RpgFencePanelBuilder:
	if _fence_panel_builder == null:
		_fence_panel_builder = RpgFencePanelBuilderScript.new()
	_fence_panel_builder.configure(_title_lbl, _sub_lbl, _scroll_body,
		_status_lbl, _active_fence_id, Callable(self, "_refresh"))
	return _fence_panel_builder


func _render_fence() -> void:
	_get_fence_panel_builder().render()


func _on_sell_loot(item_id: String, qty: int, clean: bool) -> void:
	_get_fence_panel_builder().sell_loot(item_id, qty, clean)


func _on_sell_grid_item(item: InventoryItem, take_clean: bool, rate: float) -> void:
	_get_fence_panel_builder().sell_grid_item(item, take_clean, rate)


func _on_launder_all() -> void:
	_get_fence_panel_builder().launder_all()


func _on_buy_substance(sub_id: String) -> void:
	_get_fence_panel_builder().buy_substance(sub_id)


func _on_buy_ammo(weapon_id: String, ammo_count: int, cost: int) -> void:
	_get_fence_panel_builder().buy_ammo(weapon_id, ammo_count, cost)


func _render_safehouse() -> void:
	var sh: SafehouseSystem = GameState.safehouses
	var sdef: Dictionary = sh.safehouse_def(_active_safehouse_id)
	var owned: bool = sh.is_owned(_active_safehouse_id)
	_title_lbl.text = String(sdef.get("name", _active_safehouse_id))
	_sub_lbl.text = "%s  |  Max. Fahndungsschutz: %d Sterne" % [
		String(sdef.get("district", "")).capitalize(),
		sh.max_wanted_hide(_active_safehouse_id)]
	if not owned:
		var price: int = int(sdef.get("price_eur", 0))
		var b_buy := Button.new()
		b_buy.text = "Immobilie kaufen (%d EUR)" % price
		b_buy.custom_minimum_size = Vector2(680, 36)
		b_buy.pressed.connect(_on_buy_estate.bind(_active_safehouse_id))
		_scroll_body.add_child(b_buy)
		return
	var b_rest := Button.new()
	b_rest.text = "Abtauchen, Heilen & Fahndung abbauen"
	b_rest.custom_minimum_size = Vector2(680, 34)
	b_rest.pressed.connect(_on_safehouse_rest)
	_scroll_body.add_child(b_rest)

	var b_ward := Button.new()
	b_ward.text = "Kleiderschrank oeffnen (Identitaet wechseln)"
	b_ward.custom_minimum_size = Vector2(680, 32)
	b_ward.pressed.connect(_on_safehouse_wardrobe)
	_scroll_body.add_child(b_ward)

	var b_save := Button.new()
	b_save.text = "Spielstand speichern"
	b_save.custom_minimum_size = Vector2(680, 32)
	b_save.pressed.connect(func() -> void:
		save_requested.emit()
		_status_lbl.text = "Gespeichert!"
	)
	_scroll_body.add_child(b_save)

	var h_st := Label.new()
	h_st.text = "Beute-Lager (%d/%d):" % [sh.stash_count(_active_safehouse_id), sh.stash_capacity(_active_safehouse_id)]
	_scroll_body.add_child(h_st)
	for iid: Variant in GameState.inventory.loot_bag.keys():
		var i_str: String = String(iid)
		var b_in := Button.new()
		b_in.text = "Einlagern: %s (x%d)" % [String(GameState.inventory.item_def(i_str).get("name", i_str)), int(GameState.inventory.loot_bag[iid])]
		b_in.pressed.connect(_on_stash_store.bind(i_str))
		_scroll_body.add_child(b_in)
	var st: Dictionary = sh.stash_dict(_active_safehouse_id)
	for iid: Variant in st.keys():
		var i_str: String = String(iid)
		var b_out := Button.new()
		b_out.text = "Mitnehmen aus Lager: %s (x%d)" % [String(GameState.inventory.item_def(i_str).get("name", i_str)), int(st[iid])]
		b_out.pressed.connect(_on_stash_retrieve.bind(i_str))
		_scroll_body.add_child(b_out)


func _on_safehouse_rest() -> void:
	var res: Dictionary = GameState.rest_in_safehouse(_active_safehouse_id, _player)
	_status_lbl.text = String(res.get("reason", ""))
	_refresh()


func _on_safehouse_wardrobe() -> void:
	_mode = "rpg"
	_rpg_tab = "wardrobe"
	_refresh()


func _on_stash_store(item_id: String) -> void:
	var res: Dictionary = GameState.safehouses.store_item(_active_safehouse_id, item_id, 1, GameState.inventory)
	_status_lbl.text = String(res.get("reason", ""))
	_refresh()


func _on_stash_retrieve(item_id: String) -> void:
	var bonus_kg: float = GameState.wardrobe.carry_bonus_kg()
	var res: Dictionary = GameState.safehouses.retrieve_item(_active_safehouse_id, item_id, 1, GameState.inventory, bonus_kg)
	_status_lbl.text = String(res.get("reason", ""))
	_refresh()
