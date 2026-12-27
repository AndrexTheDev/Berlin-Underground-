extends GutTest
## Regression coverage for TransitNetwork's station-platform extraction.


const TransitNetworkPlatformBuilderScript := preload(
	"res://scripts/world/transit_network_platform_builder.gd")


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
