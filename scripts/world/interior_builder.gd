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
const InteriorFurnisher := preload("res://scripts/world/interior_furnishing_builder.gd")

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
		lbl.visibility_range_end = 28.0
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
			win.pane_visibility_range_end = 115.0
			win.setup_pane(Vector2(1.55, 1.45), false, Color(0.52, 0.76, 0.88, 0.28), 38.0)
			body.add_child(win)


func _furnish_interior(root: Node3D, body: StaticBody3D, entry: Dictionary,
		kind: String, sx: float, sz: float) -> void:
	var furnisher := InteriorFurnisher.new()
	furnisher.configure(_vc_mat, workbench_interact_cb, safehouse_rest_cb,
		wardrobe_open_cb, spaeti_interact_cb, poi_shop_cb)
	furnisher.furnish_interior(root, body, entry, kind, sx, sz)
