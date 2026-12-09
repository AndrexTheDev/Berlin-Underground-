extends Node
## GameState — globaler Spielzustand (Geld, Fahndungslevel, Waffen, Missionen).
##
## Autoload. Bewusst schlank gehalten: keine Nodes als Kinder, nur Daten und
## Signale, damit Headless-Tests ihn ohne Szenenbaum nutzen können.

signal wanted_level_changed(level: int)
signal money_changed(amount: int)
signal weapon_changed(index: int, weapon: Dictionary)
signal offhand_weapon_changed(index: int, weapon: Dictionary)
signal mission_state_changed(mission_id: String, state: String)
signal player_died
signal rpg_state_changed
signal faction_changed(faction_id: String, value: float)
signal subtitle_spoken(speaker: String, translation: String, mood: String, duration: float, world_pos: Vector3)

const WANTED_MAX := 5

var WEAPONS: Array[Dictionary] = [
	{"id": "fists", "name": "Fäuste", "damage": 12.0, "dismember_chance": 0.0, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.42, "noise_radius": 6.0},
	{"id": "machete", "name": "Machete", "damage": 55.0, "dismember_chance": 0.85, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.42, "noise_radius": 8.0},
	{"id": "shovel", "name": "Schaufel", "damage": 45.0, "dismember_chance": 0.6, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.42, "noise_radius": 8.0},
	{"id": "pistol", "name": "Pistole", "damage": 36.0, "dismember_chance": 0.15, "ammo": 96, "loaded": 12, "magazine": 12, "melee": false, "cooldown": 0.36},
	{"id": "shotgun", "name": "Schrotflinte", "damage": 85.0, "dismember_chance": 0.9, "ammo": 32, "loaded": 6, "magazine": 6, "melee": false, "cooldown": 0.85},
	{"id": "smg", "name": "SMG", "damage": 13.0, "dismember_chance": 0.12, "ammo": 180, "loaded": 30, "magazine": 30, "melee": false, "cooldown": 0.13},
	{"id": "grenade", "name": "Granate", "damage": 140.0, "dismember_chance": 1.0, "ammo": 4, "loaded": 1, "magazine": 1, "melee": false, "cooldown": 1.2},
	{"id": "bottle", "name": "Bierflasche", "damage": 24.0, "dismember_chance": 0.25, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.34, "reach": 1.45, "noise_radius": 8.0},
	{"id": "pipe", "name": "Eisenrohr", "damage": 38.0, "dismember_chance": 0.30, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.45, "reach": 1.85, "noise_radius": 10.0},
	{
		"id": "lasso", "name": "Lasso (Seil)", "damage": 2.0, "dismember_chance": 0.0,
		"ammo": -1, "loaded": -1, "magazine": -1, "melee": true,
		"cooldown": 0.45, "reach": 1.8, "noise_radius": 4.0, "special": "lasso",
	},
	{
		"id": "sandbox_tool", "name": "Physik-Toolgun (GMod)", "damage": 0.0, "dismember_chance": 0.0,
		"ammo": -1, "loaded": -1, "magazine": -1, "melee": true,
		"cooldown": 0.18, "reach": 26.0, "noise_radius": 2.0, "special": "toolgun",
	},
]

const SHOP_WEAPONS := {
	"knife": {
		"id": "knife", "name": "Kampfmesser", "damage": 48.0, "dismember_chance": 0.65,
		"ammo": -1, "loaded": -1, "magazine": -1, "melee": true,
		"cooldown": 0.28, "reach": 1.5, "noise_radius": 4.0, "price": 180,
	},
	"rifle": {
		"id": "rifle", "name": "Sturmgewehr", "damage": 22.0, "dismember_chance": 0.25,
		"ammo": 150, "loaded": 30, "magazine": 30, "melee": false,
		"cooldown": 0.12, "price": 620,
	},
	"sniper": {
		"id": "sniper", "name": "Scharfschützengewehr", "damage": 120.0, "dismember_chance": 0.80,
		"ammo": 25, "loaded": 5, "magazine": 5, "melee": false,
		"cooldown": 1.05, "price": 950,
	},
	"launcher": {
		"id": "launcher", "name": "Raketenwerfer", "damage": 220.0, "dismember_chance": 1.0,
		"ammo": 6, "loaded": 1, "magazine": 1, "melee": false,
		"cooldown": 1.45, "price": 1400,
	},
}

const START_AMMO := {
	"fists": -1, "machete": -1, "shovel": -1,
	"pistol": 96, "shotgun": 32, "smg": 180, "grenade": 4,
	"bottle": -1, "pipe": -1, "lasso": -1, "sandbox_tool": -1,
}

const START_LOADED := {
	"fists": -1, "machete": -1, "shovel": -1,
	"pistol": 12, "shotgun": 6, "smg": 30, "grenade": 1,
	"bottle": -1, "pipe": -1, "lasso": -1, "sandbox_tool": -1,
}

var money: int = 750
var wanted_level: int = 0
var weapon_index: int = 0
var offhand_weapon_index: int = -1
var wanted_decay_timer: float = 0.0
var missions: Dictionary = {}
var active_mission_stage: Dictionary = {}
var game_time: float = 0.0

var factions: FactionSystem = null
var inventory: ContrabandInventory = null
var fence_sys: FenceSystem = null
var wardrobe: WardrobeSystem = null
var heat: HeatTracker = null
var body_status: BodyStatusSystem = null
var safehouses: SafehouseSystem = null
var side_contracts: SideContractsSystem = null
var loot_inventory: LootGridInventory = null
var stash_inventory: LootGridInventory = null
var workbench_ref: Node = null
var weapon_tiers: Dictionary = {}
var container_states: Dictionary = {}
var vehicle_trunks: Dictionary = {}
var stats: Dictionary = {
	"missions_completed": 0,
	"enemies_defeated": 0,
	"vehicles_stolen": 0,
	"vehicles_repaired": 0,
	"containers_looted": 0,
	"items_disassembled": 0,
	"transit_stops_ridden": 0,
	"sandbox_spawns": 0,
	"cash_earned_total": 0,
}

var _wanted_timer_active: bool = false
var _base_weapons: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _base_weapons.is_empty():
		for w: Dictionary in WEAPONS:
			_base_weapons.append(w.duplicate(true))
	ensure_rpg_systems()
	set_process(true)


func ensure_rpg_systems() -> void:
	if factions == null:
		factions = FactionSystem.new()
	if inventory == null:
		inventory = ContrabandInventory.new()
	if fence_sys == null:
		fence_sys = FenceSystem.new()
	if wardrobe == null:
		wardrobe = WardrobeSystem.new()
	if heat == null:
		heat = HeatTracker.new()
	if body_status == null:
		body_status = BodyStatusSystem.new()
	if safehouses == null:
		safehouses = SafehouseSystem.new()
	if side_contracts == null:
		side_contracts = SideContractsSystem.new()
	if loot_inventory == null:
		loot_inventory = LootGridInventory.new()
		loot_inventory.name = "PlayerLootGrid"
		add_child(loot_inventory)
		loot_inventory.setup("PlayerLoot", 5, 4, LootGridInventory.BASE_WEIGHT_KG)
	if stash_inventory == null:
		stash_inventory = LootGridInventory.new()
		stash_inventory.name = "SafehouseStashGrid"
		add_child(stash_inventory)
		stash_inventory.setup("SafehouseStash", 10, 8, 120.0)


func _process(delta: float) -> void:
	game_time += delta
	if fence_sys != null:
		fence_sys.tick_market(game_time)
	if _wanted_timer_active and wanted_level > 0:
		wanted_decay_timer -= delta
		if wanted_decay_timer <= 0.0:
			set_wanted(maxi(wanted_level - 1, 0))
			wanted_decay_timer = 22.0 + float(wanted_level) * 6.0


func set_wanted(level: int) -> void:
	var clamped: int = clampi(level, 0, WANTED_MAX)
	if clamped == wanted_level:
		return
	var raised: bool = clamped > wanted_level
	wanted_level = clamped
	_wanted_timer_active = clamped > 0
	wanted_decay_timer = 22.0 + float(clamped) * 6.0
	wanted_level_changed.emit(wanted_level)
	if raised and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var ad: Node = tree.root.get_node_or_null("AudioDirector")
			if ad != null and ad.has_method("play_ui"):
				ad.call("play_ui", &"wanted_up", 0.48)


func escalate_wanted(amount: int = 1) -> void:
	set_wanted(wanted_level + amount)


func add_money(amount: int) -> void:
	# Klemmen auf 0. Heute pruefen beide Aufrufer (`workbench.gd:113`,
	# `main.gd:457`) vorher `money < cost`, das Konto kann also nicht negativ
	# werden. Der Klemmer ist die Absicherung fuer den naechsten Aufrufer, der
	# das nicht tut: eine negative Zahl im HUD ist ein Zustand, den die
	# Spielmechanik nirgends vorsieht.
	money = maxi(0, money + amount)
	if amount > 0:
		record_stat("cash_earned_total", amount)
	money_changed.emit(money)


func record_stat(key: String, amount: int = 1) -> void:
	if amount <= 0 or key.is_empty():
		return
	stats[key] = int(stats.get(key, 0)) + amount


func underworld_rank() -> Dictionary:
	var score: int = (
		int(stats.get("missions_completed", 0)) * 250
		+ int(stats.get("enemies_defeated", 0)) * 20
		+ int(stats.get("vehicles_stolen", 0)) * 30
		+ int(stats.get("vehicles_repaired", 0)) * 25
		+ int(stats.get("containers_looted", 0)) * 20
		+ int(stats.get("items_disassembled", 0)) * 15
		+ int(stats.get("transit_stops_ridden", 0)) * 10
		+ int(int(stats.get("cash_earned_total", 0)) / 100) * 5
		+ (safehouses.owned_ids.size() * 150 if safehouses != null else 0)
	)
	var tiers: Array = [
		[0, "Kiez-Neuling"],
		[200, "Strassenlaeufer"],
		[550, "Kiez-Kurier"],
		[1100, "Schatten-Makler"],
		[1900, "Syndikat-Boss"],
		[3000, "Berlin-Legende"],
	]
	var title: String = "Kiez-Neuling"
	var level: int = 1
	var next_title: String = "Strassenlaeufer"
	var next_score: int = 200
	for i in tiers.size():
		var t: Array = tiers[i]
		if score >= int(t[0]):
			title = String(t[1])
			level = i + 1
			if i + 1 < tiers.size():
				next_score = int((tiers[i + 1] as Array)[0])
				next_title = String((tiers[i + 1] as Array)[1])
			else:
				next_score = score
				next_title = "Maximalrang"
	return {
		"title": title,
		"level": level,
		"score": score,
		"next_title": next_title,
		"next_score": next_score,
	}


func try_spend(amount: int) -> bool:
	# `amount <= 0` ablehnen. Ohne diese Zeile wirkt ein negativer Betrag als
	# Einzahlung: `try_spend(-500)` bei 100 EUR ergab 600 EUR. Der heutige
	# einzige Aufrufer (`gang_system.gd:86`) uebergibt eine positive Konstante,
	# der Fehler war also latent — aber er sitzt an einer oeffentlichen API,
	# und jede kuenftige Aufrufstelle mit ungeprueftem Delta waere eine
	# Geldquelle.
	if amount <= 0:
		return false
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


func current_offhand_weapon() -> Dictionary:
	if offhand_weapon_index < 0 or offhand_weapon_index >= WEAPONS.size():
		return {}
	return WEAPONS[offhand_weapon_index]


func select_offhand_weapon(index: int) -> void:
	var target: int = -1 if index < 0 else posmod(index, WEAPONS.size())
	if target == offhand_weapon_index:
		return
	offhand_weapon_index = target
	offhand_weapon_changed.emit(offhand_weapon_index, current_offhand_weapon())


func cycle_offhand_weapon(direction: int = 1) -> void:
	# Zyklus: -1 (aus) -> 0 -> 1 -> ... -> size-1 -> -1
	var total: int = WEAPONS.size() + 1
	var shifted: int = posmod((offhand_weapon_index + 1) + direction, total)
	select_offhand_weapon(shifted - 1)


func set_dual_combo(right_id: String, left_id: String) -> bool:
	var ri: int = weapon_index_of(right_id)
	if ri < 0:
		return false
	select_weapon(ri)
	if left_id.is_empty():
		select_offhand_weapon(-1)
		return true
	var li: int = weapon_index_of(left_id)
	if li < 0:
		return false
	select_offhand_weapon(li)
	return true


func reload_offhand() -> bool:
	var w: Dictionary = current_offhand_weapon()
	if w.is_empty() or bool(w.get("melee", false)):
		return false
	var loaded: int = int(w.get("loaded", 0))
	var capacity: int = int(w.get("magazine", -1))
	if capacity <= 0 or loaded >= capacity or int(w.get("ammo", 0)) <= 0:
		return false
	return _refill_magazine(offhand_weapon_index)


func unlock_shop_weapon(weapon_id: String) -> Dictionary:
	if not SHOP_WEAPONS.has(weapon_id):
		return {"ok": false, "reason": "Unbekannte Waffe"}
	var tpl: Dictionary = (SHOP_WEAPONS[weapon_id] as Dictionary).duplicate(true)
	var price: int = int(tpl.get("price", 300))
	var existing: Dictionary = weapon_by_id(weapon_id)
	if not existing.is_empty():
		var mag: int = int(tpl.get("magazine", -1))
		if mag <= 0:
			return {"ok": false, "reason": "Bereits im Besitz"}
		var ammo_cost: int = maxi(int(price / 6), 35)
		if not try_spend(ammo_cost):
			return {"ok": false, "reason": "Zu wenig EUR (%d EUR)" % ammo_cost}
		add_ammo(weapon_id, mag * 2)
		rpg_state_changed.emit()
		return {"ok": true, "reason": "+%d Schuss fuer %s" % [mag * 2, String(tpl["name"])]}
	if not try_spend(price):
		return {"ok": false, "reason": "Zu wenig EUR (%d EUR)" % price}
	tpl.erase("price")
	tpl["purchased"] = true
	WEAPONS.append(tpl)
	weapon_changed.emit(weapon_index, current_weapon())
	rpg_state_changed.emit()
	return {"ok": true, "reason": "%s gekauft!" % String(tpl["name"])}


## Waffe nach ID suchen. Die Werkbank und `WeaponStats` arbeiten ueber IDs,
## nicht ueber Radindizes — der Index verschiebt sich, sobald eine gebaute
## Kombiwaffe dazukommt.
## Basiswerte der Startwaffen — unveraenderlich, aus dem Code. `WEAPONS` hinein-
## geschriebene Aufsatzwerte duerfen diese Quelle nie ersetzen: `reset_session()`
## stellt daraus wieder her, sonst schleppt eine Sitzung den Daempfer der
## vorigen mit (im Test gemessen: Pistole startete mit 0 m Laerm und 34 statt
## 36 Schaden, weil ein frueherer Test einen Aufsatz montiert hatte).
const WEAPON_STATS_BASE := {
	"fists": {"damage": 12.0, "cooldown": 0.42, "noise_radius": 6.0},
	"machete": {"damage": 55.0, "cooldown": 0.42, "noise_radius": 8.0},
	"shovel": {"damage": 45.0, "cooldown": 0.42, "noise_radius": 8.0},
	"pistol": {"damage": 36.0, "cooldown": 0.36},
	"shotgun": {"damage": 85.0, "cooldown": 0.85},
	"smg": {"damage": 13.0, "cooldown": 0.13},
	"grenade": {"damage": 140.0, "cooldown": 1.20},
	"bottle": {"damage": 24.0, "cooldown": 0.34, "noise_radius": 8.0},
	"pipe": {"damage": 38.0, "cooldown": 0.45, "noise_radius": 10.0},
}


## Tageszeit als 0..1: 0 = Mitternacht, 0.5 = Mittag. `game_time` laeuft in
## Sekunden; ein Spieltag dauert `DAY_LENGTH`.
const DAY_LENGTH := 96.0 * 60.0


## Wie "Nacht" ist es gerade? 0 = heller Tag, 1 = volle Nacht.
## Grundlage fuer Atmosphaere und Strassenbeleuchtung: der Wert steuert Nebel,
## Lichtfarbe und Glow, deshalb muss er aus `game_time` kommen und nicht aus
## der echten Uhr — sonst waere die Beleuchtung nicht mit dem Spielstand
## reproduzierbar.
func night_factor() -> float:
	var tageszeit: float = fposmod(game_time, DAY_LENGTH) / DAY_LENGTH
	# 0.00 Nacht, 0.25 Sonnenaufgang, 0.50 Mittag, 0.75 Sonnenuntergang.
	# Nacht zwischen 20:00 und 05:00, Daemmerung als weicher Uebergang.
	if tageszeit < 0.20 or tageszeit > 0.83:
		return 1.0
	if tageszeit < 0.27:
		return 1.0 - (tageszeit - 0.20) / 0.07
	if tageszeit > 0.76:
		return (tageszeit - 0.76) / 0.07
	return 0.0


## Sonnenhoehe in Grad (grob: -18..+60), abgeleitet aus der Tageszeit. Wird
## fuer `Atmosphere.apply()` gebraucht und ist bewusst eine Naeherung — eine
## echte Ephemeridenrechnung waere fuer eine Stadt ohne Schattenwurf zu viel.
func sun_elevation() -> float:
	var tageszeit: float = fposmod(game_time, DAY_LENGTH) / DAY_LENGTH
	return sin((tageszeit - 0.25) * TAU) * 40.0


## Laerm eines Schusses in Metern (Radius, in dem die Polizei ihn hoert).
## Code-Wert statt Datenfeld: `WeaponStats` muss den Basiswert kennen, ohne ihn
## aus der Live-Waffe lesen zu muessen — sonst wird ein einmal montierter
## Schalldaempfer zum Dauerzustand, auch nach Abnehmen oder Neustart.
const DEFAULT_NOISE_RADIUS := 60.0


func weapon_by_id(weapon_id: String) -> Dictionary:
	for w: Dictionary in WEAPONS:
		if String(w.get("id", "")) == weapon_id:
			return w
	return {}


func weapon_index_of(weapon_id: String) -> int:
	for i in WEAPONS.size():
		if String(WEAPONS[i].get("id", "")) == weapon_id:
			return i
	return -1


## Ueberschreibt einzelne Felder einer Waffe (Aufsatzkosten, Werkbank).
## `id`, `name` und `melee` bleiben unangetastet: sonst koennte ein Aufsatz
## die Waffe aus dem Waffenrad werfen.
func update_weapon(weapon_id: String, fields: Dictionary) -> bool:
	var i: int = weapon_index_of(weapon_id)
	if i == -1:
		return false
	if not WEAPONS[i].has("base_snapshot"):
		# Basiswerte einfrieren, bevor der erste Aufsatz sie veraendert. Ohne
		# diesen Schnappschuss rechnet ein zweiter Aufsatz gegen die bereits
		# modifizierte Waffe, und Abnehmen stellt nicht die Originalwerte her.
		var snap: Dictionary = {}
		for field: String in ["damage", "cooldown", "recoil", "spread_deg",
				"handling", "ads_fov_scale", "noise_radius", "ammo_capacity"]:
			if WEAPONS[i].has(field):
				snap[field] = WEAPONS[i][field]
		if not snap.is_empty():
			WEAPONS[i]["base_snapshot"] = snap
	for key: Variant in fields.keys():
		var field: String = String(key)
		if field in ["id", "name", "melee", "base_snapshot"]:
			continue
		WEAPONS[i][field] = fields[key]
	if i == weapon_index:
		weapon_changed.emit(weapon_index, current_weapon())
	return true


## Haengt eine neue Waffe ans Rad (Werkbank-Kombi). Vorhandene Waffen bleiben
## an ihrem Platz, damit sich die Radpositionen nicht verschieben.
func add_weapon(weapon: Dictionary) -> bool:
	if weapon.is_empty() or not weapon.has("id"):
		return false
	if not weapon_by_id(String(weapon["id"])).is_empty():
		return false
	WEAPONS.append(weapon.duplicate(true))
	weapon_changed.emit(weapon_index, current_weapon())
	return true


func remove_weapon(weapon_id: String) -> bool:
	var i: int = weapon_index_of(weapon_id)
	if i == -1:
		return false
	# Die Startwaffen und die Faeuste bleiben: ohne sie waere das Rad leer
	# und `current_weapon()` wuerde auf einen toten Index zeigen.
	if not bool(WEAPONS[i].get("crafted", false)):
		return false
	WEAPONS.remove_at(i)
	if weapon_index >= WEAPONS.size():
		weapon_index = maxi(WEAPONS.size() - 1, 0)
	weapon_changed.emit(weapon_index, current_weapon())
	return true


## Verbraucht Munition. Leeres Magazin wird automatisch nachgeladen, solange
## Vorrat da ist — der Spieler muss nicht nachladen, um schiessen zu koennen,
## aber `reload()` laesst ihn frueher nachladen (Taktik).
func consume_ammo(weapon_id: String, amount: int = 1) -> bool:
	for i in WEAPONS.size():
		var w: Dictionary = WEAPONS[i]
		if w["id"] != weapon_id:
			continue
		if int(w["ammo"]) < 0:
			return true          # Nahkampf: keine Munition
		if int(w.get("loaded", 0)) < amount:
			# Magazin leer oder zu klein fuer den Schuss: nachladen versuchen.
			if not _refill_magazine(i):
				return false
		var magazine: int = int(WEAPONS[i].get("loaded", 0))
		if magazine < amount:
			return false
		WEAPONS[i] = WEAPONS[i].duplicate()
		WEAPONS[i]["loaded"] = magazine - amount
		WEAPONS[i]["ammo"] = int(w["ammo"]) - amount
		return true
	return false


## Fuellt das Magazin aus dem Vorrat. Gibt zurueck, ob danach etwas drin ist.
## Vorrat und Magazin sind zwei Sichten auf dieselbe Zahl: `ammo` ist der
## Gesamtvorrat, `loaded` der Teil davon im Magazin. Es wird also nichts
## erschaffen, nur umverteilt.
func _refill_magazine(index: int) -> bool:
	if index < 0 or index >= WEAPONS.size():
		return false
	var w: Dictionary = WEAPONS[index]
	var capacity: int = int(w.get("magazine", -1))
	if capacity <= 0:
		return false
	var total: int = int(w["ammo"])
	if total <= 0:
		return false
	WEAPONS[index] = w.duplicate()
	WEAPONS[index]["loaded"] = mini(capacity, total)
	return true


## Nachladen per Taste. Gibt `true` zurueck, wenn wirklich nachgeladen wurde —
## der Aufrufer spielt nur dann einen Ton ab.
func reload() -> bool:
	var w: Dictionary = current_weapon()
	if bool(w.get("melee", false)):
		return false
	var index: int = weapon_index
	var loaded: int = int(w.get("loaded", 0))
	var capacity: int = int(w.get("magazine", -1))
	if capacity <= 0 or loaded >= capacity:
		return false
	if int(w["ammo"]) <= 0:
		return false
	return _refill_magazine(index)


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


## Etappenstand der laufenden Mission merken (`index` 0-basiert).
func set_mission_stage(mission_id: String, index: int) -> void:
	active_mission_stage = {"id": mission_id, "index": index}


func reset_session() -> void:
	money = 750
	wanted_level = 0
	weapon_index = 0
	offhand_weapon_index = -1
	wanted_decay_timer = 0.0
	missions.clear()
	active_mission_stage = {}
	game_time = 0.0
	_wanted_timer_active = false
	for i in range(WEAPONS.size() - 1, -1, -1):
		if bool(WEAPONS[i].get("crafted", false)) or bool(WEAPONS[i].get("purchased", false)):
			WEAPONS.remove_at(i)
	if weapon_index >= WEAPONS.size():
		weapon_index = maxi(WEAPONS.size() - 1, 0)
	# Waffen-Munition zurücksetzen. `WEAPONS` ist eine `const`-Liste von
	# Dictionaries — die Dictionaries selbst sind veraenderlich, ein Reset
	# muss sie also neu aufbauen. Vorher standen hier Indizes (3/4/5/6 mit
	# 96/32/180/4); wurde eine Waffe verschoben, setzte der Reset die Munition
	# der falschen Waffe. Jetzt ueber die ID aus den Startwerten unten.
	reset_weapons()
	reset_weapon_stats()
	reset_rpg_systems()
	wanted_level_changed.emit(0)
	money_changed.emit(money)


func reset_rpg_systems() -> void:
	ensure_rpg_systems()
	factions.reset()
	inventory.reset()
	fence_sys.reset_market()
	wardrobe.reset()
	heat.reset()
	body_status.reset()
	safehouses.reset()
	if side_contracts != null:
		side_contracts.reset()
	weapon_tiers.clear()
	vehicle_trunks.clear()
	container_states.clear()
	stats = {
		"missions_completed": 0,
		"enemies_defeated": 0,
		"vehicles_stolen": 0,
		"vehicles_repaired": 0,
		"containers_looted": 0,
		"items_disassembled": 0,
		"transit_stops_ridden": 0,
		"cash_earned_total": 0,
		"swears_uttered": 0,
	}
	if loot_inventory != null and loot_inventory.inventory != null:
		loot_inventory.inventory.clear()
		loot_inventory.equip_bag("bag_none")
	if stash_inventory != null and stash_inventory.inventory != null:
		stash_inventory.inventory.clear()
	rpg_state_changed.emit()


func change_faction_rep(faction_id: String, delta: float, spillover: bool = true) -> Dictionary:
	ensure_rpg_systems()
	var diff: Dictionary = factions.change_reputation(faction_id, delta, spillover)
	for fid: Variant in diff.keys():
		faction_changed.emit(String(fid), factions.reputation_of(String(fid)))
	rpg_state_changed.emit()
	return diff


func report_crime_event(severity: float, pos: Vector3, vehicle_plate: String = "") -> int:
	ensure_rpg_systems()
	var district: String = factions.district_at(pos)
	var stars: int = heat.report_crime(
		severity, district, wardrobe.outfit_signature(), wardrobe.is_masked(), vehicle_plate)
	if stars > wanted_level:
		set_wanted(stars)
	rpg_state_changed.emit()
	return stars


func equip_or_buy_clothing(item_id: String) -> Dictionary:
	ensure_rpg_systems()
	var res: Dictionary = wardrobe.buy_and_equip(item_id, Callable(self, "try_spend"))
	if bool(res.get("ok", false)):
		if loot_inventory != null:
			loot_inventory.sync_wardrobe_bonus(wardrobe)
		rpg_state_changed.emit()
	return res


func consume_substance_id(sub_id: String, player_node: Node = null) -> Dictionary:
	ensure_rpg_systems()
	var res: Dictionary = body_status.use_substance(sub_id)
	if bool(res.get("ok", false)):
		var h: float = float(res.get("heal", 0.0))
		if h > 0.0 and player_node != null and player_node.has_method("heal"):
			player_node.call("heal", h)
		if player_node != null and player_node.has_method("on_substance_consumed"):
			player_node.call("on_substance_consumed", res)
		report_side_contract("consume_any", 1)
		rpg_state_changed.emit()
	return res


func consume_substance(sub_id: String, player_node: Node = null) -> Dictionary:
	ensure_rpg_systems()
	if not inventory.consume_substance(sub_id):
		return {"ok": false, "reason": "Nicht im Inventar"}
	var res: Dictionary = body_status.use_substance(sub_id)
	if bool(res.get("ok", false)):
		var h: float = float(res.get("heal", 0.0))
		if h > 0.0 and player_node != null and player_node.has_method("heal"):
			player_node.call("heal", h)
		if player_node != null and player_node.has_method("on_substance_consumed"):
			player_node.call("on_substance_consumed", res)
		report_side_contract("consume_any", 1)
		rpg_state_changed.emit()
	return res


func report_side_contract(kind: String, amount: int = 1) -> Dictionary:
	ensure_rpg_systems()
	if side_contracts == null:
		return {"completed": false}
	var res: Dictionary = side_contracts.record_event(kind, amount)
	if bool(res.get("completed", false)):
		add_money(int(res.get("reward_clean", 0)))
		var dirty_r: int = int(res.get("reward_dirty", 0))
		if dirty_r > 0 and inventory != null:
			inventory.add_dirty_cash(dirty_r)
		var fac: String = String(res.get("faction", ""))
		if not fac.is_empty():
			change_faction_rep(fac, 8.0, true)
		var audio: Node = get_node_or_null("/root/AudioDirector") if is_inside_tree() else null
		if audio != null and audio.has_method("play_ui"):
			audio.call("play_ui", &"ui_levelup", 0.55)
		rpg_state_changed.emit()
	return res


func buy_substance_at_spaeti(sub_id: String, price_override: int = -1) -> Dictionary:
	ensure_rpg_systems()
	var def: Dictionary = body_status.substance_def(sub_id)
	if def.is_empty():
		return {"ok": false, "reason": "Unbekanntes Mittel"}
	var cost: int = price_override if price_override >= 0 else int(def.get("price_eur", 20))
	if not try_spend(cost):
		return {"ok": false, "reason": "Zu wenig Geld (%d EUR)" % cost}
	inventory.add_substance(sub_id, 1)
	rpg_state_changed.emit()
	return {"ok": true, "reason": "%s gekauft" % String(def.get("name", sub_id))}


func buy_ammo_at_spaeti(weapon_id: String, ammo_count: int, cost: int) -> Dictionary:
	ensure_rpg_systems()
	if weapon_by_id(weapon_id).is_empty() or ammo_count <= 0 or cost <= 0:
		return {"ok": false, "reason": "Ungueltiges Munitionsangebot"}
	if not try_spend(cost):
		return {"ok": false, "reason": "Zu wenig Bargeld (%d EUR)" % cost}
	add_ammo(weapon_id, ammo_count)
	rpg_state_changed.emit()
	return {"ok": true, "reason": "+%d Schuss (%s) gekauft!" % [ammo_count, weapon_id.to_upper()]}


func sell_loot_at_fence(fence_id: String, item_id: String, qty: int, take_clean: bool) -> Dictionary:
	ensure_rpg_systems()
	var tags: Array[String] = wardrobe.milieu_tags()
	var res: Dictionary = fence_sys.sell_item(
		fence_id, item_id, qty, take_clean, inventory, factions, wanted_level,
		Callable(self, "add_money"), tags)
	if bool(res.get("ok", false)):
		rpg_state_changed.emit()
	return res


func launder_at_fence(fence_id: String, amount: int) -> Dictionary:
	ensure_rpg_systems()
	var tags: Array[String] = wardrobe.milieu_tags()
	var res: Dictionary = fence_sys.launder_dirty_cash(
		fence_id, amount, inventory, factions, wanted_level,
		Callable(self, "add_money"), tags)
	if bool(res.get("ok", false)):
		rpg_state_changed.emit()
	return res


func buy_safehouse(safehouse_id: String) -> Dictionary:
	ensure_rpg_systems()
	var res: Dictionary = safehouses.buy_safehouse(safehouse_id, Callable(self, "try_spend"))
	if bool(res.get("ok", false)):
		rpg_state_changed.emit()
	return res


func rest_in_safehouse(safehouse_id: String, player_node: Node = null) -> Dictionary:
	ensure_rpg_systems()
	if not safehouses.is_owned(safehouse_id):
		return {"ok": false, "reason": "Dieses Versteck gehoert dir noch nicht"}
	safehouses.active_id = safehouse_id
	var max_hide: int = safehouses.max_wanted_hide(safehouse_id)
	if wanted_level <= max_hide:
		heat.cool_down_in_safehouse(wardrobe.concealment())
		set_wanted(0)
	else:
		set_wanted(maxi(0, wanted_level - max_hide))
		heat.heat_points = float(wanted_level) * 14.0
	body_status.rest_in_safehouse()
	if player_node != null and player_node.has_method("heal"):
		player_node.call("heal", 100.0)
	rpg_state_changed.emit()
	return {"ok": true, "reason": "Abgetaucht & erholt"}


func export_rpg_state() -> Dictionary:
	ensure_rpg_systems()
	return {
		"factions": factions.to_dict(),
		"inventory": inventory.to_dict(),
		"wardrobe": wardrobe.to_dict(),
		"heat": heat.to_dict(),
		"body_status": body_status.to_dict(),
		"safehouses": safehouses.to_dict(),
		"side_contracts": side_contracts.to_dict() if side_contracts != null else {},
		"loot_grid": loot_inventory.serialize_state() if loot_inventory != null else {},
		"stash_grid": stash_inventory.serialize_state() if stash_inventory != null else {},
		"weapon_tiers": weapon_tiers.duplicate(true),
		"container_states": container_states.duplicate(true),
		"vehicle_trunks": vehicle_trunks.duplicate(true),
		"stats": stats.duplicate(true),
	}


func import_rpg_state(raw: Variant) -> void:
	reset_rpg_systems()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	factions.from_dict(d.get("factions", {}))
	inventory.from_dict(d.get("inventory", {}))
	wardrobe.from_dict(d.get("wardrobe", {}))
	heat.from_dict(d.get("heat", {}))
	body_status.from_dict(d.get("body_status", {}))
	safehouses.from_dict(d.get("safehouses", {}))
	if side_contracts != null:
		side_contracts.from_dict(d.get("side_contracts", {}))
	var tiers_raw: Variant = d.get("weapon_tiers", {})
	if tiers_raw is Dictionary:
		weapon_tiers = (tiers_raw as Dictionary).duplicate(true)
	var cont_raw: Variant = d.get("container_states", {})
	if cont_raw is Dictionary:
		container_states = (cont_raw as Dictionary).duplicate(true)
	var trunks_raw: Variant = d.get("vehicle_trunks", {})
	if trunks_raw is Dictionary:
		vehicle_trunks = (trunks_raw as Dictionary).duplicate(true)
	var stats_raw: Variant = d.get("stats", {})
	if stats_raw is Dictionary:
		for k: Variant in (stats_raw as Dictionary).keys():
			stats[String(k)] = int((stats_raw as Dictionary)[k])
	if loot_inventory != null and d.get("loot_grid", {}) is Dictionary:
		loot_inventory.deserialize_state(d.get("loot_grid", {}) as Dictionary)
	if stash_inventory != null and d.get("stash_grid", {}) is Dictionary:
		stash_inventory.deserialize_state(d.get("stash_grid", {}) as Dictionary)
	rpg_state_changed.emit()


## Stellt die Aufsatz-/Kombi-Werte der Startwaffen auf die Code-Basis zurueck
## und wirft den eingefrorenen Basis-Schnappschuss weg. Gedacht fuer einen
## Neustart der Sitzung und fuer Tests, die in EINEM Prozess nacheinander
## laufen (GUT fuehrt alle Skripte zusammen aus).
func reset_weapon_stats() -> void:
	weapon_tiers.clear()
	for i in WEAPONS.size():
		var id: String = String(WEAPONS[i].get("id", ""))
		if not WEAPON_STATS_BASE.has(id):
			continue
		var base: Dictionary = WEAPON_STATS_BASE[id]
		WEAPONS[i]["damage"] = float(base["damage"])
		WEAPONS[i]["cooldown"] = float(base["cooldown"])
		WEAPONS[i]["noise_radius"] = float(base.get("noise_radius", DEFAULT_NOISE_RADIUS))
		WEAPONS[i]["recoil"] = 1.0
		WEAPONS[i]["handling"] = 1.0
		WEAPONS[i]["spread_deg"] = 0.0
		WEAPONS[i]["ads_fov_scale"] = 1.0
		WEAPONS[i].erase("base_snapshot")


## Setzt alle Waffen auf ihren Startzustand (Munition aus `START_AMMO`).
## `WEAPONS` ist `const`, die Dictionaries darin sind es nicht — deshalb
## werden sie hier neu aufgebaut statt in `reset_session()` einzeln gesetzt.
func reset_weapons() -> void:
	if not _base_weapons.is_empty():
		WEAPONS.clear()
		for bw: Dictionary in _base_weapons:
			WEAPONS.append(bw.duplicate(true))
	for i in WEAPONS.size():
		var w: Dictionary = WEAPONS[i]
		var id: String = String(w.get("id", ""))
		if START_AMMO.has(id):
			w["ammo"] = int(START_AMMO[id])
		# Das Magazin MUSS mit zurueckgesetzt werden. Es stand hier anfangs
		# nicht, und `reset_session()` liess dadurch ein halb leeres Magazin
		# stehen: nach einem Test mit sechs Schuessen begann der naechste mit
		# 6 statt 12 Patronen. Genau derselbe Fehler wie frueher bei den
		# Munitionsindizes — der Reset muss ALLE Felder abdecken, nicht nur die
		# offensichtlichen.
		if START_LOADED.has(id):
			w["loaded"] = int(START_LOADED[id])


func emit_subtitle(speaker: String, translation: String, mood: String = "chat",
		duration: float = 2.4, world_pos: Vector3 = Vector3.ZERO) -> void:
	if translation.is_empty():
		return
	subtitle_spoken.emit(speaker, translation, mood, clampf(duration, 1.2, 5.0), world_pos)
