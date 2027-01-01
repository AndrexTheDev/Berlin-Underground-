extends GutTest
## Roadmap 3.1 — U-Bahn-Netz aus echten VBB-Zugangsdaten.
##
## Geprueft wird das, was fruehere Fassungen nicht konnten: der Zugang ist
## tatsaechlich BEGEHBAR. Vorher war er eine Roehre ohne Kollision, dann
## 30 Stufen-Bodies (Jolt lief ins 10 240er-Limit), dann eine senkrechte
## Roehre, in die man nur faellt.
##
## Die Zahlen (Anzahl Punkte, Arten, Tiefen) sind Messwerte aus
## `data/transit_stops.json`, nicht Wunschwerte.

const TransitNetworkVisualBuilderScript := preload(
	"res://scripts/world/transit_network_visual_builder.gd")
const TransitNetworkVisualBatchCoordinatorScript := preload(
	"res://scripts/world/transit_network_visual_batch_coordinator.gd")
const TransitNetworkMultiMeshBuilderScript := preload(
	"res://scripts/world/transit_network_multimesh_builder.gd")
const TransitNetworkLineVisualBuilderScript := preload(
	"res://scripts/world/transit_network_line_visual_builder.gd")
const TransitNetworkGangVisualBuilderScript := preload(
	"res://scripts/world/transit_network_gang_visual_builder.gd")
const TransitNetworkShaftVisualBuilderScript := preload(
	"res://scripts/world/transit_network_shaft_visual_builder.gd")
const TransitNetworkAccessVisualBuilderScript := preload(
	"res://scripts/world/transit_network_access_visual_builder.gd")
const TransitNetworkMaterialFactoryScript := preload(
	"res://scripts/world/transit_network_material_factory.gd")

var _net: TransitNetwork = null


func before_each() -> void:
	# Autoload-Streamer ZUERST zuruecksetzen. Er stromt ab dem ersten Frame um
	# `focus_position` (0,0) und laedt dabei auch Kacheln mit einem
	# `_add_ground()`, das `carve_rects` noch NICHT kennt — in der Produktion
	# baut `main._ready()` das Netz davor, im Test gibt es diese Reihenfolge
	# nicht. Der alte Boden bleibt unter dem Test-Chunk liegen und deckt den
	# Graben zu: gemessen (2026-12-01) traf ein Ray in die Grabmitte bei
	# y = 0,18 auf `/root/ChunkStreamer/Chunk_-1_-3/Collision/GroundBody_25_0`,
	# und gleich zwei Begehbarkeitstests waren rot, obwohl die Geometrie
	# stimmte. Die Tests bauen ihre Kachel selbst und brauchen keinen Streamer.
	ChunkStreamer.reset()
	_net = TransitNetwork.new()
	_net.enabled = false
	add_child_autofree(_net)
	_net.build()


func after_each() -> void:
	ChunkCollision.carve_rects = []


func _make_visual_batch_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	add_child_autofree(network)
	network._root = Node3D.new()
	network._root.name = "TransitNetwork"
	network.add_child(network._root)
	return network


func _seed_visual_batches(network: TransitNetwork) -> void:
	network._step_xforms.append(Transform3D(Basis.IDENTITY, Vector3(1.0, 2.0, 3.0)))
	network._escalator_xforms.append(Transform3D(Basis.IDENTITY, Vector3(2.0, 3.0, 4.0)))
	network._lift_xforms.append(Transform3D(Basis.IDENTITY, Vector3(3.0, 4.0, 5.0)))
	network._wall_xforms.append(Transform3D(Basis.IDENTITY, Vector3(4.0, 5.0, 6.0)))
	network._cap_xforms.append(Transform3D(Basis.IDENTITY, Vector3(5.0, 6.0, 7.0)))
	network._gang_xforms.append(Transform3D(Basis.IDENTITY, Vector3(6.0, 7.0, 8.0)))
	network._gang_sizes.append(Vector3(2.0, TransitNetwork.GANG_HEIGHT, TransitNetwork.GANG_WIDTH))
	network._deck_xforms["U2"] = [Transform3D(Basis.IDENTITY, Vector3(7.0, 8.0, 9.0))]
	network._tube_xforms["U2"] = [Transform3D(Basis.IDENTITY, Vector3(8.0, 9.0, 10.0))]
	network._built_visuals = 7
	network._tunnels_visual = 2
	network._platforms_visual = 3
	network.built_nodes = 5


func _multimesh_signature(network: TransitNetwork) -> Dictionary:
	var signature: Dictionary = {}
	for child: Node in network._root.get_children():
		if child is not MultiMeshInstance3D:
			continue
		var batch: MultiMeshInstance3D = child as MultiMeshInstance3D
		var transforms: Array[Transform3D] = []
		if batch.multimesh != null:
			for index in batch.multimesh.instance_count:
				transforms.append(batch.multimesh.get_instance_transform(index))
		signature[str(batch.name)] = transforms
	return signature


func _assert_multimesh_pair_matches(facade_root: Node3D, direct_root: Node3D,
		label: String, transforms: Array[Transform3D], mesh: Mesh,
		material: Material) -> void:
	assert_eq(facade_root.get_child_count(), 1)
	assert_eq(direct_root.get_child_count(), 1)
	var facade_batch := facade_root.get_node_or_null(label) as MultiMeshInstance3D
	var direct_batch := direct_root.get_node_or_null(label) as MultiMeshInstance3D
	assert_not_null(facade_batch)
	assert_not_null(direct_batch)
	if facade_batch == null or direct_batch == null:
		return
	assert_eq(facade_batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq(direct_batch.cast_shadow, facade_batch.cast_shadow)
	assert_eq(facade_batch.material_override, material)
	assert_eq(direct_batch.material_override, facade_batch.material_override)
	var facade_multimesh: MultiMesh = facade_batch.multimesh
	var direct_multimesh: MultiMesh = direct_batch.multimesh
	assert_not_null(facade_multimesh)
	assert_not_null(direct_multimesh)
	if facade_multimesh == null or direct_multimesh == null:
		return
	assert_eq(facade_multimesh.transform_format, MultiMesh.TRANSFORM_3D)
	assert_eq(direct_multimesh.transform_format, facade_multimesh.transform_format)
	assert_eq(facade_multimesh.mesh, mesh)
	assert_eq(direct_multimesh.mesh, facade_multimesh.mesh)
	assert_eq(facade_multimesh.instance_count, transforms.size())
	assert_eq(direct_multimesh.instance_count, facade_multimesh.instance_count)
	for index in transforms.size():
		assert_eq(direct_multimesh.get_instance_transform(index),
			facade_multimesh.get_instance_transform(index))


## Waehlt einen Schacht, dessen Graben KOMPLETT in einer Kachel liegt.
##
## `shaft_positions[0]` war willkuerlich: seit das Netz ganz Berlin abdeckt,
## gibt es 208 Schaechte im Radius, und der erste lag 23 m vor einer
## Chunk-Grenze. Der Graben ist aber 29 m lang und laeuft nach Osten — er ragte
## in den Nachbarchunk, den der Test nicht baut. Dort gab es keinen Boden und
## keine Aussparung, also lief der Koerper ueber die Strasse statt die Rampe
## hinunter (5 Tests rot, gemessen 0,00 m statt -5,00 m).
##
## Gesucht ist ein Schacht mit mindestens 40 m Abstand zur Ostkante und 10 m zur
## Westkante seiner Kachel.
func _shaft_in_chunk() -> Dictionary:
	var size: float = WorldBuilder.get_chunk_size()
	for entry in _net.shaft_positions:
		var c: Vector2 = entry["position"]
		var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(c.x, 0.0, c.y))
		var org: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
		var local_x: float = c.x - org.x
		var local_z: float = c.y - org.z
		if local_x < -size * 0.5 + 10.0 or local_x > size * 0.5 - 40.0:
			continue
		if absf(local_z) > size * 0.5 - 10.0:
			continue
		return entry
	return {}


func test_daten_geladen() -> void:
	assert_gt(_net.platforms.size(), 0, "Bahnsteige aus den Zugangsdaten")
	assert_gt(_net.shafts, 0, "Schaechte (Treppen/Stege/Aufzuege)")
	assert_gt(_net.built_nodes, 0, "sichtbare Knoten")
	assert_gt(_net.tunnels, 0, "Tunnelroehren")


func test_visual_builder_keeps_batched_meshes() -> void:
	var network_root := _net.get_node_or_null("TransitNetwork") as Node3D
	assert_not_null(network_root, "Visual-Builder verwendet den bestehenden Netz-Root")
	if network_root == null:
		return
	var batches: Array = network_root.find_children("*", "MultiMeshInstance3D", true, false)
	assert_gt(batches.size(), 0, "Schaechte und Bahnsteige bleiben gebuendelt")
	var populated_batches: int = 0
	for batch: MultiMeshInstance3D in batches:
		if batch.multimesh != null and batch.multimesh.instance_count > 0:
			populated_batches += 1
	assert_gt(populated_batches, 0, "mindestens ein MultiMesh enthaelt sichtbare Geometrie")
	var escalator_mat: Material = TransitNetwork._escalator_mat()
	assert_true(escalator_mat is ShaderMaterial,
		"bestehende TransitNetwork-Materialfassade laedt den Rolltreppen-Shader")


func test_material_factory_preserves_palette_cache_and_facades() -> void:
	var escalator_material: Material = TransitNetworkMaterialFactoryScript._escalator_mat()
	assert_true(escalator_material is ShaderMaterial,
		"die Material-Fabrik laedt den Rolltreppen-Scroll-Shader")
	assert_eq(TransitNetworkVisualBuilderScript._escalator_mat(), escalator_material,
		"der Visual-Builder behaelt seine Rolltreppen-Materialfassade")
	assert_eq(TransitNetwork._escalator_mat(), escalator_material,
		"die TransitNetwork-Materialfassade nutzt denselben Cache")

	var lift_material: Material = TransitNetworkMaterialFactoryScript._lift_mat()
	assert_eq(TransitNetworkVisualBuilderScript._lift_mat(), lift_material)
	assert_eq(TransitNetwork._lift_mat(), lift_material)
	var lift_standard := lift_material as StandardMaterial3D
	assert_not_null(lift_standard, "der Aufzug-Beacon behaelt sein Standardmaterial")
	if lift_standard != null:
		assert_eq(lift_standard.albedo_color, Color(0.18, 0.72, 0.92, 0.65))
		assert_eq(lift_standard.transparency, BaseMaterial3D.TRANSPARENCY_ALPHA)
		assert_true(lift_standard.emission_enabled)
		assert_eq(lift_standard.emission, Color(0.24, 0.78, 0.96))
		assert_almost_eq(lift_standard.emission_energy_multiplier, 1.4, 0.001)

	assert_eq(TransitNetworkMaterialFactoryScript._line_color("U1"),
		Color(0.51, 0.72, 0.35))
	assert_eq(TransitNetworkVisualBuilderScript._line_color("U2"),
		Color(0.85, 0.20, 0.20))
	assert_eq(TransitNetwork._line_color("U5"), Color(0.56, 0.36, 0.20))
	assert_eq(TransitNetworkVisualBuilderScript._line_color("U8"),
		Color(0.15, 0.40, 0.75))
	assert_eq(TransitNetwork._line_color("S5"), Color(0.35, 0.45, 0.60))
	assert_eq(TransitNetworkMaterialFactoryScript._line_color("unknown"),
		Color(0.45, 0.45, 0.47), "unbekannte Linien behalten die neutrale Farbe")
	assert_eq(TransitNetworkVisualBuilderScript._line_color("unknown"),
		TransitNetwork._line_color("unknown"))

	var unique_color := Color(0.123, 0.234, 0.345)
	var cached_material: StandardMaterial3D = TransitNetworkMaterialFactoryScript._mat(unique_color)
	assert_eq(TransitNetworkVisualBuilderScript._mat(unique_color), cached_material)
	assert_eq(TransitNetwork._mat(unique_color), cached_material)
	assert_eq(TransitNetworkMaterialFactoryScript._mat(unique_color), cached_material,
		"die Material-Fabrik cached pro Farbe genau eine Ressource")
	assert_eq(cached_material.albedo_color, unique_color)
	assert_almost_eq(cached_material.roughness, 0.85, 0.001)


func test_visual_batch_handoff_matches_coordinator_and_clears_batches() -> void:
	var facade_network := _make_visual_batch_network()
	var helper_network := _make_visual_batch_network()
	_seed_visual_batches(facade_network)
	_seed_visual_batches(helper_network)

	facade_network._build_multimeshes()
	TransitNetworkVisualBatchCoordinatorScript.build_for_network(helper_network)

	var facade_signature: Dictionary = _multimesh_signature(facade_network)
	var helper_signature: Dictionary = _multimesh_signature(helper_network)
	assert_eq(facade_signature, helper_signature,
		"die bestehende Fassade liefert dieselben MultiMesh-Transforms wie der Builder")
	var batch_names: Array = facade_signature.keys()
	batch_names.sort()
	assert_eq(batch_names, [
		"AccessMarks", "EscalatorSteps", "Gang", "LiftBeacons", "Platform_U2",
		"ShaftWalls", "StairSteps", "Tunnel_U2",
	])
	assert_eq(facade_network.built_nodes, 17,
		"der Builder addiert den bisherigen Batch-Zaehler zum Knotenstand")
	assert_eq(helper_network.built_nodes, facade_network.built_nodes)
	assert_eq(facade_network._built_visuals, 7,
		"der gesammelte Visual-Zaehler bleibt nach dem Szenenaufbau erhalten")
	assert_eq(helper_network._built_visuals, facade_network._built_visuals)
	assert_eq(facade_network._tunnels_visual, 0)
	assert_eq(facade_network._platforms_visual, 0)
	assert_eq(helper_network._tunnels_visual, facade_network._tunnels_visual)
	assert_eq(helper_network._platforms_visual, facade_network._platforms_visual)
	assert_true(facade_network._step_xforms.is_empty())
	assert_true(facade_network._escalator_xforms.is_empty())
	assert_true(facade_network._lift_xforms.is_empty())
	assert_true(facade_network._wall_xforms.is_empty())
	assert_true(facade_network._cap_xforms.is_empty())
	assert_true(facade_network._gang_xforms.is_empty())
	assert_true(facade_network._gang_sizes.is_empty())
	assert_true(facade_network._deck_xforms.is_empty())
	assert_true(facade_network._tube_xforms.is_empty())
	assert_true(helper_network._step_xforms.is_empty())
	assert_true(helper_network._escalator_xforms.is_empty())
	assert_true(helper_network._lift_xforms.is_empty())
	assert_true(helper_network._wall_xforms.is_empty())
	assert_true(helper_network._cap_xforms.is_empty())
	assert_true(helper_network._gang_xforms.is_empty())
	assert_true(helper_network._gang_sizes.is_empty())
	assert_true(helper_network._deck_xforms.is_empty())
	assert_true(helper_network._tube_xforms.is_empty())


func test_visual_batch_coordinator_maps_network_batches() -> void:
	var network := _make_visual_batch_network()
	_seed_visual_batches(network)
	var batches: Dictionary = TransitNetworkVisualBatchCoordinatorScript.batches_for_network(
		network)
	assert_eq(batches.size(), 12)
	assert_eq(batches["step_xforms"], network._step_xforms)
	assert_eq(batches["escalator_xforms"], network._escalator_xforms)
	assert_eq(batches["lift_xforms"], network._lift_xforms)
	assert_eq(batches["wall_xforms"], network._wall_xforms)
	assert_eq(batches["cap_xforms"], network._cap_xforms)
	assert_eq(batches["gang_xforms"], network._gang_xforms)
	assert_eq(batches["gang_sizes"], network._gang_sizes)
	assert_eq(batches["deck_xforms"], network._deck_xforms)
	assert_eq(batches["tube_xforms"], network._tube_xforms)
	assert_eq(batches["built_visuals"], 7)
	assert_eq(batches["tunnels_visual"], 2)
	assert_eq(batches["platforms_visual"], 3)


func test_visual_batch_coordinator_preserves_order_and_clears_batches() -> void:
	var network := _make_visual_batch_network()
	_seed_visual_batches(network)
	var batches: Dictionary = {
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
	assert_eq(TransitNetworkVisualBatchCoordinatorScript.build(network._root, batches), 12)
	var batch_names: Array[String] = []
	for child: Node in network._root.get_children():
		batch_names.append(String(child.name))
	assert_eq(batch_names, [
		"StairSteps", "EscalatorSteps", "LiftBeacons", "Gang", "ShaftWalls",
		"AccessMarks", "Tunnel_U2", "Platform_U2",
	])
	assert_true(network._step_xforms.is_empty())
	assert_true(network._escalator_xforms.is_empty())
	assert_true(network._lift_xforms.is_empty())
	assert_true(network._wall_xforms.is_empty())
	assert_true(network._cap_xforms.is_empty())
	assert_true(network._gang_xforms.is_empty())
	assert_true(network._gang_sizes.is_empty())
	assert_true(network._deck_xforms.is_empty())
	assert_true(network._tube_xforms.is_empty())
	assert_eq(network._built_visuals, 7)
	assert_eq(network._tunnels_visual, 2)
	assert_eq(network._platforms_visual, 3)


func test_multimesh_factory_matches_visual_builder_facades() -> void:
	var facade_root := Node3D.new()
	add_child_autofree(facade_root)
	var direct_root := Node3D.new()
	add_child_autofree(direct_root)
	var transforms: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP, 0.25), Vector3(1.0, 2.0, 3.0)),
		Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(-4.0, 5.0, 6.0)),
	]
	var mesh := BoxMesh.new()
	var color := Color(0.17, 0.38, 0.59)
	var cached_material: StandardMaterial3D = TransitNetworkMaterialFactoryScript._mat(color)
	TransitNetworkVisualBuilderScript._add_multimesh(
		facade_root, "ColorBatch", transforms, mesh, color)
	TransitNetworkMultiMeshBuilderScript.add_multimesh(
		direct_root, "ColorBatch", transforms, mesh, color)
	_assert_multimesh_pair_matches(
		facade_root, direct_root, "ColorBatch", transforms, mesh, cached_material)
	assert_eq(cached_material.albedo_color, color)

	var material_facade_root := Node3D.new()
	add_child_autofree(material_facade_root)
	var material_direct_root := Node3D.new()
	add_child_autofree(material_direct_root)
	var material_transforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(7.0, 8.0, 9.0)),
	]
	var material_mesh := SphereMesh.new()
	var explicit_material := StandardMaterial3D.new()
	TransitNetworkVisualBuilderScript._add_multimesh_mat(
		material_facade_root, "MaterialBatch", material_transforms,
		material_mesh, explicit_material)
	TransitNetworkMultiMeshBuilderScript.add_multimesh_mat(
		material_direct_root, "MaterialBatch", material_transforms,
		material_mesh, explicit_material)
	_assert_multimesh_pair_matches(material_facade_root, material_direct_root,
		"MaterialBatch", material_transforms, material_mesh, explicit_material)

	var empty_facade_root := Node3D.new()
	add_child_autofree(empty_facade_root)
	var empty_direct_root := Node3D.new()
	add_child_autofree(empty_direct_root)
	TransitNetworkVisualBuilderScript._add_multimesh_mat(
		empty_facade_root, "EmptyBatch", [], mesh, explicit_material)
	TransitNetworkMultiMeshBuilderScript.add_multimesh_mat(
		empty_direct_root, "EmptyBatch", [], mesh, explicit_material)
	assert_eq(empty_facade_root.get_child_count(), 0,
		"leere Batches erzeugen ueber die Fassade keinen Szenenknoten")
	assert_eq(empty_direct_root.get_child_count(), 0,
		"leere Batches erzeugen auch im direkten Helper keinen Szenenknoten")


func test_access_visual_builder_matches_visual_builder_output() -> void:
	var facade_root := Node3D.new()
	add_child_autofree(facade_root)
	var direct_root := Node3D.new()
	add_child_autofree(direct_root)
	var step_xforms: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP, 0.15), Vector3(1.0, 2.0, 3.0)),
		Transform3D(Basis.IDENTITY, Vector3(-4.0, 5.0, 6.0)),
	]
	var escalator_xforms: Array[Transform3D] = [
		Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(7.0, 8.0, 9.0)),
	]
	var lift_xforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-2.0, 3.0, -4.0)),
		Transform3D(Basis(Vector3.FORWARD, 0.4), Vector3(5.0, 6.0, 7.0)),
	]
	var facade_step_xforms: Array[Transform3D] = [step_xforms[0], step_xforms[1]]
	var facade_escalator_xforms: Array[Transform3D] = [escalator_xforms[0]]
	var facade_lift_xforms: Array[Transform3D] = [lift_xforms[0], lift_xforms[1]]
	var wall_xforms: Array[Transform3D] = []
	var cap_xforms: Array[Transform3D] = []
	var gang_xforms: Array[Transform3D] = []
	var gang_sizes: Array[Vector3] = []
	var facade_batches: Dictionary = {
		"step_xforms": facade_step_xforms,
		"escalator_xforms": facade_escalator_xforms,
		"lift_xforms": facade_lift_xforms,
		"wall_xforms": wall_xforms,
		"cap_xforms": cap_xforms,
		"gang_xforms": gang_xforms,
		"gang_sizes": gang_sizes,
		"deck_xforms": {},
		"tube_xforms": {},
		"built_visuals": 6,
		"tunnels_visual": 2,
		"platforms_visual": 4,
	}
	assert_eq(TransitNetworkVisualBuilderScript.build(facade_root, facade_batches), 12)
	assert_true(facade_batches["step_xforms"].is_empty())
	assert_true(facade_batches["escalator_xforms"].is_empty())
	assert_true(facade_batches["lift_xforms"].is_empty())
	assert_eq(facade_root.get_child_count(), 3)
	assert_eq(TransitNetworkVisualBuilderScript.STAIR_RUN,
		TransitNetworkAccessVisualBuilderScript.STAIR_RUN)
	assert_eq(TransitNetworkVisualBuilderScript.SHAFT_WIDTH,
		TransitNetworkAccessVisualBuilderScript.SHAFT_WIDTH)
	assert_eq(TransitNetworkVisualBuilderScript.SHAFT_STEP_SLOTS,
		TransitNetworkAccessVisualBuilderScript.SHAFT_STEP_SLOTS)

	TransitNetworkAccessVisualBuilderScript.build(
		direct_root, step_xforms, escalator_xforms, lift_xforms)
	var batch_names: Array[String] = ["StairSteps", "EscalatorSteps", "LiftBeacons"]
	assert_eq(direct_root.get_child_count(), batch_names.size())
	for index in batch_names.size():
		var batch_name: String = batch_names[index]
		assert_eq(facade_root.get_child(index).name, batch_name)
		assert_eq(direct_root.get_child(index).name, batch_name)
		var facade_batch := facade_root.get_node_or_null(batch_name) as MultiMeshInstance3D
		var direct_batch := direct_root.get_node_or_null(batch_name) as MultiMeshInstance3D
		assert_not_null(facade_batch)
		assert_not_null(direct_batch)
		if facade_batch == null or direct_batch == null:
			continue
		assert_eq(facade_batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert_eq(direct_batch.cast_shadow, facade_batch.cast_shadow)
		assert_not_null(facade_batch.multimesh)
		assert_not_null(direct_batch.multimesh)
		if facade_batch.multimesh == null or direct_batch.multimesh == null:
			continue
		assert_not_null(facade_batch.multimesh.mesh)
		assert_not_null(direct_batch.multimesh.mesh)
		if facade_batch.multimesh.mesh == null or direct_batch.multimesh.mesh == null:
			continue
		var expected_transforms: Array[Transform3D] = []
		var expected_material: Material = null
		match batch_name:
			"StairSteps":
				expected_transforms = step_xforms
				expected_material = TransitNetworkMaterialFactoryScript._mat(
					Color(0.34, 0.34, 0.36))
			"EscalatorSteps":
				expected_transforms = escalator_xforms
				expected_material = TransitNetworkMaterialFactoryScript._escalator_mat()
			"LiftBeacons":
				expected_transforms = lift_xforms
				expected_material = TransitNetworkMaterialFactoryScript._lift_mat()
		assert_eq(facade_batch.multimesh.transform_format, MultiMesh.TRANSFORM_3D)
		assert_eq(direct_batch.multimesh.transform_format,
			facade_batch.multimesh.transform_format)
		assert_eq(facade_batch.multimesh.instance_count, expected_transforms.size())
		assert_eq(direct_batch.multimesh.instance_count,
			facade_batch.multimesh.instance_count)
		assert_eq(direct_batch.multimesh.mesh, facade_batch.multimesh.mesh)
		assert_eq(facade_batch.material_override, expected_material)
		assert_eq(direct_batch.material_override, expected_material)
		for instance_index in expected_transforms.size():
			assert_eq(direct_batch.multimesh.get_instance_transform(instance_index),
				facade_batch.multimesh.get_instance_transform(instance_index))

	var empty_root := Node3D.new()
	add_child_autofree(empty_root)
	var empty_step_xforms: Array[Transform3D] = []
	var empty_escalator_xforms: Array[Transform3D] = []
	var empty_lift_xforms: Array[Transform3D] = []
	TransitNetworkAccessVisualBuilderScript.build(empty_root,
		empty_step_xforms, empty_escalator_xforms, empty_lift_xforms)
	assert_eq(empty_root.get_child_count(), 0,
		"leere Zugangsbatches erzeugen keine Szenenknoten")


func test_line_visual_builder_matches_visual_builder_output() -> void:
	var facade_root := Node3D.new()
	add_child_autofree(facade_root)
	var direct_root := Node3D.new()
	add_child_autofree(direct_root)
	var tube_u2: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP, 0.25), Vector3(1.0, 2.0, 3.0)),
		Transform3D(Basis.IDENTITY, Vector3(4.0, 5.0, 6.0)),
	]
	var tube_u8: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-2.0, 1.0, 8.0)),
	]
	var deck_u2: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(7.0, 8.0, 9.0)),
	]
	var deck_u8: Array[Transform3D] = [
		Transform3D(Basis(Vector3.RIGHT, -0.3), Vector3(3.0, 2.0, 1.0)),
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0)),
	]
	var tube_xforms: Dictionary = {"U2": tube_u2, "U8": tube_u8}
	var deck_xforms: Dictionary = {"U2": deck_u2, "U8": deck_u8}
	var step_xforms: Array[Transform3D] = []
	var escalator_xforms: Array[Transform3D] = []
	var lift_xforms: Array[Transform3D] = []
	var wall_xforms: Array[Transform3D] = []
	var cap_xforms: Array[Transform3D] = []
	var gang_xforms: Array[Transform3D] = []
	var gang_sizes: Array[Vector3] = []
	var facade_batches: Dictionary = {
		"step_xforms": step_xforms,
		"escalator_xforms": escalator_xforms,
		"lift_xforms": lift_xforms,
		"wall_xforms": wall_xforms,
		"cap_xforms": cap_xforms,
		"gang_xforms": gang_xforms,
		"gang_sizes": gang_sizes,
		"tube_xforms": tube_xforms.duplicate(true),
		"deck_xforms": deck_xforms.duplicate(true),
		"built_visuals": 7,
		"tunnels_visual": 2,
		"platforms_visual": 3,
	}
	assert_eq(TransitNetworkVisualBuilderScript.build(facade_root, facade_batches), 12)
	assert_true(facade_batches["tube_xforms"].is_empty())
	assert_true(facade_batches["deck_xforms"].is_empty())
	assert_eq(facade_root.get_child_count(), 4)
	var facade_tube := facade_root.get_node_or_null("Tunnel_U2") as MultiMeshInstance3D
	var facade_deck := facade_root.get_node_or_null("Platform_U2") as MultiMeshInstance3D
	assert_not_null(facade_tube)
	assert_not_null(facade_deck)
	if facade_tube == null or facade_deck == null:
		return
	if facade_tube.multimesh == null or facade_deck.multimesh == null:
		assert_not_null(facade_tube.multimesh)
		assert_not_null(facade_deck.multimesh)
		return
	assert_eq(TransitNetworkVisualBuilderScript.TUNNEL_RADIUS,
		TransitNetworkLineVisualBuilderScript.TUNNEL_RADIUS)
	TransitNetworkLineVisualBuilderScript.build(direct_root, tube_xforms, deck_xforms)
	assert_eq(direct_root.get_child_count(), facade_root.get_child_count())
	for batch_name: String in ["Tunnel_U2", "Tunnel_U8", "Platform_U2", "Platform_U8"]:
		var facade_batch := facade_root.get_node_or_null(batch_name) as MultiMeshInstance3D
		var direct_batch := direct_root.get_node_or_null(batch_name) as MultiMeshInstance3D
		assert_not_null(facade_batch)
		assert_not_null(direct_batch)
		if facade_batch == null or direct_batch == null:
			continue
		assert_eq(facade_batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert_eq(direct_batch.cast_shadow, facade_batch.cast_shadow)
		assert_not_null(facade_batch.multimesh)
		assert_not_null(direct_batch.multimesh)
		if facade_batch.multimesh == null or direct_batch.multimesh == null:
			continue
		assert_not_null(facade_batch.multimesh.mesh)
		assert_not_null(direct_batch.multimesh.mesh)
		if facade_batch.multimesh.mesh == null or direct_batch.multimesh.mesh == null:
			continue
		var is_tunnel: bool = batch_name.begins_with("Tunnel_")
		var line: String = batch_name.get_slice("_", 1)
		var expected_color: Color = TransitNetworkMaterialFactoryScript._line_color(line)
		var expected_transforms: Array = tube_xforms[line] if is_tunnel else deck_xforms[line]
		if not is_tunnel:
			expected_color = Color(0.62, 0.62, 0.60)
		assert_eq(facade_batch.multimesh.transform_format, MultiMesh.TRANSFORM_3D)
		assert_eq(direct_batch.multimesh.transform_format, facade_batch.multimesh.transform_format)
		assert_eq(facade_batch.multimesh.instance_count, expected_transforms.size())
		assert_eq(direct_batch.multimesh.instance_count, facade_batch.multimesh.instance_count)
		assert_eq(direct_batch.multimesh.mesh, facade_batch.multimesh.mesh)
		var facade_material := facade_batch.material_override as StandardMaterial3D
		var direct_material := direct_batch.material_override as StandardMaterial3D
		assert_not_null(facade_material)
		assert_not_null(direct_material)
		if facade_material == null or direct_material == null:
			continue
		assert_eq(facade_material.albedo_color, expected_color)
		assert_eq(direct_material.albedo_color, expected_color)
		for index in expected_transforms.size():
			assert_eq(direct_batch.multimesh.get_instance_transform(index),
				facade_batch.multimesh.get_instance_transform(index))


func test_line_visual_builder_keeps_empty_batches_empty() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	TransitNetworkLineVisualBuilderScript.build(root, {}, {})
	assert_eq(root.get_child_count(), 0,
		"leere Linienbatches laden ihre Meshes, erzeugen aber keine Szenenknoten")


func test_gang_visual_builder_matches_visual_builder_output() -> void:
	var gang_constant_aliases: Array = [
		[TransitNetworkGangVisualBuilderScript.GANG_HEIGHT,
			TransitNetworkVisualBuilderScript.GANG_HEIGHT, TransitNetwork.GANG_HEIGHT, 2.4],
		[TransitNetworkGangVisualBuilderScript.GANG_WIDTH,
			TransitNetworkVisualBuilderScript.GANG_WIDTH, TransitNetwork.GANG_WIDTH, 1.8],
		[TransitNetworkGangVisualBuilderScript.GANG_FUNNEL,
			TransitNetworkVisualBuilderScript.GANG_FUNNEL, TransitNetwork.GANG_FUNNEL, 1.0],
	]
	for aliases: Array in gang_constant_aliases:
		assert_eq(aliases[0], aliases[3])
		assert_eq(aliases[1], aliases[0])
		assert_eq(aliases[2], aliases[0])
	var facade_root := Node3D.new()
	add_child_autofree(facade_root)
	var direct_root := Node3D.new()
	add_child_autofree(direct_root)
	var source_gang_xforms: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP, 0.35), Vector3(1.0, 2.0, 3.0)),
		Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(-4.0, 1.0, 6.0)),
	]
	var gang_sizes: Array[Vector3] = [
		Vector3(2.5, 2.4, 1.8),
		Vector3(4.0, 2.6, 2.2),
	]
	var expected_scaled: Array[Transform3D] = [
		Transform3D(source_gang_xforms[0].basis.scaled(Vector3(2.5, 1.0, 1.0)),
			source_gang_xforms[0].origin),
		Transform3D(source_gang_xforms[1].basis.scaled(Vector3(4.0, 1.0, 1.0)),
			source_gang_xforms[1].origin),
	]
	assert_eq(TransitNetworkGangVisualBuilderScript.scaled_transforms(
		source_gang_xforms, gang_sizes), expected_scaled)
	var facade_gang_xforms: Array[Transform3D] = [
		source_gang_xforms[0], source_gang_xforms[1],
	]
	var facade_gang_sizes: Array[Vector3] = [gang_sizes[0], gang_sizes[1]]
	var step_xforms: Array[Transform3D] = []
	var escalator_xforms: Array[Transform3D] = []
	var lift_xforms: Array[Transform3D] = []
	var wall_xforms: Array[Transform3D] = []
	var cap_xforms: Array[Transform3D] = []
	var facade_batches: Dictionary = {
		"step_xforms": step_xforms,
		"escalator_xforms": escalator_xforms,
		"lift_xforms": lift_xforms,
		"wall_xforms": wall_xforms,
		"cap_xforms": cap_xforms,
		"gang_xforms": facade_gang_xforms,
		"gang_sizes": facade_gang_sizes,
		"deck_xforms": {},
		"tube_xforms": {},
		"built_visuals": 7,
		"tunnels_visual": 2,
		"platforms_visual": 3,
	}
	assert_eq(TransitNetworkVisualBuilderScript.build(facade_root, facade_batches), 12)
	assert_true(facade_batches["gang_xforms"].is_empty())
	assert_true(facade_batches["gang_sizes"].is_empty())
	assert_eq(facade_root.get_child_count(), 1)
	var facade_batch := facade_root.get_node_or_null("Gang") as MultiMeshInstance3D
	assert_not_null(facade_batch)
	if facade_batch == null or facade_batch.multimesh == null:
		return
	assert_not_null(facade_batch.multimesh.mesh)
	TransitNetworkGangVisualBuilderScript.build(direct_root,
		source_gang_xforms, gang_sizes)
	assert_eq(direct_root.get_child_count(), 1)
	var direct_batch := direct_root.get_node_or_null("Gang") as MultiMeshInstance3D
	assert_not_null(direct_batch)
	if direct_batch == null or direct_batch.multimesh == null:
		return
	assert_not_null(direct_batch.multimesh.mesh)
	assert_eq(facade_batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq(direct_batch.cast_shadow, facade_batch.cast_shadow)
	assert_eq(facade_batch.multimesh.transform_format, MultiMesh.TRANSFORM_3D)
	assert_eq(direct_batch.multimesh.transform_format, facade_batch.multimesh.transform_format)
	assert_eq(facade_batch.multimesh.instance_count, source_gang_xforms.size())
	assert_eq(direct_batch.multimesh.instance_count, facade_batch.multimesh.instance_count)
	assert_eq(direct_batch.multimesh.mesh, facade_batch.multimesh.mesh)
	var expected_material: StandardMaterial3D = TransitNetworkMaterialFactoryScript._mat(
		Color(0.22, 0.22, 0.24))
	assert_eq(facade_batch.material_override, expected_material)
	assert_eq(direct_batch.material_override, expected_material)
	for index in source_gang_xforms.size():
		assert_eq(direct_batch.multimesh.get_instance_transform(index),
			facade_batch.multimesh.get_instance_transform(index))
	var empty_root := Node3D.new()
	add_child_autofree(empty_root)
	var empty_xforms: Array[Transform3D] = []
	var empty_sizes: Array[Vector3] = []
	TransitNetworkGangVisualBuilderScript.build(empty_root, empty_xforms, empty_sizes)
	assert_true(TransitNetworkGangVisualBuilderScript.scaled_transforms(
		empty_xforms, empty_sizes).is_empty())
	assert_eq(empty_root.get_child_count(), 0,
		"leere Gangbatches erzeugen keinen Szenenknoten")


func test_shaft_visual_builder_matches_visual_builder_output() -> void:
	var facade_root := Node3D.new()
	add_child_autofree(facade_root)
	var direct_root := Node3D.new()
	add_child_autofree(direct_root)
	var wall_xforms: Array[Transform3D] = [
		Transform3D(Basis(Vector3.UP, 0.2), Vector3(1.0, 2.0, 3.0)),
	]
	var cap_xforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-4.0, 0.0, 5.0)),
		Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(6.0, 0.0, -7.0)),
	]
	var facade_wall_xforms: Array[Transform3D] = [wall_xforms[0]]
	var facade_cap_xforms: Array[Transform3D] = [cap_xforms[0], cap_xforms[1]]
	var step_xforms: Array[Transform3D] = []
	var escalator_xforms: Array[Transform3D] = []
	var lift_xforms: Array[Transform3D] = []
	var gang_xforms: Array[Transform3D] = []
	var gang_sizes: Array[Vector3] = []
	var facade_batches: Dictionary = {
		"step_xforms": step_xforms,
		"escalator_xforms": escalator_xforms,
		"lift_xforms": lift_xforms,
		"wall_xforms": facade_wall_xforms,
		"cap_xforms": facade_cap_xforms,
		"gang_xforms": gang_xforms,
		"gang_sizes": gang_sizes,
		"deck_xforms": {},
		"tube_xforms": {},
		"built_visuals": 4,
		"tunnels_visual": 3,
		"platforms_visual": 2,
	}
	assert_eq(TransitNetworkVisualBuilderScript.build(facade_root, facade_batches), 9)
	assert_true(facade_batches["wall_xforms"].is_empty())
	assert_true(facade_batches["cap_xforms"].is_empty())
	assert_eq(facade_root.get_child_count(), 2)
	assert_eq(TransitNetworkVisualBuilderScript.TUNNEL_DEPTH,
		TransitNetworkShaftVisualBuilderScript.TUNNEL_DEPTH)
	assert_eq(TransitNetworkVisualBuilderScript.MAX_SHAFT_RUN,
		TransitNetworkShaftVisualBuilderScript.MAX_SHAFT_RUN)
	TransitNetworkShaftVisualBuilderScript.build(direct_root, wall_xforms, cap_xforms)
	assert_eq(direct_root.get_child_count(), facade_root.get_child_count())
	for batch_name: String in ["ShaftWalls", "AccessMarks"]:
		var facade_batch := facade_root.get_node_or_null(batch_name) as MultiMeshInstance3D
		var direct_batch := direct_root.get_node_or_null(batch_name) as MultiMeshInstance3D
		assert_not_null(facade_batch)
		assert_not_null(direct_batch)
		if facade_batch == null or direct_batch == null:
			continue
		assert_eq(facade_batch.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert_eq(direct_batch.cast_shadow, facade_batch.cast_shadow)
		assert_not_null(facade_batch.multimesh)
		assert_not_null(direct_batch.multimesh)
		if facade_batch.multimesh == null or direct_batch.multimesh == null:
			continue
		assert_not_null(facade_batch.multimesh.mesh)
		assert_not_null(direct_batch.multimesh.mesh)
		if facade_batch.multimesh.mesh == null or direct_batch.multimesh.mesh == null:
			continue
		var expected_count: int
		var expected_material: StandardMaterial3D
		if batch_name == "ShaftWalls":
			expected_count = wall_xforms.size()
			expected_material = TransitNetworkMaterialFactoryScript._mat(
				Color(0.26, 0.26, 0.28))
		else:
			expected_count = cap_xforms.size()
			expected_material = TransitNetworkMaterialFactoryScript._mat(
				Color(0.95, 0.78, 0.10))
		assert_eq(facade_batch.multimesh.transform_format, MultiMesh.TRANSFORM_3D)
		assert_eq(direct_batch.multimesh.transform_format, facade_batch.multimesh.transform_format)
		assert_eq(facade_batch.multimesh.instance_count, expected_count)
		assert_eq(direct_batch.multimesh.instance_count, facade_batch.multimesh.instance_count)
		assert_eq(direct_batch.multimesh.mesh, facade_batch.multimesh.mesh)
		assert_eq(facade_batch.material_override, expected_material)
		assert_eq(direct_batch.material_override, expected_material)
		for index in expected_count:
			assert_eq(direct_batch.multimesh.get_instance_transform(index),
				facade_batch.multimesh.get_instance_transform(index))
	var empty_root := Node3D.new()
	add_child_autofree(empty_root)
	var empty_wall_xforms: Array[Transform3D] = []
	var empty_cap_xforms: Array[Transform3D] = []
	TransitNetworkShaftVisualBuilderScript.build(
		empty_root, empty_wall_xforms, empty_cap_xforms)
	assert_eq(empty_root.get_child_count(), 0,
		"leere Schachtbatches erzeugen keine Szenenknoten")


func test_arten_aus_dem_datensatz() -> void:
	# Der Datensatz kennt Treppen, Rolltreppen, Aufzuege und reine Zugangs-
	# punkte. Mindestens drei davon muessen als Schacht auftauchen, sonst
	# wurde die Art-Filterung zu grob.
	var kinds: Dictionary = {}
	for entry: Dictionary in _net.shaft_positions:
		kinds[String(entry["kind"])] = true
	assert_gte(kinds.size(), 3, "Schacht-Arten: %s" % str(kinds.keys()))


func test_schaechte_stehen_auf_der_erde() -> void:
	# Ein Zugang ist ein Punkt in der Strasse: seine Tiefe ist der Bahnsteig
	# darunter, nicht seine eigene Lage. Ein Schacht mit Tiefe 0 waere ein
	# Loch ohne Bedeutung.
	for entry: Dictionary in _net.shaft_positions:
		assert_gt(float(entry["depth"]), 1.0, "Tiefe des Schachts bei %s"
			% str(entry["position"]))


func test_jolt_bodybudget() -> void:
	# Harte Grenze: Jolt bricht bei 10 240 Bodies ab ("Failed to create
	# underlying Jolt Physics body"), danach hat der Spieler GAR keine
	# Kollision mehr. Vorher waren es 33 Bodies pro Schacht (5643 nur fuer
	# Treppen); jetzt genau einer.
	var bodies: int = _net.find_children("*", "StaticBody3D", true, false).size()
	assert_lt(bodies, _net.shafts + _net.tunnels + 2,
		"hoechstens ein Body pro Schacht/Tunnel (gemessen: %d bei %d Schaechten)"
		% [bodies, _net.shafts])


func test_bahnsteig_tiefe_passt_zur_kollision() -> void:
	# Ohne Physik-Frame existiert der neu gebaute StaticBody im Physikraum
	# noch nicht, und der Raycast trifft nichts (gemessen: "Bahnsteig hat
	# Kollision" schlug fehl, obwohl die Kollision da war).
	for k in 4:
		await get_tree().physics_frame
	# Bahnsteigdeck liegt bei y = -depth + 0.2, die Kollisionsbox (Hoehe 0.4)
	# darunter -> Oberkante genau auf -depth. Ein Raycast nach unten muss sie
	# treffen; frueher lag sie 8,6 statt 9,0 m tief.
	var record: Dictionary = _net.platforms[0]
	var center: Vector2 = record["center"]
	var depth: float = float(record["depth"])
	var space: PhysicsDirectSpaceState3D = _net.get_world_3d().direct_space_state
	var from := Vector3(center.x, depth + 20.0, center.y)
	var to := Vector3(center.x, -depth - 20.0, center.y)
	# Der erste Treffer kann ein fremder Koerper sein (Rampe eines Zugangs,
	# der ueber dem Bahnsteig liegt). Deshalb weiter nach unten tasten, bis der
	# TunnelBody der Linie getroffen wird.
	var top_y: float = INF
	for step in 8:
		var hit: Dictionary = space.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, to))
		if hit.is_empty():
			break
		var collider: Object = hit.get("collider")
		var cname: String = String(collider.name) if collider != null else ""
		if cname.begins_with("TunnelBody"):
			top_y = float(hit["position"].y)
			break
		from = (hit["position"] as Vector3) - Vector3(0.0, 0.05, 0.0)
	assert_ne(top_y, INF, "Bahnsteig hat Kollision")
	if top_y != INF:
		assert_almost_eq(top_y, -depth, 0.35,
			"Bahnsteigoberkante liegt auf Bahnsteigtiefe")


func test_aussparung_im_strassenboden() -> void:
	# Ohne Aussparung deckt die Bodenplatte den Graben zu und niemand kommt
	# hinunter. Die Rechtecke muessen beim Netz bekannt UND an die
	# Chunk-Kollision durchgereicht sein.
	assert_eq(_net.carve_rects.size(), _net.shafts, "ein Rechteck je Schacht")
	assert_eq(ChunkCollision.carve_rects.size(), _net.carve_rects.size(),
		"Chunk-Kollision kennt die Aussparungen")
	var r: Rect2 = _net.carve_rects[0]
	assert_gt(r.size.x, 4.0, "Graben ist lang genug fuer eine Rampe")
	assert_gt(r.size.y, 1.5, "Graben ist breiter als die Kapsel")


func test_strassenboden_bleibt_neben_dem_graben() -> void:
	# Der Boden wird nur IM Graben entfernt, nicht im ganzen Streifen: eine
	# 10-m-Streifen-Aussparung riss ein Loch vor die Treppe (gemessen:
	# Spieler fiel 520 m).
	ChunkCollision.carve_rects = [Rect2(Vector2(100.0, 0.0), Vector2(20.0, 3.0))]
	var origin := Vector2(0.0, 0.0)
	var full: Array = ChunkCollision._street_rects(90.0, 110.0, Vector2(-10.0, 10.0), origin)
	var area: float = 0.0
	for block: Array in full:
		var xs: Vector2 = block[0]
		var zs: Vector2 = block[1]
		area += (xs.y - xs.x) * (zs.y - zs.x)
	# Streifen 20 x 20 = 400. Der Graben reicht von x = 100 bis 120, in diesen
	# Streifen (90..110) also nur 10 m — und nur 3 m in Z. Fehlen duerfen
	# 10 x 3 = 30, nicht der ganze 20 x 20-Streifen.
	assert_almost_eq(area, 370.0, 1.0, "nur der Graben fehlt, nicht der Streifen")


func test_zugang_ist_begehbar() -> void:
	# Echter CharakterBody3D auf der Strasse, 6 m vor dem Graben, dann
	# hineinlaufen — mit echten Physik-Frames. Ohne `await physics_frame`
	# sind die Kontakte im Test veraltet und die Messung wertlos.
	var acc: Dictionary = _shaft_in_chunk()
	assert_false(acc.is_empty(), "ein Schacht liegt vollstaendig in seiner Kachel")
	if acc.is_empty():
		return
	var c: Vector2 = acc["position"]
	var chunk_size: float = WorldBuilder.get_chunk_size()
	var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(c.x, 0.0, c.y))
	var org: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var origin := Vector2(org.x, org.z)
	var chunk := Node3D.new()
	add_child_autofree(chunk)
	chunk.position = Vector3(origin.x, 0.0, origin.y)
	ChunkCollision.attach(chunk, chunk_size, origin)
	for k in 4:
		await get_tree().physics_frame
	# Halbe Strecke: das reicht als Beweis und laeuft in einem Testlauf.
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	body.add_child(shape)
	body.collision_layer = 4
	body.collision_mask = 1
	add_child_autofree(body)
	body.global_position = Vector3(c.x - 6.0, 1.2, c.y)
	var lowest: float = 0.0
	var frames_on_floor: int = 0
	for i in 700:
		body.velocity.x = 3.0
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
		lowest = minf(lowest, body.global_position.y)
		if body.is_on_floor():
			frames_on_floor += 1
	assert_gt(frames_on_floor, 500, "der Koerper steht auf dem Weg (nicht im Fall)")
	assert_lt(lowest, -3.0, "der Koerper kommt unter die Strasse hinab")


func test_rueckweg_funktioniert() -> void:
	# Eine Treppe, aus der man nicht herauskommt, ist ein Kaefig.
	var acc: Dictionary = _shaft_in_chunk()
	assert_false(acc.is_empty(), "ein Schacht liegt vollstaendig in seiner Kachel")
	if acc.is_empty():
		return
	var c: Vector2 = acc["position"]
	var chunk_size: float = WorldBuilder.get_chunk_size()
	var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(c.x, 0.0, c.y))
	var org: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var origin := Vector2(org.x, org.z)
	var chunk := Node3D.new()
	add_child_autofree(chunk)
	chunk.position = Vector3(origin.x, 0.0, origin.y)
	ChunkCollision.attach(chunk, chunk_size, origin)
	for k in 4:
		await get_tree().physics_frame
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	body.add_child(shape)
	body.collision_layer = 4
	body.collision_mask = 1
	add_child_autofree(body)
	# Direkt auf die Rampe setzen (kein 20-Meter-Fall in einem Testlauf).
	body.global_position = Vector3(c.x + 12.0, -2.0, c.y)
	for i in 320:
		body.velocity.x = -3.0
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
	assert_gt(body.global_position.y, -1.5, "Rueckweg fuehrt wieder nach oben")

## Roadmap 3.3 — Verbindungsgang Schacht -> Bahnsteig begehbar.
##
## Fruehere Fassungen endeten im Nichts: der Koerper lief die Rampe hinunter und
## blieb auf dem Podest stehen. Hier laeuft er dieselbe Strecke in echten
## Physik-Frames bis zur Muendung auf dem Bahnsteig.
func test_gang_zum_bahnsteig_ist_begehbar() -> void:
	# Autoload-Streamer ZUERST zuruecksetzen. Er stromt ab dem ersten Frame um
	# `focus_position` (0,0) und laedt dabei auch `Chunk_-1_-3` — und zwar mit
	# einem `_add_ground()`, das `carve_rects` noch NICHT kennt, weil
	# `main._ready()` das Netz erst spaeter baut. Diese alte Bodenplatte liegt
	# dann unter dem Test-Chunk und deckt den Graben zu: gemessen (2026-12-01)
	# traf ein Ray in die Grabmitte bei y = 0,18 auf
	# `/root/ChunkStreamer/Chunk_-1_-3/Collision/GroundBody_25_0` statt ins
	# Leere, und der Koerper lief ueber die Strasse (y = 1,08) statt die Rampe
	# hinunter. Der Test baut seine Kachel selbst und braucht keinen Streamer.
	ChunkStreamer.reset()
	var world := Node3D.new()
	add_child_autofree(world)
	var net := TransitNetwork.new()
	net.enabled = false
	world.add_child(net)
	net.build()
	# Nicht der ERSTE Schacht mit Gang: seit das Netz ganz Berlin abdeckt, gibt
	# es 208 im Radius, und der erste liegt dicht an der Kachelkante (seine
	# 29 m lange Rampe ragt in den Nachbarchunk, den der Test nicht baut) oder
	# am Fluss (dort schneidet `_river_spans` das Band auf). Gesucht ist ein
	# Schacht, dessen Graben KOMPLETT in seiner Kachel liegt — dieselbe Auswahl
	# wie in `_shaft_in_chunk()`.
	var size: float = WorldBuilder.get_chunk_size()
	var idx: int = -1
	for i in net.gang_targets.size():
		if net.gang_targets[i] == Vector2.INF:
			continue
		var cc: Vector2 = net.shaft_positions[i]["position"]
		var ccoord: Vector2i = WorldBuilder.world_to_chunk(Vector3(cc.x, 0.0, cc.y))
		var corg: Vector3 = WorldBuilder.chunk_to_world(ccoord.x, ccoord.y)
		var clx: float = cc.x - corg.x
		var clz: float = cc.y - corg.z
		if clx < -size * 0.5 + 10.0 or clx > size * 0.5 - 40.0:
			continue
		if absf(clz) > size * 0.5 - 10.0:
			continue
		# Auch das GANGZIEL muss in der Kachel liegen. Der Test baut nur eine
		# Kachel; ein Gang, der 1,8 m hinter die Grenze reicht, laeuft auf
		# Kollision, die es hier nicht gibt — gemessen (2026-12-01): Ziel bei
		# lokal x = 126,8 bei Grenze 125, der Koerper kam 0,2 m weit und der
		# Test war rot, obwohl die Geometrie stimmte.
		var g: Vector2 = net.gang_targets[i]
		var gcoord: Vector2i = WorldBuilder.world_to_chunk(Vector3(g.x, 0.0, g.y))
		if gcoord != ccoord:
			continue
		var glx: float = g.x - corg.x
		var glz: float = g.y - corg.z
		if absf(glx) > size * 0.5 - 2.0 or absf(glz) > size * 0.5 - 2.0:
			continue
		# Seit der Gang einen KNICK haben darf, liegt der Knick hinter der
		# Stirnwand und damit moeglicherweise in der Nachbarkachel — dort ist im
		# Test keine Kollision. Ein Schacht mit geknicktem Gang wird deshalb
		# uebersprungen; gerade Gaenge decken denselben Lauf ab (Rampе, Podest,
		# Gang, Muendung) und sind der haeufigere Fall.
		var legs: Array = net.gang_legs[i] if i < net.gang_legs.size() else []
		if legs.size() > 2:
			continue
		idx = i
		break
	assert_gte(idx, 0, "mindestens ein Schacht mit Verbindungsgang")
	if idx < 0:
		return
	# Namen sind dreistellig, damit Index und `find_children`-Reihenfolge
	# zusammenpassen (vorher kam "ShaftBody_10" vor "ShaftBody_2").
	var shaft_body := net.get_node("TransitNetwork/ShaftBody_%03d" % (idx + 1)) as StaticBody3D
	assert_not_null(shaft_body, "Schachtkoerper gefunden")
	var acc: Dictionary = net.shaft_positions[idx]
	var c: Vector2 = acc["position"]
	var depth: float = float(acc["depth"])
	var goal: Vector2 = net.gang_targets[idx]
	assert_ne(goal, Vector2.INF, "Gangziel bekannt")
	var sz: float = size
	var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(c.x, 0.0, c.y))
	var org: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var cs := Node3D.new()
	world.add_child(cs)
	cs.position = Vector3(org.x, 0.0, org.z)
	ChunkCollision.attach(cs, sz, Vector2(org.x, org.z))
	for k in 4:
		await get_tree().physics_frame
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	body.add_child(shape)
	body.collision_layer = 4
	body.collision_mask = 1
	world.add_child(body)
	body.global_position = Vector3(c.x - 4.0, 1.5, c.y)
	var best_y: float = 0.0
	# Phase 0: Rampe hinunter (Richtung +X), bis unter y = -3.
	for i in 400:
		body.velocity.x = 2.5
		body.velocity.z = 0.0
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
		best_y = minf(best_y, body.global_position.y)
		if body.global_position.y < -3.0:
			break
	assert_lt(best_y, -2.5, "Rampe fuehrt unter die Strasse")
	# Podest- und Gangmasse aus der Schachtgeometrie ableiten statt sie zu
	# raten: `run` haengt an `depth` (RAMP_SLOPE 0,34), das Podest ist 2,4 m
	# lang und beginnt am Rampenfuss. Vorher standen hier feste 28,6/29,6 —
	# die stammen von der 1,5-km-Geometrie mit 9 m tiefen Schaechten und
	# passen bei `depth = 5,0` (run 14,7) nicht mehr: das Podest endet bei
	# 19,4, die Stirnwand steht bei 19,5. Der Koerper lief deshalb bis 19,8
	# in die Wand und die Gangetappe startete 10 m hinter ihrem Anfang.
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var landing_len: float = 2.4
	var landing_end: float = entrance_x + run + landing_len
	# Etappe 1: weiter die Rampe hinunter bis zum Fuss (nur +X). Wer sofort
	# diagonal zum Gangziel steuert, drueckt in die Schachtwand und bleibt
	# stehen (gemessen: y = -2,75, genau die Rampenoberflaeche).
	for i in 900:
		body.velocity.x = 4.0
		body.velocity.z = 0.0
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
		best_y = minf(best_y, body.global_position.y)
		# Am Podest anhalten, NICHT weiterlaufen: dahinter liegt die Stirnwand.
		# Ihre Vorderkante liegt bei `landing_end + 0.2`, die Kapsel (r = 0,4)
		# kommt also nur bis `landing_end - 0.2`. Weiter zu zielen hiesse,
		# gegen die Wand zu laufen und die Etappe 2 von dort zu starten.
		if body.global_position.x > c.x + landing_end - 0.4:
			break
	assert_lt(best_y, -depth + 1.0, "Rampe fuehrt bis auf Podestniveau")
	# Podest ist ab dem Rampenfuss begehbar — nicht erst an seinem Ende. Die
	# alte Schwelle (28,6) war laenger als das Podest bei `depth = 5` (19,4).
	assert_gt(body.global_position.x - c.x, entrance_x + run,
		"Koerper steht auf dem Podest")
	# Etappe 2: erst auf die Podestmitte, dann in den Gang.
	#
	# Die Mündung liegt am HINTEREN Podestrand, nicht in der Podestmitte. Bei
	# einem Bahnsteig westlich des Schachts zeigt der Gang nach -x; der Körper
	# muss dann von der Podestmitte aus ZURÜCK laufen. Vorher stand hier ein
	# fester +x-Zwischenschritt ("geradeaus auf die Podestmitte") — bei einem
	# rückwärts laufenden Gang lief der Körper damit weiter nach vorn, stand
	# danach an der Stirnwand und kam 1,0 m weit.
	#
	# Deshalb: Zielpunkt ist die Podestmitte, aber der Weg dorthin darf in
	# BEIDE x-Richtungen gehen. Erreicht wird sie, wenn er nah genug dran ist,
	# unabhängig davon, von welcher Seite er kommt.
	var start_z: float = body.global_position.z
	var podest_mitte: Vector2 = Vector2(c.x + entrance_x + run + landing_len * 0.5, c.y)
	for i in 240:
		var dp: Vector2 = podest_mitte - Vector2(body.global_position.x, body.global_position.z)
		body.velocity.x = clampf(dp.x, -2.0, 2.0) if absf(dp.x) > 0.15 else 0.0
		body.velocity.z = clampf(dp.y, -2.0, 2.0) if absf(dp.y) > 0.15 else 0.0
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
		if Vector2(body.global_position.x, body.global_position.z).distance_to(podest_mitte) <= 0.6:
			break
	var stuck: int = 0
	var last: Vector3 = body.global_position
	for i in 3000:
		var d := Vector3(goal.x - body.global_position.x, 0.0,
			goal.y - body.global_position.z)
		var dir: Vector3 = d.normalized() if d.length() > 0.6 else Vector3.ZERO
		body.velocity.x = dir.x * 2.5
		body.velocity.z = dir.z * 2.5
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
		best_y = minf(best_y, body.global_position.y)
		if body.global_position.distance_to(last) < 0.01:
			stuck += 1
		else:
			stuck = 0
		last = body.global_position
		if stuck > 90:
			break
		var flat := Vector2(body.global_position.x, body.global_position.z)
		if body.global_position.y < -depth - 2.0:
			break
		if flat.distance_to(goal) < 5.0:
			break
	# Boden im Schacht/Podest = -depth - 0,2 m (Plattendicke), die Kapsel steht
	# also gut 0,9 m darueber: -depth + 0,7 ist die Untergrenze.
	assert_lt(best_y, -depth + 1.0,
		"Koerper erreicht das Bahnsteigniveau (gemessen %.2f, Ziel %.2f)"
		% [best_y, -depth])
	# Zurueckgelegte Strecke euklidisch, nicht nur in z: ein Gang nach Westen
	# aendert z kaum, einer nach Norden fast nur z.
	var travelled: float = Vector2(body.global_position.x - (c.x + entrance_x + run + landing_len),
		body.global_position.z - start_z).length()
	# Ganglaenge aus der Geometrie, nicht geraten: die Strecke laeuft vom
	# Rampenfuss bis zur Bahnsteigachse. Die Schleife oben bricht bei
	# `distance_to(goal) < 5,0` ab, also bleiben mindestens `walk - 5,0` Meter
	# uebrig. Die alte Festschwelle 20,0 war knapp daneben: bei `depth = 5,0`
	# ist der Gang nur 24,8 m lang, der Koerper kam auf 19,8 m und der Test
	# war rot, obwohl er am Ziel stand.
	var foot := Vector2(c.x + entrance_x + run + landing_len, c.y)
	var walk_len: float = foot.distance_to(goal)
	assert_gt(travelled, walk_len - 6.0,
		"Koerper laeuft den Gang entlang (%.1f von %.1f m)" % [travelled, walk_len])
	assert_lt(Vector2(body.global_position.x, body.global_position.z).distance_to(goal),
		6.0, "Koerper erreicht die Bahnsteigmuendung")

## Roadmap 3.3 — kein Gang durch einen fremden Zugang.
##
## Berliner Zugänge stehen dicht: gemessen liegen **898 Schachtpaare** unter
## 60 m auseinander. Ein Gang ist ein 3,8 m breites Bauwerk mit Wänden und
## Decke und kann nicht durch einen fremden Graben führen — vorher blieb der
## Körper nach 23,1 m an dessen Podeststirnwand stehen.
func test_kein_gang_durch_einen_fremden_zugang() -> void:
	var net := TransitNetwork.new()
	net.enabled = false
	add_child_autofree(net)
	net.build()
	# Der Prüfpunkt ist die Geometrie, nicht die Zählung: für jeden gebauten
	# Gang wird jeder Wegpunkt gegen jeden anderen Zugang geprüft.
	var verletzungen: int = 0
	var geprueft: int = 0
	for i in net.gang_legs.size():
		var route: Array = net.gang_legs[i]
		if route.size() < 2:
			continue
		geprueft += 1
		var me: Vector2 = net.shaft_positions[i]["position"]
		for k in route.size() - 1:
			var from: Vector2 = route[k]
			var to: Vector2 = route[k + 1]
			var n: int = maxi(1, int(ceil(from.distance_to(to))))
			for j in n + 1:
				var p: Vector2 = from.lerp(to, float(j) / float(n))
				if net._point_blocked(p, me):
					verletzungen += 1
					break
	assert_gt(geprueft, 0, "es gibt Gaenge zu pruefen")
	assert_eq(verletzungen, 0,
		"kein Gang laeuft durch einen fremden Zugang (%d von %d verletzt)"
		% [verletzungen, geprueft])

## Roadmap 3.3 — die Wegpunkte passen zu den gebauten Schenkeln.
func test_gang_wegpunkte_sind_vollstaendig() -> void:
	var net := TransitNetwork.new()
	net.enabled = false
	add_child_autofree(net)
	net.build()
	assert_eq(net.gang_legs.size(), net.gang_targets.size(),
		"gang_legs laeuft parallel zu gang_targets")
	var mit_knick: int = 0
	var gerade: int = 0
	for i in net.gang_legs.size():
		var route: Array = net.gang_legs[i]
		if net.gang_targets[i] == Vector2.INF:
			assert_eq(route.size(), 0, "ohne Ziel keine Route")
			continue
		assert_gte(route.size(), 2, "Route hat mindestens Anfang und Ende")
		# Der letzte Wegpunkt ist das gemeldete Gangziel.
		assert_eq(route[route.size() - 1], net.gang_targets[i],
			"letzter Wegpunkt == gang_targets[%d]" % i)
		# Die Summe der Schenkel bleibt innerhalb der Baugrenze.
		var gesamt: float = 0.0
		for k in route.size() - 1:
			gesamt += (route[k] as Vector2).distance_to(route[k + 1])
		assert_lte(gesamt, TransitNetwork.GANG_MAX_LENGTH + 0.01,
			"Gang %d ist %.1f m lang (Grenze %.1f)" % [i, gesamt,
				TransitNetwork.GANG_MAX_LENGTH])
		if route.size() > 2:
			mit_knick += 1
		else:
			gerade += 1
	print("  Gaenge: %d gerade, %d mit Knick" % [gerade, mit_knick])
	assert_gt(gerade + mit_knick, 0, "mindestens ein Gang gebaut")


## Roadmap 3.3 — die Gangabdeckung ist dokumentiert und wird nicht kleiner.
##
## Die Zahl ist bewusst eine UNTERGRENZE: sie steigt, wenn die Wegsuche besser
## wird, und der Test schlaegt an, wenn eine Aenderung Gaenge kostet.
func test_gangabdeckung_nicht_verschlechtert() -> void:
	var net := TransitNetwork.new()
	net.enabled = false
	add_child_autofree(net)
	net.build()
	var mit: int = 0
	for g in net.gang_targets:
		if g != Vector2.INF:
			mit += 1
	print("  Gaenge mit Anschluss: %d von %d Zugängen"
		% [mit, net.gang_targets.size()])
	assert_gte(mit, 40, "mindestens 40 von 208 Zugaengen haben einen Gang")
	assert_lt(mit, net.gang_targets.size(),
		"nicht jeder Zugang kann einen Gang haben (Berliner Dichte)")


## Roadmap 3.3 — Beschilderung an den Zugängen.
##
## Ohne Schild ist ein Zugang nur eine 3,1 m breite Aussparung im Bürgersteig.
## Geprüft wird, dass die Schilder die Linie nennen, wenn der Datensatz sie
## hergibt, und dass der Pool nur in der Nähe Labels zeigt.
func test_schilder_nennen_linie_und_zugangsart() -> void:
	var net := TransitNetwork.new()
	net.enabled = false
	add_child_autofree(net)
	net.build()
	assert_eq(_net.signs.size(), _net.shaft_positions.size(),
		"jeder Zugang hat einen Schildeintrag")
	var mit_linie := 0
	var mit_art := 0
	for entry: Dictionary in net.signs:
		var text: String = String(entry["text"])
		assert_ne(text, "", "Schildtext ist nicht leer")
		if text.begins_with("U2") or text.begins_with("U5") or text.begins_with("U8"):
			mit_linie += 1
		if text.contains("Aufzug") or text.contains("Rolltreppe") \
				or text.contains("Treppe"):
			mit_art += 1
	# Zugänge ohne Linienangabe gibt es im Datensatz wirklich (111 der 329
	# Punkte, alle weiter als 60 m von jeder Achse entfernt). Sie zeigen
	# "U-Bahn" statt einer geratenen Linie.
	assert_gt(mit_linie, 40, "die meisten Schilder nennen ihre Linie")
	assert_gt(mit_art, 40, "Zugangsart steht auf dem Schild")


func test_schilder_pool_zeigt_nur_naehe() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	var net := TransitNetwork.new()
	net.enabled = false
	world.add_child(net)
	net.build()
	var labels: Array = world.find_children("*", "Label3D", true, false)
	# 171 Schilder = 171 Draw Calls waeren zu teuer; der Pool ist fest.
	assert_eq(labels.size(), net.SIGN_POOL, "ein Label je Poolplatz, nicht je Zugang")
	assert_lt(labels.size(), net.signs.size(), "weniger Labels als Schilder")
	var player := Node3D.new()
	player.add_to_group(&"player")
	world.add_child(player)
	var pos: Vector2 = net.shaft_positions[0]["position"]
	player.global_position = Vector3(pos.x, 0.0, pos.y)
	net._update_signs()
	var nah := 0
	for label: Label3D in labels:
		if label.visible:
			nah += 1
	assert_gt(nah, 0, "in der Nähe steht mindestens ein Schild")
	player.global_position = Vector3(9000.0, 0.0, 9000.0)
	net._update_signs()
	var fern := 0
	for label: Label3D in labels:
		if label.visible:
			fern += 1
	assert_eq(fern, 0, "weit weg ist kein Schild sichtbar")


func test_transit_anker_ist_der_spielstart() -> void:
	# Der Anker steht ZWEIMAL im Repo: in `tools/build_transit_stops.py`
	# (ANCHOR_X/ANCHOR_Z, wo die 329 Zugänge projiziert werden) und in
	# `world_builder.gd::player_spawn()`. Laufen sie auseinander, liegt das
	# gesamte Untergrundnetz neben der Stadt — und niemand merkt es, weil das
	# Netz relativ zu seinem eigenen Anker gebaut wird. Die JSON-Datei trägt
	# den Anker mit, also gegen den prüfen.
	var doc: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/transit_stops.json"))
	assert_not_null(doc, "transit_stops.json lesbar")
	if doc == null:
		return
	var anchor: Dictionary = (doc as Dictionary).get("anchor", {})
	assert_false(anchor.is_empty(), "Datei nennt ihren Anker")
	var spawn := WorldBuilder.player_spawn()
	assert_almost_eq(float(anchor.get("x", -999.0)), spawn.x, 0.01,
		"Anker-x == Spielstart-x")
	assert_almost_eq(float(anchor.get("z", -999.0)), spawn.z, 0.01,
		"Anker-z == Spielstart-z")
	# Und der Tool-Quelltext muss denselben Wert haben (sonst projiziert ein
	# Neu-Bau wieder woanders hin).
	var tool: String = FileAccess.get_file_as_string("res://tools/build_transit_stops.py")
	assert_true(tool.contains("ANCHOR_X = %.1f" % spawn.x),
		"build_transit_stops.py hat ANCHOR_X = %.1f" % spawn.x)
	assert_true(tool.contains("ANCHOR_Z = %.1f" % spawn.z),
		"build_transit_stops.py hat ANCHOR_Z = %.1f" % spawn.z)
