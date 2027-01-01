class_name TransitNetworkMultiMeshBuilder
extends RefCounted
## Erzeugt benannte MultiMesh-Szenenknoten fuer gebuendelte Transit-Visuals.

const TransitNetworkMaterialFactory := preload(
	"res://scripts/world/transit_network_material_factory.gd")


## Erstellt ein MultiMesh mit der gecachten Standardmaterialfarbe.
static func add_multimesh(root: Node3D, label: String, xforms: Array,
		mesh: Mesh, color: Color) -> void:
	add_multimesh_mat(root, label, xforms, mesh,
		TransitNetworkMaterialFactory._mat(color))


## Erstellt ein MultiMesh mit explizitem Material; leere Batches erzeugen keinen Node.
static func add_multimesh_mat(root: Node3D, label: String, xforms: Array,
		mesh: Mesh, mat: Material) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var instance_transform: Transform3D = xforms[i]
		mm.set_instance_transform(i, instance_transform)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
