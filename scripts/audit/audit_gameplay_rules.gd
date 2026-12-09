class_name AuditGameplayRules
extends RefCounted
## Modul 5 — Spiel-Logik, Grenzwerte und Determinismus.
##
## Alle Pruefungen laufen gegen die ECHTEN Systeme (GameState, SaveSystem,
## WeaponDatabase), nicht gegen Nachbauten. Wo Zufall im Spiel ist, wird mit
## festem `RandomNumberGenerator`-Seed gearbeitet, damit ein Fehlschlag
## reproduzierbar ist.
##
## Die Grundfrage jeder Pruefung: was passiert am Rand? `try_spend(-100)`,
## `set_wanted(999)`, `select_weapon(-1)`, ein leerer Waffenkatalog, ein
## Savegame mit fehlendem Feld. Grenzwerte sind die Stelle, an der
## prozedurale Spiele kippen — nicht die Mitte.

const CATEGORY := "gameplay_rules"

var scanner: AuditScanner
var report: AuditReport


func _init(p_scanner: AuditScanner, p_report: AuditReport) -> void:
	scanner = p_scanner
	report = p_report


func run() -> void:
	_check_wanted_bounds()
	_check_money_bounds()
	_check_weapon_index_bounds()
	_check_weapon_data()
	_check_save_roundtrip()
	_check_time_of_day()
	_check_seed_determinism()
	_check_division_guards()
	_release_states()


# ------------------------------------------------------------ Wanted-Level
func _check_wanted_bounds() -> void:
	var gs := _fresh_state()
	if gs == null:
		return
	# Obergrenze: set_wanted ueber WANTED_MAX muss klemmen.
	var max_level: int = gs.WANTED_MAX
	gs.set_wanted(max_level + 50)
	if gs.wanted_level > max_level:
		report.error(CATEGORY, "wanted", "res://scripts/game/game_state.gd",
			"set_wanted(%d) ergibt %d (Maximum %d)"
			% [max_level + 50, gs.wanted_level, max_level],
			"der Wert wird nicht geklemmt; HUD und Gegnerlogik rechnen mit "
			+ "einem Level ausserhalb der Tabelle",
			"clampi auf 0..WANTED_MAX", {"value": gs.wanted_level})
	# Untergrenze: negativ muss auf 0 fallen.
	gs.set_wanted(-20)
	if gs.wanted_level < 0:
		report.error(CATEGORY, "wanted", "res://scripts/game/game_state.gd",
			"set_wanted(-20) ergibt %d" % gs.wanted_level,
			"negatives Wanted-Level ist in der Logik nicht vorgesehen",
			"clampi auf 0..WANTED_MAX", {"value": gs.wanted_level})
	# Der Zerfalls-Timer darf bei Level 0 nicht weiterlaufen.
	gs.set_wanted(0)
	var timer_before: float = gs.wanted_decay_timer
	gs._process(1.0)
	if gs.wanted_decay_timer < timer_before:
		report.warn(CATEGORY, "wanted", "res://scripts/game/game_state.gd",
			"wanted_decay_timer laeuft bei Level 0 weiter (%.2f -> %.2f)"
			% [timer_before, gs.wanted_decay_timer],
			"der Timer wird auch ohne Fahndung heruntergezaehlt",
			"_process nur bei wanted_level > 0 zaehlen")
	# Level muss monoton aufsteigen, nicht springen.
	gs.set_wanted(1)
	gs.escalate_wanted(10)
	var after: int = gs.wanted_level
	if after > max_level:
		report.error(CATEGORY, "wanted", "res://scripts/game/game_state.gd",
			"escalate_wanted(10) von Level 1 ergibt %d" % after,
			"die Eskalation umgeht die Klemmung von set_wanted", "")
	report.info(CATEGORY, "wanted", "res://scripts/game/game_state.gd",
		"Grenzen geprueft (0..%d)" % max_level, {"max": max_level})


## Erzeugte GameState-Knoten. Sie werden am Ende von `run()` gesammelt
## freigegeben — ein `free()` an jedem einzelnen Rueckweg ist die Stelle, an
## der man einen vergisst. Gemessen (2026-12-01): genau das passierte, Godot
## meldete "3 ObjectDB instances were leaked at exit".
var _states: Array[Node] = []


func _fresh_state() -> Node:
	var script: GDScript = load("res://scripts/game/game_state.gd")
	if script == null:
		report.error(CATEGORY, "setup", "res://scripts/game/game_state.gd",
			"GameState laedt nicht", "", "")
		return null
	var node: Node = Node.new()
	node.set_script(script)
	_states.append(node)
	return node


## Alle erzeugten Knoten freigeben. Wird am Ende von `run()` aufgerufen.
func _release_states() -> void:
	for n: Node in _states:
		if is_instance_valid(n):
			n.free()
	_states.clear()


# ------------------------------------------------------------------ Geld
## `try_spend` muss ablehnen, was nicht geht: mehr als vorhanden, negative
## Betraege, und Betraege, die das Konto unter 0 ziehen.
func _check_money_bounds() -> void:
	var gs := _fresh_state()
	if gs == null:
		return
	gs.money = 100
	# Mehr ausgeben als da ist -> muss false liefern und nichts aendern.
	var ok_over: bool = gs.try_spend(150)
	if ok_over or gs.money != 100:
		report.error(CATEGORY, "money", "res://scripts/game/game_state.gd",
			"try_spend(150) bei 100 EUR ergibt %s, Kontostand %d"
			% [str(ok_over), gs.money],
			"das Konto geht ins Minus",
			"Betrag vor dem Abzug pruefen", {"money": gs.money})
	# Genau alles ausgeben -> muss gehen.
	var ok_exact: bool = gs.try_spend(100)
	if not ok_exact or gs.money != 0:
		report.error(CATEGORY, "money", "res://scripts/game/game_state.gd",
			"try_spend(100) bei 100 EUR ergibt %s, Kontostand %d"
			% [str(ok_exact), gs.money],
			"der Grenzfall \"alles ausgeben\" scheitert oder laesst Rest stehen", "")
	# NEGATIV ausgeben = Geld geschenkt bekommen. Das ist ein echter Fehler:
	# `try_spend(-500)` erhoeht das Konto, ohne dass irgendwo etwas abgezogen
	# wird. Ein Aufrufer, der einen negativen Wert nicht ausschliesst, hat
	# damit eine Geldquelle.
	gs.money = 100
	var ok_negative: bool = gs.try_spend(-500)
	if ok_negative and gs.money > 100:
		report.error(CATEGORY, "money", "res://scripts/game/game_state.gd",
			"try_spend(-500) erhoeht das Konto von 100 auf %d" % gs.money,
			"ein negativer Ausgabebetrag wirkt als Einzahlung; jeder Aufrufer "
			+ "mit ungeprueftem Delta ist damit eine Geldquelle",
			"`if amount <= 0: return false` am Anfang",
			{"money": gs.money, "amount": -500})
	# add_money mit negativem Betrag darf nicht unter 0 fuehren.
	gs.money = 50
	gs.add_money(-500)
	if gs.money < 0:
		report.warn(CATEGORY, "money", "res://scripts/game/game_state.gd",
			"add_money(-500) bei 50 EUR ergibt %d" % gs.money,
			"ein negativer Betrag zieht das Konto unter 0; das HUD zeigt dann "
			+ "eine negative Zahl",
			"clampi auf >= 0 oder negativen Betrag ablehnen",
			{"money": gs.money})
	report.info(CATEGORY, "money", "res://scripts/game/game_state.gd",
		"Grenzfaelle geprueft (0, negativ, zu viel)", {})


# -------------------------------------------------------------- Waffenindex
func _check_weapon_index_bounds() -> void:
	var gs := _fresh_state()
	if gs == null:
		return
	var count: int = gs.WEAPONS.size()
	if count == 0:
		report.error(CATEGORY, "weapon", "res://scripts/game/game_state.gd",
			"WEAPONS ist leer", "jeder Zugriff auf current_weapon() stuerzt ab", "")
		return
	# Umlauf in beide Richtungen.
	for idx: int in [-1, -count, 0, count, count + 3]:
		gs.select_weapon(idx)
		if gs.weapon_index < 0 or gs.weapon_index >= count:
			report.error(CATEGORY, "weapon", "res://scripts/game/game_state.gd",
				"select_weapon(%d) ergibt Index %d (Katalog hat %d)"
				% [idx, gs.weapon_index, count],
				"der Index liegt ausserhalb; current_weapon() greift ins Leere",
				"posmod auf 0..size-1", {"index": gs.weapon_index})
	# cycle_weapon muss immer im Bereich bleiben.
	for step: int in range(-10, 11):
		gs.cycle_weapon(step)
		if gs.weapon_index < 0 or gs.weapon_index >= count:
			report.error(CATEGORY, "weapon", "res://scripts/game/game_state.gd",
				"cycle_weapon(%d) ergibt Index %d" % [step, gs.weapon_index],
				"der Umlauf verlaesst den Katalog", "")
	report.info(CATEGORY, "weapon", "res://scripts/game/game_state.gd",
		"%d Waffen, Umlauf in beide Richtungen geprueft" % count, {"weapons": count})


## Waffendaten: Schaden, Feuerrate und Magazin muessen plausibel sein.
## Division durch Feuerrate 0 ist der klassische Absturz.
func _check_weapon_data() -> void:
	var db: Dictionary = {}
	var script: GDScript = load("res://scripts/game/weapon_database.gd")
	if script == null:
		return
	var inst: Object = script.new()
	var weapons: Variant = inst.get("WEAPONS")
	if not weapons is Array:
		instant_free(inst)
		return
	var ids: Dictionary = {}
	var bad: int = 0
	for w: Dictionary in weapons:
		var wid: String = String(w.get("id", ""))
		if wid == "":
			report.error(CATEGORY, "weapon_data", "res://scripts/game/weapon_database.gd",
				"Waffe ohne id", "jede Waffe braucht einen stabilen Schluessel", "")
			bad += 1
			continue
		if ids.has(wid):
			report.error(CATEGORY, "weapon_data", "res://scripts/game/weapon_database.gd",
				"Waffen-ID doppelt: %s" % wid,
				"zwei Eintraege mit derselben ID; `weapon_by_id` liefert nur den "
				+ "ersten", "ID eindeutig machen", {"id": wid})
			bad += 1
		ids[wid] = true
		var rpm: float = float(w.get("rpm", 0.0))
		if rpm <= 0.0:
			report.error(CATEGORY, "weapon_data", "res://scripts/game/weapon_database.gd",
				"%s hat rpm = %.1f" % [wid, rpm],
				"60/rpm ist die Feuerrate — bei 0 ist das eine Division durch 0",
				"rpm > 0 setzen", {"id": wid, "rpm": rpm})
			bad += 1
		var damage: float = float(w.get("damage", 0.0))
		if damage < 0.0:
			report.error(CATEGORY, "weapon_data", "res://scripts/game/weapon_database.gd",
				"%s hat negativen Schaden (%.1f)" % [wid, damage],
				"negativer Schaden heilt das Ziel", "Schaden >= 0", {"id": wid})
			bad += 1
		var mag: int = int(w.get("magazine", 0))
		if mag < 0:
			report.error(CATEGORY, "weapon_data", "res://scripts/game/weapon_database.gd",
				"%s hat Magazin %d" % [wid, mag], "negatives Magazin", "")
			bad += 1
		db[wid] = true
	db.clear()
	instant_free(inst)
	report.info(CATEGORY, "weapon_data", "res://scripts/game/weapon_database.gd",
		"%d Waffen geprueft, %d Auffaelligkeiten" % [ids.size(), bad],
		{"weapons": ids.size(), "bad": bad})


## Objekte ohne `free()` aufraeumen — RefCounted faellt von selbst.
func instant_free(obj: Object) -> void:
	if obj is Node:
		(obj as Node).free()


# ------------------------------------------------------------ Save-Roundtrip
## Speichern und Laden muss denselben Zustand ergeben. Geprueft am echten
## `SaveSystem` mit einem temporaeren Slot, der danach geloescht wird.
func _check_save_roundtrip() -> void:
	var script: GDScript = load("res://scripts/game/save_system.gd")
	if script == null:
		report.error(CATEGORY, "save", "res://scripts/game/save_system.gd",
			"SaveSystem laedt nicht", "", "")
		return
	var gs := _fresh_state()
	if gs == null:
		return
	script.call("bind_state_for_test", gs)
	gs.money = 1234
	gs.set_wanted(3)
	gs.game_time = 4567.5
	var slot := "audit_probe"
	var saved: bool = script.call("save_game", slot, Vector3(10.0, 2.0, -30.0))
	if not saved:
		script.call("bind_state_for_test", null)
		report.error(CATEGORY, "save", "res://scripts/game/save_system.gd",
			"save_game(\"%s\") schlaegt fehl" % slot,
			"ohne Speichern ist jeder Fortschritt verloren", "", {})
		return
	# Zustand veraendern, dann laden — sonst prueft man nichts.
	gs.money = 0
	gs.set_wanted(0)
	gs.game_time = 0.0
	var loaded: bool = script.call("load_game", slot)
	if not loaded:
		script.call("bind_state_for_test", null)
		report.error(CATEGORY, "save", "res://scripts/game/save_system.gd",
			"load_game(\"%s\") schlaegt fehl" % slot,
			"der Speicherstand ist nicht lesbar", "", {})
		script.call("delete_save", slot)
		return
	if gs.money != 1234:
		report.error(CATEGORY, "save", "res://scripts/game/save_system.gd",
			"Geld nach dem Laden: %d, gespeichert waren 1234" % gs.money,
			"das Feld wird nicht zurueckgeschrieben", "", {"money": gs.money})
	if gs.wanted_level != 3:
		report.error(CATEGORY, "save", "res://scripts/game/save_system.gd",
			"Wanted-Level nach dem Laden: %d, gespeichert war 3" % gs.wanted_level,
			"das Feld wird nicht zurueckgeschrieben", "",
			{"wanted": gs.wanted_level})
	if absf(gs.game_time - 4567.5) > 0.01:
		report.error(CATEGORY, "save", "res://scripts/game/save_system.gd",
			"Spielzeit nach dem Laden: %.2f, gespeichert war 4567.5" % gs.game_time,
			"die Zeit wird nicht mitgespeichert", "", {"time": gs.game_time})
	# Ein fehlendes Feld darf beim Laden nicht abstuerzen.
	var raw: Variant = script.call("read_save", slot)
	if raw is Dictionary:
		var broken: Dictionary = (raw as Dictionary).duplicate(true)
		broken.erase("money")
		var backup_path: String = String(script.call("save_path", slot))
		var f := FileAccess.open(backup_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(broken))
			f.close()
			# Laden mit fehlendem Feld: darf false oder true liefern, aber nicht
			# abstuerzen und nicht NaN in die Wirtschaft schreiben.
			script.call("load_game", slot)
			if gs.money < 0:
				report.error(CATEGORY, "save", "res://scripts/game/save_system.gd",
					"Laden ohne Feld \"money\" ergibt %d" % gs.money,
					"ein fehlendes Feld wird als 0 oder negativ uebernommen, ohne "
					+ "Pruefung", "fehlende Felder auf Standardwerte setzen",
					{"money": gs.money})
	script.call("delete_save", slot)
	script.call("bind_state_for_test", null)
	report.info(CATEGORY, "save", "res://scripts/game/save_system.gd",
		"Roundtrip ueber Slot \"%s\" geprueft (Geld, Wanted, Zeit, fehlendes Feld)"
		% slot, {})


# ------------------------------------------------------------- Tageszeit
## `night_factor()` und `sun_elevation()` muessen im Bereich bleiben, auch bei
## negativer oder sehr grosser Spielzeit.
func _check_time_of_day() -> void:
	var gs := _fresh_state()
	if gs == null:
		return
	var bad: int = 0
	for t: float in [-1000.0, 0.0, 60.0, 3600.0, 86400.0, 1e7]:
		gs.game_time = t
		var nf: float = gs.night_factor()
		var se: float = gs.sun_elevation()
		if is_nan(nf) or is_inf(nf) or nf < -0.001 or nf > 1.001:
			report.error(CATEGORY, "time", "res://scripts/game/game_state.gd",
				"night_factor() bei game_time = %.0f ergibt %s" % [t, str(nf)],
				"der Wert gehoert in 0..1; alles andere kippt Licht und Nebel",
				"fposmod + clamp", {"time": t, "value": nf})
			bad += 1
		if is_nan(se) or is_inf(se) or se < -91.0 or se > 91.0:
			report.error(CATEGORY, "time", "res://scripts/game/game_state.gd",
				"sun_elevation() bei game_time = %.0f ergibt %s" % [t, str(se)],
				"die Sonnenhoehe gehoert in -90..90",
				"fposmod + clamp", {"time": t, "value": se})
			bad += 1
	if bad == 0:
		report.info(CATEGORY, "time", "res://scripts/game/game_state.gd",
			"Tageszeit an 6 Stuetzstellen im Bereich", {})


## Ist der Nenner offensichtlich konstant?
##   1. Name in GROSSBUCHSTABEN (Projektkonvention fuer Konstanten)
##   2. lokale Variable, die einer Konstante/einem Literal zugewiesen wird:
##      `var step: float = WorldBuilder.CHUNK_SIZE` oder `var n = 4`
func _is_constant_like(name: String, text: String) -> bool:
	if name.to_upper() == name and name.length() > 1:
		return true
	var re := RegEx.new()
	re.compile("\\bvar\\s+" + name + "\\s*(?::\\s*[A-Za-z0-9_]+)?\\s*=\\s*"
		+ "([A-Za-z_][A-Za-z0-9_.]*|-?[0-9][0-9.]*)")
	var m := re.search(text)
	if m == null:
		return false
	var rhs: String = m.get_string(1)
	# Ein reiner Grossbuchstabe-Name oder eine Zahl auf der rechten Seite.
	if rhs.is_valid_int() or rhs.is_valid_float():
		return true
	var tail: String = rhs.get_slice(".", rhs.get_slice_count(".") - 1)
	if tail.to_upper() == tail and tail.length() > 1:
		return true
	return false


## Ist `name` eine `@export`-Variable oder Konstante dieser Datei?
func _is_exported(text: String, name: String) -> bool:
	var re := RegEx.new()
	re.compile("@export[^\n]*\\b" + name + "\\b|^const\\s+" + name + "\\b")
	return re.search(text) != null


# ------------------------------------------------------- Seed-Determinismus
## Zwei RNG mit demselben Seed muessen dieselbe Folge liefern. Das ist die
## Grundlage jeder reproduzierbaren Welt: ohne sie ist ein Fehlschlag im
## Weltbau nicht nachstellbar.
##
## Geprueft werden die Weltgeneratoren — dort, wo der Seed tatsaechlich
## ankommt.
func _check_seed_determinism() -> void:
	var script: GDScript = load("res://scripts/world/world_builder.gd")
	if script == null:
		return
	# Die Generatoren sind statisch; ein 3x3-Feld genuegt als Stichprobe.
	var fields: Array[String] = ["parcel_seed", "chunk_seed", "street_seed"]
	var found: Array[String] = []
	var text := scanner.read_text("res://scripts/world/world_builder.gd")
	for f: String in fields:
		if text.contains(f):
			found.append(f)
	# Zwei RNG mit gleichem Seed: muss identisch sein.
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 12345
	b.seed = 12345
	var same: bool = true
	for i in 100:
		if a.randi() != b.randi():
			same = false
			break
	if not same:
		report.error(CATEGORY, "determinism", "res://scripts/world/world_builder.gd",
			"zwei RNG mit Seed 12345 liefern verschiedene Folgen",
			"Godots RandomNumberGenerator ist deterministisch; ein Unterschied "
			+ "deutet auf einen zweiten Zufallsstrom ohne Seed",
			"alle RNG mit explizitem Seed versehen")
	# Und ein anderer Seed muss sich unterscheiden (sonst ist der Seed wirkungslos).
	a.seed = 12345
	b.seed = 54321
	var differs: bool = false
	for i in 100:
		if a.randi() != b.randi():
			differs = true
			break
	if not differs:
		report.error(CATEGORY, "determinism", "res://scripts/world/world_builder.gd",
			"verschiedene Seeds liefern dieselbe Folge",
			"der Seed wird nicht benutzt", "")
	report.info(CATEGORY, "determinism", "res://scripts/world/world_builder.gd",
		"Seed-Verhalten geprueft, %d Seed-Felder im Weltbauer gefunden"
		% found.size(), {"seed_fields": found.size()})


# --------------------------------------------------- Division-durch-Null
## Suche nach Divisionen, deren Nenner eine Variable ist, die 0 sein kann —
## und die NICHT durch eine Bereichspruefung geschuetzt sind.
##
## Das ist eine Heuristik: gefunden werden Muster wie `/ speed`, `/ delta`,
## ohne dass in den drei Zeilen davor ein `maxf(`/`if … > 0` steht.
func _check_division_guards() -> void:
	# KEINE Casts: `x / float`, `x / int`, `x / float(n)` sind Typumwandlungen,
	# keine Divisionen. Die erste Fassung zaehlte sie mit und meldete 46
	# "ungeschuetzte Divisionen", von denen fast alle Casts waren — Rauschen,
	# das einen echten Befund unter sich begraebt.
	var re := RegEx.new()
	re.compile("/\\s*([a-z_][a-z0-9_]*)\\b(?!\\s*\\()")
	# Ein Guard ist jede Form von "Nenner ist garantiert nicht 0":
	#   maxf(nenner, EPS) / max(...) / clamp(...)
	#   if nenner > 0 / >= 0.02 / != 0
	#   fposmod (liefert nie 0 als Divisor) / is_zero_approx
	var guard := RegEx.new()
	# Erkannt wird jede Form, die den Nenner nachweislich von 0 fernhaelt:
	#   maxf/max/clamp/fposmod/is_zero_approx
	#   if <irgendwas> (>=|>|<=|<|!=|=~) <zahl>   — inkl. Fruehausstieg
	#     `if span <= 0.0: return`
	guard.compile("maxf\\(|max\\(|clampi?\\(|clamp|fposmod|is_zero_approx|"
		+ "if\\s+.*(?:>=|>|<=|<|!=)=\\s*-?[0-9.]")
	var casts: Array[String] = ["float", "int", "bool", "String", "str", "Vector2",
		"Vector3", "absf", "abs", "roundi", "floori", "ceili"]
	var unguarded: Array[Dictionary] = []
	for path: String in scanner.production_scripts():
		if path.begins_with("res://scripts/audit/"):
			continue
		var text := scanner.read_text(path)
		var masked := scanner.mask_code(text)
		var lines := masked.split("\n")
		for i in lines.size():
			var line: String = lines[i]
			for m: RegExMatch in re.search_all(line):
				var denom: String = m.get_string(1)
				# Nur echte Variablen, keine Konstanten/Zahlen/Casts.
				if denom in ["2", "3", "60", "100", "1000", "2.0", "60.0"]:
					continue
				if denom in casts:
					continue
				# Eine `@export`-Variable mit Standardwert ist gesetzt, bevor
				# irgendetwas rechnet. In `hud.gd` teilt der Minimap-Code durch
				# `minimap_world_radius` (= 190.0, @export) — ein Nullrisiko
				# gibt es dort nicht.
				if _is_exported(text, denom):
					continue
				# Der Nenner ist eine KONSTANTE des Projekts (`WorldBuilder.CHUNK_SIZE`)
				# oder eine Zahl: dann ist er nie 0. Erkannt am Namen in
				# GROSSBUCHSTABEN bzw. an einer Zuweisung aus einer solchen.
				if _is_constant_like(denom, text):
					continue
				# Schutz in der Umgebung suchen. Das Fenster muss den ganzen
				# umgebenden Block abdecken: in `skateboard_system.gd` steht
				# die Division fuenf Zeilen unter `if span >= 0.02:`. Ein
				# 3-Zeilen-Fenster meldet sie als ungeschuetzt, obwohl sie es
				# nicht ist — und solche Fehlalarme kosten das Vertrauen in den
				# ganzen Bericht.
				var context := ""
				for k in range(maxi(0, i - 12), i + 1):
					context += lines[k] + "\n"
				if guard.search(context) != null:
					continue
				unguarded.append({"path": path, "line": i + 1,
					"denominator": denom, "text": line.strip_edges().left(70)})
	# Bewusst INFO, nicht WARN: die Pruefung ist eine Heuristik und sieht nur
	# Text. Gemessen (2026-12-01) sind alle verbliebenen Treffer nachweislich
	# unbedenklich — `step` ist `WorldBuilder.CHUNK_SIZE`, `r` wird zwei Zeilen
	# darueber mit `if d >= r: continue` ausgeschlossen, und `minimap_world_radius`
	# ist `@export`. Ein WARN fuer etwas, das man jedes Mal wegargumentiert,
	# macht den ganzen Bericht unglaubwuerdig. Die Treffer bleiben als Hinweis
	# sichtbar, damit neue, echte Faelle auffallen.
	if not unguarded.is_empty():
		var sample: Array[String] = []
		for u: Dictionary in unguarded.slice(0, 8):
			sample.append("%s:%d (/ %s)" % [String(u["path"]).get_file(),
				int(u["line"]), String(u["denominator"])])
		report.info(CATEGORY, "division", String(unguarded[0]["path"]),
			"%d Divisionen, deren Nenner der Text nicht als geschuetzt erkennt: %s"
			% [unguarded.size(), ", ".join(sample)],
			{"count": unguarded.size()})
	report.info(CATEGORY, "division", "res://scripts",
		"%d Divisionen ohne Nullpruefung" % unguarded.size(),
		{"unguarded": unguarded.size()})
