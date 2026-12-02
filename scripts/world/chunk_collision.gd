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


## Baut die Kollision unter ein instanziiertes Chunk-GLB.
## Rueckgabe: Anzahl der erzeugten StaticBody3D (Boden mitgezaehlt).
static func attach(chunk: Node3D, chunk_size: float) -> int:
	if chunk == null:
		return 0
	var bodies := Node3D.new()
	bodies.name = "Collision"
	chunk.add_child(bodies)

	var count: int = 0
	count += _add_ground(bodies, chunk_size)
	count += _add_buildings(bodies, chunk)
	return count


static func _add_ground(parent: Node3D, chunk_size: float) -> int:
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = STATIC_LAYER
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(chunk_size, GROUND_THICKNESS, chunk_size)
	shape.shape = box
	# Oberkante bei y = 0: die gebackene Bodenplatte liegt exakt auf y = 0.
	shape.position = Vector3(0, -GROUND_THICKNESS * 0.5, 0)
	body.add_child(shape)
	parent.add_child(body)
	return 1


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
