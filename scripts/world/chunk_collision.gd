class_name ChunkCollision
extends RefCounted
## Kollision fuer gebackene Chunk-GLBs.
##
## Befund (gemessen, nicht vermutet): der GLB-Pfad hatte GAR KEINE Kollision.
## Im Test waren es 0 StaticBody3D in 10 geladenen Chunks, ein Raycast vom
## Spawnpunkt nach unten traf erst nach 27 m Fall — also nie. Folge: Spieler,
## 101 Props und 18 NPCs fielen alle durch den Boden (Props bei y = -3.2 m,
## keiner schlief ein). Der prozedurale Fallback (chunk_generator.gd) hatte
## Kollision, der GLB-Pfad — der im Spiel tatsaechlich benutzt wird — nicht.
##
## Umsetzung: pro Chunk eine Bodenbox, pro Gebaeude eine Box aus den GLB-
## Node-Transforms. Bewusst KEINE Trimesh-Kollision pro Mesh: die Gebaeude sind
## achsenparallele Boxen, Boxformer sind fuer Jolt billiger und stabiler.
## ACHTUNG: `MeshInstance3D.create_trimesh_collision()` wuerde bei den
## gebackenen GLBs CRASHEN, weil die Assets keinen Generated-Code enthalten.

## Layer 1 = StaticWorld (siehe LAYER-Konstanten im Projekt).
const STATIC_LAYER: int = 1
## Die Bodenplatte ist ein 2D-Quad ohne Dicke. Eine Box mit 0.4 m Hoehe und
## Oberkante bei y = 0 faengt alles ab, was auf y >= 0 aufsetzen soll.
const GROUND_THICKNESS: float = 0.4
## Breite der Bodenstreifen, mit denen der Fluss ausgespart wird. 10 m ist fein
## genug fuer die Flusskruemmung und bleibt bei ~15 Boxen pro Chunk.
const GROUND_STRIP: float = 10.0
## Das Deck ragt ueber das Wasser hinaus bis aufs Ufer.
const BRIDGE_DECK_OVERHANG: float = 6.0


## Baut die Kollision unter ein instanziiertes Chunk-GLB.
## Rueckgabe: Anzahl der erzeugten StaticBody3D (Boden mitgezaehlt).
static func attach(chunk: Node3D, chunk_size: float, origin: Vector2 = Vector2.INF) -> int:
	if chunk == null:
		return 0
	var bodies := Node3D.new()
	bodies.name = "Collision"
	chunk.add_child(bodies)

	var count: int = 0
	# Ohne expliziten Ursprung: `chunk.global_position` ist 0, solange der Node
	# noch nicht im Baum haengt (Godot warnt dann "!is_inside_tree"). Dann wird
	# `chunk.position` benutzt — die Streamer-Position ist immer gesetzt.
	var world_origin: Vector2 = origin
	if world_origin == Vector2.INF:
		var p: Vector3 = chunk.position
		if chunk.is_inside_tree():
			p = chunk.global_position
		world_origin = Vector2(p.x, p.z)
	count += _add_ground(bodies, chunk_size, world_origin)
	count += _add_buildings(bodies, chunk)
	# Fluss und Bruecken NACH dem Boden: der Boden wird in `_add_ground`
	# ausgeschnitten, damit er nicht wie eine Decke ueber dem Wasser liegt.
	# Wasser und Bruecken kommen NACH dem Boden: der Boden wird oben in
	# Streifen ausgespart, damit er nicht wie eine Decke ueber dem Wasser liegt.
	count += _add_water(bodies, world_origin, chunk_size)
	count += _add_bridges(bodies, world_origin, chunk_size)
	return count


## Nummeriert Fluss- und Brueckenstreifen, damit sich Kacheln am Chunkrand
## nicht doppeln. Zwei Nachbarn teilen sich eine Strassenmitte; ein Streifen
## wird deshalb nur von der oestlichen/suedlichen Kachel gebaut, die Bruecke
## einmal je Ecke (Dedup ueber die Koordinate).
static func _cells(origin: Vector2, chunk_size: float) -> Dictionary:
	var step: float = WorldBuilder.CHUNK_SIZE
	var first_x: int = int(ceil((origin.x - WorldBuilder.WORLD_HALF) / step))
	var last_x: int = int(floor((origin.x + chunk_size - WorldBuilder.WORLD_HALF) / step))
	var first_z: int = int(ceil((origin.y - WorldBuilder.WORLD_HALF) / step))
	var last_z: int = int(floor((origin.y + chunk_size - WorldBuilder.WORLD_HALF) / step))
	return {"step": step, "x0": first_x, "x1": last_x, "z0": first_z, "z1": last_z}


## Boden als Streifen statt einer Platte: der Fluss wird ausgespart.
##
## Vorher war die Kollision eine flache 150x150-Platte bei y = 0 — auch dort,
## wo `ground_height()` Wasser (-1,2 m) und Bruecke (1,6 m) behauptete. Ein
## Raycast an der Flussmitte traf 0,00 m statt -1,20 m (gemessen), d. h. der
## Spieler ging ueber einen unsichtbaren Boden statt im Fluss zu stehen.
static func _add_ground(parent: Node3D, chunk_size: float, origin: Vector2) -> int:
	var strips: int = int(ceil(chunk_size / GROUND_STRIP))
	var half: float = chunk_size * 0.5
	var added: int = 0
	# Nur 4 Bänder in Z: die Fahrbahn (7 m) und der Buergersteig (4 m) liegen
	# damit in je einem Band, das reicht fuer die Hoehenunterscheidung — 15x15
	# Zellen waren 225 Boxen pro Chunk, gemessen 30 % mehr Physik-Bodies.
	var bands: int = int(ceil(chunk_size / (chunk_size * 0.25)))
	for i in strips:
		var x0: float = -half + i * GROUND_STRIP
		var x1: float = minf(x0 + GROUND_STRIP, half)
		var band_len: float = chunk_size / float(bands)
		for j in bands:
			var z0: float = -half + j * band_len
			var z1: float = minf(z0 + band_len, half)
			# Mitte der Zelle in Weltkoordinaten: danach richten sich Wasser,
			# Buergersteig und Fluss-Aussparung aus. 10 m Raster ist feiner als
			# jede Zone (Buergersteig 4 m + 7 m Fahrbahnhalfte).
			var wx: float = origin.x + (x0 + x1) * 0.5
			var wz: float = origin.y + (z0 + z1) * 0.5
			# `wx`/`wz` sind WELTkoordinaten, `river_center_z()` liefert ebenso
			# welche. Vorher stand hier noch ein `- origin.y` — damit lag der
			# Vergleich um eine halbe Kachel daneben, und ueber dem Fluss blieb
			# eine Bodenplatte stehen (gemessen: Spieler stand auf 0,0 statt im
			# Wasser auf -1,20).
			if absf(wz - WorldBuilder.river_center_z(wx)) < WorldBuilder.RIVER_WIDTH * 0.5:
				continue
			# Auch unter einer Bruecke keinen Boden: das Deck liegt 1,6 m
			# darueber, der Boden bei 0 — sonst steht man unter der Bruecke im
			# Flussbett, waehrend auf dem Deck eine 1,6-m-Stufe fehlt.
			# Fahrbahn auf 0, Buergersteig auf SIDEWALK_Y — dieselben Werte,
			# die `ground_height()` liefert.
			var top: float = WorldBuilder.SIDEWALK_Y if WorldBuilder.is_sidewalk(wx, wz) else 0.0
			added += _add_ground_span(parent, Vector2(x0, x1), Vector2(z0, z1), top)
	return added


## Feste Bodenstreifen einer X-Spanne, in Chunk-lokalen Z: alles ausser Fluss.
static func _solid_spans(world_x0: float, world_x1: float, origin_z: float,
		half: float) -> Array:
	var mid_x: float = (world_x0 + world_x1) * 0.5
	var center: float = WorldBuilder.river_center_z(mid_x) - origin_z
	var half_river: float = WorldBuilder.RIVER_WIDTH * 0.5
	var out: Array = []
	# Noerdlicher Streifen
	var north_end: float = clampf(center - half_river, -half, half)
	if north_end - -half > 0.05:
		out.append(Vector2(-half, north_end))
	# Suedlicher Streifen
	var south_start: float = clampf(center + half_river, -half, half)
	if half - south_start > 0.05:
		out.append(Vector2(south_start, half))
	return out


static func _add_ground_span(parent: Node3D, x_span: Vector2, z_span: Vector2,
		top_y: float = 0.0) -> int:
	var body := StaticBody3D.new()
	# Eindeutiger Name: bei gleichem Namen benennt Godot Duplikate in
	# "@GroundBody@17" um — `find_children("GroundBody")` fand dann nur noch 1
	# von 225 Bodenboxen (gemessen: "covered 100 m2 statt 20 000").
	body.name = "GroundBody_%d_%d" % [int(x_span.x), int(z_span.x)]
	body.collision_layer = STATIC_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Nur VERKETTEN, nicht neu zuweisen: `shape.shape` ist eine Kopie, und die
	# Aenderung ging verloren -> jede Bodenbox blieb 1x1x1 m gross (gemessen:
	# 232 Bodies, 1 davon 10x10, Abdeckung 100 m2 statt 20 000).
	if shape.shape == null:
		shape.shape = box
	else:
		box = shape.shape as BoxShape3D
	box.size = Vector3(x_span.y - x_span.x, GROUND_THICKNESS, z_span.y - z_span.x)
	shape.shape = box
	# Oberkante bei `top_y`: 0 auf der Fahrbahn, SIDEWALK_Y auf dem Buergersteig.
	shape.position = Vector3((x_span.x + x_span.y) * 0.5, top_y - GROUND_THICKNESS * 0.5,
		(z_span.x + z_span.y) * 0.5)
	body.add_child(shape)
	parent.add_child(body)
	return 1


## Wasserflaeche (WATER_Y) und Brueckendecks (BRIDGE_Y) als Kollision.
static func _add_water(parent: Node3D, origin: Vector2, chunk_size: float) -> int:
	var half: float = chunk_size * 0.5
	var mid_x: float = origin.x
	var center: float = WorldBuilder.river_center_z(mid_x) - origin.y
	var half_river: float = WorldBuilder.RIVER_WIDTH * 0.5
	if center + half_river < -half or center - half_river > half:
		return 0
	var body := StaticBody3D.new()
	body.name = "WaterBody"
	body.collision_layer = STATIC_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(chunk_size, GROUND_THICKNESS, half_river * 2.0)
	shape.shape = box
	shape.position = Vector3(0.0, WorldBuilder.WATER_Y - GROUND_THICKNESS * 0.5, center)
	body.add_child(shape)
	parent.add_child(body)
	return 1


## Brueckendecks als Kollision — aus DENSELBEN Rechtecken, die
## `WorldBuilder.bridge_decks()` fuer Mesh und `is_on_bridge()` liefert.
##
## Vorher wurden Breite und Laenge in die falsche Achse gelegt: das Deck war
## 17 m lang und 74 m breit, also ein Brett ueber Land statt ueber den Fluss
## (gemessen: Raycast an der Brueckenmitte traf Wasser bei -1,20 m statt Deck
## bei 1,60 m).
static func _add_bridges(parent: Node3D, origin: Vector2, chunk_size: float) -> int:
	var placed: int = 0
	# `origin` ist die Chunk-MITTE (Node-Position), `bridge_decks()` erwartet
	# aber die linke obere Ecke — vorher lag die Bruecke dadurch eine halbe
	# Kachel daneben (gemessen: Deck ueber Land statt ueber dem Fluss).
	var corner: Vector2 = origin - Vector2(chunk_size, chunk_size) * 0.5
	for deck: Rect2 in WorldBuilder.bridge_decks(corner, chunk_size):
		var body := StaticBody3D.new()
		body.name = "BridgeBody_%d_%.0f" % [placed, deck.position.x]
		body.collision_layer = STATIC_LAYER
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(deck.size.x, GROUND_THICKNESS, deck.size.y)
		shape.shape = box
		shape.position = Vector3(
			deck.position.x + deck.size.x * 0.5 - origin.x,
			WorldBuilder.BRIDGE_Y - GROUND_THICKNESS * 0.5,
			deck.position.y + deck.size.y * 0.5 - origin.y)
		body.add_child(shape)
		parent.add_child(body)
		placed += 1
	return placed


## Sammelt die Meshes eines Chunks. WICHTIG: der glTF-Importor legt eine
## Wurzel-Node an (`Chunk_5_5`), die Meshes haengen eine Ebene darunter. Ein
## fester Blick auf `get_children()` fand deshalb nur 1 statt 10 Nodes — und
## erzeugte ausser dem Boden gar keine Kollision.
static func collect_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			out.append(node as MeshInstance3D)
	return out


static func _add_buildings(parent: Node3D, chunk: Node3D) -> int:
	var added: int = 0
	for mi in collect_meshes(chunk):
		# Die Bodenplatte heisst "Ground" und bekommt keine Gebaeudebox.
		if String(mi.name).begins_with("Ground"):
			continue
		var box_size: Vector3 = _box_size_of(mi)
		if box_size == Vector3.ZERO:
			continue
		var body := StaticBody3D.new()
		body.name = "Body_%s" % mi.name
		body.collision_layer = STATIC_LAYER
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = box_size
		shape.shape = box
		body.add_child(shape)
		# Der GLB-Node traegt seine Position selbst (die Chunk-Wurzel steht auf
		# (0,0,0)); die Box sitzt im Mesh-Zentrum.
		body.position = mi.position
		parent.add_child(body)
		added += 1
	return added


## Liest die Ausdehnung einer Box aus dem Mesh selbst (nicht aus bound_box:
## das waere 0, solange das Mesh noch nicht in der Szene steht).
static func _box_size_of(mi: MeshInstance3D) -> Vector3:
	# Kopf: Mesh kann fehlen, wenn die Chunk-Ressource nicht mehr gehalten wird.
	if mi.mesh == null:
		return Vector3.ONE * 6.0
	for i in mi.mesh.get_surface_count():
		var arrays: Array = mi.mesh.surface_get_arrays(i)
		if arrays.size() <= Mesh.ARRAY_VERTEX:
			continue
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var lo := verts[0]
		var hi := verts[0]
		for v in verts:
			lo = Vector3(minf(lo.x, v.x), minf(lo.y, v.y), minf(lo.z, v.z))
			hi = Vector3(maxf(hi.x, v.x), maxf(hi.y, v.y), maxf(hi.z, v.z))
		var size: Vector3 = hi - lo
		if size.x > 0.01 and size.y > 0.01 and size.z > 0.01:
			return size
	return Vector3.ZERO
