class_name TransitNetworkPlatformRecordBuilder
extends RefCounted
## Leitet Achse, Tiefe und Laenge aus einer gruppierten Bahnsteigstation ab.


## Baut Bahnsteigdatensaetze aus den zuvor gruppierten Gleispunkten.
static func build_records(network: TransitNetwork, groups: Array) -> Array[Dictionary]:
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
