class_name TransitNetworkPlatformBuilder
extends RefCounted
## Fasst VBB-Bahnsteigpunkte zu Bahnsteigen zusammen und leitet Achsen ab.


## Wandelt das Stationslevel in die begrenzte Bahnsteigtiefe um.
static func depth_of(level: int) -> float:
	var steps: int = clampi(-level, 0, 6)
	if steps == 0:
		return 0.0
	return mini(TransitNetwork.TUNNEL_DEPTH,
		float(steps) * TransitNetwork.DEPTH_PER_LEVEL + 3.0)


## Gruppiert Gleispunkte pro Linie und leitet daraus eine begrenzte Bahnsteigachse ab.
static func build_platforms(network: TransitNetwork, stops: Array) -> void:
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
	var sum := Vector2.ZERO
	for p: Vector2 in points:
		sum += p
	return sum / maxf(float(points.size()), 1.0)
