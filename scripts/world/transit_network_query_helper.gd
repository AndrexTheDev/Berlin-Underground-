class_name TransitNetworkQueryHelper
extends RefCounted
## Pure Abfragen auf den gebauten Transit-Zugaengen und Bahnsteigen.


## Naechster oberirdischer Zugang zu einer Weltposition, oder {}.
static func nearest_access(shaft_positions: Array[Dictionary], pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	var here := Vector2(pos.x, pos.z)
	for entry: Dictionary in shaft_positions:
		var d: float = (entry["position"] as Vector2).distance_to(here)
		if d < best_d:
			best_d = d
			best = entry
	return best


## Alle Bahnsteige einer Linie, sortiert entlang der ersten Bahnsteigachse.
static func stations_of_line(platforms: Array[Dictionary], line: String) -> Array:
	var out: Array = []
	for record: Dictionary in platforms:
		if String(record.get("line", "")) == line:
			out.append(record)
	if out.size() < 2:
		return out
	var axis: Vector2 = (out[0] as Dictionary).get("axis", Vector2.RIGHT)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a.get("center", Vector2.ZERO) as Vector2).dot(axis) \
			< (b.get("center", Vector2.ZERO) as Vector2).dot(axis))
	return out


## Liniennamen in stabiler alphabetischer Reihenfolge ohne leere Eintraege.
static func line_names(platforms: Array[Dictionary]) -> Array:
	var names: Array = []
	for record: Dictionary in platforms:
		var line: String = String(record.get("line", ""))
		if not line.is_empty() and not names.has(line):
			names.append(line)
	names.sort()
	return names


## Naechster Bahnsteig fuer Anzeigen und Tests, oder {}.
static func nearest_platform(platforms: Array[Dictionary], pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	var here := Vector2(pos.x, pos.z)
	for record: Dictionary in platforms:
		var d: float = (record["center"] as Vector2).distance_to(here)
		if d < best_d:
			best_d = d
			best = record
	return best
