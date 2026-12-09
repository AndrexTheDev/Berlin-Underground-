class_name ContrabandInventory
extends RefCounted
## Trennung zwischen illegaler Beute/Schwarzware (`loot_bag`), Schwarzgeld
## (`dirty_cash`) und verbrauchsfaehigen Substanzen/Heilmitteln (`substances`).

const DATA_PATH := "res://data/contraband.json"
const BASE_CAPACITY_KG: float = 16.0

var catalog: Dictionary = {}         ## item_id -> Dictionary
var loot_bag: Dictionary = {}        ## item_id -> int qty
var dirty_cash: int = 0
var substances: Dictionary = {}      ## sub_id -> int qty


func _init() -> void:
	load_catalog()
	reset()


func load_catalog(path: String = DATA_PATH) -> bool:
	catalog.clear()
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var root: Dictionary = json.data as Dictionary
	for raw_item: Variant in root.get("items", []):
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = (raw_item as Dictionary).duplicate(true)
		var iid: String = String(item.get("id", ""))
		if not iid.is_empty():
			catalog[iid] = item
	return not catalog.is_empty()


func reset() -> void:
	loot_bag.clear()
	dirty_cash = 0
	substances = {
		"bandage": 1,
		"spaeti_water": 1,
	}


func item_def(item_id: String) -> Dictionary:
	return catalog.get(item_id, {})


func current_weight_kg() -> float:
	var total: float = 0.0
	for item_id: Variant in loot_bag.keys():
		var qty: int = int(loot_bag[item_id])
		if qty <= 0:
			continue
		var def: Dictionary = catalog.get(String(item_id), {})
		total += float(def.get("weight", 1.0)) * float(qty)
	return total


func max_capacity_kg(bonus_kg: float = 0.0) -> float:
	return BASE_CAPACITY_KG + maxf(bonus_kg, 0.0)


func can_fit(item_id: String, qty: int = 1, bonus_kg: float = 0.0) -> bool:
	if qty <= 0 or not catalog.has(item_id):
		return false
	var item_w: float = float((catalog[item_id] as Dictionary).get("weight", 1.0))
	return current_weight_kg() + item_w * float(qty) <= max_capacity_kg(bonus_kg) + 0.001


func add_loot(item_id: String, qty: int = 1, bonus_kg: float = 0.0) -> bool:
	if not can_fit(item_id, qty, bonus_kg):
		return false
	loot_bag[item_id] = int(loot_bag.get(item_id, 0)) + qty
	return true


func remove_loot(item_id: String, qty: int = 1) -> bool:
	if qty <= 0:
		return false
	var have: int = int(loot_bag.get(item_id, 0))
	if have < qty:
		return false
	var rest: int = have - qty
	if rest <= 0:
		loot_bag.erase(item_id)
	else:
		loot_bag[item_id] = rest
	return true


func loot_count(item_id: String) -> int:
	return int(loot_bag.get(item_id, 0))


func total_loot_count() -> int:
	var n: int = 0
	for q: Variant in loot_bag.values():
		n += maxi(int(q), 0)
	return n


func total_heat_risk() -> float:
	var r: float = 0.0
	for item_id: Variant in loot_bag.keys():
		var q: int = int(loot_bag[item_id])
		if q <= 0:
			continue
		var def: Dictionary = catalog.get(String(item_id), {})
		r += float(def.get("heat_risk", 0.05)) * float(q)
	return clampf(r, 0.0, 1.0)


func add_dirty_cash(amount: int) -> void:
	dirty_cash = maxi(0, dirty_cash + amount)


func spend_dirty_cash(amount: int) -> bool:
	if amount <= 0 or amount > dirty_cash:
		return false
	dirty_cash -= amount
	return true


func add_substance(sub_id: String, qty: int = 1) -> void:
	if sub_id.is_empty() or qty <= 0:
		return
	substances[sub_id] = int(substances.get(sub_id, 0)) + qty


func consume_substance(sub_id: String) -> bool:
	var have: int = int(substances.get(sub_id, 0))
	if have <= 0:
		return false
	if have == 1:
		substances.erase(sub_id)
	else:
		substances[sub_id] = have - 1
	return true


func substance_count(sub_id: String) -> int:
	return int(substances.get(sub_id, 0))


## Moderater Verlust auf der Strasse bei K.O./Tod: Stash & sauberes Geld bleiben sicher!
func confiscate_street_risk(dirty_share: float = 0.30) -> Dictionary:
	var lost_dirty: int = int(floor(float(dirty_cash) * clampf(dirty_share, 0.0, 1.0)))
	dirty_cash = maxi(0, dirty_cash - lost_dirty)
	var lost_items: int = total_loot_count()
	loot_bag.clear()
	return {"dirty_lost": lost_dirty, "loot_lost": lost_items}


func to_dict() -> Dictionary:
	return {
		"dirty_cash": dirty_cash,
		"loot_bag": loot_bag.duplicate(true),
		"substances": substances.duplicate(true),
	}


func from_dict(raw: Variant) -> void:
	reset()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	dirty_cash = clampi(int(d.get("dirty_cash", 0)), 0, 999_999_999)
	var bag: Variant = d.get("loot_bag", {})
	if bag is Dictionary:
		for k: Variant in (bag as Dictionary).keys():
			var iid: String = String(k)
			var qty: int = clampi(int((bag as Dictionary)[k]), 0, 9999)
			if qty > 0 and catalog.has(iid):
				loot_bag[iid] = qty
	var subs: Variant = d.get("substances", {})
	if subs is Dictionary:
		substances.clear()
		for k: Variant in (subs as Dictionary).keys():
			var sid: String = String(k)
			var qty: int = clampi(int((subs as Dictionary)[k]), 0, 999)
			if qty > 0:
				substances[sid] = qty
