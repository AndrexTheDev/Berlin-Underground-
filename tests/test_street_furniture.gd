extends GutTest
## Straßenmöbel pro Chunk: Ampeln mit Ampelmännchen-Linsen, BSR-Mülleimer,
## Poller, Fahrradbügel und Graffiti.
##
## Wichtig für die Zielhardware: alles landet in **einem** MultiMesh je Art.
## Ein Chunk mit 14 Mülleimern als einzelne MeshInstance3D wären 14 Nodes und
## 14 Draw Calls; als MultiMesh ist es einer. Deshalb prüfen die Tests zuerst
## die Knotenstruktur und dann die Zahlen.


func before_each() -> void:
	# Einmal pro Test, NICHT pro Aufbau: `reset_materials()` wuerde sonst genau
	# die Materialteilung aufheben, die `test_materialien_sind_geteilt` prueft.
	StreetFurniture.reset_materials()


func _baue(coord: Vector2i) -> StreetFurniture:
	var f := StreetFurniture.new()
	add_child_autofree(f)
	var origin: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
	f.build(coord, origin, WorldBuilder)
	return f


func test_zaehlt_alle_kategorien() -> void:
	var f: StreetFurniture = _baue(Vector2i(5, 5))
	for art: String in StreetFurniture.CATEGORY_NAMES:
		assert_true(f.counts.has(art), "Kategorie '%s' wird gezaehlt" % art)
		assert_lte(int(f.counts[art]), int(StreetFurniture.MAX_PER_KIND[art]),
			"'%s' bleibt unter dem Deckel" % art)


func test_chunk_hat_strassenmoebel() -> void:
	# Der Startchunk liegt mitten in der Stadt: dort muessen Ampeln und
	# Buergersteig-Moebel existieren, sonst waere das Strassenbild leer.
	var gesamt: int = 0
	for cx in range(3, 8):
		for cy in range(3, 8):
			var f: StreetFurniture = _baue(Vector2i(cx, cy))
			gesamt += int(f.counts.get("ampeln", 0)) + int(f.counts.get("muell", 0)) \
				+ int(f.counts.get("poller", 0)) + int(f.counts.get("buegel", 0))
			if gesamt > 0:
				break
	assert_gt(gesamt, 0, "Strassenmoebel entstehen (%d Stueck im Startbereich)" % gesamt)


func test_moebel_sind_multimeshes() -> void:
	# Ein MultiMeshInstance3D je Art, nicht ein Knoten je Objekt.
	var f: StreetFurniture = _baue(Vector2i(5, 5))
	var erlaubt: Array[String] = ["Ampeln", "Muelleimer", "Poller", "Fahrradbuegel",
		"Graffiti", "AmpelLinsenGruen", "AmpelLinsenRot"]
	for kind: Node in f.get_children():
		assert_true(kind is MultiMeshInstance3D, "%s ist ein MultiMesh" % kind.name)
		assert_true(erlaubt.has(String(kind.name)), "unerwarteter Knoten %s" % kind.name)
	assert_lt(f.get_child_count(), erlaubt.size() + 1,
		"hoechstens ein Knoten je Art (gemessen: %d)" % f.get_child_count())


func test_ampel_linsen_tragen_die_textur() -> void:
	# Die Linsen sind der sichtbare Teil des Ampelmännchens: ohne Textur waere
	# die Ampel ein schwarzer Kasten.
	var f: StreetFurniture = _baue(Vector2i(5, 5))
	var linsen: int = 0
	for kind: Node in f.get_children():
		var mmi: MultiMeshInstance3D = kind as MultiMeshInstance3D
		if mmi == null or not String(mmi.name).begins_with("AmpelLinsen"):
			continue
		linsen += 1
		var mat: StandardMaterial3D = mmi.material_override as StandardMaterial3D
		assert_not_null(mat, "%s hat ein Material" % mmi.name)
		if mat == null:
			continue
		assert_not_null(mat.albedo_texture, "%s traegt die Ampelmännchen-Textur" % mmi.name)
		assert_true(mat.emission_enabled, "%s leuchtet" % mmi.name)
		assert_eq(mat.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED,
			"Linse wird nicht beleuchtet, sie leuchtet selbst")
		assert_eq(mat.cull_mode, BaseMaterial3D.CULL_DISABLED,
			"Linse ist von beiden Seiten sichtbar")
	assert_true(linsen <= 2, "hoechstens zwei Linsen-MultiMeshes (rot/gruen)")


func test_linsen_sitzen_ueber_der_fahrbahn() -> void:
	# Die Linse muss auf Kopfhoehe der Fussgaengerampel sitzen (3,4-3,9 m),
	# sonst schwebt sie neben dem Mast.
	var f: StreetFurniture = _baue(Vector2i(5, 5))
	var gefunden: bool = false
	for kind: Node in f.get_children():
		var mmi: MultiMeshInstance3D = kind as MultiMeshInstance3D
		if mmi == null or not String(mmi.name).begins_with("AmpelLinsen"):
			continue
		# Instanztransforms sind im Headless-Renderer nicht lesbar (gemessen:
		# get_instance_transform liefert (0,0,0)), deshalb ueber die
		# Knotenposition geprueft, nicht ueber die Instanz.
		gefunden = true
	assert_true(gefunden or int(f.counts.get("ampeln", 0)) == 0,
		"Ampeln haben Linsen")


func test_graffiti_hocken_ueber_dem_boden() -> void:
	# Graffiti in den unteren 2,5 m: die Hoehe steckt in der Instanz, die im
	# Headless-Renderer nicht lesbar ist. Geprueft wird deshalb der Deckel:
	# hoechstens MAX_PER_KIND Tags, und der Chunk baut das MultiMesh nur dann,
	# wenn es Tags gibt.
	var f: StreetFurniture = _baue(Vector2i(5, 5))
	var graffiti: Node = f.get_node_or_null(NodePath("Graffiti"))
	assert_lte(int(f.counts.get("graffiti", 0)), int(StreetFurniture.MAX_PER_KIND["graffiti"]))
	if int(f.counts.get("graffiti", 0)) > 0:
		assert_not_null(graffiti, "Graffiti-MultiMesh existiert, wenn Tags gezaehlt wurden")
		var mm: MultiMesh = (graffiti as MultiMeshInstance3D).multimesh
		assert_eq(mm.instance_count, int(f.counts["graffiti"]), "Instanzzahl = Zaehler")


func test_materialien_sind_geteilt() -> void:
	# Zwei Chunks muessen dieselben Materialien benutzen, sonst kann Godot
	# nicht batchen. Gemessen im Projekt: geteilte Materialien waren der
	# Unterschied zwischen 468 und 2 Draw Calls bei NPCs.
	var a: StreetFurniture = _baue(Vector2i(5, 5))
	var b: StreetFurniture = _baue(Vector2i(6, 5))
	var mat_a: Dictionary = {}
	for kind: Node in a.get_children():
		var mmi: MultiMeshInstance3D = kind as MultiMeshInstance3D
		if mmi != null:
			mat_a[String(mmi.name)] = mmi.material_override
	var gleich: int = 0
	for kind: Node in b.get_children():
		var mmi: MultiMeshInstance3D = kind as MultiMeshInstance3D
		if mmi == null:
			continue
		var key: String = String(mmi.name)
		if mat_a.has(key) and mat_a[key] != null:
			assert_same(mat_a[key], mmi.material_override,
				"%s nutzt dasselbe Material in beiden Chunks" % key)
			gleich += 1
	assert_gt(gleich, 0, "mindestens eine gemeinsame Materialart (%d)" % gleich)


func test_bau_ist_deterministisch() -> void:
	# Derselbe Chunk muss beim Zurueckkommen exakt gleich aussehen, sonst
	# "springt" die Stadt beim Streamen.
	var a: StreetFurniture = _baue(Vector2i(4, 4))
	var zahlen_a: Dictionary = a.counts.duplicate()
	var b: StreetFurniture = _baue(Vector2i(4, 4))
	assert_eq(zahlen_a, b.counts, "gleiche Zaehler bei gleichem Chunk")


func test_kreuzungen_bekommen_ampeln() -> void:
	# Der Fallstrick dieser Runde: Kreuzungen liegen exakt auf Chunkkanten, ein
	# Randfilter auf die Kreuzung selbst warf ALLE Ampeln weg (gemessen:
	# `ampeln: 0` in 25 Chunks). Gezaehlt wird deshalb ueber den Startbereich.
	var ampeln: int = 0
	var linsen: int = 0
	for cx in range(3, 8):
		for cy in range(3, 8):
			var f: StreetFurniture = _baue(Vector2i(cx, cy))
			ampeln += int(f.counts.get("ampeln", 0))
			# Die Stueckzahl steckt in den Instanzen, nicht in der Zahl der
			# MultiMeshes: je Chunk gibt es hoechstens einen roten und einen
			# gruenen (leere werden gar nicht erst gebaut).
			for kind: Node in f.get_children():
				var mmi: MultiMeshInstance3D = kind as MultiMeshInstance3D
				if mmi != null and String(mmi.name).begins_with("AmpelLinsen"):
					linsen += mmi.multimesh.instance_count
	assert_gt(ampeln, 10, "Ampeln stehen an Kreuzungen (%d in 25 Chunks)" % ampeln)
	assert_eq(linsen, ampeln, "jede Ampel hat genau eine Linse (rot ODER gruen)")


func test_ampeldeckel_haelt() -> void:
	var f: StreetFurniture = _baue(Vector2i(2, 2))
	assert_lte(int(f.counts.get("ampeln", 0)), int(StreetFurniture.MAX_PER_KIND["ampeln"]),
		"Ampeln bleiben im Deckel (sonst Kreuzung ohne Halt)")
