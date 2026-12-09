class_name PropBatchBuffer
extends RefCounted
## MultiMesh-Puffer-, Groessen- & Kompaktierungs-Helfer fuer `PropBatcher`.

static var _unit_box_mesh: BoxMesh = null


static func unit_box() -> BoxMesh:
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE
	return _unit_box_mesh


static func create_batch(parent: Node3D, key: StringName, source: MeshInstance3D,
		capacity_step: int, serial: int) -> Dictionary:
	if parent == null or not parent.is_inside_tree():
		return {}
	var multimesh := MultiMesh.new()
	multimesh.mesh = unit_box() if source.mesh is BoxMesh else source.mesh
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.instance_count = capacity_step
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = "Batch_%s_%d" % [String(key), serial]
	node.multimesh = multimesh
	node.material_override = source.material_override
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.visibility_range_end = 120.0
	node.visibility_range_end_margin = 10.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(node)
	return {
		"node": node,
		"multimesh": multimesh,
		"props": [] as Array,
		"ids": [] as Array,
		"live": 0,
		"sizes": {},
	}


static func grow(multimesh: MultiMesh, needed: int, capacity_step: int) -> void:
	var old: int = multimesh.instance_count
	if needed <= old:
		return
	var saved: Array[Transform3D] = []
	for i in old:
		saved.append(multimesh.get_instance_transform(i))
	var target: int = old
	while target < needed:
		target += capacity_step
	multimesh.instance_count = target
	for i in saved.size():
		multimesh.set_instance_transform(i, saved[i])


static func prop_meshes(prop: Node3D) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in prop.find_children("*", "MeshInstance3D", true, false):
		out.append(child)
	return out


static func size_of(prop: Node3D, batch: Dictionary) -> Vector3:
	var sizes: Dictionary = batch["sizes"]
	var cached: Variant = sizes.get(prop.get_instance_id())
	if cached != null:
		return cached as Vector3
	var out := Vector3.ONE
	for mi: Node in prop_meshes(prop):
		if (mi as MeshInstance3D).mesh is BoxMesh:
			out = ((mi as MeshInstance3D).mesh as BoxMesh).size
			break
	sizes[prop.get_instance_id()] = out
	return out


static func mesh_size(source: MeshInstance3D) -> Vector3:
	if source.mesh is BoxMesh:
		return (source.mesh as BoxMesh).size
	return Vector3.ONE


static func dead_ratio(batch: Dictionary) -> float:
	var props: Array = batch["props"]
	if props.is_empty():
		return 1.0
	return 1.0 - float(batch["live"]) / float(props.size())
