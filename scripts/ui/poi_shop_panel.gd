class_name PoiShopPanel
extends CanvasLayer
## Laden- & Dienstleistungs-Panel fuer begehbare Berliner POIs:
##  * Waffenladen / Surplus ("armory"): schaltet neue Waffen (`SHOP_WEAPONS`),
##    Munition, Benzinkanister, Alkohol-Flaschen & Taktik-Granaten frei.
##  * Apotheke ("medical"): Sofortheilung, Bandagen, Schmerzstims & Beruhiger.
##  * Spaeti / Basar ("spaeti" / "market"): Drinks, Snacks, Alkohol & Rucksaecke.
##  * Werkstatt ("workshop"): Altmetall & Waffen-Upgrades.

signal closed()

var player: Node3D = null
var _shop_kind: String = "armory"
var _shop_title: String = "Kiez-Laden"

var _backdrop: ColorRect = null
var _title_lbl: Label = null
var _wallet_lbl: Label = null
var _status_lbl: Label = null
var _items_box: VBoxContainer = null


func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_backdrop.visible = false


func setup(p: Node3D) -> void:
	player = p


func is_open() -> bool:
	return _backdrop != null and _backdrop.visible


func open_shop(title: String, kind: String) -> void:
	_shop_title = title
	_shop_kind = kind
	_refresh()
	_backdrop.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioDirector.play_ui(&"ui_open", 0.42)


func close_shop() -> void:
	if _backdrop != null and _backdrop.visible:
		_backdrop.visible = false
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		AudioDirector.play_ui(&"ui_close", 0.35)
		closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _backdrop != null and _backdrop.visible and event is InputEventKey \
			and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_shop()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.03, 0.03, 0.05, 0.84)
	add_child(_backdrop)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680, 500)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -340
	panel.offset_top = -250
	panel.offset_right = 340
	panel.offset_bottom = 250
	_backdrop.add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	var hdr := HBoxContainer.new()
	root.add_child(hdr)
	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	_wallet_lbl = Label.new()
	_wallet_lbl.add_theme_font_size_override("font_size", 18)
	_wallet_lbl.modulate = Color(0.45, 0.95, 0.55)
	hdr.add_child(_wallet_lbl)

	var close_btn := Button.new()
	close_btn.text = "Schliessen [ESC]"
	close_btn.pressed.connect(close_shop)
	hdr.add_child(close_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)

	_items_box = VBoxContainer.new()
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_items_box)

	_status_lbl = Label.new()
	_status_lbl.modulate = Color(0.95, 0.88, 0.45)
	root.add_child(_status_lbl)


func _refresh() -> void:
	_title_lbl.text = _shop_title
	_wallet_lbl.text = "%d EUR" % GameState.money
	for c: Node in _items_box.get_children():
		c.queue_free()

	match _shop_kind:
		"armory":
			_add_section("NEUE WAFFEN & SONDERGERAET")
			for wid_v: Variant in GameState.SHOP_WEAPONS.keys():
				var wid: String = String(wid_v)
				var sw: Dictionary = GameState.SHOP_WEAPONS[wid] as Dictionary
				var price: int = int(sw.get("price", 200))
				var owned: bool = not GameState.weapon_by_id(wid).is_empty()
				var txt: String = "%s  (%d EUR)" % [String(sw.get("name", wid)), price]
				if owned:
					txt += "  [Im Besitz -> +Magazin]"
				_add_buy_row(txt, func() -> String:
					if owned:
						if not GameState.try_spend(maxi(int(price * 0.25), 35)):
							return "Nicht genug Geld."
						GameState.add_ammo(wid, maxi(int(sw.get("magazine", 12)), 1))
						return "+Munition fuer %s gekauft." % String(sw.get("name", wid))
					if not GameState.try_spend(price):
						return "Zu teuer (%d EUR noetig)." % price
					GameState.unlock_shop_weapon(wid)
					if player != null and player.has_method("refresh_view_model"):
						player.call("refresh_view_model")
					return "%s freigeschaltet & ausgeruestet!" % String(sw.get("name", wid)))
			_add_section("MUNITION & TAKTIK")
			_add_ammo_row("Pistolen-/MP-Munition (+30)", "pistol", 30, 55)
			_add_ammo_row("Schrotpatronen (+12)", "shotgun", 12, 65)
			_add_ammo_row("Blend- & Rauchgranaten (+2)", "_tactical", 2, 75)
			_add_fuel_rows()
		"medical":
			_add_section("KIEZ-APOTHEKE & VERBANDSPLATZ")
			_add_buy_row("Sofortige Notfall-Behandlung (100% HP + Blutung stoppen)  ·  45 EUR", func() -> String:
				if not GameState.try_spend(45):
					return "45 EUR noetig."
				if player != null and player.has_method("heal"):
					player.call("heal", 100.0)
				if GameState.body_status != null:
					GameState.body_status.bleeding = 0.0
					GameState.body_status.leg_injury = 0.0
				return "Vollstaendig verarztet!")
			_add_loot_item_row("Verbands-Set (Bandage)", "med_bandage", 30)
			_add_loot_item_row("Aufputsch-Ampulle (Pep)", "stim_ampoule", 50)
			_add_loot_item_row("Schmerztabletten", "med_painkillers", 35)
		"market", "spaeti":
			_add_section("SPAETI, KIOSK & PROVIANT")
			_add_fuel_rows()
			_add_loot_item_row("Dose Energy / Bier", "drink_beer", 12)
			_add_loot_item_row("Grosse Beutetasche (8x6 Rucksack)", "bag_duffel", 180)
			_add_loot_item_row("Erste-Hilfe-Tasche", "med_bandage", 35)
		_:
			_add_section("WERKSTATT & ZUBEHOER")
			_add_loot_item_row("Altmetall-Buendel (Reparatur/Werkbank)", "scrap_metal", 40)
			_add_loot_item_row("Waffenteile-Kiste", "weapon_parts", 110)
			_add_fuel_rows()


func _add_section(title: String) -> void:
	var lbl := Label.new()
	lbl.text = "— %s —" % title
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.modulate = Color(0.95, 0.85, 0.45)
	_items_box.add_child(lbl)


func _add_buy_row(text: String, on_buy: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 34)
	btn.pressed.connect(func() -> void:
		var msg: String = String(on_buy.call())
		_status_lbl.text = msg
		AudioDirector.play_ui(&"ui_confirm", 0.42)
		_refresh())
	_items_box.add_child(btn)


func _add_ammo_row(label: String, wid: String, amt: int, price: int) -> void:
	_add_buy_row("%s  ·  %d EUR" % [label, price], func() -> String:
		if not GameState.try_spend(price):
			return "%d EUR noetig." % price
		if wid == "_tactical" and player != null:
			var ti: Dictionary = player.get("tactical_inventory") as Dictionary
			ti["flash"] = int(ti.get("flash", 0)) + amt
			ti["smoke"] = int(ti.get("smoke", 0)) + amt
			return "+%d Blend & +%d Rauchgranaten!" % [amt, amt]
		GameState.add_ammo(wid, amt)
		if wid == "pistol":
			GameState.add_ammo("smg", amt)
		return "+%d Schuss eingeladen." % amt)


func _add_fuel_rows() -> void:
	_add_buy_row("Benzinkanister (+1 fuer Benzinspur)  ·  35 EUR", func() -> String:
		if not GameState.try_spend(35):
			return "35 EUR noetig."
		if player != null and player.has_method("pickup_canister"):
			player.call("pickup_canister")
		return "+1 Benzinkanister!" )
	_add_buy_row("Hochprozentige Alkohol-Flasche (+2 blaue Flamme)  ·  25 EUR", func() -> String:
		if not GameState.try_spend(25):
			return "25 EUR noetig."
		if player != null and player.has_method("pickup_alcohol"):
			player.call("pickup_alcohol")
			player.call("pickup_alcohol")
		return "+2 Alkohol-Flaschen!" )


func _add_loot_item_row(label: String, proto_id: String, price: int) -> void:
	_add_buy_row("%s  ·  %d EUR" % [label, price], func() -> String:
		if not GameState.try_spend(price):
			return "%d EUR noetig." % price
		GameState.ensure_rpg_systems()
		if proto_id == "bag_duffel" and GameState.loot_inventory != null:
			GameState.loot_inventory.equip_bag("bag_duffel")
			return "Beutetasche (8x6) ausgeruestet!"
		if GameState.loot_inventory != null:
			GameState.loot_inventory.try_add_item(proto_id, 1)
		return "%s im Beutel." % label)
