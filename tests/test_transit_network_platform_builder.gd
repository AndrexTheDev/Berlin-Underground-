extends GutTest
## Regression coverage for TransitNetwork's station-platform extraction.


const TransitNetworkPlatformBuilderScript := preload(
	"res://scripts/world/transit_network_platform_builder.gd")
const TransitNetworkPlatformLayoutHelperScript := preload(
	"res://scripts/world/transit_network_platform_layout_helper.gd")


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
	var helper_network := _make_network()
	facade_network.build_collision = true
	helper_network.build_collision = true
	facade_network._root = Node3D.new()
	helper_network._root = Node3D.new()
	facade_network.add_child(facade_network._root)
	helper_network.add_child(helper_network._root)
	var record: Dictionary = {
		"line": "U2",
		"depth": 9.0,
		"a": Vector2(0.0, 10.0),
		"b": Vector2(40.0, 10.0),
		"axis": Vector2.RIGHT,
	}

	facade_network._build_platform_geometry(record)
	TransitNetworkPlatformBuilderScript.build_platform_geometry(helper_network, record)
	assert_eq(facade_network._tube_xforms, helper_network._tube_xforms,
		"die Fassade behaelt alle Tunnel-Transforms")
	assert_eq(facade_network._deck_xforms, helper_network._deck_xforms,
		"die Fassade behaelt alle Bahnsteigdeck-Transforms")
	assert_eq(facade_network.tunnels, 1, "Tunnelzaehler bleibt pro Plattform synchron")
	assert_eq(helper_network.tunnels, facade_network.tunnels)
	assert_eq(facade_network._tunnels_visual, 1)
	assert_eq(facade_network._platforms_visual, 1)
	assert_eq(facade_network.built_nodes, 1, "ein Plattformkoerper wird gebaut")
	assert_eq(helper_network.built_nodes, facade_network.built_nodes)

	var body := facade_network._root.get_node_or_null("TunnelBody_U2") as StaticBody3D
	var helper_body := helper_network._root.get_node_or_null("TunnelBody_U2") as StaticBody3D
	assert_not_null(body, "Tunnel-Kollisionskoerpername bleibt erhalten")
	assert_not_null(helper_body, "Helper erstellt denselben Tunnel-Kollisionskoerper")
	if body == null or helper_body == null:
		return
	assert_eq(body.position, Vector3(20.0, -9.2, 10.0),
		"Kollisionskoerper bleibt auf der bisherigen Bahnsteigmitte")
	assert_eq(body.position, helper_body.position,
		"Fassade und Helper platzieren den Kollisionskoerper identisch")
	assert_eq(body.rotation, helper_body.rotation)
	assert_eq(body.collision_layer, helper_body.collision_layer)
	assert_eq(body.collision_mask, helper_body.collision_mask)
	var shape := _collision_shape_for(body)
	var helper_shape := _collision_shape_for(helper_body)
	assert_not_null(shape, "Bahnsteig hat seine Kollisionsbox")
	assert_not_null(helper_shape, "Helper erstellt dieselbe Kollisionsbox")
	if shape == null or helper_shape == null:
		return
	var box := shape.shape as BoxShape3D
	var helper_box := helper_shape.shape as BoxShape3D
	assert_not_null(box, "Kollisionsbox bleibt eine Box")
	assert_not_null(helper_box, "Helper-Kollisionsbox bleibt eine Box")
	if box == null or helper_box == null:
		return
	assert_eq(box.size, Vector3(40.0, 0.4, TransitNetwork.TUNNEL_RADIUS * 2.4),
		"Bahnsteigbox behält Länge, Dicke und Tunnelbreite")
	assert_eq(box.size, helper_box.size,
		"Fassade und Helper behalten identische Kollisionsmaße")
