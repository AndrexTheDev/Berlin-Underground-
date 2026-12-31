class_name TransitNetworkStateHelper
extends RefCounted
## Setzt den zwischengespeicherten Bauzustand eines Transitnetzes zurueck.


static func reset(network: TransitNetwork) -> void:
	if network._root != null and is_instance_valid(network._root):
		network._root.queue_free()
	network._root = null
	network.platforms.clear()
	network.shaft_positions.clear()
	network.carve_rects.clear()
	network._built_keys.clear()
	network._all_shafts.clear()
	network._all_stops.clear()
	ChunkCollision.set_carve_rects(network.carve_rects)
	network.signs.clear()
	network._sign_labels.clear()
	network._signs_root = null
	network._step_xforms.clear()
	network._escalator_xforms.clear()
	network._lift_xforms.clear()
	network._gang_xforms.clear()
	network._gang_sizes.clear()
	network._wall_xforms.clear()
	network._cap_xforms.clear()
	network._deck_xforms.clear()
	network._tube_xforms.clear()
	network._tunnels_visual = 0
	network._platforms_visual = 0
	network.tunnels = 0
	network.shafts = 0
	network.gang_count = 0
	network.shaft_without_gang = 0
	network.gang_targets.clear()
	network.gang_legs.clear()
	network._last_route.clear()
	network.built_nodes = 0
	network._built_visuals = 0
	network._tunnels_visual = 0
	network._platforms_visual = 0
	network._serial = 0
