class_name TransitNetworkGangVisualBuilder
extends RefCounted
## Baut sichtbare Gangbatches getrennt von Gangroute und Kollision.

const TransitNetworkMultiMeshBuilder := preload(
	"res://scripts/world/transit_network_multimesh_builder.gd")

const GANG_HEIGHT: float = 2.4
const GANG_WIDTH: float = 1.8
const GANG_FUNNEL: float = 1.0


## Uebernimmt die Laenge jedes Gangs in die jeweilige Instanztransformation.
static func scaled_transforms(source_gang_xforms: Array[Transform3D],
		gang_sizes: Array[Vector3]) -> Array[Transform3D]:
	var gang_xforms: Array[Transform3D] = []
	for i in source_gang_xforms.size():
		var xf: Transform3D = source_gang_xforms[i]
		var gsz: Vector3 = gang_sizes[i]
		gang_xforms.append(Transform3D(xf.basis.scaled(Vector3(gsz.x, 1.0, 1.0)),
			xf.origin))
	return gang_xforms


## Erstellt das gemeinsame Gang-MultiMesh; leere Batches erzeugen keinen Node.
static func build(root: Node3D, source_gang_xforms: Array[Transform3D],
		gang_sizes: Array[Vector3]) -> void:
	var gang_xforms := scaled_transforms(source_gang_xforms, gang_sizes)
	if gang_xforms.is_empty():
		return
	TransitNetworkMultiMeshBuilder.add_multimesh(root, "Gang", gang_xforms,
		SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_corridor_floor.glb",
			"", Vector3(1.0, gang_sizes[0].y, gang_sizes[0].z),
			false, false, true),
		Color(0.22, 0.22, 0.24))
