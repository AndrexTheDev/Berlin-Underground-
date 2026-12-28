class_name TransitNetworkShaftBuilder
extends RefCounted
## Baut Zugangsschaechte, Rampen und Verbindungsgang-Kollision.

const TransitNetworkGangRouteHelper := preload(
	"res://scripts/world/transit_network_gang_route_helper.gd")
const TransitNetworkShaftGeometryBuilder := preload(
	"res://scripts/world/transit_network_shaft_geometry_builder.gd")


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


## Verbindet das Podest mit der naechsten erreichbaren Bahnsteigachse.
static func connect_shaft_to_platform(network: TransitNetwork,
		body: StaticBody3D, x: float, z: float, depth: float, run: float,
		entrance_x: float, landing_len: float, target: Dictionary) -> Vector2:
	var a: Vector2 = target["a"]
	var b: Vector2 = target["b"]
	# Muendung am HINTEREN Rand des Podests. Lag sie auf der Rampe oder am
	# Rampenfuss, hing das Gangdach (Unterkante -depth + 2,4) ueber dem
	# Abstieg und der Spieler blieb mit dem Kopf haengen (gemessen: y = -7,25
	# auf der Rampe, Kopf bei -6,35, Dachunterkante -6,60).
	var foot := Vector2(x + entrance_x + run + landing_len, z)
	# Der Gang darf nur NACH VORN zeigen. `foot` liegt am hinteren Podestrand;
	# liegt der Bahnsteig westlich davon, laeuft der Gang ueber den Schacht
	# zurueck. Gemessen (2026-12-01): 28 von 95 Gaengen taten das, und der
	# Koerper kam 1,0 m weit — Wand `x -4,0..30,4` lag direkt auf dem Boden.
	#
	# Deshalb: erst pruefen, ob es ueberhaupt einen erreichbaren Punkt gibt,
	# dann die KURZESTE zulaessige Verbindung nehmen. Ein Knick hinter der
	# Stirnwand ist erlaubt (der Gang umrundet dann den eigenen Graben) —
	# ohne ihn blieben von 208 Zugaengen nur 23 mit Anschluss, mit ihm sind
	# es rund doppelt so viele (gemessen im Modell: 23 -> 51).
	var route: Array[Vector2] = network._shortest_gang_route(foot, a, b, x, z,
		entrance_x + run + landing_len)
	if route.size() < 2:
		network.shaft_without_gang += 1
		return Vector2.INF
	var mid_dir: Vector2 = route[1] - route[0]
	# Kein Gang ohne Bahnsteigkante in Reichweite (Aufrufer begrenzt zusaetzlich).
	if mid_dir.length() < 1.0 or mid_dir.length() > TransitNetwork.GANG_MAX_LENGTH:
		network.shaft_without_gang += 1
		return Vector2.INF
	# Der Gang wird als Kette von Schenkeln gebaut: gerade = ein Schenkel,
	# mit Knick = zwei. Die Muendung (GANG_MOUTH) gilt nur fuer den ERSTEN
	# Schenkel — an einem Knick steht kein Podest, das Dach darf dort nicht
	# zurueckweichen, sonst klafft eine Luecke nach oben.
	network._last_route = route
	for i in route.size() - 1:
		TransitNetworkShaftBuilder.gang_leg(network, body, route[i], route[i + 1], x, z, depth,
			TransitNetwork.GANG_MOUTH if i == 0 else 0.0)
	network.gang_count += 1
	network._built_visuals += 1
	return route[route.size() - 1]


## Baut Boden, Seitenwaende und Decke eines geraden Gangabschnitts.
static func gang_leg(network: TransitNetwork, body: StaticBody3D,
		from: Vector2, to: Vector2, x: float, z: float,
		depth: float, mouth: float) -> void:
	var seg: Vector2 = to - from
	var walk_len: float = seg.length()
	if walk_len < 0.1:
		return
	var angle: float = atan2(seg.y, seg.x)
	var center: Vector2 = from + seg * 0.5
	# WICHTIG: Der Schachtkoerper steht auf (x, 0, z). Die Gangmitte ist eine
	# WELTkoordinate — ohne Abzug lag der Gang 337 m daneben (gemessen: 49 m
	# lange Box bei Weltposition 363, während der Zugang bei 336 liegt).
	# Aufbau im LOKALEN System des Schachts: laengs = Gangrichtung (x),
	# quer = z. Der Boden liegt bündig auf dem Bahnsteigniveau, darueber
	# 2,4 m Luft, dann die Decke.
	var width: float = TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0
	var basis := Basis(Vector3.UP, -angle)
	var mid := Vector3(center.x - x, 0.0, center.y - z)
	# Boden um GANG_MOUTH laenger als der Gang: er muss bis unter das Podest
	# reichen, sonst faellt der Spieler direkt hinter dem Rampenfuss durch
	# (gemessen: 16 Frames nach dem Fuss auf y = -11,2 abgestuerzt).
	var floor_len: float = walk_len + mouth
	# a) Boden: 0,4 m dick, Oberkante genau auf -depth.
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(floor_len, 0.4, width)
	floor_shape.shape = floor_box
	floor_shape.transform = Transform3D(basis, mid + basis * Vector3(0.0, -depth - 0.2, 0.0))
	body.add_child(floor_shape)
	# b) Zwei Seitenwaende und die Decke — sie beginnen erst GANG_MOUTH Meter
	#    hinter der Muendung. Sonst ragen ihre Endkappen in den Abstieg und
	#    blockieren den Spieler beim Wenden (gemessen: y = -8,00, Kollision
	#    mit einer 2,4 m hohen Seitenwand direkt im Weg).
	#    An einem Knick (`mouth` = 0) laufen sie bis zur Ecke durch.
	var wlen: float = maxf(walk_len - mouth, 0.3)
	var wshift: float = mouth * 0.5
	for side: float in [-1.0, 1.0]:
		var wall_shape := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(wlen, TransitNetwork.GANG_HEIGHT, 0.3)
		wall_shape.shape = wall_box
		wall_shape.transform = Transform3D(basis,
			mid + basis * Vector3(wshift, -depth + TransitNetwork.GANG_HEIGHT * 0.5,
				side * (width * 0.5 + 0.15)))
		body.add_child(wall_shape)
	var roof_shape := CollisionShape3D.new()
	var roof_box := BoxShape3D.new()
	roof_box.size = Vector3(wlen, 0.3, width)
	roof_shape.shape = roof_box
	roof_shape.transform = Transform3D(basis,
		mid + basis * Vector3(wshift, -depth + TransitNetwork.GANG_HEIGHT + 0.15, 0.0))
	body.add_child(roof_shape)
	# Sichtbarer Gang (Boden als Einheitsgroesse, gleiche Transform).
	network._gang_xforms.append(Transform3D(basis, Vector3(center.x, -depth - 0.2, center.y)))
	network._gang_sizes.append(Vector3(floor_len, 0.4, width))
