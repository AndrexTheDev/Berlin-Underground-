extends GutTest
## Regression coverage for TransitNetwork's cached build-state reset.


const TransitNetworkStateHelperScript := preload(
	"res://scripts/world/transit_network_state_helper.gd")


func _make_network() -> TransitNetwork:
	var network := TransitNetwork.new()
	network.enabled = false
	add_child_autofree(network)
	return network


func _seed_state(network: TransitNetwork) -> Node3D:
	var root := Node3D.new()
	root.name = "TransitNetwork"
	network.add_child(root)
	network._root = root

	var signs_root := Node3D.new()
	root.add_child(signs_root)
	network._signs_root = signs_root
	var label := Label3D.new()
	signs_root.add_child(label)
	network._sign_labels.append(label)

	network.platforms.append({"line": "U2"})
	network.shaft_positions.append({"position": Vector2(1.0, 2.0)})
	network.carve_rects.append(Rect2(Vector2(1.0, 2.0), Vector2(3.0, 4.0)))
	network._built_keys[Vector2i(1, 2)] = true
	network._all_shafts.append(Vector2(1.0, 2.0))
	network._all_stops.append({"kind": "access"})
	network.signs.append({"text": "U2"})
	network._step_xforms.append(Transform3D.IDENTITY)
	network._escalator_xforms.append(Transform3D.IDENTITY)
	network._lift_xforms.append(Transform3D.IDENTITY)
	network._gang_xforms.append(Transform3D.IDENTITY)
	network._gang_sizes.append(Vector3.ONE)
	network._wall_xforms.append(Transform3D.IDENTITY)
	network._cap_xforms.append(Transform3D.IDENTITY)
	network._deck_xforms["U2"] = [Transform3D.IDENTITY]
	network._tube_xforms["U2"] = [Transform3D.IDENTITY]
	network.gang_targets.append(Vector2(3.0, 4.0))
	network.gang_legs.append([Vector2(1.0, 2.0), Vector2(3.0, 4.0)])
	network._last_route.append(Vector2(1.0, 2.0))
	network._last_route.append(Vector2(3.0, 4.0))

	network._tunnels_visual = 1
	network._platforms_visual = 2
	network.tunnels = 3
	network.shafts = 4
	network.gang_count = 5
	network.shaft_without_gang = 6
	network.built_nodes = 7
	network._built_visuals = 8
	network._serial = 9
	return root


func _assert_reset_state(network: TransitNetwork, old_root: Node3D) -> void:
	assert_null(network._root, "the cached root reference is removed")
	assert_true(old_root.is_queued_for_deletion(), "the old scene root is released")
	assert_eq(network.platforms, [])
	assert_eq(network.shaft_positions, [])
	assert_eq(network.carve_rects, [])
	assert_eq(ChunkCollision.carve_rects, [], "ground carving is cleared globally")
	assert_true(network._built_keys.is_empty())
	assert_eq(network._all_shafts, [])
	assert_eq(network._all_stops, [])
	assert_eq(network.signs, [])
	assert_eq(network._sign_labels, [])
	assert_null(network._signs_root)
	assert_eq(network._step_xforms, [])
	assert_eq(network._escalator_xforms, [])
	assert_eq(network._lift_xforms, [])
	assert_eq(network._gang_xforms, [])
	assert_eq(network._gang_sizes, [])
	assert_eq(network._wall_xforms, [])
	assert_eq(network._cap_xforms, [])
	assert_true(network._deck_xforms.is_empty())
	assert_true(network._tube_xforms.is_empty())
	assert_eq(network.gang_targets, [])
	assert_eq(network.gang_legs, [])
	assert_eq(network._last_route, [])
	assert_eq(network._tunnels_visual, 0)
	assert_eq(network._platforms_visual, 0)
	assert_eq(network.tunnels, 0)
	assert_eq(network.shafts, 0)
	assert_eq(network.gang_count, 0)
	assert_eq(network.shaft_without_gang, 0)
	assert_eq(network.built_nodes, 0)
	assert_eq(network._built_visuals, 0)
	assert_eq(network._serial, 0)


func test_state_helper_clears_cached_build_state() -> void:
	var network := _make_network()
	var old_root := _seed_state(network)

	TransitNetworkStateHelperScript.reset(network)

	_assert_reset_state(network, old_root)


func test_network_reset_facade_delegates_to_state_helper() -> void:
	var helper_network := _make_network()
	var facade_network := _make_network()
	var helper_root := _seed_state(helper_network)
	var facade_root := _seed_state(facade_network)

	TransitNetworkStateHelperScript.reset(helper_network)
	facade_network._reset()

	_assert_reset_state(helper_network, helper_root)
	_assert_reset_state(facade_network, facade_root)
