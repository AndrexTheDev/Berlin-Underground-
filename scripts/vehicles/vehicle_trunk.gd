class_name VehicleTrunk
extends RefCounted
## Kofferraum-System fuer jedes Fahrzeug:
##  * Kombiniert ein GLoot-Raster (`LootContainer`) fuer Beute/Items mit einem
##    Waffen-Fach (`weapons`), um jede getragene Waffe (inkl. Munition,
##    Aufsaetze & Tier) im Auto zu verstauen und wieder herauszuholen.

var container: LootContainer = null
var trunk_weapons: Array[Dictionary] = []
var max_weapons: int = 6
var trunk_id: String = ""


static func spec_for_skin(skin: StringName) -> Dictionary:
	match skin:
		&"motorcycle":
			return {"cols": 3, "rows": 3, "kg": 14.0, "weapons": 2, "label": "Motorrad-Tasche"}
		&"sports", &"race":
			return {"cols": 4, "rows": 4, "kg": 24.0, "weapons": 4, "label": "Sportwagen-Kofferraum"}
		&"suv", &"luxury_suv", &"van", &"ambulance", &"bvg":
			return {"cols": 8, "rows": 5, "kg": 65.0, "weapons": 8, "label": "Laderaum"}
		&"truck", &"truck_green", &"truck_red", &"delivery", &"delivery_flat", &"garbage", &"firetruck", &"loader":
			return {"cols": 8, "rows": 6, "kg": 95.0, "weapons": 10, "label": "Ladeflaeche"}
		_:
			return {"cols": 6, "rows": 5, "kg": 45.0, "weapons": 6, "label": "Kofferraum"}


func setup(host: Node, id: String, skin: StringName) -> void:
	trunk_id = id
	var spec: Dictionary = spec_for_skin(skin)
	max_weapons = int(spec["weapons"])
	container = LootContainer.new()
	container.name = "TrunkContainer"
	container.disable_collision = true
	container.collision_layer = 0
	container.collision_mask = 0
	host.add_child(container)
	container.setup_container(
		"trunk_" + id,
		String(spec["label"]),
		int(spec["cols"]),
		int(spec["rows"]),
		"",
		"vehicle_trunk",
		0, 0,
		hash(id),
		float(spec["kg"]))
	restore_from_gamestate()


func store_player_weapon(weapon_id: String) -> Dictionary:
	if weapon_id == "fists" or weapon_id.is_empty():
		return {"ok": false, "reason": "Faeuste koennen nicht verstaut werden."}
	if trunk_weapons.size() >= max_weapons:
		return {"ok": false, "reason": "Waffen-Fach im Kofferraum voll (%d/%d)." % [trunk_weapons.size(), max_weapons]}
	var idx: int = GameState.weapon_index_of(weapon_id)
	if idx < 0:
		return {"ok": false, "reason": "Waffe nicht im Besitz."}
	var w_copy: Dictionary = GameState.WEAPONS[idx].duplicate(true)
	if GameState.workbench_ref != null:
		var mounted_tbl: Variant = GameState.workbench_ref.get("mounted")
		if mounted_tbl is Dictionary and (mounted_tbl as Dictionary).has(weapon_id):
			w_copy["_saved_mounted"] = ((mounted_tbl as Dictionary)[weapon_id] as Dictionary).duplicate(true)
	if GameState.weapon_tiers.has(weapon_id):
		w_copy["_saved_tier"] = int(GameState.weapon_tiers[weapon_id])
	trunk_weapons.append(w_copy)
	GameState.WEAPONS.remove_at(idx)
	if GameState.weapon_index >= GameState.WEAPONS.size():
		GameState.weapon_index = maxi(GameState.WEAPONS.size() - 1, 0)
	if GameState.offhand_weapon_index == idx:
		GameState.offhand_weapon_index = -1
	elif GameState.offhand_weapon_index > idx:
		GameState.offhand_weapon_index -= 1
	GameState.weapon_changed.emit(GameState.weapon_index, GameState.current_weapon())
	GameState.offhand_weapon_changed.emit(GameState.offhand_weapon_index, GameState.current_offhand_weapon())
	save_to_gamestate()
	return {"ok": true, "reason": "%s in Kofferraum gelegt." % String(w_copy.get("name", weapon_id))}


func take_weapon_to_player(slot_idx: int) -> Dictionary:
	if slot_idx < 0 or slot_idx >= trunk_weapons.size():
		return {"ok": false, "reason": "Leeres Fach."}
	var entry: Dictionary = trunk_weapons[slot_idx].duplicate(true)
	var wid: String = String(entry.get("id", ""))
	if not GameState.weapon_by_id(wid).is_empty():
		var add_amt: int = int(entry.get("ammo", -1))
		if add_amt > 0:
			GameState.add_ammo(wid, add_amt)
			trunk_weapons.remove_at(slot_idx)
			save_to_gamestate()
			return {"ok": true, "reason": "+%d Schuss fuer %s entnommen." % [add_amt, String(entry.get("name", wid))]}
		return {"ok": false, "reason": "Bereits ausgeruestet."}
	var saved_tier: int = int(entry.get("_saved_tier", 0))
	var saved_mounted: Variant = entry.get("_saved_mounted", null)
	entry.erase("_saved_tier")
	entry.erase("_saved_mounted")
	GameState.WEAPONS.append(entry)
	if saved_tier > 0:
		GameState.weapon_tiers[wid] = saved_tier
	if saved_mounted is Dictionary and GameState.workbench_ref != null:
		var mounted_tbl: Variant = GameState.workbench_ref.get("mounted")
		if mounted_tbl is Dictionary:
			(mounted_tbl as Dictionary)[wid] = (saved_mounted as Dictionary).duplicate(true)
	trunk_weapons.remove_at(slot_idx)
	GameState.weapon_changed.emit(GameState.weapon_index, GameState.current_weapon())
	save_to_gamestate()
	return {"ok": true, "reason": "%s wieder ausgeruestet." % String(entry.get("name", wid))}


func item_count() -> int:
	if container == null or container.loot_inventory == null:
		return 0
	return container.loot_inventory.items().size()


func serialize_state() -> Dictionary:
	return {
		"grid": container.loot_inventory.serialize_state() if (container != null and container.loot_inventory != null) else {},
		"weapons": trunk_weapons.duplicate(true),
	}


func deserialize_state(raw: Dictionary) -> void:
	if container != null and container.loot_inventory != null and raw.get("grid", {}) is Dictionary:
		container.loot_inventory.deserialize_state(raw["grid"] as Dictionary)
	trunk_weapons.clear()
	var wlist: Variant = raw.get("weapons", [])
	if wlist is Array:
		for item: Variant in wlist as Array:
			if item is Dictionary:
				trunk_weapons.append((item as Dictionary).duplicate(true))


func save_to_gamestate() -> void:
	if trunk_id.is_empty():
		return
	var trunks: Variant = GameState.get("vehicle_trunks")
	if trunks is Dictionary:
		(trunks as Dictionary)[trunk_id] = serialize_state()


func restore_from_gamestate() -> void:
	if trunk_id.is_empty():
		return
	var trunks: Variant = GameState.get("vehicle_trunks")
	if trunks is Dictionary and (trunks as Dictionary).has(trunk_id):
		var raw: Variant = (trunks as Dictionary)[trunk_id]
		if raw is Dictionary:
			deserialize_state(raw as Dictionary)
