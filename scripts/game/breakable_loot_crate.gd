class_name BreakableLootCrate
extends "res://scripts/physics/physics_prop_3d.gd"
## Zerstoerbare Holz-/Versorgungskiste (PhysicsProp3D auf Layer 2):
## Zersplittert bei Schuss-/Nahkampfschaden und wirft Beute-Props auf den Boden.

signal crate_shattered(world_pos: Vector3, table_id: String)

var loot_table: String = "crate_street"
var drop_min: int = 1
var drop_max: int = 3
var _shattered: bool = false


func setup_crate(p_table: String = "crate_street", p_hp: float = 35.0,
		p_mesh_path: String = "res://assets/props/loot/cardboard_box_closed.glb") -> void:
	set_meta(&"no_batch", true)
	prop_id = &"loot_crate"
	loot_table = p_table
	_hp = p_hp
	mass = 24.0
	collision_layer = 1 << 1
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 5)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 0.70, 0.75)
	col.shape = box
	col.position = Vector3.ZERO
	add_child(col)

	var baked: Mesh = null
	if not p_mesh_path.is_empty() and ResourceLoader.exists(p_mesh_path):
		var key: String = "loot_crate_%s" % p_mesh_path.get_file()
		baked = StreetFurniture.bake_glb(p_mesh_path, 0.70, key, 0.0, true, true)
	if baked != null:
		var mi := MeshInstance3D.new()
		mi.mesh = baked
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.82
		mi.material_override = mat
		mi.visibility_range_end = 85.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/loot_crate_fallback.glb",
			"", Vector3(0.80, 1.05, 1.20), false, false, true)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.58, 0.42, 0.24)
		mi.material_override = mat
		mi.visibility_range_end = 85.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func apply_hit(info: Dictionary) -> void:
	if _shattered:
		return
	var dmg: float = float(info.get("damage", 15.0))
	var impulse: Vector3 = info.get("impulse", Vector3.ZERO) as Vector3
	if impulse.length_squared() > 0.001:
		apply_central_impulse(impulse * 0.4)
	_hp -= dmg
	if _hp <= 0.0:
		_shatter()


func _shatter() -> void:
	if _shattered:
		return
	_shattered = true
	var parent: Node = get_parent()
	var origin: Vector3 = global_position
	AudioDirector.play_at(&"wood", origin, 0.85, 0.90)
	crate_shattered.emit(origin, loot_table)
	if parent != null:
		var drops: Array[Dictionary] = LootDatabase.roll_loot_table(loot_table, drop_min, drop_max)
		for idx: int in range(drops.size()):
			var d: Dictionary = drops[idx]
			var prop := LootPickupProp.new()
			parent.add_child(prop)
			prop.setup_pickup(String(d["id"]), int(d["count"]))
			var ang: float = float(idx) * TAU / maxf(float(drops.size()), 1.0)
			prop.global_position = origin + Vector3(cos(ang) * 0.45, 0.45, sin(ang) * 0.45)
	queue_free()
