class_name TransitNetworkVisualBuilder
extends RefCounted
## Baut die gebuendelte Transit-Visualisierung getrennt von Stations-,
## Schacht- und Kollisionslogik.

const TUNNEL_DEPTH: float = 9.0
const TUNNEL_RADIUS: float = 3.6
const STAIR_RUN: float = 6.0
const SHAFT_WIDTH: float = 2.8
const SHAFT_STEP_SLOTS: int = 30
const MAX_SHAFT_RUN: float = 34.0
const GANG_HEIGHT: float = 2.4
const GANG_WIDTH: float = 1.8
const GANG_FUNNEL: float = 1.0

static var _mats: Dictionary = {}


## Uebergibt die gesammelten Batches eines Transitnetzes an den Szenenaufbau.
static func build_for_network(network: TransitNetwork) -> void:
	network.built_nodes += build(network._root, {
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
	})
	network._tunnels_visual = 0
	network._platforms_visual = 0


## Verarbeitet die von TransitNetwork gesammelten Geometrie-Batches und gibt
## denselben Sichtknoten-Zaehler zurueck wie bisher.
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

	# Eine gemeinsame Stufenbreite fuer alle Schaechte: die Tiefen sind
	# 5 bzw. 9 m, die Stufenzahl 17 bzw. 30. Mit fester Breite ueberlappt die
	# Sicht leicht — das schadet nicht, spart aber eine zweite MultiMesh.
	var step_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_stair_step.glb",
		"", Vector3(STAIR_RUN / float(SHAFT_STEP_SLOTS) + 0.03, 0.24, SHAFT_WIDTH),
		false, false, true)
	_add_multimesh(root, "StairSteps", step_xforms, step_mesh,
		Color(0.34, 0.34, 0.36))
	if not escalator_xforms.is_empty():
		var esc_mat: Material = _escalator_mat()
		_add_multimesh_mat(root, "EscalatorSteps", escalator_xforms, step_mesh, esc_mat)
	if not lift_xforms.is_empty():
		_add_multimesh_mat(root, "LiftBeacons", lift_xforms,
			SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/roads/ubahn_access_cap.glb",
				"", Vector3(0.95, 0.85, 0.95), false, false, true),
			_lift_mat())
	# Gaenge: EIN MultiMesh. Die Laenge steckt in der Skalierung der Transform.
	var gang_xforms: Array[Transform3D] = []
	for i in source_gang_xforms.size():
		var xf: Transform3D = source_gang_xforms[i]
		var gsz: Vector3 = gang_sizes[i]
		gang_xforms.append(Transform3D(xf.basis.scaled(Vector3(gsz.x, 1.0, 1.0)),
			xf.origin))
	if not gang_xforms.is_empty():
		_add_multimesh(root, "Gang", gang_xforms,
			SharedMaterials.load_glb_array_mesh(
				"res://assets/models/generated/roads/ubahn_corridor_floor.glb",
				"", Vector3(1.0, gang_sizes[0].y, gang_sizes[0].z),
				false, false, true),
			Color(0.22, 0.22, 0.24))
	_add_multimesh(root, "ShaftWalls", wall_xforms,
		SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_shaft_wall.glb",
			"", Vector3(MAX_SHAFT_RUN, TUNNEL_DEPTH + 0.6, 0.3),
			false, false, true),
		Color(0.26, 0.26, 0.28))
	_add_multimesh(root, "AccessMarks", cap_xforms,
		SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/roads/ubahn_access_cap.glb",
			"", Vector3(2.0, 0.10, 2.2),
			false, false, true),
		Color(0.95, 0.78, 0.10))
	# Tunnel und Decks: je Linie ein MultiMesh mit der Linienfarbe.
	var tube_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
		"", Vector3(TUNNEL_RADIUS, 1.0, TUNNEL_RADIUS),
		false, false, true)
	var deck_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_platform_deck.glb",
		"", Vector3(1.0, 0.35, TUNNEL_RADIUS * 1.4),
		false, false, true)
	for line: String in tube_xforms:
		_add_multimesh(root, "Tunnel_%s" % line, tube_xforms[line], tube_mesh,
			_line_color(line))
	for line: String in deck_xforms:
		_add_multimesh(root, "Platform_%s" % line, deck_xforms[line], deck_mesh,
			Color(0.62, 0.62, 0.60))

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


static func _add_multimesh(root: Node3D, label: String, xforms: Array,
		mesh: Mesh, color: Color) -> void:
	_add_multimesh_mat(root, label, xforms, mesh, _mat(color))


static func _add_multimesh_mat(root: Node3D, label: String, xforms: Array,
		mesh: Mesh, mat: Material) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i] as Transform3D)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = label
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)


static func _escalator_mat() -> Material:
	if _mats.has("__escalator"):
		return _mats["__escalator"] as Material
	var mat: Material = _mat(Color(0.32, 0.34, 0.37))
	if ResourceLoader.exists("res://shaders/escalator_scroll.gdshader"):
		var sh: Shader = load("res://shaders/escalator_scroll.gdshader") as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			mat = sm
	_mats["__escalator"] = mat
	return mat


static func _lift_mat() -> Material:
	if _mats.has("__lift"):
		return _mats["__lift"] as Material
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.72, 0.92, 0.65)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.78, 0.96)
	mat.emission_energy_multiplier = 1.4
	_mats["__lift"] = mat
	return mat


static func _line_color(line: String) -> Color:
	const LINE_COLORS: Dictionary = {
		"U1": Color(0.51, 0.72, 0.35),
		"U2": Color(0.85, 0.20, 0.20),
		"U5": Color(0.56, 0.36, 0.20),
		"U8": Color(0.15, 0.40, 0.75),
		"S5": Color(0.35, 0.45, 0.60),
	}
	return LINE_COLORS.get(line, Color(0.45, 0.45, 0.47)) as Color


static func _mat(color: Color) -> StandardMaterial3D:
	if _mats.has(color):
		return _mats[color] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	_mats[color] = mat
	return mat
