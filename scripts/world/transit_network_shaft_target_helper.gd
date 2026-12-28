class_name TransitNetworkShaftTargetHelper
extends RefCounted
## Waehlt die naechste erreichbare Bahnsteigachse fuer einen Schacht.
##
## Zugangszuordnung und Gangbaugrenze bleiben getrennt: erst werden Plattformen
## im ACCESS_MAX_DISTANCE gefunden, anschliessend wird jede Route bis zur
## GANG_MAX_LENGTH geprueft. So kann ein unpassender naechster Kandidat
## uebersprungen werden, ohne einen zu langen Gang zu bauen.


## Liefert den naechsten erreichbaren Bahnsteig oder `{}` fuer den Fallback.
## Leere Linienangaben akzeptieren alle Linien; bei einer angegebenen Linie
## werden fremde Bahnsteige ausgeschlossen.
static func select_target(network: TransitNetwork, x: float, z: float,
		line: String) -> Dictionary:
	var candidates: Array[Dictionary] = []
	# Der naechste ERREICHBARE Bahnsteig ist entscheidend, nicht nur der
	# geometrisch naechste. Seine Achse kann hinter dem Zugang liegen oder
	# ausserhalb der zulaessigen Ganglaenge.
	#
	# Zugaenge ohne Linienangabe (`kind` access/stairs) gibt es haeufig.
	# Ohne Linie zaehlt nur die Naehe; mit Linie bleiben andere Linien aus.
	for record: Dictionary in network.platforms:
		if line != "" and String(record["line"]) != line:
			continue
		var target_center: Vector2 = record["center"]
		if target_center.distance_to(Vector2(x, z)) < TransitNetwork.ACCESS_MAX_DISTANCE:
			candidates.append(record)
	candidates.sort_custom(func(p1: Dictionary, p2: Dictionary) -> bool:
		return (p1["center"] as Vector2).distance_to(Vector2(x, z)) \
			< (p2["center"] as Vector2).distance_to(Vector2(x, z)))

	# Die Tiefe kommt vom gewaehlten Bahnsteig: flache Bahnsteige brauchen
	# kuerzere Rampen. Eine Probe baut noch nichts — damit bleibt pro Zugang
	# exakt ein Schachtkoerper uebrig, auch wenn ein Kandidat nicht erreichbar ist.
	for candidate: Dictionary in candidates:
		var depth: float = float(candidate["depth"])
		var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
		var end_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6 + run + 2.4
		var foot := Vector2(x + end_x, z)
		if network._shortest_gang_route(foot, candidate["a"], candidate["b"],
				x, z, end_x).size() >= 2:
			return candidate
	return {}
