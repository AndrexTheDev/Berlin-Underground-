extends GutTest
## Focused regression coverage for city-boundary and Brandenburg chunk queries.


const WorldChunkEligibilityHelperScript := preload(
	"res://scripts/world/world_chunk_eligibility_helper.gd")


func test_valid_city_chunks_match_the_worldbuilder_facade() -> void:
	var samples: Array[Vector2i] = [Vector2i(0, 0), Vector2i(82, -32), Vector2i(120, 120)]
	for coord: Vector2i in samples:
		assert_eq(WorldChunkEligibilityHelperScript.is_valid_chunk(
			WorldBuilder, coord.x, coord.y), WorldBuilder.is_valid_chunk(coord.x, coord.y),
			"the helper and facade agree on city eligibility for %s" % coord)

	assert_true(WorldBuilder.is_valid_chunk(0, 0), "the Alexanderplatz chunk is valid")
	assert_false(WorldBuilder.is_valid_chunk(82, -32), "the known Brandenburg chunk is outside Berlin")
	assert_false(WorldBuilder.is_valid_chunk(120, 120), "a remote chunk is outside the city")


func test_brandenburg_belt_matches_the_worldbuilder_facade() -> void:
	var samples: Array[Vector2i] = [Vector2i(0, 0), Vector2i(82, -32), Vector2i(120, 120)]
	for coord: Vector2i in samples:
		assert_eq(WorldChunkEligibilityHelperScript.is_brandenburg_chunk(
			WorldBuilder, coord.x, coord.y), WorldBuilder.is_brandenburg_chunk(coord.x, coord.y),
			"the helper and facade agree on the Brandenburg belt for %s" % coord)

	assert_false(WorldBuilder.is_brandenburg_chunk(0, 0), "the city center is not an Umland chunk")
	assert_true(WorldBuilder.is_brandenburg_chunk(82, -32), "the known nearby chunk is in Brandenburg")
	assert_false(WorldBuilder.is_brandenburg_chunk(120, 120), "a remote chunk exceeds the Umland belt")
