extends GutTest
## Regression coverage for WorldBuilder's stable layout-constant facade.


const WorldLayoutConfigScript := preload(
	"res://scripts/world/world_layout_config.gd")


func test_world_builder_constants_remain_config_aliases() -> void:
	assert_eq(WorldBuilder.CHUNK_SIZE, WorldLayoutConfigScript.CHUNK_SIZE)
	assert_eq(WorldBuilder.GRID_DIM, WorldLayoutConfigScript.GRID_DIM)
	assert_eq(WorldBuilder.WORLD_HALF, WorldLayoutConfigScript.WORLD_HALF)
	assert_eq(WorldBuilder.STREET_WIDTH, WorldLayoutConfigScript.STREET_WIDTH)
	assert_eq(WorldBuilder.SIDEWALK_WIDTH, WorldLayoutConfigScript.SIDEWALK_WIDTH)
	assert_eq(WorldBuilder.SIDEWALK_Y, WorldLayoutConfigScript.SIDEWALK_Y)
	assert_eq(WorldBuilder.STREET_OFFSET_DEFAULT,
		WorldLayoutConfigScript.STREET_OFFSET_DEFAULT)
	assert_eq(WorldBuilder.PARCEL_GAP, WorldLayoutConfigScript.PARCEL_GAP)
	assert_eq(WorldBuilder.LANE_OFFSET, WorldLayoutConfigScript.LANE_OFFSET)
	assert_eq(WorldBuilder.PLAZA_CENTER, WorldLayoutConfigScript.PLAZA_CENTER)
	assert_eq(WorldBuilder.PLAZA_RADIUS, WorldLayoutConfigScript.PLAZA_RADIUS)
	assert_eq(WorldBuilder.SKYLINE_SEED, WorldLayoutConfigScript.SKYLINE_SEED)
	assert_eq(WorldBuilder.SIDE_STREET_WIDTH,
		WorldLayoutConfigScript.SIDE_STREET_WIDTH)
	assert_eq(WorldBuilder.LOTS_PER_AXIS, WorldLayoutConfigScript.LOTS_PER_AXIS)
	assert_eq(WorldBuilder.SIDE_STREET_LIFT, WorldLayoutConfigScript.SIDE_STREET_LIFT)
	assert_eq(WorldBuilder.WATER_Y, WorldLayoutConfigScript.WATER_Y)
	assert_eq(WorldBuilder.BRIDGE_Y, WorldLayoutConfigScript.BRIDGE_Y)
	assert_eq(WorldBuilder.BRIDGE_DECK_OVERHANG,
		WorldLayoutConfigScript.BRIDGE_DECK_OVERHANG)
	assert_eq(WorldBuilder.BRIDGE_DECK_EXTRA,
		WorldLayoutConfigScript.BRIDGE_DECK_EXTRA)


func test_compatibility_accessors_and_world_extent_keep_their_values() -> void:
	assert_eq(WorldBuilder.CHUNK_SIZE, 250.0,
		"the established Berlin chunk side stays 250 m")
	assert_eq(WorldBuilder.GRID_DIM, 174,
		"the compatibility grid dimension stays unchanged")
	assert_eq(WorldBuilder.WORLD_HALF, 21750.0,
		"the square compatibility extent stays centered at the origin")
	assert_eq(WorldBuilder.WORLD_HALF,
		WorldBuilder.CHUNK_SIZE * float(WorldBuilder.GRID_DIM) * 0.5,
		"world extents still derive from chunk size and dimension")
	assert_eq(WorldBuilder.get_chunk_size(), WorldBuilder.CHUNK_SIZE,
		"the existing method accessor agrees with the public constant")
	assert_eq(WorldBuilder.get_grid_dim(), WorldBuilder.GRID_DIM,
		"the existing dimension accessor agrees with the public constant")
