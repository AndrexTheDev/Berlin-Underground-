extends GutTest
## Focused regression coverage for WorldBuilder's delegated street queries.


const WorldSidewalkTargetHelperScript := preload(
	"res://scripts/world/world_sidewalk_target_helper.gd")
const WorldStreetTargetHelperScript := preload(
	"res://scripts/world/world_street_target_helper.gd")


func test_nearest_street_point_facade_avoids_zero_distance() -> void:
	# Punkt exakt auf einer Strassenmitte: ein Wanderziel darf nicht am Actor kleben.
	var on_street := Vector3(0.0, 0.0, 40.0)
	var snapped: Vector3 = WorldBuilder.nearest_street_point(on_street)
	var direct_point: Vector3 = WorldStreetTargetHelperScript.nearest_street_point(
		WorldBuilder, on_street)
	var planar: float = Vector2(snapped.x - on_street.x, snapped.z - on_street.z).length()
	assert_eq(snapped, direct_point,
		"die Navigations-Fassade liefert den direkten Strassenpunkt-Helper")
	assert_gt(planar, 0.5, "Strassenpunkt-Fassade waehlt ein entferntes Ziel")


func test_nearest_street_point_helper_matches_navigation_facade() -> void:
	var positions: Array[Vector3] = [
		Vector3(0.0, 0.0, 40.0),
		Vector3(40.0, 0.0, 0.0),
		Vector3(-80.0, 0.0, 120.0),
	]
	var offsets: Array[float] = [0.0, 21.0, -13.0]
	for index in positions.size():
		var position: Vector3 = positions[index]
		var offset: float = offsets[index]
		var facade_point: Vector3 = WorldBuilder.nearest_street_point(position, offset)
		var direct_point: Vector3 = WorldStreetTargetHelperScript.nearest_street_point(
			WorldBuilder, position, offset)
		assert_eq(facade_point, direct_point,
			"projection output stays identical at sample %d" % index)


func test_street_point_facade_respects_requested_direction() -> void:
	var here := Vector3(0.0, 0.0, 40.0)
	var direction := Vector3(0.0, 0.0, -1.0)
	var target: Vector3 = WorldBuilder.street_point_near(here, 10.0, 10.0, direction)
	var direct_target: Vector3 = WorldStreetTargetHelperScript.street_point_near(
		WorldBuilder, here, 10.0, 10.0, direction)
	assert_eq(target, direct_target,
		"die Navigations-Fassade liefert den direkten Strassenziel-Helperpunkt")
	assert_lt(target.z, here.z, "die Navigations-Fassade haelt Richtung -Z ein")
	assert_true(WorldBuilder.is_street(target.x, target.z),
		"das Ziel bleibt auf dem gebauten Strassennetz")


func test_seeded_street_target_helper_matches_navigation_facade() -> void:
	var start := Vector3(12.0, 0.0, 26.0)
	var facade_rng := RandomNumberGenerator.new()
	var direct_rng := RandomNumberGenerator.new()
	facade_rng.seed = 31415926
	direct_rng.seed = 31415926
	for index in 12:
		var facade_point: Vector3 = WorldBuilder.street_point_near(
			start, 6.0, 16.0, Vector3.ZERO, facade_rng)
		var direct_point: Vector3 = WorldStreetTargetHelperScript.street_point_near(
			WorldBuilder, start, 6.0, 16.0, Vector3.ZERO, direct_rng)
		assert_eq(facade_point, direct_point,
			"seeded street output stays identical at sample %d" % index)


func test_sidewalk_facade_returns_walkable_ground_point() -> void:
	var street: StreetGrid.Street = WorldBuilder._nearest_street(12.0, 26.0)
	assert_not_null(street, "die Strassen-Fassade findet eine Achse")
	if street == null:
		return
	assert_gt(street.width, 0.0, "gefundenes Strassenobjekt hat eine Breite")
	var start := Vector3(12.0, 0.0, 26.0)
	var point: Vector3 = WorldBuilder.sidewalk_point_near(start, 1, null)
	var direct_point: Vector3 = WorldSidewalkTargetHelperScript.sidewalk_point_near(
		WorldBuilder, start, 1, null)
	assert_eq(point, direct_point,
		"die WorldBuilder-Fassade liefert den direkten Gehweg-Helperpunkt")
	assert_true(WorldBuilder.is_sidewalk(point.x, point.z), "Punkt liegt auf dem Gehweg")
	assert_almost_eq(point.y, WorldBuilder.ground_height(point.x, point.z), 0.0001,
		"Gehwegpunkt liegt auf der realen Bodenhoehe")
	assert_almost_eq(point.y, WorldBuilder.SIDEWALK_Y, 0.001,
		"Gehweg bleibt auf seiner Hoehe von 18 cm")


func test_seeded_sidewalk_target_helper_matches_navigation_facade() -> void:
	var start := Vector3(12.0, 0.0, 26.0)
	var facade_rng := RandomNumberGenerator.new()
	var direct_rng := RandomNumberGenerator.new()
	facade_rng.seed = 8675309
	direct_rng.seed = 8675309
	for index in 12:
		var facade_point: Vector3 = WorldBuilder.sidewalk_point_near(start, 0, facade_rng)
		var direct_point: Vector3 = WorldSidewalkTargetHelperScript.sidewalk_point_near(
			WorldBuilder, start, 0, direct_rng)
		assert_eq(facade_point, direct_point,
			"seeded sidewalk output stays identical at sample %d" % index)
