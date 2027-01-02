extends GutTest
## Focused regression coverage for the extracted Spree and bridge geometry.


const WorldWaterwayHelperScript := preload("res://scripts/world/world_waterway_helper.gd")
const WorldBridgeDeckBuilderScript := preload("res://scripts/world/world_bridge_deck_builder.gd")


func test_river_facades_keep_the_geo_source_of_truth() -> void:
	assert_almost_eq(WorldWaterwayHelperScript.river_width(), BerlinGeo.SPREE_WIDTH, 0.0001,
		"the helper river width remains sourced from BerlinGeo")
	assert_almost_eq(WorldBuilder.river_width(), WorldWaterwayHelperScript.river_width(), 0.0001,
		"the WorldBuilder width facade stays compatible")

	var river_samples: Array[float] = [-3400.0, -160.0, 0.0, 2210.0]
	for x: float in river_samples:
		var expected_z: float = BerlinGeo.spree_z_at_x(x)
		assert_almost_eq(WorldWaterwayHelperScript.river_center_z(x), expected_z, 0.0001,
			"the helper keeps BerlinGeo's river center at x=%.0f" % x)
		assert_almost_eq(WorldBuilder.river_center_z(x), expected_z, 0.0001,
			"the WorldBuilder center facade stays compatible at x=%.0f" % x)
		assert_eq(WorldWaterwayHelperScript.is_river(x, expected_z),
			WorldBuilder.is_river(x, expected_z),
			"the helper and WorldBuilder classify the same river point at x=%.0f" % x)
		assert_eq(WorldBridgeDeckBuilderScript.is_river(x, expected_z),
			WorldWaterwayHelperScript.is_river(x, expected_z),
			"the bridge builder keeps the helper's Spree containment")
		assert_true(WorldBuilder.is_river(x, expected_z),
			"BerlinGeo's sampled center remains inside the river at x=%.0f" % x)


func test_bridge_facades_keep_deck_geometry_and_river_classification() -> void:
	var expected_half_width: float = (
		WorldBuilder.STREET_WIDTH * 0.5
		+ WorldBuilder.SIDEWALK_WIDTH * 0.5
		+ WorldBuilder.BRIDGE_DECK_EXTRA)
	assert_almost_eq(WorldWaterwayHelperScript.bridge_half_width(WorldBuilder),
		expected_half_width, 0.0001, "bridge deck width still derives from WorldBuilder dimensions")
	assert_almost_eq(WorldBuilder.bridge_half_width(), expected_half_width, 0.0001,
		"the WorldBuilder bridge-width facade stays compatible")

	var bridge_x: float = -160.0
	var bridge_z: float = WorldBuilder.river_center_z(bridge_x)
	var area := Rect2(bridge_x - 4.0, bridge_z - 4.0, 8.0, 8.0)
	var helper_decks: Array[Rect2] = WorldWaterwayHelperScript.bridge_decks(
		WorldBuilder, area.position, area.size.x)
	var direct_decks: Array[Rect2] = WorldBridgeDeckBuilderScript.build_decks(
		WorldBuilder, area.position, area.size.x, expected_half_width)
	var facade_decks: Array[Rect2] = WorldBuilder.bridge_decks(area.position, area.size.x)
	assert_gt(helper_decks.size(), 0, "the known main-street crossing still yields a deck")
	assert_eq(helper_decks, direct_decks,
		"the waterway helper delegates the unchanged clipped geometry to the builder")
	assert_eq(facade_decks, direct_decks,
		"the WorldBuilder facade returns the direct bridge-builder geometry")
	assert_eq(facade_decks.size(), helper_decks.size(),
		"the bridge_decks facade returns the helper's deck count")
	for index in mini(facade_decks.size(), helper_decks.size()):
		assert_eq(facade_decks[index], helper_decks[index],
			"the bridge_decks facade preserves each clipped rectangle")

	assert_true(WorldBuilder.is_river(bridge_x, bridge_z), "the crossing is over the Spree")
	assert_true(WorldWaterwayHelperScript._is_on_bridge_river(WorldBuilder, bridge_x, bridge_z),
		"the helper's deck query recognizes the known crossing")
	assert_true(WorldBuilder._is_on_bridge_river(bridge_x, bridge_z),
		"the private WorldBuilder compatibility facade stays available")
	assert_true(WorldWaterwayHelperScript.is_on_bridge(WorldBuilder, bridge_x, bridge_z),
		"the helper combines river and deck geometry")
	assert_true(WorldBuilder.is_on_bridge(bridge_x, bridge_z),
		"the public WorldBuilder bridge facade stays compatible")
	assert_false(WorldWaterwayHelperScript.is_river_only(WorldBuilder, bridge_x, bridge_z),
		"a bridge over the river is not classified as water-only")
	assert_false(WorldBuilder.is_river_only(bridge_x, bridge_z),
		"the WorldBuilder water-only facade preserves bridge precedence")

	var open_river_x: float = -120.0
	var open_river_z: float = WorldBuilder.river_center_z(open_river_x)
	assert_true(WorldWaterwayHelperScript.is_river_only(WorldBuilder, open_river_x, open_river_z),
		"an uncovered section of the river remains water-only")
	assert_true(WorldBuilder.is_river_only(open_river_x, open_river_z),
		"the WorldBuilder water-only facade stays compatible off bridges")
