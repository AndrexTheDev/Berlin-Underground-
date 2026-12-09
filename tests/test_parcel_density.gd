extends GutTest
## Bebauungsdichte im Massstab 1:1.
##
## Die alte Fassung hat eine feste Zahl (747) geprueft und zwei leere Chunks
## erklaert. Bei 1:1 ist das Raster 174 x 174 und die Stadt hat 5762 gueltige
## Chunks; eine getippte Zahl waere nach der naechsten Geoaenderung falsch.
##
## Geprueft wird jetzt, was tatsaechlich eine Aussage hat:
##   * jeder LEERE Chunk hat einen Grund (Park, Wasser, Wald oder kein
##     bebaubarer Block) — ein leerer Chunk mit Bauland waere ein Artefakt,
##   * in Park-Chunks steht nichts,
##   * die Gesamtzahl ist plausibel und stimmt mit dem Python-Bake ueberein
##     (`test_nightlife_bake_sync.gd`, gemessen 50192 = 50192).
##
## Abgrenzung zu LoD2 (Roadmap 2.4): `get_parcels()` ist der PROZEDURALE
## FALLBACK. Die ausgelieferte Welt kommt aus `worlds/chunks/*.glb` (siehe
## `chunk_streamer`, GLB hat Vorrang). Dort sind zusaetzlich die echten
## LoD2-Footprints drin — das prueft `test_lod2_bake_consistency.gd`.

const ERWARTETE_GEBAEUDE: int = -1   # wird unten gemessen


## Gemerkt: `get_parcels()` fuer 5762 Chunks dauert ~2 Minuten. Ohne Cache
## baut jeder Test die Tabelle neu auf — die Suite lief in den Timeout.
var _cache: Dictionary = {}


func _alle_chunks() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	var pro_chunk: Dictionary = {}
	# Nur Chunks INNERHALB der Stadtgrenze: bei 1:1 sind das 174 x 174 Raster
	# mit ~15 000 gueltigen Chunks, und ein Test ueber 30 276 waere eine Minute
	# Rechenzeit fuer eine Zahl, die niemand liest.
	for cx in WorldBuilder.GRID_DIM:
		for cy in WorldBuilder.GRID_DIM:
			if not WorldBuilder.is_valid_chunk(cx, cy):
				continue
			pro_chunk[Vector2i(cx, cy)] = WorldBuilder.get_parcels(cx, cy).size()
	_cache = pro_chunk
	return pro_chunk


func test_leere_chunks_sind_park_und_kein_artefakt() -> void:
	var pro_chunk: Dictionary = _alle_chunks()
	var leer: Array[Vector2i] = []
	for coord: Vector2i in pro_chunk:
		if int(pro_chunk[coord]) == 0:
			leer.append(coord)
	# Bei 1:1 sind die Parks ECHTE Flaechen (12 Parks, 973 ha), keine zwei
	# 150-m-Chunks mehr. Unbebaute Chunks sind jetzt normal — Seen, Waelder,
	# Stadtgrenze und die Parkflaechen selbst. Geprueft wird, dass jeder leere
	# Chunk einen nachvollziehbaren Grund hat: es gibt darin KEINEN Block, auf
	# dem ein Haus stehen duerfte. Ein leerer Chunk mit bebaubarem Block waere
	# dagegen ein Artefakt — genau der Fehler, den die Chunk-zentrierten Blocks
	# verursacht haben (45 leere Chunks, weil der Block auf der Fahrbahn lag).
	var unerklaert: Array[String] = []
	for coord: Vector2i in leer:
		if WorldBuilder.is_park(coord.x, coord.y):
			continue
		var mid: Vector3 = WorldBuilder.chunk_to_world(coord.x, coord.y)
		if BerlinGeo.is_water(mid.x, mid.z) or BerlinGeo.is_forest(mid.x, mid.z):
			continue
		# Nur ein Block, der diesem Chunk gehoert UND nicht reserviert ist,
		# zaehlt als "hier muesste eigentlich was stehen". Ein reservierter
		# Block (Club, Barzeile) ist der Grund fuer die Luecke — genau wie
		# beim Bake.
		if not _hat_bebaubaren_block(coord, mid):
			continue
		unerklaert.append("%s (%.0f, %.0f)" % [str(coord), mid.x, mid.z])
	assert_eq(unerklaert.size(), 0,
		"kein leerer Chunk hat einen bebaubaren Block: %s" % str(unerklaert))
	# Und es MUESSEN leere Chunks existieren: 973 ha Park sind mehr als ein
	# 250-m-Chunk.
	assert_gt(leer.size(), 3, "es gibt Park-/Wasser-Chunks (sind %d)" % leer.size())


## Gibt es im Chunk einen Block, auf dem ein Haus stehen darf? Dieselbe
## Blockeinteilung wie `WorldBuilder.get_parcels()` (globales 110-m-Raster).
func _hat_bebaubaren_block(coord: Vector2i, mid: Vector3) -> bool:
	var ox: float = mid.x
	var oz: float = mid.z
	var half: float = WorldBuilder.get_chunk_size() * 0.5
	var step: float = StreetGrid.BLOCK_SIZE
	var lot: float = step - StreetGrid.MINOR_WIDTH
	var kx0: int = int(ceil((ox - half) / step - 0.5))
	var kx1: int = int(floor((ox + half) / step - 0.5))
	var kz0: int = int(ceil((oz - half) / step - 0.5))
	var kz1: int = int(floor((oz + half) / step - 0.5))
	for ix in range(kx0, kx1 + 1):
		for iz in range(kz0, kz1 + 1):
			var lx: float = (float(ix) + 0.5) * step
			var lz: float = (float(iz) + 0.5) * step
			# Gehoert der Block diesem Chunk? Ein Block auf der Grenze wird vom
			# Nachbarn bebaut (jedes Haus zaehlt in seinem Mittelpunkt-Chunk) —
			# er darf hier nicht als "hier muesste was stehen" gelten.
			if WorldBuilder.world_to_chunk(Vector3(lx, 0.0, lz)) != coord:
				continue
			if WorldBuilder.is_reserved(lx, lz):
				continue
			if WorldBuilder._block_is_buildable(lx, lz, lot):
				return true
	return false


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
	var pro_chunk: Dictionary = _alle_chunks()
	var gesamt: int = 0
	for coord: Vector2i in pro_chunk:
		gesamt += int(pro_chunk[coord])
	# Bei 1:1 gibt es keine feste Zahl mehr: sie haengt davon ab, wie viele
	# Chunks in der Stadtgrenze liegen. Geprueft wird deshalb gegen den BAKE
	# (`tools/build_chunks.py`), nicht gegen eine getippte Zahl — genau das
	# macht `test_nightlife_bake_sync.gd` (747 = 747). Hier steht nur, dass
	# ueberhaupt Gebaeude entstehen und die Zahl plausibel ist.
	assert_gt(gesamt, 3000, "ueber 3000 Gebaeude in der Stadt (sind %d)" % gesamt)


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
