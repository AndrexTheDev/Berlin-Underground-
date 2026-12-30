extends GutTest
## Focused regressions for sign-label formatting in the transit network.


const TransitNetworkSignBuilderScript := preload(
	"res://scripts/world/transit_network_sign_builder.gd")
const TransitNetworkSignTextHelperScript := preload(
	"res://scripts/world/transit_network_sign_text_helper.gd")


func _make_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	add_child_autofree(network)
	return network


func _make_network_with_access(build_visuals: bool = true) -> TransitNetwork:
	var network := _make_network()
	network.build_visuals = build_visuals
	network._root = Node3D.new()
	network._root.name = "TransitNetwork"
	network.add_child(network._root)
	network.shaft_positions.append({
		"position": Vector2(5.0, 6.0),
		"kind": "stairs",
		"line": "U2",
		"platform": "U2 > Ost",
	})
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
	var expected: String = TransitNetworkSignTextHelperScript.platform_label(target)
	assert_eq(expected, "U5 > West (20|30)")
	assert_eq(TransitNetworkSignBuilderScript.platform_label(target), expected,
		"the sign builder keeps its text-formatting facade")
	assert_eq(network._platform_label(target), expected,
		"the TransitNetwork compatibility facade preserves sign text")


func test_sign_text_helper_keeps_selection_and_fallback_order() -> void:
	var platforms: Array[Dictionary] = [
		{"line": "U2", "a": Vector2(0.0, 0.0), "b": Vector2(100.0, 0.0)},
		{"line": "U5", "a": Vector2(0.0, 100.0), "b": Vector2(100.0, 100.0)},
	]
	var explicit_platform: Dictionary = {
		"position": Vector2(20.0, 3.0), "kind": "stairs", "line": "U5",
		"platform": "U2 > Alexanderplatz",
	}
	assert_eq(TransitNetworkSignTextHelperScript.sign_text(
		explicit_platform, platforms, 120.0), "U2 > Alexanderplatz [Treppe]",
		"a platform label remains higher priority than the stop line")
	var explicit_line: Dictionary = {
		"position": Vector2(20.0, 3.0), "kind": "lift", "line": "U8",
		"platform": "",
	}
	assert_eq(TransitNetworkSignTextHelperScript.sign_text(
		explicit_line, platforms, 120.0), "U8 [Aufzug]",
		"an explicit line remains higher priority than nearby platform lines")
	var inferred_line: Dictionary = {
		"position": Vector2(20.0, 3.0), "kind": "escalator", "line": "",
		"platform": "",
	}
	assert_eq(TransitNetworkSignTextHelperScript.sign_text(
		inferred_line, platforms, 120.0), "U2 [Rolltreppe]",
		"an unlabeled access inherits the nearest platform-axis line")
	var no_nearby_line: Dictionary = {
		"position": Vector2(20.0, 300.0), "kind": "access", "line": "",
		"platform": "",
	}
	assert_eq(TransitNetworkSignTextHelperScript.sign_text(
		no_nearby_line, platforms, 120.0), "U-Bahn",
		"far accesses retain the generic U-Bahn label without an access suffix")
	assert_eq(TransitNetworkSignTextHelperScript.nearest_line(
		Vector2(20.0, 3.0), platforms, 120.0), "U2")
	assert_eq(TransitNetworkSignBuilderScript.nearest_line(
		Vector2(20.0, 3.0), platforms, 120.0), "U2",
		"the sign-builder nearest-line facade delegates to the text helper")
	var network := _make_network()
	network.platforms = platforms
	assert_eq(network._nearest_line(Vector2(20.0, 3.0)), "U2",
		"the TransitNetwork nearest-line facade keeps the helper result")
	assert_eq(TransitNetworkSignTextHelperScript.kind_label("stairs"), "Treppe")
	assert_eq(TransitNetworkSignBuilderScript.kind_label("access"), "")
	assert_eq(network._kind_label("stairs"), "Treppe",
		"the TransitNetwork kind-label facade keeps the German text")
	assert_eq(TransitNetworkSignTextHelperScript.kind_label("unknown"), "")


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


func test_network_sign_build_facade_matches_builder_lifecycle() -> void:
	var facade_network := _make_network_with_access()
	var helper_network := _make_network_with_access()
	facade_network._build_signs()
	TransitNetworkSignBuilderScript.build_for_network(helper_network)

	assert_eq(facade_network.signs, helper_network.signs)
	assert_eq(facade_network.signs.size(), 1)
	assert_eq(facade_network.signs[0]["text"], "U2 > Ost [Treppe]")
	assert_eq(facade_network._signs_root.name, "Signs")
	assert_eq(facade_network._signs_root.get_parent(), facade_network._root)
	assert_eq(facade_network._sign_labels.size(), 1)
	assert_eq(helper_network._sign_labels.size(), facade_network._sign_labels.size())
	var facade_label: Label3D = facade_network._sign_labels[0]
	var helper_label: Label3D = helper_network._sign_labels[0]
	assert_false(facade_label.visible, "Labels bleiben bis zur ersten Pool-Aktualisierung unsichtbar")
	assert_eq(facade_label.visibility_range_end, TransitNetwork.SIGN_RANGE)
	assert_eq(facade_label.pixel_size, helper_label.pixel_size)
	assert_eq(facade_label.font_size, helper_label.font_size)
	assert_eq(facade_label.outline_size, helper_label.outline_size)


func test_sign_build_guards_and_empty_process_pool_are_preserved() -> void:
	var visuals_disabled := _make_network_with_access(false)
	visuals_disabled._build_signs()
	assert_null(visuals_disabled._signs_root,
		"ohne Visuals wird kein Schilder-Container erstellt")
	assert_true(visuals_disabled.signs.is_empty())

	var no_accesses := _make_network()
	no_accesses._root = Node3D.new()
	no_accesses.add_child(no_accesses._root)
	no_accesses._build_signs()
	assert_null(no_accesses._signs_root,
		"ohne gebaute Zugaenge wird kein Schilder-Container erstellt")

	visuals_disabled.set_process(true)
	visuals_disabled._process(0.016)
	assert_false(visuals_disabled.is_processing(),
		"ein leerer Label-Pool schaltet die Node-Verarbeitung ab")


func test_process_facade_updates_nearby_sign_label() -> void:
	var network := _make_network_with_access()
	network._build_signs()
	var player := Node3D.new()
	player.position = Vector3(3.0, 0.0, 4.0)
	player.add_to_group("player")
	add_child_autofree(player)

	network._process(0.016)
	assert_eq(network._sign_labels.size(), 1)
	var label: Label3D = network._sign_labels[0]
	assert_eq(label.text, "U2 > Ost [Treppe]")
	assert_true(label.visible, "ein Zugang innerhalb der Schilderreichweite wird gezeigt")
	assert_eq(label.position, Vector3(7.0, 2.4, 6.0),
		"der Billboard-Pool hält die bisherige Position neben dem Schacht")
