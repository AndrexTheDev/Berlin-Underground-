class_name LootPanel
extends Control
## DayZ-/Tarkov-inspiriertes Split-Screen-Inventar (`I` oder [E] am Behaelter):
## Links: Umgebung / Behaelter (Kiste, Leichentasche, Boden-Pickups)
## Mitte: Item-Inspektor + Aktionen (Drehen [R], Transfer, Benutzen/Anlegen, Zerlegen, Ablegen)
## Rechts: Eigener Rucksack (dynamisches GLoot-Grid je nach Tasche + Gewicht)

signal panel_toggled(open: bool)

const CELL_PX: int = 44
const ITEM_SCENE_PATH: String = "res://scenes/ui/loot_grid_item.tscn"

var _backdrop: ColorRect = null
var _left_title: Label = null
var _left_grid: CtrlInventoryGrid = null
var _ground_box: VBoxContainer = null
var _take_all_btn: Button = null
var _right_title: Label = null
var _weight_bar: ProgressBar = null
var _weight_lbl: Label = null
var _right_grid: CtrlInventoryGrid = null
var _parts_lbl: Label = null

var _detail_icon: TextureRect = null
var _detail_name: Label = null
var _detail_meta: Label = null
var _detail_desc: Label = null
var _status_lbl: Label = null

var _btn_rotate: Button = null
var _btn_transfer: Button = null
var _btn_use: Button = null
var _btn_disassemble: Button = null
var _btn_drop: Button = null

var _player: Node = null
var _active_container: LootContainer = null
var _active_trunk: VehicleTrunk = null
var _trunk_scroll: ScrollContainer = null
var _trunk_weapons_box: VBoxContainer = null
var _selected_item: InventoryItem = null
var _selected_from_left: bool = false
var _item_scene: PackedScene = null
var _field_style: StyleBoxFlat = null
var _hover_style: StyleBoxFlat = null
var _selected_style: StyleBoxFlat = null
var _bg_style: StyleBoxFlat = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_styles()
	_build_ui()


func setup(p_player: Node) -> void:
	_player = p_player


func is_open() -> bool:
	return _backdrop != null and _backdrop.visible


func open_inventory() -> void:
	_active_container = null
	_active_trunk = null
	_open_shell()


func open_with_container(container: LootContainer) -> void:
	_active_container = container
	_active_trunk = null
	_open_shell()


func open_with_trunk(vehicle: Node) -> void:
	if vehicle == null or not vehicle.has_method("ensure_trunk"):
		return
	var t: VehicleTrunk = vehicle.call("ensure_trunk") as VehicleTrunk
	if t == null or t.container == null:
		return
	_active_trunk = t
	_active_container = t.container
	_open_shell()


func close() -> void:
	if _backdrop != null and _backdrop.visible:
		if _active_trunk != null:
			_active_trunk.save_to_gamestate()
		_backdrop.visible = false
		_active_container = null
		_active_trunk = null
		_selected_item = null
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		panel_toggled.emit(false)


func toggle_inventory() -> bool:
	if is_open():
		close()
		return false
	open_inventory()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kev: InputEventKey = event as InputEventKey
		if kev.keycode == KEY_R:
			_on_rotate_pressed()
			get_viewport().set_input_as_handled()
		elif kev.keycode == KEY_F:
			_on_take_all_pressed()
			get_viewport().set_input_as_handled()


func _init_styles() -> void:
	if ResourceLoader.exists(ITEM_SCENE_PATH):
		_item_scene = load(ITEM_SCENE_PATH) as PackedScene

	_field_style = StyleBoxFlat.new()
	_field_style.bg_color = Color(0.08, 0.10, 0.13, 0.92)
	_field_style.border_color = Color(0.20, 0.24, 0.30, 0.95)
	_field_style.set_border_width_all(1)

	_hover_style = StyleBoxFlat.new()
	_hover_style.bg_color = Color(0.14, 0.20, 0.28, 0.95)
	_hover_style.border_color = Color(0.38, 0.62, 0.88)
	_hover_style.set_border_width_all(1)

	_selected_style = StyleBoxFlat.new()
	_selected_style.bg_color = Color(0.16, 0.22, 0.14, 0.96)
	_selected_style.border_color = Color(0.95, 0.78, 0.22)
	_selected_style.set_border_width_all(2)

	_bg_style = StyleBoxFlat.new()
	_bg_style.bg_color = Color(0.04, 0.05, 0.07, 0.96)
	_bg_style.border_color = Color(0.24, 0.28, 0.34)
	_bg_style.set_border_width_all(2)
	_bg_style.set_corner_radius_all(4)


func _make_grid() -> CtrlInventoryGrid:
	var g := CtrlInventoryGrid.new()
	g.field_dimensions = Vector2(CELL_PX, CELL_PX)
	g.item_spacing = 2
	g.stretch_item_icons = true
	g.field_style = _field_style
	g.field_highlighted_style = _hover_style
	g.field_selected_style = _selected_style
	g.selection_style = _selected_style
	g.background_style = _bg_style
	if _item_scene != null:
		g.custom_item_control_scene = _item_scene
	return g


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "LootSplitBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.02, 0.03, 0.84)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	add_child(_backdrop)

	var root := VBoxContainer.new()
	root.position = Vector2(36, 36)
	root.custom_minimum_size = Vector2(1208, 648)
	root.add_theme_constant_override("separation", 10)
	_backdrop.add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	root.add_child(top_bar)

	var head := Label.new()
	head.text = "BERLIN UNDERGROUND // RUCKSACK & BEUTE"
	head.add_theme_font_size_override("font_size", 22)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(head)

	var hint := Label.new()
	hint.text = "[Ziehen] Verschieben  |  [R] Drehen  |  [F] Alles nehmen  |  [I / ESC] Schliessen"
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(0.76, 0.82, 0.90)
	top_bar.add_child(hint)

	var close_btn := Button.new()
	close_btn.text = "Schliessen"
	close_btn.custom_minimum_size = Vector2(110, 30)
	close_btn.pressed.connect(close)
	top_bar.add_child(close_btn)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	root.add_child(cols)

	# --- LINKS: Behaelter / Boden ---
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(360, 540)
	cols.add_child(left_panel)
	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 8)
	left_panel.add_child(left_v)

	_left_title = Label.new()
	_left_title.text = "UMGEBUNG"
	_left_title.add_theme_font_size_override("font_size", 16)
	left_v.add_child(_left_title)

	_left_grid = _make_grid()
	_left_grid.inventory_item_selected.connect(_on_left_selected)
	_left_grid.inventory_item_activated.connect(_on_left_activated)
	left_v.add_child(_left_grid)

	var g_scroll := ScrollContainer.new()
	g_scroll.custom_minimum_size = Vector2(340, 220)
	g_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_v.add_child(g_scroll)
	_ground_box = VBoxContainer.new()
	_ground_box.add_theme_constant_override("separation", 4)
	g_scroll.add_child(_ground_box)

	_trunk_scroll = ScrollContainer.new()
	_trunk_scroll.custom_minimum_size = Vector2(340, 170)
	_trunk_scroll.visible = false
	left_v.add_child(_trunk_scroll)
	_trunk_weapons_box = VBoxContainer.new()
	_trunk_weapons_box.add_theme_constant_override("separation", 4)
	_trunk_scroll.add_child(_trunk_weapons_box)

	_take_all_btn = Button.new()
	_take_all_btn.text = "Alles nehmen [F]"
	_take_all_btn.custom_minimum_size = Vector2(0, 34)
	_take_all_btn.pressed.connect(_on_take_all_pressed)
	left_v.add_child(_take_all_btn)

	# --- MITTE: Inspektor & Aktionen ---
	var mid_panel := PanelContainer.new()
	mid_panel.custom_minimum_size = Vector2(280, 540)
	cols.add_child(mid_panel)
	var mid_v := VBoxContainer.new()
	mid_v.add_theme_constant_override("separation", 8)
	mid_panel.add_child(mid_v)

	var mid_head := Label.new()
	mid_head.text = "GEGENSTAND-DETAILS"
	mid_head.add_theme_font_size_override("font_size", 16)
	mid_v.add_child(mid_head)

	var icon_row := HBoxContainer.new()
	icon_row.add_theme_constant_override("separation", 10)
	mid_v.add_child(icon_row)
	_detail_icon = TextureRect.new()
	_detail_icon.custom_minimum_size = Vector2(64, 64)
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_row.add_child(_detail_icon)
	var name_col := VBoxContainer.new()
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icon_row.add_child(name_col)
	_detail_name = Label.new()
	_detail_name.add_theme_font_size_override("font_size", 15)
	_detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_col.add_child(_detail_name)
	_detail_meta = Label.new()
	_detail_meta.add_theme_font_size_override("font_size", 12)
	_detail_meta.modulate = Color(0.75, 0.80, 0.86)
	name_col.add_child(_detail_meta)

	_detail_desc = Label.new()
	_detail_desc.custom_minimum_size = Vector2(260, 74)
	_detail_desc.add_theme_font_size_override("font_size", 12)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.modulate = Color(0.85, 0.88, 0.90)
	mid_v.add_child(_detail_desc)

	_btn_rotate = Button.new()
	_btn_rotate.text = "Drehen 90° [R]"
	_btn_rotate.pressed.connect(_on_rotate_pressed)
	mid_v.add_child(_btn_rotate)

	_btn_transfer = Button.new()
	_btn_transfer.text = "Uebertragen"
	_btn_transfer.pressed.connect(_on_transfer_pressed)
	mid_v.add_child(_btn_transfer)

	_btn_use = Button.new()
	_btn_use.text = "Benutzen / Anlegen"
	_btn_use.pressed.connect(_on_use_pressed)
	mid_v.add_child(_btn_use)

	_btn_disassemble = Button.new()
	_btn_disassemble.text = "In Ersatzteile zerlegen"
	_btn_disassemble.pressed.connect(_on_disassemble_pressed)
	mid_v.add_child(_btn_disassemble)

	_btn_drop = Button.new()
	_btn_drop.text = "Auf Boden werfen"
	_btn_drop.pressed.connect(_on_drop_pressed)
	mid_v.add_child(_btn_drop)

	_parts_lbl = Label.new()
	_parts_lbl.add_theme_font_size_override("font_size", 12)
	_parts_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_parts_lbl.modulate = Color(0.76, 0.88, 0.72)
	mid_v.add_child(_parts_lbl)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.modulate = Color(0.98, 0.84, 0.35)
	mid_v.add_child(_status_lbl)

	# --- RECHTS: Spieler-Rucksack ---
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.custom_minimum_size = Vector2(520, 540)
	cols.add_child(right_panel)
	var right_v := VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 6)
	right_panel.add_child(right_v)

	_right_title = Label.new()
	_right_title.add_theme_font_size_override("font_size", 16)
	right_v.add_child(_right_title)

	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 8)
	right_v.add_child(w_row)
	_weight_bar = ProgressBar.new()
	_weight_bar.custom_minimum_size = Vector2(280, 18)
	_weight_bar.max_value = 100.0
	_weight_bar.show_percentage = false
	w_row.add_child(_weight_bar)
	_weight_lbl = Label.new()
	_weight_lbl.add_theme_font_size_override("font_size", 13)
	w_row.add_child(_weight_lbl)

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.add_child(r_scroll)
	_right_grid = _make_grid()
	_right_grid.inventory_item_selected.connect(_on_right_selected)
	_right_grid.inventory_item_activated.connect(_on_right_activated)
	r_scroll.add_child(_right_grid)


func _open_shell() -> void:
	GameState.ensure_rpg_systems()
	if _backdrop == null:
		_build_ui()
	_selected_item = null
	_status_lbl.text = ""
	_backdrop.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	panel_toggled.emit(true)


func _player_inv() -> LootGridInventory:
	GameState.ensure_rpg_systems()
	return GameState.loot_inventory


func _refresh() -> void:
	var pinv: LootGridInventory = _player_inv()
	if pinv != null:
		pinv.sync_wardrobe_bonus(GameState.wardrobe)
		if _right_grid.inventory != pinv.inventory:
			_right_grid.inventory = pinv.inventory
		var bag_def: Dictionary = LootDatabase.bag_def(pinv.equipped_bag_id)
		var gsz: Vector2i = pinv.grid_size()
		_right_title.text = "DEIN RUCKSACK: %s (%dx%d)" % [
			String(bag_def.get("name", "Taschen")), gsz.x, gsz.y]
		var w_cur: float = pinv.current_weight_kg()
		var w_max: float = maxf(pinv.max_weight_kg(), 0.1)
		var ratio: float = clampf(w_cur / w_max, 0.0, 1.0)
		_weight_bar.value = ratio * 100.0
		if ratio >= 0.90:
			_weight_bar.modulate = Color(0.96, 0.35, 0.30)
		elif ratio >= 0.70:
			_weight_bar.modulate = Color(0.96, 0.76, 0.25)
		else:
			_weight_bar.modulate = Color(0.35, 0.88, 0.48)
		_weight_lbl.text = "%.1f / %.1f kg  |  Beute-Wert: %d EUR" % [
			w_cur, w_max, pinv.total_dirty_value()]
		_parts_lbl.text = "Ersatzteile: Metall %d | Tape %d | W-Teil %d | Optik %d | Elektro %d | Daempfer %d" % [
			pinv.count_item("scrap_metal"),
			pinv.count_item("duct_tape"),
			pinv.count_item("weapon_parts"),
			pinv.count_item("optics_glass"),
			pinv.count_item("electronics_kit"),
			pinv.count_item("suppressor_core"),
		]

	if _active_container != null and is_instance_valid(_active_container) \
			and _active_container.loot_inventory != null:
		_left_title.text = _active_container.container_title.to_upper()
		_left_grid.visible = true
		if _left_grid.inventory != _active_container.loot_inventory.inventory:
			_left_grid.inventory = _active_container.loot_inventory.inventory
		_ground_box.get_parent().visible = false
		_take_all_btn.visible = true
	else:
		_left_title.text = "AM BODEN IN REICHWEITE"
		_left_grid.visible = false
		_left_grid.inventory = null
		_ground_box.get_parent().visible = true
		_refresh_ground_pickups()

	if _trunk_scroll != null:
		_trunk_scroll.visible = _active_trunk != null
		if _active_trunk != null:
			_refresh_trunk_weapons()

	_refresh_details()


func _refresh_trunk_weapons() -> void:
	if _trunk_weapons_box == null or _active_trunk == null:
		return
	for c: Node in _trunk_weapons_box.get_children():
		c.queue_free()
	var hdr := Label.new()
	hdr.text = "WAFFEN-FACH (%d / %d)" % [_active_trunk.trunk_weapons.size(), _active_trunk.max_weapons]
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.modulate = Color(0.95, 0.85, 0.45)
	_trunk_weapons_box.add_child(hdr)

	for i: int in _active_trunk.trunk_weapons.size():
		var w: Dictionary = _active_trunk.trunk_weapons[i]
		var btn := Button.new()
		var ammo_s: String = " [Nah]" if int(w.get("ammo", -1)) < 0 else " [%d]" % int(w.get("ammo", 0))
		btn.text = "<- Entnehmen: %s%s" % [String(w.get("name", w.get("id", "?"))), ammo_s]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			var res: Dictionary = _active_trunk.take_weapon_to_player(i)
			_status_lbl.text = String(res.get("reason", ""))
			if _player != null and _player.has_method("refresh_view_model"):
				_player.call("refresh_view_model")
			_play_ui_sfx(&"ui_place")
			_refresh())
		_trunk_weapons_box.add_child(btn)

	for w: Dictionary in GameState.WEAPONS:
		var wid: String = String(w.get("id", ""))
		if wid == "fists":
			continue
		var sbtn := Button.new()
		sbtn.text = "Einlagern -> %s" % String(w.get("name", wid))
		sbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sbtn.pressed.connect(func() -> void:
			var res: Dictionary = _active_trunk.store_player_weapon(wid)
			_status_lbl.text = String(res.get("reason", ""))
			if _player != null and _player.has_method("refresh_view_model"):
				_player.call("refresh_view_model")
			_play_ui_sfx(&"ui_remove")
			_refresh())
		_trunk_weapons_box.add_child(sbtn)


func _refresh_ground_pickups() -> void:
	for c: Node in _ground_box.get_children():
		c.queue_free()
	var nearby: Array[LootPickupProp] = _find_nearby_pickups()
	_take_all_btn.visible = not nearby.is_empty()
	if nearby.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Keine losen Gegenstaende im Umkreis von 3,5 m."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.modulate = Color(0.65, 0.68, 0.72)
		_ground_box.add_child(empty_lbl)
		return
	for prop: LootPickupProp in nearby:
		var btn := Button.new()
		btn.text = prop.get_interact_prompt().replace("[E] ", "")
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			if is_instance_valid(prop):
				prop.pickup_by(_player)
				_refresh()
		)
		_ground_box.add_child(btn)


func _find_nearby_pickups() -> Array[LootPickupProp]:
	var out: Array[LootPickupProp] = []
	if _player == null or not is_instance_valid(_player) or not (_player is Node3D):
		return out
	var origin: Vector3 = (_player as Node3D).global_position
	var root: Node = get_tree().current_scene
	if root == null:
		return out
	for node: Node in root.find_children("*", "LootPickupProp", true, false):
		var prop: LootPickupProp = node as LootPickupProp
		if prop != null and is_instance_valid(prop) \
				and prop.global_position.distance_to(origin) <= 3.8:
			out.append(prop)
	return out


func _on_left_selected(item: InventoryItem) -> void:
	_selected_item = item
	_selected_from_left = true
	_refresh_details()


func _on_right_selected(item: InventoryItem) -> void:
	_selected_item = item
	_selected_from_left = false
	_refresh_details()


func _on_left_activated(item: InventoryItem) -> void:
	_selected_item = item
	_selected_from_left = true
	_on_transfer_pressed()


func _on_right_activated(item: InventoryItem) -> void:
	_selected_item = item
	_selected_from_left = false
	if _active_container != null and is_instance_valid(_active_container):
		_on_transfer_pressed()
	else:
		_on_use_pressed()


func _play_ui_sfx(key: StringName) -> void:
	if _player is Node3D and is_instance_valid(_player):
		AudioDirector.play_at(key, (_player as Node3D).global_position, 0.45, 1.15)


func _refresh_details() -> void:
	if _selected_item == null or not is_instance_valid(_selected_item) \
			or _selected_item.get_prototype() == null:
		_detail_icon.texture = null
		_detail_name.text = "Nichts ausgewaehlt"
		_detail_meta.text = ""
		_detail_desc.text = "Klicke ein Item im Raster an, um Details zu sehen, es mit [R] zu drehen oder rueberzuziehen."
		_btn_rotate.disabled = true
		_btn_transfer.disabled = true
		_btn_use.disabled = true
		_btn_disassemble.disabled = true
		_btn_drop.disabled = true
		return

	var pid: String = _selected_item.get_prototype().get_prototype_id()
	var def: Dictionary = LootDatabase.item_def(pid)
	var sz: Vector2i = LootDatabase.item_size(pid)
	var w_tot: float = LootDatabase.item_weight(pid) * float(_selected_item.get_stack_size())
	_detail_icon.texture = LootIconFactory.icon_for(pid)
	_detail_name.text = LootDatabase.item_name(pid)
	_detail_meta.text = "%dx%d Felder | %.2f kg | Menge: %d | Wert: %d EUR" % [
		sz.x, sz.y, w_tot, _selected_item.get_stack_size(), int(def.get("dirty_eur", 0))]

	var recipe: Dictionary = LootDatabase.disassemble_recipe(pid)
	var desc_lines: PackedStringArray = []
	var cat: String = LootDatabase.item_category(pid)
	if cat == "bag":
		desc_lines.append("Erweitert Raster auf %dx%d (+%.0f kg Traglast)." % [
			int(def.get("grid_cols", 6)), int(def.get("grid_rows", 4)),
			float(def.get("carry_bonus_kg", 0.0))])
	elif cat == "ammo":
		desc_lines.append("Benutzen laedt +%d Schuss in deine %s." % [
			int(def.get("ammo_amount", 10)), String(def.get("ammo_type", "Waffe"))])
	elif cat == "medical":
		desc_lines.append("Stellt Gesundheit/Ausdauer im Kampf wieder her.")
	elif cat == "melee_part":
		desc_lines.append("Werkbank-Rohling fuer Kombi-Nahkampfwaffen.")
	elif cat == "part":
		desc_lines.append("Ersatzteil fuer Waffen-Aufsaetze & Upgrades an der Werkbank.")
	if not recipe.is_empty():
		var parts_str: PackedStringArray = []
		for rk: Variant in recipe.keys():
			parts_str.append("%dx %s" % [int(recipe[rk]), LootDatabase.item_short(String(rk))])
		desc_lines.append("Zerlegen liefert: %s" % ", ".join(parts_str))
	_detail_desc.text = "\n".join(desc_lines)

	var in_player: bool = not _selected_from_left
	_btn_rotate.disabled = false
	_btn_transfer.disabled = _active_container == null or not is_instance_valid(_active_container)
	_btn_transfer.text = "Ins Inventar nehmen" if _selected_from_left else "In Behaelter legen"
	_btn_use.disabled = not in_player or not (cat in ["medical", "ammo", "bag", "cash", "melee_part"])
	_btn_disassemble.disabled = not in_player or recipe.is_empty()
	_btn_drop.disabled = not in_player


func _on_rotate_pressed() -> void:
	if _selected_item == null:
		return
	var owner_inv: LootGridInventory = _active_container.loot_inventory \
		if (_selected_from_left and _active_container != null) else _player_inv()
	if owner_inv == null:
		return
	if owner_inv.rotate_item(_selected_item):
		_play_ui_sfx(&"ui_rotate")
		_status_lbl.text = "Gedreht!"
	else:
		_status_lbl.text = "Kein Platz zum Drehen!"
	_refresh_details()


func _on_transfer_pressed() -> void:
	if _selected_item == null or _active_container == null or not is_instance_valid(_active_container):
		return
	var pinv: LootGridInventory = _player_inv()
	var cinv: LootGridInventory = _active_container.loot_inventory
	var src: LootGridInventory = cinv if _selected_from_left else pinv
	var dst: LootGridInventory = pinv if _selected_from_left else cinv
	var res: Dictionary = src.transfer_item_to(_selected_item, dst)
	if int(res.get("moved", 0)) > 0:
		_selected_item = null
		_play_ui_sfx(&"ui_place")
		_status_lbl.text = "Uebertragen!"
	else:
		_status_lbl.text = "Ziel voll oder zu schwer!"
	_refresh()


func _on_take_all_pressed() -> void:
	var pinv: LootGridInventory = _player_inv()
	if pinv == null:
		return
	if _active_container != null and is_instance_valid(_active_container):
		var moved: int = pinv.merge_all_from(_active_container.loot_inventory)
		_selected_item = null
		if moved > 0:
			_play_ui_sfx(&"ampel_gruen")
		_status_lbl.text = "%d Gegenstaende eingesteckt." % moved if moved > 0 \
			else "Rucksack voll oder Behaelter leer!"
	else:
		var got: int = 0
		for prop: LootPickupProp in _find_nearby_pickups():
			if prop.pickup_by(_player):
				got += 1
		if got > 0:
			_play_ui_sfx(&"ampel_gruen")
		_status_lbl.text = "%d Boden-Items aufgehoben." % got
	_refresh()


func _on_use_pressed() -> void:
	if _selected_item == null or _selected_from_left:
		return
	var pinv: LootGridInventory = _player_inv()
	if pinv == null or _selected_item.get_prototype() == null:
		return
	var pid: String = _selected_item.get_prototype().get_prototype_id()
	var def: Dictionary = LootDatabase.item_def(pid)
	var cat: String = LootDatabase.item_category(pid)

	if cat == "cash":
		var eur: int = int(def.get("cash_value", 0))
		if pinv.remove_item_amount(pid, 1):
			GameState.add_money(eur)
			_status_lbl.text = "+%d EUR eingesteckt." % eur
	elif cat == "ammo":
		var w_id: String = String(def.get("ammo_type", "pistol"))
		var amt: int = int(def.get("ammo_amount", 10))
		if pinv.remove_item_amount(pid, 1):
			GameState.add_ammo(w_id, amt)
			if pid == "tactical_flash" and _player != null and _player.has_method("grant_tactical"):
				_player.call("grant_tactical", "flash", amt)
				_status_lbl.text = "+%d Blendgranaten geladen!" % amt
			elif pid == "tactical_smoke" and _player != null and _player.has_method("grant_tactical"):
				_player.call("grant_tactical", "smoke", amt)
				_status_lbl.text = "+%d Nebelgranaten geladen!" % amt
			else:
				_status_lbl.text = "+%d Schuss (%s) geladen." % [amt, w_id.to_upper()]
			_play_ui_sfx(&"ui_place")
	elif cat == "medical":
		var heal: float = float(def.get("heal_amount", 0.0))
		var sub_id: String = String(def.get("substance_id", "bandage"))
		if pinv.remove_item_amount(pid, 1):
			if heal > 0.0 and _player != null and _player.has_method("heal"):
				_player.call("heal", heal)
				_status_lbl.text = "+%.0f HP geheilt!" % heal
			else:
				var ok_sub: Dictionary = GameState.consume_substance_id(sub_id, _player)
				_status_lbl.text = String(ok_sub.get("reason", "%s benutzt!" % LootDatabase.item_name(pid)))
	elif cat == "bag":
		var wardrobe_id: String = String(def.get("wardrobe_id", "backpack_small"))
		var prev_bag: String = pinv.equipped_bag_id
		pinv.remove_item_amount(pid, 1)
		var res: Dictionary = pinv.equip_bag(pid)
		if bool(res.get("ok", false)):
			GameState.wardrobe.buy_and_equip(wardrobe_id, func(_p: int) -> bool: return true)
			if _player != null and _player.has_method("refresh_wardrobe_visuals"):
				_player.call("refresh_wardrobe_visuals")
			if prev_bag != "bag_none" and not LootDatabase.item_def(prev_bag).is_empty():
				var ret: Dictionary = pinv.try_add_item(prev_bag, 1)
				if int(ret.get("added", 0)) == 0 and _player is Node3D:
					LootCoordinator.drop_item_in_world(prev_bag, 1, (_player as Node3D).global_position)
			_status_lbl.text = "Neuer Rucksack angelegt (%dx%d)!" % [
				int(res.get("cols", 5)), int(res.get("rows", 4))]
		else:
			pinv.try_add_item(pid, 1)
			_status_lbl.text = String(res.get("reason", "Rucksack-Wechsel fehlgeschlagen!"))
	elif cat == "melee_part":
		var wb_part: String = String(def.get("wb_part_id", pid))
		if GameState.workbench_ref != null and GameState.workbench_ref.has_method("grant_part"):
			if pinv.remove_item_amount(pid, 1):
				GameState.workbench_ref.call("grant_part", wb_part, 1)
				_status_lbl.text = "%s ans Werkbank-Teilelager geschickt!" % LootDatabase.item_name(pid)
		else:
			_status_lbl.text = "Gehe zur Werkbank, um %s zu verbauen!" % LootDatabase.item_name(pid)

	_selected_item = null
	_refresh()


func _on_disassemble_pressed() -> void:
	if _selected_item == null or _selected_from_left:
		return
	var pinv: LootGridInventory = _player_inv()
	if pinv == null:
		return
	var res: Dictionary = pinv.disassemble_item(_selected_item)
	if bool(res.get("ok", false)):
		_play_ui_sfx(&"ui_remove")
		var out_str: PackedStringArray = []
		var yielded: Dictionary = res.get("yielded", {}) as Dictionary
		for k: Variant in yielded.keys():
			out_str.append("%dx %s" % [int(yielded[k]), LootDatabase.item_short(String(k))])
		var overflow: Array = res.get("overflow", []) as Array
		if not overflow.is_empty() and _player is Node3D:
			for ov: Variant in overflow:
				if ov is Dictionary:
					var d: Dictionary = ov as Dictionary
					LootCoordinator.drop_item_in_world(String(d["id"]), int(d["count"]),
						(_player as Node3D).global_position)
		_status_lbl.text = "Zerlegt -> %s" % (", ".join(out_str) if not out_str.is_empty() else "Am Boden")
		_selected_item = null
	else:
		_status_lbl.text = String(res.get("reason", "Nicht zerlegbar!"))
	_refresh()


func _on_drop_pressed() -> void:
	if _selected_item == null or _selected_from_left:
		return
	var pinv: LootGridInventory = _player_inv()
	if pinv == null or _selected_item.get_prototype() == null:
		return
	var pid: String = _selected_item.get_prototype().get_prototype_id()
	if pinv.remove_item_amount(pid, 1):
		_play_ui_sfx(&"ui_remove")
		if _player is Node3D:
			var p3d: Node3D = _player as Node3D
			var drop_pos: Vector3 = p3d.global_position + (-p3d.global_transform.basis.z) * 1.1
			LootCoordinator.drop_item_in_world(pid, 1, drop_pos)
		_status_lbl.text = "%s auf Boden geworfen." % LootDatabase.item_name(pid)
	_selected_item = null
	_refresh()
