class_name TransitNetworkVisualBatchCoordinator
extends RefCounted
## Bereitet vor, verarbeitet und leert die gebuendelten Transit-Visual-Batches.

const TransitNetworkAccessVisualBuilder := preload(
	"res://scripts/world/transit_network_access_visual_builder.gd")
const TransitNetworkGangVisualBuilder := preload(
	"res://scripts/world/transit_network_gang_visual_builder.gd")
const TransitNetworkLineVisualBuilder := preload(
	"res://scripts/world/transit_network_line_visual_builder.gd")
const TransitNetworkShaftVisualBuilder := preload(
	"res://scripts/world/transit_network_shaft_visual_builder.gd")


## Ueberfuehrt die gesammelten TransitNetwork-Puffer in das Batch-Dictionary.
static func batches_for_network(network: TransitNetwork) -> Dictionary:
	return {
		"step_xforms": network._step_xforms,
		"escalator_xforms": network._escalator_xforms,
		"lift_xforms": network._lift_xforms,
		"wall_xforms": network._wall_xforms,
		"cap_xforms": network._cap_xforms,
		"gang_xforms": network._gang_xforms,
		"gang_sizes": network._gang_sizes,
		"deck_xforms": network._deck_xforms,
		"tube_xforms": network._tube_xforms,
		"built_visuals": network._built_visuals,
		"tunnels_visual": network._tunnels_visual,
		"platforms_visual": network._platforms_visual,
	}


## Uebergibt die gesammelten Batches eines Transitnetzes an den Szenenaufbau.
## Die Netzwerk-Fassade behaelt dabei dieselbe Zaehler-Akkumulation und denselben Reset.
static func build_for_network(network: TransitNetwork) -> void:
	network.built_nodes += build(network._root, batches_for_network(network))
	network._tunnels_visual = 0
	network._platforms_visual = 0


## Baut alle Visual-Batches in der bisherigen Reihenfolge und gibt die
## gesammelten Sichtknoten-Zaehler zurueck.
static func build(root: Node3D, batches: Dictionary) -> int:
	var step_xforms: Array[Transform3D] = batches.get("step_xforms", []) as Array[Transform3D]
	var escalator_xforms: Array[Transform3D] = batches.get("escalator_xforms", []) as Array[Transform3D]
	var lift_xforms: Array[Transform3D] = batches.get("lift_xforms", []) as Array[Transform3D]
	var wall_xforms: Array[Transform3D] = batches.get("wall_xforms", []) as Array[Transform3D]
	var cap_xforms: Array[Transform3D] = batches.get("cap_xforms", []) as Array[Transform3D]
	var source_gang_xforms: Array[Transform3D] = batches.get("gang_xforms", []) as Array[Transform3D]
	var gang_sizes: Array[Vector3] = batches.get("gang_sizes", []) as Array[Vector3]
	var deck_xforms: Dictionary = batches.get("deck_xforms", {}) as Dictionary
	var tube_xforms: Dictionary = batches.get("tube_xforms", {}) as Dictionary
	var built_visuals: int = int(batches.get("built_visuals", 0))
	var tunnels_visual: int = int(batches.get("tunnels_visual", 0))
	var platforms_visual: int = int(batches.get("platforms_visual", 0))

	TransitNetworkAccessVisualBuilder.build(root, step_xforms,
		escalator_xforms, lift_xforms)
	# Gaenge: EIN MultiMesh. Die Laenge steckt in der Skalierung der Transform.
	TransitNetworkGangVisualBuilder.build(root, source_gang_xforms, gang_sizes)
	TransitNetworkShaftVisualBuilder.build(root, wall_xforms, cap_xforms)
	# Tunnel und Decks: je Linie ein MultiMesh mit der Linienfarbe.
	TransitNetworkLineVisualBuilder.build(root, tube_xforms, deck_xforms)

	step_xforms.clear()
	escalator_xforms.clear()
	lift_xforms.clear()
	source_gang_xforms.clear()
	gang_sizes.clear()
	wall_xforms.clear()
	cap_xforms.clear()
	deck_xforms.clear()
	tube_xforms.clear()
	return built_visuals + tunnels_visual + platforms_visual
