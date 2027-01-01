class_name TransitNetworkLineVisualBuilder
extends RefCounted
## Baut Tunnel- und Bahnsteig-MultiMeshes getrennt nach Transitlinie.

const TransitNetworkMaterialFactory := preload(
	"res://scripts/world/transit_network_material_factory.gd")
const TransitNetworkMultiMeshBuilder := preload(
	"res://scripts/world/transit_network_multimesh_builder.gd")

const TUNNEL_RADIUS: float = 3.6


## Erstellt die linienfarbenen Tunnel und neutralen Bahnsteigdecks.
static func build(root: Node3D, tube_xforms: Dictionary, deck_xforms: Dictionary) -> void:
	var tube_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
		"", Vector3(TUNNEL_RADIUS, 1.0, TUNNEL_RADIUS),
		false, false, true)
	var deck_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_platform_deck.glb",
		"", Vector3(1.0, 0.35, TUNNEL_RADIUS * 1.4),
		false, false, true)
	for line: String in tube_xforms:
		TransitNetworkMultiMeshBuilder.add_multimesh(root, "Tunnel_%s" % line,
			tube_xforms[line], tube_mesh,
			TransitNetworkMaterialFactory._line_color(line))
	for line: String in deck_xforms:
		TransitNetworkMultiMeshBuilder.add_multimesh(root, "Platform_%s" % line,
			deck_xforms[line], deck_mesh, Color(0.62, 0.62, 0.60))
