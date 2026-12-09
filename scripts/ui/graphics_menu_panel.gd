class_name GraphicsMenuPanel
extends ColorRect
## Detailliertes Grafikmenue im Pausenmenue: 3 Presets (Leistung / Ausgewogen /
## Hoch), Einzelregler fuer Aufloesung, Schatten, AA, Sichtweite, Nebel, Glow,
## SSAO, VSync, Verkehrsdichte, Helligkeit und den einheitlichen Grafikstil-Filter.

signal settings_applied()
signal back_requested()

var _preset_btns: Dictionary = {}
var _controls: Dictionary = {}
var _status_label: Label = null
var _world_ref: Node = null
var _style_layer_ref: CanvasLayer = null


func _ready() -> void:
	name = "GraphicsMenuPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.02, 0.04, 0.90)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func bind_scene(world: Node, style_layer: CanvasLayer) -> void:
	_world_ref = world
	_style_layer_ref = style_layer


func open_panel() -> void:
	_sync_from_settings()
	visible = true
	AudioDirector.play_ui(&"ui_open", 0.35)


func close_panel() -> void:
	visible = false
	AudioDirector.play_ui(&"ui_close", 0.30)
	back_requested.emit()


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(620, 560)
	center.add_child(frame)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	frame.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Grafik-Einstellungen & Stil-Filter"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	vbox.add_child(preset_row)
	for pk: String in ["low", "medium", "high"]:
		var pb := Button.new()
		pb.text = String(GraphicsSettings.PRESET_NAMES[pk])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 34)
		pb.pressed.connect(_on_preset_pressed.bind(pk))
		_preset_btns[pk] = pb
		preset_row.add_child(pb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(580, 380)
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)

	_add_slider(list, "render_scale", "Render-Aufloesung (Scale)", 0.65, 1.25, 0.05)
	_add_options(list, "shadow_quality", "Schatten-Qualitaet", ["Aus", "Niedrig (90m)", "Mittel (145m)", "Hoch (220m)"])
	_add_options(list, "anti_aliasing", "Kantenglaettung (AA)", ["Aus", "FXAA", "MSAA 2x", "MSAA 4x"])
	_add_options(list, "view_distance", "Sichtweite / LOD", ["Nah (300m)", "Mittel (480m)", "Weit (720m)"])
	_add_options(list, "fog_quality", "Nebel & Atmosphaere", ["Aus", "Leicht", "Voll (Berlin)"])
	_add_options(list, "glow_mode", "Glow / Neon-Bloom", ["Aus", "Auto (Nacht)", "Immer an"])
	_add_options(list, "ssao_quality", "Umgebungsverdeckung (SSAO)", ["Aus", "Niedrig", "Hoch"])
	_add_toggle(list, "vsync", "VSync (Bildsynchronisation)")
	_add_slider(list, "traffic_density", "Verkehrsdichte", 0.5, 1.5, 0.1)
	_add_slider(list, "brightness", "Helligkeit", 0.75, 1.35, 0.05)
	_add_slider(list, "contrast", "Kontrast", 0.80, 1.30, 0.02)

	var style_hdr := Label.new()
	style_hdr.text = "— Einheitlicher Grafikstil (Asset-Harmonisierung) —"
	style_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	style_hdr.add_theme_font_size_override("font_size", 14)
	list.add_child(style_hdr)

	_add_options(list, "style_preset", "Stil-Filter",
		["Berlin Film (Kalt/Warm)", "Roh / Beton-Grau", "Kiez Neon", "Original (Aus)"])
	_add_slider(list, "style_strength", "Filter-Staerke", 0.0, 1.0, 0.05)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.modulate = Color(0.75, 0.88, 0.82)
	vbox.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	vbox.add_child(footer)
	var back_btn := Button.new()
	back_btn.text = "Zurueck zum Pausenmenue"
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.custom_minimum_size = Vector2(0, 36)
	back_btn.pressed.connect(close_panel)
	footer.add_child(back_btn)

	_sync_from_settings()


func _add_slider(parent: VBoxContainer, key: String, title: String,
		min_v: float, max_v: float, step_v: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = title
	lbl.custom_minimum_size = Vector2(240, 0)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(56, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		GraphicsSettings.set_option(key, v)
		_apply_live())
	row.add_child(slider)
	row.add_child(val_lbl)
	parent.add_child(row)
	_controls[key] = {"type": "slider", "node": slider, "val_lbl": val_lbl}


func _add_options(parent: VBoxContainer, key: String, title: String, items: Array[String]) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = title
	lbl.custom_minimum_size = Vector2(240, 0)
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it: String in items:
		opt.add_item(it)
	opt.item_selected.connect(func(idx: int) -> void:
		if key == "style_preset":
			var keys: Array[String] = ["berlin_film", "brutalism", "night_neon", "original"]
			GraphicsSettings.set_option(key, keys[clampi(idx, 0, keys.size() - 1)])
		else:
			GraphicsSettings.set_option(key, idx)
		_apply_live())
	row.add_child(opt)
	parent.add_child(row)
	_controls[key] = {"type": "option", "node": opt}


func _add_toggle(parent: VBoxContainer, key: String, title: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = title
	lbl.custom_minimum_size = Vector2(240, 0)
	row.add_child(lbl)
	var chk := CheckButton.new()
	chk.text = "Aktiv"
	chk.toggled.connect(func(on: bool) -> void:
		GraphicsSettings.set_option(key, on)
		_apply_live())
	row.add_child(chk)
	parent.add_child(row)
	_controls[key] = {"type": "toggle", "node": chk}


func _on_preset_pressed(preset_key: String) -> void:
	GraphicsSettings.reset_to_preset(preset_key)
	_sync_from_settings()
	_apply_live()
	AudioDirector.play_ui(&"ui_confirm", 0.42)


func _sync_from_settings() -> void:
	var cfg: Dictionary = GraphicsSettings.current()
	var active_preset: String = String(cfg.get("preset", "medium"))
	for pk: String in _preset_btns:
		var b: Button = _preset_btns[pk] as Button
		if b != null:
			b.modulate = Color(0.70, 1.0, 0.78) if pk == active_preset else Color.WHITE
	for key: String in _controls:
		var entry: Dictionary = _controls[key]
		var ctype: String = String(entry["type"])
		if ctype == "slider":
			var sl: HSlider = entry["node"] as HSlider
			var v: float = float(cfg.get(key, sl.value))
			sl.set_value_no_signal(v)
			(entry["val_lbl"] as Label).text = "%.2f" % v
		elif ctype == "toggle":
			(entry["node"] as CheckButton).set_pressed_no_signal(bool(cfg.get(key, true)))
		elif ctype == "option":
			var opt: OptionButton = entry["node"] as OptionButton
			if key == "style_preset":
				var keys: Array[String] = ["berlin_film", "brutalism", "night_neon", "original"]
				var idx: int = keys.find(String(cfg.get(key, "berlin_film")))
				opt.select(maxi(idx, 0))
			else:
				opt.select(clampi(int(cfg.get(key, 0)), 0, opt.item_count - 1))
	if _status_label != null:
		var method: String = RenderingServer.get_current_rendering_method()
		_status_label.text = "Preset: %s  ·  Renderer: %s" % [
			String(GraphicsSettings.PRESET_NAMES.get(active_preset, "Benutzerdefiniert")),
			method]


func _apply_live() -> void:
	var host: Node = _world_ref if _world_ref != null else get_tree().current_scene
	GraphicsSettings.apply_to_scene(host, _style_layer_ref)
	_sync_from_settings()
	settings_applied.emit()
