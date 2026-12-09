class_name WorldSpots
extends Node3D
## Physische 3D-Interaktionspunkte in Berlin:
##  * Hehler & Späti-Spots (`data/fences.json`)
##  * Kaufbare Safehouse-Tueren (`data/safehouses.json`)
##  * Versteckte Kiez-Beute-Kisten fuer den schnellen Kriminalitaets-Loop.

signal fence_interact_requested(fence_id: String)
signal safehouse_interact_requested(safehouse_id: String)
signal loot_picked_up(text: String)

var fence_nodes: Dictionary = {}      ## fence_id -> StaticBody3D
var safehouse_nodes: Dictionary = {}  ## safehouse_id -> StaticBody3D
var loot_nodes: Array[StaticBody3D] = []
var pickup_props: Array[LootPickupProp] = []


func setup() -> void:
	clear_all()
	_build_fences()
	_build_safehouses()
	_build_loot_crates()
	_build_tactical_pickups()


func clear_all() -> void:
	for c: Node in get_children():
		c.queue_free()
	fence_nodes.clear()
	safehouse_nodes.clear()
	loot_nodes.clear()
	pickup_props.clear()


func _build_fences() -> void:
	if GameState.fence_sys == null:
		return
	for f: Dictionary in GameState.fence_sys.all_fences():
		var fid: String = String(f.get("id", ""))
		var arr: Array = f.get("world_pos", [0.0, 0.0, 0.0])
		if fid.is_empty() or arr.size() < 3:
			continue
		var raw_pos := Vector3(float(arr[0]), 0.0, float(arr[2]))
		var y: float = WorldBuilder.ground_height(raw_pos.x, raw_pos.z)
		var pos := Vector3(raw_pos.x, y, raw_pos.z)
		var node := _make_kiosk_spot(
			"Fence_" + fid,
			pos,
			Color(0.86, 0.42, 0.14),
			Vector3(1.6, 1.15, 0.85))
		node.set_meta(&"fence_id", fid)
		node.set_meta(&"on_interact", Callable(self, "_on_fence_interacted").bind(fid))
		add_child(node)
		fence_nodes[fid] = node


func _build_safehouses() -> void:
	if GameState.safehouses == null:
		return
	for s: Dictionary in GameState.safehouses.all_safehouses():
		var sid: String = String(s.get("id", ""))
		var door: Vector3 = GameState.safehouses.door_world_pos(sid)
		if sid.is_empty():
			continue
		var y: float = WorldBuilder.ground_height(door.x, door.z)
		var pos := Vector3(door.x, y, door.z)
		var node := _make_kiosk_spot(
			"Safehouse_" + sid,
			pos,
			Color(0.24, 0.78, 0.48),
			Vector3(1.1, 2.2, 0.35))
		node.set_meta(&"safehouse_id", sid)
		node.set_meta(&"on_interact", Callable(self, "_on_safehouse_interacted").bind(sid))
		add_child(node)
		safehouse_nodes[sid] = node


func _build_loot_crates() -> void:
	var spots: Array[Dictionary] = [
		{"pos": Vector3(20.0, 0.0, -28.0), "item": "stolen_phone", "cash": 85},
		{"pos": Vector3(-36.0, 0.0, 42.0), "item": "copper_cable", "cash": 60},
		{"pos": Vector3(95.0, 0.0, -70.0), "item": "car_parts", "cash": 95},
		{"pos": Vector3(-140.0, 0.0, 210.0), "item": "weed_brick", "cash": 110},
		{"pos": Vector3(240.0, 0.0, -180.0), "item": "watch_luxury", "cash": 140},
		{"pos": Vector3(-390.0, 0.0, 290.0), "item": "coke_brick", "cash": 210},
	]
	for i: int in spots.size():
		var sp: Dictionary = spots[i]
		var p: Vector3 = sp["pos"] as Vector3
		p.y = WorldBuilder.ground_height(p.x, p.z)
		var crate := _make_kiosk_spot(
			"LootCrate_%d" % i,
			p,
			Color(0.92, 0.76, 0.18),
			Vector3(0.75, 0.65, 0.75))
		crate.set_meta(&"on_interact", Callable(self, "_on_loot_interacted").bind(
			crate, String(sp["item"]), int(sp["cash"])))
		add_child(crate)
		loot_nodes.append(crate)


func _build_tactical_pickups() -> void:
	var drops: Array[Dictionary] = [
		{"pos": Vector3(14.0, 0.0, -18.0), "id": "ammo_9mm", "count": 1},
		{"pos": Vector3(-42.0, 0.0, 18.0), "id": "med_first_aid", "count": 1},
		{"pos": Vector3(115.0, 0.0, 62.0), "id": "tactical_flash", "count": 1},
		{"pos": Vector3(-165.0, 0.0, 1410.0), "id": "ammo_smg", "count": 1},
		{"pos": Vector3(1120.0, 0.0, 510.0), "id": "ammo_shells", "count": 1},
		{"pos": Vector3(1080.0, 0.0, 3080.0), "id": "flamer_nozzle", "count": 1},
	]
	for d: Dictionary in drops:
		var pos: Vector3 = d["pos"] as Vector3
		pos.y = WorldBuilder.ground_height(pos.x, pos.z) + 0.16
		var prop := LootPickupProp.new()
		prop.position = pos
		prop.freeze = true
		add_child(prop)
		prop.setup_pickup(String(d["id"]), int(d["count"]))
		pickup_props.append(prop)


func _make_kiosk_spot(spot_name: String, pos: Vector3, accent: Color,
		box_size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = spot_name
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box_size
	cs.shape = shape
	cs.position = Vector3(0.0, box_size.y * 0.5, 0.0)
	body.add_child(cs)

	var mi := MeshInstance3D.new()
	mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", box_size, false, false, true)
	mi.position = Vector3(0.0, box_size.y * 0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = accent.darkened(0.45)
	mat.roughness = 0.72
	mi.material_override = mat
	mi.visibility_range_end = 95.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)

	var beacon := MeshInstance3D.new()
	beacon.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/props/kiosk_beacon.glb",
		"", Vector3.ONE, false, false, true)
	beacon.position = Vector3(0.0, box_size.y + 0.25, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = accent
	bmat.emission_enabled = true
	bmat.emission = accent
	bmat.emission_energy_multiplier = 1.6
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon.material_override = bmat
	beacon.visibility_range_end = 130.0
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(beacon)

	body.set_meta(&"interactive", true)
	return body


func _on_fence_interacted(_by: Node3D, fence_id: String) -> void:
	fence_interact_requested.emit(fence_id)


func _on_safehouse_interacted(_by: Node3D, safehouse_id: String) -> void:
	safehouse_interact_requested.emit(safehouse_id)


func _on_loot_interacted(_by: Node3D, crate: StaticBody3D, item_id: String, cash: int) -> void:
	if GameState.inventory == null:
		return
	var bonus_kg: float = GameState.wardrobe.carry_bonus_kg() if GameState.wardrobe != null else 0.0
	var added: bool = GameState.inventory.add_loot(item_id, 1, bonus_kg)
	if GameState.loot_inventory != null:
		GameState.loot_inventory.try_add_item(item_id, 1)
		GameState.loot_inventory.try_add_item("scrap_metal", 1)
	GameState.inventory.add_dirty_cash(cash)
	var def: Dictionary = GameState.inventory.item_def(item_id)
	var msg: String = "+%d EUR Schwarzgeld" % cash
	if added:
		msg += " & %s" % String(def.get("name", item_id))
	else:
		msg += " (Beutel voll fuer %s)" % String(def.get("name", item_id))
	GameState.rpg_state_changed.emit()
	loot_picked_up.emit(msg)
	if added and crate != null and is_instance_valid(crate):
		crate.queue_free()
