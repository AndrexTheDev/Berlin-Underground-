class_name SaveSystem
extends RefCounted
## Spielstand speichern und laden (Roadmap 3.2).
##
## Bewusst EIGENER Code statt Addon: SaveKit hat 15 Sterne, GameSpice ist zwei
## Tage alt. Der Zustand ist klein (Geld, Fahndung, Munition, Missionen, Zeit,
## Spielerposition) — dafuer lohnt keine Abhaengigkeit.
##
## Format: JSON in `user://saves/<slot>.json`. Kein `ResourceSaver`/`.tres`,
## weil eine geladene `.tres` beliebigen Code ausfuehren kann, wenn ein
## Spielstand aus fremder Quelle kommt. JSON kann das nicht.
##
## Robustheit: jeder Wert wird geprueft. Ein manipulierter oder alter
## Spielstand darf das Spiel nicht zum Absturz bringen, sondern hoechstens
## unvollstaendig laden.

const SAVE_DIR: String = "user://saves"
const FORMAT_VERSION: int = 2

static var _state_override: Node = null
static var _attachment_source: Callable = Callable()
static var _parts_source: Callable = Callable()


## Optional fuer Standalone-Audits ohne Autoloads.
static func bind_state_for_test(state_node: Node) -> void:
	_state_override = state_node


static func _gs() -> Node:
	if _state_override != null and is_instance_valid(_state_override):
		return _state_override
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null("GameState")
	return null


static func save_path(slot: String = "slot1") -> String:
	var safe: String = slot.validate_filename()
	if safe.is_empty():
		safe = "slot1"
	return "%s/%s.json" % [SAVE_DIR, safe]


static func has_save(slot: String = "slot1") -> bool:
	return FileAccess.file_exists(save_path(slot))


## Schreibt den Spielstand. Rueckgabe: true bei Erfolg.
## `player_pos` darf `Vector3.INF` sein, wenn es keine Spielerposition gibt.
static func save_game(slot: String = "slot1", player_pos: Vector3 = Vector3.INF) -> bool:
	var gs: Node = _gs()
	if gs == null:
		return false
	if DirAccess.make_dir_recursive_absolute(SAVE_DIR) != OK and not DirAccess.dir_exists_absolute(SAVE_DIR):
		return false
	var missions_dict: Dictionary = gs.get("missions") as Dictionary
	var stage_dict: Dictionary = gs.get("active_mission_stage") as Dictionary
	var rpg_data: Variant = gs.call("export_rpg_state") if gs.has_method("export_rpg_state") else {}
	var w_kind: String = "clear"
	var w_seed: int = 2026
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var wn: Node = (loop as SceneTree).get_first_node_in_group(&"weather_system")
		if wn != null:
			w_kind = String(wn.get("kind"))
			w_seed = int(wn.get("seed_value"))
	var data: Dictionary = {
		"version": FORMAT_VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"money": int(gs.get("money")),
		"wanted_level": int(gs.get("wanted_level")),
		"weapon_index": int(gs.get("weapon_index")),
		"offhand_weapon_index": int(gs.get("offhand_weapon_index")),
		"game_time": float(gs.get("game_time")),
		"weather_kind": w_kind,
		"weather_seed": w_seed,
		"missions": missions_dict.duplicate(true) if missions_dict != null else {},
		"mission_stage": stage_dict.duplicate(true) if stage_dict != null else {},
		"ammo": _ammo_snapshot(gs),
		"crafted_weapons": _crafted_snapshot(gs),
		"attachments": _attachment_snapshot(),
		"parts": _parts_snapshot(),
		"rpg": rpg_data if rpg_data is Dictionary else {},
		"player": _vec_to_array(player_pos),
	}
	var file := FileAccess.open(save_path(slot), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


## Liest den Spielstand und schreibt ihn in den `GameState`.
## Rueckgabe: true, wenn eine gueltige Datei geladen wurde.
static func load_game(slot: String = "slot1", apply_func: Callable = Callable()) -> bool:
	var gs: Node = _gs()
	if gs == null:
		return false
	var data: Dictionary = read_save(slot)
	if data.is_empty():
		return false
	var weapons: Array = gs.get("WEAPONS") as Array
	var wanted_max: int = int(gs.get("WANTED_MAX"))
	var money_val: int = clampi(int(data.get("money", 750)), 0, 999_999_999)
	gs.set("money", money_val)
	gs.call("set_wanted", clampi(int(data.get("wanted_level", 0)), 0, wanted_max))
	gs.set("weapon_index", clampi(int(data.get("weapon_index", 0)), 0,
		maxi(weapons.size() - 1, 0)))
	var oh_raw: int = int(data.get("offhand_weapon_index", -1))
	gs.set("offhand_weapon_index",
		-1 if oh_raw < 0 else clampi(oh_raw, 0, maxi(weapons.size() - 1, 0)))
	gs.set("game_time", maxf(float(data.get("game_time", 0.0)), 0.0))
	var missions_in: Variant = data.get("missions", {})
	var missions_dst: Dictionary = gs.get("missions") as Dictionary
	missions_dst.clear()
	if missions_in is Dictionary:
		for key: Variant in missions_in:
			missions_dst[String(key)] = String(missions_in[key])
	var stage: Variant = data.get("mission_stage", {})
	if stage is Dictionary and (stage as Dictionary).has("id"):
		gs.set("active_mission_stage", {
			"id": String((stage as Dictionary)["id"]),
			"index": int((stage as Dictionary).get("index", 0)),
		})
	else:
		gs.set("active_mission_stage", {})
	_restore_crafted(gs, data.get("crafted_weapons", []))
	_apply_ammo(gs, data.get("ammo", {}))
	if gs.has_method("import_rpg_state"):
		gs.call("import_rpg_state", data.get("rpg", {}))
	if gs.has_signal("money_changed"):
		gs.emit_signal("money_changed", money_val)
	weapons = gs.get("WEAPONS") as Array
	var w_idx: int = int(gs.get("weapon_index"))
	var oh_idx: int = int(gs.get("offhand_weapon_index"))
	if weapons.size() > 0 and gs.has_signal("weapon_changed"):
		gs.emit_signal("weapon_changed", w_idx, weapons[w_idx])
		if gs.has_method("current_offhand_weapon") and gs.has_signal("offhand_weapon_changed"):
			gs.emit_signal("offhand_weapon_changed", oh_idx, gs.call("current_offhand_weapon"))
	if apply_func.is_valid():
		apply_func.call(_array_to_vec(data.get("player", null)))
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree and data.has("weather_kind"):
		var wn: Node = (loop as SceneTree).get_first_node_in_group(&"weather_system")
		if wn != null and wn.has_method("apply_from_save"):
			wn.call("apply_from_save", String(data.get("weather_kind", "clear")), int(data.get("weather_seed", 2026)))
	return true


## Nur die Rohdaten, ohne den GameState anzufassen (fuer Anzeige/Tests).
static func read_save(slot: String = "slot1") -> Dictionary:
	if not has_save(slot):
		return {}
	var file := FileAccess.open(save_path(slot), FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("SaveSystem: %s ist kein gueltiges JSON (Zeile %d)"
			% [save_path(slot), json.get_error_line()])
		return {}
	if not json.data is Dictionary:
		push_warning("SaveSystem: %s ist kein Objekt" % save_path(slot))
		return {}
	var data: Dictionary = json.data
	if int(data.get("version", 0)) > FORMAT_VERSION:
		push_warning("SaveSystem: Spielstand-Version %s ist neuer als %d"
			% [str(data.get("version")), FORMAT_VERSION])
		return {}
	return data


static func delete_save(slot: String = "slot1") -> bool:
	if not has_save(slot):
		return false
	return DirAccess.remove_absolute(save_path(slot)) == OK


static func _ammo_snapshot(gs: Node) -> Dictionary:
	var out: Dictionary = {}
	var weapons: Array = gs.get("WEAPONS") as Array
	for w: Dictionary in weapons:
		out[String(w.get("id", ""))] = int(w.get("ammo", 0))
	return out


static func _apply_ammo(gs: Node, saved: Variant) -> void:
	if not saved is Dictionary:
		return
	var table: Dictionary = saved
	var weapons: Array = gs.get("WEAPONS") as Array
	for i in weapons.size():
		var w: Dictionary = weapons[i]
		var id: String = String(w.get("id", ""))
		if not table.has(id):
			continue
		w["ammo"] = clampi(int(table[id]), -1, 999_999)


static func _crafted_snapshot(gs: Node) -> Array:
	var out: Array = []
	var weapons: Array = gs.get("WEAPONS") as Array
	for w: Dictionary in weapons:
		if bool(w.get("crafted", false)) or bool(w.get("purchased", false)):
			out.append(w.duplicate(true))
	return out


static func bind_workbench_source(attachments: Callable, parts: Callable) -> void:
	_attachment_source = attachments
	_parts_source = parts


static func _attachment_snapshot() -> Dictionary:
	if not _attachment_source.is_valid():
		return {}
	var raw: Variant = _attachment_source.call()
	return raw if raw is Dictionary else {}


static func _parts_snapshot() -> Dictionary:
	if not _parts_source.is_valid():
		return {}
	var raw: Variant = _parts_source.call()
	return raw if raw is Dictionary else {}


static func _restore_crafted(gs: Node, saved: Variant) -> void:
	if not (saved is Array):
		return
	var weapons: Array = gs.get("WEAPONS") as Array
	for i in range(weapons.size() - 1, -1, -1):
		if bool(weapons[i].get("crafted", false)) or bool(weapons[i].get("purchased", false)):
			weapons.remove_at(i)
	for entry: Variant in (saved as Array):
		if not (entry is Dictionary):
			continue
		var w: Dictionary = (entry as Dictionary).duplicate(true)
		if String(w.get("id", "")).is_empty():
			continue
		if gs.has_method("weapon_by_id") and not (gs.call("weapon_by_id", String(w["id"])) as Dictionary).is_empty():
			continue
		weapons.append(w)
	var w_idx: int = int(gs.get("weapon_index"))
	if w_idx >= weapons.size():
		gs.set("weapon_index", maxi(weapons.size() - 1, 0))


static func read_workbench_state(slot: String = "slot1") -> Dictionary:
	var data: Dictionary = read_save(slot)
	var out: Dictionary = {}
	for key: String in ["attachments", "parts"]:
		var raw: Variant = data.get(key, {})
		out[key] = raw if raw is Dictionary else {}
	return out


static func _vec_to_array(pos: Vector3) -> Variant:
	if pos == Vector3.INF:
		return null
	return [pos.x, pos.y, pos.z]


static func _array_to_vec(raw: Variant) -> Vector3:
	if raw is Array and (raw as Array).size() == 3:
		var a: Array = raw
		if a[0] is float or a[0] is int:
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.INF
