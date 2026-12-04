extends Node
## GameState — globaler Spielzustand (Geld, Fahndungslevel, Waffen, Missionen).
##
## Autoload. Bewusst schlank gehalten: keine Nodes als Kinder, nur Daten und
## Signale, damit Headless-Tests ihn ohne Szenenbaum nutzen können.

signal wanted_level_changed(level: int)
signal money_changed(amount: int)
signal weapon_changed(index: int, weapon: Dictionary)
signal mission_state_changed(mission_id: String, state: String)
signal player_died

const WANTED_MAX := 5

## Waffenrad-Reihenfolge — Fäuste zuerst, damit Nahkampf-Dismemberment immer erreichbar bleibt.
## Die Feuerrate (`cooldown`) stand frueher als Literal in
## `player_controller._fire()` (0.28 / 0.09 / 0.85 s) und damit getrennt von
## den Schadenswerten hier. Gemessen im echten Spiel: Machete 131 DPS,
## Pistole 39, Schrotflinte 34, SMG 85 — die beste Schusswaffe war ein Messer.
## Die Feuerraten stehen jetzt in denselben Daten, und die Schadenswerte sind
## so gewaehlt, dass alle drei Schusswaffen in derselben Groessenordnung
## landen (92-100 DPS) und den Nahkampf knapp schlagen, ohne ihn sinnlos zu
## machen. `test_schusswaffen_sind_staerker_als_der_nahkampf` haelt das fest.
var WEAPONS: Array[Dictionary] = [
	{"id": "fists", "name": "Fäuste", "damage": 12.0, "dismember_chance": 0.0, "ammo": -1, "melee": true, "cooldown": 0.42},
	{"id": "machete", "name": "Machete", "damage": 55.0, "dismember_chance": 0.85, "ammo": -1, "melee": true, "cooldown": 0.42},
	{"id": "shovel", "name": "Schaufel", "damage": 45.0, "dismember_chance": 0.6, "ammo": -1, "melee": true, "cooldown": 0.42},
	{"id": "pistol", "name": "Pistole", "damage": 36.0, "dismember_chance": 0.15, "ammo": 96, "melee": false, "cooldown": 0.36},
	{"id": "shotgun", "name": "Schrotflinte", "damage": 85.0, "dismember_chance": 0.9, "ammo": 32, "melee": false, "cooldown": 0.85},
	{"id": "smg", "name": "SMG", "damage": 13.0, "dismember_chance": 0.12, "ammo": 180, "melee": false, "cooldown": 0.13},
	{"id": "grenade", "name": "Granate", "damage": 140.0, "dismember_chance": 1.0, "ammo": 4, "melee": false, "cooldown": 1.2},
]

## Munition beim Spielstart je Waffe. EINE Quelle: `reset_session()` baut
## daraus die Waffenliste neu auf, und `SaveSystem` schreibt beim Laden nur
## den Munitionswert je ID zurueck (Schaden/Feuerrate bleiben Code-Werte).
const START_AMMO := {
	"fists": -1, "machete": -1, "shovel": -1,
	"pistol": 96, "shotgun": 32, "smg": 180, "grenade": 4,
}

var money: int = 750
var wanted_level: int = 0
var weapon_index: int = 0
var wanted_decay_timer: float = 0.0
var missions: Dictionary = {}
var game_time: float = 0.0

## Signale, die die Welt pro Frame/Runde an den HUD-Rest weiterreicht.
var _wanted_timer_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)


func _process(delta: float) -> void:
	game_time += delta
	if _wanted_timer_active and wanted_level > 0:
		wanted_decay_timer -= delta
		if wanted_decay_timer <= 0.0:
			set_wanted(maxi(wanted_level - 1, 0))
			# Cooldown wächst mit jedem Stern, den man verloren hat: Flucht bleibt teuer.
			wanted_decay_timer = 22.0 + float(wanted_level) * 6.0


func set_wanted(level: int) -> void:
	var clamped: int = clampi(level, 0, WANTED_MAX)
	if clamped == wanted_level:
		return
	wanted_level = clamped
	_wanted_timer_active = clamped > 0
	wanted_decay_timer = 22.0 + float(clamped) * 6.0
	wanted_level_changed.emit(wanted_level)


func escalate_wanted(amount: int = 1) -> void:
	set_wanted(wanted_level + amount)


func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)


func try_spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	money_changed.emit(money)
	return true


func current_weapon() -> Dictionary:
	return WEAPONS[weapon_index]


func select_weapon(index: int) -> void:
	var wrapped: int = posmod(index, WEAPONS.size())
	if wrapped == weapon_index:
		return
	weapon_index = wrapped
	weapon_changed.emit(weapon_index, current_weapon())


func cycle_weapon(direction: int) -> void:
	select_weapon(weapon_index + direction)


func consume_ammo(weapon_id: String, amount: int = 1) -> bool:
	for i in WEAPONS.size():
		var w: Dictionary = WEAPONS[i]
		if w["id"] != weapon_id:
			continue
		if int(w["ammo"]) < 0:
			return true
		if int(w["ammo"]) < amount:
			return false
		WEAPONS[i] = w.duplicate()
		WEAPONS[i]["ammo"] = int(w["ammo"]) - amount
		return true
	return false


func add_ammo(weapon_id: String, amount: int) -> void:
	for i in WEAPONS.size():
		var w: Dictionary = WEAPONS[i]
		if w["id"] != weapon_id:
			continue
		if int(w["ammo"]) < 0:
			return
		WEAPONS[i] = w.duplicate()
		WEAPONS[i]["ammo"] = int(w["ammo"]) + amount


func set_mission_state(mission_id: String, state: String) -> void:
	missions[mission_id] = state
	mission_state_changed.emit(mission_id, state)


func reset_session() -> void:
	money = 750
	wanted_level = 0
	weapon_index = 0
	wanted_decay_timer = 0.0
	missions.clear()
	game_time = 0.0
	_wanted_timer_active = false
	# Waffen-Munition zurücksetzen. `WEAPONS` ist eine `const`-Liste von
	# Dictionaries — die Dictionaries selbst sind veraenderlich, ein Reset
	# muss sie also neu aufbauen. Vorher standen hier Indizes (3/4/5/6 mit
	# 96/32/180/4); wurde eine Waffe verschoben, setzte der Reset die Munition
	# der falschen Waffe. Jetzt ueber die ID aus den Startwerten unten.
	reset_weapons()
	wanted_level_changed.emit(0)
	money_changed.emit(money)


## Setzt alle Waffen auf ihren Startzustand (Munition aus `START_AMMO`).
## `WEAPONS` ist `const`, die Dictionaries darin sind es nicht — deshalb
## werden sie hier neu aufgebaut statt in `reset_session()` einzeln gesetzt.
func reset_weapons() -> void:
	for i in WEAPONS.size():
		var w: Dictionary = WEAPONS[i]
		var id: String = String(w.get("id", ""))
		if START_AMMO.has(id):
			w["ammo"] = int(START_AMMO[id])
