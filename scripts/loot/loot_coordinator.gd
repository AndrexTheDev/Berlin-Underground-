class_name LootCoordinator
extends RefCounted
## Leichtgewichtige Schaltstelle zwischen Pluender-Welt (LootContainer, NPC-Leichen,
## lose Props), Spieler-Inventar und DayZ-Split-UI — ohne extra Autoload und ohne
## `humanoid_actor.gd` ueber das Zeilenlimit zu erweitern.

const MAX_TRANSIENT_DROPS: int = 18

static var _loot_panel: Node = null
static var _hud: Node = null
static var _world_drop_parent: Node3D = null


static func register_ui(loot_panel: Node, hud: Node, drop_parent: Node3D) -> void:
	_loot_panel = loot_panel
	_hud = hud
	_world_drop_parent = drop_parent


static func clear_refs() -> void:
	_loot_panel = null
	_hud = null
	_world_drop_parent = null


static func notify_toast(msg: String) -> void:
	if msg.is_empty():
		return
	if _hud != null and is_instance_valid(_hud) and _hud.has_method("show_toast"):
		_hud.call("show_toast", msg)


static func request_open_container(container: LootContainer, _player: Node = null) -> void:
	if container == null or not is_instance_valid(container):
		return
	if _loot_panel != null and is_instance_valid(_loot_panel) \
			and _loot_panel.has_method("open_with_container"):
		_loot_panel.call("open_with_container", container)


static func drop_item_in_world(prototype_id: String, count: int, world_pos: Vector3,
		parent_override: Node3D = null) -> LootPickupProp:
	var target_parent: Node3D = parent_override if parent_override != null else _world_drop_parent
	if target_parent == null or not is_instance_valid(target_parent):
		return null
	var prop := LootPickupProp.new()
	target_parent.add_child(prop)
	prop.setup_pickup(prototype_id, count)
	prop.global_position = world_pos + Vector3(0.0, 0.35, 0.0)
	return prop


static func connect_actor_drops(actor: Node, drop_parent: Node3D = null) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	if not actor.has_signal("died"):
		return
	var cb := Callable(LootCoordinator, "_on_actor_died").bind(drop_parent)
	if not actor.is_connected("died", cb):
		actor.connect("died", cb)


static func _on_actor_died(actor: Node, drop_parent: Node3D) -> void:
	spawn_npc_loot_drop(actor, drop_parent)


static func spawn_npc_loot_drop(actor: Node, drop_parent: Node3D = null) -> LootContainer:
	if actor == null or not is_instance_valid(actor) or not (actor is Node3D):
		return null
	var target_parent: Node3D = drop_parent if drop_parent != null else _world_drop_parent
	if target_parent == null or not is_instance_valid(target_parent):
		target_parent = (actor as Node3D).get_parent() as Node3D
	if target_parent == null:
		return null
	var a3d: Node3D = actor as Node3D
	var is_cop: bool = bool(actor.get("is_police")) if "is_police" in actor else false
	var is_gang: bool = ("role" in actor and int(actor.get("role")) == HumanoidActor.Role.GUARD) \
		or actor.name.begins_with("Gang") or actor.has_meta(&"faction_id")
	var table_id: String = "citizen_drop"
	var mesh_path: String = "res://assets/props/loot/pouch.glb"
	var title: String = "Tasche (Passant)"
	var grid_cols: int = 4
	var grid_rows: int = 4
	if is_cop:
		table_id = "police_drop"
		mesh_path = "res://assets/props/loot/backpack.glb"
		title = "Polizei-Ausruestung"
		grid_cols = 5
		grid_rows = 4
	elif is_gang:
		table_id = "gang_drop"
		mesh_path = "res://assets/props/loot/duffel_bag.glb"
		title = "Kiez-Beutetasche"
		grid_cols = 5
		grid_rows = 4

	_trim_transient_drops(target_parent)
	var bag := LootContainer.new()
	bag.transient_drop = true
	target_parent.add_child(bag)
	var bag_id: String = "npc_%d" % actor.get_instance_id()
	bag.setup_container(bag_id, title, grid_cols, grid_rows, mesh_path, table_id, 1, 3,
		hash(actor.get_instance_id()))
	var pos: Vector3 = a3d.global_position
	pos.y = maxf(WorldBuilder.ground_height(pos.x, pos.z), 0.0)
	bag.global_position = pos + Vector3(0.35, 0.0, 0.25)
	return bag


static func _trim_transient_drops(parent: Node3D) -> void:
	var active: Array[LootContainer] = []
	for c: Node in parent.get_children():
		if c is LootContainer and (c as LootContainer).transient_drop and not c.is_queued_for_deletion():
			active.append(c as LootContainer)
	while active.size() >= MAX_TRANSIENT_DROPS:
		var victim: LootContainer = active[0]
		for cand: LootContainer in active:
			if cand.is_empty_container():
				victim = cand
				break
		active.erase(victim)
		if is_instance_valid(victim):
			victim.queue_free()
