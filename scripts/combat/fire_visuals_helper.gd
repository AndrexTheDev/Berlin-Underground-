class_name FireVisualsHelper
extends RefCounted
## MultiMesh-Setup, Spielereingabe-Routing & Polizeinachbarschaft-Abfrage
## fuer `FireSystem` (`scripts/combat/fire_system.gd`).


static func build_liquid_and_flame_meshes(parent: Node3D, max_segments: int,
		segment_spacing: float) -> Dictionary:
	var liquid_mm := MultiMesh.new()
	liquid_mm.transform_format = MultiMesh.TRANSFORM_3D
	liquid_mm.use_colors = true
	liquid_mm.instance_count = max_segments
	liquid_mm.visible_instance_count = 0
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = Vector2(0.55, segment_spacing + 0.08)
	liquid_mm.mesh = quad
	var liquid_meshes := MultiMeshInstance3D.new()
	liquid_meshes.name = "FuelTrail"
	liquid_meshes.multimesh = liquid_mm
	var liquid_mat := StandardMaterial3D.new()
	liquid_mat.albedo_color = Color.WHITE
	liquid_mat.vertex_color_use_as_albedo = true
	liquid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	liquid_mat.roughness = 0.15
	liquid_mat.metallic = 0.35
	liquid_meshes.material_override = liquid_mat
	liquid_meshes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(liquid_meshes)

	var flame_mm := MultiMesh.new()
	flame_mm.transform_format = MultiMesh.TRANSFORM_3D
	flame_mm.use_custom_data = true
	flame_mm.instance_count = max_segments
	flame_mm.visible_instance_count = 0
	var fquad := QuadMesh.new()
	fquad.size = Vector2(0.7, 1.1)
	flame_mm.mesh = fquad
	var flame_meshes := MultiMeshInstance3D.new()
	flame_meshes.name = "Flames"
	flame_meshes.multimesh = flame_mm
	var flame_mat := ShaderMaterial.new()
	flame_mat.shader = load("res://shaders/flame.gdshader")
	flame_meshes.material_override = flame_mat
	flame_meshes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flame_meshes)

	return {
		"liquid": liquid_meshes,
		"liquid_mat": liquid_mat,
		"flames": flame_meshes,
		"flame_mat": flame_mat,
	}


static func police_is_near(tree: SceneTree, pos: Vector3, radius: float) -> bool:
	if tree == null:
		return false
	for officer in tree.get_nodes_in_group(&"police_officers"):
		if is_instance_valid(officer) and (officer as Node3D).global_position.distance_to(pos) < radius:
			return true
	for car in tree.get_nodes_in_group(&"police_cars"):
		if is_instance_valid(car) and (car as Node3D).global_position.distance_to(pos) < radius:
			return true
	for human: Node in tree.get_nodes_in_group(&"humanoids"):
		var wache: HumanoidActor = human as HumanoidActor
		if wache != null and wache.can_witness(pos):
			return true
	return false


static func handle_player_input(fire_sys: Node, p: Node, delta: float, alcohol_kind: int) -> void:
	if p == null or fire_sys == null:
		return
	if Input.is_action_just_pressed("cycle_fuel"):
		var next_kind: int = 1 - int(p.get("active_fuel_kind"))
		p.set("active_fuel_kind", next_kind)
		var hud_node: Variant = p.get("_hud")
		if hud_node != null and (hud_node as Node).has_method("show_toast"):
			var msg: String = "Brennstoff: Alkohol (blaue Flamme, %d)" % int(p.get("alcohol_bottles")) \
				if next_kind == alcohol_kind else "Brennstoff: Benzin (%d)" % int(p.get("fuel_canisters"))
			(hud_node as Node).call("show_toast", msg, 1.8)
	var kind: int = int(p.get("active_fuel_kind"))
	var stock: int = int(p.get("alcohol_bottles")) if kind == alcohol_kind else int(p.get("fuel_canisters"))
	var was_laying: bool = bool(p.get("_fuel_was_laying"))
	if Input.is_action_pressed("lay_fuel") and stock > 0:
		if not bool(fire_sys.call("is_laying")):
			if not bool(fire_sys.call("start_trail", kind)):
				return
		fire_sys.call("tick", delta)
		p.set("_fuel_was_laying", true)
	elif was_laying:
		fire_sys.call("stop_trail")
		if kind == alcohol_kind:
			p.set("alcohol_bottles", maxi(int(p.get("alcohol_bottles")) - 1, 0))
		else:
			p.set("fuel_canisters", maxi(int(p.get("fuel_canisters")) - 1, 0))
		p.set("_fuel_was_laying", false)
	if Input.is_action_just_pressed("ignite_fuel"):
		fire_sys.call("ignite_nearest")
