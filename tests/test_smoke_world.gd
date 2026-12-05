extends GutTest
## Rauchtest: Welt baut sich innerhalb weniger Frames, keine Null-Referenzen,
## Chunk-Streamer haelt das 3x3-Grid.

const MAIN_SCENE := "res://scenes/main.tscn"

var _main: Node = null


## GUT gibt mit add_child_autofree() jeden Test-Kindknoten nach JEDEM Test frei.
## Deshalb wird die Welt in before_each() neu gebaut (kostet ~30 ms, ist dafuer
## garantiert isoliert — auch fuer die Node-Zaehlung).
func before_each() -> void:
	var packed: PackedScene = load(MAIN_SCENE)
	assert_not_null(packed, "main.tscn muss ladbar sein")
	if packed == null:
		return
	_main = packed.instantiate()
	add_child_autofree(_main)
	await _wait_frames(12)


func after_each() -> void:
	_main = null


func _wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func test_world_root_built() -> void:
	if _main == null:
		fail_test("Keine main.tscn")
		return
	assert_not_null(_main.get_node_or_null("Chunks"), "Chunk-Container fehlt")
	assert_not_null(_main.get_node_or_null("Player"), "Player fehlt")
	assert_not_null(_main.get_node_or_null("WorldEnvironment"), "WorldEnvironment fehlt")


func test_chunks_loaded() -> void:
	assert_gt(ChunkStreamer.loaded_chunk_count(), 0, "Mindestens ein Chunk geladen")


func test_environment_uses_agx() -> void:
	var we: WorldEnvironment = _main.get_node_or_null("WorldEnvironment")
	assert_not_null(we)
	if we == null or we.environment == null:
		return
	assert_eq(we.environment.tonemap_mode, Environment.TONE_MAPPER_AGX, "AgX-Tonemapping aktiv")


func test_props_are_physics_bodies() -> void:
	var props: Array[Node] = get_tree().get_nodes_in_group(&"physics_props")
	assert_gt(props.size(), 0, "Straßen-Props vorhanden")
	for p in props.slice(0, 5):
		assert_true(p is RigidBody3D, "Prop ist RigidBody3D")
		assert_eq((p as RigidBody3D).collision_layer, 1 << 1, "Prop auf Layer 2 (PhysicsProps_HL2)")
