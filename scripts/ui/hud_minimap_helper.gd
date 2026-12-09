class_name HudMinimapHelper
extends RefCounted
## GTA-5-inspirierter rechteckiger Radar-Helper fuer `GameHUD`:
## Strassenraster, Spree, GPS-Route (cyan/gelb), Polizeifahrzeuge, Hehler,
## Safehouses, Innenraeume, Koop-Avatare und rot-blau blinkender Fahndungsrand.


static func draw_minimap(canvas: Control, player: Node3D, police: PoliceDirector,
		interior_builder: Node, mission_pos: Vector3, custom_waypoint: Vector3,
		minimap_size: Vector2, world_radius: float, public_transit: Node = null) -> void:
	var w: float = minimap_size.x
	var h: float = minimap_size.y
	var center: Vector2 = Vector2(w, h) * 0.5
	var scale: float = (minf(w, h) * 0.56) / maxf(world_radius, 1.0)
	var rect := Rect2(Vector2.ZERO, minimap_size)

	# 1. GTA-5 Dunkelasphalt-Hintergrund
	canvas.draw_rect(rect, Color(0.05, 0.065, 0.085, 0.90))
	var origin: Vector3 = player.global_position if player != null else Vector3.ZERO
	var half_w_m: float = (w * 0.5) / maxf(scale, 0.001)
	var half_h_m: float = (h * 0.5) / maxf(scale, 0.001)
	var step: float = WorldBuilder.get_chunk_size()
	var grid_half: float = step * float(WorldBuilder.get_grid_dim()) * 0.5

	# 2. Parks (gedaempftes Gruen wie im GTA-5-Radar)
	for pd: Dictionary in WorldBuilder.park_rects():
		var cx: float = float(pd.get("cx", 0.0))
		var cz: float = float(pd.get("cz", 0.0))
		var hx: float = float(pd.get("sx", 0.0)) * 0.5
		var hz: float = float(pd.get("sz", 0.0)) * 0.5
		var p_tl: Vector2 = center + Vector2((cx - hx - origin.x) * scale, (cz - hz - origin.z) * scale)
		var p_br: Vector2 = center + Vector2((cx + hx - origin.x) * scale, (cz + hz - origin.z) * scale)
		var pr_s := Rect2(p_tl, p_br - p_tl).intersection(rect)
		if pr_s.size.x >= 2.0 and pr_s.size.y >= 2.0:
			canvas.draw_rect(pr_s, Color(0.13, 0.28, 0.16, 0.72))

	# 3. Strassenraster
	var gx: float = floor((origin.x - half_w_m + grid_half) / step) * step - grid_half
	while gx <= origin.x + half_w_m:
		var px: float = center.x + (gx - origin.x) * scale
		if px >= 1.0 and px <= w - 1.0:
			canvas.draw_line(Vector2(px, 2.0), Vector2(px, h - 2.0), Color(0.32, 0.35, 0.38, 0.65), 2.5)
		gx += step
	var gz: float = floor((origin.z - half_h_m + grid_half) / step) * step - grid_half
	while gz <= origin.z + half_h_m:
		var py: float = center.y + (gz - origin.z) * scale
		if py >= 1.0 and py <= h - 1.0:
			canvas.draw_line(Vector2(2.0, py), Vector2(w - 2.0, py), Color(0.32, 0.35, 0.38, 0.65), 2.5)
		gz += step

	# 4. Spree
	var prev: Vector2 = Vector2.ZERO
	var first: bool = true
	var rx: float = origin.x - half_w_m
	while rx <= origin.x + half_w_m:
		var rz: float = WorldBuilder.river_center_z(rx)
		var p: Vector2 = center + Vector2((rx - origin.x) * scale, (rz - origin.z) * scale)
		p.x = clampf(p.x, 2.0, w - 2.0)
		p.y = clampf(p.y, 2.0, h - 2.0)
		if not first:
			canvas.draw_line(prev, p, Color(0.14, 0.36, 0.58, 0.90), 5.0)
		prev = p
		first = false
		rx += 12.0

	# 5. GPS-Route auf Strassenraster (GTA-5 Navi-Linie!)
	_draw_gps_route(canvas, rect, center, origin, scale, step, mission_pos, custom_waypoint)

	# 6. Polizei, Hehler, Safehouses, Innenraeume
	if police != null:
		for c in police.police_cars:
			if c == null or not is_instance_valid(c):
				continue
			var pv: Vector2 = center + Vector2((c.global_position.x - origin.x) * scale, (c.global_position.z - origin.z) * scale)
			if rect.has_point(pv):
				canvas.draw_circle(pv, 3.2, Color(0.28, 0.58, 1.0))
	if public_transit != null and is_instance_valid(public_transit):
		var t_vehs: Variant = public_transit.get("vehicles")
		if t_vehs is Array:
			for tv: Variant in t_vehs as Array:
				if tv is Node3D and is_instance_valid(tv):
					var tvp: Vector3 = (tv as Node3D).global_position
					var mv: Vector2 = center + Vector2((tvp.x - origin.x) * scale, (tvp.z - origin.z) * scale)
					if rect.has_point(mv):
						var tcol: Color = (tv as TransitVehicle).line_color if tv is TransitVehicle else Color(0.95, 0.72, 0.14)
						canvas.draw_rect(Rect2(mv - Vector2(3.5, 3.5), Vector2(7, 7)), tcol)
	if GameState.fence_sys != null:
		for f: Dictionary in GameState.fence_sys.all_fences():
			var a: Array = f.get("world_pos", [])
			if a.size() >= 3:
				var fv: Vector2 = center + Vector2((float(a[0]) - origin.x) * scale, (float(a[2]) - origin.z) * scale)
				if rect.has_point(fv):
					canvas.draw_circle(fv, 3.2, Color(0.96, 0.52, 0.16))
	if GameState.safehouses != null:
		for s: Dictionary in GameState.safehouses.all_safehouses():
			var sid: String = String(s.get("id", ""))
			var a: Array = s.get("world_pos", s.get("door_pos", []))
			if a.size() >= 3:
				var sv: Vector2 = center + Vector2((float(a[0]) - origin.x) * scale, (float(a[2]) - origin.z) * scale)
				if rect.has_point(sv):
					var scol := Color(0.26, 0.92, 0.48) if GameState.safehouses.is_owned(sid) else Color(0.65, 0.65, 0.70)
					canvas.draw_rect(Rect2(sv - Vector2(3, 3), Vector2(6, 6)), scol)

	_draw_interiors(canvas, interior_builder, rect, center, origin, scale)
	_draw_markers_and_frame(canvas, player, rect, center, origin, scale, mission_pos, custom_waypoint)


static func _draw_gps_route(canvas: Control, rect: Rect2, center: Vector2,
		origin: Vector3, scale: float, step: float,
		mission_pos: Vector3, custom_waypoint: Vector3) -> void:
	var target: Vector3 = custom_waypoint if custom_waypoint != Vector3.INF else mission_pos
	if target == Vector3.INF:
		return
	var route_col: Color = Color(0.32, 0.88, 1.0, 0.85) if custom_waypoint != Vector3.INF else Color(1.0, 0.84, 0.18, 0.85)
	var snap_x: float = roundf(target.x / step) * step
	var corner_w := Vector3(snap_x, 0.0, origin.z)
	var p0: Vector2 = _clamp_to_rect(center, rect)
	var p1: Vector2 = _clamp_to_rect(center + Vector2((corner_w.x - origin.x) * scale, (corner_w.z - origin.z) * scale), rect)
	var p2: Vector2 = _clamp_to_rect(center + Vector2((target.x - origin.x) * scale, (target.z - origin.z) * scale), rect)
	canvas.draw_line(p0, p1, route_col, 2.4)
	canvas.draw_line(p1, p2, route_col, 2.4)


static func _clamp_to_rect(p: Vector2, rect: Rect2) -> Vector2:
	return Vector2(
		clampf(p.x, rect.position.x + 6.0, rect.end.x - 6.0),
		clampf(p.y, rect.position.y + 6.0, rect.end.y - 6.0)
	)


static func _draw_interiors(canvas: Control, interior_builder: Node, rect: Rect2,
		center: Vector2, origin: Vector3, scale: float) -> void:
	if interior_builder == null or not is_instance_valid(interior_builder):
		return
	var ipos_map: Variant = interior_builder.get("resolved_positions")
	var ientries: Variant = interior_builder.get("entries")
	if not (ipos_map is Dictionary and ientries is Array):
		return
	for e: Variant in ientries as Array:
		if not (e is Dictionary):
			continue
		var ed: Dictionary = e as Dictionary
		var iid: String = String(ed.get("id", ""))
		if not (ipos_map as Dictionary).has(iid):
			continue
		var wp: Vector3 = (ipos_map as Dictionary)[iid] as Vector3
		var iv: Vector2 = center + Vector2((wp.x - origin.x) * scale, (wp.z - origin.z) * scale)
		if rect.grow(-4.0).has_point(iv):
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
			elif ikind == "armory":
				icol = Color(0.95, 0.25, 0.22)
			elif ikind == "market" or ikind == "spaeti":
				icol = Color(0.96, 0.74, 0.22)
			canvas.draw_rect(Rect2(iv - Vector2(2.5, 2.5), Vector2(5, 5)), icol)


static func _draw_markers_and_frame(canvas: Control, player: Node3D, rect: Rect2,
		center: Vector2, origin: Vector3, scale: float,
		mission_pos: Vector3, custom_waypoint: Vector3) -> void:
	if mission_pos != Vector3.INF:
		var mp: Vector2 = _clamp_to_rect(center + Vector2((mission_pos.x - origin.x) * scale, (mission_pos.z - origin.z) * scale), rect)
		canvas.draw_colored_polygon(PackedVector2Array([
			mp + Vector2(0.0, -5.5), mp + Vector2(5.5, 0.0),
			mp + Vector2(0.0, 5.5), mp + Vector2(-5.5, 0.0),
		]), Color(1.0, 0.86, 0.14))
	if custom_waypoint != Vector3.INF:
		var gp: Vector2 = _clamp_to_rect(center + Vector2((custom_waypoint.x - origin.x) * scale, (custom_waypoint.z - origin.z) * scale), rect)
		canvas.draw_colored_polygon(PackedVector2Array([
			gp + Vector2(0.0, -5.0), gp + Vector2(5.0, 0.0),
			gp + Vector2(0.0, 5.0), gp + Vector2(-5.0, 0.0),
		]), Color(0.22, 0.92, 1.0))

	var tree: SceneTree = canvas.get_tree()
	var scene_root: Node = tree.current_scene if tree != null else null
	var coop_node: Node = scene_root.get("coop") as Node if scene_root != null else null
	if coop_node != null and coop_node.call("is_coop_active") == true:
		var avs: Variant = coop_node.get("avatars")
		if avs is Dictionary:
			for pid: Variant in (avs as Dictionary).keys():
				var av: Node3D = (avs as Dictionary)[pid] as Node3D
				if av == null or not is_instance_valid(av):
					continue
				var ap: Vector2 = _clamp_to_rect(center + Vector2((av.global_position.x - origin.x) * scale, (av.global_position.z - origin.z) * scale), rect)
				canvas.draw_circle(ap, 4.0, Color(0.32, 0.90, 1.0))

	# Nord-Anker oben auf dem GTA-5-Rahmen
	var n_top := Vector2(center.x, 7.0)
	canvas.draw_rect(Rect2(n_top - Vector2(7.0, 6.0), Vector2(14.0, 12.0)), Color(0.04, 0.05, 0.07, 0.92))
	var f_ui: Font = ThemeDB.fallback_font
	if f_ui != null:
		canvas.draw_string(f_ui, n_top + Vector2(-5.0, 4.0), "N",
			HORIZONTAL_ALIGNMENT_CENTER, 10.0, 10, Color(0.95, 0.36, 0.28))

	# Spieler-Pfeil & Sichtkegel
	var fwd2d := Vector2(0.0, -1.0)
	if player != null and is_instance_valid(player):
		var fwd3: Vector3 = -player.global_transform.basis.z
		var fflat := Vector2(fwd3.x, fwd3.z)
		if fflat.length() > 0.01:
			fwd2d = fflat.normalized()
	var right2d := Vector2(-fwd2d.y, fwd2d.x)
	canvas.draw_colored_polygon(PackedVector2Array([
		center,
		center + (fwd2d * 22.0 + right2d * 14.0),
		center + (fwd2d * 22.0 - right2d * 14.0),
	]), Color(0.88, 0.92, 0.98, 0.14))
	canvas.draw_colored_polygon(PackedVector2Array([
		center + fwd2d * 7.5,
		center - fwd2d * 4.5 + right2d * 5.0,
		center - fwd2d * 4.5 - right2d * 5.0,
	]), Color.WHITE)

	# GTA-5-Fahndungs-Flash am Radarrahmen
	var gs: Node = canvas.get_node_or_null("/root/GameState")
	var wanted: int = int(gs.get("wanted_level")) if gs != null else 0
	var frame_col: Color = Color(0.18, 0.22, 0.28, 0.95)
	if wanted > 0:
		var pulse_blue: bool = (Time.get_ticks_msec() / 260) % 2 == 0
		frame_col = Color(0.22, 0.48, 1.0, 0.96) if pulse_blue else Color(0.96, 0.18, 0.18, 0.96)
	canvas.draw_rect(rect, frame_col, false, 3.0 if wanted > 0 else 2.0)
