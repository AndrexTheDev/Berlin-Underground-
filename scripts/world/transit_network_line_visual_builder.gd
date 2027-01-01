class_name TransitNetworkLineVisualBuilder
extends RefCounted
## Baut Tunnel- und Bahnsteig-MultiMeshes getrennt nach Transitlinie.

const TransitNetworkMaterialFactory := preload(
	"res://scripts/world/transit_network_material_factory.gd")
const TransitNetworkMultiMeshBuilder := preload(
	"res://scripts/world/transit_network_multimesh_builder.gd")


## Erstellt die linienfarbenen Tunnel und neutralen Bahnsteigdecks.
static func build(root: Node3D, tube_xforms: Dictionary, deck_xforms: Dictionary,
		tube_mesh: Mesh, deck_mesh: Mesh) -> void:
	for line: String in tube_xforms:
		TransitNetworkMultiMeshBuilder.add_multimesh(root, "Tunnel_%s" % line,
			tube_xforms[line], tube_mesh,
			TransitNetworkMaterialFactory._line_color(line))
	for line: String in deck_xforms:
		TransitNetworkMultiMeshBuilder.add_multimesh(root, "Platform_%s" % line,
			deck_xforms[line], deck_mesh, Color(0.62, 0.62, 0.60))
