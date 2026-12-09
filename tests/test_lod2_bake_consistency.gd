extends GutTest
## Roadmap 2.4 — LoD2 in den gebackenen Chunks.
##
## `chunk_streamer` laedt bevorzugt `res://worlds/chunks/chunk_X_Y.glb`. Die
## Laufzeit-Parzellen aus `WorldBuilder.get_parcels()` sind nur der Fallback.
## Damit stimmen Darstellung und Kollision nur, wenn die GLBs die echten
## LoD2-Gebaeude wirklich enthalten.
##
## Genau diese Luecke war offen: `world_builder.gd` kennt LoD2 nicht, nur
## `tools/build_chunks.py` liest `data/lod2_buildings.geojson`. Ein Bake ohne
## LoD2 faellt hier auf, ohne dass man jedes GLB von Hand ansehen muss.

const ChunkAssets := preload("res://tests/chunk_assets.gd")
const CHUNK_DIR := "res://worlds/chunks/"
const GEOJSON_PATH := "res://data/lod2_buildings.geojson"
# Massgeblich ist `world_builder.gd`. Hier standen die Zahlen abgeschrieben
# (erst 100 / 500 = 1-km-Welt, dann 150 / 750 = 1,5-km-Welt), und beide waren
# irgendwann falsch: seit dem 1:1-Umbau ist CHUNK_SIZE 250 und WORLD_HALF
# 21 750. Der Test rechnete dann Gebaeude in Nachbar-Chunks und meldete 511
# "Gebaeude ausserhalb ihrer Platte", die alle korrekt lagen.
#
# Gemessen wird jetzt gegen `WorldBuilder` selbst — die Zahlen koennen nicht
# mehr auseinanderlaufen.
const CHUNK_SIZE: float = WorldBuilder.CHUNK_SIZE
const WORLD_HALF: float = WorldBuilder.WORLD_HALF


## Chunk-Mitte in Weltkoordinaten. `WorldBuilder.chunk_to_world()` liefert die
## Mitte direkt (Chunk (0,0) deckt ±125 m), die fruehere Formel
## `(cx - 5) * CHUNK + CHUNK/2` galt nur fuer das alte 10x10-Gitter.
func _chunk_centre(cx: int, cy: int) -> Vector2:
	var p: Vector3 = WorldBuilder.chunk_to_world(cx, cy)
	return Vector2(p.x, p.z)


func _lod2_chunks() -> Dictionary:
	## Chunk-Koordinaten, in denen laut GeoJSON echte Footprints liegen.
	var out: Dictionary = {}
	if not FileAccess.file_exists(GEOJSON_PATH):
		return out
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(GEOJSON_PATH))
	if doc == null or not doc is Dictionary:
		return out
	for feature: Variant in (doc as Dictionary).get("features", []):
		var ring: Array = feature["geometry"]["coordinates"][0]
		var xs: Array = []
		var zs: Array = []
		for point: Variant in ring:
			xs.append(float(point[0]))
			zs.append(float(point[1]))
		var wx: float = (float(xs.min()) + float(xs.max())) * 0.5
		var wz: float = (float(zs.min()) + float(zs.max())) * 0.5
		var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(wx, 0.0, wz))
		var cx: int = coord.x
		var cy: int = coord.y
		out[Vector2i(cx, cy)] = int(out.get(Vector2i(cx, cy), 0)) + 1
	return out


func test_lod2_gebaeude_liegen_in_der_spielwelt() -> void:
	if not ChunkAssets.ready(self):
		return
	# Der Anker-Versatz (`--anchor-bake`) muss stimmen, sonst liegt der ganze
	# Datensatz neben der Welt. Genau das war einmal der Fall: 0 von 2355
	# Gebaeuden trafen einen Chunk. Gemessen sind es 119 echte Grundrisse in
	# der 2,25-km2-Welt mit 100 969 m2 Grundflaeche (4,5 %).
	var drin: int = 0
	var flaeche: float = 0.0
	if not FileAccess.file_exists(GEOJSON_PATH):
		fail_test("LoD2-Datei fehlt")
		return
	var doc: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(GEOJSON_PATH))
	for feature: Variant in (doc as Dictionary).get("features", []):
		var ring: Array = feature["geometry"]["coordinates"][0]
		var xs: Array = []
		var zs: Array = []
		for point: Variant in ring:
			xs.append(float(point[0]))
			zs.append(float(point[1]))
		# Datei ist in EPSG:25833 — `_load_lod2()` zieht den Bake-Anker ab.
		var wx: float = (float(xs.min()) + float(xs.max())) * 0.5 - 392460.0
		var wz: float = (float(zs.min()) + float(zs.max())) * 0.5 - 5820560.0
		if absf(wx) > 500.0 or absf(wz) > 500.0:
			continue
		drin += 1
		var area: float = 0.0
		for i in ring.size() - 1:
			area += float(ring[i][0]) * float(ring[i + 1][1]) \
				- float(ring[i + 1][0]) * float(ring[i][1])
		flaeche += absf(area) * 0.5
	assert_gte(drin, 40, "mind. 40 echte Gebaeude in der Spielwelt, sind %d" % drin)
	# 1 km2 = 1 000 000 m2. Unter 2 % waere der Ausschnitt zu duenn.
	assert_gt(flaeche, 20000.0,
		"Grundflaeche mind. 20 000 m2 in der Welt, sind %.0f" % flaeche)


func test_lod2_daten_sind_vorhanden() -> void:
	if not ChunkAssets.ready(self):
		return
	assert_true(FileAccess.file_exists(GEOJSON_PATH),
		"data/lod2_buildings.geojson fehlt — LoD2 waere nicht in der Welt")
	var chunk_map: Dictionary = _lod2_chunks()
	assert_gt(chunk_map.size(), 10, "LoD2-Gebaeude muessen sich auf viele Chunks verteilen")


func test_gebackene_chunks_existieren() -> void:
	if not ChunkAssets.ready(self):
		return
	# Ohne GLBs laeuft die Welt rein prozedural — dann ist LoD2 unsichtbar.
	var count: int = 0
	for cx in 10:
		for cy in 10:
			if ResourceLoader.exists(CHUNK_DIR + ("chunk_%d_%d.glb" % [cx, cy])):
				count += 1
	assert_eq(count, 100, "alle 100 Chunks muessen gebacken sein")


func test_lod2_chunks_sind_gebacken() -> void:
	if not ChunkAssets.ready(self):
		return
	# Kernpruefung: jeder Chunk mit LoD2-Gebaeuden hat eine GLB-Datei.
	var fehlend: Array[String] = []
	for coord: Vector2i in _lod2_chunks():
		if coord.x < 0 or coord.x >= 10 or coord.y < 0 or coord.y >= 10:
			continue
		var path: String = CHUNK_DIR + ("chunk_%d_%d.glb" % [coord.x, coord.y])
		if not ResourceLoader.exists(path):
			fehlend.append("(%d,%d)" % [coord.x, coord.y])
	assert_eq(fehlend.size(), 0,
		"Chunks mit LoD2 ohne gebackene GLB: %s" % str(fehlend))


func _glb_nodes(path: String) -> Dictionary:
	## Liest die JSON-Chunk eines GLB (ohne Godot-Import) und liefert
	## Node-Name -> [min_x, min_z, max_x, max_z] inkl. Translation.
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return {}
	var json_len: int = bytes.decode_u32(12)
	var doc: Variant = JSON.parse_string(bytes.slice(20, 20 + json_len).get_string_from_utf8())
	var out: Dictionary = {}
	if doc == null or not doc is Dictionary:
		return out
	var gltf: Dictionary = doc
	var nodes: Array = gltf.get("nodes", [])
	var meshes: Array = gltf.get("meshes", [])
	var accessors: Array = gltf.get("accessors", [])
	for node: Variant in nodes:
		if not node.has("mesh"):
			continue
		var box: Array = [INF, INF, -INF, -INF]
		for prim: Variant in meshes[int(node["mesh"])].get("primitives", []):
			var acc: Dictionary = accessors[int(prim["attributes"]["POSITION"])]
			if not acc.has("min"):
				continue
			box[0] = minf(box[0], float(acc["min"][0]))
			box[1] = minf(box[1], float(acc["min"][2]))
			box[2] = maxf(box[2], float(acc["max"][0]))
			box[3] = maxf(box[3], float(acc["max"][2]))
		var t: Array = node.get("translation", [0.0, 0.0, 0.0])
		out[String(node.get("name", ""))] = [
			box[0] + float(t[0]), box[1] + float(t[2]),
			box[2] + float(t[0]), box[3] + float(t[2]),
		]
	return out


func test_kein_gebaeude_steht_ueber_dem_wasser() -> void:
	if not ChunkAssets.ready(self):
		return
	# Ohne Bake-Filter stand ein LoD2-Dach 26,57 m ueber der Spree und brach
	# `test_ground_height_matches_the_collision`. Hier direkt am GLB geprueft,
	# nicht am Filtercode — der Test wuerde also auch einen Filter-Fehler finden.
	var treffer: Array[String] = []
	for cx in 10:
		for cy in 10:
			var path: String = CHUNK_DIR + ("chunk_%d_%d.glb" % [cx, cy])
			if not ResourceLoader.exists(path):
				continue
			var nodes: Dictionary = _glb_nodes(path)
			if nodes.is_empty():
				continue
			var wasser: Array = []
			for key: String in nodes:
				if key.begins_with("Water_"):
					wasser.append(nodes[key])
			if wasser.is_empty():
				continue
			for key: String in nodes:
				if key.begins_with("Water_") or key.begins_with("Ground") \
						or key.begins_with("Bridge") or key.is_empty():
					continue
				var box: Array = nodes[key]
				# Nicht nur der Mittelpunkt: ein Haus, das zur Haelfte im Fluss
				# steht, hat seine Mitte noch an Land. Gemessen wurde die alte
				# Mittelpunkt-Pruefung von genau so einem Fall unterlaufen
				# (Brueckendeck, Wasser laeuft darunter weiter). Gezaehlt wird
				# jetzt, wenn die Grundflaeche ueberwiegend im Wasser liegt.
				var flaeche: float = maxf(0.0, float(box[2]) - float(box[0])) \
					* maxf(0.0, float(box[3]) - float(box[1]))
				for w: Variant in wasser:
					var ueber_x: float = minf(float(box[2]), float(w[2])) \
						- maxf(float(box[0]), float(w[0]))
					var ueber_z: float = minf(float(box[3]), float(w[3])) \
						- maxf(float(box[1]), float(w[1]))
					if ueber_x <= 0.0 or ueber_z <= 0.0 or flaeche <= 0.0:
						continue
					if ueber_x * ueber_z / flaeche > 0.5:
						treffer.append("%s/%s" % [path.get_file(), key])
						break
	assert_eq(treffer.size(), 0,
		"Gebaeude ueber Wasserflaechen: %s" % str(treffer))


func test_gebaeude_bleiben_in_ihrer_chunk_platte() -> void:
	if not ChunkAssets.ready(self):
		return
	# Der 75-m-Versatz: `_load_lod2()` rechnete Chunk-lokal OHNE die halbe
	# Chunkbreite, die `chunk_to_world()` genau wegen dieser Verschiebung hat.
	# Gemessen lagen 252 von 348 LoD2-Gebaeuden in der Nachbarzelle. Am GLB war
	# das unsichtbar, weil Boden, Wasser und Gebaeude denselben Versatz trugen.
	#
	# Der Test vergleicht deshalb gegen etwas, das NICHT aus dem Bake kommt:
	# die prozeduralen Parzellen. Deren Zentren liegen konstruktiv in
	# +-CHUNK_SIZE/2 (`get_parcels()` rechnet ueber `chunk_to_world()`), und das
	# war schon immer so (gemessen: 753 von 753). Ein LoD2-Gebaeude daneben
	# kann also nur am Versatz liegen, nie an einer Checker-Abweichung.
	var half: float = CHUNK_SIZE * 0.5
	var draussen: Array[String] = []
	var geprueft: int = 0
	for cx in 10:
		for cy in 10:
			var path: String = CHUNK_DIR + ("chunk_%d_%d.glb" % [cx, cy])
			if not ResourceLoader.exists(path):
				continue
			var nodes: Dictionary = _glb_nodes(path)
			for key: String in nodes:
				if not key.begins_with("B_"):
					continue
				geprueft += 1
				var box: Array = nodes[key]
				var mx: float = (float(box[0]) + float(box[2])) * 0.5
				var mz: float = (float(box[1]) + float(box[3])) * 0.5
				if absf(mx) > half or absf(mz) > half:
					draussen.append("%s/%s (%.0f, %.0f)" % [
						path.get_file(), key, mx, mz])
	assert_gt(geprueft, 700, "mind. 700 Gebaeude geprueft, waren %d" % geprueft)
	assert_eq(draussen.size(), 0,
		"%d Gebaeude ausserhalb ihrer Chunk-Platte: %s"
			% [draussen.size(), str(draussen.slice(0, 8))])


## Filter des Bakes: Fluss und Platz. Statt eines gespiegelten Sinusbandes
## (`-390 + sin(x*0.0018)*34`) wird jetzt der ECHTE Spree-Verlauf gefragt —
## dasselbe `BerlinGeo`, das auch `build_chunks.py` spiegelt.
const PLAZA_RADIUS := 92.0


func _is_river(x: float, z: float) -> bool:
	return BerlinGeo.is_water(x, z)


func _is_plaza(x: float, z: float) -> bool:
	return Vector2(x, z).length() < PLAZA_RADIUS


func test_jeder_grundriss_hat_ein_gebaeude_darauf() -> void:
	if not ChunkAssets.ready(self):
		return
	# Die eigentliche Abnahme aus Roadmap 2.4: „LoD2-Gebaeude stehen an ihrem
	# Platz." Bisher stand hier nur, dass ein Chunk mit LoD2-Gebaeuden eine GLB
	# hat — das ist erfuellt, wenn irgendwo in der Datei ein Haus liegt.
	#
	# Geprueft wird jetzt die Paarung: fuer jeden Grundriss in der Welt muss es
	# im zustaendigen Chunk ein Gebaeude-Node geben, dessen Mitte auf dem
	# Grundriss-Zentrum sitzt. Gegenprobe mit `tools/render_lod2_overview.py
	# --verify` (Blender): dort Median 0,0 m, alle 119 innerhalb 8 m.
	var doc: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(GEOJSON_PATH))
	assert_not_null(doc, "LoD2-GeoJSON lesbar")
	if doc == null:
		return
	var nodes_cache: Dictionary = {}
	var ohne: Array[String] = []
	var geprueft: int = 0
	for feature: Variant in (doc as Dictionary).get("features", []):
		var ring: Array = feature["geometry"]["coordinates"][0]
		var xs: Array = []
		var zs: Array = []
		for point: Variant in ring:
			xs.append(float(point[0]) - 392460.0)
			zs.append(float(point[1]) - 5820560.0)
		var wx: float = (float(xs.min()) + float(xs.max())) * 0.5
		var wz: float = (float(zs.min()) + float(zs.max())) * 0.5
		if absf(wx) > WORLD_HALF or absf(wz) > WORLD_HALF:
			continue
		# Derselbe Filter wie der Bake: Gebaeude im Fluss und auf dem Platz
		# werden bewusst nicht gebaut (das Weltlayout hat dort Physik). Spiegel
		# von `build_chunks.is_river()` / `is_plaza()` — gemessen sind das genau
		# 13 der 132 Grundrisse in der Welt, 119 bleiben.
		if _is_river(wx, wz) or _is_plaza(wx, wz):
			continue
		var coord: Vector2i = WorldBuilder.world_to_chunk(Vector3(wx, 0.0, wz))
		var cx: int = coord.x
		var cy: int = coord.y
		# Frueher stand hier `cx/cx >= 10` — das war das 10x10-Sample des
		# Bakes, nicht die Welt. Bei 174 Kacheln gibt es Chunks in jeder
		# Richtung. Geprueft wird jetzt, was tatsaechlich gebacken ist: der
		# Bake deckt nur einen Ausschnitt ab, und fuer Grundrisse ohne GLB
		# kann der Test keine Aussage treffen.
		var key: Vector2i = Vector2i(cx, cy)
		if not nodes_cache.has(key):
			var path: String = CHUNK_DIR + ("chunk_%d_%d.glb" % [cx, cy])
			nodes_cache[key] = _glb_nodes(path) if ResourceLoader.exists(path) else {}
		if (nodes_cache[key] as Dictionary).is_empty():
			continue
		var nodes: Dictionary = nodes_cache[key]
		var centre: Vector2 = _chunk_centre(cx, cy)
		var local: Vector2 = Vector2(wx - centre.x, wz - centre.y)
		geprueft += 1
		var treffer: bool = false
		for key_name: String in nodes:
			if not key_name.begins_with("B_"):
				continue
			var box: Array = nodes[key_name]
			var mx: float = (float(box[0]) + float(box[2])) * 0.5
			var mz: float = (float(box[1]) + float(box[3])) * 0.5
			if Vector2(mx - local.x, mz - local.y).length() <= 1.0:
				treffer = true
				break
		if not treffer:
			ohne.append("(%.0f,%.0f) in Chunk (%d,%d)" % [wx, wz, cx, cy])
	assert_gt(geprueft, 100,
		"mind. 100 Grundrisse in der Welt geprueft, waren %d" % geprueft)
	assert_eq(ohne.size(), 0,
		"%d Grundrisse ohne Gebaeude daraufs: %s"
			% [ohne.size(), str(ohne.slice(0, 6))])


func test_lod2_satz_hat_echte_substanz() -> void:
	if not ChunkAssets.ready(self):
		return
	# Frueher stand hier "> 2000 Footprints" — das war falsch. Der Quelldatensatz
	# enthaelt rund 2 000 Fragmente von je ~2,4 m2, die ueber 3x3 km verstreut
	# liegen: Extraktionsartefakte, keine Gebaeude. `tools/lod2_reproject.py`
	# verwirft sie mit `--min-area` (Default 10 m2 — kleiner gibt es in Berlin
	# praktisch nicht, Garagen liegen bei 15-20 m2).
	#
	# Geprueft wird jetzt, was zaehlt: echte Flaechen und echte Hoehen.
	var doc: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(GEOJSON_PATH))
	assert_not_null(doc, "LoD2-GeoJSON lesbar")
	if doc == null:
		return
	var flaechen: Array[float] = []
	var hoehen: Array[float] = []
	for feature: Variant in (doc as Dictionary).get("features", []):
		var ring: Array = feature["geometry"]["coordinates"][0]
		var area: float = 0.0
		for i in ring.size() - 1:
			area += float(ring[i][0]) * float(ring[i + 1][1]) \
				- float(ring[i + 1][0]) * float(ring[i][1])
		flaechen.append(absf(area) * 0.5)
		hoehen.append(float(feature["properties"]["height"]))
	flaechen.sort()
	hoehen.sort()
	assert_gt(flaechen.size(), 300,
		"mind. 300 echte Grundrisse, gefunden %d" % flaechen.size())
	# Kein Gebaeude unter 10 m2 — sonst ist der Artefaktfilter aus.
	assert_gte(flaechen[0], 10.0,
		"kleinster Grundriss mind. 10 m2 (Artefaktfilter aktiv), ist %.1f"
			% flaechen[0])
	# Median muss ein Haus sein, kein Schuppen.
	assert_gt(flaechen[flaechen.size() / 2], 100.0,
		"Median-Grundriss ueber 100 m2, ist %.0f"
			% flaechen[flaechen.size() / 2])
	# Median-Hoehe muss ueber einer Garage liegen; vorher waren es 3,0 m, weil
	# die Artefakte die Verteilung dominierten.
	assert_gt(hoehen[hoehen.size() / 2], 10.0,
		"Median-Hoehe ueber 10 m, ist %.1f" % hoehen[hoehen.size() / 2])


func test_lod2_hoehen_sind_im_gebaeckten_chunk_begehbar() -> void:
	# Die Hoehe aus `data/lod2_buildings.geojson` ging ungeprueft in den Bake.
	# Gemessen ueber 364 Gebaeude: min 1,9 m (fuenf unter 3 m — Kriechgaenge,
	# die Kollision ist der Kasten) und max 63,0 m. Ein 63-m-Klotz mit
	# 4-Eck-Grundriss ist im Chunk eine Kiste, kein Turm.
	var doc: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(GEOJSON_PATH))
	assert_not_null(doc, "LoD2-GeoJSON lesbar")
	if doc == null:
		return
	var min_h: float = 1e9
	var max_h: float = 0.0
	for feature: Variant in (doc as Dictionary).get("features", []):
		var h: float = float((feature as Dictionary)["properties"]["height"])
		min_h = minf(min_h, h)
		max_h = maxf(max_h, h)
	# Rohdaten duerfen extrem sein — das ist die Realitaet der Quelle.
	assert_lt(min_h, 3.0, "Quelle hat Gebaeude unter 3 m (war: %.1f)" % min_h)
	# Aber der Baker klemmt sie: die Konstanten muessen in beiden Dateien
	# zusammenpassen, sonst liefert der Bake wieder Kriechgaenge.
	var baker: String = FileAccess.get_file_as_string("res://tools/build_chunks.py")
	assert_true(baker.contains("MIN_BUILDING_HEIGHT = 3.0"),
		"Baker hat eine Untergrenze")
	assert_true(baker.contains("MAX_BUILDING_HEIGHT = 90.0"),
		"Baker hat eine Obergrenze")
	assert_true(baker.contains("min(max(height, MIN_BUILDING_HEIGHT), MAX_BUILDING_HEIGHT)"),
		"und wendet beide auf die LoD2-Hoehe an")
	assert_gt(max_h, 40.0,
		"die Quelle hat echte Hochhaeuser (max %.1f m) — der Deckel ist relevant"
			% max_h)
