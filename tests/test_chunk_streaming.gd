extends GutTest
## Abnahme-Test 1: Bewegung ueber 5 Chunks, konstante Node-Zahl, kein Leak.

## Aus `WorldBuilder`, nicht als Zahl: stand hier als 150,0 (alte Welt).
const CHUNK: float = WorldBuilder.CHUNK_SIZE

var _tree: SceneTree
var _rig: Node3D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	ChunkStreamer.reset()
	ChunkStreamer.grid_radius = 1
	ChunkStreamer.max_live_chunks = 9
	ChunkStreamer.procedural_fallback = true
	_rig = Node3D.new()
	_tree.root.add_child(_rig)
	ChunkStreamer.set_target_root(_rig)
	ChunkStreamer.bind_player(null)


func after_each() -> void:
	ChunkStreamer.reset()
	if is_instance_valid(_rig):
		_rig.queue_free()


func _await_frames(n: int) -> void:
	for i in n:
		await _tree.process_frame


## Wartet, bis das 3x3-Grid wirklich steht (max. `max_frames` Frames).
## Hintergrund: das GLB-Laden laeuft threaded (ResourceLoader.load_threaded_request).
## Eine feste Frame-Zahl (vorher 6) war zu knapp: je nach Maschinenlast waren
## erst 6 oder 8 Chunks da, der Test wurde sporadisch rot. Die Messung "9 Chunks
## im steady state" bleibt unveraendert, nur das Warten ist jetzt deterministisch.
func _await_chunks(expected: int, max_frames: int = 180) -> int:
	# Nicht "irgendwann 9" abwarten: beim Wechsel sind die alten Chunks noch
	# kurz da, waehrend die neuen laden. Erst wenn der Zaehler `stable_frames`
	# Frames lang konstant auf dem Zielwert steht, ist der steady state
	# erreicht. Sonst misst der Test einen Zwischenzustand (beobachtet: 6/7).
	var stable_frames: int = 4
	var stable: int = 0
	for i in max_frames:
		if _rig.get_child_count() == expected:
			stable += 1
			if stable >= stable_frames:
				return _rig.get_child_count()
		else:
			stable = 0
		await _tree.process_frame
	return _rig.get_child_count()


func test_steady_state_node_count_across_five_chunks() -> void:
	var counts: Array[int] = []
	var start_x: float = -WorldBuilder.get_chunk_size() * 2.0
	var spawn := Vector3(start_x, 0.0, 0.0)
	ChunkStreamer.force_load_at(spawn)
	await _await_chunks(9)
	counts.append(_rig.get_child_count())
	assert_eq(counts[0], 9, "Startzustand: 3x3 = 9 Chunks")

	for step in 5:
		var pos: Vector3 = Vector3(start_x + CHUNK * float(step + 1), 0.0, 0.0)
		ChunkStreamer.force_load_at(pos)
		await _await_chunks(9)
		counts.append(_rig.get_child_count())
		assert_eq(_rig.get_child_count(), 9,
			"Nach Schritt %d muessen es weiterhin genau 9 Chunks sein (war: %d)" % [step + 1, _rig.get_child_count()])
		assert_lte(counts[step + 1], ChunkStreamer.max_live_chunks + 1,
			"Budget max_live_chunks eingehalten")


func test_chunk_center_follows_player() -> void:
	ChunkStreamer.force_load_at(Vector3(0, 0, 0))
	# Auch hier auf den steady state warten statt auf eine feste Frame-Zahl:
	# die GLBs laden threaded, 6 Frames waren je nach Last zu knapp.
	await _await_chunks(9)
	# Bei 1:1 liegt der Alexanderplatz in Chunk (0,0), nicht in der Kartenmitte
	# eines 10x10-Rasters. Das Fenster ist `grid_radius` gross (Standard 4 -> 9x9).
	var center := WorldBuilder.world_to_chunk(Vector3.ZERO)
	var radius: int = ChunkStreamer.grid_radius
	var near: int = 0
	for coord: Vector2i in ChunkStreamer.loaded_coords():
		if absi(coord.x - center.x) <= radius and absi(coord.y - center.y) <= radius:
			near += 1
	assert_eq(near, ChunkStreamer.loaded_coords().size(),
		"alle geladenen Chunks liegen im Fenster um die Mitte")


func test_no_orphan_nodes_after_reset() -> void:
	ChunkStreamer.force_load_at(Vector3(0, 0, 0))
	# Auch hier auf den steady state warten statt auf eine feste Frame-Zahl:
	# die GLBs laden threaded, 6 Frames waren je nach Last zu knapp.
	await _await_chunks(9)
	var before: int = _rig.get_child_count()
	ChunkStreamer.reset()
	await _await_frames(3)
	assert_eq(ChunkStreamer.loaded_chunk_count(), 0, "Streamer laedt nach reset() nicht sofort nach")
	assert_eq(_rig.get_child_count(), 0, "Nach reset() sind keine Chunk-Nodes mehr im Baum (vorher: %d)" % before)
	assert_eq(ChunkStreamer.loaded_chunk_count(), 0, "Streamer-Buchhaltung geleert")
