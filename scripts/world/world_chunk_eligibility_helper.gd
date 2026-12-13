class_name WorldChunkEligibilityHelper
extends RefCounted
## Stadt- und Umland-Chunk-Klassifizierung aus der WorldBuilder-Fassade.


static func is_valid_chunk(world: Variant, cx: int, cy: int) -> bool:
	var c: Vector3 = world.chunk_to_world(cx, cy)
	var h: float = world.CHUNK_SIZE * 0.5
	var treffer: int = 0
	for p: Vector2 in [Vector2(c.x - h, c.z - h), Vector2(c.x + h, c.z - h),
			Vector2(c.x - h, c.z + h), Vector2(c.x + h, c.z + h)]:
		if BerlinGeo.inside_city(p.x, p.y):
			treffer += 1
	return treffer >= 2 and BerlinGeo.inside_city(c.x, c.z)


static func is_brandenburg_chunk(world: Variant, cx: int, cy: int) -> bool:
	if world.is_valid_chunk(cx, cy):
		return false
	var c: Vector3 = world.chunk_to_world(cx, cy)
	if absf(c.x) > world.WORLD_HALF + 7000.0 or absf(c.z) > world.WORLD_HALF + 7000.0:
		return false
	var p := Vector2(c.x, c.z)
	for i: int in range(BerlinGeo.BORDER.size()):
		var a: Vector2 = BerlinGeo.BORDER[i] as Vector2
		var b: Vector2 = BerlinGeo.BORDER[(i + 1) % BerlinGeo.BORDER.size()] as Vector2
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= 7000.0:
			return true
	return false
