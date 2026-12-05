class_name WeaponDatabase
extends RefCounted
## Liest `data/weapons.json` und haelt alles, was die Werkbank braucht:
## Aufsaetze je Slot, Nahkampfteile mit Rolle (Griff/Kopf), bekannte Kombis.
##
## Bewusst `RefCounted` statt Autoload: die Tests bauen sich ihre Instanz
## selbst, und `Workbench` haelt genau eine. Kein globaler Zustand, der
## zwischen Testlaeufen uebrig bleibt.
##
## Fehlerverhalten: fehlt die Datei oder ist sie kaputt, ist `loaded` false und
## alle Abfragen liefern leere Ergebnisse. Die Werkbank zeigt dann "Daten
## fehlen" statt abzustuerzen — und `test_weapons_datenbank` prueft, dass die
## Datei im Repo liegt und vollstaendig ist.

const DATA_PATH := "res://data/weapons.json"

var loaded: bool = false
var slots: Array[String] = []
var attachments: Array[Dictionary] = []
var parts: Array[Dictionary] = []
var combos: Array[Dictionary] = []
var gunsmith_weapons: Array[String] = []
var rules: Dictionary = {}
var error: String = ""


func load_from(path: String = DATA_PATH) -> bool:
	loaded = false
	error = ""
	attachments.clear()
	parts.clear()
	combos.clear()
	slots.clear()
	gunsmith_weapons.clear()
	rules = {}
	if not FileAccess.file_exists(path):
		error = "Datei fehlt: %s" % path
		return false
	var raw: String = FileAccess.get_file_as_string(path)
	# Kein `JSON.parse_string()`: das schreibt bei kaputten Dateien eine
	# Engine-Fehlermeldung, die GUT als unerwarteten Fehler zaehlt.
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		error = "JSON kaputt in Zeile %d: %s" % [parser.get_error_line(), parser.get_error_message()]
		return false
	var doc: Variant = parser.data
	if not (doc is Dictionary):
		error = "Wurzel ist kein Objekt"
		return false
	var root: Dictionary = doc
	for s: Variant in root.get("attachment_slots", []):
		slots.append(String(s))
	for a: Variant in root.get("attachments", []):
		if a is Dictionary:
			attachments.append(a)
	for p: Variant in root.get("melee_parts", []):
		if p is Dictionary:
			parts.append(p)
	for c: Variant in root.get("known_combos", []):
		if c is Dictionary:
			combos.append(c)
	for w: Variant in root.get("gunsmith_compatible", []):
		gunsmith_weapons.append(String(w))
	var r: Variant = root.get("combo_rules", {})
	if r is Dictionary:
		rules = r
	loaded = true
	return true


# --- Aufsaetze ---------------------------------------------------------------
func attachment(id: String) -> Dictionary:
	for a: Dictionary in attachments:
		if String(a.get("id", "")) == id:
			return a
	return {}


func attachments_for_slot(slot: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a: Dictionary in attachments:
		if String(a.get("slot", "")) == slot:
			out.append(a)
	return out


func slot_of(attachment_id: String) -> String:
	return String(attachment(attachment_id).get("slot", ""))


func can_attach(weapon_id: String, attachment_id: String) -> bool:
	if not gunsmith_weapons.is_empty() and not gunsmith_weapons.has(weapon_id):
		return false
	return not attachment(attachment_id).is_empty()


# --- Nahkampfteile -----------------------------------------------------------
func part(id: String) -> Dictionary:
	for p: Dictionary in parts:
		if String(p.get("id", "")) == id:
			return p
	return {}


func parts_with_role(role: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in parts:
		if String(p.get("role", "")) == role:
			out.append(p)
	return out


## Ist die Kombination zweier Teile erlaubt? Genau ein Griff und ein Kopf.
func can_combine(handle_id: String, head_id: String) -> bool:
	var h: Dictionary = part(handle_id)
	var k: Dictionary = part(head_id)
	if h.is_empty() or k.is_empty():
		return false
	if String(h.get("role", "")) != "handle":
		return false
	return String(k.get("role", "")) == "head"


func known_combo(handle_id: String, head_id: String) -> Dictionary:
	for c: Dictionary in combos:
		if String(c.get("handle", "")) == handle_id and String(c.get("head", "")) == head_id:
			return c
	return {}


## Alle Kombis fuer einen Griff — fuer die Werkbank-Liste.
func combos_for_handle(handle_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in combos:
		if String(c.get("handle", "")) == handle_id:
			out.append(c)
	return out


## Baut die Werte einer Kombiwaffe aus zwei Teilen. `special` kommt aus einer
## bekannten Kombi, sonst "blunt". Das Ergebnis ist ein vollstaendiges
## Waffen-Dictionary im selben Format wie `GameState.WEAPONS`, damit
## `player_controller._melee_hit()` es ohne Sonderfall benutzen kann.
func build_combo(handle_id: String, head_id: String) -> Dictionary:
	if not can_combine(handle_id, head_id):
		return {}
	var h: Dictionary = part(handle_id)
	var k: Dictionary = part(head_id)
	var known: Dictionary = known_combo(handle_id, head_id)
	# Cooldown aus dem Griff, plus Zuschlag: die Kombi ist schwerer als der
	# nackte Griff. Ohne den Zuschlag kam die beste Kombi auf 364 DPS gegen
	# 100 DPS der besten Schusswaffe (gemessen), weil ein Granatkopf als
	# Schlagkopf voll mitgezaehlt hat.
	var cooldown: float = float(rules.get("handle_cooldown", 0.42))
	if float(h.get("damage", 0.0)) < 40.0:
		cooldown = float(rules.get("light_handle_cooldown", 0.36))
	cooldown += float(rules.get("extra_cooldown", 0.0))
	# Der Kopf zaehlt nur anteilig: er bringt Reichweite und Wirkung, nicht
	# seine volle Masse (ein Messer an einem Besen schlaegt nicht wie ein
	# Schlegel).
	var head_factor: float = float(rules.get("head_damage_factor", 1.0))
	var damage: float = float(h.get("damage", 0.0)) + float(k.get("damage", 0.0)) * head_factor
	var reach: float = float(h.get("reach", 1.0)) + float(k.get("reach", 0.0)) * 0.5
	# Einmalwaffen: eine Kombi mit Granate ist ein Schlag, dann ist sie hin.
	var single_use: bool = bool(h.get("single_use", false)) or bool(k.get("single_use", false))
	var dismember: float = maxf(float(h.get("dismember", 0.0)), float(k.get("dismember", 0.0)))
	var name: String = String(known.get("name", ""))
	if name.is_empty():
		name = "%s + %s" % [String(k.get("name", "?")), String(h.get("name", "?"))]
	return {
		"id": String(known.get("id", "combo_%s_%s" % [head_id, handle_id])),
		"name": name,
		"damage": damage,
		"dismember_chance": dismember,
		"ammo": -1,
		"melee": true,
		"cooldown": cooldown,
		"reach": reach,
		"special": String(known.get("special", "blunt")),
		"kind": String(k.get("kind", "blunt")),
		"durability": 1 if single_use else int(rules.get("durability_hits", 40)),
		"single_use": single_use,
		"combo_of": [handle_id, head_id],
		"crafted": true,
	}
