class_name TransitNetworkShaftBuilder
extends RefCounted
## Baut Zugangsschaechte, Rampen und Verbindungsgang-Kollision.

const TransitNetworkGangRouteHelper := preload(
	"res://scripts/world/transit_network_gang_route_helper.gd")
const TransitNetworkShaftGeometryBuilder := preload(
	"res://scripts/world/transit_network_shaft_geometry_builder.gd")
const TransitNetworkGangBuilder := preload(
	"res://scripts/world/transit_network_gang_builder.gd")


## Baut die Schaechte im gewaehlten Radius und verbindet erreichbare Bahnsteige.
static func build_shafts(network: TransitNetwork, stops: Array,
		center: Vector2 = Vector2.INF, only_new: bool = false) -> int:
	var built: int = 0
	# Erst ALLE Zugaenge im Radius sammeln, dann bauen. Die Gangpruefung
	# braucht die vollstaendige Liste, sonst sieht sie nur die schon
	# gebauten Schaechte (s. `network._all_shafts`).
	if not only_new:
		network._all_shafts.clear()
		for entry in stops:
			if not entry is Dictionary:
				continue
			var stop: Dictionary = entry
			if not TransitNetwork.SHAFT_KINDS.has(String(stop.get("kind", ""))):
				continue
			if int(stop.get("level", 0)) < 0:
				continue
			var px: float = float(stop.get("x", 0.0))
			var pz: float = float(stop.get("z", 0.0))
			if center != Vector2.INF and Vector2(px, pz).distance_to(center) > TransitNetwork.BUILD_RADIUS:
				continue
			network._all_shafts.append(Vector2(px, pz))
	for entry in stops:
		if not entry is Dictionary:
			continue
		var stop: Dictionary = entry
		var kind: String = String(stop.get("kind", ""))
		if not TransitNetwork.SHAFT_KINDS.has(kind):
			continue
		if int(stop.get("level", 0)) < 0:
			continue  # schon unter der Erde
		var x: float = float(stop.get("x", 0.0))
		var z: float = float(stop.get("z", 0.0))
		# Nur im Bauradius um den Spieler — sonst 8 024 Schaechte auf einmal.
		if center != Vector2.INF and Vector2(x, z).distance_to(center) > TransitNetwork.BUILD_RADIUS:
			continue
		# Schon gebaut? Der Schluessel ist die Position, nicht die ID: der
		# Datensatz enthaelt denselben Zugang teils mehrfach (79 Duplikate).
		var key := Vector2i(roundi(x), roundi(z))
		if only_new and network._built_keys.has(key):
			continue
		network._built_keys[key] = true
		# Tiefe des naechsten Bahnsteigs dieser Linie (sonst Standardtiefe).
		var depth: float = TransitNetwork.TUNNEL_DEPTH
		var line: String = String(stop.get("line", ""))
		# Der Bahnsteig, zu dem dieser Zugang gehoert: seine Achse braucht der
		# Verbindungsgang. Ohne Achse bleibt `target` leer und der Zugang endet
		# wie bisher auf einem Podest ohne Anschluss.
		#
		# Gewaehlt wird der NAECHSTE ERREICHBARE Bahnsteig, nicht der naechste.
		# Der Unterschied ist gross: die Achse ist 120 m lang und liegt mittig
		# zur Gleismitte, der naechste Punkt darauf also oft seitlich hinter dem
		# Zugang — dort ist kein Gang baubar, waehrend ein 30 m weiterer
		# Bahnsteig derselben Linie eine gerade Verbindung erlaubt. Gemessen im
		# Modell (2026-12-01): 23 -> 30 Gaenge allein durch diese Wahl.
		var target: Dictionary = {}
		var candidates: Array[Dictionary] = []
		# Zugaenge ohne Linienangabe (`kind` access/stairs) gibt es haeufig —
		# 111 der 329 Punkte. Sie wurden vorher GAR nicht verbunden, weil die
		# Schleife sie mit `line != ""` ausschloss (gemessen: 0 Gaenge bei 171
		# Schaechten). Ohne Linie zaehlt nur die Naehe.
		for record: Dictionary in network.platforms:
			if line != "" and String(record["line"]) != line:
				continue
			var target_center: Vector2 = record["center"]
			if target_center.distance_to(Vector2(x, z)) < TransitNetwork.ACCESS_MAX_DISTANCE:
				candidates.append(record)
		candidates.sort_custom(func(p1: Dictionary, p2: Dictionary) -> bool:
			return (p1["center"] as Vector2).distance_to(Vector2(x, z)) \
				< (p2["center"] as Vector2).distance_to(Vector2(x, z)))
		# Die Tiefe kommt vom gewaehlten Bahnsteig: ein 5 m tiefer Zugang
		# braucht eine 14,7-m-Rampe, ein 9 m tiefer eine 26,5-m. Mit der festen
		# Standardtiefe 9,0 sass die Rampe bei flachen Stationen zu lang und der
		# Rampenfuss zu weit vom Bahnsteig weg (gemessen im Modell: Variante
		# "echte Tiefe" aendert die Zahl der baubaren Gaenge nicht, macht die
		# Gaenge aber kuerzer und die Geometrie ehrlich).
		# Der Reihe nach probieren, bis einer baubar ist. Gebaut wird nur EINMAL:
		# `network._build_shaft_geometry` legt den Koerper an, eine Fehlprobe darf das
		# nicht. Deshalb wird die Route vorher geprueft und der Koerper erst mit
		# dem Bahnsteig gebaut, der tatsaechlich passt.
		var reached: Vector2 = Vector2.INF
		network._last_route = []
		# GENAU EINMAL bauen. `network._build_shaft_geometry` legt den Koerper an, bevor
		# der Gang geprueft wird — ein zweiter Aufruf im Fallback haengt einen
		# zweiten Koerper an denselben Zugang. Gemessen (2026-12-01): 519 statt
		# 510 Bodies und 219 statt 208 Aussparungen, weil 11 Zugaenge doppelt
		# gebaut wurden, deren Bahnsteig im Vorfilter passte, im Bau aber nicht.
		var gebaut: bool = false
		for cand: Dictionary in candidates:
			var cand_depth: float = float(cand["depth"])
			var cand_run: float = maxf(cand_depth / TransitNetwork.RAMP_SLOPE, 4.0)
			var cand_foot := Vector2(x + TransitNetwork.SHAFT_HALF_WIDTH + 0.6 + cand_run + 2.4, z)
			if network._shortest_gang_route(cand_foot, cand["a"], cand["b"], x, z,
					TransitNetwork.SHAFT_HALF_WIDTH + 0.6 + cand_run + 2.4).size() < 2:
				continue
			target = cand
			depth = cand_depth
			reached = network._build_shaft_geometry(x, z, depth, kind, line, target)
			gebaut = true
			break
		if not gebaut:
			# Kein Bahnsteig in Reichweite ODER keiner davon erreichbar: der
			# Zugang wird trotzdem gebaut, sonst fehlt der Abstieg ganz. Er en-
			# det dann auf einem Podest ohne Gang.
			reached = network._build_shaft_geometry(x, z, depth, kind, line, {})
		network.gang_targets.append(reached)
		network.gang_legs.append(network._last_route.duplicate())
		network.shafts += 1
		built += 1
		network.shaft_positions.append({
			"position": Vector2(x, z), "kind": kind, "line": line, "depth": depth,
			"platform": network._platform_label(target),
		})
	return built


## Kompatibilitaetsfassade fuer Schachtgraben-Visuals und Kollision.
static func build_shaft_geometry(network: TransitNetwork,
		x: float, z: float, depth: float, kind: String,
		line: String, target: Dictionary = {}) -> Vector2:
	return TransitNetworkShaftGeometryBuilder.build_shaft_geometry(
		network, x, z, depth, kind, line, target)


## Kompatibilitaetsfassade fuer die Zugangshindernispruefung.
static func point_blocked(network: TransitNetwork, p: Vector2, self_pos: Vector2) -> bool:
	return TransitNetworkGangRouteHelper.point_blocked(network, p, self_pos)


## Kompatibilitaetsfassade fuer die kuerzeste zulaessige Gangroute.
static func shortest_gang_route(network: TransitNetwork,
		foot: Vector2, a: Vector2, b: Vector2, x: float,
		z: float, end_x: float) -> Array[Vector2]:
	return TransitNetworkGangRouteHelper.shortest_gang_route(
		network, foot, a, b, x, z, end_x)


## Kompatibilitaetsfassade fuer die Streckenpruefung.
static func route_free(network: TransitNetwork, from: Vector2,
		to: Vector2, self_pos: Vector2) -> bool:
	return TransitNetworkGangRouteHelper.route_free(network, from, to, self_pos)


## Kompatibilitaetsfassade fuer die Verbindung zum Bahnsteig.
static func connect_shaft_to_platform(network: TransitNetwork,
		body: StaticBody3D, x: float, z: float, depth: float, run: float,
		entrance_x: float, landing_len: float, target: Dictionary) -> Vector2:
	return TransitNetworkGangBuilder.connect_shaft_to_platform(
		network, body, x, z, depth, run, entrance_x, landing_len, target)


## Kompatibilitaetsfassade fuer den Bau eines Gangabschnitts.
static func gang_leg(network: TransitNetwork, body: StaticBody3D,
		from: Vector2, to: Vector2, x: float, z: float,
		depth: float, mouth: float) -> void:
	TransitNetworkGangBuilder.gang_leg(network, body, from, to, x, z, depth, mouth)
