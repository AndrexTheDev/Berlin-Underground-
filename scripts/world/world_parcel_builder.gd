class_name WorldParcelBuilder
extends RefCounted
## Deterministischer prozeduraler Bau von Gebaeudeparzellen.


static func _build_parcels(world: Variant, cx: int, cy: int) -> Array[Dictionary]:
	var parcels: Array[Dictionary] = []
	if not world.is_valid_chunk(cx, cy):
		return parcels
	if world.is_park(cx, cy):
		return parcels
	var rng := RandomNumberGenerator.new()
	# Seed identisch zu tools/build_chunks.py (chunk_seed()): Godot-Vector2i-Hash
	# xor SKYLINE_SEED. Der Python-Port bildet PCG32 bitgenau nach.
	rng.seed = hash(Vector2i(cx, cy)) ^ world.SKYLINE_SEED
	var origin: Vector3 = world.chunk_to_world(cx, cy)
	# Innenbereich des Chunks (Strassen + Buergersteig freihalten).
	var inner: float = world.CHUNK_SIZE - (world.STREET_WIDTH + world.SIDEWALK_WIDTH * 2.0)
	var half_lots: int = world.LOTS_PER_AXIS
	# `lot_size` ist die KANTENLAENGE des Baublocks, nicht des Rasters: der Steg
	# (die Nebenstrasse) wird vorher herausgerechnet. Sonst ragt die Fassade
	# 3,5 m in die Fahrbahn — und die Grundflaechenpruefung in
	# `tests/test_parcel_layout.gd` faellt zu Recht um.
	var lot_size: float = (inner - world.SIDE_STREET_WIDTH * float(half_lots - 1)) / float(half_lots)
	# Rasterabstand = Block + Steg. Die Bloecke liegen damit symmetrisch um die
	# Chunkmitte, und der Steg liegt genau auf der Achse aus
	# `is_inner_street()`.
	var step: float = lot_size + world.SIDE_STREET_WIDTH
	# BEI 1:1 liegen die Blocks nicht mehr in einem 150-m-Chunk, sondern
	# zwischen dem echten Strassennetz. Die Blockgroesse kommt deshalb aus
	# `StreetGrid.BLOCK_SIZE` (110 m), und ein 250-m-Chunk enthaelt je Achse
	# 250/110 = 2,27 Blocks. `half_lots` wird zurueckgerechnet, damit die
	# Parzellen zwischen den echten Achsen liegen statt auf ihnen.
	# Die Bloecke MUESSEN am globalen Strassenraster haengen, nicht am Chunk.
	# Vorher lagen sie bei `origin +- 55`, das Nebenstrassennetz aber bei
	# Vielfachen von 110 — je nach Chunk fiel der Blockmittelpunkt damit genau
	# auf eine Fahrbahn, `can_build_at()` verwarf jedes Haus und der Chunk
	# blieb leer (gemessen 45 solcher Chunks). Jetzt liegt der Block `k` bei
	# `(k + 0.5) * BLOCK_SIZE`, unabhaengig davon, in welchem Chunk er liegt:
	# die Bauflaeche ist damit luecken- und nahtlos ueber Chunkgrenzen hinweg.
	# Zwischen Fahrbahn und Fassade liegt ein 4-m-Buergersteig — auf BEIDEN
	# Seiten jeder Strasse. Ohne diesen Abzug reichte die Bebauung bis an die
	# Fahrbahnkante: gemessen stand ein Haus 3,8 m ueber dem Gehweg, und die
	# Graffiti-Anker lagen 1,26 m IN der Fassade (der Strich steckte im Haus).
	lot_size = StreetGrid.BLOCK_SIZE - StreetGrid.MINOR_WIDTH \
		- world.SIDEWALK_WIDTH * 2.0
	step = StreetGrid.BLOCK_SIZE
	var b_half: float = world.CHUNK_SIZE * 0.5
	var kx0: int = int(ceil((origin.x - b_half) / step - 0.5))
	var kx1: int = int(floor((origin.x + b_half) / step - 0.5))
	var kz0: int = int(ceil((origin.z - b_half) / step - 0.5))
	var kz1: int = int(floor((origin.z + b_half) / step - 0.5))
	half_lots = kx1 - kx0 + 1
	for ix in range(kx0, kx1 + 1):
		for iz in range(kz0, kz1 + 1):
			var lx: float = (float(ix) + 0.5) * step
			var lz: float = (float(iz) + 0.5) * step
			# Der Lot-Mittelpunkt liegt bei 110-m-Blocks fast immer auf einer
			# Strasse (das Raster liegt genau auf den Achsen). `can_build_at()`
			# dort abzufragen wuerde JEDEN Block verwerfen — gemessen 0
			# Gebaeude in 49 Chunks um den Alex. Geprueft wird deshalb, ob der
			# Block ueberhaupt im bebaubaren Gebiet liegt; die einzelnen Haeuser
			# werden spaeter mit ihrem echten Mittelpunkt geprueft.
			if not world._block_is_buildable(lx, lz, lot_size):
				continue
			# Reservierte Lots (Clubs, Partymeilen) werden UEBERSPRUNGEN, bevor
			# Zufall gezogen wird — genau in der Reihenfolge von
			# `tools/build_chunks.py`. Sonst verbraucht eine Sprache weniger
			# Zufallszahlen als die andere und ab dem naechsten Lot driften
			# Stile und Groessen: gemessen 719 (Godot) gegen 744 (Python) und
			# 8 abweichende Chunks. Der Test prueft die Zahl gegen den Bake.
			if world.is_reserved(lx, lz):
				continue
			# Jede Parzelle bekommt 1-3 Gebaeude, bei Plattenbau 1 grosses.
			var style: StringName = WorldParcelBuilder._pick_style(world, rng, lx, lz)
			var buildings_in_lot: int = rng.randi_range(2, 3)
			# WICHTIG: randi_range wird fuer JEDEN Stil aufgerufen (auch Plattenbau),
			# damit die Zufallsfolge exakt der Python-Back-Pipeline
			# (tools/build_chunks.py) entspricht. Sonst driften GLB und Runtime.
			if style == &"plattenbau":
				buildings_in_lot = 1
			for b in buildings_in_lot:
				var offset: Vector2 = Vector2.ZERO
				if buildings_in_lot > 1:
					offset = Vector2(
						rng.randf_range(-lot_size * 0.28, lot_size * 0.28),
						rng.randf_range(-lot_size * 0.28, lot_size * 0.28)
					)
				var bx: float = lx + offset.x
				var bz: float = lz + offset.y
				# Der Gebaeudemittelpunkt muss ebenfalls frei sein — der Lot-Test
				# oben prueft nur die Parzellenflaeche, und ein Haus an der
				# Parzellenecke kann in einen Club ragen. Genau wie in
				# `tools/build_chunks.py`; der Test `test_nightlife_bake_sync`
				# haelt beide Zahlen zusammen.
				var depth: float = rng.randf_range(lot_size * 0.42, lot_size * 0.78)
				var width: float = rng.randf_range(lot_size * 0.42, lot_size * 0.78)
				# Disjunkte Zeilenzellen — identisch zu tools/build_chunks.py.
				# Die Parzelle wird in `count` Streifen entlang X geteilt, jedes
				# Gebaeude bekommt genau einen. Breite <= Streifenbreite - Abstand,
				# Versatz auf den freien Rest geklemmt: Ueberlappung konstruktiv
				# ausgeschlossen (sonst schwarze Dachflicken + Z-Fighting).
				var stripe: float = lot_size / float(buildings_in_lot)
				width = minf(width, stripe - world.PARCEL_GAP)
				depth = minf(depth, lot_size - world.PARCEL_GAP)
				var centre_x: float = lx - lot_size * 0.5 + (float(b) + 0.5) * stripe
				var jitter_x: float = maxf(0.0, 0.5 * stripe - 0.5 * width - 0.2)
				var jitter_z: float = maxf(0.0, 0.5 * lot_size - 0.5 * depth - 0.2)
				bx = centre_x + clampf(offset.x, -jitter_x, jitter_x)
				bz = lz + clampf(offset.y, -jitter_z, jitter_z)
				# ERST nach dem Klemmen pruefen: der rohe Versatz kann neben dem
				# Club liegen, das geklemmte Haus aber darin. Python macht die
				# Pruefung an derselben Stelle der Zufallsfolge.
				if not world.can_build_at(bx, bz):
					continue
				# Der Block kann ueber die Chunkgrenze reichen. Jedes Haus
				# gehoert genau dem Chunk, in dem sein Mittelpunkt liegt —
				# sonst bauen beide Nachbarn dasselbe Haus (doppelte
				# Geometrie, Z-Fighting an jeder zweiten Chunkkante).
				if world.world_to_chunk(Vector3(bx, 0.0, bz)) != Vector2i(cx, cy):
					continue
				# Und die Grundflaeche muss frei sein — ein Mittelpunkt im Block
				# sagt nichts ueber die 48-m-Fassade an der Hauptstrasse.
				if not world.footprint_is_free(bx, bz, width, depth):
					continue
				var floors: int = WorldParcelBuilder._floors_for(style, rng)
				parcels.append({
					"center": Vector3(bx, 0.0, bz),
					"size": Vector2(width, depth),
					"floors": floors,
					"style": style,
					"height": float(floors) * 3.2 + 1.1,
					# yaw ist bewusst KEIN Zufallswert: die Rotation ist optisch
					# < 2 Grad und wuerde einen zusaetzlichen rng-Aufruf kosten.
					# Genau dieser Aufruf liess GDScript und tools/build_chunks.py
					# auseinanderdriften (797 vs. 791 Gebaeude in 80 von 100 Chunks).
					"yaw": 0.0,
				})
	return parcels


static func _pick_style(world: Variant, rng: RandomNumberGenerator, x: float, z: float) -> StringName:
	# Altbau dominiert Mitte, Plattenbau am Rand, Klinker dazwischen.
	var edge_dist: float = maxf(absf(x), absf(z)) / world.WORLD_HALF
	var roll: float = rng.randf()
	if edge_dist > 0.62 and roll < 0.4:
		return &"plattenbau"
	if roll < 0.34:
		return &"klinker"
	if roll < 0.85:
		return &"altbau"
	return &"beton"


static func _floors_for(style: StringName, rng: RandomNumberGenerator) -> int:
	match style:
		&"altbau":
			return rng.randi_range(4, 6)
		&"klinker":
			return rng.randi_range(3, 5)
		&"plattenbau":
			return rng.randi_range(8, 14)
		_:
			return rng.randi_range(3, 7)
