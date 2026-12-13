extends GutTest
## Focused regression coverage for WorldBuilder's delegated street queries.


func test_nearest_street_point_facade_avoids_zero_distance() -> void:
	# Punkt exakt auf einer Strassenmitte: ein Wanderziel darf nicht am Actor kleben.
	var on_street := Vector3(0.0, 0.0, 40.0)
	var snapped: Vector3 = WorldBuilder.nearest_street_point(on_street)
	var planar: float = Vector2(snapped.x - on_street.x, snapped.z - on_street.z).length()
	assert_gt(planar, 0.5, "Strassenpunkt-Fassade waehlt ein entferntes Ziel")


func test_street_point_facade_respects_requested_direction() -> void:
	var here := Vector3(0.0, 0.0, 40.0)
	var target: Vector3 = WorldBuilder.street_point_near(
		here, 10.0, 10.0, Vector3(0.0, 0.0, -1.0))
	assert_lt(target.z, here.z, "die Navigations-Fassade haelt Richtung -Z ein")
	assert_true(WorldBuilder.is_street(target.x, target.z),
		"das Ziel bleibt auf dem gebauten Strassennetz")


func test_sidewalk_facade_returns_walkable_ground_point() -> void:
	var street: StreetGrid.Street = WorldBuilder._nearest_street(12.0, 26.0)
	assert_not_null(street, "die Strassen-Fassade findet eine Achse")
	if street == null:
		return
	assert_gt(street.width, 0.0, "gefundenes Strassenobjekt hat eine Breite")
	var point: Vector3 = WorldBuilder.sidewalk_point_near(
		Vector3(12.0, 0.0, 26.0), 1, null)
	assert_true(WorldBuilder.is_sidewalk(point.x, point.z), "Punkt liegt auf dem Gehweg")
	assert_almost_eq(point.y, WorldBuilder.ground_height(point.x, point.z), 0.0001,
		"Gehwegpunkt liegt auf der realen Bodenhoehe")
	assert_almost_eq(point.y, WorldBuilder.SIDEWALK_Y, 0.001,
		"Gehweg bleibt auf seiner Hoehe von 18 cm")
