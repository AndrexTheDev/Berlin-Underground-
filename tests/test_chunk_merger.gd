extends GutTest
## Roadmap 3.4 — Static Mesh Merger: Einzelmeshes eines GLB-Chunks zusammenfassen.
##
## Ausgangslage: die prozeduralen Chunks erzeugen ihre Gebaeude als MultiMesh,
## die gebackenen GLB-Chunks kommen mit einer MeshInstance3D je Gebaeude. Im
## laufenden Spiel waren 77 von 126 sichtbaren Meshes genau solche Einzelmeshes.

const ChunkAssets := preload("res://tests/chunk_assets.gd")

const CHUNK_PATH: String = "res://worlds/chunks/chunk_0_1.glb"
const CHUNK_POS: Vector3 = Vector3(150.0, 0.0, -300.0)


func _make_chunk() -> Node3D:
	# Ohne gebackene Chunks gibt es nichts zu mergen: `load()` liefert null und
	# die Aufrufer stuerben an `find_children` auf null. Die Tests rufen vorher
	# `ChunkAssets.ready()`; hier nur die Absicherung.
	if not ResourceLoader.exists(CHUNK_PATH):
		return null
	var root := Node3D.new()
	root.position = CHUNK_POS
	add_child_autofree(root)
	var chunk: Node3D = load(CHUNK_PATH).instantiate()
	root.add_child(chunk)
	chunk.position = CHUNK_POS
	return chunk


func _aabb_all(node: Node) -> AABB:
	var out := AABB()
	var first := true
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		if first:
			out = box
			first = false
		else:
			out = out.merge(box)
	return out


func test_merge_fasst_meshes_zusammen() -> void:
	if not ChunkAssets.ready(self):
		return
	var chunk: Node3D = _make_chunk()
	await get_tree().process_frame
	var vorher: int = chunk.find_children("*", "MeshInstance3D", true, false).size()
	assert_gt(vorher, ChunkMerger.MIN_MESHES, "der Chunk hat genug Einzelmeshes")
	var stats: Dictionary = ChunkMerger.merge_chunk(chunk)
	var nachher: int = chunk.find_children("*", "MeshInstance3D", true, false).size()
	assert_eq(int(stats["meshes_before"]), vorher, "gezaehlt wird, was da ist")
	assert_lt(nachher, vorher, "weniger Meshes nach dem Merge")
	assert_eq(nachher, 1, "alle Flaechen in einem Mesh")
	assert_eq(int(stats["merged"]), vorher, "alle Meshes wurden zusammengefasst")


func test_merge_verschiebt_die_geometrie_nicht() -> void:
	if not ChunkAssets.ready(self):
		return
	# Der Merger backt WELTtransformen in die Vertices. Ohne Gegenrechnung ueber
	# die inverse Welttransform des Chunk-Knotens springt die Geometrie um die
	# Chunkposition. Die Bounding-Box ist der billigste Beweis dagegen.
	var chunk: Node3D = _make_chunk()
	await get_tree().process_frame
	var vorher := _aabb_all(chunk)
	ChunkMerger.merge_chunk(chunk)
	await get_tree().process_frame
	var nachher := _aabb_all(chunk)
	assert_almost_eq(nachher.position.x, vorher.position.x, 0.05, "X bleibt")
	assert_almost_eq(nachher.position.y, vorher.position.y, 0.05, "Y bleibt")
	assert_almost_eq(nachher.position.z, vorher.position.z, 0.05, "Z bleibt")
	assert_almost_eq(nachher.size.x, vorher.size.x, 0.05, "Breite bleibt")
	assert_almost_eq(nachher.size.y, vorher.size.y, 0.05, "Hoehe bleibt")
	assert_almost_eq(nachher.size.z, vorher.size.z, 0.05, "Tiefe bleibt")


func test_merge_laesst_knoten_mit_kindern_in_ruhe() -> void:
	# Ein Mesh mit eigenem Kind (LOD-Kette, Effekt) darf NICHT verschwinden: beim
	# Zusammenfassen bliebe nur die Wurzelgeometrie uebrig.
	var root := Node3D.new()
	add_child_autofree(root)
	for i in 10:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.position = Vector3(float(i) * 3.0, 0.0, 0.0)
		root.add_child(mi)
		if i == 0:
			var child := MeshInstance3D.new()
			child.mesh = BoxMesh.new()
			mi.add_child(child)
	var stats: Dictionary = ChunkMerger.merge_chunk(root)
	# Eltern UND Kind bleiben: der Merger sperrt den ganzen Teilbaum. Frueher
	# wurde das Kind mitverschmolzen und seine Geometrie ging verloren
	# (gemessen: 10 statt 9 zusammengefasst).
	assert_eq(int(stats["skipped"]), 2, "Elternknoten und Kind werden uebersprungen")
	assert_eq(int(stats["merged"]), 9, "die anderen neun werden zusammengefasst")
	var kept_with_child := 0
	var kept_child := 0
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.get_child_count() > 0:
			kept_with_child += 1
		if mi.get_parent() is MeshInstance3D:
			kept_child += 1
	assert_eq(kept_with_child, 1, "der Elternknoten existiert noch")
	assert_eq(kept_child, 1, "das Kind-Mesh existiert noch")


func test_kollision_entsteht_vor_dem_merge() -> void:
	if not ChunkAssets.ready(self):
		return
	# Die Kollision baut eine Box JE MESH (`ChunkCollision._add_buildings`). Nach
	# dem Merge gibt es nur noch ein Mesh — in umgekehrter Reihenfolge bekaeme
	# der ganze Chunk EINE einzige Box (gemessen: 1 statt 9 Bodies). Die
	# Reihenfolge in `ChunkStreamer._add_chunk_node` ist deshalb keine
	# Geschmacksfrage, sondern Bedingung. Dieser Test haelt sie fest.
	var pos := Vector3(150.0, 0.0, -300.0)
	var world := Node3D.new()
	add_child_autofree(world)
	var chunk: Node3D = load(CHUNK_PATH).instantiate()
	chunk.position = pos
	world.add_child(chunk)
	ChunkCollision.attach(chunk, WorldBuilder.get_chunk_size(), Vector2(pos.x, pos.z))
	for i in 3:
		await get_tree().physics_frame
	var vorher: int = chunk.find_children("Body_*", "StaticBody3D", true, false).size()
	assert_gt(vorher, 3, "die Kollision hat eine Box je Gebaeude")
	ChunkMerger.merge_chunk(chunk)
	await get_tree().physics_frame
	var nachher: int = chunk.find_children("Body_*", "StaticBody3D", true, false).size()
	assert_eq(nachher, vorher, "der Merge loescht keine Kollisionskoerper")


func test_kollision_bleibt_erhalten() -> void:
	if not ChunkAssets.ready(self):
		return
	# Der Merge arbeitet nur auf Meshes; die Kollision haengt an eigenen
	# StaticBodies. Nach dem Merge muss ein Strahl nach unten weiter treffen.
	var world := Node3D.new()
	add_child_autofree(world)
	var chunk: Node3D = load(CHUNK_PATH).instantiate()
	chunk.position = CHUNK_POS
	world.add_child(chunk)
	ChunkCollision.attach(chunk, WorldBuilder.get_chunk_size(),
		Vector2(CHUNK_POS.x, CHUNK_POS.z))
	for i in 4:
		await get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = get_viewport().get_world_3d().direct_space_state
	var probe: Vector3 = CHUNK_POS + Vector3(-50.0, 60.0, 40.0)
	var hit_before: Dictionary = space.intersect_ray(
		PhysicsRayQueryParameters3D.create(probe, probe + Vector3.DOWN * 120.0))
	ChunkMerger.merge_chunk(chunk)
	await get_tree().physics_frame
	var hit_after: Dictionary = space.intersect_ray(
		PhysicsRayQueryParameters3D.create(probe, probe + Vector3.DOWN * 120.0))
	assert_false(hit_before.is_empty(), "vor dem Merge trifft der Strahl")
	assert_false(hit_after.is_empty(), "nach dem Merge trifft der Strahl weiterhin")
	assert_almost_eq((hit_after["position"] as Vector3).y,
		(hit_before["position"] as Vector3).y, 0.05, "gleiche Aufschlagshoehe")
