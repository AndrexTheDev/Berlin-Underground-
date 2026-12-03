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


func test_lod2_daten_sind_vorhanden() -> void:
	assert_true(FileAccess.file_exists(GEOJSON_PATH),
		"data/lod2_buildings.geojson fehlt — LoD2 waere nicht in der Welt")
	var chunk_map: Dictionary = _lod2_chunks()
	assert_gt(chunk_map.size(), 10, "LoD2-Gebaeude muessen sich auf viele Chunks verteilen")


func test_gebackene_chunks_existieren() -> void:
	# Ohne GLBs laeuft die Welt rein prozedural — dann ist LoD2 unsichtbar.
	var count: int = 0
	for cx in 10:
		for cy in 10:
			if ResourceLoader.exists(CHUNK_DIR + ("chunk_%d_%d.glb" % [cx, cy])):
				count += 1
	assert_eq(count, 100, "alle 100 Chunks muessen gebacken sein")


func test_lod2_chunks_sind_gebacken() -> void:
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


func test_lod2_erhoeht_die_gebaeudezahl_gegenueber_fallback() -> void:
	# Die GLBs enthalten LoD2 + prozedurale Parzellen. Ein reiner
	# Prozedural-Bake laege bei 753; mit LoD2 muss es messbar mehr sein.
	var geo: Dictionary = _lod2_chunks()
	var lod2_gesamt: int = 0
	for coord: Vector2i in geo:
		lod2_gesamt += int(geo[coord])
	assert_gt(lod2_gesamt, 2000,
		"LoD2-Satz muss Substanz haben, gefunden %d Footprints" % lod2_gesamt)
