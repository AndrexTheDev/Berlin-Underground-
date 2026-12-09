class_name LootDatabase
extends RefCounted
## Zentrale Stammdaten fuer das Raster-Inventar-, Pluender- und Ersatzteil-System.
## Haelt genau EINE gecachte `JSON`-Instanz des GLoot-Protosets, damit Drag-and-Drop
## zwischen verschiedenen `CtrlInventoryGrid`-Instanzen dieselbe `protoset`-Referenz nutzt.

const PROTOSET_PATH: String = "res://data/loot_protoset.json"
const TABLES_PATH: String = "res://data/loot_tables.json"

static var _protoset_cache: JSON = null
static var _tables_cache: Dictionary = {}


static func protoset() -> JSON:
	if _protoset_cache != null and _protoset_cache.data is Dictionary:
		return _protoset_cache
	var res: Resource = ResourceLoader.load(PROTOSET_PATH)
	if res is JSON:
		var js: JSON = res as JSON
		if js.data is Dictionary and not (js.data as Dictionary).is_empty():
			_protoset_cache = js
			return _protoset_cache
	var raw: String = FileAccess.get_file_as_string(PROTOSET_PATH)
	var fallback := JSON.new()
	if not raw.is_empty():
		fallback.parse(raw)
	_protoset_cache = fallback
	return _protoset_cache


static func tables() -> Dictionary:
	if not _tables_cache.is_empty():
		return _tables_cache
	var raw: String = FileAccess.get_file_as_string(TABLES_PATH)
	if raw.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		_tables_cache = parsed as Dictionary
	return _tables_cache


static func all_prototype_ids() -> Array[String]:
	var res: Array[String] = []
	var js: JSON = protoset()
	if js != null and js.data is Dictionary:
		for key: Variant in (js.data as Dictionary).keys():
			res.append(String(key))
	res.sort()
	return res


static func item_def(id: String) -> Dictionary:
	var js: JSON = protoset()
	if js != null and js.data is Dictionary:
		var d: Dictionary = js.data as Dictionary
		if d.has(id) and d[id] is Dictionary:
			return d[id] as Dictionary
	return {}


static func item_name(id: String) -> String:
	var def: Dictionary = item_def(id)
	return String(def.get("name", id))


static func item_short(id: String) -> String:
	var def: Dictionary = item_def(id)
	return String(def.get("short", id.left(6).to_upper()))


static func item_size(id: String) -> Vector2i:
	var def: Dictionary = item_def(id)
	var raw: Variant = def.get("size", Vector2i.ONE)
	if raw is Vector2i:
		return raw as Vector2i
	if raw is String:
		var parsed: Variant = str_to_var(String(raw))
		if parsed is Vector2i:
			return parsed as Vector2i
	return Vector2i.ONE


static func item_weight(id: String) -> float:
	var def: Dictionary = item_def(id)
	return maxf(float(def.get("weight", 0.25)), 0.01)


static func item_max_stack(id: String) -> int:
	var def: Dictionary = item_def(id)
	return maxi(int(def.get("max_stack_size", 1)), 1)


static func item_category(id: String) -> String:
	var def: Dictionary = item_def(id)
	return String(def.get("category", "misc"))


static func item_rarity_color(rarity: String) -> Color:
	match rarity:
		"common":
			return Color(0.55, 0.58, 0.62)
		"uncommon":
			return Color(0.28, 0.72, 0.44)
		"rare":
			return Color(0.26, 0.56, 0.92)
		"epic":
			return Color(0.84, 0.56, 0.18)
		_:
			return Color(0.48, 0.50, 0.54)


static func bag_def(bag_id: String) -> Dictionary:
	var bags: Variant = tables().get("bags", {})
	if bags is Dictionary and (bags as Dictionary).has(bag_id):
		return (bags as Dictionary)[bag_id] as Dictionary
	return {"name": "Jackentaschen", "cols": 5, "rows": 4, "bonus_kg": 0.0}


static func disassemble_recipe(item_id: String) -> Dictionary:
	var rec: Variant = tables().get("disassemble", {})
	if rec is Dictionary and (rec as Dictionary).has(item_id):
		var out: Variant = (rec as Dictionary)[item_id]
		if out is Dictionary:
			return out as Dictionary
	return {}


static func attachment_part_cost(att_id: String) -> Dictionary:
	var costs: Variant = tables().get("attachment_part_costs", {})
	if costs is Dictionary and (costs as Dictionary).has(att_id):
		var out: Variant = (costs as Dictionary)[att_id]
		if out is Dictionary:
			return out as Dictionary
	return {}


static func melee_part_recipe(part_id: String) -> Dictionary:
	var rec: Variant = tables().get("melee_part_recipes", {})
	if rec is Dictionary and (rec as Dictionary).has(part_id):
		var out: Variant = (rec as Dictionary)[part_id]
		if out is Dictionary:
			return out as Dictionary
	return {}


static func weapon_upgrade_tiers() -> Array:
	var tiers: Variant = tables().get("weapon_upgrade_tiers", [])
	if tiers is Array:
		return tiers as Array
	return []


static func roll_loot_table(table_id: String, min_items: int, max_items: int,
		rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var r: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var all_tables: Variant = tables().get("loot_tables", {})
	if not (all_tables is Dictionary) or not (all_tables as Dictionary).has(table_id):
		return []
	var pool: Variant = (all_tables as Dictionary)[table_id]
	if not (pool is Array) or (pool as Array).is_empty():
		return []
	var entries: Array = pool as Array
	var total_weight: int = 0
	for entry: Variant in entries:
		if entry is Dictionary:
			total_weight += maxi(int((entry as Dictionary).get("weight", 1)), 1)
	if total_weight <= 0:
		return []
	var picks: int = r.randi_range(maxi(min_items, 0), maxi(max_items, min_items))
	var result: Array[Dictionary] = []
	for _i: int in range(picks):
		var roll: int = r.randi_range(1, total_weight)
		var acc: int = 0
		for entry: Variant in entries:
			if not (entry is Dictionary):
				continue
			var d: Dictionary = entry as Dictionary
			acc += maxi(int(d.get("weight", 1)), 1)
			if roll <= acc:
				var lo: int = maxi(int(d.get("min", 1)), 1)
				var hi: int = maxi(int(d.get("max", lo)), lo)
				var id: String = String(d.get("id", ""))
				if not id.is_empty():
					result.append({"id": id, "count": r.randi_range(lo, hi)})
				break
	return result
