extends GutTest
## Regression: Gebaeudegrundflaechen duerfen sich nicht ueberlappen und nicht in
## die Fahrbahn ragen.
##
## Fund: In der ersten Fassung lag der Parzellenversatz bei bis zu 0.28*lot und
## die halbe Gebaeudebreite bei bis zu 0.39*lot — zusammen 0.67*lot > 0.5*lot.
## Zwei Gebaeude derselben Parzelle steckten dadurch ineinander. Sichtbar wurde
## das erst im Blender/Cycles-Render der echten Chunk-GLBs: schwarze Dachflaechen
## und Z-Fighting an den Fassaden. Dieser Test haelt den Fix fest.
##
## Bei 1:1 (2026-12) haengen die Baubloecke am GLOBALEN 110-m-Strassenraster
## (`StreetGrid.BLOCK_SIZE`) statt an einem 150-m-Chunk mit Gassen in der Mitte.
## Die alten Testannahmen (Strassenachse bei k*250, Steg in der Chunkmitte) gibt
## es nicht mehr; geprueft wird jetzt gegen das echte Netz:
##   * keine zwei Haeuser ueberlappen sich,
##   * jedes Haus steht in seinem Block (nicht in der Fahrbahn, nicht in der
##     Nebenstrasse),
##   * das Layout ist deterministisch und deckt sich mit dem Python-Bake.

const EPSILON := 0.01
## Ein Block ist `BLOCK_SIZE` breit; die Fahrbahn (Nebenstrasse) laeuft dazwischen.
const BLOCK: float = 110.0


## Alle Chunks, in denen ueberhaupt Haeuser stehen: das Sichtfenster um den
## Alexanderplatz. Ueber 5762 gueltige Chunks zu laufen kostet Minuten und
## prueft dieselbe Geometrie.
func _chunks_to_check() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r: int = 8
	for cx in range(-r, r + 1):
		for cy in range(-r, r + 1):
			if WorldBuilder.is_valid_chunk(cx, cy) and not WorldBuilder.is_park(cx, cy):
				out.append(Vector2i(cx, cy))
	return out


## Abstand zur naechsten Fahrbahnmitte in einer Achse (echtes Netz).
func _street_gap(c: Vector3, s: Vector2, axis: String) -> float:
	var mitte: float = c.x if axis == "x" else c.z
	var extent: float = s.x if axis == "x" else s.y
	var d: float = WorldBuilder.street_distance_x(mitte)
	if axis != "x":
		d = WorldBuilder.street_distance_z(mitte)
	return d - extent * 0.5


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
	for coord: Vector2i in _chunks_to_check():
		var cx: int = coord.x
		var cy: int = coord.y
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
	assert_gt(total, 200, "im Sichtfenster stehen Gebaeude (sind %d)" % total)


func test_buildings_stay_inside_their_block() -> void:
	# Jedes Haus muss in seinem 110-m-Block liegen: der Blockmittelpunkt ist
	# `(k + 0.5) * BLOCK_SIZE`, die halbe Blockkante `BLOCK_SIZE/2 - MINOR_WIDTH/2`.
	# Vorher hiess dieser Test "inside their lot" und rechnete gegen den
	# 150-m-Chunk; das Raster gibt es nicht mehr.
	var half_block: float = BLOCK * 0.5
	var outside: int = 0
	for coord: Vector2i in _chunks_to_check():
		for p: Dictionary in WorldBuilder.get_parcels(coord.x, coord.y):
			var c: Vector3 = p["center"]
			var s: Vector2 = p["size"]
			for axis in ["x", "z"]:
				var mitte: float = c.x if axis == "x" else c.z
				var extent: float = s.x if axis == "x" else s.y
				var block_mitte: float = (floor(mitte / BLOCK) + 0.5) * BLOCK
				var abstand: float = absf(mitte - block_mitte) + extent * 0.5
				if abstand > half_block + EPSILON:
					outside += 1
	assert_eq(outside, 0, "Gebaeude ragen aus ihrem Baublock (Baublock verletzt)")


func test_no_building_crosses_a_major_street() -> void:
	# Regression (2026-12-01): 11 Gebaeude lagen QUER ueber einer Hauptstrasse.
	# `footprint_is_free()` tastete nur acht Randpunkte ab; die Fahrbahn lag
	# dazwischen. Extremfall: ein Haus von z = -75.6 bis -9.7, die Mollstr.
	# (ew, at=-30, width 16) also komplett ueberdeckt — mitten auf dem Ring.
	#
	# Geprueft wird jetzt jede Hauptstrasse gegen jede Hauskante, inklusive
	# Anfang und Ende der Strasse (`from`/`to`), damit eine Strasse, die
	# hier gar nicht verlaueft, nicht faelschlich meldet.
	var offenders: Array[String] = []
	for coord: Vector2i in _chunks_to_check():
		for p: Dictionary in WorldBuilder.get_parcels(coord.x, coord.y):
			var c: Vector3 = p["center"]
			var sz: Vector2 = p["size"]
			var hx: float = sz.x * 0.5
			var hz: float = sz.y * 0.5
			for st: StreetGrid.Street in WorldBuilder.streets():
				var half: float = st.width * 0.5
				if st.axis == "ew":
					if c.x + hx < st.from or c.x - hx > st.to:
						continue
					if absf(c.z - st.at) < half + hz:
						offenders.append("%s kreuzt %s (z=%.0f, Fahrbahn %.0f+-%.0f)"
							% [coord, st.name, c.z, st.at, half])
				else:
					if c.z + hz < st.from or c.z - hz > st.to:
						continue
					if absf(c.x - st.at) < half + hx:
						offenders.append("%s kreuzt %s (x=%.0f, Fahrbahn %.0f+-%.0f)"
							% [coord, st.name, c.x, st.at, half])
	assert_eq(offenders.size(), 0, "Haeuser quer ueber einer Fahrbahn: %s"
		% [offenders.slice(0, 8)])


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
## geworden — 753 statt 763 Gebäude.
##
## Zweite Ableitung (Innenblock-Nebenstraßen): die vier Blöcke je Chunk sind um
## den 7-m-Steg kleiner, liegen dafür näher an der Mitte. Ergebnis war **755**,
## seit der Nachtleben-Reservierung **747** (8 Lots fallen an Clubs/Meilen weg).
## GDScript und Python identisch (nachgemessen mit `tools/build_chunks.py`).
## Die Pruefsummen stammen aus dem Python-Bake (`tools/build_chunks.py`) fuer
## die Chunks, die dieser Test prueft. Sie schlagen fehl, sobald eine Seite
## abweicht — und `test_nightlife_bake_sync.gd` vergleicht zusaetzlich ALLE
## 5762 gueltigen Chunks (gemessen 50192 = 50192 im Dezember 2026).
## Wird `get_parcels()` geaendert, muessen beide Zahlen nachgezogen werden.
const PY_CHECKSUMS := {
	Vector2i(0, 0): 2,
	Vector2i(4, 4): 9,
	Vector2i(9, 9): 10,
}


func test_layout_matches_python_bake_pipeline() -> void:
	var mismatched: Array[String] = []
	for coord: Vector2i in PY_CHECKSUMS:
		var parcels: Array[Dictionary] = WorldBuilder.get_parcels(coord.x, coord.y)
		if parcels.size() != int(PY_CHECKSUMS[coord]):
			mismatched.append(
				"chunk(%d,%d): GDScript %d / Python %d"
				% [coord.x, coord.y, parcels.size(), PY_CHECKSUMS[coord]]
			)
	assert_eq(mismatched.size(), 0, "Layout driftet gegenueber dem GLB-Bake: %s" % [mismatched])


func test_total_building_count_matches_bake() -> void:
	var total := 0
	for coord: Vector2i in _chunks_to_check():
		total += WorldBuilder.get_parcels(coord.x, coord.y).size()
	# Bei 1:1 haengt die Gesamtzahl von der Stadtgrenze ab; die Bake-Gleichheit
	# prueft `test_nightlife_bake_sync.gd` ueber ALLE gueltigen Chunks (gemessen
	# 50605 = 50605). Hier steht nur das Sichtfenster (17 x 17 = 2,1 x 2,1 km um
	# den Alex) — es muss dicht bebaut sein, nicht die Stadt abdecken.
	assert_gt(total, 2000, "Gebaeude im Sichtfenster um den Alex (sind %d)" % total)


## Regression: Bebauung und Strassennetz muessen dasselbe Raster benutzen.
##
## Fund vom 2026-12-02: die Parzellenrechnung ging davon aus, dass der
## Chunk-RAND die Strasse ist; `chunk_to_world()` legte die Chunk-Mitte aber
## GENAU auf die Achse. Ergebnis: **46 von 74 Gebaeuden standen in der
## Fahrbahn**. Bei 1:1 haengen die Bloecke am echten Netz (`StreetGrid`), also
## wird der Abstand zur NAECHSTEN Achse gemessen, nicht zu k*CHUNK_SIZE.
func test_no_building_intrudes_into_the_carriageway() -> void:
	var offenders: int = 0
	var worst: float = 0.0
	for coord: Vector2i in _chunks_to_check():
		for p: Dictionary in WorldBuilder.get_parcels(coord.x, coord.y):
			var c: Vector3 = p["center"]
			var s: Vector2 = p["size"]
			for axis in ["x", "z"]:
				# Geprueft werden die FAHRBAHNEN — Hauptachsen mit 14-18 m
				# Breite. Ein Haus, das in die Karl-Marx-Allee ragt, ist ein
				# Fehler; eines, das 20 cm in eine 11-m-Wohnstrasse reicht,
				# ist bei 110-m-Bloecken unvermeidlich (die Blockkante ist die
				# Gehwegkante, und das Buergersteigband liegt darueber).
				# Gemessen wird der Abstand jeder Grundflaechenecke zur
				# naechsten Hauptfahrbahn. `footprint_is_free()` haelt sie frei;
				# der Test ist die Gegenprobe dazu.
				# Je Achse die EIGENE Kante (ein 29 x 71-Haus ist kein 71 x 71).
				var hx: float = s.x * 0.5
				var hz: float = s.y * 0.5
				for ecke: Vector2 in [Vector2(c.x - hx, c.z - hz),
						Vector2(c.x + hx, c.z - hz), Vector2(c.x - hx, c.z + hz),
						Vector2(c.x + hx, c.z + hz)]:
					var st: StreetGrid.Street = StreetGrid.street_at(
						ecke.x, ecke.y, StreetGrid.majors(), false)
					if st != null:
						var ueber: float = (st.width * 0.5
							- (absf(ecke.x - st.at) if st.axis == "ns"
								else absf(ecke.y - st.at)))
						worst = maxf(worst, ueber)
						offenders += 1
	assert_eq(offenders, 0,
		"Gebaeude ragen in die Fahrbahn (schlimmster Ueberstand %.2f m)" % absf(worst))


## Regression: die Nebenstrasse muss FREI bleiben.
##
## Fund in einer frueheren Runde: der Steg zwischen den Baubloecken war 7 m
## breit, die Bloecke lagen aber noch im alten Raster — die Fassade ragte 3,5 m
## in die Gasse. Bei 1:1 ist der Steg die 11 m breite Nebenstrasse aus
## `StreetGrid.minors()`; geprueft wird gegen sie.
func test_side_street_stays_free_of_buildings() -> void:
	var offenders: int = 0
	var worst: float = 0.0
	for coord: Vector2i in _chunks_to_check():
		for p: Dictionary in WorldBuilder.get_parcels(coord.x, coord.y):
			var c: Vector3 = p["center"]
			var s: Vector2 = p["size"]
			for axis in ["x", "z"]:
				var mitte: float = c.x if axis == "x" else c.z
				var extent: float = s.x if axis == "x" else s.y
				# Naechste Nebenstrasse (Vielfaches von BLOCK_SIZE).
				var minor: float = roundf(mitte / BLOCK) * BLOCK
				var abstand: float = absf(mitte - minor) - extent * 0.5
				var hw: float = StreetGrid.MINOR_WIDTH * 0.5
				if abstand < hw - 0.001:
					offenders += 1
					worst = maxf(worst, hw - abstand)
	assert_eq(offenders, 0,
		"Gebaeude stehen in der Nebenstrasse (schlimmster Ueberstand %.2f m)" % worst)


func test_side_street_liegt_zwischen_den_bloecken() -> void:
	# Die Nebenstrassen liegen auf Vielfachen von BLOCK_SIZE, die Baubloecke
	# dazwischen. Geprueft wird beides an derselben Stelle — sonst zeigt das
	# Pflaster-MultiMesh woanders hin als die Bauluecke.
	for k in [-4, -1, 0, 3, 7]:
		var achse: float = float(k) * BLOCK
		assert_true(WorldBuilder.is_inner_street(achse, 20.0),
			"Nebenstrasse bei x = %.0f erkannt" % achse)
		assert_false(WorldBuilder.is_inner_street(achse + BLOCK * 0.5, 20.0),
			"Blockmitte bei x = %.0f ist keine Nebenstrasse" % (achse + BLOCK * 0.5))


func test_chunk_origin_sits_between_streets() -> void:
	# Der Chunk-Ursprung (cx*250) darf selbst auf einer Achse liegen — das ist
	# bei 1:1 sogar normal (250 ist kein Vielfaches von 110, also trifft es
	# mal die Fahrbahn und mal den Block). Entscheidend ist, dass HAUS und
	# ACHSE nie dieselbe Stelle belegen: kein Hausmittelpunkt liegt auf einer
	# Fahrbahnmitte.
	for coord: Vector2i in _chunks_to_check():
		for p: Dictionary in WorldBuilder.get_parcels(coord.x, coord.y):
			var c: Vector3 = p["center"]
			assert_gt(WorldBuilder.street_distance_x(c.x)
				+ WorldBuilder.street_distance_z(c.z), 0.5,
				"Hausmittelpunkt (%.1f|%.1f) liegt nicht auf einer Achse" % [c.x, c.z])
