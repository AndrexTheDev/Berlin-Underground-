class_name KoopLobbyPanel
extends ColorRect
## UI-Lobby fuer Online-Koop (Hosten, Beitreten, Mitspielerliste & Kiez-Chat).

signal closed()

var _coop: KoopNetworkManager = null
var _name_input: LineEdit = null
var _ip_input: LineEdit = null
var _port_input: LineEdit = null
var _status_label: Label = null
var _peers_label: Label = null
var _chat_log: Label = null
var _chat_input: LineEdit = null


func _init() -> void:
	name = "KoopLobbyPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.03, 0.05, 0.86)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func setup(coop_mgr: KoopNetworkManager) -> void:
	_coop = coop_mgr
	if _coop != null:
		if not _coop.status_message.is_connected(_on_status):
			_coop.status_message.connect(_on_status)
		if not _coop.peer_joined.is_connected(_on_peers_changed):
			_coop.peer_joined.connect(_on_peers_changed)
		if not _coop.peer_left.is_connected(_on_peer_left):
			_coop.peer_left.connect(_on_peer_left)
		if not _coop.chat_received.is_connected(_on_chat):
			_coop.chat_received.connect(_on_chat)
	refresh()


func open_panel() -> void:
	visible = true
	refresh()


func close_panel() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	if _coop == null:
		return
	var state_txt: String = "Offline (Einzelspieler)"
	if _coop.is_host():
		state_txt = "HOST aktiv auf 0.0.0.0:%d (%d Spieler)" % [_coop.active_port, _coop.peer_count()]
	elif _coop.is_coop_active():
		state_txt = "Verbunden mit Server (%d Spieler)" % _coop.peer_count()
	if _status_label != null:
		_status_label.text = state_txt
	if _peers_label != null:
		var lines: PackedStringArray = []
		for pid: int in _coop.connected_peers():
			var d: Dictionary = _coop.peers_info.get(pid, {}) as Dictionary
			lines.append("• #%d %s" % [pid, String(d.get("name", "Spieler"))])
		_peers_label.text = "\n".join(lines) if not lines.is_empty() else "• Noch keine Mitspieler"
	if _chat_log != null:
		var tail: Array[String] = _coop.chat_history.slice(maxi(_coop.chat_history.size() - 5, 0))
		_chat_log.text = "\n".join(tail)


func _on_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg
	refresh()


func _on_peers_changed(_pid: int, _pname: String) -> void:
	refresh()


func _on_peer_left(_pid: int) -> void:
	refresh()


func _on_chat(_sender: String, _msg: String) -> void:
	refresh()


func _build_ui() -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(500, 0)
	box.position = Vector2(640 - 250, 96)
	box.add_theme_constant_override("separation", 8)
	add_child(box)

	var title := Label.new()
	title.text = "Berlin Underground — Online-Koop"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	_status_label = Label.new()
	_status_label.text = "Offline (Einzelspieler)"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.modulate = Color(0.55, 0.92, 1.0)
	box.add_child(_status_label)

	var name_row := _row(box, "Spielername:")
	_name_input = LineEdit.new()
	_name_input.text = "Kiez-Atze"
	_name_input.custom_minimum_size = Vector2(310, 32)
	name_row.add_child(_name_input)

	var ip_row := _row(box, "Server-IP & Port:")
	_ip_input = LineEdit.new()
	_ip_input.text = "127.0.0.1"
	_ip_input.custom_minimum_size = Vector2(210, 32)
	ip_row.add_child(_ip_input)
	_port_input = LineEdit.new()
	_port_input.text = str(KoopNetworkManager.DEFAULT_PORT)
	_port_input.custom_minimum_size = Vector2(92, 32)
	ip_row.add_child(_port_input)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	box.add_child(btn_row)
	_add_btn(btn_row, "Spiel hosten", 162, func() -> void:
		if _coop != null:
			_coop.host_game(_parsed_port(), _name_input.text)
			refresh())
	_add_btn(btn_row, "Beitreten", 162, func() -> void:
		if _coop != null:
			_coop.join_game(_ip_input.text, _parsed_port(), _name_input.text)
			refresh())
	_add_btn(btn_row, "Trennen", 160, func() -> void:
		if _coop != null:
			_coop.disconnect_coop()
			refresh())

	var peers_hdr := Label.new()
	peers_hdr.text = "— Aktive Spieler —"
	peers_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(peers_hdr)

	_peers_label = Label.new()
	_peers_label.custom_minimum_size = Vector2(500, 74)
	_peers_label.text = "• Einzelspieler"
	box.add_child(_peers_label)

	var chat_hdr := Label.new()
	chat_hdr.text = "— Koop-Chat —"
	chat_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(chat_hdr)

	_chat_log = Label.new()
	_chat_log.custom_minimum_size = Vector2(500, 90)
	_chat_log.modulate = Color(0.86, 0.90, 0.88)
	box.add_child(_chat_log)

	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 6)
	box.add_child(chat_row)
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Nachricht an Team ..."
	_chat_input.custom_minimum_size = Vector2(390, 32)
	chat_row.add_child(_chat_input)
	_add_btn(chat_row, "Senden", 104, func() -> void:
		if _coop != null and not _chat_input.text.strip_edges().is_empty():
			_coop.send_chat(_chat_input.text)
			_chat_input.text = "")

	var w_hdr := Label.new()
	w_hdr.text = "— Wetter-Steuerung (Host / Lokal) —"
	w_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(w_hdr)
	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 6)
	box.add_child(w_row)
	for w_pair: Array in [["Klar", "clear"], ["Regen", "rain"], ["Gewitter", "storm"], ["Schnee", "snow"], ["Nebel", "fog"]]:
		var w_id: String = String(w_pair[1])
		_add_btn(w_row, String(w_pair[0]), 95, func() -> void:
			var tree: SceneTree = get_tree()
			if tree != null:
				var wn: Node = tree.get_first_node_in_group(&"weather_system")
				if wn != null and wn.has_method("apply_kind"):
					wn.call("apply_kind", w_id, true)
					if _coop != null and _coop.is_host():
						_coop.broadcast_world_state())

	var close_btn := Button.new()
	close_btn.text = "Schliessen"
	close_btn.custom_minimum_size = Vector2(500, 38)
	close_btn.pressed.connect(close_panel)
	box.add_child(close_btn)


func _parsed_port() -> int:
	var p: int = int(_port_input.text) if _port_input != null else KoopNetworkManager.DEFAULT_PORT
	return clampi(p, 1024, 65535)


func _row(parent: Control, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(180, 0)
	row.add_child(lbl)
	return row


func _add_btn(parent: Control, text: String, width: int, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 34)
	b.pressed.connect(cb)
	parent.add_child(b)
