extends GutTest
## Regression coverage for TransitNetwork's read-only query facades.


const TransitNetworkQueryHelperScript := preload(
	"res://scripts/world/transit_network_query_helper.gd")

var _network: TransitNetwork


func before_each() -> void:
	_network = TransitNetwork.new()
	_network.enabled = false
	add_child_autofree(_network)


func test_nearest_access_and_platform_keep_world_distance_and_empty_fallback() -> void:
	var far_access := {"position": Vector2(20.0, 0.0), "kind": "stairs"}
	var near_access := {"position": Vector2(3.0, 4.0), "kind": "lift"}
	var accesses: Array[Dictionary] = [far_access, near_access]
	_network.shaft_positions = accesses
	var far_platform := {"line": "U5", "center": Vector2(50.0, 0.0)}
	var near_platform := {"line": "U2", "center": Vector2(1.0, 2.0)}
	var platform_records: Array[Dictionary] = [far_platform, near_platform]
	_network.platforms = platform_records
	var position := Vector3(0.0, 100.0, 0.0)

	assert_eq(_network.nearest_access(position), near_access,
		"der naechste Zugang wird in der X-Z-Ebene gewaehlt")
	assert_eq(TransitNetworkQueryHelperScript.nearest_access(
		_network.shaft_positions, position), near_access,
		"die Fassade delegiert an dieselbe Zugangssuche")
	assert_eq(_network.nearest_platform(position), near_platform,
		"der naechste Bahnsteig wird anhand seines Mittelpunkts gewaehlt")
	assert_eq(TransitNetworkQueryHelperScript.nearest_platform(
		_network.platforms, position), near_platform,
		"die Fassade delegiert an dieselbe Bahnsteigsuche")

	_network.shaft_positions.clear()
	_network.platforms.clear()
	assert_eq(_network.nearest_access(position), {}, "ohne Zugangsdatensaetze {}")
	assert_eq(_network.nearest_platform(position), {}, "ohne Bahnsteige {}")


func test_stations_of_line_are_sorted_along_first_axis() -> void:
	var middle := {"line": "U2", "center": Vector2(5.0, 2.0), "axis": Vector2.DOWN}
	var west := {"line": "U2", "center": Vector2(10.0, 0.0), "axis": Vector2.RIGHT}
	var east := {"line": "U2", "center": Vector2(0.0, 5.0), "axis": Vector2.LEFT}
	var other_line := {"line": "U5", "center": Vector2(-100.0, 0.0), "axis": Vector2.RIGHT}
	var platform_records: Array[Dictionary] = [middle, other_line, west, east]
	_network.platforms = platform_records
	var expected: Array = [west, middle, east]

	assert_eq(_network.stations_of_line("U2"), expected,
		"nur die angeforderte Linie, entlang ihrer Bahnsteigachse sortiert")
	assert_eq(TransitNetworkQueryHelperScript.stations_of_line(
		_network.platforms, "U2"), expected,
		"die Fassadenreihenfolge entspricht dem Helper")
	assert_eq(_network.stations_of_line("S5"), [], "unbekannte Linie ergibt eine leere Liste")


func test_line_names_are_unique_nonempty_and_alphabetical() -> void:
	var platform_records: Array[Dictionary] = [
		{"line": "U5"},
		{"line": ""},
		{"line": "U2"},
		{"line": "U5"},
		{"line": "S5"},
	]
	_network.platforms = platform_records
	var expected: Array = ["S5", "U2", "U5"]

	assert_eq(_network.line_names(), expected,
		"leere und doppelte Liniennamen werden entfernt und sortiert")
	assert_eq(TransitNetworkQueryHelperScript.line_names(_network.platforms), expected,
		"die Fassade behaelt die stabile Sortierung")
