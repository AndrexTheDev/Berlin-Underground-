extends GutTest
## Focused regressions for sign-label formatting in the transit network.


const TransitNetworkSignBuilderScript := preload(
	"res://scripts/world/transit_network_sign_builder.gd")


func _make_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	add_child_autofree(network)
	return network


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
	var network := _make_network()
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


func test_viewer_position_returns_infinity_without_scene_tree() -> void:
	var network := TransitNetwork.new()
	network.enabled = false
	assert_eq(TransitNetworkSignBuilderScript.viewer_position(network), Vector3.INF)
	assert_eq(network._viewer_position(), Vector3.INF,
		"the compatibility facade keeps the missing-tree fallback")
	network.free()


func test_viewer_position_falls_back_to_camera_for_non_spatial_group_member() -> void:
	var network := _make_network()
	var group_member := Node.new()
	group_member.add_to_group("player")
	add_child_autofree(group_member)
	var camera := Camera3D.new()
	camera.position = Vector3(8.0, 9.0, 10.0)
	add_child_autofree(camera)
	camera.make_current()
	assert_eq(TransitNetworkSignBuilderScript.viewer_position(network), camera.global_position)
	assert_eq(network._viewer_position(), camera.global_position,
		"the facade keeps the active-camera fallback")


func test_viewer_position_prefers_group_player_over_camera() -> void:
	var network := _make_network()
	var camera := Camera3D.new()
	camera.position = Vector3(8.0, 9.0, 10.0)
	add_child_autofree(camera)
	camera.make_current()
	var player := Node3D.new()
	player.position = Vector3(-2.0, 3.0, 5.0)
	player.add_to_group("player")
	add_child_autofree(player)
	assert_eq(TransitNetworkSignBuilderScript.viewer_position(network), player.global_position)
	assert_eq(network._viewer_position(), player.global_position,
		"the player remains preferred over the active camera")
