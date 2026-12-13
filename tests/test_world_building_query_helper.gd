extends GutTest
## Focused regression coverage for WorldBuilder building-footprint queries.


const TEST_CHUNKS: Array[Vector2i] = [
	Vector2i(4, 4), Vector2i(5, 5), Vector2i(6, 5), Vector2i(5, 6), Vector2i(3, 7),
]


func _distance_to_parcel(x: float, z: float, parcel: Dictionary) -> float:
	var center: Vector3 = parcel["center"]
	var size: Vector2 = parcel["size"]
	var qx: float = clampf(x, center.x - size.x * 0.5, center.x + size.x * 0.5)
	var qz: float = clampf(z, center.z - size.y * 0.5, center.z + size.y * 0.5)
	return Vector2(qx - x, qz - z).length()


func _first_known_parcel() -> Dictionary:
	for coord: Vector2i in TEST_CHUNKS:
		var parcels: Array = WorldBuilder.get_parcels(coord.x, coord.y)
		if not parcels.is_empty():
			return parcels[0]
	return {}


func _known_facade_query() -> Dictionary:
	for coord: Vector2i in TEST_CHUNKS:
		var parcels: Array = WorldBuilder.get_parcels(coord.x, coord.y)
		var origin: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
		for parcel_index in parcels.size():
			var parcel: Dictionary = parcels[parcel_index]
			var center: Vector3 = parcel["center"]
			var size: Vector2 = parcel["size"]
			var directions: Array[Vector3] = [
				Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK,
			]
			for normal: Vector3 in directions:
				var edge := Vector3(
					center.x + normal.x * size.x * 0.5,
					0.0,
					center.z + normal.z * size.y * 0.5)
				var query: Vector3 = edge + normal * 0.5
				if WorldBuilder.world_to_chunk(query) != coord:
					continue
				var other_distance: float = INF
				for other_index in parcels.size():
					if other_index == parcel_index:
						continue
					var other: Dictionary = parcels[other_index]
					other_distance = minf(other_distance,
						_distance_to_parcel(query.x, query.z, other))
				if other_distance <= 0.6:
					continue
				return {
					"query": query,
					"point": edge,
					"normal": normal,
				}
	return {}


func test_inside_building_facade_matches_parcel_footprints() -> void:
	var building: Dictionary = _first_known_parcel()
	assert_false(building.is_empty(), "der Testbereich enthaelt Gebaeude")
	if building.is_empty():
		return
	var center: Vector3 = building["center"]
	assert_true(WorldBuilder.inside_building(center.x, center.z),
		"der Gebaeudemittelpunkt liegt innerhalb seiner Grundflaeche")
	var spawn: Vector3 = WorldBuilder.player_spawn()
	assert_false(WorldBuilder.inside_building(spawn.x, spawn.z),
		"der Spawn am Alexanderplatz bleibt gebaeudefrei")


func test_facade_point_near_facade_returns_nearest_edge_and_normal() -> void:
	var sample: Dictionary = _known_facade_query()
	assert_false(sample.is_empty(), "ein isolierter Fassadenrand ist im Testbereich verfuegbar")
	if sample.is_empty():
		return
	var query: Vector3 = sample["query"]
	var expected_point: Vector3 = sample["point"]
	var expected_normal: Vector3 = sample["normal"]
	var result: Dictionary = WorldBuilder.facade_point_near(query.x, query.z, 1.0)
	assert_true(bool(result.get("found", false)), "die Fassade wird innerhalb der Reichweite gefunden")
	if not bool(result.get("found", false)):
		return
	var point: Vector3 = result["point"]
	var normal: Vector3 = result["normal"]
	assert_almost_eq(float(result["dist"]), 0.5, 0.001,
		"der Rueckgabewert enthaelt den kuerzesten Wandabstand")
	assert_almost_eq(point.x, expected_point.x, 0.001, "Punkt liegt auf der naechsten Fassadenkante")
	assert_almost_eq(point.z, expected_point.z, 0.001, "Punkt bleibt auf der erwarteten Wandseite")
	assert_eq(normal, expected_normal, "Normale zeigt von der Fassade nach aussen")


func test_facade_point_near_returns_not_found_without_buildings() -> void:
	var river_z: float = WorldBuilder.river_center_z(0.0)
	var result: Dictionary = WorldBuilder.facade_point_near(0.0, river_z, 3.0)
	assert_false(bool(result.get("found", false)), "im Spreebereich wird keine Wand erfunden")
