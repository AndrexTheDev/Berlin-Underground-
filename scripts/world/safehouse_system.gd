class_name SafehouseSystem
extends RefCounted
## Kaufbare Immobilien als Verstecke: Abtauchen, Outfit wechseln,
## Schwarzware/Beute lagern, Heilen & Speichern.

const DATA_PATH := "res://data/safehouses.json"

var catalog: Dictionary = {}       ## safehouse_id -> Dictionary
var owned_ids: Array[String] = []
var active_id: String = ""
var stashes: Dictionary = {}       ## safehouse_id -> {item_id: qty}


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
	for raw_s: Variant in root.get("safehouses", []):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = (raw_s as Dictionary).duplicate(true)
		var sid: String = String(s.get("id", ""))
		if not sid.is_empty():
			catalog[sid] = s
	return not catalog.is_empty()


func reset() -> void:
	owned_ids = []
	active_id = ""
	stashes.clear()
	for sid: Variant in catalog.keys():
		var s: Dictionary = catalog[sid] as Dictionary
		if bool(s.get("owned_by_default", s.get("starter_owned", false))):
			owned_ids.append(String(sid))
			if active_id.is_empty():
				active_id = String(sid)


func all_safehouses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sid: Variant in catalog.keys():
		out.append(catalog[sid] as Dictionary)
	return out


func safehouse_def(safehouse_id: String) -> Dictionary:
	return catalog.get(safehouse_id, {})


func is_owned(safehouse_id: String) -> bool:
	return owned_ids.has(safehouse_id)


func buy_safehouse(safehouse_id: String, try_spend_cb: Callable) -> Dictionary:
	if not catalog.has(safehouse_id):
		return {"ok": false, "reason": "Unbekanntes Objekt"}
	if is_owned(safehouse_id):
		active_id = safehouse_id
		return {"ok": true, "bought": false, "reason": "Bereits in deinem Besitz"}
	var def: Dictionary = catalog[safehouse_id] as Dictionary
	var price: int = int(def.get("price_eur", 0))
	if price > 0:
		if not try_spend_cb.is_valid() or not bool(try_spend_cb.call(price)):
			return {"ok": false, "reason": "Zu wenig sauberes Geld (%d EUR)" % price}
	owned_ids.append(safehouse_id)
	active_id = safehouse_id
	return {"ok": true, "bought": true, "reason": "%s gekauft!" % String(def.get("name", safehouse_id))}


func stash_capacity(safehouse_id: String) -> int:
	var def: Dictionary = catalog.get(safehouse_id, {})
	if def.has("stash_slots"):
		return int(def.get("stash_slots", 12))
	return maxi(1, int(def.get("tier", 1))) * 12


func max_wanted_hide(safehouse_id: String) -> int:
	var def: Dictionary = catalog.get(safehouse_id, {})
	return maxi(1, int(def.get("max_wanted_hide", 2)))


func stash_count(safehouse_id: String) -> int:
	var st: Dictionary = stashes.get(safehouse_id, {})
	var n: int = 0
	for q: Variant in st.values():
		n += maxi(int(q), 0)
	return n


func store_item(safehouse_id: String, item_id: String, qty: int,
		inv: ContrabandInventory) -> Dictionary:
	if not is_owned(safehouse_id) or inv == null or qty <= 0:
		return {"ok": false, "reason": "Versteck nicht verfuegbar"}
	if stash_count(safehouse_id) + qty > stash_capacity(safehouse_id):
		return {"ok": false, "reason": "Lager voll"}
	if not inv.remove_loot(item_id, qty):
		return {"ok": false, "reason": "Nicht genug im Beutel"}
	var st: Dictionary = stashes.get(safehouse_id, {})
	st[item_id] = int(st.get(item_id, 0)) + qty
	stashes[safehouse_id] = st
	return {"ok": true, "reason": "Eingelagert"}


func retrieve_item(safehouse_id: String, item_id: String, qty: int,
		inv: ContrabandInventory, bonus_kg: float = 0.0) -> Dictionary:
	if not is_owned(safehouse_id) or inv == null or qty <= 0:
		return {"ok": false, "reason": "Versteck nicht verfuegbar"}
	var st: Dictionary = stashes.get(safehouse_id, {})
	var have: int = int(st.get(item_id, 0))
	if have < qty:
		return {"ok": false, "reason": "Nicht genug im Lager"}
	if not inv.add_loot(item_id, qty, bonus_kg):
		return {"ok": false, "reason": "Beutel zu schwer"}
	if have - qty <= 0:
		st.erase(item_id)
	else:
		st[item_id] = have - qty
	stashes[safehouse_id] = st
	return {"ok": true, "reason": "Mitgenommen"}


func stash_dict(safehouse_id: String) -> Dictionary:
	return (stashes.get(safehouse_id, {}) as Dictionary).duplicate(true)


func door_world_pos(safehouse_id: String) -> Vector3:
	var def: Dictionary = catalog.get(safehouse_id, {})
	var arr: Array = def.get("world_pos", def.get("door_pos", [0.0, 0.0, 0.0]))
	if arr.size() < 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))


func nearest_owned_door(pos: Vector3) -> String:
	var best_id: String = ""
	var best_d: float = INF
	for sid: String in owned_ids:
		var d: float = pos.distance_to(door_world_pos(sid))
		if d < best_d:
			best_d = d
			best_id = sid
	return best_id


func to_dict() -> Dictionary:
	return {
		"owned_ids": owned_ids.duplicate(),
		"active_id": active_id,
		"stashes": stashes.duplicate(true),
	}


func from_dict(raw: Variant) -> void:
	reset()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	var saved_owned: Variant = d.get("owned_ids", [])
	if saved_owned is Array:
		for v: Variant in (saved_owned as Array):
			var sid: String = String(v)
			if catalog.has(sid) and not owned_ids.has(sid):
				owned_ids.append(sid)
	var act: String = String(d.get("active_id", ""))
	if not act.is_empty() and owned_ids.has(act):
		active_id = act
	var saved_st: Variant = d.get("stashes", {})
	if saved_st is Dictionary:
		for sid_k: Variant in (saved_st as Dictionary).keys():
			var sid: String = String(sid_k)
			if owned_ids.has(sid) and (saved_st as Dictionary)[sid_k] is Dictionary:
				var clean_st: Dictionary = {}
				var raw_st: Dictionary = (saved_st as Dictionary)[sid_k] as Dictionary
				for ik: Variant in raw_st.keys():
					var q: int = clampi(int(raw_st[ik]), 0, 999)
					if q > 0:
						clean_st[String(ik)] = q
				stashes[sid] = clean_st
