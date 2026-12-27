class_name WorldGridGeometryHelper
extends RefCounted
## Chunk-Koordinaten und das grobe Strassenlinienraster der WorldBuilder-Fassade.


## Weltmitte eines Chunks.
static func chunk_to_world(world: Variant, cx: int, cy: int) -> Vector3:
	return Vector3(float(cx) * world.CHUNK_SIZE, 0.0, float(cy) * world.CHUNK_SIZE)


## Ordnet eine Weltposition der naechsten Chunk-Mitte zu.
static func world_to_chunk(world: Variant, pos: Vector3) -> Vector2i:
	return Vector2i(
		int(round(pos.x / world.CHUNK_SIZE)),
		int(round(pos.z / world.CHUNK_SIZE)))


## Regelmaessige Linien des 250-m-Rasters; die realen Strassen liegen in StreetGrid.
static func street_lines(world: Variant, lo: float, hi: float) -> Array[float]:
	var out: Array[float] = []
	var k: int = int(floor((lo + world.WORLD_HALF) / world.CHUNK_SIZE))
	while true:
		var line: float = float(k) * world.CHUNK_SIZE - world.WORLD_HALF
		if line > hi:
			break
		if line >= lo:
			out.append(line)
		k += 1
	return out


## Grobe Nord-Sued- und West-Ost-Achsen des 250-m-Wegpunktgitters.
static func build_road_waypoints(world: Variant) -> Dictionary:
	var vertical: Array = []	# Nord-Sued
	var horizontal: Array = []	# West-Ost
	for i: int in world.GRID_DIM + 1:
		var coord: float = -world.WORLD_HALF + float(i) * world.CHUNK_SIZE
		vertical.append(coord)
		horizontal.append(coord)
	return {"vertical": vertical, "horizontal": horizontal}
