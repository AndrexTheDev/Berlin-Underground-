class_name TransitNetworkPlatformLayoutHelper
extends RefCounted
## Leitet Stationsgruppen, Bahnsteigachsen und Laengen aus VBB-Gleispunkten ab.


## Liefert die Bahnsteigdatensaetze in stabiler Eingabereihenfolge.
static func build_platform_records(network: TransitNetwork, stops: Array) -> Array[Dictionary]:
	# Gruppieren nach (Linie, Naehe): die Gleis-Punkte einer Station liegen
	# wenige Meter auseinander, verschiedene Stationen derselben Linie hunderte.
	var groups: Array = []
	for entry in stops:
		if not entry is Dictionary:
			continue
		var stop: Dictionary = entry
		if String(stop.get("kind", "")) != "platform":
			continue
		var pos := Vector2(float(stop.get("x", 0.0)), float(stop.get("z", 0.0)))
		var line: String = String(stop.get("line", ""))
		var placed: bool = false
		for group: Dictionary in groups:
			if String(group["line"]) != line:
				continue
			# Gleismitten einer Station liegen < 20 m auseinander, verschiedene
			# Stationen derselben Linie hunderte. Der alte Wert
			# `ACCESS_MAX_DISTANCE` (60 m) verschmolz Stationen, die 60 m
			# auseinander liegen, zu EINER Achse (gemessen: "U2 Bahnsteig"
			# mit 1175 m Spanne).
			if (group["center"] as Vector2).distance_to(pos) > TransitNetwork.GROUP_RADIUS:
				continue
			(group["points"] as Array).append(pos)
			group["center"] = network._average(group["points"])
			group["level"] = mini(int(group["level"]), int(stop.get("level", 0)))
			placed = true
			break
		if not placed:
			groups.append({
				"line": line,
				"points": [pos],
				"center": pos,
				"level": int(stop.get("level", 0)),
			})

	var records: Array[Dictionary] = []
	for group: Dictionary in groups:
		var level: int = int(group["level"])
		var depth: float = network.depth_of(level)
		if depth <= 0.0:
			continue
		var points: Array = group["points"]
		var center: Vector2 = group["center"]
		var axis := Vector2.RIGHT
		if points.size() >= 2:
			var first: Vector2 = points[0]
			var farthest: Vector2 = first
			for p: Vector2 in points:
				if p.distance_to(first) > farthest.distance_to(first):
					farthest = p
			if farthest.distance_to(first) > 4.0:
				axis = (farthest - first).normalized()
		# ANNAHME: 120 m Bahnsteig, mittig zur Gleismitte. Frueher wurde die
		# Achse aus dem Abstand der Gleispunkte berechnet — die sind aber
		# Bahnsteig-MITTEN, und bei zwei Stationen 1175 m auseinander entstand
		# eine 1175-m-Achse quer durch Berlin.
		var half_length: float = TransitNetwork.PLATFORM_AXIS_MAX * 0.5
		for p: Vector2 in points:
			# Bahnsteig muss die eigene Gleismitte abdecken, mindestens aber
			# die Standardlaenge.
			half_length = maxf(half_length,
				center.distance_to(p) + TransitNetwork.PLATFORM_OVERHANG)
		var record := {
			"line": String(group["line"]),
			"level": level,
			"depth": depth,
			"center": center,
			"axis": axis,
			"a": center - axis * half_length,
			"b": center + axis * half_length,
			"half_length": half_length,
		}
		records.append(record)
	return records


## Mittelwert mit Null-Fallback fuer eine leere Punktliste.
static func average(points: Array) -> Vector2:
	var sum := Vector2.ZERO
	for p: Vector2 in points:
		sum += p
	return sum / maxf(float(points.size()), 1.0)
