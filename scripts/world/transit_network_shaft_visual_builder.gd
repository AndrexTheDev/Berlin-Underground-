class_name TransitNetworkShaftVisualBuilder
extends RefCounted
## Baut die gebuendelten Schachtwaende und Zugangskappen.

const TransitNetworkMultiMeshBuilder := preload(
	"res://scripts/world/transit_network_multimesh_builder.gd")

const TUNNEL_DEPTH: float = 9.0
const MAX_SHAFT_RUN: float = 34.0


## Erstellt beide Schacht-Visualbatches in ihrer bisherigen Szenenreihenfolge.
static func build(root: Node3D, wall_xforms: Array[Transform3D],
		cap_xforms: Array[Transform3D]) -> void:
	TransitNetworkMultiMeshBuilder.add_multimesh(root, "ShaftWalls", wall_xforms,
		SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_shaft_wall.glb",
			"", Vector3(MAX_SHAFT_RUN, TUNNEL_DEPTH + 0.6, 0.3),
			false, false, true),
		Color(0.26, 0.26, 0.28))
	TransitNetworkMultiMeshBuilder.add_multimesh(root, "AccessMarks", cap_xforms,
		SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_access_cap.glb",
			"", Vector3(2.0, 0.10, 2.2),
			false, false, true),
		Color(0.95, 0.78, 0.10))
