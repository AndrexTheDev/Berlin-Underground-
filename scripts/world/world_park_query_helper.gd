class_name WorldParkQueryHelper
extends RefCounted
## Gecachte Park-Bounding-Boxen und Abfragen aus der WorldBuilder-Fassade.


static var _park_rects: Array = []
static var _park_rects_loaded: bool = false


static func park_rects(path: String) -> Array:
	if _park_rects_loaded:
		return _park_rects
	_park_rects_loaded = true
	_park_rects = []
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_warning("data/parks.json fehlt — Städtebau kennt keine Parkflaechen")
		return _park_rects
	var doc: Variant = JSON.parse_string(text)
	if doc is not Dictionary:
		return _park_rects
	for entry: Variant in (doc as Dictionary).get("parks", []):
		var park: Dictionary = entry
		var outline: Array = park.get("outline", [])
		if outline.is_empty():
			continue
		var min_x: float = INF
		var max_x: float = -INF
		var min_z: float = INF
		var max_z: float = -INF
		for pt: Variant in outline:
			var xy: Array = pt
			min_x = minf(min_x, float(xy[0]))
			max_x = maxf(max_x, float(xy[0]))
			min_z = minf(min_z, float(xy[1]))
			max_z = maxf(max_z, float(xy[1]))
		_park_rects.append({
			"cx": (min_x + max_x) * 0.5, "cz": (min_z + max_z) * 0.5,
			"sx": max_x - min_x, "sz": max_z - min_z,
			"id": String(park.get("id", "")),
		})
	return _park_rects


static func is_park(world: Variant, path: String, cx: int, cy: int) -> bool:
	var mid: Vector3 = world.chunk_to_world(cx, cy)
	return WorldParkQueryHelper.is_park_at(path, mid.x, mid.z)


static func is_park_at(path: String, x: float, z: float) -> bool:
	for p: Dictionary in WorldParkQueryHelper.park_rects(path):
		if absf(x - float(p["cx"])) <= float(p["sx"]) * 0.5 \
				and absf(z - float(p["cz"])) <= float(p["sz"]) * 0.5:
			return true
	return false
