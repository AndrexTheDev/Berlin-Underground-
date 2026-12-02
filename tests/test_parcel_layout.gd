extends GutTest
## Regression: Gebaeudegrundflaechen duerfen sich nicht ueberlappen.
##
## Fund: In der ersten Fassung lag der Parzellenversatz bei bis zu 0.28*lot und
## die halbe Gebaeudebreite bei bis zu 0.39*lot — zusammen 0.67*lot > 0.5*lot.
## Zwei Gebaeude derselben Parzelle steckten dadurch ineinander. Sichtbar wurde
## das erst im Blender/Cycles-Render der echten Chunk-GLBs: schwarze Dachflaechen
## und Z-Fighting an den Fassaden. Dieser Test haelt den Fix fest.

const EPSILON := 0.01


func _overlap(a: Dictionary, b: Dictionary) -> Vector2:
	var ca: Vector3 = a["center"]
	var cb: Vector3 = b["center"]
	var sa: Vector2 = a["size"]
	var sb: Vector2 = b["size"]
	var ox: float = minf(ca.x + sa.x * 0.5, cb.x + sb.x * 0.5) - maxf(ca.x - sa.x * 0.5, cb.x - sb.x * 0.5)
	var oz: float = minf(ca.z + sa.y * 0.5, cb.z + sb.y * 0.5) - maxf(ca.z - sa.y * 0.5, cb.z - sb.y * 0.5)
	return Vector2(ox, oz)


func test_no_building_footprints_overlap() -> void:
	var offenders: Array[String] = []
	var total := 0
	for cx in WorldBuilder.get_grid_dim():
		for cy in WorldBuilder.get_grid_dim():
			var parcels: Array[Dictionary] = WorldBuilder.get_parcels(cx, cy)
			total += parcels.size()
			for i in parcels.size():
				for j in range(i + 1, parcels.size()):
					var ov := _overlap(parcels[i], parcels[j])
					if ov.x > EPSILON and ov.y > EPSILON:
						offenders.append(
							"chunk(%d,%d) #%d/#%d overlap %.2f x %.2f m"
							% [cx, cy, i, j, ov.x, ov.y]
						)
	assert_eq(offenders.size(), 0, "Ueberlappende Grundflaechen: %s" % [offenders])
	assert_gt(total, 700, "Welt sollte weiterhin ~750 Gebaeude enthalten")


func test_buildings_stay_inside_their_lot() -> void:
	var inner: float = WorldBuilder.CHUNK_SIZE - (WorldBuilder.STREET_WIDTH + WorldBuilder.SIDEWALK_WIDTH * 2.0)
	var half: float = inner * 0.5
	var outside := 0
	for cx in WorldBuilder.get_grid_dim():
		for cy in WorldBuilder.get_grid_dim():
			var origin: Vector3 = WorldBuilder.chunk_to_world(cx, cy)
			for p in WorldBuilder.get_parcels(cx, cy):
				var c: Vector3 = p["center"]
				var s: Vector2 = p["size"]
				if (
					c.x - s.x * 0.5 < origin.x - half - EPSILON
					or c.x + s.x * 0.5 > origin.x + half + EPSILON
					or c.z - s.y * 0.5 < origin.z - half - EPSILON
					or c.z + s.y * 0.5 > origin.z + half + EPSILON
				):
					outside += 1
	assert_eq(outside, 0, "Gebaeude ragen in den Strassenraum (Baublock verletzt)")


func test_parcel_layout_is_deterministic() -> void:
	# GDScript und tools/build_chunks.py muessen identisch streuen, sonst driften
	# gebackene GLBs und Laufzeit-Welt auseinander.
	var first: Array[Dictionary] = WorldBuilder.get_parcels(4, 4)
	var second: Array[Dictionary] = WorldBuilder.get_parcels(4, 4)
	assert_eq(first.size(), second.size())
	for i in first.size():
		assert_almost_eq(first[i]["center"].x, second[i]["center"].x, 0.0001)
		assert_almost_eq(first[i]["center"].z, second[i]["center"].z, 0.0001)
		assert_almost_eq(first[i]["size"].x, second[i]["size"].x, 0.0001)
		assert_almost_eq(first[i]["size"].y, second[i]["size"].y, 0.0001)


## Kreuzvergleich mit der Python-Back-Pipeline.
##
## Fund: Die erste Fassung nutzte in Python einen xorshift32-RNG und in GDScript
## Godots PCG32. Zusaetzlich zog GDScript einen Extra-Wert fuer `yaw`. Folge:
## 797 Gebaeude in der Laufzeit gegenueber 791 in den gebackenen GLBs, 80 von
## 100 Chunks mit abweichender Belegung. Die Welt im Spiel sah also anders aus
## als das, was Blender gerendert und was der Streamer geladen hat.
##
## Seit dem Fix portiert tools/build_chunks.py PCG32 bitgenau (inkl. float32-
## Rundung von real_t). Diese Pruefsummen stammen aus dem Python-Lauf und
## schlagen fehl, sobald eine Seite wieder abweicht.
##
## Neu abgeleitet nach der Chunk-Ursprungs-Korrektur (2026-12-02): die
## Parzellenplätze liegen jetzt auf den Baublöcken ZWISCHEN den Straßen statt
## auf den Straßenachsen. Dadurch sind zwei vorher leere Blockmitten bebaubar
## geworden — 753 statt 763 Gebäude. GDScript und Python liefern identisch 753.
const PY_CHECKSUMS := {
	Vector2i(0, 0): 7,
	Vector2i(4, 4): 7,
	Vector2i(9, 9): 5,
}


func test_layout_matches_python_bake_pipeline() -> void:
	var mismatched: Array[String] = []
	for coord in PY_CHECKSUMS:
		var parcels: Array[Dictionary] = WorldBuilder.get_parcels(coord.x, coord.y)
		if parcels.size() != PY_CHECKSUMS[coord]:
			mismatched.append(
				"chunk(%d,%d): GDScript %d / Python %d"
				% [coord.x, coord.y, parcels.size(), PY_CHECKSUMS[coord]]
			)
	assert_eq(mismatched.size(), 0, "Layout driftet gegenueber dem GLB-Bake: %s" % [mismatched])


func test_total_building_count_matches_bake() -> void:
	var total := 0
	for cx in WorldBuilder.get_grid_dim():
		for cy in WorldBuilder.get_grid_dim():
			total += WorldBuilder.get_parcels(cx, cy).size()
	assert_eq(total, 753, "Gesamtzahl Gebaeude muss dem Bake entsprechen (tools/build_chunks.py)")


## Regression: Bebauung und Strassennetz muessen dasselbe Raster benutzen.
##
## Fund vom 2026-12-02: `chunk_to_world()` legte die Chunk-Mitte GENAU auf die
## Strassenachse (-750, -600, …, 600) — die Parzellenrechnung geht aber davon
## aus, dass der Chunk-RAND die Strasse ist. Ergebnis: **46 von 74 Gebaeuden
## standen in der Fahrbahn**, mit bis zu 6,8 m Ueberstand. Die Strassen waren
## nur auf einer 0,1 m breiten Linie begehbar, Buerger blieben an Fassaden
## haengen und Polizisten kamen nicht durch.
func test_no_building_intrudes_into_the_carriageway() -> void:
	var half_street: float = WorldBuilder.STREET_WIDTH * 0.5
	var offenders: int = 0
	var worst: float = 0.0
	for cx in WorldBuilder.get_grid_dim():
		for cy in WorldBuilder.get_grid_dim():
			for p in WorldBuilder.get_parcels(cx, cy):
				var c: Vector3 = p["center"]
				var s: Vector2 = p["size"]
				# Kuerzester Abstand jeder Gebäudekante zur naechsten Strassenachse.
				for axis in ["x", "z"]:
					var centre: float = c.x if axis == "x" else c.z
					var extent: float = s.x if axis == "x" else s.y
					var line: float = roundf(centre / WorldBuilder.CHUNK_SIZE) * WorldBuilder.CHUNK_SIZE
					var gap: float = absf(centre - line) - extent * 0.5
					if gap < half_street - 0.001:
						offenders += 1
						worst = maxf(worst, half_street - gap)
	assert_eq(offenders, 0,
		"Gebaeude ragen in die Fahrbahn (schlimmster Ueberstand %.2f m)" % worst)


func test_chunk_origin_sits_between_streets() -> void:
	# Chunk-Mitten muessen in den Blockmitten liegen, nicht auf den Strassen.
	for cx in WorldBuilder.get_grid_dim():
		var origin: Vector3 = WorldBuilder.chunk_to_world(cx, 0)
		var offset: float = absf(origin.x - roundf(origin.x / WorldBuilder.CHUNK_SIZE) * WorldBuilder.CHUNK_SIZE)
		assert_almost_eq(offset, WorldBuilder.CHUNK_SIZE * 0.5, 0.01,
			"Chunk %d liegt auf der Strassenachse statt in der Blockmitte" % cx)
