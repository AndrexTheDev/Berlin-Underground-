class_name HudMissionPanelBuilder
extends RefCounted
## Builds and refreshes the mission selection overlay used by `GameHUD`.

static func build_panel(parent_node: Node) -> Dictionary:
	var layer := ColorRect.new()
	layer.name = "MissionPanel"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.color = Color(0.02, 0.025, 0.035, 0.80)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	parent_node.add_child(layer)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(500, 0)
	frame.position = Vector2(640 - 250, 140)
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.05, 0.065, 0.09, 0.96)
	fsb.border_color = Color(0.24, 0.62, 0.96, 0.88)
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(6)
	fsb.content_margin_left = 20
	fsb.content_margin_right = 20
	fsb.content_margin_top = 16
	fsb.content_margin_bottom = 18
	frame.add_theme_stylebox_override("panel", fsb)
	layer.add_child(frame)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460, 0)
	box.add_theme_constant_override("separation", 10)
	frame.add_child(box)

	var title := Label.new()
	title.text = "AUFTRÄGE & KONTAKTE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.modulate = Color(0.40, 0.80, 1.0)
	box.add_child(title)

	var mission_list := VBoxContainer.new()
	mission_list.add_theme_constant_override("separation", 6)
	box.add_child(mission_list)

	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.visible = false
	return {"panel": layer, "mission_list": mission_list}


static func refresh_mission_list(mission_list: VBoxContainer, mission_system: MissionSystem,
		button_callback: Callable) -> void:
	if mission_list == null or mission_system == null:
		return
	for child: Node in mission_list.get_children():
		child.queue_free()
	var offen: Array[Dictionary] = mission_system.available_missions()
	if offen.is_empty():
		var leer := Label.new()
		leer.text = "Keine offenen Auftraege."
		leer.add_theme_font_size_override("font_size", 18)
		mission_list.add_child(leer)
		return
	for m: Dictionary in offen:
		var id: String = String(m.get("id", ""))
		var b := Button.new()
		b.text = "%s  ·  %d EUR" % [String(m.get("title", id)), int(m.get("reward_eur", 0))]
		b.custom_minimum_size = Vector2(420, 40)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(button_callback.bind(id))
		mission_list.add_child(b)
