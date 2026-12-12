extends GutTest
## Regression: Gebaeude sind keine nackten Quader mehr.
##
## Fund (2026-12-02): jedes Gebaeude war ein `BoxMesh` mit 12 Dreiecken und
## einer Putztextur — keine Fenster, kein Sockel, kein Dachabschluss. Der
## Kopfkommentar in `chunk_generator.gd` versprach "Fassaden-Detail nur fuer
## Gebaeude nahe der Chunkmitte"; eine solche Funktion gab es nicht.
##
## Bei 17 m Hoehe und 40 m Breite ist das 680 qm Putz ohne ein einziges
## Fenster. Diese Tests halten fest, dass Detail da ist — und dass es nicht
## aus dem Ruder laeuft.

const GEN := "res://scripts/world/chunk_generator.gd"


func _gen() -> GDScript:
	return load(GEN) as GDScript


func test_fassade_hat_fenster_und_sockel() -> void:
	var cg: GDScript = _gen()
	var mesh: ArrayMesh = cg.call("_build_facade_mesh", 47.2, 43.9, 21.5, &"altbau")
	assert_not_null(mesh, "Fassaden-Mesh wird gebaut")
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_gt(verts.size(), 24, "mehr als ein Quader (24 Vertices), sind %d" % verts.size())
	assert_true(arrays[Mesh.ARRAY_NORMAL] != null, "Normalen vorhanden")
	assert_true(arrays[Mesh.ARRAY_TEX_UV] != null, "UVs vorhanden")


func test_fassade_bleibt_normiert() -> void:
	# Das Mesh MUSS 1x1x1 bleiben: ein Instanz-Transform skaliert es auf jede
	# Parzelle. Waere es in Metern gebaut, waeren alle Haeuser gleich gross.
	var cg: GDScript = _gen()
	var mesh: ArrayMesh = cg.call("_build_facade_mesh", 47.2, 43.9, 21.5, &"plattenbau")
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bb := AABB(verts[0], Vector3.ZERO)
	for v: Vector3 in verts:
		bb = bb.expand(v)
	assert_almost_eq(bb.size.x, 1.0, 0.001)
	assert_almost_eq(bb.size.y, 1.0, 0.001)
	assert_almost_eq(bb.size.z, 1.0, 0.001)
	assert_almost_eq(bb.position.y, -0.5, 0.001, "Ursprung im Zentrum")


func test_fensterquad_ist_billiger_als_eine_box() -> void:
	# Ein Fenster braucht keine Tiefe. Als Box kostete es 12 Dreiecke, als
	# Quad 2 — bei 472 Fenstern je Kachel ist das der Unterschied zwischen
	# 5.664 und 944 Dreiecken.
	var cg: GDScript = _gen()
	var quad: Mesh = cg.call("_unit_quad")
	assert_not_null(quad, "Fensterquad existiert")
	var verts: PackedVector3Array = (quad as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), 6, "6 Vertices = 2 Dreiecke")
	# Es muss in der XY-Ebene liegen (z = 0); die Instanz-Transforms drehen es.
	for v: Vector3 in verts:
		assert_almost_eq(v.z, 0.0, 0.0001)


func test_einheitswuerfel_ist_geteilt() -> void:
	# Sockel und Attika teilen sich ein Mesh — sonst entstehen zwei
	# Ressourcen fuer dieselbe Geometrie.
	var cg: GDScript = _gen()
	var a: Mesh = cg.call("_unit_box")
	var b: Mesh = cg.call("_unit_box")
	assert_same(a, b, "derselbe Wuerfel wird wiederverwendet")


func test_stile_haben_unterscheidbare_farben() -> void:
	var cg: GDScript = _gen()
	var gesehen: Array[Color] = []
	for style: StringName in [&"altbau", &"klinker", &"plattenbau"]:
		var c: Color = cg.call("fassade_farben", style)
		assert_gt(c.s, 0.0, "%s hat eine Farbe" % style)
		for g: Color in gesehen:
			assert_gt(absf(c.r - g.r) + absf(c.g - g.g) + absf(c.b - g.b), 0.05,
				"%s ist von den anderen unterscheidbar" % style)
		gesehen.append(c)


func test_chunk_generator_preserves_building_facade_and_collision_nodes() -> void:
	var chunk := ChunkGenerator.new()
	add_child_autofree(chunk)
	chunk.coord = Vector2i(4, 4)
	chunk.chunk_root = Node3D.new()
	chunk.add_child(chunk.chunk_root)
	chunk._build_buildings()

	assert_eq(chunk.building_count, 9, "Parzellenanzahl bleibt unveraendert")
	var buildings: Array = chunk.chunk_root.find_children(
		"Buildings_*", "MultiMeshInstance3D", true, false)
	assert_gt(buildings.size(), 0, "Haus-MultiMeshes werden gebaut")
	var sockel := chunk.chunk_root.get_node_or_null("Sockel") as MultiMeshInstance3D
	var attika := chunk.chunk_root.get_node_or_null("Attika") as MultiMeshInstance3D
	assert_not_null(sockel, "Sockel-Details bleiben Teil der Chunk-Geometrie")
	assert_not_null(attika, "Attika-Details bleiben Teil der Chunk-Geometrie")
	if sockel != null and sockel.multimesh != null:
		assert_eq(sockel.multimesh.instance_count, chunk.building_count)
	if attika != null and attika.multimesh != null:
		assert_eq(attika.multimesh.instance_count, chunk.building_count)

	var bodies: Array = chunk.chunk_root.get_node("BuildingCollision").get_children()
	assert_eq(bodies.size(), chunk.building_count,
		"jede Parzelle behaelt ihren Kollisionskoerper")
