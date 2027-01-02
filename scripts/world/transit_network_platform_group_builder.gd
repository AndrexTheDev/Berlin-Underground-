class_name TransitNetworkPlatformGroupBuilder
extends RefCounted
## Gruppiert Bahnsteig-Gleispunkte nach Linie und Stationsnaehe.


## Liefert Stationsgruppen in stabiler Eingabereihenfolge.
static func group_platform_stops(network: TransitNetwork, stops: Array) -> Array:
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
	return groups
