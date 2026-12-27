extends GutTest
## Regression coverage for chunk coordinates and the coarse road-grid facade.


const WorldGridGeometryHelperScript := preload(
	"res://scripts/world/world_grid_geometry_helper.gd")


func test_chunk_centers_round_trip_and_keep_the_origin_in_chunk_zero() -> void:
	var samples: Array[Vector2i] = [
		Vector2i(-87, -87), Vector2i(-1, 0), Vector2i(0, 0),
		Vector2i(1, -1), Vector2i(87, 87),
	]
	for coord: Vector2i in samples:
		var center: Vector3 = WorldGridGeometryHelperScript.chunk_to_world(
			WorldBuilder, coord.x, coord.y)
		var expected_center := Vector3(
			float(coord.x) * WorldBuilder.CHUNK_SIZE, 0.0,
			float(coord.y) * WorldBuilder.CHUNK_SIZE)
		assert_eq(center, expected_center,
			"chunk %s keeps its exact 250-m center" % coord)
		assert_eq(WorldBuilder.chunk_to_world(coord.x, coord.y), center,
			"the WorldBuilder facade preserves chunk center %s" % coord)
		assert_eq(WorldGridGeometryHelperScript.world_to_chunk(WorldBuilder, center), coord,
			"chunk center %s maps back to its coordinate" % coord)
		assert_eq(WorldBuilder.world_to_chunk(center), coord,
			"the WorldBuilder coordinate facade preserves chunk %s" % coord)

	assert_eq(WorldGridGeometryHelperScript.world_to_chunk(
		WorldBuilder, Vector3(0.0, 900.0, 0.0)), Vector2i.ZERO,
		"the Alexanderplatz origin belongs to chunk zero")
	assert_eq(WorldBuilder.world_to_chunk(Vector3(0.49 * WorldBuilder.CHUNK_SIZE,
		0.0, -0.49 * WorldBuilder.CHUNK_SIZE)), Vector2i.ZERO,
		"positions near the origin map to the center chunk")
	assert_eq(WorldBuilder.world_to_chunk(Vector3(0.51 * WorldBuilder.CHUNK_SIZE,
		0.0, -0.51 * WorldBuilder.CHUNK_SIZE)), Vector2i(1, -1),
		"positions beyond half a chunk map to their nearest chunk centers")


func test_street_lines_and_road_waypoints_use_the_chunk_grid() -> void:
	var expected_lines: Array[float] = [-250.0, 0.0, 250.0]
	assert_eq(WorldGridGeometryHelperScript.street_lines(WorldBuilder, -250.0, 250.0),
		expected_lines, "the interval includes both endpoint street lines")
	assert_eq(WorldBuilder.street_lines(-250.0, 250.0), expected_lines,
		"the public street-lines facade delegates to the grid helper")
	assert_eq(WorldBuilder.street_lines(1.0, 249.0).size(), 0,
		"there is no chunk street line strictly inside the half-chunk interval")

	var helper_grid: Dictionary = WorldGridGeometryHelperScript.build_road_waypoints(WorldBuilder)
	var facade_grid: Dictionary = WorldBuilder.build_road_waypoints()
	assert_eq(facade_grid, helper_grid,
		"the road-waypoint facade and helper return the same axes")
	var vertical: Array = helper_grid["vertical"]
	var horizontal: Array = helper_grid["horizontal"]
	assert_eq(vertical.size(), WorldBuilder.GRID_DIM + 1,
		"the vertical grid includes both world edges")
	assert_eq(horizontal.size(), vertical.size(),
		"both road axes cover the same grid")
	assert_eq(horizontal, vertical,
		"north-south and west-east grid coordinates match")
	assert_almost_eq(float(vertical[0]), -WorldBuilder.WORLD_HALF, 0.001,
		"the first road line is the western/southern world edge")
	assert_almost_eq(float(vertical[-1]), WorldBuilder.WORLD_HALF, 0.001,
		"the last road line is the eastern/northern world edge")
	for i: int in range(1, vertical.size()):
		assert_almost_eq(float(vertical[i]) - float(vertical[i - 1]),
			WorldBuilder.CHUNK_SIZE, 0.001,
			"road-line spacing at index %d matches the chunk size" % i)
