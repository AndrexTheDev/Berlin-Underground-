extends GutTest
## Regression coverage for the TransitNetwork build coordinator.


const TransitNetworkBuildCoordinatorScript := preload(
	"res://scripts/world/transit_network_build_coordinator.gd")
const BUILD_FIXTURE := "res://tests/fixtures/transit_network_build_stops.json"


func _make_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	network.data_path = BUILD_FIXTURE
	network.build_visuals = false
	network.build_collision = true
	add_child_autofree(network)
	return network


func after_each() -> void:
	var empty_rects: Array[Rect2] = []
	ChunkCollision.set_carve_rects(empty_rects)


func test_build_facade_matches_coordinator_output_and_signal() -> void:
	var facade_network := _make_network()
	var helper_network := _make_network()
	watch_signals(facade_network)
	watch_signals(helper_network)

	var facade_count: int = facade_network.build()
	var helper_count: int = TransitNetworkBuildCoordinatorScript.build(helper_network)

	assert_eq(facade_count, helper_count)
	assert_eq(facade_count, facade_network.built_nodes,
		"die Build-Fassade gibt weiterhin die Zahl gebauter Knoten zurueck")
	assert_gt(facade_count, 0, "das Fixture baut Bahnsteig- und Schachtkollision")
	assert_eq(facade_network._all_stops, helper_network._all_stops)
	assert_eq(facade_network.platforms, helper_network.platforms)
	assert_eq(facade_network.shaft_positions, helper_network.shaft_positions)
	assert_eq(facade_network._all_shafts, helper_network._all_shafts)
	assert_eq(facade_network.carve_rects, helper_network.carve_rects)
	assert_eq(facade_network.gang_targets, helper_network.gang_targets)
	assert_eq(facade_network.gang_legs, helper_network.gang_legs)
	assert_eq(facade_network.shafts, 1,
		"nur der Zugang im Startradius wird beim initialen Aufbau erstellt")
	assert_eq(facade_network.platforms.size(), 1,
		"nahe Gleispunkte bleiben zu einer Bahnsteigachse gruppiert")
	assert_eq(facade_network.carve_rects.size(), facade_network.shafts,
		"der Initialaufbau erzeugt die Bodenaussparung je Schacht")
	assert_eq(facade_network._root.name, "TransitNetwork")
	assert_eq(ChunkCollision.carve_rects, helper_network.carve_rects,
		"die Chunk-Kollision erhaelt die Aussparungen des finalen Aufbaus")
	assert_signal_emitted(facade_network, "network_built")
	assert_signal_emitted(helper_network, "network_built")


func test_streamed_build_facade_adds_only_missing_accesses() -> void:
	var network := _make_network()
	network.build()
	assert_eq(network.shafts, 1, "der Startradius enthaelt nur den ersten Zugang")

	var added: int = network.ensure_around(Vector3(1512.0, 0.0, 26.0))
	assert_eq(added, 1, "der Zugang im neuen Streaming-Radius wird hinzugefuegt")
	assert_eq(network.shafts, 2)
	assert_eq(network.shaft_positions[1]["position"], Vector2(1512.0, 26.0))
	assert_eq(network.ensure_around(Vector3(1512.0, 0.0, 26.0)), 0,
		"wiederholtes Streaming baut denselben Zugang nicht doppelt")
	assert_eq(network.shafts, 2)
