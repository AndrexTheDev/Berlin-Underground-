class_name CityMapPanel
extends ColorRect
## GTA-5-Style Interaktiver Berlin-Stadtplan ([M]):
## Dunkle Satelliten-/Kartenansicht mit GPS-Navigationsroute, klickbarer
## GTA-5-Legenden-Seitenleiste (Schnellsprung zu Mission, Versteck, Hehler,
## Club, U-Bahn), Zoom, Schwenken und Live-Positionsdaten.

const CityMapDrawHelper := preload("res://scripts/ui/city_map_draw_helper.gd")

signal waypoint_changed(pos: Vector3)
signal closed()

var player: Node3D = null
var mission_system: MissionSystem = null
var police: PoliceDirector = null
var transit_ride: Node3D = null
var public_transit: PublicTransitSystem = null
var nightlife: Node = null
var interior_builder: Node = null
var custom_waypoint: Vector3 = Vector3.INF

var view_center: Vector2 = Vector2.ZERO
var pixels_per_meter: float = 0.16

var _canvas: Control = null
var _footer: Label = null
var _header_info: Label = null
var _poi_list: VBoxContainer = null
var _dragging: bool = false
var _drag_total: float = 0.0
var _cursor_world: Vector2 = Vector2.ZERO


func _ready() -> void:
	name = "CityMapPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.025, 0.035, 0.94)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func setup(p_player: Node3D, p_missions: MissionSystem, p_police: PoliceDirector,
		p_transit: Node3D, p_nightlife: Node, p_interiors: Node,
		p_public_transit: PublicTransitSystem = null) -> void:
	player = p_player
	mission_system = p_missions
	police = p_police
	transit_ride = p_transit
	nightlife = p_nightlife
	interior_builder = p_interiors
	public_transit = p_public_transit


func open_map() -> void:
	if player != null and is_instance_valid(player):
		view_center = Vector2(player.global_position.x, player.global_position.z)
	visible = true
	_rebuild_sidebar()
	if _canvas != null:
		_canvas.queue_redraw()
	_update_footer()
	AudioDirector.play_ui(&"ui_open", 0.40)


func close_map() -> void:
	if not visible:
		return
	visible = false
	_dragging = false
	AudioDirector.play_ui(&"ui_close", 0.35)
	closed.emit()


func toggle_map() -> bool:
	if visible:
		close_map()
	else:
		open_map()
	return visible


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 24.0
	root.offset_top = 18.0
	root.offset_right = -24.0
	root.offset_bottom = -16.0
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# --- GTA-5 Top-Header ---
	var header_panel := PanelContainer.new()
	var h_sb := StyleBoxFlat.new()
	h_sb.bg_color = Color(0.05, 0.07, 0.10, 0.95)
	h_sb.border_color = Color(0.24, 0.62, 0.96, 0.85)
	h_sb.border_width_bottom = 3
	h_sb.content_margin_left = 14
	h_sb.content_margin_right = 14
	h_sb.content_margin_top = 8
	h_sb.content_margin_bottom = 8
	header_panel.add_theme_stylebox_override("panel", h_sb)
	root.add_child(header_panel)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	header_panel.add_child(top)

	var icon_lbl := Label.new()
	KenneyIcons.apply_to_label(icon_lbl, KenneyIcons.FLAG, 20, Color(0.32, 0.78, 1.0), "★")
	top.add_child(icon_lbl)

	var title := Label.new()
	title.text = "BERLIN — KARTE & GPS"
	title.add_theme_font_size_override("font_size", 18)
	title.modulate = Color(0.95, 0.96, 0.98)
	top.add_child(title)

	_header_info = Label.new()
	_header_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_header_info.add_theme_font_size_override("font_size", 13)
	_header_info.modulate = Color(0.76, 0.86, 0.94)
	top.add_child(_header_info)

	for spec: Array in [
		["+ Zoom", func() -> void: _zoom_by(1.35)],
		["- Zoom", func() -> void: _zoom_by(1.0 / 1.35)],
		["Spieler", func() -> void: _center_on_player()],
		["GPS aus", func() -> void: _clear_waypoint()],
		["Zurück [M]", func() -> void: close_map()],
	]:
		var btn := Button.new()
		btn.text = String(spec[0])
		btn.custom_minimum_size = Vector2(90, 30)
		btn.pressed.connect(spec[1] as Callable)
		top.add_child(btn)

	# --- Hauptbereich: Karte links + GTA-5 Legende/Schnellziele rechts ---
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var m_sb := StyleBoxFlat.new()
	m_sb.bg_color = Color(0.04, 0.05, 0.07, 1.0)
	m_sb.border_color = Color(0.22, 0.30, 0.42, 0.9)
	m_sb.set_border_width_all(2)
	map_frame.add_theme_stylebox_override("panel", m_sb)
	body.add_child(map_frame)

	_canvas = Control.new()
	_canvas.name = "MapCanvas"
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_map)
	_canvas.gui_input.connect(_on_canvas_input)
	map_frame.add_child(_canvas)

	var side_panel := PanelContainer.new()
	side_panel.custom_minimum_size = Vector2(276, 0)
	var s_sb := StyleBoxFlat.new()
	s_sb.bg_color = Color(0.05, 0.065, 0.09, 0.96)
	s_sb.border_color = Color(0.20, 0.28, 0.38, 0.9)
	s_sb.set_border_width_all(1)
	s_sb.content_margin_left = 10
	s_sb.content_margin_right = 10
	s_sb.content_margin_top = 10
	s_sb.content_margin_bottom = 10
	side_panel.add_theme_stylebox_override("panel", s_sb)
	body.add_child(side_panel)

	var side_vbox := VBoxContainer.new()
	side_vbox.add_theme_constant_override("separation", 6)
	side_panel.add_child(side_vbox)

	var leg_hdr := Label.new()
	leg_hdr.text = "ORTE & SCHNELL-GPS"
	leg_hdr.add_theme_font_size_override("font_size", 14)
	leg_hdr.modulate = Color(0.36, 0.80, 1.0)
	side_vbox.add_child(leg_hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_vbox.add_child(scroll)

	_poi_list = VBoxContainer.new()
	_poi_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_poi_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_poi_list)

	_footer = Label.new()
	_footer.add_theme_font_size_override("font_size", 13)
	_footer.modulate = Color(0.80, 0.86, 0.88)
	_footer.text = _legend_text()
	root.add_child(_footer)


func _rebuild_sidebar() -> void:
	if _poi_list == null:
		return
	for c: Node in _poi_list.get_children():
		c.queue_free()
	var mpos: Vector3 = _active_mission_pos()
	if mpos != Vector3.INF:
		_add_poi_button("Missionsziel", mpos, Color(1.0, 0.86, 0.16))
	_add_poi_button("Kiez-Spielplatz (Alex)", Vector3(44.0, 0.0, -44.0), Color(0.32, 0.92, 0.56))
	if public_transit != null and is_instance_valid(public_transit):
		for ld: Dictionary in public_transit.get_map_lines():
			var lname: String = String(ld.get("name", ""))
			var col: Color = ld.get("color", Color.WHITE) as Color
			for s_var: Variant in (ld.get("stops", []) as Array):
				var sd: Dictionary = s_var as Dictionary
				if bool(sd.get("outside_berlin", false)):
					_add_poi_button("%s: %s (Brandenburg)" % [lname, String(sd.get("name", ""))],
						sd.get("pos", Vector3.ZERO) as Vector3, col)
	if GameState.safehouses != null:
		for s: Dictionary in GameState.safehouses.all_safehouses():
			var a: Array = s.get("world_pos", s.get("door_pos", []))
			if a.size() >= 3:
				var sid: String = String(s.get("id", ""))
				var owned: bool = GameState.safehouses.is_owned(sid)
				var sname: String = String(s.get("name", sid))
				_add_poi_button("%s (%s)" % [sname, "Eigen" if owned else "Versteck"],
					Vector3(float(a[0]), float(a[1]), float(a[2])),
					Color(0.30, 0.94, 0.52) if owned else Color(0.72, 0.76, 0.82))
	if GameState.fence_sys != null:
		for f: Dictionary in GameState.fence_sys.all_fences():
			var a: Array = f.get("world_pos", [])
			if a.size() >= 3:
				_add_poi_button("Hehler: %s" % String(f.get("name", "Kiez")),
					Vector3(float(a[0]), float(a[1]), float(a[2])),
					Color(0.96, 0.56, 0.18))
	if nightlife != null and is_instance_valid(nightlife):
		var placed: Variant = nightlife.get("placed")
		if placed is Array:
			var added: int = 0
			for v: Variant in placed as Array:
				if v is Dictionary and added < 6:
					var vp: Vector3 = (v as Dictionary).get("pos", Vector3.ZERO) as Vector3
					var vname: String = String((v as Dictionary).get("name", "Club"))
					_add_poi_button("Club: %s" % vname.left(20), vp, Color(0.95, 0.44, 0.86))
					added += 1


func _add_poi_button(label_txt: String, wp: Vector3, accent: Color) -> void:
	var btn := Button.new()
	btn.text = label_txt
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(246, 28)
	btn.add_theme_font_size_override("font_size", 12)
	btn.modulate = accent
	btn.pressed.connect(func() -> void:
		view_center = Vector2(wp.x, wp.z)
		custom_waypoint = Vector3(wp.x, 1.0, wp.z)
		waypoint_changed.emit(custom_waypoint)
		AudioDirector.play_ui(&"ui_confirm", 0.42)
		if _canvas != null:
			_canvas.queue_redraw()
		_update_footer())
	_poi_list.add_child(btn)


func _zoom_by(factor: float) -> void:
	pixels_per_meter = clampf(pixels_per_meter * factor, 0.012, 1.25)
	if _canvas != null:
		_canvas.queue_redraw()
	_update_footer()


func _center_on_player() -> void:
	if player != null and is_instance_valid(player):
		view_center = Vector2(player.global_position.x, player.global_position.z)
	else:
		view_center = Vector2.ZERO
	if _canvas != null:
		_canvas.queue_redraw()


func _clear_waypoint() -> void:
	custom_waypoint = Vector3.INF
	waypoint_changed.emit(Vector3.INF)
	AudioDirector.play_ui(&"ui_click", 0.35)
	if _canvas != null:
		_canvas.queue_redraw()
	_update_footer()


func _world_to_screen(wx: float, wz: float) -> Vector2:
	if _canvas == null:
		return Vector2.ZERO
	var half: Vector2 = _canvas.size * 0.5
	return half + (Vector2(wx, wz) - view_center) * pixels_per_meter


func _screen_to_world(sp: Vector2) -> Vector2:
	if _canvas == null:
		return Vector2.ZERO
	var half: Vector2 = _canvas.size * 0.5
	return view_center + (sp - half) / maxf(pixels_per_meter, 0.001)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_by(1.22)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_by(1.0 / 1.22)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_total = 0.0
			else:
				var was_click: bool = _drag_total < 6.0
				_dragging = false
				if was_click:
					var wp: Vector2 = _screen_to_world(mb.position)
					custom_waypoint = Vector3(wp.x, 1.0, wp.y)
					waypoint_changed.emit(custom_waypoint)
					AudioDirector.play_ui(&"ui_confirm", 0.45)
					_canvas.queue_redraw()
					_update_footer()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_clear_waypoint()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_cursor_world = _screen_to_world(mm.position)
		if _dragging:
			view_center -= mm.relative / maxf(pixels_per_meter, 0.001)
			_drag_total += mm.relative.length()
			_canvas.queue_redraw()
		_update_footer()


func _update_footer() -> void:
	var dist_txt: String = ""
	if player != null and is_instance_valid(player):
		var p2 := Vector2(player.global_position.x, player.global_position.z)
		dist_txt = "Cursor: %.0f, %.0f (%.0f m)" % [
			_cursor_world.x, _cursor_world.y, p2.distance_to(_cursor_world)]
		if GameState.factions != null:
			var dname: String = GameState.factions.district_at(
				Vector3(_cursor_world.x, 0.0, _cursor_world.y)).capitalize()
			dist_txt += " · %s" % dname
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree != null:
		var wn: Node = tree.get_first_node_in_group(&"weather_system")
		if wn != null and wn.has_method("forecast_summary"):
			dist_txt += "  |  %s" % String(wn.call("forecast_summary"))
	if _header_info != null:
		_header_info.text = dist_txt
	if _footer != null:
		_footer.text = _legend_text() + ("  |  " + dist_txt if not dist_txt.is_empty() else "")


func _legend_text() -> String:
	return "Linksklick: GPS setzen · Rechtsklick: GPS löschen · Ziehen: Schwenken · Mausrad: Zoom"


func _draw_map() -> void:
	CityMapDrawHelper.draw_map(_canvas, view_center, pixels_per_meter,
		player, police, transit_ride, public_transit, nightlife,
		interior_builder, custom_waypoint, _active_mission_pos())



func _active_mission_pos() -> Vector3:
	if mission_system == null or not is_instance_valid(mission_system):
		return Vector3.INF
	if mission_system.active_mission.is_empty():
		return Vector3.INF
	var stage: Variant = mission_system.call("_current_stage")
	if stage is Dictionary:
		var tp: Variant = (stage as Dictionary).get("target_pos", null)
		if tp is Array and (tp as Array).size() >= 3:
			var arr := tp as Array
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.INF
