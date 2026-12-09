class_name PauseMenuPanel
extends ColorRect
## GTA-5-Style Pausenmenue mit horizontaler Kategorien-Leiste:
## KARTE | SPIELSTAND | BRIEFING | AUDIO & RADIO | EINSTELLUNGEN | STEUERUNG.
## Haelt alle oeffentlichen Signale & Felder fuer Tests voll abwaertskompatibel.

signal resume_requested()
signal save_requested()
signal save_slot_requested(slot: String)
signal load_slot_requested(slot: String)
signal open_map_requested()
signal open_graphics_requested()
signal open_coop_requested()
signal play_cutscene_requested()
signal toast_requested(msg: String, duration: float)
signal quit_requested()

var load_buttons: Dictionary = {}
var help_box: Label = null
var stats_label: Label = null
var tabs_bar: HBoxContainer = null
var _player_ref: Node3D = null
var _save_slots_known: Dictionary = {"slot1": false, "slot2": false, "slot3": false}
var _tab_buttons: Dictionary = {}
var _tab_bodies: Dictionary = {}
var _active_tab: String = "save"
var _brief_label: Label = null


func _init() -> void:
	name = "PausePanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.025, 0.035, 0.84)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_contents()


func setup(p_player: Node3D, slots_known: Dictionary = {}) -> void:
	_player_ref = p_player
	if not slots_known.is_empty():
		set_save_slots_status(slots_known)


func refresh_header() -> void:
	if stats_label != null:
		var dirty: int = GameState.inventory.dirty_cash if GameState.inventory != null else 0
		var stars: int = GameState.wanted_level
		stats_label.text = "%d €  |  %d € Schwarz  |  Fahndung: %d★  |  %s" % [
			GameState.money, dirty, stars, Time.get_time_string_from_system()]
	if _brief_label != null:
		var lines: Array[String] = [
			"BERLIN-KARRIERE & BRIEFING",
			"Kontostand: %d € (Schwarzgeld: %d €)" % [
				GameState.money, GameState.inventory.dirty_cash if GameState.inventory != null else 0],
			"Abgeschlossene Aufträge: %d  |  Fahndungsstufe: %d / 5" % [
				int(GameState.stats.get("missions_completed", 0)), GameState.wanted_level],
			"",
			"Neues Kiez-Fluchsystem (GTA-5+):",
			"  · Kurz [P] / [Z]: Mittelfinger zeigen & Passanten/Polizei provozieren",
			"  · Gedrückt halten [P] / [Z]: 6-Gesten-Radialrad öffnen",
			"  · Gedrückt halten [5] / [Mausrad-Klick]: GTA-5-Waffenrad (Zeitlupe)",
		]
		_brief_label.text = "\n".join(lines)


func set_save_slots_status(slots: Dictionary) -> void:
	for k: Variant in slots.keys():
		_save_slots_known[String(k)] = bool(slots[k])
	for slot_id: Variant in load_buttons.keys():
		var btn: Button = load_buttons[slot_id] as Button
		if btn != null and is_instance_valid(btn):
			var exists: bool = bool(_save_slots_known.get(String(slot_id), false))
			btn.disabled = not exists
			btn.text = "Laden" if exists else "Leer"


func _build_contents() -> void:
	var frame := PanelContainer.new()
	frame.position = Vector2(140, 76)
	frame.custom_minimum_size = Vector2(1000, 568)
	frame.size = Vector2(1000, 568)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.065, 0.09, 0.96)
	sb.border_color = Color(0.24, 0.62, 0.96, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	frame.add_child(vbox)

	# --- GTA-5 Top-Header ---
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	vbox.add_child(top_bar)

	var title := Label.new()
	title.text = "BERLIN UNDERGROUND"
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = Color(0.96, 0.98, 1.0)
	top_bar.add_child(title)

	stats_label = Label.new()
	stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats_label.add_theme_font_size_override("font_size", 14)
	stats_label.modulate = Color(0.42, 0.88, 0.56)
	top_bar.add_child(stats_label)

	# --- Horizontale GTA-5 Tab-Leiste ---
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	vbox.add_child(tabs)
	tabs_bar = tabs

	for spec: Array in [
		["map", "KARTE", KenneyIcons.FLAG],
		["save", "SPIELSTAND", KenneyIcons.SAVE],
		["brief", "BRIEFING", KenneyIcons.INFO],
		["audio", "AUDIO & RADIO", KenneyIcons.MUSIC],
		["settings", "GRAFIK & KOOP", KenneyIcons.COG],
		["controls", "STEUERUNG", KenneyIcons.GAMEPAD],
	]:
		var tid: String = String(spec[0])
		var tb := Button.new()
		tb.text = String(spec[1])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(140, 36)
		tb.add_theme_font_size_override("font_size", 14)
		tb.pressed.connect(_on_tab_pressed.bind(tid))
		tabs.add_child(tb)
		_tab_buttons[tid] = tb

	# --- Inhaltscontainer ---
	var content_holder := PanelContainer.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.035, 0.045, 0.065, 0.90)
	csb.border_color = Color(0.18, 0.24, 0.34, 0.8)
	csb.set_border_width_all(1)
	csb.content_margin_left = 18
	csb.content_margin_right = 18
	csb.content_margin_top = 16
	csb.content_margin_bottom = 16
	content_holder.add_theme_stylebox_override("panel", csb)
	vbox.add_child(content_holder)

	_build_tab_save(content_holder)
	_build_tab_brief(content_holder)
	_build_tab_audio(content_holder)
	_build_tab_settings(content_holder)
	_build_tab_controls(content_holder)

	# --- GTA-5 Fusszeile ---
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	vbox.add_child(bottom)

	var resume_btn := Button.new()
	resume_btn.text = "Weiterspielen [ESC]"
	resume_btn.custom_minimum_size = Vector2(220, 40)
	resume_btn.modulate = Color(0.55, 0.95, 0.65)
	resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	bottom.add_child(resume_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(spacer)

	var quit_btn := Button.new()
	quit_btn.text = "Spiel beenden"
	quit_btn.custom_minimum_size = Vector2(180, 40)
	quit_btn.modulate = Color(0.98, 0.56, 0.56)
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	bottom.add_child(quit_btn)

	_select_tab("save")
	refresh_header()


func _on_tab_pressed(tab_id: String) -> void:
	if tab_id == "map":
		AudioDirector.play_ui(&"ui_confirm", 0.40)
		open_map_requested.emit()
		return
	AudioDirector.play_ui(&"ui_click", 0.32)
	_select_tab(tab_id)


func _select_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for k: Variant in _tab_bodies.keys():
		var node: Control = _tab_bodies[k] as Control
		if node != null:
			node.visible = (String(k) == tab_id)
	for k: Variant in _tab_buttons.keys():
		var b: Button = _tab_buttons[k] as Button
		if b != null:
			b.modulate = Color(0.45, 0.82, 1.0) if String(k) == tab_id else Color(0.84, 0.88, 0.92)
	if tab_id == "controls" and help_box != null:
		help_box.visible = true
	if tab_id == "brief":
		refresh_header()


func _build_tab_save(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	_tab_bodies["save"] = box

	var qsave_btn := Button.new()
	qsave_btn.text = "Schnellspeichern (Slot 1) [F5]"
	qsave_btn.custom_minimum_size = Vector2(460, 40)
	qsave_btn.pressed.connect(func() -> void: save_requested.emit())
	box.add_child(qsave_btn)

	var slots_hdr := Label.new()
	slots_hdr.text = "SPIELSTÄNDE VERWALTEN"
	slots_hdr.add_theme_font_size_override("font_size", 14)
	slots_hdr.modulate = Color(0.40, 0.80, 1.0)
	box.add_child(slots_hdr)
	_build_slot_rows(box)


func _build_slot_rows(box: VBoxContainer) -> void:
	for slot_id: String in ["slot1", "slot2", "slot3"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var lbl := Label.new()
		lbl.text = slot_id.to_upper()
		lbl.custom_minimum_size = Vector2(96, 0)
		row.add_child(lbl)
		var b_save := Button.new()
		b_save.text = "Speichern"
		b_save.custom_minimum_size = Vector2(180, 36)
		b_save.pressed.connect(func() -> void:
			AudioDirector.play_ui(&"ui_confirm", 0.45)
			save_slot_requested.emit(slot_id))
		row.add_child(b_save)
		var b_load := Button.new()
		b_load.custom_minimum_size = Vector2(180, 36)
		var exists: bool = bool(_save_slots_known.get(slot_id, false))
		b_load.text = "Laden" if exists else "Leer"
		b_load.disabled = not exists
		b_load.pressed.connect(func() -> void:
			AudioDirector.play_ui(&"ui_confirm", 0.45)
			load_slot_requested.emit(slot_id))
		load_buttons[slot_id] = b_load
		row.add_child(b_load)
		box.add_child(row)


func _build_tab_brief(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	_tab_bodies["brief"] = box
	_brief_label = Label.new()
	_brief_label.add_theme_font_size_override("font_size", 15)
	_brief_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_brief_label)


func _build_tab_audio(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	_tab_bodies["audio"] = box
	_build_audio_controls(box)


func _build_audio_controls(box: VBoxContainer) -> void:
	var audio_hdr := Label.new()
	audio_hdr.text = "AUDIO-MIXER & KIEZ-RADIO"
	audio_hdr.add_theme_font_size_override("font_size", 14)
	audio_hdr.modulate = Color(0.40, 0.80, 1.0)
	box.add_child(audio_hdr)
	for bus_entry: Array in [["Master", &"Master"], ["Effekte (SFX)", &"SFX"], ["Radio", &"Radio"]]:
		var arow := HBoxContainer.new()
		arow.add_theme_constant_override("separation", 10)
		var albl := Label.new()
		albl.text = String(bus_entry[0])
		albl.custom_minimum_size = Vector2(160, 0)
		arow.add_child(albl)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = AudioDirector.get_bus_linear(bus_entry[1] as StringName)
		slider.custom_minimum_size = Vector2(360, 26)
		var bus_nm: StringName = bus_entry[1] as StringName
		slider.value_changed.connect(func(v: float) -> void:
			AudioDirector.set_bus_linear(bus_nm, v))
		arow.add_child(slider)
		box.add_child(arow)

	var mp3_row := HBoxContainer.new()
	mp3_row.add_theme_constant_override("separation", 10)
	var mp3_btn := Button.new()
	mp3_btn.text = "MP3-Ordner neu scannen (user://radio_mp3/)"
	mp3_btn.custom_minimum_size = Vector2(330, 34)
	mp3_btn.pressed.connect(func() -> void:
		if AudioDirector.radio != null:
			var cnt: int = AudioDirector.radio.refresh_mp3_folder()
			AudioDirector.play_ui(&"ui_confirm" if cnt > 0 else &"ui_click", 0.42)
			toast_requested.emit("Kiez-Tape MP3s gefunden: %d (user://radio_mp3/)" % cnt, 2.5))
	mp3_row.add_child(mp3_btn)
	var next_track_btn := Button.new()
	next_track_btn.text = "Nächster Track >>"
	next_track_btn.custom_minimum_size = Vector2(180, 34)
	next_track_btn.pressed.connect(_on_next_track_pressed)
	mp3_row.add_child(next_track_btn)
	box.add_child(mp3_row)


func _on_next_track_pressed() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		var veh: Variant = _player_ref.get("current_vehicle")
		if veh is VehicleController:
			(veh as VehicleController).next_radio_track()
			toast_requested.emit("Radio: %s" % (veh as VehicleController).radio_name(), 1.8)
			return
	if AudioDirector.radio != null:
		AudioDirector.radio.next_mp3()
		AudioDirector.play_ui(&"ui_click", 0.35)


func _build_tab_settings(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	_tab_bodies["settings"] = box

	var coop_btn := Button.new()
	coop_btn.text = "Online-Koop (Host / Beitreten)"
	coop_btn.custom_minimum_size = Vector2(460, 38)
	coop_btn.pressed.connect(func() -> void: open_coop_requested.emit())
	box.add_child(coop_btn)

	var gfx_btn := Button.new()
	gfx_btn.text = "Grafik & Stil (Qualität / Schatten / Shader)"
	gfx_btn.custom_minimum_size = Vector2(460, 38)
	gfx_btn.pressed.connect(func() -> void: open_graphics_requested.emit())
	box.add_child(gfx_btn)

	var cs_btn := Button.new()
	cs_btn.text = "Live-Cutscene abspielen (Alex Intro / Kiez)"
	cs_btn.custom_minimum_size = Vector2(460, 38)
	cs_btn.pressed.connect(func() -> void: play_cutscene_requested.emit())
	box.add_child(cs_btn)


func _build_tab_controls(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	_tab_bodies["controls"] = box

	var help_btn := Button.new()
	help_btn.text = "Tastenübersicht ein-/ausblenden"
	help_btn.custom_minimum_size = Vector2(360, 34)
	help_btn.pressed.connect(func() -> void:
		if help_box != null:
			help_box.visible = not help_box.visible
			AudioDirector.play_ui(&"ui_click", 0.35))
	box.add_child(help_btn)

	help_box = Label.new()
	help_box.text = (
		"BEWEGUNG & KAMPF:  WASD Bewegen | Shift Sprint | LMB Angriff/Schuss | RMB Zielen/Block | [R] Nachladen\n"
		+ "GTA-5 RÄDER & GESTEN:  [P / Z] Fluchen & Mittelfinger (im Auto ODER zu Fuß · Halten = Rad) | [5] Waffenrad\n"
		+ "ÖPNV & SPIELPLATZ:  [F] Auto / Bus 100 / Tram M10 / S5 / S41 / RE1 (Brandenburg) | [E] Schaukel/Wippe/Haltewunsch\n"
		+ "LASSO & SANDBOX:  [RMB/T/R/H] 2-Punkt-Physik-Seil | [6] Toolgun-Modi (PhysGun/Ballons/Falle/Kanone) | [7] Düsen AN\n"
		+ "MENÜS & KIEZ:  [M] Berlin+Brandenburg-Karte | [Tab] Aufträge | [I] Beutel | [K] Kiez | [Y] Zeitlupe | [F5/F9]"
	)
	help_box.add_theme_font_size_override("font_size", 13)
	help_box.modulate = Color(0.84, 0.90, 0.94)
	help_box.visible = false
	box.add_child(help_box)
