class_name FenceSystem
extends RefCounted
## Abgabeorte, Hehler-Kontakte, Preisdynamik, Geldwaesche und Späti-Kauf.

const DATA_PATH := "res://data/fences.json"
const MARKET_ROTATION_SEC: float = 180.0

var fences: Dictionary = {}       ## fence_id -> Dictionary
var demand: Dictionary = {}       ## fence_id -> {category -> float}
var _last_market_step: int = -1


func _init() -> void:
	load_fences()
	reset_market()


func load_fences(path: String = DATA_PATH) -> bool:
	fences.clear()
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var root: Dictionary = json.data as Dictionary
	for raw_f: Variant in root.get("fences", []):
		if not (raw_f is Dictionary):
			continue
		var f: Dictionary = (raw_f as Dictionary).duplicate(true)
		var fid: String = String(f.get("id", ""))
		if not fid.is_empty():
			fences[fid] = f
	return not fences.is_empty()


func reset_market() -> void:
	demand.clear()
	_last_market_step = -1
	for fid: String in fences.keys():
		demand[fid] = {"loot": 1.0, "smuggle": 1.0, "drug_pack": 1.0}


func all_fences() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fid: Variant in fences.keys():
		out.append(fences[fid] as Dictionary)
	return out


func fence_def(fence_id: String) -> Dictionary:
	return fences.get(fence_id, {})


func tick_market(game_time: float) -> void:
	var step: int = int(floor(game_time / MARKET_ROTATION_SEC))
	if step == _last_market_step:
		return
	_last_market_step = step
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(step ^ 0xF31CE)
	for fid: String in fences.keys():
		var d_map: Dictionary = {}
		for cat: String in ["loot", "smuggle", "drug_pack"]:
			d_map[cat] = rng.randf_range(0.80, 1.30)
		demand[fid] = d_map


func can_trade(fence_id: String, wanted_level: int, faction_sys: FactionSystem,
		outfit_tags: Array[String] = []) -> Dictionary:
	var def: Dictionary = fences.get(fence_id, {})
	if def.is_empty():
		return {"ok": false, "reason": "Unbekannter Kontakt"}
	var max_w: int = int(def.get("max_wanted_allowed", 2))
	if wanted_level > max_w:
		return {"ok": false, "reason": "Zu viel Hitze (%d/%d Sterne) — erst abtauchen!" % [wanted_level, max_w]}
	var fid: String = String(def.get("faction_id", ""))
	if not fid.is_empty() and faction_sys != null and faction_sys.is_hostile(fid, outfit_tags):
		return {"ok": false, "reason": "%s ist feindlich — kein Geschäft!" % faction_sys.faction_name(fid)}
	return {"ok": true, "reason": ""}


func quote_item(fence_id: String, item_id: String, take_clean: bool,
		inv: ContrabandInventory, faction_sys: FactionSystem,
		outfit_tags: Array[String] = []) -> int:
	if inv == null:
		return 0
	var f_def: Dictionary = fences.get(fence_id, {})
	var i_def: Dictionary = inv.item_def(item_id)
	if f_def.is_empty() or i_def.is_empty():
		return 0
	var cat: String = String(i_def.get("category", "loot"))
	var accepts: Array = f_def.get("accepts", [])
	if not accepts.has(cat):
		return 0
	var base_val: float = float(i_def.get("base_value_clean" if take_clean else "base_value_dirty", 100))
	var rate: float = float(f_def.get("base_rate", 0.7))
	var d_mult: float = float((demand.get(fence_id, {}) as Dictionary).get(cat, 1.0))
	var fac_id: String = String(f_def.get("faction_id", ""))
	var f_mult: float = faction_sys.price_multiplier(fac_id, outfit_tags) if faction_sys != null else 1.0
	if f_mult <= 0.0:
		return 0
	return maxi(1, int(roundf(base_val * rate * d_mult * f_mult)))


func sell_item(fence_id: String, item_id: String, qty: int, take_clean: bool,
		inv: ContrabandInventory, faction_sys: FactionSystem, wanted_level: int,
		clean_payout_cb: Callable, outfit_tags: Array[String] = [],
		rng: RandomNumberGenerator = null) -> Dictionary:
	var access: Dictionary = can_trade(fence_id, wanted_level, faction_sys, outfit_tags)
	if not bool(access.get("ok", false)):
		return access
	if inv == null or inv.loot_count(item_id) < qty or qty <= 0:
		return {"ok": false, "reason": "Ware fehlt im Beutel"}
	var unit_price: int = quote_item(fence_id, item_id, take_clean, inv, faction_sys, outfit_tags)
	if unit_price <= 0:
		return {"ok": false, "reason": "Dieser Hehler nimmt die Kategorie nicht"}
	var f_def: Dictionary = fences[fence_id]
	var rel: float = float(f_def.get("reliability", 0.9))
	var haggled: bool = false
	var roll: float = rng.randf() if rng != null else randf()
	if roll > rel:
		unit_price = maxi(1, int(roundf(float(unit_price) * 0.85)))
		haggled = true
	if not inv.remove_loot(item_id, qty):
		return {"ok": false, "reason": "Ware fehlt"}
	var total: int = unit_price * qty
	if take_clean:
		if clean_payout_cb.is_valid():
			clean_payout_cb.call(total)
	else:
		inv.add_dirty_cash(total)
	# Nachfrage faellt bei Fluten leicht ab -> verschiedene Spots lohnen sich
	var i_def: Dictionary = inv.item_def(item_id)
	var cat: String = String(i_def.get("category", "loot"))
	var d_map: Dictionary = demand.get(fence_id, {})
	d_map[cat] = maxf(0.65, float(d_map.get(cat, 1.0)) - 0.05 * float(qty))
	demand[fence_id] = d_map
	var fac_id: String = String(f_def.get("faction_id", ""))
	if not fac_id.is_empty() and faction_sys != null:
		faction_sys.change_reputation(fac_id, 2.5 * float(qty), true)
	return {
		"ok": true,
		"payout": total,
		"clean": take_clean,
		"haggled": haggled,
		"reason": "Nachverhandelt (-15 %)" if haggled else "Deal sauber abgeschlossen",
	}


func launder_dirty_cash(fence_id: String, amount: int, inv: ContrabandInventory,
		faction_sys: FactionSystem, wanted_level: int, clean_payout_cb: Callable,
		outfit_tags: Array[String] = []) -> Dictionary:
	var access: Dictionary = can_trade(fence_id, wanted_level, faction_sys, outfit_tags)
	if not bool(access.get("ok", false)):
		return access
	if inv == null or amount <= 0 or inv.dirty_cash < amount:
		return {"ok": false, "reason": "Zu wenig Schwarzgeld"}
	var f_def: Dictionary = fences[fence_id]
	var base_launder: float = float(f_def.get("launder_rate", 0.80))
	var fac_id: String = String(f_def.get("faction_id", ""))
	var tier_bonus: float = 0.0
	if not fac_id.is_empty() and faction_sys != null:
		var t: String = faction_sys.tier_of(fac_id, outfit_tags)
		if t == "allied":
			tier_bonus = 0.07
		elif t == "respected":
			tier_bonus = 0.04
	var rate: float = clampf(base_launder + tier_bonus, 0.55, 0.96)
	if not inv.spend_dirty_cash(amount):
		return {"ok": false, "reason": "Abbuchung fehlgeschlagen"}
	var clean_out: int = maxi(1, int(roundf(float(amount) * rate)))
	if clean_payout_cb.is_valid():
		clean_payout_cb.call(clean_out)
	if not fac_id.is_empty() and faction_sys != null:
		faction_sys.change_reputation(fac_id, 1.5, true)
	return {"ok": true, "clean_received": clean_out, "rate": rate, "reason": "Gewaschen"}
