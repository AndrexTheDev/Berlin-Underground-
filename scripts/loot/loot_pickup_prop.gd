class_name LootPickupProp
extends RigidBody3D
## Einzelner greifbarer 3D-Loot-Gegenstand auf Tischen, Regalen oder dem Boden.
## [E] legt ihn direkt ins Raster-Inventar (bei Ueberfuellung mit klarer Meldung).

var prototype_id: String = "scrap_metal"
var stack_count: int = 1
var _visual: Node3D = null


func _ready() -> void:
	collision_layer = 1 << 1
	collision_mask = (1 << 0) | (1 << 1) | (1 << 5)
	mass = 1.2
	set_meta(&"on_interact", Callable(self, "pickup_by"))


func setup_pickup(p_prototype_id: String, p_count: int = 1) -> void:
	prototype_id = p_prototype_id
	stack_count = maxi(p_count, 1)
	name = "Pickup_%s" % p_prototype_id
	var def: Dictionary = LootDatabase.item_def(prototype_id)
	var mesh_path: String = String(def.get("mesh", ""))
	var tint := Color.from_string(String(def.get("color", "#8a9096")), Color(0.54, 0.56, 0.60))
	var sc_val: float = float(def.get("scale", 0.30))

	if _visual != null:
		_visual.queue_free()
	_visual = Node3D.new()
	add_child(_visual)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.32, 0.24, 0.32)
	col.shape = box
	col.position = Vector3.ZERO
	add_child(col)

	var baked: Mesh = null
	if not mesh_path.is_empty() and ResourceLoader.exists(mesh_path):
		var key: String = "loot_pick_%s" % mesh_path.get_file()
		baked = StreetFurniture.bake_glb(mesh_path, clampf(sc_val * 0.75, 0.16, 0.38), key, 0.0, true, true)
	if baked != null:
		var mi := MeshInstance3D.new()
		mi.mesh = baked
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.65
		mi.material_override = mat
		mi.visibility_range_end = 55.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(mi)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/loot_crate_fallback.glb",
			"", Vector3(0.27, 0.25, 0.40), false, false, true)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mi.material_override = mat
		mi.visibility_range_end = 55.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visual.add_child(mi)


func get_interact_prompt() -> String:
	var label: String = LootDatabase.item_name(prototype_id)
	if stack_count > 1:
		return "[E] Aufheben: %dx %s" % [stack_count, label]
	return "[E] Aufheben: %s" % label


func pickup_by(_player: Node) -> bool:
	GameState.ensure_rpg_systems()
	var inv: LootGridInventory = GameState.loot_inventory
	if inv == null:
		return false
	var res: Dictionary = inv.try_add_item(prototype_id, stack_count)
	var added: int = int(res.get("added", 0))
	if added <= 0:
		LootCoordinator.notify_toast(String(res.get("reason", "Kein Platz im Rucksack!")))
		return false
	AudioDirector.play_at(&"pickup", global_position, 0.55, 1.08)
	var def: Dictionary = LootDatabase.item_def(prototype_id)
	if String(def.get("category", "")) == "cash":
		var cash: int = int(def.get("cash_value", 0)) * added
		if cash > 0:
			inv.remove_item_amount(prototype_id, added)
			GameState.add_money(cash)
			LootCoordinator.notify_toast("+%d EUR Schwarzgeld eingesteckt" % cash)
			if added >= stack_count:
				queue_free()
				return true
	if added >= stack_count:
		LootCoordinator.notify_toast("+%dx %s" % [added, LootDatabase.item_name(prototype_id)])
		queue_free()
		return true
	stack_count -= added
	LootCoordinator.notify_toast("+%dx %s (Rest liegt noch da)" % [added, LootDatabase.item_name(prototype_id)])
	return false
