class_name DualWieldPanel
extends ColorRect
## Auswahl-Menue fuer frei kombinierbares Dual-Wielding ([J]):
## Linke & Rechte Hand aus allen vorhandenen Waffen + Schnell-Presets.

signal combo_applied()
signal closed()

var _right_list: VBoxContainer = null
var _left_list: VBoxContainer = null
var _summary_label: Label = null


func _ready() -> void:
	name = "DualWieldPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.03, 0.04, 0.86)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func open_panel() -> void:
	_rebuild_lists()
	visible = true
	AudioDirector.play_ui(&"ui_open", 0.38)


func close_panel() -> void:
	if not visible:
		return
	visible = false
	AudioDirector.play_ui(&"ui_close", 0.30)
	closed.emit()


func toggle_panel() -> bool:
	if visible:
		close_panel()
	else:
		open_panel()
	return visible


func _build_ui() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(680, 500)
	center.add_child(frame)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	frame.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "Beidhaendig / Dual-Wielding [J]   |   R: Linksklick   L: Rechtsklick"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 19)
	vbox.add_child(title)

	_summary_label = Label.new()
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.modulate = Color(0.95, 0.88, 0.56)
	vbox.add_child(_summary_label)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	vbox.add_child(cols)

	for spec: Array in [["Rechte Hand (LMB)", true], ["Linke Hand (RMB / C)", false]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		var hdr := Label.new()
		hdr.text = String(spec[0])
		hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hdr.add_theme_font_size_override("font_size", 15)
		col.add_child(hdr)
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(sc)
		var lst := VBoxContainer.new()
		lst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lst.add_theme_constant_override("separation", 4)
		sc.add_child(lst)
		if bool(spec[1]):
			_right_list = lst
		else:
			_left_list = lst
		cols.add_child(col)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	vbox.add_child(preset_row)
	for pr: Array in [
		["Doppel-Pistole", "pistol", "pistol"],
		["Doppel-SMG", "smg", "smg"],
		["Pistole + Lasso", "pistol", "lasso"],
		["Schrot + Machete", "shotgun", "machete"],
		["Nur Einhändig", "", ""],
	]:
		var pb := Button.new()
		pb.text = String(pr[0])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r_id: String = String(pr[1])
		var l_id: String = String(pr[2])
		pb.pressed.connect(func() -> void:
			if r_id.is_empty():
				GameState.select_offhand_weapon(-1)
			else:
				GameState.set_dual_combo(r_id, l_id)
			_rebuild_lists()
			combo_applied.emit()
			AudioDirector.play_ui(&"ui_confirm", 0.4))
		preset_row.add_child(pb)

	var close_btn := Button.new()
	close_btn.text = "Schliessen [J / Esc]"
	close_btn.custom_minimum_size = Vector2(0, 34)
	close_btn.pressed.connect(close_panel)
	vbox.add_child(close_btn)


func _rebuild_lists() -> void:
	for c: Node in _right_list.get_children():
		c.queue_free()
	for c: Node in _left_list.get_children():
		c.queue_free()

	var off_btn := Button.new()
	off_btn.text = "[Keine Zweithand / Einhändig]"
	off_btn.modulate = Color(0.70, 1.0, 0.78) if GameState.offhand_weapon_index == -1 else Color.WHITE
	off_btn.pressed.connect(func() -> void:
		GameState.select_offhand_weapon(-1)
		_rebuild_lists()
		combo_applied.emit()
		AudioDirector.play_ui(&"ui_click", 0.35))
	_left_list.add_child(off_btn)

	for i: int in GameState.WEAPONS.size():
		var w: Dictionary = GameState.WEAPONS[i]
		var wname: String = String(w.get("name", w.get("id", "?")))
		var br := Button.new()
		br.text = wname
		br.modulate = Color(0.70, 1.0, 0.78) if i == GameState.weapon_index else Color.WHITE
		br.pressed.connect(func() -> void:
			GameState.select_weapon(i)
			_rebuild_lists()
			combo_applied.emit()
			AudioDirector.play_ui(&"ui_click", 0.35))
		_right_list.add_child(br)

		var bl := Button.new()
		bl.text = wname
		bl.modulate = Color(0.70, 1.0, 0.78) if i == GameState.offhand_weapon_index else Color.WHITE
		bl.pressed.connect(func() -> void:
			GameState.select_offhand_weapon(i)
			_rebuild_lists()
			combo_applied.emit()
			AudioDirector.play_ui(&"ui_click", 0.35))
		_left_list.add_child(bl)

	var rw: Dictionary = GameState.current_weapon()
	var lw: Dictionary = GameState.current_offhand_weapon()
	var ltxt: String = String(lw.get("name", "— (Einhändig)")) if not lw.is_empty() else "— (Einhändig)"
	if _summary_label != null:
		_summary_label.text = "Rechts: %s   |   Links: %s" % [String(rw.get("name", "?")), ltxt]
