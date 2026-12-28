class_name TransitNetworkBuildCoordinator
extends RefCounted
## Koordiniert den vollstaendigen Netzaufbau und das spaetere Streaming von Zugaengen.


## Baut das Netz aus Daten, Plattformen, Schaechten, Schildern und Visual-Batches.
static func build(network: TransitNetwork) -> int:
	network._reset()
	var data: Dictionary = network._load_data()
	if data.is_empty():
		push_warning("TransitNetwork: %s fehlt oder ist leer" % network.data_path)
		return 0
	network._root = Node3D.new()
	network._root.name = "TransitNetwork"
	network.add_child(network._root)
	network._all_stops = data.get("stops", [])
	network._build_platforms(network._all_stops)
	# Nur der Startradius. Bei 1:1 sind es 8 024 Zugaenge im Stadtgebiet —
	# alle auf einmal sprengt das Jolt-Limit (s. BUILD_RADIUS).
	var spawn: Vector3 = WorldBuilder.player_spawn()
	network._build_shafts(network._all_stops, Vector2(spawn.x, spawn.z))
	network._build_signs()
	network._build_multimeshes()
	# Aussparungen VOR dem Bau der Chunk-Kollision bekannt machen. Die Chunks
	# streamen nach, lesen die Liste also beim Anlegen.
	ChunkCollision.set_carve_rects(network.carve_rects)
	network.network_built.emit(network.platforms.size(), network.tunnels, network.shafts)
	return network.built_nodes


## Baut beim Naeherkommen nur noch nicht erstellte Zugaenge rund um `center`.
static func ensure_around(network: TransitNetwork, center: Vector3) -> int:
	if network._all_stops.is_empty():
		return 0
	return network._build_shafts(network._all_stops, Vector2(center.x, center.z), true)
