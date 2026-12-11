class_name CityMapDrawHelper
extends RefCounted
## Reine Zeichenlogik fuer den interaktiven Stadtplan. Die Eingaben kommen
## explizit aus CityMapPanel; Interaktion und UI bleiben in der Panel-Fassade.


static func draw_map(canvas: Control, view_center: Vector2, pixels_per_meter: float,
		player: Node3D, police: PoliceDirector, transit_ride: Node3D,
		public_transit: PublicTransitSystem, nightlife: Node, interior_builder: Node,
		custom_waypoint: Vector3, mission_pos: Vector3) -> void:
	if canvas == null:
		return
	var sz: Vector2 = canvas.size
	canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.065, 0.085))
	var top_left_w: Vector2 = _screen_to_world(canvas, view_center, pixels_per_meter, Vector2.ZERO)
	var bot_right_w: Vector2 = _screen_to_world(canvas, view_center, pixels_per_meter, sz)
	var step: float = WorldBuilder.get_chunk_size()

	# 1. Strassenraster
	var gx: float = floor(top_left_w.x / step) * step
	while gx <= bot_right_w.x:
		var sx: float = _world_to_screen(canvas, view_center, pixels_per_meter, gx, view_center.y).x
		canvas.draw_line(Vector2(sx, 0.0), Vector2(sx, sz.y), Color(0.24, 0.27, 0.30, 0.60), 1.6)
		gx += step
	var gz: float = floor(top_left_w.y / step) * step
	while gz <= bot_right_w.y:
		var sy: float = _world_to_screen(canvas, view_center, pixels_per_meter, view_center.x, gz).y
		canvas.draw_line(Vector2(0.0, sy), Vector2(sz.x, sy), Color(0.24, 0.27, 0.30, 0.60), 1.6)
		gz += step

	# 2. Parks
	for pd: Dictionary in WorldBuilder.park_rects():
		var cx: float = float(pd.get("cx", 0.0))
		var cz: float = float(pd.get("cz", 0.0))
		var hx: float = float(pd.get("sx", 0.0)) * 0.5
		var hz: float = float(pd.get("sz", 0.0)) * 0.5
		var p_tl: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, cx - hx, cz - hz)
		var p_br: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, cx + hx, cz + hz)
		var r := Rect2(p_tl, p_br - p_tl)
		if r.size.x >= 2.0 and r.size.y >= 2.0:
			canvas.draw_rect(r, Color(0.14, 0.34, 0.18, 0.65))
			canvas.draw_rect(r, Color(0.28, 0.62, 0.34, 0.8), false, 1.5)

	# 3. Spree
	var prev_r: Vector2 = Vector2.ZERO
	var first_r: bool = true
	var rx: float = top_left_w.x
	var rstep: float = maxf(40.0, (bot_right_w.x - top_left_w.x) / 90.0)
	while rx <= bot_right_w.x + rstep:
		var rz: float = WorldBuilder.river_center_z(rx)
		var rp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, rx, rz)
		if not first_r:
			canvas.draw_line(prev_r, rp, Color(0.16, 0.40, 0.66, 0.90), maxf(3.0, 55.0 * pixels_per_meter))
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
					var sp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, wp_st.x, wp_st.z)
					if i > 0:
						canvas.draw_line(prev_st, sp, lcol, 2.0)
					canvas.draw_circle(sp, 3.0, lcol)
					prev_st = sp

	# 4b. Berliner Stadtgrenze & OePNV-Netz (Bus / Tram / S-Bahn / RE1 nach Brandenburg)
	var border_pts := PackedVector2Array()
	for bp: Vector2 in BerlinGeo.BORDER:
		border_pts.append(_world_to_screen(canvas, view_center, pixels_per_meter, bp.x, bp.y))
	if border_pts.size() >= 3:
		border_pts.append(border_pts[0])
		canvas.draw_polyline(border_pts, Color(0.95, 0.72, 0.24, 0.55), 2.0)

	if public_transit != null and is_instance_valid(public_transit):
		for ld: Dictionary in public_transit.get_map_lines():
			var col: Color = ld.get("color", Color.WHITE) as Color
			var stops: Array = ld.get("stops", []) as Array
			var prev_s: Vector2 = Vector2.ZERO
			for si: int in stops.size():
				var sd: Dictionary = stops[si] as Dictionary
				var sp_w: Vector3 = sd.get("pos", Vector3.ZERO) as Vector3
				var sp2: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, sp_w.x, sp_w.z)
				if si > 0:
					canvas.draw_line(prev_s, sp2, col, 2.2)
				canvas.draw_circle(sp2, 3.8 if bool(sd.get("outside_berlin", false)) else 2.8, col)
				prev_s = sp2
		for tv: TransitVehicle in public_transit.vehicles:
			if tv != null and is_instance_valid(tv):
				var vp2: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, tv.global_position.x, tv.global_position.z)
				canvas.draw_rect(Rect2(vp2 - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), tv.line_color)
				canvas.draw_rect(Rect2(vp2 - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color.WHITE, false, 1.2)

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
			var dp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, (d_entry[1] as Vector2).x, (d_entry[1] as Vector2).y)
			if Rect2(Vector2(-80, -30), sz + Vector2(160, 60)).has_point(dp):
				canvas.draw_string(font, dp, String(d_entry[0]),
					HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(0.80, 0.84, 0.90, 0.52))

	# 6. Clubs, Innenraeume, Hehler, Safehouses, Polizei
	_draw_world_pois(canvas, view_center, pixels_per_meter, player, police,
		nightlife, interior_builder, custom_waypoint, mission_pos, font, step)


static func _draw_world_pois(canvas: Control, view_center: Vector2,
		pixels_per_meter: float, player: Node3D, police: PoliceDirector,
		nightlife: Node, interior_builder: Node, custom_waypoint: Vector3,
		mission_pos: Vector3, font: Font, step: float) -> void:
	if nightlife != null and is_instance_valid(nightlife):
		var placed: Variant = nightlife.get("placed")
		if placed is Array:
			for v: Variant in placed as Array:
				if v is Dictionary:
					var vp: Vector3 = (v as Dictionary).get("pos", Vector3.ZERO) as Vector3
					_draw_diamond(canvas, _world_to_screen(canvas, view_center, pixels_per_meter, vp.x, vp.z), 5.0, Color(0.95, 0.42, 0.85))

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
				var sp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, wp.x, wp.z)
				canvas.draw_rect(Rect2(sp - Vector2(3.5, 3.5), Vector2(7, 7)), icol)

	if GameState.fence_sys != null:
		for f: Dictionary in GameState.fence_sys.all_fences():
			var a: Array = f.get("world_pos", [])
			if a.size() >= 3:
				canvas.draw_circle(_world_to_screen(canvas, view_center, pixels_per_meter, float(a[0]), float(a[2])), 4.8, Color(0.96, 0.52, 0.16))
	if GameState.safehouses != null:
		for s: Dictionary in GameState.safehouses.all_safehouses():
			var sid: String = String(s.get("id", ""))
			var a: Array = s.get("world_pos", s.get("door_pos", []))
			if a.size() >= 3:
				var scol := Color(0.25, 0.95, 0.48) if GameState.safehouses.is_owned(sid) else Color(0.68, 0.70, 0.74)
				var sp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, float(a[0]), float(a[2]))
				canvas.draw_rect(Rect2(sp - Vector2(4.5, 4.5), Vector2(9, 9)), scol)

	if police != null:
		for c: Variant in police.police_cars:
			if c is Node3D and is_instance_valid(c):
				var cp: Vector3 = (c as Node3D).global_position
				canvas.draw_circle(_world_to_screen(canvas, view_center, pixels_per_meter, cp.x, cp.z), 4.0, Color(0.28, 0.58, 1.0))

	# GTA-5 GPS-Linie zum aktiven Ziel / Wegpunkt
	var mpos: Vector3 = mission_pos
	var nav_target: Vector3 = custom_waypoint if custom_waypoint != Vector3.INF else mpos
	if player != null and is_instance_valid(player) and nav_target != Vector3.INF:
		var nav_col: Color = Color(0.28, 0.90, 1.0, 0.85) if custom_waypoint != Vector3.INF else Color(1.0, 0.84, 0.16, 0.85)
		var pp0: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, player.global_position.x, player.global_position.z)
		var corner_x: float = roundf(nav_target.x / step) * step
		var pp1: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, corner_x, player.global_position.z)
		var pp2: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, nav_target.x, nav_target.z)
		canvas.draw_line(pp0, pp1, nav_col, 3.0)
		canvas.draw_line(pp1, pp2, nav_col, 3.0)

	if mpos != Vector3.INF:
		var mp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, mpos.x, mpos.z)
		_draw_diamond(canvas, mp, 7.5, Color(1.0, 0.86, 0.14))
		if font != null:
			canvas.draw_string(font, mp + Vector2(9, 4), "ZIEL",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.86, 0.14))

	if custom_waypoint != Vector3.INF:
		var gp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, custom_waypoint.x, custom_waypoint.z)
		_draw_diamond(canvas, gp, 7.0, Color(0.22, 0.92, 1.0))
		canvas.draw_arc(gp, 11.0, 0.0, TAU, 24, Color(0.22, 0.92, 1.0, 0.85), 1.8)
		if font != null:
			canvas.draw_string(font, gp + Vector2(12, 4), "GPS",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.22, 0.92, 1.0))

	if player != null and is_instance_valid(player):
		var pp: Vector2 = _world_to_screen(canvas, view_center, pixels_per_meter, player.global_position.x, player.global_position.z)
		var fwd3: Vector3 = -player.global_transform.basis.z
		var f2 := Vector2(fwd3.x, fwd3.z)
		var fwd2d: Vector2 = f2.normalized() if f2.length() > 0.01 else Vector2(0.0, -1.0)
		var right2d := Vector2(-fwd2d.y, fwd2d.x)
		canvas.draw_colored_polygon(PackedVector2Array([
			pp + fwd2d * 9.5,
			pp - fwd2d * 6.5 + right2d * 6.5,
			pp - fwd2d * 6.5 - right2d * 6.5,
		]), Color.WHITE)


static func _draw_diamond(canvas: Control, center: Vector2, r: float, col: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -r), center + Vector2(r, 0.0),
		center + Vector2(0.0, r), center + Vector2(-r, 0.0),
	]), col)


static func _world_to_screen(canvas: Control, view_center: Vector2,
		pixels_per_meter: float, wx: float, wz: float) -> Vector2:
	var half: Vector2 = canvas.size * 0.5
	return half + (Vector2(wx, wz) - view_center) * pixels_per_meter


static func _screen_to_world(canvas: Control, view_center: Vector2,
		pixels_per_meter: float, sp: Vector2) -> Vector2:
	var half: Vector2 = canvas.size * 0.5
	return view_center + (sp - half) / maxf(pixels_per_meter, 0.001)
