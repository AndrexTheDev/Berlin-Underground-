class_name InteriorBuilder
extends Node3D
## Begehbare Berliner Gebaeude & Innenraeume aus `data/interiors_catalog.json`.
## Baut Safehouses, Werkstaetten, Spaetis, Praxen, Schmuggel-Depots und
## Altbau-Wohnungen in freie Hof-/Parzellenluecken (ohne `WorldBuilder.reserve_area()`
## zu verändern), moebliert mit CC0-GLBs und bestueckt mit `LootContainer`,
## `LootPickupProp`, `BreakableLootCrate` und `Workbench`-Stationen.

const CATALOG_PATH: String = "res://data/interiors_catalog.json"
const STREAM_IN_RADIUS: float = 380.0
const STREAM_OUT_RADIUS: float = 470.0
const ENTRANCE_LIFT: float = WorldBuilder.SIDEWALK_Y
const SIGN_POOL_SIZE: int = 8
const SIGN_RANGE: float = 26.0
const DOOR_OPEN_RANGE: float = 4.4
const DOOR_CLOSE_RANGE: float = 5.4
const DOOR_GLB_PATH: String = "res://assets/models/animated/props/interior_swing_door.glb"

var entries: Array[Dictionary] = []
var resolved_positions: Dictionary = {}  ## id -> Vector3
var active_nodes: Dictionary = {}        ## id -> Node3D
var workbench_interact_cb: Callable = Callable()
var safehouse_rest_cb: Callable = Callable()
var wardrobe_open_cb: Callable = Callable()
var spaeti_interact_cb: Callable = Callable()
var poi_shop_cb: Callable = Callable()

var _wall_mat: StandardMaterial3D = null
var _floor_mat: StandardMaterial3D = null
var _vc_mat: StandardMaterial3D = null
var _sign_pool: Array[Label3D] = []
var _door_pivots: Dictionary = {}
var _door_scene: PackedScene = null


func _ready() -> void:
	name = "InteriorBuilder"
	_init_materials()
	_init_sign_pool()
	load_catalog()


func _exit_tree() -> void:
	_sign_pool.clear()
	_door_pivots.clear()


func _init_materials() -> void:
	_wall_mat = StandardMaterial3D.new()
	_wall_mat.albedo_color = Color(0.24, 0.25, 0.28)
	_wall_mat.roughness = 0.88

	_floor_mat = StandardMaterial3D.new()
	_floor_mat.albedo_color = Color(0.16, 0.16, 0.18)
	_floor_mat.roughness = 0.92

	_vc_mat = StandardMaterial3D.new()
	_vc_mat.vertex_color_use_as_albedo = true
	_vc_mat.roughness = 0.72


func _init_sign_pool() -> void:
	if not _sign_pool.is_empty():
		return
	for i: int in SIGN_POOL_SIZE:
		var lbl := Label3D.new()
		lbl.name = "InteriorSign_%d" % i
		lbl.visible = false
		lbl.pixel_size = 0.0065
		lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		lbl.no_depth_test = false
		lbl.modulate = Color(0.95, 0.96, 0.98)
		lbl.outline_modulate = Color(0.05, 0.06, 0.08)
		lbl.outline_size = 6
		lbl.font_size = 26
		add_child(lbl)
		_sign_pool.append(lbl)


func load_catalog() -> int:
	entries.clear()
	resolved_positions.clear()
	if not FileAccess.file_exists(CATALOG_PATH):
		return 0
	var raw: String = FileAccess.get_file_as_string(CATALOG_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return 0
	var list: Variant = (parsed as Dictionary).get("interiors", [])
	if not (list is Array):
		return 0
	for item: Variant in list as Array:
		if item is Dictionary:
			var d: Dictionary = (item as Dictionary).duplicate(true)
			entries.append(d)
			var iid: String = String(d.get("id", ""))
			resolved_positions[iid] = _resolve_slot(d)
	return entries.size()


func _resolve_slot(entry: Dictionary) -> Vector3:
	var ax: float = float(entry.get("anchor_x", 0.0))
	var az: float = float(entry.get("anchor_z", 0.0))
	var sz_raw: Array = entry.get("size", [8.0, 7.0]) as Array
	var sx: float = float(sz_raw[0]) if sz_raw.size() > 0 else 8.0
	var sz: float = float(sz_raw[1]) if sz_raw.size() > 1 else 7.0
	for ring: int in range(0, 7):
		var rad: float = float(ring) * 8.0
		var steps: int = 1 if ring == 0 else 10
		for step_idx: int in range(steps):
			var ang: float = float(step_idx) * TAU / float(steps)
			var cx: float = ax + cos(ang) * rad
			var cz: float = az + sin(ang) * rad
			if _is_footprint_free(cx, cz, sx, sz):
				return Vector3(cx, 0.0, cz)
	return Vector3(ax, 0.0, az)


func _is_footprint_free(cx: float, cz: float, sx: float, sz: float) -> bool:
	var hx: float = sx * 0.5 + 1.0
	var hz: float = sz * 0.5 + 1.0
	var ok: bool = true
	for probe: Vector2 in [
		Vector2(cx, cz),
		Vector2(cx - hx, cz - hz),
		Vector2(cx + hx, cz - hz),
		Vector2(cx - hx, cz + hz),
		Vector2(cx + hx, cz + hz),
	]:
		if not BerlinGeo.inside_city(probe.x, probe.y) or WorldBuilder.is_river(probe.x, probe.y) \
				or WorldBuilder.is_street(probe.x, probe.y) or WorldBuilder.is_park_at(probe.x, probe.y):
			ok = false
			break
	if not ok or WorldBuilder.is_reserved_rect(cx, cz, hx, hz):
		return false
	var test_rect := Rect2(cx - hx, cz - hz, hx * 2.0, hz * 2.0)
	var cc: Vector2i = WorldBuilder.world_to_chunk(Vector3(cx, 0.0, cz))
	for p: Dictionary in WorldBuilder.get_parcels(cc.x, cc.y):
		var c: Vector3 = p["center"] as Vector3
		var ps: Vector2 = p["size"] as Vector2
		if test_rect.intersects(Rect2(c.x - ps.x * 0.5, c.z - ps.y * 0.5, ps.x, ps.y)):
			return false
	for other_id: Variant in resolved_positions.keys():
		var op: Vector3 = resolved_positions[other_id] as Vector3
		if Vector2(op.x - cx, op.z - cz).length() < maxf(sx, sz) + 4.0:
			return false
	return true


func update_streaming(player_pos: Vector3) -> void:
	for entry: Dictionary in entries:
		var iid: String = String(entry.get("id", ""))
		var pos: Vector3 = resolved_positions.get(iid, Vector3.ZERO) as Vector3
		var dist: float = Vector2(player_pos.x - pos.x, player_pos.z - pos.z).length()
		if dist <= STREAM_IN_RADIUS and not active_nodes.has(iid):
			_spawn_interior(entry, pos)
		elif dist >= STREAM_OUT_RADIUS and active_nodes.has(iid):
			var node: Node3D = active_nodes[iid] as Node3D
			active_nodes.erase(iid)
			_door_pivots.erase(iid)
			if node != null and is_instance_valid(node):
				node.queue_free()
	_update_entrance_signs(player_pos)
	_update_entrance_doors(player_pos)


func _update_entrance_doors(player_pos: Vector3) -> void:
	for iid: Variant in _door_pivots.keys():
		var rec: Dictionary = _door_pivots[iid] as Dictionary
		var left_leaf: Node3D = rec.get("left") as Node3D
		var right_leaf: Node3D = rec.get("right") as Node3D
		if left_leaf == null or not is_instance_valid(left_leaf):
			continue
		var door_world_pos: Vector3 = left_leaf.global_position
		var dist: float = Vector2(player_pos.x - door_world_pos.x, player_pos.z - door_world_pos.z).length()
		var was_open: bool = bool(rec.get("open", false))
		var want_open: bool = was_open
		if not was_open and dist <= DOOR_OPEN_RANGE:
			want_open = true
		elif was_open and dist >= DOOR_CLOSE_RANGE:
			want_open = false
		if want_open != was_open:
			rec["open"] = want_open
			var prev_tw: Tween = rec.get("tween") as Tween
			if prev_tw != null and prev_tw.is_valid():
				prev_tw.kill()
			var tw := left_leaf.create_tween()
			tw.set_parallel(true)
			tw.set_trans(Tween.TRANS_CUBIC)
			tw.set_ease(Tween.EASE_OUT if want_open else Tween.EASE_IN_OUT)
			tw.tween_property(left_leaf, "rotation:y", -1.42 if want_open else 0.0, 0.36)
			if right_leaf != null and is_instance_valid(right_leaf):
				tw.tween_property(right_leaf, "rotation:y", PI + 1.42 if want_open else PI, 0.36)
			rec["tween"] = tw


func _update_entrance_signs(player_pos: Vector3) -> void:
	if _sign_pool.is_empty():
		return
	var candidates: Array[Dictionary] = []
	for entry: Dictionary in entries:
		var iid: String = String(entry.get("id", ""))
		if not active_nodes.has(iid):
			continue
		var node: Node3D = active_nodes[iid] as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var d: float = player_pos.distance_to(node.position)
		if d <= SIGN_RANGE:
			candidates.append({"dist": d, "entry": entry, "node": node})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"]))
	for i: int in range(_sign_pool.size()):
		var lbl: Label3D = _sign_pool[i]
		if not is_instance_valid(lbl):
			continue
		if i < candidates.size():
			var e: Dictionary = candidates[i]["entry"] as Dictionary
			var n: Node3D = candidates[i]["node"] as Node3D
			var sz_raw: Array = e.get("size", [8.5, 7.0]) as Array
			var sz_z: float = float(sz_raw[1]) if sz_raw.size() > 1 else 7.0
			var height: float = float(e.get("height", 3.4))
			lbl.text = String(e.get("name", "Innenraum"))
			lbl.position = n.position + Vector3(0.0, ENTRANCE_LIFT + minf(height - 0.35, 2.75), sz_z * 0.5 + 0.30)
			lbl.visible = true
		else:
			lbl.visible = false


func build_all() -> int:
	var built: int = 0
	for entry: Dictionary in entries:
		var iid: String = String(entry.get("id", ""))
		if not active_nodes.has(iid):
			var pos: Vector3 = resolved_positions.get(iid, Vector3.ZERO) as Vector3
			_spawn_interior(entry, pos)
			built += 1
	return built


func _spawn_interior(entry: Dictionary, world_pos: Vector3) -> Node3D:
	if _wall_mat == null:
		_init_materials()
	var iid: String = String(entry.get("id", "int"))
	var sz_raw: Array = entry.get("size", [8.5, 7.0]) as Array
	var sx: float = float(sz_raw[0]) if sz_raw.size() > 0 else 8.5
	var sz: float = float(sz_raw[1]) if sz_raw.size() > 1 else 7.0
	var height: float = float(entry.get("height", 3.4))
	var layout: String = String(entry.get("layout", "room"))
	var kind: String = String(entry.get("kind", "apartment"))

	var root := Node3D.new()
	root.name = "Interior_%s" % iid
	var gy: float = maxf(WorldBuilder.ground_height(world_pos.x, world_pos.z), 0.0)
	root.position = Vector3(world_pos.x, gy, world_pos.z)
	add_child(root)
	active_nodes[iid] = root

	var space: InteriorSpace = null
	var inner := Vector2(sx, sz)
	match layout:
		"two_floor":
			space = InteriorSpace.two_floor(inner, height, 3.0, 3.6)
		"labyrinth":
			space = InteriorSpace.labyrinth(Vector2(3.0, sz), 4, Vector2(3.8, 3.8), height)
		_:
			space = InteriorSpace.room(inner, height)

	var body := StaticBody3D.new()
	body.name = "Shell"
	body.collision_layer = 1 << 0
	body.collision_mask = 0
	body.position = Vector3(0.0, ENTRANCE_LIFT, sz * 0.5)
	root.add_child(body)

	for f: Dictionary in space.floors:
		_add_box(body, f["min"] as Vector3, f["max"] as Vector3, _floor_mat, "Floor")
	for c: Dictionary in space.ceilings:
		_add_box(body, c["min"] as Vector3, c["max"] as Vector3, _wall_mat, "Ceiling")
	for w: Dictionary in space.walls:
		_add_box(body, w["min"] as Vector3, w["max"] as Vector3, _wall_mat, "Wall")

	for lp: Dictionary in space.lights:
		var omni := OmniLight3D.new()
		omni.position = lp["pos"] as Vector3
		omni.light_color = Color(1.0, 0.88, 0.68)
		omni.light_energy = 1.6
		omni.omni_range = maxf(sx, sz) * 1.1
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 50.0
		omni.distance_fade_length = 20.0
		omni.shadow_enabled = false
		body.add_child(omni)

	_add_facade_sign(body, entry, height)
	_add_entrance_doors(body, iid)
	_furnish_interior(root, body, entry, kind, sx, sz)
	return root


func _add_entrance_doors(body: Node3D, iid: String) -> void:
	if _door_scene == null and ResourceLoader.exists(DOOR_GLB_PATH):
		_door_scene = load(DOOR_GLB_PATH) as PackedScene
	if _door_scene == null:
		return
	var left := _door_scene.instantiate() as Node3D
	var right := _door_scene.instantiate() as Node3D
	if left == null or right == null:
		return
	left.name = "EntranceDoorLeft"
	left.position = Vector3(-0.88, 0.0, 0.02)
	left.scale = Vector3(0.95, 1.0, 1.0)
	for mi: MeshInstance3D in left.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 95.0
	body.add_child(left)
	right.name = "EntranceDoorRight"
	right.position = Vector3(0.88, 0.0, 0.02)
	right.scale = Vector3(0.95, 1.0, 1.0)
	right.rotation.y = PI
	for mi: MeshInstance3D in right.find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = 95.0
	body.add_child(right)
	_door_pivots[iid] = {"left": left, "right": right, "open": false, "tween": null}


func _add_box(parent: Node3D, bmin: Vector3, bmax: Vector3, mat: Material,
		label: String) -> void:
	var size: Vector3 = (bmax - bmin).abs()
	if size.x < 0.02 or size.y < 0.02 or size.z < 0.02:
		return
	var center: Vector3 = (bmin + bmax) * 0.5
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", size, false, false, true)
	mi.material_override = mat
	mi.position = center
	mi.visibility_range_end = 145.0
	if label == "Floor" or label == "Ceiling":
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = center
	parent.add_child(col)


func _add_facade_sign(body: Node3D, entry: Dictionary, height: float) -> void:
	var c_arr: Array = entry.get("color", [0.4, 0.7, 0.9]) as Array
	var col := Color(
		float(c_arr[0]) if c_arr.size() > 0 else 0.5,
		float(c_arr[1]) if c_arr.size() > 1 else 0.7,
		float(c_arr[2]) if c_arr.size() > 2 else 0.8)
	var sign_mesh := MeshInstance3D.new()
	sign_mesh.name = "EntranceSign"
	sign_mesh.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3(2.4, 0.42, 0.14), false, false, true)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = col
	sm.emission_enabled = true
	sm.emission = col
	sm.emission_energy_multiplier = 2.2
	sign_mesh.material_override = sm
	sign_mesh.position = Vector3(0.0, minf(height - 0.35, 2.75), 0.18)
	sign_mesh.visibility_range_end = 155.0
	sign_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(sign_mesh)
	PoiFacadeBuilder.decorate_facade(body, entry, height,
		float((entry.get("size", [8.0]) as Array)[0]))
	var front_w: float = float((entry.get("size", [8.0]) as Array)[0])
	if front_w >= 6.4:
		for side: float in [-1.0, 1.0]:
			var win := DestructibleGlassPane.new()
			win.name = "ShopWindow_%s" % ("L" if side < 0.0 else "R")
			win.position = Vector3(side * maxf(front_w * 0.29, 2.0), 1.48, 0.14)
			win.setup_pane(Vector2(1.55, 1.45), false, Color(0.52, 0.76, 0.88, 0.28), 38.0)
			for mi: MeshInstance3D in win.find_children("*", "MeshInstance3D", true, false):
				mi.visibility_range_end = 115.0
			body.add_child(win)


func _furnish_interior(root: Node3D, body: StaticBody3D, entry: Dictionary,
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

	if bool(entry.get("has_workbench", false)) and workbench_interact_cb.is_valid():
		var wb_node: Node3D = WeaponBuilder.build_workbench_station()
		wb_node.name = "InteriorWorkbench"
		wb_node.position = Vector3(hx - 0.9, 0.0, mid_z - 0.4)
		wb_node.rotation.y = -PI * 0.5
		wb_node.set_meta(&"on_interact", workbench_interact_cb)
		for part_name: String in ["Body", "UseArea"]:
			var sub: Node = wb_node.get_node_or_null(NodePath(part_name))
			if sub != null:
				sub.set_meta(&"on_interact", workbench_interact_cb)
		body.add_child(wb_node)


func _place_prop(body: StaticBody3D, path: String, pos: Vector3,
		target_h: float, rot_y: float, interact_cb: Callable = Callable()) -> void:
	var key: String = "int_prop_%s_%.2f_%.2f" % [path.get_file(), target_h, rot_y]
	var m: Mesh = StreetFurniture.bake_glb(path, target_h, key, rot_y, true, false)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _vc_mat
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
