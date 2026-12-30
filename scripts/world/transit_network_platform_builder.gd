class_name TransitNetworkPlatformBuilder
extends RefCounted
## Baut Bahnsteiggeometrie aus den abgeleiteten VBB-Bahnsteigdatensaetzen.

const TransitNetworkPlatformLayoutHelper := preload(
	"res://scripts/world/transit_network_platform_layout_helper.gd")


## Wandelt das Stationslevel in die begrenzte Bahnsteigtiefe um.
static func depth_of(level: int) -> float:
	var steps: int = clampi(-level, 0, 6)
	if steps == 0:
		return 0.0
	return mini(TransitNetwork.TUNNEL_DEPTH,
		float(steps) * TransitNetwork.DEPTH_PER_LEVEL + 3.0)


## Baut die aus den Datensaetzen abgeleiteten Bahnsteige und deren Geometrie.
static func build_platforms(network: TransitNetwork, stops: Array) -> void:
	for record: Dictionary in TransitNetworkPlatformLayoutHelper.build_platform_records(
			network, stops):
		network.platforms.append(record)
		network._build_platform_geometry(record)


## Baut Tunnelroehre, Bahnsteigdeck und Kollisionskoerper fuer einen Datensatz.
static func build_platform_geometry(network: TransitNetwork, record: Dictionary) -> void:
	var depth: float = float(record["depth"])
	var a: Vector2 = record["a"]
	var b: Vector2 = record["b"]
	var axis: Vector2 = record["axis"]
	var length: float = a.distance_to(b)
	var mid: Vector2 = (a + b) * 0.5
	var y: float = -depth
	var flat_angle: float = atan2(axis.y, axis.x)
	var line: String = String(record["line"])
	# Tunnelroehre und Bahnsteigdeck sammeln: je Linie ein MultiMesh. Zylinder
	# Achse ist Y, deshalb erst um 90 Grad um Z legen, dann die Achse
	# ausrichten; das Deck ist eine flache Box auf Tunnelhoehe.
	if network.build_visuals:
		var tube_basis := Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, -flat_angle)
		network.tunnels += 1
		var tube_list: Array = network._tube_xforms.get(line, [])
		tube_list.append(Transform3D(tube_basis.scaled(Vector3(1.0, length, 1.0)),
			Vector3(mid.x, y - TransitNetwork.TUNNEL_RADIUS, mid.y)))
		network._tube_xforms[line] = tube_list
		network._tunnels_visual += 1
		var deck_basis := Basis(Vector3.UP, -flat_angle).scaled(
			Vector3(length, 1.0, 1.0))
		var deck_list: Array = network._deck_xforms.get(line, [])
		deck_list.append(Transform3D(deck_basis,
			Vector3(mid.x, y - 0.175, mid.y)))
		network._deck_xforms[line] = deck_list
		network._platforms_visual += 1
	if not network.build_collision:
		return
	var body := StaticBody3D.new()
	body.name = "TunnelBody_%s" % String(record["line"])
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var shape_box := BoxShape3D.new()
	shape_box.size = Vector3(length, 0.4, TransitNetwork.TUNNEL_RADIUS * 2.4)
	shape.shape = shape_box
	body.add_child(shape)
	body.position = Vector3(mid.x, y - 0.2, mid.y)  # Boxoberkante = y
	body.rotation.y = -flat_angle
	network._root.add_child(body)
	network.built_nodes += 1


static func average(points: Array) -> Vector2:
	return TransitNetworkPlatformLayoutHelper.average(points)
