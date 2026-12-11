class_name WorldLandmarkInteractions
extends RefCounted
## Autoload lookup and gameplay callbacks for interactive landmarks.

static func _get_autoload(singleton_name: String) -> Node:
	var main_loop: MainLoop = Engine.get_main_loop()
	if not main_loop is SceneTree:
		return null
	return (main_loop as SceneTree).root.get_node_or_null(singleton_name)

static func _play_audio_at(event: StringName, position: Vector3,
		volume: float, pitch: float) -> void:
	var audio_director := _get_autoload("AudioDirector")
	if audio_director != null and audio_director.has_method("play_at"):
		audio_director.call("play_at", event, position, volume, pitch)

static func _resolve_gamestate(node: Node) -> Node:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().root.get_node_or_null("GameState")

static func _on_wreck_searched(who: Node3D, body: Node) -> void:
	if body == null or not is_instance_valid(body):
		return
	var hud: Variant = who.get("_hud") if who != null else null
	if body.get_meta(&"looted", false):
		if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
			hud.call("show_toast", "Autowrack ist bereits ausgeschlachtet.", 1.8)
		return
	body.set_meta(&"looted", true)
	var gs: Node = _resolve_gamestate(body)
	var added_scrap: bool = false
	if gs != null:
		var loot_inv: Variant = gs.get("loot_inventory")
		if loot_inv != null and loot_inv.has_method("add_item_by_id"):
			added_scrap = bool(loot_inv.call("add_item_by_id", "scrap_metal", 1))
		if not added_scrap and gs.has_method("add_money"):
			gs.call("add_money", 28)
	if body is Node3D and (body as Node3D).is_inside_tree():
		WorldLandmarkInteractions._play_audio_at(&"metal", (body as Node3D).global_position, 0.55, 0.88)
	if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
		hud.call("show_toast",
			"Wrack gepluendert: +1 Altmetall" if added_scrap else "Wrack gepluendert: +28 EUR", 2.2)

static func _on_treehouse_crate_looted(who: Node3D, crate: Node) -> void:
	if crate == null or not is_instance_valid(crate):
		return
	var hud: Variant = who.get("_hud") if who != null else null
	if crate.get_meta(&"looted", false):
		if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
			hud.call("show_toast", "Baumhaus-Kiste ist leer.", 1.6)
		return
	crate.set_meta(&"looted", true)
	var gs: Node = _resolve_gamestate(crate)
	var item_ok: bool = false
	if gs != null:
		var loot_inv: Variant = gs.get("loot_inventory")
		if loot_inv != null and loot_inv.has_method("add_item_by_id"):
			item_ok = bool(loot_inv.call("add_item_by_id", "bandage", 1))
		if gs.has_method("add_money"):
			gs.call("add_money", 35)
	if crate is Node3D and (crate as Node3D).is_inside_tree():
		WorldLandmarkInteractions._play_audio_at(&"wood", (crate as Node3D).global_position, 0.55, 1.04)
	if hud != null and is_instance_valid(hud) and hud.has_method("show_toast"):
		hud.call("show_toast",
			"Baumhaus-Kiste: +1 Verband & +35 EUR" if item_ok else "Baumhaus-Kiste: +35 EUR", 2.2)

static func _attach_ladder_interact(th: Node3D, node_name: String,
		pos: Vector3, dest_local: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.55
	cs.shape = sph
	body.add_child(cs)
	body.set_meta(&"interactive", true)
	body.set_meta(&"on_interact", func(who: Node3D) -> void:
		if who == null or not is_instance_valid(who):
			return
		if who.has_method("play_action"):
			who.call("play_action", "climb_ladder", 0.95)
		who.global_position = th.to_global(dest_local)
		if who is CharacterBody3D:
			(who as CharacterBody3D).velocity = Vector3.ZERO
		if who.is_inside_tree():
			WorldLandmarkInteractions._play_audio_at(&"wood", who.global_position, 0.50, 1.05))
	th.add_child(body)
