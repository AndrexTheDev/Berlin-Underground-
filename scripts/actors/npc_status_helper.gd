class_name NpcStatusHelper
extends RefCounted
## Hilfslogik fuer neue NPC-Zustaende (Fesseln/Hogtie per Lasso, Ekel-/Fluchtreaktion
## beim Pinkeln) ohne HumanoidActor ueber das gdlint-Limit zu treiben.


static func trigger_disgust_flee(actor: Node3D, from_pos: Vector3) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	if actor.get("dead") == true or actor.get("hogtied") == true:
		return
	var away: Vector3 = actor.global_position - from_pos
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	away = away.normalized()
	if actor.has_method("set_nav_direction"):
		actor.call("set_nav_direction", away, 1.85)
	actor.set_meta(&"disgusted_until", Time.get_ticks_msec() + 5500)
	actor.set("is_panicked", true)
	if actor.has_method("speak_simlish"):
		actor.call("speak_simlish", "disgust", 2.4)
	else:
		AudioDirector.play_simlish_at("disgust", actor.global_position, actor.get_instance_id(), 0.72)


static func ensure_hogtie_visual(actor: Node3D, show: bool) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var wrap: Node3D = actor.get_node_or_null(NodePath("HogtieRopeWrap")) as Node3D
	if not show:
		if wrap != null:
			wrap.visible = false
		return
	if wrap == null:
		wrap = Node3D.new()
		wrap.name = "HogtieRopeWrap"
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.72, 0.56, 0.32)
		mat.roughness = 0.85
		var rope_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/player_hogtie_rope.glb",
			"", Vector3.ONE, false, false, true)
		for y_off: float in [0.18, 0.42]:
			var band := MeshInstance3D.new()
			band.mesh = rope_mesh
			band.position = Vector3(0.0, y_off, 0.0)
			band.material_override = mat
			wrap.add_child(band)
		actor.add_child(wrap)
	wrap.visible = true


static func apply_hogtie(actor: Node3D, tied: bool) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	actor.set("hogtied", tied)
	actor.set("lassoed", false)
	if tied:
		actor.set("_nav_active", false)
		actor.set("knocked_down", true)
		actor.set("_stun_t", 9999.0)
		if actor.has_method("start_ragdoll"):
			actor.call("start_ragdoll", Vector3.ZERO)
		ensure_hogtie_visual(actor, true)
		AudioDirector.play_at(&"lasso_tie", actor.global_position, 0.7, 1.0)
	else:
		actor.set("_stun_t", 0.5)
		ensure_hogtie_visual(actor, false)
