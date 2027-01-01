class_name TransitNetworkVisualBuilder
extends RefCounted
## Baut die gebuendelte Transit-Visualisierung getrennt von Stations-,
## Schacht- und Kollisionslogik.

const TransitNetworkMaterialFactory := preload(
	"res://scripts/world/transit_network_material_factory.gd")
const TransitNetworkMultiMeshBuilder := preload(
	"res://scripts/world/transit_network_multimesh_builder.gd")
const TransitNetworkVisualBatchCoordinator := preload(
	"res://scripts/world/transit_network_visual_batch_coordinator.gd")
const TransitNetworkAccessVisualBuilder := preload(
	"res://scripts/world/transit_network_access_visual_builder.gd")
const TransitNetworkLineVisualBuilder := preload(
	"res://scripts/world/transit_network_line_visual_builder.gd")
const TransitNetworkShaftVisualBuilder := preload(
	"res://scripts/world/transit_network_shaft_visual_builder.gd")
const TransitNetworkGangVisualBuilder := preload(
	"res://scripts/world/transit_network_gang_visual_builder.gd")

const TUNNEL_DEPTH: float = TransitNetworkShaftVisualBuilder.TUNNEL_DEPTH
const TUNNEL_RADIUS: float = TransitNetworkLineVisualBuilder.TUNNEL_RADIUS
const STAIR_RUN: float = TransitNetworkAccessVisualBuilder.STAIR_RUN
const SHAFT_WIDTH: float = TransitNetworkAccessVisualBuilder.SHAFT_WIDTH
const SHAFT_STEP_SLOTS: int = TransitNetworkAccessVisualBuilder.SHAFT_STEP_SLOTS
const MAX_SHAFT_RUN: float = TransitNetworkShaftVisualBuilder.MAX_SHAFT_RUN
const GANG_HEIGHT: float = TransitNetworkGangVisualBuilder.GANG_HEIGHT
const GANG_WIDTH: float = TransitNetworkGangVisualBuilder.GANG_WIDTH
const GANG_FUNNEL: float = TransitNetworkGangVisualBuilder.GANG_FUNNEL

## Uebergibt die gesammelten Batches eines Transitnetzes an den Szenenaufbau.
static func build_for_network(network: TransitNetwork) -> void:
	TransitNetworkVisualBatchCoordinator.build_for_network(network)


## Verarbeitet die von TransitNetwork gesammelten Geometrie-Batches und gibt
## denselben Sichtknoten-Zaehler zurueck wie bisher.
static func build(root: Node3D, batches: Dictionary) -> int:
	return TransitNetworkVisualBatchCoordinator.build(root, batches)

static func _add_multimesh(root: Node3D, label: String, xforms: Array,
		mesh: Mesh, color: Color) -> void:
	TransitNetworkMultiMeshBuilder.add_multimesh(root, label, xforms, mesh, color)


static func _add_multimesh_mat(root: Node3D, label: String, xforms: Array,
		mesh: Mesh, mat: Material) -> void:
	TransitNetworkMultiMeshBuilder.add_multimesh_mat(root, label, xforms, mesh, mat)


static func _escalator_mat() -> Material:
	return TransitNetworkMaterialFactory._escalator_mat()


static func _lift_mat() -> Material:
	return TransitNetworkMaterialFactory._lift_mat()


static func _line_color(line: String) -> Color:
	return TransitNetworkMaterialFactory._line_color(line)


static func _mat(color: Color) -> StandardMaterial3D:
	return TransitNetworkMaterialFactory._mat(color)
