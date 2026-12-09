class_name WorkbenchPanel
extends ColorRect
## Werkbank-Overlay inkl. interaktiver 3D-Waffenvorschau im eigenen SubViewport.
## Aus `hud.gd` extrahiert, damit `hud.gd` schlank bleibt und jedes Tuning-/
## Aufsatz-Update sofort optisch begutachtet werden kann.

signal view_model_refresh_requested()
signal toast_requested(msg: String, duration: float)
signal close_requested()

var current_tab: String = "attachments"

var _wb: Workbench = null
var _body: VBoxContainer = null
var _status: Label = null
var _preview_pivot: Node3D = null
var _weapon_slot: Node3D = null
var _preview_caption: Label = null
var _dragging: bool = false


func _ready() -> void:
	name = "WorkbenchPanel"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	color = Color(0.03, 0.03, 0.04, 0.84)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()


func _process(delta: float) -> void:
	if not visible or _preview_pivot == null or _dragging:
		return
	_preview_pivot.rotation.y = wrapf(_preview_pivot.rotation.y + delta * 0.55, -PI, PI)


func open_with(wb: Workbench) -> void:
	_wb = wb
	visible = true
	refresh()
	AudioDirector.play_ui(&"ui_open", 0.45)


func close_panel() -> void:
	visible = false
	_dragging = false
	if _wb != null:
		_wb.close()
	AudioDirector.play_ui(&"ui_close", 0.40)


func set_tab(tab: String) -> void:
	current_tab = tab
	AudioDirector.play_ui(&"ui_click", 0.35)
	refresh()


func refresh() -> void:
	if _wb == null or _body == null:
		return
	for child: Node in _body.get_children():
		child.queue_free()
	if current_tab == "combo":
		_refresh_combo()
	elif current_tab == "parts":
		_refresh_parts()
	else:
		_refresh_attachments()
	_rebuild_preview_model()


func mount_attachment(weapon_id: String, attachment_id: String) -> bool:
	if _wb == null:
		return false
	if _wb.mount(weapon_id, attachment_id):
		AudioDirector.play_ui(&"ui_place", 0.50)
		refresh()
		view_model_refresh_requested.emit()
		return true
	AudioDirector.play_ui(&"ui_error", 0.45)
	if _status != null:
		_status.text = "Nicht montiert (Geld oder Slot)."
	return false


func _build_ui() -> void:
	var layout := HBoxContainer.new()
	layout.position = Vector2(180, 96)
	layout.add_theme_constant_override("separation", 24)
	add_child(layout)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(460, 0)
	left.add_theme_constant_override("separation", 8)
	layout.add_child(left)

	var title := Label.new()
	title.text = "Werkbank"
	title.add_theme_font_size_override("font_size", 30)
	left.add_child(title)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	left.add_child(tabs)
	for entry: Array in [
		["Aufsaetze", "attachments"],
		["Kombi", "combo"],
		["Ersatzteile & Tuning", "parts"],
	]:
		var b := Button.new()
		b.text = String(entry[0])
		b.custom_minimum_size = Vector2(146, 34)
		b.pressed.connect(set_tab.bind(String(entry[1])))
		tabs.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(460, 350)
	left.add_child(scroll)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 4)
	scroll.add_child(_body)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 14)
	_status.custom_minimum_size = Vector2(450, 38)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(0.85, 0.84, 0.72)
	left.add_child(_status)

	var close_btn := Button.new()
	close_btn.text = "Schliessen (E)"
	close_btn.custom_minimum_size = Vector2(460, 34)
	close_btn.pressed.connect(func() -> void: close_requested.emit())
	left.add_child(close_btn)

	_build_preview_column(layout)


func _build_preview_column(parent: HBoxContainer) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360, 470)
	parent.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)

	var hdr := Label.new()
	hdr.text = "3D Waffen-Vorschau  (Ziehen zum Drehen)"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.modulate = Color(0.88, 0.90, 0.96)
	col.add_child(hdr)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(344, 340)
	svc.mouse_filter = Control.MOUSE_FILTER_STOP
	svc.gui_input.connect(_on_preview_gui_input)
	col.add_child(svc)

	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.size = Vector2i(344, 340)
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(vp)

	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.09, 0.11, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.74, 0.82)
	env.ambient_light_energy = 0.72
	world_env.environment = env
	vp.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	key_light.light_color = Color(1.0, 0.94, 0.84)
	key_light.light_energy = 1.65
	vp.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(18.0, -140.0, 0.0)
	rim_light.light_color = Color(0.58, 0.76, 1.0)
	rim_light.light_energy = 0.85
	vp.add_child(rim_light)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.12, 0.68)
	cam.rotation_degrees = Vector3(-9.0, 0.0, 0.0)
	cam.fov = 42.0
	cam.current = true
	vp.add_child(cam)

	_preview_pivot = Node3D.new()
	_preview_pivot.name = "PreviewPivot"
	vp.add_child(_preview_pivot)

	var disc := MeshInstance3D.new()
	disc.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/workbench_turntable.glb",
		"", Vector3.ONE, false, false, true)
	disc.position = Vector3(0.0, -0.15, 0.0)
	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_color = Color(0.16, 0.17, 0.20)
	disc_mat.metallic = 0.55
	disc_mat.roughness = 0.42
	disc.material_override = disc_mat
	_preview_pivot.add_child(disc)

	_weapon_slot = Node3D.new()
	_weapon_slot.name = "WeaponSlot"
	_preview_pivot.add_child(_weapon_slot)

	_preview_caption = Label.new()
	_preview_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_caption.custom_minimum_size = Vector2(336, 48)
	_preview_caption.add_theme_font_size_override("font_size", 13)
	_preview_caption.modulate = Color(0.76, 0.88, 0.78)
	col.add_child(_preview_caption)


func _on_preview_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging and _preview_pivot != null:
		var mm := event as InputEventMouseMotion
		_preview_pivot.rotation.y += mm.relative.x * 0.012
		_preview_pivot.rotation.x = clampf(
			_preview_pivot.rotation.x + mm.relative.y * 0.008, -0.65, 0.65)


func _rebuild_preview_model() -> void:
	if _weapon_slot == null:
		return
	for ch: Node in _weapon_slot.get_children():
		_weapon_slot.remove_child(ch)
		ch.queue_free()
	var weapon: Dictionary = GameState.current_weapon()
	var id: String = String(weapon.get("id", ""))
	var model: Node3D = null
	var tier: int = int(GameState.weapon_tiers.get(id, 0))
	if bool(weapon.get("melee", false)):
		var combo: Variant = weapon.get("combo_of", null)
		if combo is Array and (combo as Array).size() == 2 and _wb != null:
			var h: Dictionary = _wb.database.part(String((combo as Array)[0]))
			var hd: Dictionary = _wb.database.part(String((combo as Array)[1]))
			if not h.is_empty() and not hd.is_empty():
				model = WeaponBuilder.build_combo(h, hd)
		if model == null:
			var melee_part: String = "part_machete" if id == "machete" else "part_bat"
			var pdef: Dictionary = _wb.database.part(melee_part) if _wb != null else {}
			if pdef.is_empty():
				pdef = {"id": melee_part, "role": "head"}
			model = WeaponBuilder.build_melee_part(pdef)
	else:
		var has_silencer: bool = false
		var compact_stock: bool = false
		if _wb != null:
			var tbl: Dictionary = _wb.mounted.get(id, {})
			has_silencer = String(tbl.get("muzzle", "")) == "muzzle_suppressor"
			compact_stock = String(tbl.get("stock", "")) == "stock_folding"
		model = WeaponBuilder.build_firearm(id, has_silencer, tier, compact_stock)
		var skip_silencer: bool = WeaponBuilder.uses_built_in_silencer(id, has_silencer, tier)
		if _wb != null:
			for entry: Dictionary in _wb.attachment_data(id):
				var att_id: String = String(entry.get("id", ""))
				if skip_silencer and att_id == "muzzle_suppressor":
					continue
				var slot: String = String(entry.get("slot", ""))
				var marker: Node3D = model.get_node_or_null(
					NodePath("Socket_%s" % slot.capitalize())) as Node3D
				if marker != null:
					marker.add_child(WeaponBuilder.build_attachment(att_id))
	if model != null:
		_weapon_slot.add_child(model)
		_fit_preview_node(model)
	if _preview_caption != null:
		var t_str: String = "Tier %d" % tier if tier > 0 else "Basis"
		_preview_caption.text = "%s (%s)\nSchaden: %.0f  |  Laerm: %.0fm" % [
			String(weapon.get("name", id)),
			t_str,
			float(weapon.get("damage", 0.0)),
			float(weapon.get("noise_radius", 0.0)),
		]


func _fit_preview_node(node: Node3D) -> void:
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	var found: bool = false
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		found = true
		var xf: Transform3D = node.global_transform.affine_inverse() * mi.global_transform
		var bb: AABB = mi.mesh.get_aabb()
		for e in 8:
			var p: Vector3 = bb.position + bb.size * Vector3(
				1.0 if (e & 1) else 0.0, 1.0 if (e & 2) else 0.0,
				1.0 if (e & 4) else 0.0)
			var w: Vector3 = xf * p
			lo = Vector3(minf(lo.x, w.x), minf(lo.y, w.y), minf(lo.z, w.z))
			hi = Vector3(maxf(hi.x, w.x), maxf(hi.y, w.y), maxf(hi.z, w.z))
	if not found:
		return
	var span: float = maxf(hi.x - lo.x, maxf(hi.y - lo.y, hi.z - lo.z))
	if span <= 0.001:
		return
	var factor: float = clampf(0.42 / span, 0.35, 3.2)
	node.scale = Vector3.ONE * factor
	node.position = -(lo + hi) * 0.5 * factor + Vector3(0.0, 0.03, 0.0)


func _refresh_attachments() -> void:
	var weapon: Dictionary = GameState.current_weapon()
	var id: String = String(weapon.get("id", ""))
	var kopf := Label.new()
	kopf.add_theme_font_size_override("font_size", 18)
	kopf.text = "Waffe: %s   (Geld: %d EUR)" % [String(weapon.get("name", id)), GameState.money]
	_body.add_child(kopf)
	if not _wb.is_gunsmith_weapon(id):
		var hinweis := Label.new()
		hinweis.text = "Diese Waffe hat keine Aufsatz-Slots. Pistole, Schrotflinte oder SMG waehlen."
		hinweis.add_theme_font_size_override("font_size", 15)
		hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(hinweis)
		_status.text = "Aktuelle Waffe hat keine Werkbank-Slots."
		return
	for slot: String in _wb.database.slots:
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 6)
		var label := Label.new()
		label.custom_minimum_size = Vector2(95, 0)
		label.text = "%s:" % slot.capitalize()
		zeile.add_child(label)
		var montiert: Dictionary = _wb.mounted.get(id, {})
		if montiert.has(slot):
			var ab := Button.new()
			ab.text = "%s  [abnehmen]" % String(_wb.database.attachment(String(montiert[slot])).get("name", ""))
			ab.custom_minimum_size = Vector2(330, 30)
			ab.pressed.connect(_on_remove.bind(id, slot))
			zeile.add_child(ab)
		else:
			for a: Dictionary in _wb.database.attachments_for_slot(slot):
				var att_id: String = String(a.get("id", ""))
				var b := Button.new()
				b.text = "%s (%d EUR)" % [String(a.get("name", "")), int(a.get("craft_cost", 0))]
				b.custom_minimum_size = Vector2(210, 30)
				b.pressed.connect(mount_attachment.bind(id, att_id))
				zeile.add_child(b)
				if not LootDatabase.attachment_part_cost(att_id).is_empty():
					var bp := Button.new()
					bp.text = "[Teile]"
					bp.custom_minimum_size = Vector2(96, 30)
					bp.disabled = not _wb.can_mount_with_parts(id, att_id)
					bp.pressed.connect(_on_mount_parts.bind(id, att_id))
					zeile.add_child(bp)
				break
		_body.add_child(zeile)
	_status.text = WeaponStats.summary(weapon, _wb.attachment_data(id))


func _refresh_parts() -> void:
	GameState.ensure_rpg_systems()
	var pinv: LootGridInventory = GameState.loot_inventory
	var weapon: Dictionary = GameState.current_weapon()
	var id: String = String(weapon.get("id", ""))
	var inv_lbl := Label.new()
	inv_lbl.add_theme_font_size_override("font_size", 14)
	inv_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if pinv != null:
		inv_lbl.text = "Rucksack-Teile: Metall %d | Tape %d | W-Teil %d | Optik %d | Elektro %d | Daempfer %d" % [
			pinv.count_item("scrap_metal"), pinv.count_item("duct_tape"),
			pinv.count_item("weapon_parts"), pinv.count_item("optics_glass"),
			pinv.count_item("electronics_kit"), pinv.count_item("suppressor_core")]
	_body.add_child(inv_lbl)

	if _wb.is_gunsmith_weapon(id):
		var cur_tier: int = _wb.upgrade_tier_of(id)
		var nxt: Dictionary = _wb.next_upgrade_def(id)
		var up_btn := Button.new()
		up_btn.custom_minimum_size = Vector2(430, 32)
		if nxt.is_empty():
			up_btn.text = "%s: Tuning MAX (Tier 3)" % String(weapon.get("name", id))
			up_btn.disabled = true
		else:
			var cost: Dictionary = nxt.get("cost", {}) as Dictionary
			up_btn.text = "Tuning Tier %d (%s) — %s" % [
				cur_tier + 1, String(nxt.get("label", "")), _format_cost(cost)]
			up_btn.disabled = pinv == null or not pinv.has_items(cost)
			up_btn.pressed.connect(_on_upgrade_tier.bind(id))
		_body.add_child(up_btn)

	var sub_hdr := Label.new()
	sub_hdr.text = "— Nahkampf-Rohlinge aus Schrott schmieden —"
	_body.add_child(sub_hdr)
	for part_id: String in ["part_bat", "part_pipe", "part_knife", "part_machete",
			"part_hatchet", "part_nails", "part_taser"]:
		var rec: Dictionary = LootDatabase.melee_part_recipe(part_id)
		if rec.is_empty():
			continue
		var pdef: Dictionary = _wb.database.part(part_id)
		var b := Button.new()
		b.custom_minimum_size = Vector2(430, 28)
		b.text = "%s (Bestand: %d)  <- %s" % [
			String(pdef.get("name", part_id)), _wb.stock_of(part_id), _format_cost(rec)]
		b.disabled = pinv == null or not pinv.has_items(rec)
		b.pressed.connect(_on_craft_part.bind(part_id))
		_body.add_child(b)

	if pinv != null:
		var dis_hdr := Label.new()
		dis_hdr.text = "— Beute im Rucksack zerlegen —"
		_body.add_child(dis_hdr)
		for item: InventoryItem in pinv.items():
			if item.get_prototype() == null:
				continue
			var pid: String = item.get_prototype().get_prototype_id()
			var d_rec: Dictionary = LootDatabase.disassemble_recipe(pid)
			if d_rec.is_empty():
				continue
			var db := Button.new()
			db.custom_minimum_size = Vector2(430, 28)
			db.text = "Zerlegen: %s -> %s" % [LootDatabase.item_name(pid), _format_cost(d_rec)]
			db.pressed.connect(_on_disassemble_item.bind(item))
			_body.add_child(db)
	_status.text = "Ersatzteile aus Berlin-Werkstaetten sparen Bargeld & schalten Tuning frei."


func _refresh_combo() -> void:
	var kopf := Label.new()
	kopf.add_theme_font_size_override("font_size", 18)
	kopf.text = "Kombiwaffen bauen"
	_body.add_child(kopf)
	for c: Dictionary in _wb.craftable_combos():
		var b := Button.new()
		b.text = "%s  (%s + %s)%s" % [
			String(c.get("name", "")),
			String(_wb.database.part(String(c.get("handle", ""))).get("name", "?")),
			String(_wb.database.part(String(c.get("head", ""))).get("name", "?")),
			"" if bool(c.get("ok", false)) else "  — Teil fehlt",
		]
		b.custom_minimum_size = Vector2(440, 32)
		b.disabled = not bool(c.get("ok", false))
		b.pressed.connect(_on_craft.bind(String(c.get("handle", "")), String(c.get("head", ""))))
		_body.add_child(b)
	_status.text = "Eigene Kombination: Griff und Kopf frei waehlen (siehe Signale)."


func _format_cost(cost: Dictionary) -> String:
	var chunks: PackedStringArray = []
	for k: Variant in cost.keys():
		chunks.append("%dx %s" % [int(cost[k]), LootDatabase.item_short(String(k))])
	return ", ".join(chunks)


func _on_mount_parts(weapon_id: String, attachment_id: String) -> void:
	if _wb.mount_with_parts(weapon_id, attachment_id):
		AudioDirector.play_ui(&"ui_confirm", 0.50)
		refresh()
		view_model_refresh_requested.emit()
		toast_requested.emit("Aus Ersatzteilen montiert!", 2.0)
	else:
		AudioDirector.play_ui(&"ui_error", 0.45)
		_status.text = "Ersatzteile fehlen!"


func _on_upgrade_tier(weapon_id: String) -> void:
	var res: Dictionary = _wb.upgrade_weapon_tier(weapon_id)
	if bool(res.get("ok", false)):
		AudioDirector.play_ui(&"ui_confirm", 0.55)
		refresh()
		view_model_refresh_requested.emit()
		toast_requested.emit("%s auf Tier %d getunt!" % [weapon_id.to_upper(), int(res.get("tier", 1))], 2.2)
	else:
		AudioDirector.play_ui(&"ui_error", 0.45)
		_status.text = String(res.get("reason", "Tuning fehlgeschlagen"))


func _on_craft_part(part_id: String) -> void:
	if _wb.craft_melee_part_from_scrap(part_id):
		AudioDirector.play_ui(&"ui_confirm", 0.50)
		refresh()
		toast_requested.emit("Geschmiedet: %s" % LootDatabase.item_name(part_id), 2.0)
	else:
		AudioDirector.play_ui(&"ui_error", 0.45)
		_status.text = "Zu wenig Schrott im Rucksack!"


func _on_disassemble_item(item: InventoryItem) -> void:
	if GameState.loot_inventory == null:
		return
	var res: Dictionary = GameState.loot_inventory.disassemble_item(item)
	if bool(res.get("ok", false)):
		AudioDirector.play_ui(&"ui_confirm", 0.45)
		refresh()
		toast_requested.emit("Gegenstand in Ersatzteile zerlegt!", 1.8)
	else:
		AudioDirector.play_ui(&"ui_error", 0.45)
		_status.text = String(res.get("reason", "Nicht zerlegbar"))


func _on_remove(weapon_id: String, slot: String) -> void:
	if _wb.remove(weapon_id, slot):
		AudioDirector.play_ui(&"ui_click", 0.40)
		refresh()
		view_model_refresh_requested.emit()


func _on_craft(handle_id: String, head_id: String) -> void:
	var waffe: Dictionary = _wb.craft_combo(handle_id, head_id)
	if waffe.is_empty():
		AudioDirector.play_ui(&"ui_error", 0.45)
		_status.text = "Kombi fehlgeschlagen."
		return
	AudioDirector.play_ui(&"ui_confirm", 0.55)
	refresh()
	view_model_refresh_requested.emit()
	toast_requested.emit("Gebaut: %s" % String(waffe.get("name", "")), 2.5)
