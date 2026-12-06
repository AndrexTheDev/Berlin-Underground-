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
		# Etappe der laufenden Mission: ohne sie startet ein Heist nach dem
		# Laden wieder bei Etappe 1, obwohl er schon bei Etappe 3 stand.
		"mission_stage": GameState.active_mission_stage.duplicate(true),
		"ammo": _ammo_snapshot(),
		# Gebaute Kombiwaffen und montierte Aufsaetze. Vorher wurde nur die
		# Munition gesichert: eine an der Werkbank gebaute Waffe war nach dem
		# Laden weg, und Aufsaetze haetten ihre Werte verloren.
		"crafted_weapons": _crafted_snapshot(),
		"attachments": _attachment_snapshot(),
		"parts": _parts_snapshot(),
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
	var stage: Variant = data.get("mission_stage", {})
	GameState.active_mission_stage = {}
	if stage is Dictionary and (stage as Dictionary).has("id"):
		GameState.active_mission_stage = {
			"id": String((stage as Dictionary)["id"]),
			"index": int((stage as Dictionary).get("index", 0)),
		}
	_apply_ammo(data.get("ammo", {}))
	_restore_crafted(data.get("crafted_weapons", []))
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


## Nur die selbst gebauten Waffen. Die Startwaffen stehen im Code — sie
## mitzuspeichern hiesse, ein Balance-Update mit einem alten Spielstand zu
## ueberschreiben (genau der Fehler, der bei `_apply_ammo()` behoben wurde).
static func _crafted_snapshot() -> Array:
	var out: Array = []
	for w: Dictionary in GameState.WEAPONS:
		if bool(w.get("crafted", false)):
			out.append(w.duplicate(true))
	return out


## Montierte Aufsaetze je Waffe: {weapon_id: {slot: attachment_id}}.
## Wird von `main.gd` ueber `Workbench` von aussen hereingereicht — das
## SaveSystem kennt die Werkbank nicht und soll sie nicht kennen.
## Der Wert kommt aus der statischen Variable `_attachment_source`.
static var _attachment_source: Callable = Callable()
static var _parts_source: Callable = Callable()


## `main.gd` haengt hier die Werkbank ein, damit das Speichern ohne
## Szenenwissen funktioniert (und die Tests es ohne Werkbank aufrufen koennen).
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


## Baut die gespeicherten Kombiwaffen wieder ins Rad. Vorsicht bei doppelten
## IDs: existiert die ID schon (zweimal geladen), wird die Waffe uebersprungen
## statt das Rad mit Duplikaten zu fuellen.
static func _restore_crafted(saved: Variant) -> void:
	if not (saved is Array):
		return
	# Erst alle vorhandenen Kombis entfernen: sonst stapeln sich bei jedem
	# Laden die Waffen desselben Spielstands.
	for i in range(GameState.WEAPONS.size() - 1, -1, -1):
		if bool(GameState.WEAPONS[i].get("crafted", false)):
			GameState.WEAPONS.remove_at(i)
	for entry: Variant in (saved as Array):
		if not (entry is Dictionary):
			continue
		var w: Dictionary = (entry as Dictionary).duplicate(true)
		if String(w.get("id", "")).is_empty():
			continue
		if not GameState.weapon_by_id(String(w["id"])).is_empty():
			continue
		GameState.WEAPONS.append(w)
	if GameState.weapon_index >= GameState.WEAPONS.size():
		GameState.weapon_index = maxi(GameState.WEAPONS.size() - 1, 0)


## Gibt die gespeicherten Aufsaetze und Teile zurueck, damit `main.gd` sie in
## die Werkbank schreiben kann. Bewusst als eigene Abfrage: das SaveSystem
## schreibt den Werkbank-Zustand nicht selbst, es reicht ihn nur durch.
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
