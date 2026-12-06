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
## `magazine` = Kapazitaet eines Magazins, `loaded` = was gerade im Magazin ist.
## `ammo` bleibt der Gesamtvorrat (Magazin + Reserve) — an dieser Bedeutung
## haengen HUD, Speicherstand und `consume_ammo()`, sie bleibt unveraendert.
## Nachladen verschiebt nur zwischen `loaded` und `ammo`.
var WEAPONS: Array[Dictionary] = [
	{"id": "fists", "name": "Fäuste", "damage": 12.0, "dismember_chance": 0.0, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.42},
	{"id": "machete", "name": "Machete", "damage": 55.0, "dismember_chance": 0.85, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.42},
	{"id": "shovel", "name": "Schaufel", "damage": 45.0, "dismember_chance": 0.6, "ammo": -1, "loaded": -1, "magazine": -1, "melee": true, "cooldown": 0.42},
	{"id": "pistol", "name": "Pistole", "damage": 36.0, "dismember_chance": 0.15, "ammo": 96, "loaded": 12, "magazine": 12, "melee": false, "cooldown": 0.36},
	{"id": "shotgun", "name": "Schrotflinte", "damage": 85.0, "dismember_chance": 0.9, "ammo": 32, "loaded": 6, "magazine": 6, "melee": false, "cooldown": 0.85},
	{"id": "smg", "name": "SMG", "damage": 13.0, "dismember_chance": 0.12, "ammo": 180, "loaded": 30, "magazine": 30, "melee": false, "cooldown": 0.13},
	{"id": "grenade", "name": "Granate", "damage": 140.0, "dismember_chance": 1.0, "ammo": 4, "loaded": 1, "magazine": 1, "melee": false, "cooldown": 1.2},
]

## Munition beim Spielstart je Waffe. EINE Quelle: `reset_session()` baut
## daraus die Waffenliste neu auf, und `SaveSystem` schreibt beim Laden nur
## den Munitionswert je ID zurueck (Schaden/Feuerrate bleiben Code-Werte).
const START_AMMO := {
	"fists": -1, "machete": -1, "shovel": -1,
	"pistol": 96, "shotgun": 32, "smg": 180, "grenade": 4,
}

## Magazinstatus beim Sitzungsstart (Gesamtvorrat, im Magazin). Getrennt von
## `START_AMMO`, weil `ammo` der Gesamtvorrat bleibt und `loaded` der Teil im
## Magazin ist — beide muessen zusammen zurueckgesetzt werden.
const START_LOADED := {
	"fists": -1, "machete": -1, "shovel": -1,
	"pistol": 12, "shotgun": 6, "smg": 30, "grenade": 1,
}

var money: int = 750
var wanted_level: int = 0
var weapon_index: int = 0
var wanted_decay_timer: float = 0.0
var missions: Dictionary = {}
## Etappe der LAUFENDEN Mission -> {id, index}. Eine mehrstufige Kette
## (Roadmap 3.6) waere nach dem Laden sonst wieder bei Etappe 0 und der
## Spieler muesste den Heist von vorn beginnen, obwohl `GameState.missions`
## die Mission als "active" fuehrt.
var active_mission_stage: Dictionary = {}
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
	# Klemmen auf 0. Heute pruefen beide Aufrufer (`workbench.gd:113`,
	# `main.gd:457`) vorher `money < cost`, das Konto kann also nicht negativ
	# werden. Der Klemmer ist die Absicherung fuer den naechsten Aufrufer, der
	# das nicht tut: eine negative Zahl im HUD ist ein Zustand, den die
	# Spielmechanik nirgends vorsieht.
	money = maxi(0, money + amount)
	money_changed.emit(money)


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


## Waffe nach ID suchen. Die Werkbank und `WeaponStats` arbeiten ueber IDs,
## nicht ueber Radindizes — der Index verschiebt sich, sobald eine gebaute
## Kombiwaffe dazukommt.
## Basiswerte der Startwaffen — unveraenderlich, aus dem Code. `WEAPONS` hinein-
## geschriebene Aufsatzwerte duerfen diese Quelle nie ersetzen: `reset_session()`
## stellt daraus wieder her, sonst schleppt eine Sitzung den Daempfer der
## vorigen mit (im Test gemessen: Pistole startete mit 0 m Laerm und 34 statt
## 36 Schaden, weil ein frueherer Test einen Aufsatz montiert hatte).
const WEAPON_STATS_BASE := {
	"fists": {"damage": 12.0, "cooldown": 0.42},
	"machete": {"damage": 55.0, "cooldown": 0.42},
	"shovel": {"damage": 45.0, "cooldown": 0.42},
	"pistol": {"damage": 36.0, "cooldown": 0.36},
	"shotgun": {"damage": 85.0, "cooldown": 0.85},
	"smg": {"damage": 13.0, "cooldown": 0.13},
	"grenade": {"damage": 140.0, "cooldown": 1.20},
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
	wanted_decay_timer = 0.0
	missions.clear()
	active_mission_stage = {}
	game_time = 0.0
	_wanted_timer_active = false
	# Gebaute Kombiwaffen aus der Werkbank entfernen: sie haengen am
	# Spielstand, nicht am Code. Ohne das sammelten sich Kombis ueber
	# Testlaeufe und Sitzungen hinweg im Waffenrad an (gemessen: nach
	# `reset_session()` lag die Kombi aus dem vorherigen Test noch drin).
	for i in range(WEAPONS.size() - 1, -1, -1):
		if bool(WEAPONS[i].get("crafted", false)):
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
	wanted_level_changed.emit(0)
	money_changed.emit(money)


## Stellt die Aufsatz-/Kombi-Werte der Startwaffen auf die Code-Basis zurueck
## und wirft den eingefrorenen Basis-Schnappschuss weg. Gedacht fuer einen
## Neustart der Sitzung und fuer Tests, die in EINEM Prozess nacheinander
## laufen (GUT fuehrt alle Skripte zusammen aus).
func reset_weapon_stats() -> void:
	for i in WEAPONS.size():
		var id: String = String(WEAPONS[i].get("id", ""))
		if not WEAPON_STATS_BASE.has(id):
			continue
		var base: Dictionary = WEAPON_STATS_BASE[id]
		WEAPONS[i]["damage"] = float(base["damage"])
		WEAPONS[i]["cooldown"] = float(base["cooldown"])
		WEAPONS[i]["noise_radius"] = DEFAULT_NOISE_RADIUS
		WEAPONS[i]["recoil"] = 1.0
		WEAPONS[i]["handling"] = 1.0
		WEAPONS[i]["spread_deg"] = 0.0
		WEAPONS[i]["ads_fov_scale"] = 1.0
		WEAPONS[i].erase("base_snapshot")


## Setzt alle Waffen auf ihren Startzustand (Munition aus `START_AMMO`).
## `WEAPONS` ist `const`, die Dictionaries darin sind es nicht — deshalb
## werden sie hier neu aufgebaut statt in `reset_session()` einzeln gesetzt.
func reset_weapons() -> void:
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
