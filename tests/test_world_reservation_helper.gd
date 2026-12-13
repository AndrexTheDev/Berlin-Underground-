extends GutTest
## Focused regression coverage for WorldBuilder's shared reservation state.


const WorldReservationHelperScript := preload(
	"res://scripts/world/world_reservation_helper.gd")


func before_each() -> void:
	WorldBuilder.clear_reserved()


func after_each() -> void:
	WorldBuilder.clear_reserved()


func test_reserved_area_helpers_keep_margin_and_rectangle_queries() -> void:
	WorldBuilder.reserve_area(100.0, 200.0, 10.0, 20.0)
	assert_eq(WorldReservationHelperScript.reserved_count(), 1,
		"the helper stores the WorldBuilder reservation")
	assert_eq(WorldBuilder.reserved_count(), 1,
		"the public facade reports the helper's reservation")

	for point: Vector2 in [Vector2(100.0, 200.0), Vector2(111.0, 200.0),
			Vector2(113.0, 200.0), Vector2(100.0, 223.0)]:
		assert_eq(WorldReservationHelperScript.is_reserved(point.x, point.y),
			WorldBuilder.is_reserved(point.x, point.y),
			"the helper and facade agree at %s" % point)
	assert_true(WorldBuilder.is_reserved(100.0, 200.0), "the reservation contains its center")
	assert_true(WorldBuilder.is_reserved(111.0, 200.0), "the default margin extends the reservation")
	assert_false(WorldBuilder.is_reserved(113.0, 200.0), "points beyond the margin remain free")

	assert_true(WorldReservationHelperScript.is_reserved_rect(100.0, 200.0, 1.0, 1.0),
		"the helper detects an overlapping building rectangle")
	assert_eq(WorldReservationHelperScript.is_reserved_rect(100.0, 200.0, 1.0, 1.0),
		WorldBuilder.is_reserved_rect(100.0, 200.0, 1.0, 1.0),
		"the rectangle-query facade delegates without changing the result")
	assert_false(WorldBuilder.is_reserved_rect(120.0, 200.0, 1.0, 1.0),
		"a separated building rectangle does not overlap the reservation")


func test_club_footprints_preserve_maximum_intersection_height() -> void:
	WorldBuilder.mark_club_footprint(100.0, 100.0, 20.0, 16.0, 12.0)
	WorldReservationHelperScript.mark_club_footprint(109.0, 100.0, 20.0, 16.0, 18.0)
	assert_eq(WorldReservationHelperScript.club_footprint_count(), 2,
		"both facade and helper registrations share the same footprint list")
	assert_eq(WorldBuilder.club_footprint_count(), 2,
		"the WorldBuilder count facade preserves the registered footprints")

	var overlap_limit: float = WorldReservationHelperScript.club_height_limit(
		104.0, 100.0, 2.0, 1.0)
	assert_eq(overlap_limit, 18.0,
		"overlapping club footprints use the highest registered roof limit")
	assert_eq(WorldBuilder.club_height_limit(104.0, 100.0, 2.0, 1.0), overlap_limit,
		"the WorldBuilder height facade preserves the helper result")
	assert_eq(WorldBuilder.club_height_limit(200.0, 200.0, 1.0, 1.0), -1.0,
		"a rectangle outside all clubs has no height cap")

	WorldBuilder.clear_club_footprints()
	assert_eq(WorldReservationHelperScript.club_footprint_count(), 0,
		"clearing through the facade empties the helper registry")
	assert_eq(WorldBuilder.club_height_limit(104.0, 100.0, 2.0, 1.0), -1.0,
		"cleared club footprints no longer cap a building")


func test_reservation_clear_invalidates_parcels_and_resets_both_registries() -> void:
	var baseline: Array[Dictionary] = WorldBuilder.get_parcels(4, 4)
	assert_eq(baseline.size(), 9, "the reference chunk preserves its deterministic parcel count")
	if baseline.is_empty():
		return

	WorldBuilder.reserve_area(1000.0, 1000.0, 125.0, 125.0, 0.0)
	WorldBuilder.mark_club_footprint(1000.0, 1000.0, 30.0, 26.0, 12.0)
	assert_true(WorldBuilder.is_reserved(1000.0, 1000.0), "the chunk-sized reservation is active")
	assert_eq(WorldBuilder.get_parcels(4, 4).size(), 0,
		"adding a reservation invalidates cached parcels before the next lookup")

	WorldBuilder.clear_reserved()
	assert_eq(WorldReservationHelperScript.reserved_count(), 0,
		"clear_reserved empties the shared reservation list")
	assert_eq(WorldReservationHelperScript.club_footprint_count(), 0,
		"clear_reserved also empties the shared club-footprint list")
	assert_eq(WorldBuilder.get_parcels(4, 4), baseline,
		"clearing reservations restores the same deterministic parcel layout")
