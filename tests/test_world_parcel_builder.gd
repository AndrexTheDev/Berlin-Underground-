extends GutTest
## Focused regression coverage for the extracted deterministic parcel builder.


func test_parcel_builder_facade_matches_cached_generation() -> void:
	# The cached API and the legacy _build_parcels() facade must expose the same
	# complete layout, not just the same number of lots.
	var cached: Array[Dictionary] = WorldBuilder.get_parcels(4, 4)
	var rebuilt: Array[Dictionary] = WorldBuilder._build_parcels(4, 4)
	assert_eq(cached.size(), 9, "the reference chunk keeps its Python-bake checksum")
	assert_eq(rebuilt.size(), cached.size(), "direct regeneration keeps the cached parcel count")
	if rebuilt.size() != cached.size():
		return
	for i in cached.size():
		var expected: Dictionary = cached[i]
		var actual: Dictionary = rebuilt[i]
		var expected_center: Vector3 = expected["center"]
		var actual_center: Vector3 = actual["center"]
		var expected_size: Vector2 = expected["size"]
		var actual_size: Vector2 = actual["size"]
		assert_almost_eq(actual_center.x, expected_center.x, 0.0001)
		assert_almost_eq(actual_center.z, expected_center.z, 0.0001)
		assert_almost_eq(actual_size.x, expected_size.x, 0.0001)
		assert_almost_eq(actual_size.y, expected_size.y, 0.0001)
		assert_eq(actual["style"], expected["style"])
		assert_eq(actual["floors"], expected["floors"])
		assert_almost_eq(float(actual["height"]), float(expected["height"]), 0.0001)
		assert_eq(float(actual["yaw"]), float(expected["yaw"]))


func test_style_and_floor_facades_preserve_supported_ranges() -> void:
	var style_rng := RandomNumberGenerator.new()
	style_rng.seed = 0xB01D
	var style: StringName = WorldBuilder._pick_style(style_rng, 0.0, 0.0)
	assert_true(style in [&"klinker", &"altbau", &"beton"],
		"inner-city style selection does not invent another style")

	for fixture: Dictionary in [
		{"style": &"altbau", "minimum": 4, "maximum": 6},
		{"style": &"klinker", "minimum": 3, "maximum": 5},
		{"style": &"plattenbau", "minimum": 8, "maximum": 14},
		{"style": &"beton", "minimum": 3, "maximum": 7},
	]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 0xF100 + int(fixture["minimum"])
		var fixture_style: StringName = fixture["style"]
		var floors: int = WorldBuilder._floors_for(fixture_style, rng)
		assert_between(floors, int(fixture["minimum"]), int(fixture["maximum"]),
			"floor count stays valid for %s" % fixture_style)
