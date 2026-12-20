extends GutTest
## Regression coverage for the WorldBuilder parcel-result cache.


const WorldParcelCacheHelperScript := preload(
	"res://scripts/world/world_parcel_cache_helper.gd")


class ParcelBuildProbe:
	extends RefCounted

	var build_count: int = 0

	func _build_parcels(cx: int, cy: int) -> Array[Dictionary]:
		build_count += 1
		var parcels: Array[Dictionary] = []
		parcels.append({"chunk": Vector2i(cx, cy), "build": build_count})
		return parcels


func before_each() -> void:
	WorldBuilder.clear_reserved()


func after_each() -> void:
	WorldBuilder.clear_reserved()


func test_helper_caches_by_chunk_and_invalidation_rebuilds() -> void:
	var cache := WorldParcelCacheHelperScript.new()
	var probe := ParcelBuildProbe.new()

	var first: Array[Dictionary] = cache.get_parcels(probe, 4, 4)
	assert_eq(probe.build_count, 1, "the first parcel lookup invokes the builder")
	var cached: Array[Dictionary] = cache.get_parcels(probe, 4, 4)
	assert_same(cached, first, "a cache hit returns the same parcel array instance")
	assert_eq(probe.build_count, 1, "a cache hit does not rebuild the chunk")

	var neighboring: Array[Dictionary] = cache.get_parcels(probe, 4, 5)
	assert_eq(probe.build_count, 2, "a different chunk gets an independent cache entry")
	assert_eq(neighboring[0]["chunk"], Vector2i(4, 5),
		"each cache key keeps its requested chunk coordinates")

	cache.invalidate()
	var rebuilt: Array[Dictionary] = cache.get_parcels(probe, 4, 4)
	assert_eq(probe.build_count, 3, "invalidation forces parcel generation again")
	assert_eq(rebuilt[0]["build"], 3,
		"the rebuilt entry contains fresh generation output")


func test_world_builder_facade_keeps_cache_and_reservation_invalidation() -> void:
	var baseline: Array[Dictionary] = WorldBuilder.get_parcels(4, 4)
	assert_eq(baseline.size(), 9, "the reference chunk keeps its deterministic parcel count")
	assert_same(WorldBuilder.get_parcels(4, 4), baseline,
		"the public facade returns the cached parcel array")

	WorldBuilder.reserve_area(1000.0, 1000.0, 125.0, 125.0, 0.0)
	assert_eq(WorldBuilder.get_parcels(4, 4).size(), 0,
		"a new reservation invalidates the facade cache before lookup")
	WorldBuilder.clear_reserved()
	assert_eq(WorldBuilder.get_parcels(4, 4), baseline,
		"clearing reservations restores the deterministic facade result")
