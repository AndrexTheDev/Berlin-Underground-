class_name LootGridInventory
extends Node
## GLoot-gestuetztes 2D-Raster-Inventar mit dynamischer Rucksack-Groesse,
## Gewichtslimit, Rotations-Auto-Fit, Stacking, Zerlegung und JSON-Persistenz.

signal inventory_updated()
signal bag_changed(bag_id: String)

const BASE_WEIGHT_KG: float = 16.0

var inventory: Inventory = null
var grid: GridConstraint = null
var weight_constraint: WeightConstraint = null
var equipped_bag_id: String = "bag_none"
var base_cols: int = 5
var base_rows: int = 4
var base_capacity_kg: float = BASE_WEIGHT_KG


func setup(owner_name: String, cols: int = 5, rows: int = 4,
		capacity_kg: float = BASE_WEIGHT_KG) -> void:
	base_cols = maxi(cols, 1)
	base_rows = maxi(rows, 1)
	base_capacity_kg = maxf(capacity_kg, 1.0)
	if inventory == null:
		inventory = Inventory.new()
		inventory.name = owner_name
		add_child(inventory)
		inventory.protoset = LootDatabase.protoset()
		grid = GridConstraint.new()
		grid.name = "GridConstraint"
		grid.size = Vector2i(base_cols, base_rows)
		inventory.add_child(grid)
		weight_constraint = WeightConstraint.new()
		weight_constraint.name = "WeightConstraint"
		weight_constraint.capacity = base_capacity_kg
		inventory.add_child(weight_constraint)
		inventory.item_added.connect(_on_changed)
		inventory.item_removed.connect(_on_changed)
		inventory.item_property_changed.connect(_on_prop_changed)
	else:
		inventory.protoset = LootDatabase.protoset()
		weight_constraint.capacity = maxf(capacity_kg, weight_constraint.get_occupied_space() + 0.01)
		grid.size = Vector2i(base_cols, base_rows)


func _on_changed(_item: InventoryItem) -> void:
	inventory_updated.emit()


func _on_prop_changed(_item: InventoryItem, _prop: String) -> void:
	inventory_updated.emit()


func grid_size() -> Vector2i:
	return grid.size if grid != null else Vector2i(base_cols, base_rows)


func current_weight_kg() -> float:
	return weight_constraint.get_occupied_space() if weight_constraint != null else 0.0


func max_weight_kg() -> float:
	return weight_constraint.capacity if weight_constraint != null else base_capacity_kg


func items() -> Array[InventoryItem]:
	if inventory == null:
		return []
	return inventory.get_items()


func count_item(prototype_id: String) -> int:
	if inventory == null:
		return 0
	var total: int = 0
	for item: InventoryItem in inventory.get_items_with_prototype_id(prototype_id):
		total += item.get_stack_size()
	return total


func has_items(requirements: Dictionary) -> bool:
	for req_id: Variant in requirements.keys():
		var need: int = int(requirements[req_id])
		if count_item(String(req_id)) < need:
			return false
	return true


func remove_item_amount(prototype_id: String, count: int) -> bool:
	if count <= 0:
		return true
	if count_item(prototype_id) < count or inventory == null:
		return false
	var remaining: int = count
	var matches: Array[InventoryItem] = inventory.get_items_with_prototype_id(prototype_id)
	for item: InventoryItem in matches:
		if remaining <= 0:
			break
		var stack: int = item.get_stack_size()
		if stack <= remaining:
			remaining -= stack
			inventory.remove_item(item)
		else:
			item.set_stack_size(stack - remaining)
			remaining = 0
	inventory_updated.emit()
	return remaining == 0


func consume_items(requirements: Dictionary) -> bool:
	if not has_items(requirements):
		return false
	for req_id: Variant in requirements.keys():
		var need: int = int(requirements[req_id])
		if not remove_item_amount(String(req_id), need):
			return false
	return true


func _can_fit_weight(unit_weight: float) -> bool:
	if weight_constraint == null:
		return true
	return weight_constraint.get_occupied_space() + unit_weight <= weight_constraint.capacity - 0.0001


func _find_rotated_or_normal_spot(item: InventoryItem) -> Dictionary:
	var place: Dictionary = grid.find_free_place(item)
	if bool(place.get("success", false)):
		return {"ok": true, "pos": place["position"], "rotated": GridConstraint.is_item_rotated(item)}
	var sz: Vector2i = LootDatabase.item_size(item.get_prototype().get_prototype_id())
	if sz.x == sz.y:
		return {"ok": false}
	var cur_rot: bool = GridConstraint.is_item_rotated(item)
	if cur_rot:
		item.clear_property(GridConstraint._KEY_ROTATED)
	else:
		item.set_property(GridConstraint._KEY_ROTATED, true)
	var rot_place: Dictionary = grid.find_free_place(item)
	if bool(rot_place.get("success", false)):
		return {"ok": true, "pos": rot_place["position"], "rotated": not cur_rot}
	if cur_rot:
		item.set_property(GridConstraint._KEY_ROTATED, true)
	else:
		item.clear_property(GridConstraint._KEY_ROTATED)
	return {"ok": false}


func try_add_item(prototype_id: String, count: int = 1) -> Dictionary:
	if inventory == null or grid == null:
		return {"ok": false, "added": 0, "reason": "Inventar nicht bereit"}
	var def: Dictionary = LootDatabase.item_def(prototype_id)
	if def.is_empty():
		return {"ok": false, "added": 0, "reason": "Unbekanntes Item: %s" % prototype_id}
	var unit_w: float = LootDatabase.item_weight(prototype_id)
	var max_stack: int = LootDatabase.item_max_stack(prototype_id)
	var added: int = 0
	var last_reason: String = ""

	for _i: int in range(maxi(count, 1)):
		if not _can_fit_weight(unit_w):
			last_reason = "Rucksack zu schwer (%.1f/%.1f kg)" % [current_weight_kg(), max_weight_kg()]
			break
		var stacked: bool = false
		if max_stack > 1:
			for existing: InventoryItem in inventory.get_items_with_prototype_id(prototype_id):
				if existing.get_stack_size() < existing.get_max_stack_size():
					existing.set_stack_size(existing.get_stack_size() + 1)
					stacked = true
					added += 1
					break
		if stacked:
			continue
		var new_item := InventoryItem.new(inventory.protoset, prototype_id)
		var spot: Dictionary = _find_rotated_or_normal_spot(new_item)
		if not bool(spot.get("ok", false)):
			last_reason = "Kein Platz im Raster (%dx%d)" % [grid.size.x, grid.size.y]
			break
		if grid.add_item_at(new_item, spot["pos"] as Vector2i):
			added += 1
		else:
			last_reason = "Konnte Item nicht einfuellen"
			break

	if added > 0:
		inventory_updated.emit()
	return {"ok": added == count, "added": added, "reason": last_reason}


func rotate_item(item: InventoryItem) -> bool:
	if grid == null or item == null or not inventory.has_item(item):
		return false
	var ok: bool = grid.rotate_item(item)
	if ok:
		inventory_updated.emit()
	return ok


func transfer_item_to(item: InventoryItem, target: LootGridInventory,
		target_pos: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	if item == null or target == null or inventory == null or not inventory.has_item(item):
		return {"ok": false, "reason": "Ungueltiges Item"}
	var proto_id: String = item.get_prototype().get_prototype_id()
	var unit_w: float = LootDatabase.item_weight(proto_id)
	var count: int = item.get_stack_size()
	if target_pos.x >= 0 and target_pos.y >= 0:
		if not target._can_fit_weight(unit_w * float(count)):
			return {"ok": false, "reason": "Zielinventar zu schwer"}
		if inventory.transfer_autosplitmerge(item, target.inventory):
			return {"ok": true, "moved": count}
		return {"ok": false, "reason": "Kein Platz am Ziel"}
	var moved: int = 0
	for _i: int in range(count):
		var res: Dictionary = target.try_add_item(proto_id, 1)
		if int(res.get("added", 0)) > 0:
			moved += 1
		else:
			break
	if moved > 0:
		if moved >= count:
			inventory.remove_item(item)
		else:
			item.set_stack_size(count - moved)
		inventory_updated.emit()
	return {"ok": moved == count, "moved": moved}


func merge_all_from(source: LootGridInventory) -> int:
	if source == null or source == self:
		return 0
	var moved_total: int = 0
	var snapshot: Array[InventoryItem] = source.items().duplicate()
	for item: InventoryItem in snapshot:
		var res: Dictionary = source.transfer_item_to(item, self)
		moved_total += int(res.get("moved", 0))
	return moved_total


func equip_bag(bag_id: String) -> Dictionary:
	if inventory == null or grid == null or weight_constraint == null:
		return {"ok": false, "reason": "Inventar nicht aktiv"}
	var def: Dictionary = LootDatabase.bag_def(bag_id)
	var target_cols: int = maxi(int(def.get("cols", 5)), 4)
	var target_rows: int = maxi(int(def.get("rows", 4)), 4)
	var target_cap: float = base_capacity_kg + float(def.get("bonus_kg", 0.0))
	if current_weight_kg() > target_cap + 0.001:
		return {"ok": false, "reason": "Zu viel Gewicht (%.1f/%.1f kg) — erst Ballast abwerfen!" % [current_weight_kg(), target_cap]}
	var target_size := Vector2i(target_cols, target_rows)
	var old_size: Vector2i = grid.size
	if target_size.x < old_size.x or target_size.y < old_size.y:
		if not _can_fit_all_in_size(target_size):
			return {"ok": false, "reason": "Gegenstaende passen nicht in %dx%d Raster!" % [target_cols, target_rows]}
	weight_constraint.capacity = maxf(target_cap, current_weight_kg() + 0.001)
	if target_size != old_size:
		_repack_for_size(target_size)
	equipped_bag_id = bag_id
	bag_changed.emit(bag_id)
	inventory_updated.emit()
	return {"ok": true, "bag_id": bag_id, "cols": target_cols, "rows": target_rows, "capacity_kg": target_cap}


func _can_fit_all_in_size(target_size: Vector2i) -> bool:
	var rects: Array[Rect2i] = []
	for item: InventoryItem in items():
		var sz: Vector2i = grid.get_item_size(item)
		var placed: bool = false
		for try_sz: Vector2i in [sz, Vector2i(sz.y, sz.x)]:
			if try_sz.x > target_size.x or try_sz.y > target_size.y:
				continue
			for y: int in range(target_size.y - try_sz.y + 1):
				for x: int in range(target_size.x - try_sz.x + 1):
					var cand := Rect2i(x, y, try_sz.x, try_sz.y)
					var clash: bool = false
					for r: Rect2i in rects:
						if r.intersects(cand):
							clash = true
							break
					if not clash:
						rects.append(cand)
						placed = true
						break
				if placed:
					break
			if placed:
				break
		if not placed:
			return false
	return true


func _repack_for_size(target_size: Vector2i) -> void:
	if target_size.x >= grid.size.x and target_size.y >= grid.size.y:
		grid.size = target_size
		return
	var saved: Array[Dictionary] = []
	for item: InventoryItem in items().duplicate():
		saved.append({
			"id": item.get_prototype().get_prototype_id(),
			"stack": item.get_stack_size(),
		})
		inventory.remove_item(item)
	grid.size = target_size
	for entry: Dictionary in saved:
		try_add_item(String(entry["id"]), int(entry["stack"]))


func sync_wardrobe_bonus(wardrobe: WardrobeSystem) -> void:
	if wardrobe == null:
		return
	var pack_id: String = String(wardrobe.equipped.get("accessory", "none_acc"))
	var desired_bag: String = equipped_bag_id
	if pack_id == "duffel_bag":
		if equipped_bag_id != "bag_tactical":
			desired_bag = "bag_duffel"
	elif pack_id == "backpack_small":
		if equipped_bag_id != "bag_pouch" and equipped_bag_id != "bag_tactical":
			desired_bag = "bag_courier"
	elif equipped_bag_id in ["bag_courier", "bag_duffel"]:
		desired_bag = "bag_none"
	if desired_bag != equipped_bag_id:
		var res: Dictionary = equip_bag(desired_bag)
		if not bool(res.get("ok", false)):
			var def: Dictionary = LootDatabase.bag_def(desired_bag)
			var cap: float = base_capacity_kg + float(def.get("bonus_kg", 0.0))
			if cap >= current_weight_kg():
				weight_constraint.capacity = cap
	var w_bonus: float = wardrobe.carry_bonus_kg()
	var bag_bonus: float = float(LootDatabase.bag_def(equipped_bag_id).get("bonus_kg", 0.0))
	var total_cap: float = base_capacity_kg + maxf(w_bonus, bag_bonus)
	if weight_constraint != null and total_cap > weight_constraint.capacity:
		weight_constraint.capacity = total_cap


func disassemble_item(item: InventoryItem) -> Dictionary:
	if item == null or inventory == null or not inventory.has_item(item):
		return {"ok": false, "reason": "Item nicht gefunden"}
	var proto_id: String = item.get_prototype().get_prototype_id()
	var recipe: Dictionary = LootDatabase.disassemble_recipe(proto_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "Dieses Teil laesst sich nicht zerlegen"}
	var stack: int = item.get_stack_size()
	if stack > 1:
		item.set_stack_size(stack - 1)
	else:
		inventory.remove_item(item)
	var yielded: Dictionary = {}
	var overflow: Array[Dictionary] = []
	for out_id: Variant in recipe.keys():
		var cnt: int = int(recipe[out_id])
		var res: Dictionary = try_add_item(String(out_id), cnt)
		var got: int = int(res.get("added", 0))
		if got > 0:
			yielded[String(out_id)] = got
		if got < cnt:
			overflow.append({"id": String(out_id), "count": cnt - got})
	var tree: SceneTree = get_tree()
	if tree != null:
		var gs: Node = tree.root.get_node_or_null("GameState")
		if gs != null and gs.has_method("record_stat"):
			gs.call("record_stat", "items_disassembled", 1)
	inventory_updated.emit()
	return {"ok": true, "yielded": yielded, "overflow": overflow}


func total_dirty_value() -> int:
	var total: int = 0
	for item: InventoryItem in items():
		var id: String = item.get_prototype().get_prototype_id()
		var def: Dictionary = LootDatabase.item_def(id)
		total += int(def.get("dirty_eur", 0)) * item.get_stack_size()
	return total


func sell_fenceable_items(clean_ratio: float) -> Dictionary:
	var gross: int = 0
	var sold_count: int = 0
	for item: InventoryItem in items().duplicate():
		var id: String = item.get_prototype().get_prototype_id()
		var def: Dictionary = LootDatabase.item_def(id)
		var cat: String = String(def.get("category", ""))
		if cat != "contraband" and cat != "valuable":
			continue
		var price: int = int(def.get("dirty_eur", 0))
		if price <= 0:
			continue
		gross += price * item.get_stack_size()
		sold_count += item.get_stack_size()
		inventory.remove_item(item)
	var laundered: int = int(round(float(gross) * clampf(clean_ratio, 0.25, 0.98)))
	if sold_count > 0:
		inventory_updated.emit()
	return {"sold_items": sold_count, "gross": gross, "clean_eur": laundered}


func sell_single_item(item: InventoryItem, take_clean: bool, rate: float = 0.72) -> Dictionary:
	if item == null or inventory == null or not inventory.has_item(item):
		return {"ok": false, "reason": "Item nicht gefunden"}
	var proto: Variant = item.get_prototype()
	if proto == null:
		return {"ok": false, "reason": "Ungueltiger Prototyp"}
	var id: String = proto.get_prototype_id()
	var def: Dictionary = LootDatabase.item_def(id)
	var cat: String = String(def.get("category", ""))
	if cat != "contraband" and cat != "valuable":
		return {"ok": false, "reason": "Hehler nimmt nur Schmuggelware/Wertsachen"}
	var raw_val: int = int(def.get("clean_eur" if take_clean else "dirty_eur", 0))
	if raw_val <= 0:
		raw_val = int(def.get("dirty_eur", 0))
	if raw_val <= 0:
		return {"ok": false, "reason": "Kein Verkaufswert"}
	var stack: int = item.get_stack_size()
	if stack > 1:
		item.set_stack_size(stack - 1)
	else:
		inventory.remove_item(item)
	var mult: float = clampf(rate, 0.45, 1.35)
	var payout: int = maxi(1, int(roundf(float(raw_val) * mult)))
	inventory_updated.emit()
	return {"ok": true, "payout": payout, "clean": take_clean, "item_id": id}


func confiscate_street_items(fraction: float = 0.35) -> int:
	if inventory == null:
		return 0
	var lost: int = 0
	for item: InventoryItem in items().duplicate():
		if item.get_prototype() == null:
			continue
		var id: String = item.get_prototype().get_prototype_id()
		var cat: String = LootDatabase.item_category(id)
		if cat != "contraband" and cat != "valuable":
			continue
		var stack: int = item.get_stack_size()
		var drop_cnt: int = 0
		for _s: int in range(stack):
			if randf() < fraction:
				drop_cnt += 1
		if drop_cnt <= 0 and float(LootDatabase.item_def(id).get("heat_risk", 0.0)) >= 0.25 and randf() < fraction * 1.4:
			drop_cnt = 1
		if drop_cnt <= 0:
			continue
		if drop_cnt >= stack:
			inventory.remove_item(item)
			lost += stack
		else:
			item.set_stack_size(stack - drop_cnt)
			lost += drop_cnt
	if lost > 0:
		inventory_updated.emit()
	return lost


func total_heat_risk() -> float:
	var risk: float = 0.0
	for item: InventoryItem in items():
		var id: String = item.get_prototype().get_prototype_id()
		var def: Dictionary = LootDatabase.item_def(id)
		risk += float(def.get("heat_risk", 0.0)) * float(item.get_stack_size())
	return clampf(risk, 0.0, 1.5)


func serialize_state() -> Dictionary:
	if inventory == null:
		return {}
	return {
		"equipped_bag_id": equipped_bag_id,
		"base_cols": base_cols,
		"base_rows": base_rows,
		"base_capacity_kg": base_capacity_kg,
		"gloot": inventory.serialize(),
	}


func deserialize_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	base_cols = maxi(int(data.get("base_cols", base_cols)), 1)
	base_rows = maxi(int(data.get("base_rows", base_rows)), 1)
	base_capacity_kg = maxf(float(data.get("base_capacity_kg", base_capacity_kg)), 1.0)
	equipped_bag_id = String(data.get("equipped_bag_id", "bag_none"))
	var gloot_dict: Variant = data.get("gloot", {})
	if gloot_dict is Dictionary and not (gloot_dict as Dictionary).is_empty():
		if inventory == null:
			setup("LootInventory", base_cols, base_rows, base_capacity_kg)
		inventory.deserialize(gloot_dict as Dictionary)
		inventory.protoset = LootDatabase.protoset()
		grid = inventory.get_constraint(GridConstraint)
		weight_constraint = inventory.get_constraint(WeightConstraint)
		if grid == null:
			grid = GridConstraint.new()
			grid.name = "GridConstraint"
			inventory.add_child(grid)
		if weight_constraint == null:
			weight_constraint = WeightConstraint.new()
			weight_constraint.name = "WeightConstraint"
			inventory.add_child(weight_constraint)
		inventory_updated.emit()
		bag_changed.emit(equipped_bag_id)
