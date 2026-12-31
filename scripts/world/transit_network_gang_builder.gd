class_name TransitNetworkGangBuilder
extends RefCounted
## Baut Verbindungsgang-Kollision und die zugehoerigen MultiMesh-Daten.


const TransitNetworkGangSegmentBuilder := preload(
	"res://scripts/world/transit_network_gang_segment_builder.gd")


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
		TransitNetworkGangBuilder.gang_leg(network, body, route[i], route[i + 1], x, z, depth,
			TransitNetwork.GANG_MOUTH if i == 0 else 0.0)
	network.gang_count += 1
	network._built_visuals += 1
	return route[route.size() - 1]


## Baut Boden, Seitenwaende und Decke eines geraden Gangabschnitts.
static func gang_leg(network: TransitNetwork, body: StaticBody3D,
		from: Vector2, to: Vector2, x: float, z: float,
		depth: float, mouth: float) -> void:
	TransitNetworkGangSegmentBuilder.gang_leg(
		network, body, from, to, x, z, depth, mouth)
