class_name LootContainer
extends StaticBody3D
## Durchsuchbarer 3D-Loot-Behaelter (Kiste, Rucksack, Schrank, Gefrierschrank, Leichentasche).
## Sitzt auf Collision Layer 1 (wird nicht von GravityCarry gegriffen) und oeffnet
## per `on_interact` das Split-Screen-Inventar-Panel.

signal container_emptied(container: LootContainer)

var container_id: String = ""
var container_title: String = "Behaelter"
var loot_inventory: LootGridInventory = null
var transient_drop: bool = false
var disable_collision: bool = false
var _mesh_root: Node3D = null
var _despawn_timer: float = -1.0
var _opened_once: bool = false


func _ready() -> void:
	collision_layer = 0 if disable_collision else (1 << 0)
	collision_mask = 0
	if not disable_collision:
		set_meta(&"on_interact", Callable(self, "_on_interact"))


func _process(delta: float) -> void:
	if _despawn_timer > 0.0:
		_despawn_timer -= delta
		if _despawn_timer <= 0.0:
			queue_free()


func setup_container(p_id: String, p_title: String, p_cols: int = 6, p_rows: int = 5,
		p_mesh_path: String = "res://assets/props/loot/stash_chest.glb",
		p_table: String = "", p_min_items: int = 2, p_max_items: int = 5,
		p_seed: int = 0, p_scale: float = 1.0) -> void:
	container_id = p_id
	container_title = p_title
	name = "LootContainer_%s" % p_id
	collision_layer = 0 if disable_collision else (1 << 0)
	collision_mask = 0

	if loot_inventory == null:
		loot_inventory = LootGridInventory.new()
		loot_inventory.name = "ContainerInventory"
		add_child(loot_inventory)
		loot_inventory.setup("Container_%s" % p_id, p_cols, p_rows, 150.0)
		loot_inventory.inventory_updated.connect(_on_inventory_updated)

	if not disable_collision:
		_build_visual_and_collision(p_mesh_path, p_scale)
	if not p_table.is_empty():
		populate_from_table(p_table, p_min_items, p_max_items, p_seed)


func bind_external_inventory(ext_inv: LootGridInventory) -> void:
	if ext_inv == null:
		return
	if loot_inventory != null and loot_inventory.get_parent() == self:
		loot_inventory.queue_free()
	loot_inventory = ext_inv


func _build_visual_and_collision(mesh_path: String, scale_val: float) -> void:
	if _mesh_root != null:
		_mesh_root.queue_free()
	_mesh_root = Node3D.new()
	_mesh_root.name = "Visual"
	add_child(_mesh_root)

	var col := CollisionShape3D.new()
	col.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(0.72, 0.62, 0.72) * maxf(scale_val, 0.6)
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	add_child(col)

	var baked: Mesh = null
	if not mesh_path.is_empty() and ResourceLoader.exists(mesh_path):
		var key: String = "loot_cont_%s_%.2f" % [mesh_path.get_file(), scale_val]
		baked = StreetFurniture.bake_glb(mesh_path, 0.56 * scale_val, key, 0.0, true, false)
	if baked != null:
		var mi := MeshInstance3D.new()
		mi.mesh = baked
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.72
		mi.material_override = mat
		mi.visibility_range_end = 85.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh_root.add_child(mi)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/loot_crate_fallback.glb",
			"", Vector3(0.73, 0.74, 0.83) * scale_val, false, false, true)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.46, 0.34, 0.22)
		mat.roughness = 0.85
		mi.material_override = mat
		mi.position = Vector3(0.0, 0.24 * scale_val, 0.0)
		mi.visibility_range_end = 85.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh_root.add_child(mi)


func populate_from_table(table_id: String, min_items: int, max_items: int, p_seed: int = 0) -> void:
	if loot_inventory == null:
		return
	var rng := RandomNumberGenerator.new()
	if p_seed != 0:
		rng.seed = p_seed
	else:
		rng.randomize()
	var rolled: Array[Dictionary] = LootDatabase.roll_loot_table(table_id, min_items, max_items, rng)
	for entry: Dictionary in rolled:
		loot_inventory.try_add_item(String(entry["id"]), int(entry["count"]))


func item_count() -> int:
	return loot_inventory.items().size() if loot_inventory != null else 0


func is_empty_container() -> bool:
	return item_count() == 0


func get_interact_prompt() -> String:
	var n: int = item_count()
	if n == 0:
		return "[E] %s (Leer)" % container_title
	return "[E] %s (%d Items)" % [container_title, n]


func _on_inventory_updated() -> void:
	if transient_drop and is_empty_container():
		_despawn_timer = 1.5
		container_emptied.emit(self)


func _on_interact(player: Node) -> void:
	if not _opened_once:
		_opened_once = true
		GameState.record_stat("containers_looted", 1)
	AudioDirector.play_at(&"bsr_deckel", global_position, 0.45, 1.15)
	LootCoordinator.request_open_container(self, player)
