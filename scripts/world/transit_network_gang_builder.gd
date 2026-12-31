class_name TransitNetworkGangBuilder
extends RefCounted
## Baut Verbindungsgang-Kollision und die zugehoerigen MultiMesh-Daten.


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
