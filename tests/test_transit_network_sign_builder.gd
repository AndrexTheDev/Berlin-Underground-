extends GutTest
## Focused regressions for sign-label formatting in the transit network.


const TransitNetworkSignBuilderScript := preload(
	"res://scripts/world/transit_network_sign_builder.gd")


func test_platform_label_handles_empty_targets_and_missing_axes() -> void:
	assert_eq(TransitNetworkSignBuilderScript.platform_label({}), "",
		"an empty platform target produces no sign text")
	assert_eq(TransitNetworkSignBuilderScript.platform_label({"line": "U2"}),
		"U2 > Mitte", "missing axis and zero center keep the existing fallbacks")
	assert_eq(TransitNetworkSignBuilderScript.platform_label({
		"line": "U2", "axis": Vector2(0.05, 0.0),
	}), "U2 > Mitte", "short axes remain below the direction threshold")


func test_platform_label_maps_axis_to_compass_direction() -> void:
	assert_eq(TransitNetworkSignBuilderScript.platform_label({
		"line": "U2", "axis": Vector2.RIGHT,
	}), "U2 > Ost")
	assert_eq(TransitNetworkSignBuilderScript.platform_label({
		"line": "U2", "axis": Vector2.DOWN,
	}), "U2 > Sued")
	assert_eq(TransitNetworkSignBuilderScript.platform_label({
		"line": "U2", "axis": Vector2.UP,
	}), "U2 > Nord")
	assert_eq(TransitNetworkSignBuilderScript.platform_label({
		"line": "U2", "axis": Vector2.LEFT,
	}), "U2 > West")


func test_platform_label_keeps_truncated_coordinate_suffix() -> void:
	var target: Dictionary = {
		"line": "U8",
		"center": Vector2(-12.9, 4.9),
		"axis": Vector2.RIGHT,
	}
	assert_eq(TransitNetworkSignBuilderScript.platform_label(target),
		"U8 > Ost (-12|4)", "coordinates keep the existing integer formatting")


func test_network_platform_label_facade_matches_sign_builder() -> void:
	var network := TransitNetwork.new()
	network.enabled = false
	add_child_autofree(network)
	var target: Dictionary = {
		"line": "U5",
		"center": Vector2(20.0, 30.0),
		"axis": Vector2.LEFT,
	}
	assert_eq(TransitNetworkSignBuilderScript.platform_label(target),
		"U5 > West (20|30)")
	assert_eq(network._platform_label(target),
		TransitNetworkSignBuilderScript.platform_label(target),
		"the TransitNetwork compatibility facade preserves sign text")
