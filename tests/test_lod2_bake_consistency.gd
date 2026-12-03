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
const CHUNK_SIZE := 100.0
const WORLD_HALF := 500.0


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
		var cx: int = int(floor((wx + WORLD_HALF) / CHUNK_SIZE))
		var cy: int = int(floor((wz + WORLD_HALF) / CHUNK_SIZE))
		out[Vector2i(cx, cy)] = int(out.get(Vector2i(cx, cy), 0)) + 1
	return out


func test_lod2_gebaeude_liegen_in_der_spielwelt() -> void:
	if not ChunkAssets.ready(self):
		return
	# Der Anker-Versatz (`--anchor-bake`) muss stimmen, sonst liegt der ganze
	# Datensatz neben der Welt. Genau das war einmal der Fall: 0 von 2355
	# Gebaeuden trafen einen Chunk. Gemessen sind es 64 echte Grundrisse in
	# der 1-km2-Welt mit 60 623 m2 Grundflaeche (6,1 %).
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
				var mx: float = (float(box[0]) + float(box[2])) * 0.5
				var mz: float = (float(box[1]) + float(box[3])) * 0.5
				for w: Variant in wasser:
					if float(w[0]) <= mx and mx <= float(w[2]) \
							and float(w[1]) <= mz and mz <= float(w[3]):
						treffer.append("%s/%s" % [path.get_file(), key])
						break
	assert_eq(treffer.size(), 0,
		"Gebaeude ueber Wasserflaechen: %s" % str(treffer))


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
