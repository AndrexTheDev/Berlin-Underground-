extends GutTest
## Roadmap 3.1 — U-Bahn-Netz aus echten VBB-Zugangsdaten.
##
## Geprueft wird das, was fruehere Fassungen nicht konnten: der Zugang ist
## tatsaechlich BEGEHBAR. Vorher war er eine Roehre ohne Kollision, dann
## 30 Stufen-Bodies (Jolt lief ins 10 240er-Limit), dann eine senkrechte
## Roehre, in die man nur faellt.
##
## Die Zahlen (Anzahl Punkte, Arten, Tiefen) sind Messwerte aus
## `data/transit_stops.json`, nicht Wunschwerte.

var _net: TransitNetwork = null


func before_each() -> void:
	_net = TransitNetwork.new()
	_net.enabled = false
	add_child_autofree(_net)
	_net.build()


func after_each() -> void:
	ChunkCollision.carve_rects = []


func test_daten_geladen() -> void:
	assert_gt(_net.platforms.size(), 0, "Bahnsteige aus den Zugangsdaten")
	assert_gt(_net.shafts, 0, "Schaechte (Treppen/Stege/Aufzuege)")
	assert_gt(_net.built_nodes, 0, "sichtbare Knoten")
	assert_gt(_net.tunnels, 0, "Tunnelroehren")


func test_arten_aus_dem_datensatz() -> void:
	# Der Datensatz kennt Treppen, Rolltreppen, Aufzuege und reine Zugangs-
	# punkte. Mindestens drei davon muessen als Schacht auftauchen, sonst
	# wurde die Art-Filterung zu grob.
	var kinds: Dictionary = {}
	for entry: Dictionary in _net.shaft_positions:
		kinds[String(entry["kind"])] = true
	assert_gte(kinds.size(), 3, "Schacht-Arten: %s" % str(kinds.keys()))


func test_schaechte_stehen_auf_der_erde() -> void:
	# Ein Zugang ist ein Punkt in der Strasse: seine Tiefe ist der Bahnsteig
	# darunter, nicht seine eigene Lage. Ein Schacht mit Tiefe 0 waere ein
	# Loch ohne Bedeutung.
	for entry: Dictionary in _net.shaft_positions:
		assert_gt(float(entry["depth"]), 1.0, "Tiefe des Schachts bei %s"
			% str(entry["position"]))


func test_jolt_bodybudget() -> void:
	# Harte Grenze: Jolt bricht bei 10 240 Bodies ab ("Failed to create
	# underlying Jolt Physics body"), danach hat der Spieler GAR keine
	# Kollision mehr. Vorher waren es 33 Bodies pro Schacht (5643 nur fuer
	# Treppen); jetzt genau einer.
	var bodies: int = _net.find_children("*", "StaticBody3D", true, false).size()
	assert_lt(bodies, _net.shafts + _net.tunnels + 2,
		"hoechstens ein Body pro Schacht/Tunnel (gemessen: %d bei %d Schaechten)"
		% [bodies, _net.shafts])


func test_bahnsteig_tiefe_passt_zur_kollision() -> void:
	# Ohne Physik-Frame existiert der neu gebaute StaticBody im Physikraum
	# noch nicht, und der Raycast trifft nichts (gemessen: "Bahnsteig hat
	# Kollision" schlug fehl, obwohl die Kollision da war).
	for k in 4:
		await get_tree().physics_frame
	# Bahnsteigdeck liegt bei y = -depth + 0.2, die Kollisionsbox (Hoehe 0.4)
	# darunter -> Oberkante genau auf -depth. Ein Raycast nach unten muss sie
	# treffen; frueher lag sie 8,6 statt 9,0 m tief.
	var record: Dictionary = _net.platforms[0]
	var center: Vector2 = record["center"]
	var depth: float = float(record["depth"])
	var space: PhysicsDirectSpaceState3D = _net.get_world_3d().direct_space_state
	var from := Vector3(center.x, depth + 20.0, center.y)
	var to := Vector3(center.x, -depth - 20.0, center.y)
	# Der erste Treffer kann ein fremder Koerper sein (Rampe eines Zugangs,
	# der ueber dem Bahnsteig liegt). Deshalb weiter nach unten tasten, bis der
	# TunnelBody der Linie getroffen wird.
	var top_y: float = INF
	for step in 8:
		var hit: Dictionary = space.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, to))
		if hit.is_empty():
			break
		var collider: Object = hit.get("collider")
		var cname: String = String(collider.name) if collider != null else ""
		if cname.begins_with("TunnelBody"):
			top_y = float(hit["position"].y)
			break
		from = (hit["position"] as Vector3) - Vector3(0.0, 0.05, 0.0)
	assert_ne(top_y, INF, "Bahnsteig hat Kollision")
	if top_y != INF:
		assert_almost_eq(top_y, -depth, 0.35,
			"Bahnsteigoberkante liegt auf Bahnsteigtiefe")


func test_aussparung_im_strassenboden() -> void:
	# Ohne Aussparung deckt die Bodenplatte den Graben zu und niemand kommt
	# hinunter. Die Rechtecke muessen beim Netz bekannt UND an die
	# Chunk-Kollision durchgereicht sein.
	assert_eq(_net.carve_rects.size(), _net.shafts, "ein Rechteck je Schacht")
	assert_eq(ChunkCollision.carve_rects.size(), _net.carve_rects.size(),
		"Chunk-Kollision kennt die Aussparungen")
	var r: Rect2 = _net.carve_rects[0]
	assert_gt(r.size.x, 4.0, "Graben ist lang genug fuer eine Rampe")
	assert_gt(r.size.y, 1.5, "Graben ist breiter als die Kapsel")


func test_strassenboden_bleibt_neben_dem_graben() -> void:
	# Der Boden wird nur IM Graben entfernt, nicht im ganzen Streifen: eine
	# 10-m-Streifen-Aussparung riss ein Loch vor die Treppe (gemessen:
	# Spieler fiel 520 m).
	ChunkCollision.carve_rects = [Rect2(Vector2(100.0, 0.0), Vector2(20.0, 3.0))]
	var origin := Vector2(0.0, 0.0)
	var full: Array = ChunkCollision._street_rects(90.0, 110.0, Vector2(-10.0, 10.0), origin)
	var area: float = 0.0
	for block: Array in full:
		var xs: Vector2 = block[0]
		var zs: Vector2 = block[1]
		area += (xs.y - xs.x) * (zs.y - zs.x)
	# Streifen 20 x 20 = 400. Der Graben reicht von x = 100 bis 120, in diesen
	# Streifen (90..110) also nur 10 m — und nur 3 m in Z. Fehlen duerfen
	# 10 x 3 = 30, nicht der ganze 20 x 20-Streifen.
	assert_almost_eq(area, 370.0, 1.0, "nur der Graben fehlt, nicht der Streifen")


func test_zugang_ist_begehbar() -> void:
	# Echter CharakterBody3D auf der Strasse, 6 m vor dem Graben, dann
	# hineinlaufen — mit echten Physik-Frames. Ohne `await physics_frame`
	# sind die Kontakte im Test veraltet und die Messung wertlos.
	var acc: Dictionary = _net.shaft_positions[0]
	var c: Vector2 = acc["position"]
	var depth: float = float(acc["depth"])
	var chunk_size: float = WorldBuilder.get_chunk_size()
	var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(c.x, 0.0, c.y))
	var org: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var origin := Vector2(org.x, org.z)
	var chunk := Node3D.new()
	add_child_autofree(chunk)
	chunk.position = Vector3(origin.x, 0.0, origin.y)
	ChunkCollision.attach(chunk, chunk_size, origin)
	for k in 4:
		await get_tree().physics_frame
	# Halbe Strecke: das reicht als Beweis und laeuft in einem Testlauf.
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	body.add_child(shape)
	body.collision_layer = 4
	body.collision_mask = 1
	add_child_autofree(body)
	body.global_position = Vector3(c.x - 6.0, 1.2, c.y)
	var lowest: float = 0.0
	var frames_on_floor: int = 0
	for i in 700:
		body.velocity.x = 3.0
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
		lowest = minf(lowest, body.global_position.y)
		if body.is_on_floor():
			frames_on_floor += 1
	assert_gt(frames_on_floor, 500, "der Koerper steht auf dem Weg (nicht im Fall)")
	assert_lt(lowest, -3.0, "der Koerper kommt unter die Strasse hinab")


func test_rueckweg_funktioniert() -> void:
	# Eine Treppe, aus der man nicht herauskommt, ist ein Kaefig.
	var acc: Dictionary = _net.shaft_positions[0]
	var c: Vector2 = acc["position"]
	var chunk_size: float = WorldBuilder.get_chunk_size()
	var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(c.x, 0.0, c.y))
	var org: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	var origin := Vector2(org.x, org.z)
	var chunk := Node3D.new()
	add_child_autofree(chunk)
	chunk.position = Vector3(origin.x, 0.0, origin.y)
	ChunkCollision.attach(chunk, chunk_size, origin)
	for k in 4:
		await get_tree().physics_frame
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	body.add_child(shape)
	body.collision_layer = 4
	body.collision_mask = 1
	add_child_autofree(body)
	# Direkt auf die Rampe setzen (kein 20-Meter-Fall in einem Testlauf).
	body.global_position = Vector3(c.x + 12.0, -2.0, c.y)
	for i in 320:
		body.velocity.x = -3.0
		body.velocity.y -= 25.0 * get_physics_process_delta_time()
		body.move_and_slide()
		await get_tree().physics_frame
	assert_gt(body.global_position.y, -1.5, "Rueckweg fuehrt wieder nach oben")
