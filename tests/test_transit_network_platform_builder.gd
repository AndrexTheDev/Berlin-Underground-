extends GutTest
## Regression coverage for TransitNetwork's station-platform extraction.


const TransitNetworkPlatformBuilderScript := preload(
	"res://scripts/world/transit_network_platform_builder.gd")
const TransitNetworkPlatformGeometryBuilderScript := preload(
	"res://scripts/world/transit_network_platform_geometry_builder.gd")
const TransitNetworkPlatformLayoutHelperScript := preload(
	"res://scripts/world/transit_network_platform_layout_helper.gd")
const TransitNetworkPlatformRecordBuilderScript := preload(
	"res://scripts/world/transit_network_platform_record_builder.gd")
const TransitNetworkPlatformGroupBuilderScript := preload(
	"res://scripts/world/transit_network_platform_group_builder.gd")


func _make_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	network.build_visuals = true
	network.build_collision = false
	add_child_autofree(network)
	return network


func _fixture_stops() -> Array:
	return [
		{"kind": "platform", "line": "U2", "x": 0.0, "z": 0.0, "level": -2},
		{"kind": "platform", "line": "U2", "x": 10.0, "z": 0.0, "level": -3},
		{"kind": "platform", "line": "U2", "x": 45.0, "z": 0.0, "level": -2},
		{"kind": "platform", "line": "U5", "x": 0.0, "z": 120.0, "level": -1},
		{"kind": "platform", "line": "U8", "x": 300.0, "z": 300.0, "level": 0},
		{"kind": "access", "line": "U2", "x": 1.0, "z": 1.0, "level": 1},
		"malformed stop",
	]


func _collision_shape_for(body: StaticBody3D) -> CollisionShape3D:
	for child: Node in body.get_children():
		if child is CollisionShape3D:
			return child as CollisionShape3D
	return null


func test_builder_groups_tracks_and_keeps_platform_geometry_batches() -> void:
	var network := _make_network()
	TransitNetworkPlatformBuilderScript.build_platforms(network, _fixture_stops())

	assert_eq(network.platforms.size(), 3,
		"same-line nearby tracks group, distant stations split, and non-platform/depth-zero rows are skipped")
	var first: Dictionary = network.platforms[0]
	assert_eq(first["line"], "U2")
	assert_eq(first["center"], Vector2(5.0, 0.0),
		"the grouped U2 track points keep their average center")
	assert_eq(first["axis"], Vector2.RIGHT,
		"the axis follows the grouped track direction")
	assert_eq(first["level"], -3, "group depth uses the deepest track level")
	assert_eq(first["depth"], 9.0, "the existing level-to-depth formula is preserved")
	assert_eq(first["a"], Vector2(-55.0, 0.0))
	assert_eq(first["b"], Vector2(65.0, 0.0))
	assert_eq(first["half_length"], 60.0,
		"the assumed 120-m platform axis remains clamped to its prior length")
	assert_eq(network.platforms[1]["center"], Vector2(45.0, 0.0),
		"the distant U2 station is not merged into the first axis")
	assert_eq(network.platforms[2]["line"], "U5",
		"different lines never share a station group")
	assert_eq(network.platforms[2]["depth"], 5.0)

	assert_eq(network.tunnels, 3, "one tunnel transform batch entry is counted per platform")
	assert_eq(network._platforms_visual, 3,
		"the platform visual counter keeps one entry per generated platform")
	assert_eq(network._tube_xforms["U2"].size(), 2,
		"U2 tunnel transforms stay batched by line")
	assert_eq(network._deck_xforms["U2"].size(), 2,
		"U2 deck transforms stay batched by line")
	assert_eq(network._tube_xforms["U5"].size(), 1)
	assert_eq(network._deck_xforms["U5"].size(), 1)
	assert_eq(network.built_nodes, 0,
		"visual collection without collision does not create scene bodies")


func test_platform_group_builder_preserves_order_radius_and_depth() -> void:
	var network := _make_network()
	var groups: Array = TransitNetworkPlatformGroupBuilderScript.group_platform_stops(
		network, _fixture_stops())

	assert_eq(groups.size(), 4,
		"the grouping stage keeps depth-zero platforms until record filtering")
	var first: Dictionary = groups[0]
	assert_eq(first["line"], "U2")
	assert_eq(first["points"], [Vector2.ZERO, Vector2(10.0, 0.0)])
	assert_eq(first["center"], Vector2(5.0, 0.0),
		"the group center is updated from the running point average")
	assert_eq(first["level"], -3, "the deepest track level wins")
	assert_eq(groups[1]["points"], [Vector2(45.0, 0.0)],
		"a distant same-line station remains a separate group")
	assert_eq(groups[2]["line"], "U5", "different lines keep separate groups")
	assert_eq(groups[3]["line"], "U8")
	assert_eq(groups[3]["level"], 0,
		"the later record builder retains responsibility for the depth filter")

	var boundary_stops: Array = [
		{"kind": "platform", "line": "U2", "x": 0.0, "z": 0.0, "level": -1},
		{"kind": "platform", "line": "U2", "x": TransitNetwork.GROUP_RADIUS,
			"z": 0.0, "level": -2},
	]
	var boundary_groups: Array = TransitNetworkPlatformGroupBuilderScript.group_platform_stops(
		network, boundary_stops)
	assert_eq(boundary_groups.size(), 1,
		"the exact group-radius boundary remains inclusive")
	assert_eq(boundary_groups[0]["center"], Vector2(10.0, 0.0))
	assert_eq(boundary_groups[0]["level"], -2)


func test_platform_layout_helper_matches_builder_records() -> void:
	var layout_network := _make_network()
	var builder_network := _make_network()
	var stops: Array = _fixture_stops()

	var records: Array[Dictionary] = \
		TransitNetworkPlatformLayoutHelperScript.build_platform_records(layout_network, stops)
	TransitNetworkPlatformBuilderScript.build_platforms(builder_network, stops)

	assert_eq(records, builder_network.platforms,
		"der Layout-Helper liefert dieselben Datensaetze wie der bestehende Builder")
	assert_eq(records.size(), 3,
		"ungueltige, Nicht-Bahnsteig- und oberirdische Punkte bleiben ausgeschlossen")
	var first: Dictionary = records[0]
	assert_eq(first["line"], "U2")
	assert_eq(first["center"], Vector2(5.0, 0.0))
	assert_eq(first["axis"], Vector2.RIGHT)
	assert_eq(first["level"], -3, "die tiefste gruppierte Gleisebene bleibt massgeblich")
	assert_eq(first["depth"], 9.0)
	assert_eq(first["a"], Vector2(-55.0, 0.0))
	assert_eq(first["b"], Vector2(65.0, 0.0))
	assert_eq(first["half_length"], 60.0)
	assert_eq(records[1]["center"], Vector2(45.0, 0.0),
		"der entfernte U2-Punkt bleibt eine eigene Station")
	assert_eq(records[2]["line"], "U5",
		"getrennte Linien werden weiterhin getrennt gruppiert")


func test_platform_record_builder_preserves_projection_and_order() -> void:
	var network := _make_network()
	var groups: Array = [
		{
			"line": "U2",
			"points": [Vector2.ZERO, Vector2(10.0, 0.0)],
			"center": Vector2(5.0, 0.0),
			"level": -3,
		},
		{
			"line": "U8",
			"points": [Vector2(300.0, 300.0)],
			"center": Vector2(300.0, 300.0),
			"level": 0,
		},
		{
			"line": "U5",
			"points": [Vector2(0.0, 120.0), Vector2(2.0, 120.0)],
			"center": Vector2(1.0, 120.0),
			"level": -1,
		},
	]
	var records: Array[Dictionary] = TransitNetworkPlatformRecordBuilderScript.build_records(
		network, groups)

	assert_eq(records.size(), 2, "oberirdische Gruppen ohne Tunnel-Tiefe werden ausgelassen")
	assert_eq(records[0]["line"], "U2", "gueltige Stationsgruppen behalten ihre Reihenfolge")
	assert_eq(records[0]["depth"], 9.0)
	assert_eq(records[0]["axis"], Vector2.RIGHT,
		"die Achse folgt dem am weitesten entfernten Gleispunkt")
	assert_eq(records[0]["a"], Vector2(-55.0, 0.0))
	assert_eq(records[0]["b"], Vector2(65.0, 0.0))
	assert_eq(records[0]["half_length"], 60.0)
	assert_eq(records[1]["line"], "U5")
	assert_eq(records[1]["depth"], 5.0)
	assert_eq(records[1]["axis"], Vector2.RIGHT,
		"Gleispunkte unter vier Metern behalten die Standardachse")
	assert_eq(records[1]["a"], Vector2(-59.0, 120.0))
	assert_eq(records[1]["b"], Vector2(61.0, 120.0))


func test_network_platform_facades_match_helper_output() -> void:
	var facade_network := _make_network()
	var helper_network := _make_network()
	var stops: Array = _fixture_stops()

	facade_network._build_platforms(stops)
	TransitNetworkPlatformBuilderScript.build_platforms(helper_network, stops)
	assert_eq(facade_network.platforms, helper_network.platforms,
		"the existing _build_platforms facade returns the helper's full records")
	assert_eq(facade_network._tube_xforms, helper_network._tube_xforms,
		"the facade preserves tunnel MultiMesh transforms")
	assert_eq(facade_network._deck_xforms, helper_network._deck_xforms,
		"the facade preserves platform-deck MultiMesh transforms")
	assert_eq(facade_network.tunnels, helper_network.tunnels)
	assert_eq(facade_network._average([Vector2(0.0, 0.0), Vector2(10.0, 4.0)]),
		Vector2(5.0, 2.0), "the existing _average facade remains compatible")
	assert_eq(facade_network._average([]), Vector2.ZERO,
		"the empty-average fallback remains zero")


func test_depth_mapping_helper_matches_network_facade_and_clamps_levels() -> void:
	var network := _make_network()
	for level in range(-10, 5):
		assert_eq(TransitNetworkPlatformBuilderScript.depth_of(level), network.depth_of(level),
			"Plattform-Helper und TransitNetwork-Fassade stimmen bei Level %d ueberein" % level)

	assert_eq(network.depth_of(0), 0.0, "Oberirdische Bahnsteige haben keine Tunnel-Tiefe")
	assert_eq(network.depth_of(2), 0.0, "positive Level bleiben bei null Tiefe")
	assert_eq(network.depth_of(-1), 5.0)
	assert_eq(network.depth_of(-2), 7.0)
	assert_eq(network.depth_of(-3), TransitNetwork.TUNNEL_DEPTH)
	assert_eq(network.depth_of(-10), TransitNetwork.TUNNEL_DEPTH,
		"sehr tiefe Level bleiben auf der maximalen Tunnel-Tiefe begrenzt")


func test_platform_geometry_facade_keeps_batches_and_collision() -> void:
	var facade_network := _make_network()
	var builder_network := _make_network()
	var geometry_network := _make_network()
	for network: TransitNetwork in [facade_network, builder_network, geometry_network]:
		network.build_collision = true
		network._root = Node3D.new()
		network.add_child(network._root)
	var record: Dictionary = {
		"line": "U2",
		"depth": 9.0,
		"a": Vector2(0.0, 10.0),
		"b": Vector2(40.0, 10.0),
		"axis": Vector2.RIGHT,
	}

	facade_network._build_platform_geometry(record)
	TransitNetworkPlatformBuilderScript.build_platform_geometry(builder_network, record)
	TransitNetworkPlatformGeometryBuilderScript.build_platform_geometry(geometry_network, record)
	for network: TransitNetwork in [builder_network, geometry_network]:
		assert_eq(facade_network._tube_xforms, network._tube_xforms,
			"TransitNetwork, Plattform-Builder und Geometry-Builder teilen Tunnel-Transforms")
		assert_eq(facade_network._deck_xforms, network._deck_xforms,
			"alle Fassaden behalten dieselben Bahnsteigdeck-Transforms")
		assert_eq(network.tunnels, facade_network.tunnels)
		assert_eq(network._tunnels_visual, facade_network._tunnels_visual)
		assert_eq(network._platforms_visual, facade_network._platforms_visual)
		assert_eq(network.built_nodes, facade_network.built_nodes)
	assert_eq(facade_network.tunnels, 1, "Tunnelzaehler bleibt pro Plattform synchron")
	assert_eq(facade_network._tunnels_visual, 1)
	assert_eq(facade_network._platforms_visual, 1)
	assert_eq(facade_network.built_nodes, 1, "ein Plattformkoerper wird gebaut")

	var body := facade_network._root.get_node_or_null("TunnelBody_U2") as StaticBody3D
	var builder_body := builder_network._root.get_node_or_null("TunnelBody_U2") as StaticBody3D
	var geometry_body := geometry_network._root.get_node_or_null("TunnelBody_U2") as StaticBody3D
	assert_not_null(body, "Tunnel-Kollisionskoerpername bleibt erhalten")
	assert_not_null(builder_body, "Builder-Fassade erstellt den Tunnelkoerper")
	assert_not_null(geometry_body, "Geometry-Builder erstellt den Tunnelkoerper")
	if body == null or builder_body == null or geometry_body == null:
		return
	assert_eq(body.position, Vector3(20.0, -9.2, 10.0),
		"Kollisionskoerper bleibt auf der bisherigen Bahnsteigmitte")
	for other_body: StaticBody3D in [builder_body, geometry_body]:
		assert_eq(body.position, other_body.position,
			"alle Fassaden platzieren den Kollisionskoerper identisch")
		assert_eq(body.rotation, other_body.rotation)
		assert_eq(body.collision_layer, other_body.collision_layer)
		assert_eq(body.collision_mask, other_body.collision_mask)
	var shape := _collision_shape_for(body)
	var builder_shape := _collision_shape_for(builder_body)
	var geometry_shape := _collision_shape_for(geometry_body)
	assert_not_null(shape, "Bahnsteig hat seine Kollisionsbox")
	assert_not_null(builder_shape, "Builder-Fassade erstellt dieselbe Kollisionsbox")
	assert_not_null(geometry_shape, "Geometry-Builder erstellt dieselbe Kollisionsbox")
	if shape == null or builder_shape == null or geometry_shape == null:
		return
	var box := shape.shape as BoxShape3D
	var builder_box := builder_shape.shape as BoxShape3D
	var geometry_box := geometry_shape.shape as BoxShape3D
	assert_not_null(box, "Kollisionsbox bleibt eine Box")
	assert_not_null(builder_box, "Builder-Kollisionsbox bleibt eine Box")
	assert_not_null(geometry_box, "Geometry-Builder-Kollisionsbox bleibt eine Box")
	if box == null or builder_box == null or geometry_box == null:
		return
	assert_eq(box.size, Vector3(40.0, 0.4, TransitNetwork.TUNNEL_RADIUS * 2.4),
		"Bahnsteigbox behält Länge, Dicke und Tunnelbreite")
	assert_eq(box.size, builder_box.size,
		"Fassade und Plattform-Builder behalten identische Kollisionsmaße")
	assert_eq(box.size, geometry_box.size,
		"Fassade und Geometry-Builder behalten identische Kollisionsmaße")
