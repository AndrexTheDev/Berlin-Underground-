class_name InteriorFurnishingBuilder
extends RefCounted
## Archetype-specific furniture, loot and interaction setup for interior shells.

var vc_mat: StandardMaterial3D = null
var workbench_cb: Callable = Callable()
var safehouse_rest_cb: Callable = Callable()
var wardrobe_open_cb: Callable = Callable()
var spaeti_interact_cb: Callable = Callable()
var poi_shop_cb: Callable = Callable()


func configure(material: StandardMaterial3D, workbench_callback: Callable,
		rest_callback: Callable, wardrobe_callback: Callable,
		spaeti_callback: Callable, shop_callback: Callable) -> void:
	vc_mat = material
	workbench_cb = workbench_callback
	safehouse_rest_cb = rest_callback
	wardrobe_open_cb = wardrobe_callback
	spaeti_interact_cb = spaeti_callback
	poi_shop_cb = shop_callback


func furnish_interior(root: Node3D, body: StaticBody3D, entry: Dictionary,
		kind: String, sx: float, sz: float) -> void:
	var iid: String = String(entry.get("id", "int"))
	var title: String = String(entry.get("name", "Innenraum"))
	var table_id: String = String(entry.get("loot_table", "apartment"))
	var hx: float = maxf(sx * 0.5 - 1.0, 1.4)
	var back_z: float = -sz + 1.1
	var mid_z: float = -sz * 0.5

	match kind:
		"safehouse":
			var sh_id: String = String(entry.get("safehouse_id", "sh_alex_unterschlupf"))
			var rest_cb: Callable = safehouse_rest_cb.bind(sh_id) if safehouse_rest_cb.is_valid() else Callable()
			var bed_mesh: String = "res://assets/props/interior/bedDouble.glb" if sx >= 9.5 \
				else "res://assets/props/interior/bed_single.glb"
			_place_prop(body, bed_mesh,
				Vector3(-hx + 0.75, 0.0, back_z + 0.75), 0.74, 0.0, rest_cb)
			_place_prop(body, "res://assets/props/interior/coat_rack.glb",
				Vector3(-hx + 0.25, 0.0, -1.2), 1.72, 0.0, wardrobe_open_cb)
			_place_prop(body, "res://assets/props/interior/sofa.glb",
				Vector3(hx - 0.85, 0.0, mid_z), 0.82, -PI * 0.5)
			_place_prop(body, "res://assets/props/interior/chairModernCushion.glb",
				Vector3(0.4, 0.0, mid_z + 0.9), 0.78, -2.4)
			_place_prop(body, "res://assets/props/interior/lampRoundFloor.glb",
				Vector3(hx - 0.35, 0.0, back_z + 0.35), 1.68, 0.0)
			_place_prop(body, "res://assets/props/interior/rug_rect.glb",
				Vector3(0.0, 0.02, mid_z), 0.04, 0.0)
			_place_prop(body, "res://assets/props/interior/tv_cabinet.glb",
				Vector3(0.0, 0.0, back_z), 0.68, 0.0)
			_place_prop(body, "res://assets/props/interior/tv_modern.glb",
				Vector3(0.0, 0.68, back_z), 0.55, 0.0)
			_place_prop(body, "res://assets/props/interior/kitchenBar.glb",
				Vector3(hx - 0.5, 0.0, -1.35), 0.92, -PI * 0.5)
			_place_prop(body, "res://assets/props/interior/fridge.glb",
				Vector3(hx - 0.3, 0.0, back_z + 1.15), 1.75, -PI * 0.5)
			_place_prop(body, "res://assets/props/berlin_city/quaternius_detail/Houseplant_2.glb",
				Vector3(-hx + 0.3, 0.0, back_z + 0.25), 0.85, 0.0)
			_place_prop(body, "res://assets/props/berlin_city/food/cup-coffee.glb",
				Vector3(hx - 0.5, 0.92, -1.35), 0.16, 0.2)
			GameState.ensure_rpg_systems()
			_place_container(body, "%s_stash" % iid, "Safehouse-Versteck",
				10, 8, "res://assets/props/loot/stash_chest.glb", "",
				Vector3(-hx + 0.6, 0.0, mid_z + 0.8), 1.0, GameState.stash_inventory)
		"workshop":
			_place_prop(body, "res://assets/props/interior/table.glb",
				Vector3(-hx + 0.8, 0.0, mid_z), 0.78, 0.0)
			_place_prop(body, "res://assets/props/interior/drawer_table.glb",
				Vector3(hx - 0.6, 0.0, back_z + 0.4), 0.84, 0.0)
			_place_prop(body, "res://assets/props/interior/computerScreen.glb",
				Vector3(hx - 0.6, 0.84, back_z + 0.3), 0.42, 0.0)
			_place_prop(body, "res://assets/props/interior/computerKeyboard.glb",
				Vector3(hx - 0.6, 0.84, back_z + 0.56), 0.06, 0.0)
			_place_prop(body, "res://assets/props/interior/coat_rack.glb",
				Vector3(-hx + 0.2, 0.0, -1.2), 1.7, 0.0, wardrobe_open_cb)
			_place_prop(body, "res://assets/vehicles/models/wheel-default.glb",
				Vector3(-hx + 0.38, 0.0, back_z + 0.38), 0.65, 0.3)
			_place_container(body, "%s_parts" % iid, "Werkzeug- & Teileschrank",
				6, 5, "res://assets/props/loot/stash_chest.glb", table_id,
				Vector3(hx - 0.6, 0.0, mid_z), 1.0)
			_place_crate(root, body.position + Vector3(0.0, 0.05, back_z + 0.8), "workshop")
			_place_pickup(root, body.position + Vector3(-hx + 0.8, 0.88, mid_z), "weapon_parts")
		"spaeti":
			var spaeti_fid: String = String(entry.get("fence_id", "fence_kotti_spaeti"))
			var counter_cb: Callable = spaeti_interact_cb.bind(spaeti_fid) \
				if spaeti_interact_cb.is_valid() else Callable()
			_place_prop(body, "res://assets/props/interior/counter_bar.glb",
				Vector3(-0.6, 0.0, mid_z - 0.5), 1.02, 0.0, counter_cb)
			_place_prop(body, "res://assets/props/berlin_city/mini_market/cash-register.glb",
				Vector3(-0.2, 1.02, mid_z - 0.5), 0.36, 0.0)
			_place_prop(body, "res://assets/props/interior/fridge.glb",
				Vector3(hx - 0.4, 0.0, back_z + 0.4), 1.80, 0.0)
			_place_prop(body, "res://assets/props/berlin_city/mini_market/freezer.glb",
				Vector3(0.1, 0.0, back_z + 0.45), 0.90, 0.0)
			_place_prop(body, "res://assets/props/berlin_city/mini_market/bottle-return.glb",
				Vector3(-hx + 0.45, 0.0, mid_z + 0.6), 1.65, PI * 0.5)
			_place_prop(body, "res://assets/props/berlin_city/mini_market/shopping-basket.glb",
				Vector3(-0.9, 0.0, mid_z + 0.35), 0.28, 0.3)
			_place_prop(body, "res://assets/props/interior/stool_bar.glb",
				Vector3(-0.6, 0.0, mid_z + 0.55), 0.72, 0.0)
			_place_prop(body, "res://assets/props/interior/bookcase_closed.glb",
				Vector3(-hx + 0.4, 0.0, back_z + 0.4), 1.85, 0.0)
			_place_prop(body, "res://assets/props/interior/lampRoundFloor.glb",
				Vector3(hx - 0.35, 0.0, -1.3), 1.65, 0.0)
			_place_container(body, "%s_cooler" % iid, "Späti-Kühlregal",
				6, 5, "res://assets/props/loot/cardboard_box_open.glb", table_id,
				Vector3(0.9, 0.0, back_z + 0.6), 1.0)
			_place_pickup(root, body.position + Vector3(-0.6, 1.06, mid_z - 0.5), "drink_beer")
		"medical":
			var med_cb: Callable = poi_shop_cb.bind(title, "medical") if poi_shop_cb.is_valid() else Callable()
			_place_prop(body, "res://assets/props/interior/bed_single.glb",
				Vector3(hx - 0.7, 0.0, back_z + 0.7), 0.75, 0.0)
			_place_prop(body, "res://assets/props/interior/desk.glb",
				Vector3(-hx + 0.9, 0.0, mid_z), 0.76, 0.0, med_cb)
			_place_prop(body, "res://assets/props/interior/computerScreen.glb",
				Vector3(-hx + 0.9, 0.76, mid_z - 0.14), 0.42, 0.0)
			_place_prop(body, "res://assets/props/interior/computerKeyboard.glb",
				Vector3(-hx + 0.9, 0.76, mid_z + 0.14), 0.06, 0.0)
			_place_prop(body, "res://assets/props/interior/chair_desk.glb",
				Vector3(-hx + 0.9, 0.0, mid_z + 0.7), 0.88, PI)
			_place_prop(body, "res://assets/props/interior/potted_plant.glb",
				Vector3(hx - 0.2, 0.0, -1.2), 1.05, 0.0)
			_place_container(body, "%s_meds" % iid, "Medizin- & Verbandsschrank",
				6, 5, "res://assets/props/loot/first_aid_hard.glb", table_id,
				Vector3(0.0, 0.0, back_z + 0.4), 1.2)
			_place_pickup(root, body.position + Vector3(-hx + 0.9, 0.85, mid_z), "med_bandage")
		"armory":
			var arm_cb: Callable = poi_shop_cb.bind(title, "armory") if poi_shop_cb.is_valid() else Callable()
			_place_prop(body, "res://assets/props/interior/counter_bar.glb",
				Vector3(-0.5, 0.0, mid_z - 0.4), 1.02, 0.0, arm_cb)
			_place_prop(body, "res://assets/props/interior/table.glb",
				Vector3(hx - 0.8, 0.0, back_z + 0.5), 0.78, 0.0)
			_place_prop(body, "res://assets/props/interior/bookcase_closed.glb",
				Vector3(-hx + 0.4, 0.0, back_z + 0.4), 1.85, 0.0)
			_place_prop(body, "res://assets/props/interior/coat_rack.glb",
				Vector3(-hx + 0.25, 0.0, -1.2), 1.72, 0.0, wardrobe_open_cb)
			_place_container(body, "%s_armory" % iid, "Waffen- & Ausruestungskiste",
				7, 6, "res://assets/props/poi/Lootbox.glb", table_id,
				Vector3(0.8, 0.0, back_z + 0.6), 0.9)
			_place_crate(root, body.position + Vector3(-hx + 0.9, 0.05, back_z + 0.8), "contraband")
			_place_pickup(root, body.position + Vector3(-0.5, 1.06, mid_z - 0.4), "ammo_pistol")
		"market":
			var mkt_cb: Callable = poi_shop_cb.bind(title, "market") if poi_shop_cb.is_valid() else Callable()
			_place_prop(body, "res://assets/props/interior/counter_bar.glb",
				Vector3(-0.4, 0.0, mid_z - 0.4), 1.02, 0.0, mkt_cb)
			_place_prop(body, "res://assets/props/berlin_city/mini_market/cash-register.glb",
				Vector3(-0.1, 1.02, mid_z - 0.4), 0.36, 0.0)
			_place_prop(body, "res://assets/props/berlin_city/mini_market/freezer.glb",
				Vector3(0.2, 0.0, back_z + 0.5), 0.90, 0.0)
			_place_prop(body, "res://assets/props/berlin_city/mini_market/shopping-basket.glb",
				Vector3(-hx + 0.5, 0.0, mid_z + 0.4), 0.28, 0.0)
			_place_prop(body, "res://assets/props/interior/fridge.glb",
				Vector3(hx - 0.4, 0.0, back_z + 0.4), 1.80, 0.0)
			_place_prop(body, "res://assets/props/interior/bookcase_open.glb",
				Vector3(-hx + 0.4, 0.0, back_z + 0.4), 1.85, 0.0)
			_place_prop(body, "res://assets/props/interior/stool_bar.glb",
				Vector3(-0.4, 0.0, mid_z + 0.55), 0.72, 0.0)
			_place_container(body, "%s_market" % iid, "Basar-Lagerkiste",
				6, 5, "res://assets/props/loot/cardboard_box_open.glb", table_id,
				Vector3(0.9, 0.0, back_z + 0.6), 1.0)
			_place_pickup(root, body.position + Vector3(-0.4, 1.06, mid_z - 0.4), "drink_beer")
		"stash":
			_place_prop(body, "res://assets/props/interior/table.glb",
				Vector3(0.0, 0.0, mid_z), 0.78, 0.0)
			_place_prop(body, "res://assets/props/interior/bookcase_open.glb",
				Vector3(-hx + 0.4, 0.0, back_z + 0.3), 1.85, 0.0)
			_place_prop(body, "res://assets/props/interior/books.glb",
				Vector3(0.25, 0.78, mid_z), 0.18, 0.4)
			_place_container(body, "%s_smuggle" % iid, title,
				7, 6, "res://assets/props/loot/duffel_bag.glb", table_id,
				Vector3(hx - 0.7, 0.0, back_z + 0.7), 1.15)
			_place_crate(root, body.position + Vector3(-hx + 1.2, 0.05, mid_z + 0.8), "contraband")
			_place_pickup(root, body.position + Vector3(0.0, 0.86, mid_z), "dirty_bundle")
		_:
			_place_prop(body, "res://assets/props/interior/sofa.glb",
				Vector3(-hx + 1.0, 0.0, mid_z), 0.82, PI * 0.5)
			_place_prop(body, "res://assets/props/interior/chairModernCushion.glb",
				Vector3(0.0, 0.0, mid_z + 0.95), 0.78, PI)
			_place_prop(body, "res://assets/props/interior/lampRoundFloor.glb",
				Vector3(-hx + 0.35, 0.0, -1.2), 1.65, 0.0)
			_place_prop(body, "res://assets/props/interior/rug_rect.glb",
				Vector3(0.0, 0.02, mid_z), 0.04, 0.0)
			_place_prop(body, "res://assets/props/interior/bed_single.glb",
				Vector3(hx - 0.7, 0.0, back_z + 0.7), 0.72, 0.0)
			_place_prop(body, "res://assets/props/interior/tv_cabinet.glb",
				Vector3(0.0, 0.0, back_z), 0.68, 0.0)
			_place_prop(body, "res://assets/props/interior/books.glb",
				Vector3(0.45, 0.68, back_z), 0.18, -0.3)
			_place_prop(body, "res://assets/props/berlin_city/quaternius_detail/Houseplant_2.glb",
				Vector3(hx - 0.3, 0.0, -1.2), 0.85, 0.0)
			_place_prop(body, "res://assets/props/berlin_city/food/bag.glb",
				Vector3(-0.7, 0.0, mid_z + 0.2), 0.55, 0.4)
			_place_container(body, "%s_drawer" % iid, "Kommode & Kiez-Kasse",
				6, 4, "res://assets/props/loot/backpack.glb", table_id,
				Vector3(-hx + 0.5, 0.0, back_z + 0.5), 1.05)

	if bool(entry.get("has_workbench", false)) and workbench_cb.is_valid():
		var wb_node: Node3D = WeaponBuilder.build_workbench_station()
		wb_node.name = "InteriorWorkbench"
		wb_node.position = Vector3(hx - 0.9, 0.0, mid_z - 0.4)
		wb_node.rotation.y = -PI * 0.5
		wb_node.set_meta(&"on_interact", workbench_cb)
		for part_name: String in ["Body", "UseArea"]:
			var sub: Node = wb_node.get_node_or_null(NodePath(part_name))
			if sub != null:
				sub.set_meta(&"on_interact", workbench_cb)
		body.add_child(wb_node)


func _place_prop(body: StaticBody3D, path: String, pos: Vector3,
		target_h: float, rot_y: float, interact_cb: Callable = Callable()) -> void:
	var key: String = "int_prop_%s_%.2f_%.2f" % [path.get_file(), target_h, rot_y]
	var m: Mesh = StreetFurniture.bake_glb(path, target_h, key, rot_y, true, false)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = vc_mat
	mi.position = pos
	mi.visibility_range_end = 85.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	var aabb: AABB = m.get_aabb()
	if aabb.size.y >= 0.14 and aabb.size.x >= 0.10 and aabb.size.z >= 0.10:
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(aabb.size.x * 0.92, 0.15), aabb.size.y, maxf(aabb.size.z * 0.92, 0.15))
		var col := CollisionShape3D.new()
		col.shape = box
		if interact_cb.is_valid():
			var ibody := StaticBody3D.new()
			ibody.name = "Interact_%s" % path.get_file().get_basename()
			ibody.collision_layer = 1 << 0
			ibody.collision_mask = 0
			ibody.position = pos
			ibody.set_meta(&"on_interact", interact_cb)
			col.position = aabb.get_center()
			ibody.add_child(col)
			body.add_child(ibody)
		else:
			col.position = pos + aabb.get_center()
			body.add_child(col)


func _place_container(parent: Node3D, cid: String, title: String, cols: int, rows: int,
		mesh_path: String, table_id: String, pos: Vector3, sc: float,
		external_inv: LootGridInventory = null) -> void:
	var cont := LootContainer.new()
	parent.add_child(cont)
	var has_saved: bool = external_inv == null and GameState.container_states.has(cid)
	cont.setup_container(cid, title, cols, rows, mesh_path,
		"" if (external_inv != null or has_saved) else table_id, 2, 5, hash(cid), sc)
	cont.position = pos
	if external_inv != null:
		cont.bind_external_inventory(external_inv)
	elif cont.loot_inventory != null:
		if has_saved:
			cont.loot_inventory.deserialize_state(GameState.container_states[cid] as Dictionary)
		else:
			GameState.container_states[cid] = cont.loot_inventory.serialize_state()
		cont.loot_inventory.inventory_updated.connect(func() -> void:
			if is_instance_valid(cont) and cont.loot_inventory != null:
				GameState.container_states[cid] = cont.loot_inventory.serialize_state())


func _place_crate(parent: Node3D, pos: Vector3, table_id: String) -> void:
	var crate := BreakableLootCrate.new()
	parent.add_child(crate)
	crate.position = pos + Vector3(0.0, 0.35, 0.0)
	crate.setup_crate(table_id, 30.0)


func _place_pickup(parent: Node3D, pos: Vector3, proto_id: String) -> void:
	var pick := LootPickupProp.new()
	parent.add_child(pick)
	pick.position = pos + Vector3(0.0, 0.14, 0.0)
	pick.setup_pickup(proto_id, 1)
