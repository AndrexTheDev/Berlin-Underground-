extends GutTest
## Focused coverage for the extracted shaft and gang builder facades.

const TransitNetworkGangRouteHelperScript := preload(
	"res://scripts/world/transit_network_gang_route_helper.gd")
const TransitNetworkGangRoutePlannerScript := preload(
	"res://scripts/world/transit_network_gang_route_planner.gd")
const TransitNetworkGangBuilderScript := preload(
	"res://scripts/world/transit_network_gang_builder.gd")
const TransitNetworkGangSegmentBuilderScript := preload(
	"res://scripts/world/transit_network_gang_segment_builder.gd")
const TransitNetworkShaftGeometryBuilderScript := preload(
	"res://scripts/world/transit_network_shaft_geometry_builder.gd")
const TransitNetworkShaftCollisionBuilderScript := preload(
	"res://scripts/world/transit_network_shaft_collision_builder.gd")
const TransitNetworkShaftApproachCollisionBuilderScript := preload(
	"res://scripts/world/transit_network_shaft_approach_collision_builder.gd")
const TransitNetworkShaftWallCollisionBuilderScript := preload(
	"res://scripts/world/transit_network_shaft_wall_collision_builder.gd")
const TransitNetworkShaftTargetHelperScript := preload(
	"res://scripts/world/transit_network_shaft_target_helper.gd")
const TransitNetworkShaftStopHelperScript := preload(
	"res://scripts/world/transit_network_shaft_stop_helper.gd")
const TransitNetworkShaftBuildCoordinatorScript := preload(
	"res://scripts/world/transit_network_shaft_build_coordinator.gd")

var _network: TransitNetwork


func _make_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	network.build_visuals = true
	network.build_collision = true
	network.carve_ground = true
	add_child_autofree(network)
	network._root = Node3D.new()
	network._root.name = "TransitNetwork"
	network.add_child(network._root)
	return network


func _assert_collision_geometry_matches(facade_body: StaticBody3D,
		direct_body: StaticBody3D, expected_count: int, description: String) -> void:
	assert_eq(direct_body.transform, facade_body.transform)
	assert_eq(direct_body.collision_layer, facade_body.collision_layer)
	assert_eq(direct_body.collision_mask, facade_body.collision_mask)
	var facade_shapes: Array = facade_body.find_children("*", "CollisionShape3D", true, false)
	var direct_shapes: Array = direct_body.find_children("*", "CollisionShape3D", true, false)
	assert_eq(facade_shapes.size(), expected_count, description)
	assert_eq(direct_shapes.size(), facade_shapes.size(),
		"Helper und Fassade bauen gleich viele Kollisionsformen")
	for index in facade_shapes.size():
		var facade_shape := facade_shapes[index] as CollisionShape3D
		var direct_shape := direct_shapes[index] as CollisionShape3D
		assert_not_null(facade_shape)
		assert_not_null(direct_shape)
		if facade_shape == null or direct_shape == null:
			continue
		assert_eq(direct_shape.transform, facade_shape.transform)
		var facade_box := facade_shape.shape as BoxShape3D
		var direct_box := direct_shape.shape as BoxShape3D
		assert_not_null(facade_box)
		assert_not_null(direct_box)
		if facade_box != null and direct_box != null:
			assert_eq(direct_box.size, facade_box.size)


func _assert_collision_shape_lists_match(expected_shapes: Array,
		direct_shapes: Array, description: String) -> void:
	assert_eq(direct_shapes.size(), expected_shapes.size(),
		"%s: gleicher Wand-Shape-Count" % description)
	for index in mini(expected_shapes.size(), direct_shapes.size()):
		var expected_shape := expected_shapes[index] as CollisionShape3D
		var direct_shape := direct_shapes[index] as CollisionShape3D
		assert_not_null(expected_shape)
		assert_not_null(direct_shape)
		if expected_shape == null or direct_shape == null:
			continue
		assert_eq(direct_shape.transform, expected_shape.transform,
			"%s: Wandtransform %d bleibt gleich" % [description, index])
		assert_eq(direct_shape.shape.get_class(), expected_shape.shape.get_class(),
			"%s: Shape-Klasse %d bleibt gleich" % [description, index])
		var expected_box := expected_shape.shape as BoxShape3D
		var direct_box := direct_shape.shape as BoxShape3D
		assert_not_null(expected_box)
		assert_not_null(direct_box)
		if expected_box != null and direct_box != null:
			assert_eq(direct_box.size, expected_box.size,
				"%s: Boxgroesse %d bleibt gleich" % [description, index])


func _assert_shaft_wall_helper_matches_collision_builder(target: Dictionary,
		expected_count: int, description: String,
		expected_first_leg: Vector2 = Vector2.ZERO) -> Array:
	var x: float = 100.0
	var z: float = 200.0
	var depth: float = 5.0
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var end_x: float = entrance_x + run + landing_len
	var collision_network := _make_network()
	var reached: Vector2 = TransitNetworkShaftCollisionBuilderScript.build_shaft_collision(
		collision_network, x, z, depth, run, entrance_x, landing_len, end_x, target)
	var collision_body := collision_network._root.get_node_or_null(
		"ShaftBody_001") as StaticBody3D
	assert_not_null(collision_body, "%s: der Collision-Builder baut den Schacht" % description)
	if collision_body == null:
		return []

	var wall_network := _make_network()
	for point: Vector2 in collision_network._last_route:
		wall_network._last_route.append(point)
	var wall_body := StaticBody3D.new()
	wall_network._root.add_child(wall_body)
	TransitNetworkShaftWallCollisionBuilderScript.build_wall_collisions(
		wall_body, entrance_x, run, depth, end_x, reached, wall_network._last_route)
	var direct_shapes: Array = wall_body.get_children()
	var side_wall_body := StaticBody3D.new()
	TransitNetworkShaftWallCollisionBuilderScript.build_side_wall_collisions(
		side_wall_body, entrance_x, run, depth, end_x, reached, wall_network._last_route)
	var end_wall_body := StaticBody3D.new()
	TransitNetworkShaftWallCollisionBuilderScript.build_end_wall_collision(
		end_wall_body, end_x, depth, reached)
	var split_shapes: Array = side_wall_body.get_children()
	split_shapes.append_array(end_wall_body.get_children())
	_assert_collision_shape_lists_match(
		direct_shapes, split_shapes, "%s: direkte Teilbuilder bleiben in Form und Reihenfolge" % description)
	assert_eq(direct_shapes.size(), expected_count,
		"%s: Helper baut die erwarteten Seiten-/Stirnwandteile" % description)
	if target.is_empty():
		assert_eq(reached, Vector2.INF, "%s: Fallback bleibt ohne Gang" % description)
		assert_true(collision_network._last_route.is_empty())
	else:
		assert_ne(reached, Vector2.INF, "%s: Ziel bleibt erreichbar" % description)
		assert_gte(collision_network._last_route.size(), 2,
			"%s: verbundene Route hat einen ersten Schenkel" % description)
		if collision_network._last_route.size() >= 2:
			var first_leg: Vector2 = collision_network._last_route[1] - collision_network._last_route[0]
			assert_almost_eq(first_leg.x, expected_first_leg.x, 0.001,
				"%s: erster Gang-Schenkel behaelt X-Richtung" % description)
			assert_almost_eq(first_leg.y, expected_first_leg.y, 0.001,
				"%s: erster Gang-Schenkel behaelt Z-Richtung" % description)

	var collision_children: Array = collision_body.get_children()
	var wall_start: int = collision_children.size() - direct_shapes.size()
	assert_gte(wall_start, 0, "%s: Wandshapes sind am Ende des Bodies" % description)
	if wall_start < 0:
		return direct_shapes
	var expected_shapes: Array = collision_children.slice(wall_start, collision_children.size())
	_assert_collision_shape_lists_match(expected_shapes, direct_shapes, description)
	return direct_shapes


func _shaft_collision_signature(network: TransitNetwork) -> Array:
	var signature: Array = []
	for raw_body: Node in network._root.find_children("*", "StaticBody3D", true, false):
		var body: StaticBody3D = raw_body as StaticBody3D
		var shapes: Array = []
		for raw_shape: Node in body.find_children("*", "CollisionShape3D", true, false):
			var collision_shape: CollisionShape3D = raw_shape as CollisionShape3D
			var shape_data: Dictionary = {"transform": collision_shape.transform}
			if collision_shape.shape != null:
				shape_data["shape_class"] = collision_shape.shape.get_class()
			if collision_shape.shape is BoxShape3D:
				shape_data["size"] = (collision_shape.shape as BoxShape3D).size
			shapes.append(shape_data)
		signature.append({
			"name": str(body.name),
			"transform": body.transform,
			"collision_layer": body.collision_layer,
			"collision_mask": body.collision_mask,
			"shapes": shapes,
		})
	signature.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]) < String(b["name"]))
	return signature


func _assert_shaft_build_state_matches(facade: TransitNetwork,
		coordinator: TransitNetwork) -> void:
	assert_eq(coordinator._all_shafts, facade._all_shafts)
	assert_eq(coordinator._built_keys, facade._built_keys)
	assert_eq(coordinator.shaft_positions, facade.shaft_positions)
	assert_eq(coordinator.gang_targets, facade.gang_targets)
	assert_eq(coordinator.gang_legs, facade.gang_legs)
	assert_eq(coordinator.shafts, facade.shafts)
	assert_eq(coordinator.gang_count, facade.gang_count)
	assert_eq(coordinator.shaft_without_gang, facade.shaft_without_gang)
	assert_eq(coordinator._last_route, facade._last_route)
	assert_eq(coordinator._serial, facade._serial)
	assert_eq(coordinator.built_nodes, facade.built_nodes)
	assert_eq(coordinator.carve_rects, facade.carve_rects)
	assert_eq(coordinator._step_xforms, facade._step_xforms)
	assert_eq(coordinator._escalator_xforms, facade._escalator_xforms)
	assert_eq(coordinator._lift_xforms, facade._lift_xforms)
	assert_eq(coordinator._wall_xforms, facade._wall_xforms)
	assert_eq(coordinator._cap_xforms, facade._cap_xforms)
	assert_eq(coordinator._gang_xforms, facade._gang_xforms)
	assert_eq(coordinator._gang_sizes, facade._gang_sizes)
	assert_eq(coordinator._built_visuals, facade._built_visuals)
	assert_eq(coordinator._root.get_child_count(), facade._root.get_child_count())
	assert_eq(_shaft_collision_signature(coordinator), _shaft_collision_signature(facade),
		"Koordinator und Kompatibilitaetsfassade bauen identische Bodies/Kollisionen")


func before_each() -> void:
	_network = _make_network()


func test_shaft_geometry_facade_keeps_collision_batches_and_carve() -> void:
	var x: float = 120.0
	var z: float = -45.0
	var depth: float = 5.0
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var end_x: float = entrance_x + run + landing_len
	var reached: Vector2 = _network._build_shaft_geometry(
		x, z, depth, "stairs", "U2")
	var helper_network := _make_network()
	var helper_reached: Vector2 = TransitNetworkShaftGeometryBuilderScript.build_shaft_geometry(
		helper_network, x, z, depth, "stairs", "U2")
	var collision_network := _make_network()
	var collision_reached: Vector2 = TransitNetworkShaftCollisionBuilderScript.build_shaft_collision(
		collision_network, x, z, depth, run, entrance_x, landing_len, end_x)
	assert_eq(helper_reached, reached, "der direkte Geometry-Helper behaelt den Fallback")
	assert_eq(collision_reached, reached, "der direkte Collision-Helper behaelt den Podest-Fallback")
	assert_eq(_shaft_collision_signature(collision_network), _shaft_collision_signature(_network),
		"der Collision-Helper baut dieselben Bodies und Kollisionsformen wie die Fassade")
	assert_eq(collision_network._serial, _network._serial)
	assert_eq(collision_network.built_nodes, _network.built_nodes)
	assert_eq(helper_network.carve_rects, _network.carve_rects,
		"Helper und Fassade erzeugen dieselbe Bodenaussparung")
	assert_eq(helper_network._step_xforms, _network._step_xforms,
		"Helper und Fassade sammeln dieselben Stufen-Transforms")
	assert_eq(helper_network._escalator_xforms, _network._escalator_xforms)
	assert_eq(helper_network._wall_xforms, _network._wall_xforms,
		"Helper und Fassade sammeln dieselben Wand-Transforms")
	assert_eq(helper_network._cap_xforms, _network._cap_xforms,
		"Helper und Fassade sammeln dieselben Kappen-Transforms")
	assert_eq(helper_network._lift_xforms, _network._lift_xforms)
	assert_eq(helper_network._gang_xforms, _network._gang_xforms)
	assert_eq(helper_network._gang_sizes, _network._gang_sizes)
	assert_eq(helper_network._built_visuals, _network._built_visuals)
	assert_eq(helper_network._last_route, _network._last_route)
	assert_eq(helper_network._serial, _network._serial)
	assert_eq(helper_network.built_nodes, _network.built_nodes)
	assert_eq(helper_network._root.get_child_count(), _network._root.get_child_count(),
		"Helper und Fassade bauen jeweils denselben Schacht-Body")
	assert_eq(reached, Vector2.INF, "ohne Ziel bleibt der Schacht am Podest")
	assert_eq(_network._serial, 1, "ein Schacht bekommt genau eine Seriennummer")
	assert_eq(_network.built_nodes, 1, "ein Schacht erzeugt genau einen Physikkoerper")
	assert_eq(_network.carve_rects.size(), 1, "ein Schacht meldet eine Bodenaussparung")
	var shaft := _network._root.get_node_or_null("ShaftBody_001") as StaticBody3D
	assert_not_null(shaft, "die bestehende ShaftBody-Namensfassade bleibt erhalten")
	if shaft == null:
		return
	var helper_shaft := helper_network._root.get_node_or_null("ShaftBody_001") as StaticBody3D
	assert_not_null(helper_shaft, "der direkte Geometry-Helper baut denselben Body")
	if helper_shaft == null:
		return
	_assert_collision_geometry_matches(shaft, helper_shaft, 5,
		"Rampe, Podest, zwei Waende und Stirnwand")
	var steps: int = int(ceil(depth / TransitNetwork.STEP_HEIGHT))
	assert_eq(_network._step_xforms.size(), steps, "Treppenstufen bleiben gebuendelt")
	assert_eq(_network._wall_xforms.size(), 2, "zwei sichtbare Schachtwaende")
	assert_eq(_network._cap_xforms.size(), 1, "Zugangskappe bleibt gebuendelt")
	var carve: Rect2 = _network.carve_rects[0]
	assert_almost_eq(carve.position.x, x + entrance_x, 0.001,
		"Bodenaussparung beginnt am Rampeneingang")
	assert_almost_eq(carve.position.y, z - TransitNetwork.SHAFT_HALF_WIDTH, 0.001,
		"Bodenaussparung bleibt um den Schacht zentriert")
	assert_almost_eq(carve.size.x, run + 2.4 + 0.4, 0.001,
		"Bodenaussparung deckt Rampe und Podest ab")


func test_shaft_geometry_helper_matches_connected_facade() -> void:
	var facade_network := _make_network()
	var helper_network := _make_network()
	var x: float = 100.0
	var z: float = 200.0
	var depth: float = 5.0
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var foot := Vector2(x + entrance_x + run + landing_len, z)
	var goal := foot + Vector2(30.0, 0.0)
	var target: Dictionary = {
		"a": goal + Vector2(0.0, -10.0),
		"b": goal + Vector2(0.0, 10.0),
	}

	var facade_reached: Vector2 = facade_network._build_shaft_geometry(
		x, z, depth, "stairs", "U2", target)
	var helper_reached: Vector2 = TransitNetworkShaftGeometryBuilderScript.build_shaft_geometry(
		helper_network, x, z, depth, "stairs", "U2", target)
	var collision_network := _make_network()
	var collision_reached: Vector2 = TransitNetworkShaftCollisionBuilderScript.build_shaft_collision(
		collision_network, x, z, depth, run, entrance_x, landing_len,
		entrance_x + run + landing_len, target)
	assert_eq(collision_reached, facade_reached,
		"der direkte Collision-Helper behaelt den Plattformanschluss")
	assert_eq(collision_network._last_route, facade_network._last_route)
	assert_eq(_shaft_collision_signature(collision_network), _shaft_collision_signature(facade_network),
		"der Collision-Helper behaelt die angeschlossene Gang-Kollision")
	assert_eq(helper_reached, facade_reached,
		"der direkte Geometry-Helper behaelt den Plattformanschluss")
	assert_eq(facade_reached, goal, "der verbundene Schacht erreicht die Zielachse")
	assert_eq(helper_network._last_route, facade_network._last_route)
	assert_eq(facade_network._last_route, [foot, goal],
		"die direkte Bahnsteigroute bleibt ohne zusaetzlichen Knick")
	assert_eq(helper_network.carve_rects, facade_network.carve_rects)
	assert_eq(helper_network._step_xforms, facade_network._step_xforms)
	assert_eq(helper_network._wall_xforms, facade_network._wall_xforms)
	assert_eq(helper_network._cap_xforms, facade_network._cap_xforms)
	assert_eq(helper_network._gang_xforms, facade_network._gang_xforms)
	assert_eq(helper_network._gang_sizes, facade_network._gang_sizes)
	assert_eq(helper_network._built_visuals, facade_network._built_visuals)
	assert_eq(helper_network.gang_count, facade_network.gang_count)
	assert_eq(facade_network.gang_count, 1, "ein Anschluss wird genau einmal gezaehlt")
	assert_eq(helper_network.shaft_without_gang, facade_network.shaft_without_gang)
	assert_eq(facade_network.shaft_without_gang, 0,
		"die erreichbare Bahnsteigachse bleibt als Gang angeschlossen")
	assert_eq(helper_network._serial, facade_network._serial)
	assert_eq(helper_network.built_nodes, facade_network.built_nodes)
	assert_eq(helper_network._root.get_child_count(), facade_network._root.get_child_count())

	var facade_body := facade_network._root.get_node_or_null("ShaftBody_001") as StaticBody3D
	var helper_body := helper_network._root.get_node_or_null("ShaftBody_001") as StaticBody3D
	assert_not_null(facade_body, "die Fassade baut den verbundenen Schachtkoerper")
	assert_not_null(helper_body, "der Helper baut denselben verbundenen Schachtkoerper")
	if facade_body == null or helper_body == null:
		return
	_assert_collision_geometry_matches(facade_body, helper_body, 10,
		"Rampe, Podest, Gang, zwei Waende und geschlitzte Stirnwand")


func test_shaft_wall_helper_matches_fallback_and_side_opening() -> void:
	var fallback_walls: Array = _assert_shaft_wall_helper_matches_collision_builder(
		{}, 3, "Schaft-Wand-Helper behaelt den geschlossenen Fallback")
	var depth: float = 5.0
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var end_x: float = entrance_x + run + landing_len
	if fallback_walls.size() == 3:
		var side_wall := fallback_walls[0] as CollisionShape3D
		var side_box := side_wall.shape as BoxShape3D
		assert_almost_eq(side_box.size.x,
			end_x + TransitNetwork.SHAFT_HALF_WIDTH + 8.0, 0.001,
			"ohne Gang bleiben beide Seitenwaende geschlossen")
		var end_wall := fallback_walls[2] as CollisionShape3D
		assert_almost_eq((end_wall.shape as BoxShape3D).size.x, 0.4, 0.001,
			"ohne Gang bleibt die Stirnwand vollstaendig geschlossen")

	var x: float = 100.0
	var z: float = 200.0
	var foot := Vector2(x + end_x, z)
	var goal: Vector2 = foot + Vector2(0.0, 30.0)
	var target: Dictionary = {
		"a": goal + Vector2(-10.0, 0.0),
		"b": goal + Vector2(10.0, 0.0),
	}
	var connected_walls: Array = _assert_shaft_wall_helper_matches_collision_builder(
		target, 4, "Schaft-Wand-Helper behaelt die seitliche Gangoeffnung",
		Vector2(0.0, 30.0))
	if connected_walls.size() == 4:
		var closed_side := connected_walls[0] as CollisionShape3D
		var open_side := connected_walls[1] as CollisionShape3D
		assert_almost_eq((closed_side.shape as BoxShape3D).size.x,
			end_x + TransitNetwork.SHAFT_HALF_WIDTH + 8.0, 0.001,
			"die gegenueberliegende Seitenwand bleibt geschlossen")
		assert_almost_eq((open_side.shape as BoxShape3D).size.x,
			entrance_x + run + 0.2, 0.001,
			"nur die Wand des ersten Gang-Schenkels bekommt den Durchlass")
		assert_almost_eq((connected_walls[2].shape as BoxShape3D).size.x, 0.4, 0.001)
		assert_almost_eq((connected_walls[3].shape as BoxShape3D).size.x, 0.4, 0.001)


func test_shaft_approach_collision_builder_matches_shaft_body() -> void:
	var x: float = 100.0
	var z: float = 200.0
	var depth: float = 5.0
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var end_x: float = entrance_x + run + landing_len
	var network := _make_network()
	var reached: Vector2 = TransitNetworkShaftCollisionBuilderScript.build_shaft_collision(
		network, x, z, depth, run, entrance_x, landing_len, end_x)
	assert_eq(reached, Vector2.INF, "der Rampen-Helper-Test verwendet den Schacht-Fallback")
	var shaft_body := network._root.get_node_or_null("ShaftBody_001") as StaticBody3D
	assert_not_null(shaft_body, "der Shaft-Builder baut den erwarteten Body")
	if shaft_body == null:
		return

	var shaft_shapes: Array = shaft_body.get_children()
	assert_gte(shaft_shapes.size(), 2, "Rampe und Podest stehen am Anfang des Bodies")
	if shaft_shapes.size() < 2:
		return
	var direct_body := StaticBody3D.new()
	TransitNetworkShaftApproachCollisionBuilderScript.build_approach_collisions(
		direct_body, entrance_x, run, depth, landing_len)
	var expected_shapes: Array = shaft_shapes.slice(0, 2)
	var direct_shapes: Array = direct_body.get_children()
	_assert_collision_shape_lists_match(
		expected_shapes, direct_shapes, "Rampen-Helper behaelt Shape-Typen, Groessen, Transforms und Reihenfolge")
	assert_eq(direct_shapes.size(), 2, "der Ansatz-Helper baut Rampe vor Podest")
	if direct_shapes.size() != 2:
		return

	var ramp := direct_shapes[0] as CollisionShape3D
	var landing := direct_shapes[1] as CollisionShape3D
	assert_not_null(ramp)
	assert_not_null(landing)
	if ramp == null or landing == null:
		return
	var ramp_box := ramp.shape as BoxShape3D
	var landing_box := landing.shape as BoxShape3D
	assert_not_null(ramp_box)
	assert_not_null(landing_box)
	if ramp_box == null or landing_box == null:
		return

	var theta: float = atan2(-depth, run)
	var chord: float = sqrt(run * run + depth * depth) + 0.6
	var midpoint := Vector2(entrance_x + run * 0.5, -depth * 0.5)
	var normal := Vector2(-sin(theta), cos(theta))
	var down := Vector2(cos(theta), sin(theta)) * 0.5
	assert_almost_eq(ramp_box.size.x, chord + 1.0, 0.0001)
	assert_almost_eq(ramp_box.size.y, 0.4, 0.0001)
	assert_almost_eq(ramp_box.size.z, TransitNetwork.SHAFT_WIDTH, 0.0001)
	assert_almost_eq(ramp.position.x, midpoint.x - normal.x * 0.2 + down.x, 0.0001)
	assert_almost_eq(ramp.position.y, midpoint.y - normal.y * 0.2 + down.y, 0.0001)
	assert_almost_eq(ramp.position.z, 0.0, 0.0001)
	assert_almost_eq(ramp.rotation.z, theta, 0.0001)
	assert_almost_eq(landing_box.size.x, landing_len + 0.6, 0.0001)
	assert_almost_eq(landing_box.size.y, 0.4, 0.0001)
	assert_almost_eq(landing_box.size.z,
		TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0, 0.0001)
	assert_almost_eq(landing.position.x, entrance_x + run + landing_len * 0.5, 0.0001)
	assert_almost_eq(landing.position.y, -depth - 0.2, 0.0001)
	assert_almost_eq(landing.position.z, 0.0, 0.0001)


func test_connection_facade_builds_route_and_gang_collision() -> void:
	var x: float = 100.0
	var z: float = 200.0
	var depth: float = 5.0
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var foot_x: float = x + entrance_x + run + landing_len
	var goal := Vector2(foot_x + 30.0, z)
	var target := {
		"a": goal + Vector2(0.0, -10.0),
		"b": goal + Vector2(0.0, 10.0),
	}
	var body := StaticBody3D.new()
	body.position = Vector3(x, 0.0, z)
	_network._root.add_child(body)
	var reached: Vector2 = _network._connect_shaft_to_platform(
		body, x, z, depth, run, entrance_x, landing_len, target)
	var helper_network := _make_network()
	var helper_body := StaticBody3D.new()
	helper_body.position = Vector3(x, 0.0, z)
	helper_network._root.add_child(helper_body)
	var helper_reached: Vector2 = TransitNetworkGangBuilderScript.connect_shaft_to_platform(
		helper_network, helper_body, x, z, depth, run, entrance_x, landing_len, target)
	assert_eq(helper_reached, reached, "direkter Gang-Helper erreicht denselben Bahnsteig")
	assert_eq(helper_network._last_route, _network._last_route)
	assert_eq(helper_network._gang_xforms, _network._gang_xforms)
	assert_eq(helper_network._gang_sizes, _network._gang_sizes)
	assert_eq(helper_network.gang_count, _network.gang_count)
	assert_eq(helper_network.shaft_without_gang, _network.shaft_without_gang)
	assert_eq(helper_network._built_visuals, _network._built_visuals)
	assert_almost_eq(reached.x, goal.x, 0.001, "Gang erreicht die Bahnsteigachse")
	assert_almost_eq(reached.y, goal.y, 0.001, "Gang bleibt auf der Zielachse")
	assert_eq(_network._last_route.size(), 2, "gerader Gang behaelt Anfang und Ziel")
	assert_eq(_network.gang_count, 1, "gebauter Gang wird einmal gezaehlt")
	assert_eq(_network._gang_sizes.size(), 1, "ein sichtbarer Gangbatch wird erfasst")
	_assert_collision_geometry_matches(body, helper_body, 4,
		"Gang enthaelt Boden, zwei Waende und Decke")


func test_connection_helper_keeps_unreachable_target_fallback() -> void:
	var facade_network := _make_network()
	var helper_network := _make_network()
	var x: float = 100.0
	var z: float = 200.0
	var depth: float = 5.0
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var foot := Vector2(x + entrance_x + run + landing_len, z)
	var distant_goal := foot + Vector2(TransitNetwork.GANG_MAX_LENGTH + 10.0, 0.0)
	var target: Dictionary = {
		"a": distant_goal + Vector2(0.0, -10.0),
		"b": distant_goal + Vector2(0.0, 10.0),
	}
	var facade_body := StaticBody3D.new()
	facade_body.position = Vector3(x, 0.0, z)
	var helper_body := StaticBody3D.new()
	helper_body.position = Vector3(x, 0.0, z)
	facade_network._root.add_child(facade_body)
	helper_network._root.add_child(helper_body)

	var facade_reached: Vector2 = facade_network._connect_shaft_to_platform(
		facade_body, x, z, depth, run, entrance_x, landing_len, target)
	var helper_reached: Vector2 = TransitNetworkGangBuilderScript.connect_shaft_to_platform(
		helper_network, helper_body, x, z, depth, run, entrance_x, landing_len, target)
	assert_eq(facade_reached, Vector2.INF,
		"ein Ziel ausserhalb der maximalen Ganglaenge bleibt unerreichbar")
	assert_eq(helper_reached, facade_reached)
	assert_eq(helper_network.shaft_without_gang, facade_network.shaft_without_gang)
	assert_eq(facade_network.shaft_without_gang, 1,
		"ein gescheiterter Anschluss wird genau einmal gezaehlt")
	assert_eq(helper_network.gang_count, facade_network.gang_count)
	assert_eq(facade_network.gang_count, 0)
	assert_eq(helper_network._last_route, facade_network._last_route)
	assert_true(facade_network._last_route.is_empty(), "ohne Route bleibt der Gangpfad leer")
	assert_eq(helper_network._gang_xforms, facade_network._gang_xforms)
	assert_eq(helper_network._gang_sizes, facade_network._gang_sizes)
	assert_eq(helper_network._built_visuals, facade_network._built_visuals)
	_assert_collision_geometry_matches(facade_body, helper_body, 0,
		"unerreichbarer Anschluss erzeugt keine Gang-Kollision")


func test_gang_leg_facade_preserves_local_collision_and_batch_transform() -> void:
	var x: float = 100.0
	var z: float = 200.0
	var depth: float = 5.0
	var mouth: float = 4.0
	var from := Vector2(x + 5.0, z)
	var to := Vector2(x + 25.0, z)
	var body := StaticBody3D.new()
	body.position = Vector3(x, 0.0, z)
	_network._root.add_child(body)
	_network._gang_leg(body, from, to, x, z, depth, mouth)
	var helper_network := _make_network()
	var helper_body := StaticBody3D.new()
	helper_body.position = Vector3(x, 0.0, z)
	helper_network._root.add_child(helper_body)
	TransitNetworkGangBuilderScript.gang_leg(
		helper_network, helper_body, from, to, x, z, depth, mouth)
	var segment_network := _make_network()
	var segment_body := StaticBody3D.new()
	segment_body.position = Vector3(x, 0.0, z)
	segment_network._root.add_child(segment_body)
	TransitNetworkGangSegmentBuilderScript.gang_leg(
		segment_network, segment_body, from, to, x, z, depth, mouth)
	assert_eq(helper_network._gang_xforms, _network._gang_xforms)
	assert_eq(helper_network._gang_sizes, _network._gang_sizes)
	assert_eq(segment_network._gang_xforms, _network._gang_xforms)
	assert_eq(segment_network._gang_sizes, _network._gang_sizes)
	_assert_collision_geometry_matches(body, helper_body, 4,
		"Gang-Builder-Fassade enthaelt Boden, zwei Waende und Decke")
	_assert_collision_geometry_matches(body, segment_body, 4,
		"Gangsegment-Helper erhaelt dieselben Kollisionsformen")
	var empty_network := _make_network()
	var empty_body := StaticBody3D.new()
	empty_network._root.add_child(empty_body)
	TransitNetworkGangSegmentBuilderScript.gang_leg(
		empty_network, empty_body, from, from, x, z, depth, mouth)
	assert_eq(empty_body.get_child_count(), 0,
		"degenerate Gangsegmente bauen keine Kollisionsformen")
	assert_true(empty_network._gang_xforms.is_empty())
	assert_true(empty_network._gang_sizes.is_empty())
	assert_eq(_network._gang_xforms.size(), 1, "ein Gang-Transform fuer das MultiMesh")
	assert_eq(_network._gang_sizes.size(), 1, "Gangmasse bleiben parallel zum Transform")
	var expected_width: float = TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0
	var size: Vector3 = _network._gang_sizes[0]
	assert_almost_eq(size.x, 24.0, 0.001, "Gangboden reicht bis unter die Muendung")
	assert_almost_eq(size.z, expected_width, 0.001, "Gangbreite samt Wendetrichter")
	var transform: Transform3D = _network._gang_xforms[0]
	assert_almost_eq(transform.origin.x, x + 15.0, 0.001,
		"Gangbatch nutzt die Weltmitte des Abschnitts")
	assert_almost_eq(transform.origin.y, -depth - 0.2, 0.001,
		"Gangbatch liegt auf Bahnsteigniveau")
	assert_almost_eq(transform.origin.z, z, 0.001, "Gangbatch bleibt auf seiner Z-Achse")


func test_shaft_target_helper_picks_nearest_reachable_platform() -> void:
	var x: float = 100.0
	var z: float = 200.0
	var unreachable_u2: Dictionary = {
		"line": "U2",
		"center": Vector2(x + 5.0, z),
		"axis": Vector2.RIGHT,
		"a": Vector2(x - 150.0, z - 10.0),
		"b": Vector2(x - 150.0, z + 10.0),
		"depth": 9.0,
	}
	var nearest_other_line: Dictionary = {
		"line": "U5",
		"center": Vector2(x + 1.0, z),
		"axis": Vector2.RIGHT,
		"a": Vector2(x + 35.0, z - 10.0),
		"b": Vector2(x + 35.0, z + 10.0),
		"depth": 5.0,
	}
	var reachable_u2: Dictionary = {
		"line": "U2",
		"center": Vector2(x + 60.0, z),
		"axis": Vector2.RIGHT,
		"a": Vector2(x + 50.0, z - 10.0),
		"b": Vector2(x + 50.0, z + 10.0),
		"depth": 5.0,
	}
	_network.platforms.append(unreachable_u2)
	_network.platforms.append(nearest_other_line)
	_network.platforms.append(reachable_u2)

	var target: Dictionary = TransitNetworkShaftTargetHelperScript.select_target(
		_network, x, z, "U2")
	assert_eq(target, reachable_u2,
		"der naechste U2-Bahnsteig ohne Route wird uebersprungen")
	var target_without_line: Dictionary = TransitNetworkShaftTargetHelperScript.select_target(
		_network, x, z, "")
	assert_eq(target_without_line, nearest_other_line,
		"Zugaenge ohne Linienangabe pruefen alle nahen Bahnsteige")

	var stops: Array = [
		{"kind": "stairs", "level": 0, "x": x, "z": z, "line": "U2"},
	]
	assert_eq(_network._build_shafts(stops, Vector2(x, z)), 1,
		"der Schaftbau verwendet den ausgewaehlten erreichbaren Datensatz")
	assert_eq(_network.shaft_positions[0]["depth"], 5.0,
		"die Rampentiefe folgt dem tatsaechlich gewaehlten Bahnsteig")
	assert_eq(_network.shaft_positions[0]["platform"],
		_network._platform_label(reachable_u2))
	assert_eq(_network.gang_count, 1, "der ausgewaehlte Bahnsteig bleibt angeschlossen")
	assert_eq(_network.gang_targets, [Vector2(x + 50.0, z)])
	assert_eq(_network._last_route.size(), 2)
	var run: float = maxf(5.0 / TransitNetwork.RAMP_SLOPE, 4.0)
	var foot := Vector2(x + TransitNetwork.SHAFT_HALF_WIDTH + 0.6 + run + 2.4, z)
	assert_almost_eq(_network._last_route[0].x, foot.x, 0.001)
	assert_almost_eq(_network._last_route[0].y, foot.y, 0.001)
	assert_eq(_network._last_route[1], Vector2(x + 50.0, z))

	var unreachable_network := _make_network()
	unreachable_network.platforms.append(unreachable_u2)
	assert_eq(TransitNetworkShaftTargetHelperScript.select_target(
		unreachable_network, x, z, "U2"), {})
	assert_eq(unreachable_network._build_shafts(stops, Vector2(x, z)), 1,
		"ohne erreichbare Plattform wird der Schacht einmalig als Fallback gebaut")
	assert_eq(unreachable_network.shaft_positions[0]["depth"], TransitNetwork.TUNNEL_DEPTH,
		"der Fallback behaelt die Standardtiefe")
	assert_eq(unreachable_network.gang_targets, [Vector2.INF])
	assert_true(unreachable_network.gang_legs[0].is_empty())
	assert_eq(unreachable_network.built_nodes, 1,
		"ein unerreichbarer Kandidat erzeugt keinen zusaetzlichen Schachtkoerper")


func test_shaft_stop_helper_filters_once_and_keeps_input_order() -> void:
	var first: Dictionary = {
		"kind": "stairs", "x": 10.0, "z": 20.0, "line": "U2",
	}
	var underground: Dictionary = {
		"kind": "access", "level": -1, "x": 15.0, "z": 20.0,
	}
	var wrong_kind: Dictionary = {
		"kind": "platform", "level": 0, "x": 20.0, "z": 20.0,
	}
	var outside_radius: Dictionary = {
		"kind": "access", "level": 0, "x": TransitNetwork.BUILD_RADIUS + 1.0, "z": 0.0,
	}
	var default_position: Dictionary = {"kind": "access"}
	var stops: Array = [first, "not a dictionary", underground, wrong_kind,
		outside_radius, default_position]

	var candidates: Array[Dictionary] = TransitNetworkShaftStopHelperScript.eligible_stops(
		stops, Vector2.ZERO)
	assert_eq(candidates, [first, default_position],
		"es bleiben nur oberirdische Schachtarten im Radius, in Eingabereihenfolge")
	assert_eq(TransitNetworkShaftStopHelperScript.shaft_position({}), Vector2.ZERO,
		"fehlende Koordinaten behalten den bisherigen Null-Default")

	assert_eq(_network._build_shafts(stops, Vector2.ZERO), 2,
		"die Fassade baut nur die vom Stop-Helper zugelassenen Datensaetze")
	assert_eq(_network._all_shafts, [Vector2(10.0, 20.0), Vector2.ZERO],
		"der Hindernis-Vorpass verwendet dieselbe gefilterte Liste")
	assert_eq(_network.shaft_positions[0]["position"], Vector2(10.0, 20.0))
	assert_eq(_network.shaft_positions[1]["position"], Vector2.ZERO)
	assert_eq(_network.built_nodes, 2, "jeder zugelassene Zugang baut genau einen Body")


func test_shaft_building_facade_keeps_filters_radius_and_fallback() -> void:
	var stops: Array = [
		{"kind": "stairs", "level": 0, "x": 10.0, "z": 20.0, "line": "U2"},
		{"kind": "stairs", "level": -1, "x": 15.0, "z": 20.0, "line": "U2"},
		{"kind": "platform", "level": 0, "x": 20.0, "z": 20.0, "line": "U2"},
		{"kind": "stairs", "level": 0, "x": 1000.0, "z": 0.0, "line": "U2"},
	]
	var built: int = _network._build_shafts(stops, Vector2.ZERO)

	assert_eq(built, 1, "nur der oberirdische Zugang im Bauradius wird gebaut")
	assert_eq(_network._all_shafts, [Vector2(10.0, 20.0)],
		"Hindernisliste enthaelt nur passende Schaechte im Bauradius")
	assert_eq(_network.shafts, 1, "Schaftzaehler bleibt synchron")
	assert_eq(_network.shaft_positions.size(), 1, "genau ein Zugang wird registriert")
	assert_eq(_network.built_nodes, 1, "ein unverbundener Zugang baut genau einen Koerper")
	assert_eq(_network.gang_targets, [Vector2.INF],
		"ohne erreichbaren Bahnsteig bleibt der Zugang ohne Gang")
	assert_true(_network.gang_legs[0].is_empty(), "ohne Gang bleiben die Wegpunkte leer")

	stops.append({"kind": "access", "level": 0, "x": 30.0, "z": 40.0, "line": ""})
	assert_eq(_network._build_shafts(stops, Vector2.ZERO, true), 1,
		"inkrementeller Bau fuegt den neuen Zugang genau einmal hinzu")
	assert_eq(_network._build_shafts(stops, Vector2.ZERO, true), 0,
		"bereits gebaute Positionsschluessel werden uebersprungen")
	assert_eq(_network.shafts, 2, "Schaftzaehler bleibt nach Streaming korrekt")
	assert_eq(_network.built_nodes, 2, "kein doppelter Physikkoerper beim Nachbau")


func test_shaft_build_coordinator_matches_facade_and_streaming() -> void:
	var facade_network := _network
	var coordinator_network := _make_network()
	var x: float = 100.0
	var z: float = 200.0
	var platform: Dictionary = {
		"line": "U2",
		"center": Vector2(x + 60.0, z),
		"axis": Vector2.RIGHT,
		"a": Vector2(x + 50.0, z - 10.0),
		"b": Vector2(x + 50.0, z + 10.0),
		"depth": 5.0,
	}
	facade_network.platforms.append(platform)
	coordinator_network.platforms.append(platform.duplicate(true))

	var first_stop: Dictionary = {
		"kind": "stairs", "level": 0, "x": x, "z": z, "line": "U2",
	}
	var stops: Array = [
		first_stop,
		"not a dictionary",
		{"kind": "access", "level": -1, "x": x + 5.0, "z": z},
		{"kind": "platform", "level": 0, "x": x + 6.0, "z": z},
		{"kind": "access", "level": 0, "x": x + TransitNetwork.BUILD_RADIUS + 1.0,
			"z": z},
	]
	var center := Vector2(x, z)
	var facade_built: int = facade_network._build_shafts(stops, center)
	var coordinated_built: int = TransitNetworkShaftBuildCoordinatorScript.build_shafts(
		coordinator_network, stops, center)
	assert_eq(coordinated_built, facade_built, "der Helper meldet dieselbe Bauanzahl")
	assert_eq(facade_built, 1, "Filter und Bauradius lassen genau den ersten Zugang zu")
	assert_eq(facade_network._all_shafts, [Vector2(x, z)],
		"der Vollbau aktualisiert die vollstaendige Hindernisliste")
	assert_eq(coordinator_network._all_shafts, facade_network._all_shafts)
	assert_eq(facade_network.gang_count, 1, "der erreichbare Bahnsteig bleibt verbunden")
	_assert_shaft_build_state_matches(facade_network, coordinator_network)

	var streamed_stop: Dictionary = {
		"kind": "access", "level": 0, "x": x + 40.0, "z": z + 30.0, "line": "U2",
	}
	var streamed_stops: Array = [first_stop, streamed_stop, streamed_stop.duplicate(true)]
	facade_built = facade_network._build_shafts(streamed_stops, center, true)
	coordinated_built = TransitNetworkShaftBuildCoordinatorScript.build_shafts(
		coordinator_network, streamed_stops, center, true)
	assert_eq(coordinated_built, facade_built,
		"inkrementeller Helper-Bau bleibt mit der Fassade synchron")
	assert_eq(facade_built, 1, "Streaming baut den neuen Positionsschluessel nur einmal")
	assert_eq(facade_network._all_shafts, [Vector2(x, z)],
		"inkrementeller Bau ersetzt die Vollbau-Hindernisliste nicht")
	assert_eq(facade_network.shafts, 2)
	assert_eq(facade_network._built_keys.size(), 2)
	assert_eq(facade_network.built_nodes, 2)
	_assert_shaft_build_state_matches(facade_network, coordinator_network)


func test_route_facades_keep_access_clearance_and_direct_route() -> void:
	var me := Vector2(100.0, 200.0)
	_network._all_shafts.clear()
	_network._all_shafts.append(me)
	_network._all_shafts.append(Vector2(160.0, 200.0))

	var blocked_point := Vector2(160.0, 200.0)
	var clear_from := Vector2(110.0, 210.0)
	var clear_to := Vector2(130.0, 210.0)
	var blocked_from := Vector2(140.0, 200.0)
	var blocked_to := Vector2(180.0, 200.0)
	assert_false(_network._point_blocked(me, me),
		"der eigene Zugang ist kein Hindernis fuer seinen Gang")
	assert_eq(TransitNetworkGangRouteHelperScript.point_blocked(_network, me, me),
		_network._point_blocked(me, me), "der Hindernis-Helper behaelt die Fassade")
	assert_true(_network._point_blocked(blocked_point, me),
		"ein fremder Schacht bleibt fuer die Route gesperrt")
	assert_eq(TransitNetworkGangRouteHelperScript.point_blocked(
		_network, blocked_point, me), _network._point_blocked(blocked_point, me))
	assert_true(_network._route_free(clear_from, clear_to, me),
		"eine Strecke ausserhalb des fremden Schachts bleibt frei")
	assert_eq(TransitNetworkGangRouteHelperScript.route_free(
		_network, clear_from, clear_to, me), _network._route_free(clear_from, clear_to, me))
	assert_false(_network._route_free(blocked_from, blocked_to, me),
		"die Hindernispruefung entdeckt den fremden Zugang auf dem Segment")
	assert_eq(TransitNetworkGangRouteHelperScript.route_free(
		_network, blocked_from, blocked_to, me),
		_network._route_free(blocked_from, blocked_to, me))

	_network._all_shafts.clear()
	_network._all_shafts.append(me)
	var foot := Vector2(100.0, 200.0)
	var axis_a := Vector2(140.0, 190.0)
	var axis_b := Vector2(140.0, 210.0)
	var route: Array[Vector2] = _network._shortest_gang_route(
		foot, axis_a, axis_b, 100.0, 200.0, 10.0)
	var planner_route: Array[Vector2] = TransitNetworkGangRoutePlannerScript.shortest_gang_route(
		_network, foot, axis_a, axis_b, 100.0, 200.0, 10.0)
	var helper_route: Array[Vector2] = TransitNetworkGangRouteHelperScript.shortest_gang_route(
		_network, foot, axis_a, axis_b, 100.0, 200.0, 10.0)
	assert_eq(route, planner_route,
		"die Netz-Fassade delegiert an den extrahierten Gangroutenplaner")
	assert_eq(route, helper_route,
		"die Kompatibilitaetsfassade liefert dieselbe Helper-Route")
	assert_eq(helper_route, [foot, Vector2(140.0, 200.0)],
		"der Helper bewahrt den kuerzesten direkten Gang zur Bahnsteigachse")


func test_gang_route_planner_keeps_single_knee_detour() -> void:
	var self_pos := Vector2(100.0, 200.0)
	_network._all_shafts.clear()
	_network._all_shafts.append(self_pos)
	var foot := self_pos
	# Das Ziel liegt hinter dem Zugang: die Direktverbindung zeigt nach -x und
	# bleibt deshalb unzulaessig. Der Planer muss den Ein-Knick-Umweg behalten.
	var axis_a := Vector2(95.0, 190.0)
	var axis_b := Vector2(95.0, 210.0)
	var route: Array[Vector2] = TransitNetworkGangRoutePlannerScript.shortest_gang_route(
		_network, foot, axis_a, axis_b, self_pos.x, self_pos.y, 10.0)
	var facade_route: Array[Vector2] = _network._shortest_gang_route(
		foot, axis_a, axis_b, self_pos.x, self_pos.y, 10.0)

	assert_eq(route, facade_route,
		"die bestehende Netz-Fassade behaelt den geplanten Umweg")
	assert_eq(route.size(), 3, "der erreichbare Umweg hat genau einen Knick")
	if route.size() != 3:
		return
	assert_eq(route[0], foot, "die Route startet am Rampenfuss")
	assert_almost_eq(route[1].x, 110.0, 0.01, "der Knick liegt hinter der Stirnwand")
	assert_almost_eq(route[1].y, 200.0, 0.01, "der Knick bleibt auf Hoehe des Zugangs")
	assert_almost_eq(route[2].x, 95.0, 0.01, "die Route erreicht die Bahnsteigachse")
	assert_almost_eq(route[2].y, 200.0, 0.01, "der Achsentreffer ist der naechste Punkt")
	var total_length: float = route[0].distance_to(route[1]) \
		+ route[1].distance_to(route[2])
	assert_lt(total_length, TransitNetwork.GANG_MAX_LENGTH,
		"der Ein-Knick-Weg bleibt innerhalb der Ganglaenge")
	assert_true(_network._route_free(route[0], route[1], self_pos),
		"der erste Schenkel bleibt frei")
	assert_true(_network._route_free(route[1], route[2], self_pos),
		"der zweite Schenkel bleibt frei")
