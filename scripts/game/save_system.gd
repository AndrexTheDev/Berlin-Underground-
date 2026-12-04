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
const FORMAT_VERSION: int = 1

## Was NICHT gespeichert wird und warum:
##   * zerstoerte Props / Ragdolls — der Weltzustand wird beim Laden neu
##     aufgebaut (Chunks streamen deterministisch, Seed pro Chunk).
##   * NPC-Positionen — sie laufen ohnehin neu los.
##   * Fahndungs-Timer — ergibt sich aus dem Level neu (`set_wanted`).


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
	if DirAccess.make_dir_recursive_absolute(SAVE_DIR) != OK and not DirAccess.dir_exists_absolute(SAVE_DIR):
		return false
	var data: Dictionary = {
		"version": FORMAT_VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"money": GameState.money,
		"wanted_level": GameState.wanted_level,
		"weapon_index": GameState.weapon_index,
		"game_time": GameState.game_time,
		"missions": GameState.missions.duplicate(true),
		"ammo": _ammo_snapshot(),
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
## `apply_func` bekommt die Spielerposition (oder Vector3.INF) und setzt sie —
## so bleibt SaveSystem frei von Szenenwissen.
static func load_game(slot: String = "slot1", apply_func: Callable = Callable()) -> bool:
	var data: Dictionary = read_save(slot)
	if data.is_empty():
		return false
	GameState.money = clampi(int(data.get("money", 750)), 0, 999_999_999)
	GameState.set_wanted(clampi(int(data.get("wanted_level", 0)), 0, GameState.WANTED_MAX))
	GameState.weapon_index = clampi(int(data.get("weapon_index", 0)), 0,
		maxi(GameState.WEAPONS.size() - 1, 0))
	GameState.game_time = maxf(float(data.get("game_time", 0.0)), 0.0)
	var missions: Variant = data.get("missions", {})
	GameState.missions.clear()
	if missions is Dictionary:
		for key: Variant in missions:
			GameState.missions[String(key)] = String(missions[key])
	_apply_ammo(data.get("ammo", {}))
	GameState.money_changed.emit(GameState.money)
	if GameState.WEAPONS.size() > 0:
		GameState.weapon_changed.emit(GameState.weapon_index,
			GameState.WEAPONS[GameState.weapon_index])
	if apply_func.is_valid():
		apply_func.call(_array_to_vec(data.get("player", null)))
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
	# NICHT `JSON.parse_string()`: das schreibt bei kaputten Dateien eine
	# Engine-Fehlermeldung ("Parse JSON failed"), die in GUT als unerwarteter
	# Fehler zaehlt und den Test rot macht. `JSON.parse()` liefert stattdessen
	# einen Fehlercode.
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
		# Zukunftsformat: lieber ablehnen als halb verstehen.
		push_warning("SaveSystem: Spielstand-Version %s ist neuer als %d"
			% [str(data.get("version")), FORMAT_VERSION])
		return {}
	return data


static func delete_save(slot: String = "slot1") -> bool:
	if not has_save(slot):
		return false
	return DirAccess.remove_absolute(save_path(slot)) == OK


## Munition je Waffe als `{id: ammo}` — ueber die ID, nicht ueber den Index:
## so verschiebt ein neuer Waffeneintrag im Array die Spielstaende nicht.
static func _ammo_snapshot() -> Dictionary:
	var out: Dictionary = {}
	for w: Dictionary in GameState.WEAPONS:
		out[String(w.get("id", ""))] = int(w.get("ammo", 0))
	return out


static func _apply_ammo(saved: Variant) -> void:
	if not saved is Dictionary:
		return
	var table: Dictionary = saved
	for i in GameState.WEAPONS.size():
		var w: Dictionary = GameState.WEAPONS[i]
		var id: String = String(w.get("id", ""))
		if not table.has(id):
			continue
		# Nur den Munitionswert aendern, nicht das ganze Dictionary ersetzen:
		# sonst haengen Schaden und Feuerrate wieder am Spielstand und ein
		# Balance-Update wuerde von alten Speicherstaenden ueberschrieben.
		w["ammo"] = clampi(int(table[id]), -1, 999_999)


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
