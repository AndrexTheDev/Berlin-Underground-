class_name HudBaseWidgetBuilder
extends RefCounted
## Builds the always-visible HUD widgets and returns the controls GameHUD updates.

static func build(parent_node: Node, minimap_size: Vector2,
		intox_shader_path: String, draw_minimap_callback: Callable) -> Dictionary:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent_node.add_child(root)
	var intox_rect: ColorRect = null
	var intox_mat: ShaderMaterial = null
	var stars: Array[Label] = []

	if ResourceLoader.exists(intox_shader_path):
		var sh: Shader = load(intox_shader_path) as Shader
		if sh != null:
			intox_rect = ColorRect.new()
			intox_rect.name = "IntoxOverlay"
			intox_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			intox_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			intox_mat = ShaderMaterial.new()
			intox_mat.shader = sh
			intox_rect.material = intox_mat
			root.add_child(intox_rect)

	var special_rect := ColorRect.new()
	special_rect.name = "SpecialVignette"
	special_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	special_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	special_rect.color = Color(0.18, 0.72, 0.98, 0.0)
	special_rect.visible = false
	root.add_child(special_rect)

	# --- GTA-5 Rechteckiges Radar (unten links) + 3er Statusleiste darunter
	var map_y: float = 720.0 - minimap_size.y - 34.0
	var minimap := Control.new()
	minimap.name = "Minimap"
	minimap.custom_minimum_size = minimap_size
	minimap.position = Vector2(24.0, map_y)
	minimap.size = minimap_size
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.draw.connect(draw_minimap_callback)
	root.add_child(minimap)

	var bar_y: float = 720.0 - 28.0
	var hp_bar := ProgressBar.new()
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.show_percentage = false
	hp_bar.position = Vector2(24.0, bar_y)
	hp_bar.size = Vector2(116.0, 12.0)
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_bar)

	var stamina_bar := ProgressBar.new()
	stamina_bar.max_value = 100.0
	stamina_bar.value = 100.0
	stamina_bar.show_percentage = false
	stamina_bar.position = Vector2(143.0, bar_y)
	stamina_bar.size = Vector2(58.0, 12.0)
	stamina_bar.modulate = Color(0.28, 0.78, 0.96)
	stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stamina_bar)

	var special_bar := ProgressBar.new()
	special_bar.name = "SpecialBar"
	special_bar.max_value = 100.0
	special_bar.value = 100.0
	special_bar.show_percentage = false
	special_bar.position = Vector2(204.0, bar_y)
	special_bar.size = Vector2(56.0, 12.0)
	special_bar.modulate = Color(0.96, 0.80, 0.24)
	special_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(special_bar)

	var special_label := Label.new()
	special_label.name = "SpecialLabel"
	special_label.position = Vector2(24.0, map_y - 38.0)
	special_label.size = Vector2(360, 18)
	special_label.add_theme_font_size_override("font_size", 12)
	special_label.modulate = Color(0.98, 0.85, 0.35)
	root.add_child(special_label)

	var body_badge := Label.new()
	body_badge.position = Vector2(24.0, map_y - 20.0)
	body_badge.size = Vector2(360, 18)
	body_badge.add_theme_font_size_override("font_size", 12)
	body_badge.modulate = Color(0.96, 0.56, 0.34)
	root.add_child(body_badge)

	# --- GTA-5 Ecke oben rechts: Sterne -> Geld -> Waffe & Munition -> Fluch
	for i in 5:
		var star := Label.new()
		KenneyIcons.apply_to_label(star, KenneyIcons.STAR, 22, Color(0.28, 0.28, 0.30), "★")
		star.position = Vector2(1280.0 - 46.0 - float(i) * 28.0, 16.0)
		root.add_child(star)
		stars.append(star)

	var money_label := Label.new()
	money_label.position = Vector2(1280.0 - 344.0, 46.0)
	money_label.size = Vector2(320.0, 32.0)
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	money_label.add_theme_font_size_override("font_size", 26)
	money_label.modulate = Color(0.42, 0.90, 0.50)
	money_label.text = "750 €"
	root.add_child(money_label)

	var weapon_label := Label.new()
	weapon_label.position = Vector2(1280.0 - 384.0, 80.0)
	weapon_label.size = Vector2(360.0, 26.0)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.add_theme_font_size_override("font_size", 18)
	weapon_label.modulate = Color(0.94, 0.96, 0.98)
	root.add_child(weapon_label)

	var ammo_label := Label.new()
	ammo_label.position = Vector2(1280.0 - 344.0, 104.0)
	ammo_label.size = Vector2(320.0, 34.0)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 26)
	ammo_label.modulate = Color(0.84, 0.90, 0.96)
	root.add_child(ammo_label)

	var swear_label := Label.new()
	swear_label.name = "SwearBadge"
	swear_label.position = Vector2(1280.0 - 344.0, 138.0)
	swear_label.size = Vector2(320.0, 22.0)
	swear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	swear_label.add_theme_font_size_override("font_size", 12)
	swear_label.modulate = Color(0.96, 0.62, 0.42)
	swear_label.text = "[P/Z] Mittelfinger · [5/MMB] Waffenrad"
	root.add_child(swear_label)

	var vehicle_label := Label.new()
	vehicle_label.name = "VehicleGauge"
	vehicle_label.position = Vector2(1280.0 - 544.0, 720.0 - 44.0)
	vehicle_label.size = Vector2(520.0, 26.0)
	vehicle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vehicle_label.add_theme_font_size_override("font_size", 14)
	vehicle_label.modulate = Color(0.75, 0.92, 0.98)
	root.add_child(vehicle_label)

	# --- Kompass & Missionszeile (oben Mitte)
	var compass_label := Label.new()
	compass_label.name = "Compass"
	compass_label.position = Vector2(360, 18)
	compass_label.size = Vector2(560, 26)
	compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	compass_label.add_theme_font_size_override("font_size", 15)
	compass_label.modulate = Color(0.90, 0.88, 0.72)
	root.add_child(compass_label)

	var mission_label := Label.new()
	mission_label.position = Vector2(320, 62)
	mission_label.size = Vector2(640, 32)
	mission_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mission_label.add_theme_font_size_override("font_size", 20)
	root.add_child(mission_label)

	var hint_label := Label.new()
	hint_label.position = Vector2(320, 94)
	hint_label.size = Vector2(640, 28)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 15)
	hint_label.modulate = Color(0.85, 0.84, 0.72)
	root.add_child(hint_label)

	var clock_label := Label.new()
	clock_label.name = "Clock"
	clock_label.position = Vector2(24, 38)
	clock_label.add_theme_font_size_override("font_size", 16)
	clock_label.modulate = Color(0.92, 0.90, 0.78)
	root.add_child(clock_label)

	var district_label := Label.new()
	district_label.name = "District"
	district_label.position = Vector2(24, 58)
	district_label.add_theme_font_size_override("font_size", 13)
	district_label.modulate = Color(0.76, 0.84, 0.78)
	root.add_child(district_label)
	return {
		"root": root,
		"intox_rect": intox_rect,
		"intox_mat": intox_mat,
		"special_rect": special_rect,
		"minimap": minimap,
		"hp_bar": hp_bar,
		"stamina_bar": stamina_bar,
		"special_bar": special_bar,
		"special_label": special_label,
		"body_badge": body_badge,
		"stars": stars,
		"money_label": money_label,
		"weapon_label": weapon_label,
		"ammo_label": ammo_label,
		"swear_label": swear_label,
		"vehicle_label": vehicle_label,
		"compass_label": compass_label,
		"mission_label": mission_label,
		"hint_label": hint_label,
		"clock_label": clock_label,
		"district_label": district_label,
		"map_y": map_y,
	}
