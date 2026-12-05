extends GutTest
## Roadmap 2.3 — Bebauungsdichte nach der Ursprungs-Korrektur.
##
## Mit dem korrigierten Chunk-Ursprung sind zwei Blockmitten bebaubar geworden
## (753 statt 763 Gebaeude). Die offene Frage war: Luecke gewollt (Park/Platz)
## oder Artefakt der Korrektur?
##
## Stand nach den Innenblock-Nebenstrassen: **755**, seit der Nachtleben-
## Reservierung (echte Clubs sperren ihre Grundflaeche) **747**.
## Die vier Bloecke je Chunk
## sind um 7 m kleiner geworden (der Steg), dafuer liegen sie jetzt naeher an
## der Chunkmitte — zwei vorher verworfene Lots sind dadurch bebaubar. Die Zahl
## ist gegen `tools/build_chunks.py` gegengeprueft (identisch 747).
##
## Antwort: beide leeren Chunks sind die zwei bewusst gesetzten Parks aus
## `WorldBuilder.is_park()`. Kein Artefakt.
##
## Abgrenzung zu LoD2 (Roadmap 2.4): `get_parcels()` ist der PROZEDURALE
## FALLBACK. Die ausgelieferte Welt kommt aus `worlds/chunks/*.glb` (siehe
## `chunk_streamer`, GLB hat Vorrang). Dort sind zusaetzlich die echten
## LoD2-Footprints drin — das prueft `test_lod2_bake_consistency.gd`.
## Hier bleibt die Zahl deshalb die reine Fallback-Referenz.

const ERWARTETE_GEBAEUDE: int = 747


func _alle_chunks() -> Dictionary:
	var pro_chunk: Dictionary = {}
	for cx in WorldBuilder.GRID_DIM:
		for cy in WorldBuilder.GRID_DIM:
			pro_chunk[Vector2i(cx, cy)] = WorldBuilder.get_parcels(cx, cy).size()
	return pro_chunk


func test_leere_chunks_sind_park_und_kein_artefakt() -> void:
	var pro_chunk: Dictionary = _alle_chunks()
	var leer: Array[Vector2i] = []
	for coord: Vector2i in pro_chunk:
		if int(pro_chunk[coord]) == 0:
			leer.append(coord)
	# Genau zwei — das sind die zwei gruenen Lungen aus `is_park()`.
	assert_eq(leer.size(), 2, "genau zwei unbebaute Chunks")
	for coord: Vector2i in leer:
		assert_true(WorldBuilder.is_park(coord.x, coord.y),
			"Chunk %s ist ein gewollter Park" % str(coord))
	assert_true(WorldBuilder.is_park(1, 7), "Park im Startsektor")
	assert_true(WorldBuilder.is_park(7, 2), "zweiter Park")


func test_kein_gebaeude_steht_in_einem_park() -> void:
	# Gegenprobe zur Park-Annahme: in einem Park-Chunk darf auch NICHTS an
	# anderer Stelle entstehen — sonst waere die Luecke Zufall, nicht Absicht.
	var pro_chunk: Dictionary = _alle_chunks()
	for coord: Vector2i in pro_chunk:
		if WorldBuilder.is_park(coord.x, coord.y):
			assert_eq(int(pro_chunk[coord]), 0,
				"Park %s ist unbebaut" % str(coord))


func test_gebaeudezahl_ist_stabil() -> void:
	# Die Zahl ist die Referenz aus der Ursprungs-Korrektur. Aendert sie sich,
	# hat jemand an der Parzellenlogik gedreht — dann muessen GLB-Backpipeline
	# (tools/build_chunks.py) und Laufzeit zusammen geprueft werden.
	var gesamt: int = 0
	for coord: Vector2i in _alle_chunks():
		gesamt += int(_alle_chunks()[coord])
	assert_eq(gesamt, ERWARTETE_GEBAEUDE,
		"747 prozedurale Fallback-Gebaeude (755 minus 8 durch die Nachtleben-Reservierung)")


func test_parkflaeche_hat_boden_und_keine_kollisionsluecke() -> void:
	# Ein Park ohne Boden waere ein Loch. Geprueft wird, dass `ground_height`
	# dort einen Wert ueber dem Wasser liefert (die Chunk-Kollision folgt dem).
	var origin: Vector3 = WorldBuilder.chunk_to_world(1, 7)
	var halb: float = WorldBuilder.get_chunk_size() * 0.5
	for i in 4:
		for j in 4:
			var px: float = origin.x - halb + halb * 2.0 * (float(i) + 0.5) / 4.0
			var pz: float = origin.z - halb + halb * 2.0 * (float(j) + 0.5) / 4.0
			assert_gt(WorldBuilder.ground_height(px, pz), WorldBuilder.WATER_Y,
				"Parkboden liegt ueber dem Wasser bei (%.0f|%.0f)" % [px, pz])
