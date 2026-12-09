class_name CityMapPanel
extends ColorRect
## GTA-5-Style Interaktiver Berlin-Stadtplan ([M]):
## Dunkle Satelliten-/Kartenansicht mit GPS-Navigationsroute, klickbarer
## GTA-5-Legenden-Seitenleiste (Schnellsprung zu Mission, Versteck, Hehler,
## Club, U-Bahn), Zoom, Schwenken und Live-Positionsdaten.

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
	if _canvas == null:
		return
	var sz: Vector2 = _canvas.size
	_canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.065, 0.085))
	var top_left_w: Vector2 = _screen_to_world(Vector2.ZERO)
	var bot_right_w: Vector2 = _screen_to_world(sz)
	var step: float = WorldBuilder.get_chunk_size()

	# 1. Strassenraster
	var gx: float = floor(top_left_w.x / step) * step
	while gx <= bot_right_w.x:
		var sx: float = _world_to_screen(gx, view_center.y).x
		_canvas.draw_line(Vector2(sx, 0.0), Vector2(sx, sz.y), Color(0.24, 0.27, 0.30, 0.60), 1.6)
		gx += step
	var gz: float = floor(top_left_w.y / step) * step
	while gz <= bot_right_w.y:
		var sy: float = _world_to_screen(view_center.x, gz).y
		_canvas.draw_line(Vector2(0.0, sy), Vector2(sz.x, sy), Color(0.24, 0.27, 0.30, 0.60), 1.6)
		gz += step

	# 2. Parks
	for pd: Dictionary in WorldBuilder.park_rects():
		var cx: float = float(pd.get("cx", 0.0))
		var cz: float = float(pd.get("cz", 0.0))
		var hx: float = float(pd.get("sx", 0.0)) * 0.5
		var hz: float = float(pd.get("sz", 0.0)) * 0.5
		var p_tl: Vector2 = _world_to_screen(cx - hx, cz - hz)
		var p_br: Vector2 = _world_to_screen(cx + hx, cz + hz)
		var r := Rect2(p_tl, p_br - p_tl)
		if r.size.x >= 2.0 and r.size.y >= 2.0:
			_canvas.draw_rect(r, Color(0.14, 0.34, 0.18, 0.65))
			_canvas.draw_rect(r, Color(0.28, 0.62, 0.34, 0.8), false, 1.5)

	# 3. Spree
	var prev_r: Vector2 = Vector2.ZERO
	var first_r: bool = true
	var rx: float = top_left_w.x
	var rstep: float = maxf(40.0, (bot_right_w.x - top_left_w.x) / 90.0)
	while rx <= bot_right_w.x + rstep:
		var rz: float = WorldBuilder.river_center_z(rx)
		var rp: Vector2 = _world_to_screen(rx, rz)
		if not first_r:
			_canvas.draw_line(prev_r, rp, Color(0.16, 0.40, 0.66, 0.90), maxf(3.0, 55.0 * pixels_per_meter))
		prev_r = rp
		first_r = false
		rx += rstep

	# 4. U-Bahn-Linien & Stationen
	if transit_ride != null and is_instance_valid(transit_ride):
		var tlines: Variant = transit_ride.get("lines")
		if tlines is Dictionary:
			for lname: Variant in (tlines as Dictionary).keys():
				var stops: Array = (tlines as Dictionary)[lname] as Array
				var lcol := Color(0.32, 0.64, 0.92, 0.72)
				if String(lname).contains("2"):
					lcol = Color(0.88, 0.36, 0.22, 0.72)
				elif String(lname).contains("8"):
					lcol = Color(0.24, 0.56, 0.90, 0.72)
				elif String(lname).contains("5"):
					lcol = Color(0.54, 0.36, 0.24, 0.72)
				var prev_st: Vector2 = Vector2.ZERO
				for i: int in range(stops.size()):
					var st: Dictionary = stops[i] as Dictionary
					var wp_st: Vector3 = st.get("pos", st.get("world_pos", Vector3.ZERO)) as Vector3
					var sp: Vector2 = _world_to_screen(wp_st.x, wp_st.z)
					if i > 0:
						_canvas.draw_line(prev_st, sp, lcol, 2.0)
					_canvas.draw_circle(sp, 3.0, lcol)
					prev_st = sp

	# 4b. Berliner Stadtgrenze & OePNV-Netz (Bus / Tram / S-Bahn / RE1 nach Brandenburg)
	var border_pts := PackedVector2Array()
	for bp: Vector2 in BerlinGeo.BORDER:
		border_pts.append(_world_to_screen(bp.x, bp.y))
	if border_pts.size() >= 3:
		border_pts.append(border_pts[0])
		_canvas.draw_polyline(border_pts, Color(0.95, 0.72, 0.24, 0.55), 2.0)

	if public_transit != null and is_instance_valid(public_transit):
		for ld: Dictionary in public_transit.get_map_lines():
			var col: Color = ld.get("color", Color.WHITE) as Color
			var stops: Array = ld.get("stops", []) as Array
			var prev_s: Vector2 = Vector2.ZERO
			for si: int in stops.size():
				var sd: Dictionary = stops[si] as Dictionary
				var sp_w: Vector3 = sd.get("pos", Vector3.ZERO) as Vector3
				var sp2: Vector2 = _world_to_screen(sp_w.x, sp_w.z)
				if si > 0:
					_canvas.draw_line(prev_s, sp2, col, 2.2)
				_canvas.draw_circle(sp2, 3.8 if bool(sd.get("outside_berlin", false)) else 2.8, col)
				prev_s = sp2
		for tv: TransitVehicle in public_transit.vehicles:
			if tv != null and is_instance_valid(tv):
				var vp2: Vector2 = _world_to_screen(tv.global_position.x, tv.global_position.z)
				_canvas.draw_rect(Rect2(vp2 - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), tv.line_color)
				_canvas.draw_rect(Rect2(vp2 - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color.WHITE, false, 1.2)

	# 5. GTA-5 Bezirksnamen
	var font: Font = ThemeDB.fallback_font
	if font != null:
		for d_entry: Array in [
			["MITTE", Vector2(0.0, 0.0)],
			["KREUZBERG", Vector2(-200.0, 1450.0)],
			["FRIEDRICHSHAIN", Vector2(2150.0, 350.0)],
			["NEUKÖLLN", Vector2(1150.0, 3100.0)],
			["TIERGARTEN", Vector2(-2400.0, 350.0)],
			["PRENZLAUER BERG", Vector2(450.0, -2100.0)],
		]:
			var dp: Vector2 = _world_to_screen((d_entry[1] as Vector2).x, (d_entry[1] as Vector2).y)
			if Rect2(Vector2(-80, -30), sz + Vector2(160, 60)).has_point(dp):
				_canvas.draw_string(font, dp, String(d_entry[0]),
					HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(0.80, 0.84, 0.90, 0.52))

	# 6. Clubs, Innenraeume, Hehler, Safehouses, Polizei
	_draw_world_pois(font, step)


func _draw_world_pois(font: Font, step: float) -> void:
	if nightlife != null and is_instance_valid(nightlife):
		var placed: Variant = nightlife.get("placed")
		if placed is Array:
			for v: Variant in placed as Array:
				if v is Dictionary:
					var vp: Vector3 = (v as Dictionary).get("pos", Vector3.ZERO) as Vector3
					_draw_diamond(_world_to_screen(vp.x, vp.z), 5.0, Color(0.95, 0.42, 0.85))

	if interior_builder != null and is_instance_valid(interior_builder):
		var ipos: Variant = interior_builder.get("resolved_positions")
		var ient: Variant = interior_builder.get("entries")
		if ipos is Dictionary and ient is Array:
			for e: Variant in ient as Array:
				if not (e is Dictionary):
					continue
				var ed := e as Dictionary
				var iid: String = String(ed.get("id", ""))
				if not (ipos as Dictionary).has(iid):
					continue
				var wp: Vector3 = (ipos as Dictionary)[iid] as Vector3
				var ikind: String = String(ed.get("kind", "apartment"))
				var icol := Color(0.55, 0.78, 0.92)
				if ikind == "workshop":
					icol = Color(0.95, 0.80, 0.25)
				elif ikind == "medical":
					icol = Color(0.95, 0.40, 0.48)
				elif ikind == "stash":
					icol = Color(0.75, 0.42, 0.95)
				elif ikind == "safehouse":
					icol = Color(0.32, 0.92, 0.56)
				elif ikind == "spaeti" or ikind == "market":
					icol = Color(0.96, 0.74, 0.22)
				elif ikind == "armory":
					icol = Color(0.95, 0.25, 0.22)
				var sp: Vector2 = _world_to_screen(wp.x, wp.z)
				_canvas.draw_rect(Rect2(sp - Vector2(3.5, 3.5), Vector2(7, 7)), icol)

	if GameState.fence_sys != null:
		for f: Dictionary in GameState.fence_sys.all_fences():
			var a: Array = f.get("world_pos", [])
			if a.size() >= 3:
				_canvas.draw_circle(_world_to_screen(float(a[0]), float(a[2])), 4.8, Color(0.96, 0.52, 0.16))
	if GameState.safehouses != null:
		for s: Dictionary in GameState.safehouses.all_safehouses():
			var sid: String = String(s.get("id", ""))
			var a: Array = s.get("world_pos", s.get("door_pos", []))
			if a.size() >= 3:
				var scol := Color(0.25, 0.95, 0.48) if GameState.safehouses.is_owned(sid) else Color(0.68, 0.70, 0.74)
				var sp: Vector2 = _world_to_screen(float(a[0]), float(a[2]))
				_canvas.draw_rect(Rect2(sp - Vector2(4.5, 4.5), Vector2(9, 9)), scol)

	if police != null:
		for c: Variant in police.police_cars:
			if c is Node3D and is_instance_valid(c):
				var cp: Vector3 = (c as Node3D).global_position
				_canvas.draw_circle(_world_to_screen(cp.x, cp.z), 4.0, Color(0.28, 0.58, 1.0))

	# GTA-5 GPS-Linie zum aktiven Ziel / Wegpunkt
	var mpos: Vector3 = _active_mission_pos()
	var nav_target: Vector3 = custom_waypoint if custom_waypoint != Vector3.INF else mpos
	if player != null and is_instance_valid(player) and nav_target != Vector3.INF:
		var nav_col: Color = Color(0.28, 0.90, 1.0, 0.85) if custom_waypoint != Vector3.INF else Color(1.0, 0.84, 0.16, 0.85)
		var pp0: Vector2 = _world_to_screen(player.global_position.x, player.global_position.z)
		var corner_x: float = roundf(nav_target.x / step) * step
		var pp1: Vector2 = _world_to_screen(corner_x, player.global_position.z)
		var pp2: Vector2 = _world_to_screen(nav_target.x, nav_target.z)
		_canvas.draw_line(pp0, pp1, nav_col, 3.0)
		_canvas.draw_line(pp1, pp2, nav_col, 3.0)

	if mpos != Vector3.INF:
		var mp: Vector2 = _world_to_screen(mpos.x, mpos.z)
		_draw_diamond(mp, 7.5, Color(1.0, 0.86, 0.14))
		if font != null:
			_canvas.draw_string(font, mp + Vector2(9, 4), "ZIEL",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.86, 0.14))

	if custom_waypoint != Vector3.INF:
		var gp: Vector2 = _world_to_screen(custom_waypoint.x, custom_waypoint.z)
		_draw_diamond(gp, 7.0, Color(0.22, 0.92, 1.0))
		_canvas.draw_arc(gp, 11.0, 0.0, TAU, 24, Color(0.22, 0.92, 1.0, 0.85), 1.8)
		if font != null:
			_canvas.draw_string(font, gp + Vector2(12, 4), "GPS",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.22, 0.92, 1.0))

	if player != null and is_instance_valid(player):
		var pp: Vector2 = _world_to_screen(player.global_position.x, player.global_position.z)
		var fwd3: Vector3 = -player.global_transform.basis.z
		var f2 := Vector2(fwd3.x, fwd3.z)
		var fwd2d: Vector2 = f2.normalized() if f2.length() > 0.01 else Vector2(0.0, -1.0)
		var right2d := Vector2(-fwd2d.y, fwd2d.x)
		_canvas.draw_colored_polygon(PackedVector2Array([
			pp + fwd2d * 9.5,
			pp - fwd2d * 6.5 + right2d * 6.5,
			pp - fwd2d * 6.5 - right2d * 6.5,
		]), Color.WHITE)


func _draw_diamond(center: Vector2, r: float, col: Color) -> void:
	_canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -r), center + Vector2(r, 0.0),
		center + Vector2(0.0, r), center + Vector2(-r, 0.0),
	]), col)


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
