class_name TransitNetworkAccessVisualBuilder
extends RefCounted
## Baut die gebuendelten Treppen-, Rolltreppen- und Aufzug-Visuals.

const TransitNetworkMaterialFactory := preload(
	"res://scripts/world/transit_network_material_factory.gd")
const TransitNetworkMultiMeshBuilder := preload(
	"res://scripts/world/transit_network_multimesh_builder.gd")

const STAIR_RUN: float = 6.0
const SHAFT_WIDTH: float = 2.8
const SHAFT_STEP_SLOTS: int = 30


## Erstellt Zugangsbatches in ihrer bisherigen Szenenreihenfolge.
static func build(root: Node3D, step_xforms: Array[Transform3D],
		escalator_xforms: Array[Transform3D], lift_xforms: Array[Transform3D]) -> void:
	# Eine gemeinsame Stufenbreite fuer alle Schaechte: die Tiefen sind
	# 5 bzw. 9 m, die Stufenzahl 17 bzw. 30. Mit fester Breite ueberlappt die
	# Sicht leicht — das schadet nicht, spart aber eine zweite MultiMesh.
	var step_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_stair_step.glb",
		"", Vector3(STAIR_RUN / float(SHAFT_STEP_SLOTS) + 0.03, 0.24, SHAFT_WIDTH),
		false, false, true)
	TransitNetworkMultiMeshBuilder.add_multimesh(root, "StairSteps", step_xforms,
		step_mesh, Color(0.34, 0.34, 0.36))
	if not escalator_xforms.is_empty():
		var esc_mat: Material = TransitNetworkMaterialFactory._escalator_mat()
		TransitNetworkMultiMeshBuilder.add_multimesh_mat(
			root, "EscalatorSteps", escalator_xforms, step_mesh, esc_mat)
	if not lift_xforms.is_empty():
		TransitNetworkMultiMeshBuilder.add_multimesh_mat(root, "LiftBeacons", lift_xforms,
			SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/roads/ubahn_access_cap.glb",
				"", Vector3(0.95, 0.85, 0.95), false, false, true),
			TransitNetworkMaterialFactory._lift_mat())
