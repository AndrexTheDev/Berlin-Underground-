extends GutTest
## Regression coverage for WorldBuilder street and ground-surface queries.


const WorldSurfaceQueryHelperScript := preload(
	"res://scripts/world/world_surface_query_helper.gd")


func test_street_axis_and_point_queries_match_the_worldbuilder_facades() -> void:
	assert_same(WorldSurfaceQueryHelperScript.streets(), WorldBuilder.streets(),
		"street segments stay shared through the public facade")
	assert_eq(WorldBuilder.major_streets().size(), StreetGrid.majors().size(),
		"the cached major-road set preserves all StreetGrid axes")
	assert_gt(WorldBuilder.streets().size(), WorldBuilder.major_streets().size(),
		"the full road set includes minor streets")
	assert_same(WorldBuilder.streets(), WorldBuilder.streets(),
		"the facade returns the cached street array")
	assert_same(WorldSurfaceQueryHelperScript.major_streets(), WorldBuilder.major_streets(),
		"major axes stay shared through the public facade")
	var major := Vector2(1200.0, -2400.0)
	var minor := Vector2(110.0, 15000.0)
	var sidewalk := Vector2(1200.0, -2385.5)
	for point: Vector2 in [major, minor, sidewalk, Vector2(1300.0, -2000.0)]:
		assert_eq(WorldSurfaceQueryHelperScript.is_street(
			point.x, point.y), WorldBuilder.is_street(point.x, point.y),
			"street classification facade matches at %s" % point)
		assert_eq(WorldSurfaceQueryHelperScript.is_inner_street(
			point.x, point.y), WorldBuilder.is_inner_street(point.x, point.y),
			"minor-street classification facade matches at %s" % point)
		assert_eq(WorldSurfaceQueryHelperScript.is_sidewalk(
			WorldBuilder, point.x, point.y), WorldBuilder.is_sidewalk(point.x, point.y),
			"sidewalk classification facade matches at %s" % point)

	assert_almost_eq(WorldBuilder.street_distance_x(113.0), 3.0, 0.001,
		"distance to the 110-m north-south axis stays exact")
	assert_almost_eq(WorldSurfaceQueryHelperScript.street_distance_x(113.0),
		WorldBuilder.street_distance_x(113.0), 0.001,
		"north-south distance facade delegates to the helper")
	assert_almost_eq(WorldBuilder.street_distance_z(113.0), 3.0, 0.001,
		"distance to the 110-m east-west axis stays exact")
	assert_almost_eq(WorldSurfaceQueryHelperScript.street_distance_z(113.0),
		WorldBuilder.street_distance_z(113.0), 0.001,
		"east-west distance facade delegates to the helper")
	assert_true(WorldBuilder.is_street_x(113.0), "a point on the minor-road width is on its X axis")
	assert_eq(WorldSurfaceQueryHelperScript.is_street_x(113.0),
		WorldBuilder.is_street_x(113.0), "north-south axis facade delegates to the helper")
	assert_true(WorldBuilder.is_street_z(113.0), "a point on the minor-road width is on its Z axis")
	assert_eq(WorldSurfaceQueryHelperScript.is_street_z(113.0),
		WorldBuilder.is_street_z(113.0), "east-west axis facade delegates to the helper")
	assert_true(WorldBuilder.is_street(minor.x, minor.y), "the minor-road fixture is on a street")
	assert_true(WorldBuilder.is_inner_street(minor.x, minor.y), "the fixture is a minor street")
	assert_true(WorldBuilder.is_street(major.x, major.y), "the major-road fixture is on a street")
	assert_false(WorldBuilder.is_inner_street(major.x, major.y), "a major road is not a minor street")
	assert_true(WorldBuilder.is_sidewalk(sidewalk.x, sidewalk.y), "the fixture is the Karl-Marx-Allee sidewalk")
	assert_false(WorldBuilder.is_sidewalk(major.x, major.y), "the carriageway is not a sidewalk")


func test_plaza_query_keeps_its_center_and_exclusive_radius() -> void:
	assert_true(WorldBuilder.is_plaza(0.0, 0.0), "Alexanderplatz is inside the plaza")
	assert_eq(WorldSurfaceQueryHelperScript.is_plaza(WorldBuilder, 0.0, 0.0),
		WorldBuilder.is_plaza(0.0, 0.0), "plaza facade delegates to the helper")
	assert_false(WorldBuilder.is_plaza(WorldBuilder.PLAZA_CENTER.x + WorldBuilder.PLAZA_RADIUS,
		WorldBuilder.PLAZA_CENTER.z), "the existing radius boundary remains exclusive")
	assert_eq(WorldSurfaceQueryHelperScript.is_plaza(
		WorldBuilder, WorldBuilder.PLAZA_CENTER.x + WorldBuilder.PLAZA_RADIUS,
		WorldBuilder.PLAZA_CENTER.z),
		WorldBuilder.is_plaza(WorldBuilder.PLAZA_CENTER.x + WorldBuilder.PLAZA_RADIUS,
			WorldBuilder.PLAZA_CENTER.z), "plaza radius facade preserves its boundary")


func test_ground_height_matches_river_bridge_major_minor_and_sidewalk_surfaces() -> void:
	var river_x := -120.0
	var river_z: float = WorldBuilder.river_center_z(river_x)
	assert_true(WorldBuilder.is_river(river_x, river_z), "water fixture is on the Spree")
	assert_false(WorldBuilder.is_on_bridge(river_x, river_z), "water fixture is not on a bridge")
	assert_almost_eq(WorldBuilder.ground_height(river_x, river_z), WorldBuilder.WATER_Y, 0.001,
		"river ground query returns the water surface")
	assert_eq(WorldSurfaceQueryHelperScript.ground_height(WorldBuilder, river_x, river_z),
		WorldBuilder.ground_height(river_x, river_z), "water height facade delegates to the helper")

	var bridge_x := -150.0
	var bridge_z: float = WorldBuilder.river_center_z(bridge_x)
	assert_true(WorldBuilder.is_on_bridge(bridge_x, bridge_z), "bridge fixture is over a bridge deck")
	assert_almost_eq(WorldBuilder.ground_height(bridge_x, bridge_z), WorldBuilder.BRIDGE_Y, 0.001,
		"bridge ground query returns the deck height")
	assert_eq(WorldSurfaceQueryHelperScript.ground_height(WorldBuilder, bridge_x, bridge_z),
		WorldBuilder.ground_height(bridge_x, bridge_z), "bridge height facade delegates to the helper")

	for point: Vector2 in [Vector2(1200.0, -2400.0), Vector2(1200.0, -2385.5),
			Vector2(110.0, 15000.0)]:
		assert_eq(WorldSurfaceQueryHelperScript.ground_height(
			WorldBuilder, point.x, point.y), WorldBuilder.ground_height(point.x, point.y),
			"road-surface height facade matches at %s" % point)
	assert_almost_eq(WorldBuilder.ground_height(1200.0, -2400.0), 0.0, 0.001,
		"major carriageway stays at grade")
	assert_almost_eq(WorldBuilder.ground_height(1200.0, -2385.5), WorldBuilder.SIDEWALK_Y, 0.001,
		"sidewalk keeps its 18-cm lift")
	assert_almost_eq(WorldBuilder.ground_height(110.0, 15000.0), WorldBuilder.SIDE_STREET_LIFT, 0.001,
		"minor street keeps its 2-cm paving lift")
