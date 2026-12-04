extends GutTest
## Tests fuer Aufsaetze (WeaponStats), Kombiwaffen (WeaponDatabase) und die
## Werkbank (Workbench). Die Rechenklassen sind node-frei, die Werkbank ist ein
## Node ohne Szene — alle Tests laufen headless ohne `main.tscn`.

const DB_PATH := "res://data/weapons.json"

var _db: WeaponDatabase = null


func before_each() -> void:
	GameState.reset_session()
	_db = WeaponDatabase.new()
	assert_true(_db.load_from(), "data/weapons.json laedt: %s" % _db.error)


func after_each() -> void:
	GameState.reset_session()


# --- Datenbestand -----------------------------------------------------------
func test_datenbank_ist_vollstaendig() -> void:
	assert_true(FileAccess.file_exists(DB_PATH), "Datenbank liegt im Repo")
	assert_gt(_db.attachments.size(), 8, "mindestens neun Aufsaetze")
	assert_gt(_db.parts.size(), 8, "mindestens neun Nahkampfteile")
	assert_gt(_db.combos.size(), 3, "mindestens vier bekannte Kombis")
	assert_eq(_db.slots.size(), 5, "fuenf Aufsatz-Slots")
	for slot: String in ["optic", "muzzle", "underbarrel", "magazine", "stock"]:
		assert_true(_db.slots.has(slot), "Slot '%s' vorhanden" % slot)


func test_jeder_aufsatz_hat_slot_kosten_und_bekannte_felder() -> void:
	var erlaubt := ["damage", "recoil", "spread_deg", "handling", "cooldown",
		"ammo_bonus", "ads_fov_scale", "noise_radius"]
	for a: Dictionary in _db.attachments:
		var id: String = String(a.get("id", ""))
		assert_true(_db.slots.has(String(a.get("slot", ""))),
			"'%s' hat einen bekannten Slot" % id)
		assert_gt(int(a.get("craft_cost", 0)), 0, "'%s' kostet Geld" % id)
		assert_false(String(a.get("name", "")).is_empty(), "'%s' hat einen Namen" % id)
		var mods: Variant = a.get("mods", {})
		assert_true(mods is Dictionary, "'%s' hat mods" % id)
		if mods is Dictionary:
			for key: Variant in (mods as Dictionary).keys():
				# Ein Tippfehler hier waere ein Aufsatz, der nichts tut —
				# `WeaponStats.apply()` ignoriert unbekannte Felder still.
				assert_true(String(key) in erlaubt,
					"'%s' benutzt unbekanntes Feld '%s'" % [id, String(key)])


func test_jedes_nahkampfteil_hat_genau_eine_rolle() -> void:
	var griffe: int = 0
	var koepfe: int = 0
	for p: Dictionary in _db.parts:
		var role: String = String(p.get("role", ""))
		assert_true(role in ["handle", "head"],
			"'%s' hat Rolle handle oder head (war: %s)" % [String(p.get("id", "")), role])
		if role == "handle":
			griffe += 1
		else:
			koepfe += 1
		assert_gt(float(p.get("damage", 0.0)), 0.0,
			"'%s' macht Schaden" % String(p.get("id", "")))
	assert_gt(griffe, 2, "mehrere Griffe")
	assert_gt(koepfe, 4, "mehrere Koepfe")


func test_bekannte_kombis_verweisen_auf_vorhandene_teile() -> void:
	for c: Dictionary in _db.combos:
		var h: String = String(c.get("handle", ""))
		var k: String = String(c.get("head", ""))
		assert_false(_db.part(h).is_empty(), "Kombi '%s' hat einen gueltigen Griff" % c.get("name", "?"))
		assert_false(_db.part(k).is_empty(), "Kombi '%s' hat einen gueltigen Kopf" % c.get("name", "?"))
		assert_true(_db.can_combine(h, k), "Kombi '%s' ist baubar" % c.get("name", "?"))
		assert_false(String(c.get("name", "")).is_empty(), "Kombi hat einen Namen")


# --- WeaponStats ------------------------------------------------------------
func test_aufsatz_aendert_nur_was_er_angibt() -> void:
	var pistole: Dictionary = GameState.weapon_by_id("pistol")
	var basis: Dictionary = WeaponStats.base_of(pistole)
	var mit: Dictionary = WeaponStats.apply(pistole, [_db.attachment("muzzle_suppressor")])
	assert_lt(float(mit["damage"]), float(basis["damage"]), "Daempfer kostet Schaden")
	assert_almost_eq(float(mit["noise_radius"]), 0.0, 0.001, "Daempfer macht lautlos")
	assert_lt(float(mit["recoil"]), float(basis["recoil"]), "Daempfer senkt Rueckstoss")
	# Und was er nicht angibt, bleibt unberuehrt.
	assert_almost_eq(float(mit["cooldown"]), float(basis["cooldown"]), 0.0001,
		"Cooldown bleibt unveraendert")
	assert_almost_eq(float(mit["ads_fov_scale"]), float(basis["ads_fov_scale"]), 0.0001,
		"Zoom bleibt unveraendert")


func test_basis_wird_nie_veraendert() -> void:
	var pistole: Dictionary = GameState.weapon_by_id("pistol")
	var schaden_vorher: float = float(pistole["damage"])
	WeaponStats.apply(pistole, _db.attachments)
	assert_almost_eq(float(pistole["damage"]), schaden_vorher, 0.0001,
		"apply() veraendert die Basiswaffe nicht (sonst waere Abnehmen kaputt)")


func test_mehrere_aufsaetze_addieren_sich_nachvollziehbar() -> void:
	var pistole: Dictionary = GameState.weapon_by_id("pistol")
	var einzeln: Dictionary = WeaponStats.apply(pistole, [_db.attachment("stock_heavy")])
	var beide: Dictionary = WeaponStats.apply(pistole, [
		_db.attachment("stock_heavy"), _db.attachment("underbarrel_grip")])
	# Rueckstoss ist multiplikativ: 1.0 -> *0.6 -> *0.8 = 0.48
	assert_lt(float(beide["recoil"]), float(einzeln["recoil"]),
		"zwei Rueckstoss-Aufsaetze senken mehr als einer")
	assert_almost_eq(float(beide["recoil"]), float(pistole.get("recoil", 1.0)) * 0.6 * 0.8,
		0.0001, "Rueckstoss rechnet multiplikativ")


func test_werte_werden_geklemmt() -> void:
	# Ein Stapel Aufsaetze darf keine 0-Schaden-Waffe erzeugen.
	var pistole: Dictionary = GameState.weapon_by_id("pistol")
	var alle: Array = []
	for a: Dictionary in _db.attachments:
		alle.append(a)
	var s: Dictionary = WeaponStats.apply(pistole, alle)
	assert_gte(float(s["damage"]), WeaponStats.MIN_DAMAGE, "Schaden bleibt positiv")
	assert_gte(float(s["cooldown"]), WeaponStats.MIN_COOLDOWN, "Cooldown bleibt positiv")
	assert_gte(float(s["noise_radius"]), 0.0, "Laerm nicht negativ")
	assert_gte(float(s["spread_deg"]), 0.0, "Streuung nicht negativ")


func test_extended_mag_erhoeht_das_magazin() -> void:
	var smg: Dictionary = GameState.weapon_by_id("smg")
	var s: Dictionary = WeaponStats.apply(smg, [_db.attachment("magazine_extended")])
	var basis: Dictionary = WeaponStats.base_of(smg)
	assert_gt(int(s["ammo_capacity"]), int(basis["ammo_capacity"]),
		"Extended Mag erhoeht das Magazin")


func test_unbekannte_felder_werden_ignoriert() -> void:
	var fakes: Array = [{"id": "x", "slot": "optic", "mods": {"gibtsnicht": 999.0, "damage": 5.0}}]
	var pistole: Dictionary = GameState.weapon_by_id("pistol")
	var s: Dictionary = WeaponStats.apply(pistole, fakes)
	assert_almost_eq(float(s["damage"]), float(pistole["damage"]) + 5.0, 0.0001,
		"bekanntes Feld wirkt")
	assert_false(s.has("gibtsnicht"), "unbekanntes Feld landet nicht im Ergebnis")


# --- Kombiwaffen ------------------------------------------------------------
func test_kombi_addiert_schaden_und_verlaengert_die_reichweite() -> void:
	var speer: Dictionary = _db.build_combo("part_broom", "part_knife")
	assert_false(speer.is_empty(), "Speer ist baubar")
	var griff: Dictionary = _db.part("part_broom")
	var kopf: Dictionary = _db.part("part_knife")
	# Der Kopf zaehlt nur anteilig (head_damage_factor). Voll addiert war die
	# Granate als Schlagkopf die beste Waffe im Spiel.
	var faktor: float = float(_db.rules.get("head_damage_factor", 1.0))
	assert_almost_eq(float(speer["damage"]),
		float(griff["damage"]) + float(kopf["damage"]) * faktor, 0.0001,
		"Schaden = Griff + Faktor * Kopf")
	assert_gt(float(speer["reach"]), float(griff["reach"]) - 0.01,
		"Reichweite nicht kuerzer als der Griff allein")
	assert_almost_eq(float(speer["reach"]),
		float(griff["reach"]) + float(kopf["reach"]) * 0.5, 0.0001,
		"Reichweite = Griff + halber Kopf")
	assert_eq(String(speer["special"]), "thrust", "bekannte Kombi behaelt ihr Special")
	assert_true(bool(speer.get("crafted", false)), "Kombi ist als gebaut markiert")
	assert_eq((speer["combo_of"] as Array).size(), 2, "Kombi kennt ihre Teile")


func test_kombi_ist_nicht_dauerhaft_staerker_als_die_schusswaffen() -> void:
	# Die Werkbank darf das in der letzten Runde hergestellte Gleichgewicht
	# (alle Schusswaffen ~100 DPS) nicht aushebeln: der beste Bau darf die
	# beste Schusswaffe hoechstens verdoppeln.
	var beste_dps: float = 0.0
	for w: Dictionary in GameState.WEAPONS:
		# Nur Dauerfeuer vergleichen: die Granate ist eine Einzelwaffe mit
		# 4 Schuss und 117 DPS auf dem Papier — als Vergleichsmassstab fuer
		# eine Waffe, die man 40x schwingt, waere sie irrefuehrend.
		if bool(w.get("melee", false)) or String(w.get("id", "")) == "grenade":
			continue
		var cd: float = float(w.get("cooldown", 1.0))
		if cd > 0.0:
			beste_dps = maxf(beste_dps, float(w["damage"]) / cd)
	var beste_kombi: float = 0.0
	for h: Dictionary in _db.parts_with_role("handle"):
		for k: Dictionary in _db.parts_with_role("head"):
			var w: Dictionary = _db.build_combo(String(h["id"]), String(k["id"]))
			if w.is_empty():
				continue
			# Einmalwaffen zaehlen nicht als Dauer-DPS: sie machen einen Schlag.
			if bool(w.get("single_use", false)):
				continue
			beste_kombi = maxf(beste_kombi, float(w["damage"]) / float(w["cooldown"]))
	assert_gt(beste_kombi, 0.0, "mindestens eine Kombi baubar")
	gut.p("Dauer-DPS: beste Kombi %.0f, beste Schusswaffe %.0f" % [beste_kombi, beste_dps])
	# Grenze: 1,6x. Gemessen war die Granate als Schlagkopf 364 DPS gegen
	# 100 DPS (3,6x) — mit `head_damage_factor` 0,6 und `extra_cooldown` 0,08
	# liegt die beste Kombi bei 137 DPS (1,37x). Ein Puffer bis 1,6x laesst
	# Balancing zu, verhindert aber die naechste Waffe, die alles schlaegt.
	assert_lt(beste_kombi, beste_dps * 1.6,
		"beste Kombi (%.0f DPS) schlaegt die beste Schusswaffe (%.0f DPS) nicht um mehr als 60 %%"
			% [beste_kombi, beste_dps])


func test_gleiche_kombi_zweimal_ergibt_zwei_waffen() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	wb.parts_in_stock["part_broom"] = 2
	wb.parts_in_stock["part_knife"] = 2
	var a: Dictionary = wb.craft_combo("part_broom", "part_knife")
	var b: Dictionary = wb.craft_combo("part_broom", "part_knife")
	assert_false(a.is_empty(), "erste Kombi gebaut")
	assert_false(b.is_empty(), "zweite Kombi gebaut")
	assert_ne(String(a["id"]), String(b["id"]),
		"zwei Bauten bekommen verschiedene IDs (sonst ueberschreibt die zweite die erste)")
	assert_eq(GameState.weapon_by_id(String(a["id"])).get("id"), a["id"],
		"erste Kombi steht noch im Rad")


func test_teile_verschwinden_beim_kombinieren() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	assert_eq(wb.stock_of("part_bat"), 1, "ein Schlaeger im Lager")
	assert_eq(wb.stock_of("part_nails"), 1, "ein Nagelbrett im Lager")
	wb.craft_combo("part_bat", "part_nails")
	assert_eq(wb.stock_of("part_bat"), 0, "Schlaeger verbraucht")
	assert_eq(wb.stock_of("part_nails"), 0, "Nagelbrett verbraucht")
	assert_true(wb.craft_combo("part_bat", "part_nails").is_empty(),
		"ohne Teile keine zweite Kombi")


func test_granate_als_kopf_ist_eine_einmalwaffe() -> void:
	# Ohne Sonderfall war "Granate + Rohr" eine wiederholbare 364-DPS-Waffe
	# (gemessen) — die beste Waffe im Spiel, beliebig oft baubar. Jetzt ist
	# sie ein Schlag, dann ist sie hin.
	var bombe: Dictionary = _db.build_combo("part_pipe", "part_grenade")
	assert_false(bombe.is_empty(), "Rohr-Bombe ist baubar")
	assert_true(bool(bombe.get("single_use", false)), "ist als Einmalwaffe markiert")
	assert_eq(int(bombe.get("durability", 0)), 1, "haelt genau einen Schlag")
	# Und andere Kombis sind es nicht.
	var speer: Dictionary = _db.build_combo("part_broom", "part_knife")
	assert_false(bool(speer.get("single_use", true)), "Speer ist keine Einmalwaffe")
	assert_gt(int(speer.get("durability", 0)), 10, "Speer haelt viele Schlaege")


func test_griff_plus_griff_wird_abgelehnt() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	wb.parts_in_stock["part_pipe"] = 1
	assert_false(_db.can_combine("part_bat", "part_pipe"), "zwei Griffe sind keine Kombi")
	assert_true(wb.craft_combo("part_bat", "part_pipe").is_empty(), "und die Werkbank lehnt ab")


# --- Werkbank: Aufsaetze ----------------------------------------------------
func test_montieren_kostet_geld_und_wirkt_auf_die_waffe() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	GameState.money = 1000
	var vorher: float = float(GameState.weapon_by_id("pistol")["damage"])
	var preis: int = int(_db.attachment("muzzle_suppressor")["craft_cost"])
	assert_true(wb.mount("pistol", "muzzle_suppressor"), "Daempfer montiert")
	assert_eq(GameState.money, 1000 - preis, "Kosten abgebucht")
	assert_lt(float(GameState.weapon_by_id("pistol")["damage"]), vorher,
		"Schaden der Waffe ist gesunken")
	assert_almost_eq(float(GameState.weapon_by_id("pistol")["noise_radius"]), 0.0, 0.001,
		"Waffe ist laut Daten lautlos")


func test_abnehmen_stellt_die_originalwerte_wieder_her() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	GameState.money = 5000
	var original: Dictionary = GameState.weapon_by_id("pistol").duplicate()
	wb.mount("pistol", "muzzle_suppressor")
	assert_true(wb.remove("pistol", "muzzle"), "Daempfer abgenommen")
	assert_almost_eq(float(GameState.weapon_by_id("pistol")["damage"]),
		float(original["damage"]), 0.0001, "Schaden wieder wie vorher")
	assert_almost_eq(float(GameState.weapon_by_id("pistol")["noise_radius"]),
		float(original.get("noise_radius", 60.0)), 0.001, "Laerm wieder wie vorher")


func test_ohne_geld_wird_nicht_montiert() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	GameState.money = 10
	assert_false(wb.mount("pistol", "optic_scope"), "zu teuer")
	assert_eq(GameState.money, 10, "kein Geld abgebucht")
	assert_true(wb.mounted.get("pistol", {}).is_empty(), "nichts montiert")


func test_zweiter_aufsatz_im_selben_slot_ersetzt_den_ersten() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	GameState.money = 5000
	assert_true(wb.mount("pistol", "optic_reddot"), "Red Dot montiert")
	assert_true(wb.mount("pistol", "optic_scope"), "Zielfernrohr montiert")
	var table: Dictionary = wb.mounted["pistol"]
	assert_eq(String(table.get("optic", "")), "optic_scope", "nur das Zielfernrohr bleibt")


func test_nahkampfwaffe_bekommt_keinen_aufsatz() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	GameState.money = 5000
	assert_false(wb.mount("machete", "optic_reddot"), "Machete hat keine Slots")
	assert_false(wb.is_gunsmith_weapon("machete"), "und ist nicht werkbankfaehig")


func test_aufsaetze_ueberleben_speichern_und_laden() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	GameState.money = 5000
	assert_true(wb.mount("pistol", "muzzle_suppressor"))
	SaveSystem.bind_workbench_source(
		func() -> Dictionary: return wb.mounted.duplicate(true),
		func() -> Dictionary: return wb.parts_in_stock.duplicate(true))
	assert_true(SaveSystem.save_game("gut_wb"))
	# Alles wegwerfen und laden.
	wb.mounted.clear()
	GameState.reset_session()
	assert_true(SaveSystem.load_game("gut_wb", Callable()))
	var state: Dictionary = SaveSystem.read_workbench_state("gut_wb")
	assert_false((state.get("attachments", {}) as Dictionary).is_empty(),
		"Spielstand enthaelt die montierten Aufsaetze")
	wb.restore_mounted(state.get("attachments", {}))
	assert_eq(String((wb.mounted.get("pistol", {}) as Dictionary).get("muzzle", "")),
		"muzzle_suppressor", "Daempfer wieder montiert")
	assert_almost_eq(float(GameState.weapon_by_id("pistol")["noise_radius"]), 0.0, 0.001,
		"und die Werte sind wieder gesetzt")
	SaveSystem.bind_workbench_source(Callable(), Callable())
	SaveSystem.delete_save("gut_wb")


func test_gebaute_waffe_ueberlebt_speichern_und_laden() -> void:
	var wb := Workbench.new()
	add_child_autofree(wb)
	var waffe: Dictionary = wb.craft_combo("part_bat", "part_nails")
	assert_false(waffe.is_empty(), "Kombi gebaut")
	var id: String = String(waffe["id"])
	assert_false(GameState.weapon_by_id(id).is_empty(), "liegt im Rad")
	assert_true(SaveSystem.save_game("gut_craft"))
	GameState.reset_session()
	assert_true(GameState.weapon_by_id(id).is_empty(), "nach Reset ist die Kombi weg")
	assert_true(SaveSystem.load_game("gut_craft", Callable()))
	assert_false(GameState.weapon_by_id(id).is_empty(),
		"nach dem Laden ist die gebaute Waffe wieder da")
	SaveSystem.delete_save("gut_craft")
