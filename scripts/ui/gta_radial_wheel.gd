class_name GtaRadialWheel
extends RadialMenu2D
## GTA-5-Waffenrad & Fluch-/Gestenrad auf Basis von `addons/iRadialMenu` (MIT)
## und `addons/kenney_icons` (CC0-1.0).

signal item_chosen(index: int, item_id: String)

var wheel_mode: String = "weapon"
var _item_meta: Array[Dictionary] = []
var _last_valid_idx: int = -1
var _was_time_scaled: bool = false


func _ready() -> void:
	super._ready()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_PASS
	visible = false
	_configure_gta_style()
	selection_changed.connect(_on_hover_changed)
	selected.connect(_on_radial_selected)


func _configure_gta_style() -> void:
	var s := RadialMenuSettings.new()
	s.start_angle_offset = -90.0
	s.bg_circle_color = Color(0.05, 0.06, 0.09, 0.88)
	s.hover_color = Color(0.18, 0.56, 0.92, 0.86)
	s.hover_child_modulate = Color.WHITE
	s.reticle_outer_enabled = true
	s.reticle_inner_enabled = true
	s.reticle_separator_enabled = true
	s.reticle_outer_width = 4
	s.reticle_inner_width = 3
	s.reticle_separator_width = 3
	s.reticle_outer_color = Color(0.32, 0.72, 0.98, 0.92)
	s.reticle_inner_color = Color(0.24, 0.58, 0.86, 0.78)
	s.reticle_separator_color = Color(0.03, 0.04, 0.06, 0.95)
	s.reticle_separator_type = RadialMenuSettings.SeparatorType.LINE
	s.dim_autosize = false
	s.dim_outer_radius = 232
	s.dim_inner_radius_ratio = 0.44
	s.preview_show = false
	s.keep_selection_outside = true
	s.action_released = false
	settings = s
	custom_minimum_size = Vector2(520, 520)
	size = Vector2(520, 520)


func open_weapons(current_idx: int) -> void:
	wheel_mode = "weapon"
	settings.hover_color = Color(0.16, 0.56, 0.94, 0.88)
	settings.reticle_outer_color = Color(0.34, 0.76, 1.0, 0.95)
	_item_meta.clear()
	var built: Array[RadialMenuItem] = []
	for i: int in range(GameState.WEAPONS.size()):
		var w: Dictionary = GameState.WEAPONS[i] as Dictionary
		var wid: String = String(w.get("id", "fists"))
		var ammo: int = int(w.get("ammo", -1))
		var sub: String = "Nahkampf" if ammo < 0 else ("%d Schuss" % ammo)
		var it := RadialMenuItem.new()
		it.name = String(w.get("name", wid))
		it.description = sub
		built.append(it)
		_item_meta.append({
			"id": wid,
			"short": _weapon_short(wid),
			"sub": "∞" if ammo < 0 else str(ammo),
			"icon": _weapon_icon(wid),
			"accent": Color(0.36, 0.82, 1.0) if i == current_idx else Color(0.84, 0.88, 0.92),
		})
	items = built
	selected_idx = clampi(current_idx, 0, maxi(items.size() - 1, 0))
	_last_valid_idx = selected_idx
	visible = true
	update()
	Engine.time_scale = 0.28
	_was_time_scaled = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_swears(current_idx: int) -> void:
	wheel_mode = "swear"
	settings.hover_color = Color(0.86, 0.24, 0.20, 0.88)
	settings.reticle_outer_color = Color(0.98, 0.42, 0.26, 0.95)
	_item_meta.clear()
	var built: Array[RadialMenuItem] = []
	for i: int in range(SwearSystem.STYLES.size()):
		var st: Dictionary = SwearSystem.STYLES[i] as Dictionary
		var sid: String = String(st.get("id", ""))
		var it := RadialMenuItem.new()
		it.name = String(st.get("label", sid))
		it.description = String(st.get("desc", ""))
		built.append(it)
		_item_meta.append({
			"id": sid,
			"short": String(st.get("label", sid)),
			"sub": "Geste",
			"icon": _swear_icon(sid),
			"accent": st.get("color", Color.WHITE) as Color,
		})
	items = built
	selected_idx = clampi(current_idx, 0, maxi(items.size() - 1, 0))
	_last_valid_idx = selected_idx
	visible = true
	update()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func get_item_count() -> int:
	return items.size()


func close_wheel(confirm: bool = true) -> int:
	if not visible:
		return -1
	var chosen: int = selected_idx if selected_idx >= 0 else _last_valid_idx
	visible = false
	if _was_time_scaled:
		Engine.time_scale = 1.0
		_was_time_scaled = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if confirm and chosen >= 0 and chosen < _item_meta.size():
		var chosen_id: String = String(_item_meta[chosen].get("id", ""))
		item_chosen.emit(chosen, chosen_id)
		return chosen
	return -1


func _on_hover_changed(idx: int) -> void:
	if idx >= 0:
		_last_valid_idx = idx
		AudioDirector.play_ui(&"ui_click", 0.25)


func _on_radial_selected(idx: int, _name: String) -> void:
	if idx >= 0:
		_last_valid_idx = idx
	close_wheel(true)


func _draw() -> void:
	if not visible or items.is_empty():
		return
	super._draw()
	var f_ui: Font = ThemeDB.fallback_font
	var f_ico: Font = KenneyIcons.get_font()
	for i: int in range(items.size()):
		var pos_v: Variant = get_item_position_2d(i)
		if not (pos_v is Vector2):
			continue
		var p: Vector2 = center + (pos_v as Vector2)
		var meta: Dictionary = _item_meta[i] if i < _item_meta.size() else {}
		var is_sel: bool = (i == selected_idx) or (selected_idx == -1 and i == _last_valid_idx)
		var col: Color = Color.WHITE if is_sel else (meta.get("accent", Color(0.86, 0.90, 0.95)) as Color)
		if f_ico != null:
			draw_string(f_ico, p + Vector2(-22.0, -4.0), String(meta.get("icon", KenneyIcons.STAR)),
				HORIZONTAL_ALIGNMENT_CENTER, 44.0, 20, col)
		if f_ui != null:
			draw_string(f_ui, p + Vector2(-46.0, 14.0), String(meta.get("short", "")),
				HORIZONTAL_ALIGNMENT_CENTER, 92.0, 12, col)
			draw_string(f_ui, p + Vector2(-36.0, 28.0), String(meta.get("sub", "")),
				HORIZONTAL_ALIGNMENT_CENTER, 72.0, 11, Color(0.76, 0.84, 0.90, 0.90))
	_draw_gta_center_info(f_ui)


func _draw_gta_center_info(f_ui: Font) -> void:
	if f_ui == null:
		return
	var idx: int = selected_idx if selected_idx >= 0 else _last_valid_idx
	draw_circle(center, float(settings.dim_outer_radius) * settings.dim_inner_radius_ratio - 4.0,
		Color(0.04, 0.05, 0.07, 0.92))
	if idx < 0 or idx >= items.size():
		return
	var cur: RadialMenuItem = items[idx]
	var hdr: String = "WAFFENRAD" if wheel_mode == "weapon" else "FLUCH & GESTE"
	var hdr_col: Color = Color(0.38, 0.80, 1.0) if wheel_mode == "weapon" else Color(0.98, 0.46, 0.30)
	draw_string(f_ui, center + Vector2(-90.0, -34.0), hdr,
		HORIZONTAL_ALIGNMENT_CENTER, 180.0, 11, hdr_col)
	draw_string(f_ui, center + Vector2(-90.0, -8.0), cur.name,
		HORIZONTAL_ALIGNMENT_CENTER, 180.0, 17, Color.WHITE)
	draw_multiline_string(f_ui, center + Vector2(-84.0, 14.0), cur.description,
		HORIZONTAL_ALIGNMENT_CENTER, 168.0, 11, 3, Color(0.78, 0.84, 0.88))


static func _weapon_short(wid: String) -> String:
	match wid:
		"fists":
			return "Fäuste"
		"machete":
			return "Machete"
		"shovel":
			return "Schaufel"
		"pistol":
			return "Pistole"
		"smg":
			return "MP5"
		"shotgun":
			return "Schrot"
		"rifle":
			return "Sturmgew."
		"sniper":
			return "Sniper"
		"grenade":
			return "Granate"
		"launcher":
			return "Werfer"
		"lasso":
			return "Lasso"
		"bottle":
			return "Flasche"
		"pipe":
			return "Rohr"
		"sandbox_tool":
			return "Toolgun"
	return wid.capitalize().left(9)


static func _weapon_icon(wid: String) -> String:
	match wid:
		"fists", "machete", "shovel", "pipe", "bottle":
			return KenneyIcons.FIST
		"pistol", "smg", "shotgun", "rifle", "sniper":
			return KenneyIcons.CURSOR
		"grenade", "launcher":
			return KenneyIcons.WARN
		"lasso":
			return KenneyIcons.RELOAD
		"sandbox_tool":
			return KenneyIcons.WRENCH
	return KenneyIcons.STAR


static func _swear_icon(sid: String) -> String:
	match sid:
		"middle_finger":
			return KenneyIcons.FIST_CIRCLE
		"aggro_curse":
			return KenneyIcons.WARN
		"dismiss_spit":
			return KenneyIcons.TIMES
		"flex_hood":
			return KenneyIcons.USERS
		"cop_bait":
			return KenneyIcons.STAR
		"panic_yell":
			return KenneyIcons.SIGNAL_HIGH
	return KenneyIcons.FIST
