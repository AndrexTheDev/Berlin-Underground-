class_name Workbench
extends Node
## Die Werkbank im Unterschlupf: Aufsaetze montieren und Nahkampfwaffen bauen.
##
## Zwei getrennte Auftraege in einem Geraet, wie es das Vorbild tut:
##  * **Gunsmith**: je Schusswaffe ein Dictionary `slot -> attachment_id`.
##    Der Aufsatz aendert die Endwerte ueber `WeaponStats.apply()`, die
##    Basiswerte in `GameState.WEAPONS` bleiben unberuehrt.
##  * **Kombi**: zwei Nahkampfteile (Griff + Kopf) werden zu einer neuen
##    Waffe. Die Kombi landet als eigene Waffe in `GameState.WEAPONS`, damit
##    sie im Rad auftaucht und sich normal benutzen laesst.
##
## Kosten: Aufsaetze kosten Geld (`craft_cost` in der JSON), Kombis kosten
## nichts ausser den Teilen. Beides wird gegen `GameState.money` gebucht —
## damit haengt die Werkbank am vorhandenen Wirtschaftssystem statt an einem
## zweiten, eigenen Zaehler.
##
## Bewusst ein Node ohne Szene: die Tests haengen ihn an einen Dummy und
## rufen die Methoden direkt auf. `main.gd` baut die Werkbank ins Safehouse
## und ruft `open_for(player)`.

signal opened()
signal closed()
signal attachment_mounted(weapon_id: String, slot: String, attachment_id: String)
signal attachment_removed(weapon_id: String, slot: String)
signal combo_crafted(weapon: Dictionary)
signal failed(reason: String)

const COMBO_PREFIX := "combo_"

var database: WeaponDatabase = null
## Montierte Aufsaetze: {weapon_id: {slot: attachment_id}}.
var mounted: Dictionary = {}
## Verbrauchte Nahkampfteile: {part_id: count}. Ein Teil verschwindet beim
## Kombinieren aus dem Lager — es steckt dann in der Waffe.
var parts_in_stock: Dictionary = {}
var is_open: bool = false
var user: Node3D = null


func _init() -> void:
	database = WeaponDatabase.new()
	database.load_from()
	reset()


## Lager und Montage auf Startzustand. Jedes Nahkampfteil ist einmal da —
## ohne Inventar-System waere "unendlich Teile" die einzige Alternative, und
## dann waere die Werkbank ein Cheat-Menue.
func reset() -> void:
	mounted.clear()
	_base_cache.clear()
	parts_in_stock.clear()
	is_open = false
	user = null
	for p: Dictionary in database.parts:
		parts_in_stock[String(p.get("id", ""))] = 1


func open_for(player: Node3D) -> void:
	user = player
	is_open = true
	opened.emit()


func close() -> void:
	is_open = false
	user = null
	closed.emit()


# --- Gunsmith ---------------------------------------------------------------
func is_gunsmith_weapon(weapon_id: String) -> bool:
	return database.gunsmith_weapons.has(weapon_id)


## Kann der Aufsatz an diese Waffe? Prueft Waffentyp und Slot.
func can_mount(weapon_id: String, attachment_id: String) -> bool:
	if not is_gunsmith_weapon(weapon_id):
		return false
	if database.attachment(attachment_id).is_empty():
		return false
	return not _slot_taken(weapon_id, String(database.slot_of(attachment_id)))


func _slot_taken(weapon_id: String, slot: String) -> bool:
	var table: Dictionary = mounted.get(weapon_id, {})
	return table.has(slot)


## Montiert gegen Geld. Ein bereits belegter Slot wird zuerst abgenommen —
## der alte Aufsatz wandert zurueck ins Lager (er wird nicht verkauft).
func mount(weapon_id: String, attachment_id: String) -> bool:
	if not is_gunsmith_weapon(weapon_id):
		failed.emit("Waffe nicht werkbankfaehig: %s" % weapon_id)
		return false
	# Basiswerte merken, BEVOR der erste Aufsatz etwas veraendert. Ohne das
	# rechnet `remove()` gegen die bereits modifizierten Werte: gemessen blieb
	# nach Abnehmen des Daempfers 32 statt 36 Schaden stehen (-2 wurden
	# zweimal abgezogen, weil `_apply_to_game_state()` die schon geaenderte
	# Waffe als neue Basis nahm).
	_remember_base(weapon_id)
	var entry: Dictionary = database.attachment(attachment_id)
	if entry.is_empty():
		failed.emit("Unbekannter Aufsatz: %s" % attachment_id)
		return false
	var slot: String = String(entry.get("slot", ""))
	if _slot_taken(weapon_id, slot):
		remove(weapon_id, slot)
	var cost: int = int(entry.get("craft_cost", 0))
	if GameState.money < cost:
		failed.emit("Zu wenig Geld: %d von %d EUR" % [GameState.money, cost])
		return false
	GameState.add_money(-cost)
	var table: Dictionary = mounted.get(weapon_id, {})
	table[slot] = attachment_id
	mounted[weapon_id] = table
	_apply_to_game_state(weapon_id)
	attachment_mounted.emit(weapon_id, slot, attachment_id)
	return true


func remove(weapon_id: String, slot: String) -> bool:
	var table: Dictionary = mounted.get(weapon_id, {})
	if not table.has(slot):
		return false
	table.erase(slot)
	mounted[weapon_id] = table
	_apply_to_game_state(weapon_id)
	attachment_removed.emit(weapon_id, slot)
	return true


## Basiswerte je Waffe, unveraendert vom ersten Montieren an.
var _base_cache: Dictionary = {}


func _remember_base(weapon_id: String) -> void:
	if _base_cache.has(weapon_id):
		return
	var w: Dictionary = GameState.weapon_by_id(weapon_id)
	if w.is_empty():
		return
	_base_cache[weapon_id] = WeaponStats.base_of(w)


## Die montierten Aufsaetze als Daten-Liste, wie `WeaponStats.apply()` sie
## erwartet.
func attachment_data(weapon_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var table: Dictionary = mounted.get(weapon_id, {})
	for slot: String in database.slots:
		if not table.has(slot):
			continue
		var entry: Dictionary = database.attachment(String(table[slot]))
		if not entry.is_empty():
			out.append(entry)
	return out


## Endwerte einer Waffe inklusive montierter Aufsaetze.
func effective_stats(weapon_id: String) -> Dictionary:
	var base: Dictionary = _base_cache.get(weapon_id, GameState.weapon_by_id(weapon_id))
	if base.is_empty():
		return {}
	return WeaponStats.apply(base, attachment_data(weapon_id))


## Schreibt die gerechneten Werte in `GameState.WEAPONS`. Bewusst nur die
## Felder, die ein Aufsatz aendern darf: Basis bleibt Basis, und `remove()`
## rechnet danach wieder die Originalwerte.
func _apply_to_game_state(weapon_id: String) -> void:
	var base: Dictionary = _base_cache.get(weapon_id, GameState.weapon_by_id(weapon_id))
	if base.is_empty():
		return
	var stats: Dictionary = WeaponStats.apply(base, attachment_data(weapon_id))
	GameState.update_weapon(weapon_id, {
		"damage": float(stats["damage"]),
		"cooldown": float(stats["cooldown"]),
		"recoil": float(stats["recoil"]),
		"spread_deg": float(stats["spread_deg"]),
		"handling": float(stats["handling"]),
		"noise_radius": float(stats["noise_radius"]),
		"ads_fov_scale": float(stats["ads_fov_scale"]),
	})


# --- Kombiwaffen ------------------------------------------------------------
func has_part(part_id: String) -> bool:
	return int(parts_in_stock.get(part_id, 0)) > 0


func stock_of(part_id: String) -> int:
	return int(parts_in_stock.get(part_id, 0))


## Baut eine Kombiwaffe. Verlangt beide Teile im Lager; danach sind sie weg.
func craft_combo(handle_id: String, head_id: String) -> Dictionary:
	if not database.can_combine(handle_id, head_id):
		failed.emit("Nicht kombinierbar: %s + %s" % [handle_id, head_id])
		return {}
	if not has_part(handle_id) or not has_part(head_id):
		failed.emit("Teil fehlt im Lager")
		return {}
	var weapon: Dictionary = database.build_combo(handle_id, head_id)
	if weapon.is_empty():
		failed.emit("Kombi konnte nicht gebaut werden")
		return {}
	# Eindeutige ID: dieselbe Kombi zweimal gebaut muss zwei Waffen ergeben,
	# sonst ueberschreibt die zweite die erste im Waffenrad.
	var base_id: String = String(weapon["id"])
	var unique: String = base_id
	var n: int = 2
	while not GameState.weapon_by_id(unique).is_empty():
		unique = "%s_%d" % [base_id, n]
		n += 1
	weapon["id"] = unique
	parts_in_stock[handle_id] = int(parts_in_stock.get(handle_id, 0)) - 1
	parts_in_stock[head_id] = int(parts_in_stock.get(head_id, 0)) - 1
	GameState.add_weapon(weapon)
	combo_crafted.emit(weapon)
	return weapon


## Alle baubaren Kombis fuer die Anzeige: {name, handle, head, ok, reason}.
func craftable_combos() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in database.combos:
		var h: String = String(c.get("handle", ""))
		var k: String = String(c.get("head", ""))
		var ok: bool = has_part(h) and has_part(k)
		out.append({
			"name": String(c.get("name", "")),
			"handle": h, "head": k,
			"ok": ok,
			"reason": "" if ok else "Teil fehlt",
			"special": String(c.get("special", "")),
		})
	return out


## Nach einem Ladevorgang: montierte Aufsaetze stehen im Spielstand.
func restore_mounted(table: Dictionary) -> void:
	mounted.clear()
	for weapon_id: Variant in table.keys():
		var slots: Variant = table[weapon_id]
		if slots is Dictionary:
			mounted[String(weapon_id)] = (slots as Dictionary).duplicate()
	for weapon_id: Variant in mounted.keys():
		_apply_to_game_state(String(weapon_id))
