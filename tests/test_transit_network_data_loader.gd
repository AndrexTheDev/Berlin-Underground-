extends GutTest
## Regression coverage for TransitNetwork's data-file loading.


const TransitNetworkDataLoaderScript := preload(
	"res://scripts/world/transit_network_data_loader.gd")
const TRANSIT_STOPS_PATH := "res://data/transit_stops.json"
const INVALID_JSON_PATH := "res://tests/fixtures/transit_network_invalid.json"
const NON_DICTIONARY_PATH := "res://tests/fixtures/transit_network_array.json"
const MISSING_DATA_PATH := "res://tests/fixtures/transit_network_missing.json"


func _make_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	add_child_autofree(network)
	return network


func test_loader_reads_transit_stops_and_network_facade_matches() -> void:
	var helper_data: Dictionary = TransitNetworkDataLoaderScript.load_data(
		TRANSIT_STOPS_PATH)
	var network := _make_network()
	network.data_path = TRANSIT_STOPS_PATH
	var facade_data: Dictionary = network._load_data()
	var stops: Array = helper_data.get("stops", [])

	assert_true(helper_data.has("stops"), "the transit source remains a dictionary")
	assert_gt(stops.size(), 0, "the source keeps its stop records")
	assert_eq(facade_data, helper_data,
		"the existing TransitNetwork facade returns the loader's parsed data")


func test_loader_keeps_empty_fallbacks_for_missing_and_invalid_files() -> void:
	assert_eq(TransitNetworkDataLoaderScript.load_data(MISSING_DATA_PATH), {},
		"a missing resource returns an empty dictionary")
	assert_eq(TransitNetworkDataLoaderScript.load_data(INVALID_JSON_PATH), {},
		"malformed JSON returns an empty dictionary")
	assert_eq(TransitNetworkDataLoaderScript.load_data(NON_DICTIONARY_PATH), {},
		"valid non-dictionary JSON returns an empty dictionary")

	var network := _make_network()
	network.data_path = MISSING_DATA_PATH
	assert_eq(network._load_data(), {}, "the facade keeps the missing-file fallback")
