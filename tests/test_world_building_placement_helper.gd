extends GutTest
## Focused regression coverage for WorldBuilder building-placement predicates.


const WorldBuildingPlacementHelperScript := preload(
	"res://scripts/world/world_building_placement_helper.gd")


func test_city_and_point_buildability_facades_preserve_known_zones() -> void:
	var samples: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(-4297.0, 782.0),
		Vector2(1522.0, 2785.0),
		Vector2(30000.0, 30000.0),
	]
	for point: Vector2 in samples:
		assert_eq(WorldBuildingPlacementHelperScript.is_outside_city(point.x, point.y),
			WorldBuilder.is_outside_city(point.x, point.y),
			"the city-boundary helper matches its WorldBuilder facade at %s" % point)
		assert_eq(WorldBuildingPlacementHelperScript.can_build_at(WorldBuilder, point.x, point.y),
			WorldBuilder.can_build_at(point.x, point.y),
			"the buildability helper matches its WorldBuilder facade at %s" % point)

	assert_false(WorldBuilder.is_outside_city(0.0, 0.0), "Alexanderplatz is inside Berlin")
	assert_true(WorldBuilder.is_outside_city(30000.0, 30000.0), "the remote point is outside Berlin")
	assert_false(WorldBuilder.can_build_at(0.0, 0.0), "the central plaza remains unbuildable")
	assert_true(WorldBuilder.is_park_at(-4297.0, 782.0), "the Tiergarten fixture is a park")
	assert_false(WorldBuilder.can_build_at(-4297.0, 782.0), "the Tiergarten remains unbuildable")
	assert_true(WorldBuilder.is_park_at(1522.0, 2785.0), "the Goerlitzer Park fixture is a park")
	assert_false(WorldBuilder.can_build_at(1522.0, 2785.0), "Goerlitzer Park remains unbuildable")


func test_footprint_facades_preserve_major_street_clearance() -> void:
	assert_true(WorldBuilder._crosses_major_street(1200.0, -2390.0, 4.0, 4.0),
		"a footprint across Karl-Marx-Allee is detected")
	assert_false(WorldBuilder._crosses_major_street(1200.0, -2375.0, 2.0, 2.0),
		"a footprint clear of Karl-Marx-Allee is not flagged")
	assert_eq(WorldBuildingPlacementHelperScript._crosses_major_street(
		WorldBuilder, 1200.0, -2390.0, 4.0, 4.0),
		WorldBuilder._crosses_major_street(1200.0, -2390.0, 4.0, 4.0),
		"the private street-crossing facade delegates without changing its result")

	var blocked_by_road: bool = WorldBuilder.footprint_is_free(1200.0, -2390.0, 10.0, 10.0)
	assert_false(blocked_by_road, "a building footprint cannot cover the major road")
	assert_eq(WorldBuildingPlacementHelperScript.footprint_is_free(
		WorldBuilder, 1200.0, -2390.0, 10.0, 10.0), blocked_by_road,
		"the footprint helper matches the WorldBuilder facade for a road crossing")

	var parcels: Array[Dictionary] = WorldBuilder.get_parcels(4, 4)
	assert_gt(parcels.size(), 0, "the reference chunk contains a baked-compatible parcel")
	if parcels.is_empty():
		return
	var parcel: Dictionary = parcels[0]
	var center: Vector3 = parcel["center"]
	var size: Vector2 = parcel["size"]
	var helper_free: bool = WorldBuildingPlacementHelperScript.footprint_is_free(
		WorldBuilder, center.x, center.z, size.x, size.y)
	assert_true(helper_free, "a generated parcel's building footprint remains clear")
	assert_eq(WorldBuilder.footprint_is_free(center.x, center.z, size.x, size.y), helper_free,
		"the footprint facade preserves the generated building's clearance")


func test_block_buildability_facade_matches_a_generated_building_block() -> void:
	var parcels: Array[Dictionary] = WorldBuilder.get_parcels(4, 4)
	assert_gt(parcels.size(), 0, "the reference chunk contains a generated building")
	if parcels.is_empty():
		return
	var center: Vector3 = parcels[0]["center"]
	var block_size: float = StreetGrid.BLOCK_SIZE
	var block_x: float = (floor(center.x / block_size) + 0.5) * block_size
	var block_z: float = (floor(center.z / block_size) + 0.5) * block_size
	var lot_size: float = block_size - StreetGrid.MINOR_WIDTH \
		- WorldBuilder.SIDEWALK_WIDTH * 2.0
	var helper_buildable: bool = WorldBuildingPlacementHelperScript._block_is_buildable(
		WorldBuilder, block_x, block_z, lot_size)
	assert_true(helper_buildable, "the block containing a generated building remains buildable")
	assert_eq(WorldBuilder._block_is_buildable(block_x, block_z, lot_size), helper_buildable,
		"the private block-buildability facade preserves the helper result")

	assert_false(WorldBuildingPlacementHelperScript._block_is_buildable(
		WorldBuilder, 30000.0, 30000.0, lot_size), "a block outside the city is rejected")
	assert_false(WorldBuilder._block_is_buildable(30000.0, 30000.0, lot_size),
		"the WorldBuilder facade also rejects a block outside the city")
