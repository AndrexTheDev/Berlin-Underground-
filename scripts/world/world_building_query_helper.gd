class_name WorldBuildingQueryHelper
extends RefCounted
## Abfragen an Gebaeudegrundflaechen des WorldBuilder-Parzellenrasters.


static func inside_building(world: Variant, x: float, z: float) -> bool:
	var coord: Vector2i = world.world_to_chunk(Vector3(x, 0.0, z))
	for p: Dictionary in world.get_parcels(coord.x, coord.y):
		var c: Vector3 = p["center"]
		var size: Vector2 = p["size"]
		if absf(x - c.x) < size.x * 0.5 and absf(z - c.z) < size.y * 0.5:
			return true
	return false


static func facade_point_near(world: Variant, x: float, z: float,
		max_dist: float = 12.0) -> Dictionary:
	var leer := {"found": false, "point": Vector3(x, 0.0, z),
		"normal": Vector3.ZERO, "dist": max_dist}
	var coord: Vector2i = world.world_to_chunk(Vector3(x, 0.0, z))
	var parcels: Array = world.get_parcels(coord.x, coord.y)
	if parcels.is_empty():
		return leer
	var best_d: float = max_dist
	var best: Dictionary = leer
	for p: Dictionary in parcels:
		var c: Vector3 = p["center"]
		var size: Vector2 = p["size"]
		var hx: float = size.x * 0.5
		var hz: float = size.y * 0.5
		# Naechster Punkt auf dem Rechteck (nicht nur dessen Kante): der
		# geklemmte Punkt liegt immer auf dem Rand, wenn (x,z) aussen ist.
		var qx: float = clampf(x, c.x - hx, c.x + hx)
		var qz: float = clampf(z, c.z - hz, c.z + hz)
		var d: float = Vector2(qx - x, qz - z).length()
		if d > best_d:
			continue
		# Normale: die Achse mit dem groesseren Abstand zur Rechteckmitte
		# bestimmt die Wand, an der der Punkt liegt.
		var dx: float = absf(qx - c.x) - hx
		var dz: float = absf(qz - c.z) - hz
		var normal := Vector3.ZERO
		if dx >= dz:
			normal = Vector3(signf(x - c.x) if absf(x - c.x) > 0.001 else 1.0, 0.0, 0.0)
		else:
			normal = Vector3(0.0, 0.0, signf(z - c.z) if absf(z - c.z) > 0.001 else 1.0)
		best_d = d
		best = {"found": true, "point": Vector3(qx, 0.0, qz), "normal": normal, "dist": d}
	return best
