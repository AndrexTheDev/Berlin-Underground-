extends GutTest
## Focused regression coverage for WorldBuilder park-data queries.


const WorldParkQueryHelperScript := preload("res://scripts/world/world_park_query_helper.gd")


func _rect_for_id(rects: Array, park_id: String) -> Dictionary:
	for rect: Dictionary in rects:
		if String(rect.get("id", "")) == park_id:
			return rect
	return {}


func test_park_rectangles_match_official_outlines_and_cached_facade() -> void:
	var file := FileAccess.open(WorldBuilder.PARKS_PATH, FileAccess.READ)
	assert_not_null(file, "data/parks.json exists")
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	assert_true(parsed is Dictionary, "park source parses as an object")
	if not parsed is Dictionary:
		return
	var source_parks: Array = (parsed as Dictionary).get("parks", [])
	var outline_count: int = 0
	for entry: Variant in source_parks:
		if not (entry as Dictionary).get("outline", []).is_empty():
			outline_count += 1
	var facade_rects: Array = WorldBuilder.park_rects()
	var helper_rects: Array = WorldParkQueryHelperScript.park_rects(WorldBuilder.PARKS_PATH)
	assert_eq(facade_rects.size(), outline_count,
		"one rectangle is cached for each non-empty park outline")
	assert_eq(helper_rects.size(), facade_rects.size(),
		"the public cache facade exposes the helper's complete park list")

	for index in mini(facade_rects.size(), helper_rects.size()):
		assert_eq(helper_rects[index], facade_rects[index],
			"the helper and WorldBuilder facade preserve cached park order/data")

	for entry: Variant in source_parks:
		var park: Dictionary = entry
		var outline: Array = park.get("outline", [])
		if outline.is_empty():
			continue
		var min_x: float = INF
		var max_x: float = -INF
		var min_z: float = INF
		var max_z: float = -INF
		for point: Variant in outline:
			var xy: Array = point
			min_x = minf(min_x, float(xy[0]))
			max_x = maxf(max_x, float(xy[0]))
			min_z = minf(min_z, float(xy[1]))
			max_z = maxf(max_z, float(xy[1]))
		var park_id: String = String(park.get("id", ""))
		var actual: Dictionary = _rect_for_id(facade_rects, park_id)
		assert_false(actual.is_empty(), "the park rectangle exists for %s" % park_id)
		if actual.is_empty():
			continue
		assert_almost_eq(float(actual["cx"]), (min_x + max_x) * 0.5, 0.0001,
			"%s rectangle center x comes from its outline" % park_id)
		assert_almost_eq(float(actual["cz"]), (min_z + max_z) * 0.5, 0.0001,
			"%s rectangle center z comes from its outline" % park_id)
		assert_almost_eq(float(actual["sx"]), max_x - min_x, 0.0001,
			"%s rectangle width comes from its outline" % park_id)
		assert_almost_eq(float(actual["sz"]), max_z - min_z, 0.0001,
			"%s rectangle depth comes from its outline" % park_id)


func test_park_point_and_chunk_facades_match_helper_queries() -> void:
	var rects: Array = WorldBuilder.park_rects()
	var tiergarten: Dictionary = _rect_for_id(rects, "tiergarten")
	assert_false(tiergarten.is_empty(), "the known Tiergarten bounding rectangle is loaded")
	if tiergarten.is_empty():
		return
	var center_x: float = float(tiergarten["cx"])
	var center_z: float = float(tiergarten["cz"])
	assert_true(WorldParkQueryHelperScript.is_park_at(
		WorldBuilder.PARKS_PATH, center_x, center_z), "the helper recognizes the park center")
	assert_true(WorldBuilder.is_park_at(center_x, center_z),
		"the WorldBuilder point-query facade recognizes the park center")
	assert_true(WorldBuilder.is_park_at(
		center_x - float(tiergarten["sx"]) * 0.5 + 0.25,
		center_z - float(tiergarten["sz"]) * 0.5 + 0.25),
		"a point just inside the park's minimum corner remains included")
	assert_false(WorldBuilder.is_park_at(30000.0, 30000.0),
		"a point far outside the parks is not classified as a park")

	var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(center_x, 0.0, center_z))
	assert_true(WorldParkQueryHelperScript.is_park(
		WorldBuilder, WorldBuilder.PARKS_PATH, coord.x, coord.y),
		"the helper checks the chunk midpoint against park bounds")
	assert_true(WorldBuilder.is_park(coord.x, coord.y),
		"the WorldBuilder chunk-query facade recognizes the Tiergarten chunk")
	assert_false(WorldBuilder.is_park(120, 120), "a remote chunk is not a park")
