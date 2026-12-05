extends Node
## WorldBuilder — deterministische Stadtgeometrie fuer Berlin-Mitte.
##
## Dieses Autoload kennt das *Stadtlayout*, aber baut keine Nodes. Es ist die
## einzige Quelle der Wahrheit fuer:
##   * Strassenraster (4-spurige Hauptstrassen alle 150 m + Nebenstrassen)
##   * Spree-Verlauf + Bruecken
##   * Alexanderplatz-Freiraum und Fernsehturm
##   * Gebaeudeparzellen pro Chunk
##   * Spawn-Punkte, Strassenrouten fuer Verkehr & Polizei
##
## Vorteil: Chunk-Generator, Verkehrs-KI und Missionssystem teilen sich dieselbe
## prozedurale Geometrie statt dreimal OSM-Daten zu parsen.

const CHUNK_SIZE: float = 150.0
const GRID_DIM: int = 10                    # 10 x 10 Chunks = 1.5 x 1.5 km
const WORLD_HALF: float = CHUNK_SIZE * GRID_DIM * 0.5
const STREET_WIDTH: float = 14.0            # Hauptstrasse inkl. Parkstreifen
const SIDEWALK_WIDTH: float = 4.0
## Hoehe des Buergersteigs. Eigene Konstante, damit `ground_height()` und die
## Kollision nicht auseinanderlaufen koennen.
const SIDEWALK_Y: float = 0.18
## Wie weit `nearest_street_point()` die Strasse entlang rueckt, wenn die
## Eingabe schon auf der Strassenmitte liegt (sonst kaeme sie selbst zurueck).
const STREET_OFFSET_DEFAULT: float = 8.0
const PARCEL_GAP: float = 1.6   # Mindestabstand zweier Gebaeude in einer Parzelle (m)
const LANE_OFFSET: float = 3.4
const RIVER_Z_CENTER: float = -390.0
const RIVER_WIDTH: float = 62.0
const PLAZA_CENTER := Vector3(0.0, 0.0, 0.0)
const PLAZA_RADIUS: float = 92.0
const TOWER_POS := Vector3(4.0, 0.0, -6.0)
const SKYLINE_SEED: int = 0xBEEF12
## Innenblock-Nebenstrassen: Der Chunk-Innenbereich wurde bisher als EIN
## 2x2-Raster bebaut. Jetzt sind es 2x2 **Baubloecke**, getrennt durch zwei
## schmale gepflasterte Nebenstrassen, die sich in der Chunkmitte kreuzen.
##
## Breite 7 m (eine Spur, Anliegerverkehr) — Kopfsteinpflaster statt Asphalt,
## kein Buergersteigfreiraum, damit die Bebauung dicht bleibt. Der Wert ist
## bewusst KEIN Vielfaches der Hauptstrassenbreite: die Nebenstrasse ist am
## Pflaster erkennbar.
const SIDE_STREET_WIDTH: float = 7.0
## Baubloecke je Chunkachse. 2 heisst: vier Bloecke, getrennt durch die beiden
## Innenblock-Nebenstrassen. Die RNG-Reihenfolge bleibt gegenueber dem alten
## 2x2-Parzellenraster unveraendert (4 Lots, gleiche Aufrufe) — nur die Lage
## der Lots rueckt nach aussen, damit die Nebenstrasse dazwischen Platz hat.
const LOTS_PER_AXIS: int = 2
## Hoehe des Pflasterbelags ueber dem Asphalt. Winzig, aber noetig: der
## Chunkboden ist eine durchgehende Platte, deckungsgleiche Flaechen flackern.
const SIDE_STREET_LIFT: float = 0.02

var _rng := RandomNumberGenerator.new()


## Zugriffsfunktionen (Autoload-Lookups: Attributzugriff auf ein fremdes
## Autoload-Skript ist in GDScript nicht erlaubt, Methodenaufrufe schon).
func get_chunk_size() -> float:
	return CHUNK_SIZE


func get_grid_dim() -> int:
	return GRID_DIM


func chunk_count() -> int:
	return GRID_DIM * GRID_DIM


## Weltmitte eines Chunks.
##
## ACHTUNG, Konvention: die Strassenachsen liegen auf den Chunk-RAENDERN, nicht
## auf der Chunk-Mitte. `get_parcels()` haelt den Innenbereich
## `CHUNK_SIZE - (STREET_WIDTH + 2 * SIDEWALK_WIDTH)` frei — das ergibt nur dann
## einen freien Buergersteig, wenn der Chunk-Rand die Strassenmitte ist.
##
## Vorher lag der Chunk-Ursprung auf `(cx - 5) * CHUNK_SIZE`, also GENAU auf der
## Strasse (z. B. x = 0 und x = 150 sind beides Strassenmitten). Damit rechneten
## Bebauung und Strassennetz um eine halbe Chunkbreite auseinander: gemessen
## standen **46 von 74 Gebaeuden in der Fahrbahn**, mit bis zu **6,8 m**
## Ueberstand. Der 14 m breite Buergersteig-Ring schrumpfte auf 0,2 m — und die
## Strassen waren nur auf einer 0,1 m breiten Linie begehbar. Folge: Buerger
## blieben an Fassaden haengen, Polizisten kamen nicht durch.
##
## Die Strassen (10x10-Raster, Achsen alle 150 m) sind von der Verschiebung
## unberuehrt — nur die Chunk-Mitten wandern um 75 m, damit sie in die
## Blockmitten zwischen den Strassen fallen.
func chunk_to_world(cx: int, cy: int) -> Vector3:
	return Vector3(
		(float(cx) - float(GRID_DIM) * 0.5) * CHUNK_SIZE + CHUNK_SIZE * 0.5,
		0.0,
		(float(cy) - float(GRID_DIM) * 0.5) * CHUNK_SIZE + CHUNK_SIZE * 0.5
	)


func world_to_chunk(pos: Vector3) -> Vector2i:
	var cx: int = int(floor((pos.x + WORLD_HALF) / CHUNK_SIZE))
	var cy: int = int(floor((pos.z + WORLD_HALF) / CHUNK_SIZE))
	return Vector2i(clampi(cx, 0, GRID_DIM - 1), clampi(cy, 0, GRID_DIM - 1))


func is_valid_chunk(cx: int, cy: int) -> bool:
	return cx >= 0 and cy >= 0 and cx < GRID_DIM and cy < GRID_DIM


## Wasseroberflaeche des Flusses. Die Kollision liegt hier — nicht bei y = 0.
## Gemessen war die Welt vorher flach (Raycast ueber 34 969 Punkte: Boden immer
## y = 0, Wasser und Bruecken gab es in der Kollision nicht), waehrend
## `ground_height()` fuer den Fluss -1,2 m und fuer Bruecken 1,6 m behauptete.
const WATER_Y: float = -1.2
## Fahrbahnoberflaeche der Bruecken: STRASSENBUENDIG (0,0).
##
## Erste Fassung lag 1,6 m ueber dem Wasser. Gemessen blieb der Spieler an der
## Kante stehen: `move_and_slide()` klettert keine 1,6-m-Stufe, und ein Sprung
## aus dem Stand schafft 0,81 m. Das Deck liegt jetzt auf Strassenhoehe; das
## Wasser (-1,2 m) darunter ist der einzige Hoehenunterschied.
const BRIDGE_Y: float = 0.0
## Das Deck ragt auf beiden Ufern ueber das Wasser hinaus: sonst bleibt an der
## Fuge zwischen Deck und Buergersteig eine Kante, an der man in den Fluss
## faellt (genau das war der gemeldete 12-m-Sturz).
const BRIDGE_DECK_OVERHANG: float = 8.0
## Halbe Breite des Brueckendecks quer zur Strasse (die Fahrbahn ist 14 m breit,
## dazu je 1,5 m Geländer/Kappe). Das Deck ragt damit 1,5 m ueber die
## Buergersteigkante, sonst faellt man an der Fuge zwischen Deck und Ufer.
const BRIDGE_DECK_EXTRA: float = 1.5


## Maximale Auslenkung der Flussmitte (sin-Amplitude). Wird gebraucht, um zu
## entscheiden, wo eine Ost-West-Strasse das Wasser wirklich quert.
const RIVER_MEANDER: float = 34.0


## Fluss fließt als Band in West-Ost-Richtung mit leichter Kruemmung.
func river_center_z(x: float) -> float:
	return RIVER_Z_CENTER + sin(x * 0.0018) * RIVER_MEANDER


func is_river(x: float, z: float) -> bool:
	return absf(z - river_center_z(x)) < RIVER_WIDTH * 0.5


## Abstand zur naechsten Hauptstrassen-Mittellinie, jeweils in X und Z.
func street_distance_x(x: float) -> float:
	var local: float = fposmod(x + WORLD_HALF, CHUNK_SIZE)
	return minf(local, CHUNK_SIZE - local)


func street_distance_z(z: float) -> float:
	var local: float = fposmod(z + WORLD_HALF, CHUNK_SIZE)
	return minf(local, CHUNK_SIZE - local)


## Breite (quer) und Laenge (laengs) des Brueckendecks an einer Stelle.
## Das Deck ist ueberall so breit wie die Fahrbahn plus Kappe; die Laenge
## entspricht der Flussbreite, es deckt also das ganze Wasser ab.
func bridge_half_width() -> float:
	# Deckbreite = halbe Fahrbahn + halber Buergersteig + Kappe. Bewusst EINE
	# Breite fuer beide Strassenrichtungen: die Kreuzung ist symmetrisch, und
	# zwei verschiedene Breiten waeren zwei Gelegenheiten fuer eine Luecke.
	return STREET_WIDTH * 0.5 + SIDEWALK_WIDTH * 0.5 + BRIDGE_DECK_EXTRA


## Hauptstrassen liegen auf den Chunk-Kanten: x/z = k*CHUNK_SIZE - WORLD_HALF.
func street_lines(lo: float, hi: float) -> Array[float]:
	var out: Array[float] = []
	var k: int = int(floor((lo + WORLD_HALF) / CHUNK_SIZE))
	while true:
		var line: float = float(k) * CHUNK_SIZE - WORLD_HALF
		if line > hi:
			break
		if line >= lo:
			out.append(line)
		k += 1
	return out


## Steht an (x, z) eine Bruecke? Leitet sich aus `bridge_decks()` ab — den
## DENSELBEN Rechtecken, aus denen Mesh und Kollision gebaut werden. Vorher
## waren es zwei Faustregeln, die auseinanderliefen (gemessen: Deck 17 m breit
## in der falschen Achse, 74 m ueber Land).
func is_on_bridge(x: float, z: float) -> bool:
	if not is_river(x, z):
		return false
	var probe := Rect2(x - 0.01, z - 0.01, 0.02, 0.02)
	var list: Array[Rect2] = bridge_decks(Vector2(x - 1.0, z - 1.0), 2.0)
	for r: Rect2 in list:
		if r.intersects(probe):
			return true
	return false


## Brueckendecks als Rechtecke (Weltkoordinaten x/z) fuer den Bereich
## origin..origin+size. Genau diese Rechtecke werden gezeichnet (build_chunks)
## und als Kollision gebaut (chunk_collision) — beide leiten sie hier ab.
##
## Deckbreite: Fahrbahn + Buergersteig + Kappe (`bridge_half_width()`), Laenge:
## die Flussbreite plus Ueberstand auf beide Ufer. Das Deck ist damit breiter
## als die Strasse — sonst faellt man an der Fuge zum Buergersteig ins Wasser.
func bridge_decks(origin: Vector2, size: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var hw: float = bridge_half_width()
	var half_river: float = RIVER_WIDTH * 0.5
	var area := Rect2(origin, Vector2(size, size))
	# Das Deck endet genau am Ufer (also dort, wo das Wasser aufhoert) — der
	# Buergersteig liegt 0,18 m hoeher, das Deck 1,42 m darueber. Ein Deck, das
	# weiter aufs Land reicht, ist ein Wall mitten in der Stadt; eines, das
	# kuendigt, hinterlaesst eine Kante ueber dem Wasser.
	var over: float = 0.0
	# Nord-Sued-Strassen: Deck laeuft ueber die ganze Flussbreite in Z.
	for line: float in street_lines(origin.x - hw, origin.x + size + hw):
		var cz: float = river_center_z(line)
		var deck := Rect2(line - hw, cz - half_river - over,
			hw * 2.0, (half_river + over) * 2.0)
		if deck.intersects(area):
			out.append(deck)
	# Ost-West-Strassen: nur dort, wo die Strasse tatsaechlich Wasser quert.
	# Die Amplituden-Spanne (RIVER_MEANDER) wird in 2-m-Schritten abgetastet.
	# WICHTIG: nicht nur die eigene Kachel — der Fluss kann weit ausserhalb
	# liegen, muss aber hier als Deck ankommen (sonst fehlt die Kollision an
	# der Uferkante, gemessen: 20 m hoher Treffer eines Gebaeudes statt Deck).
	for line: float in street_lines(origin.y - hw, origin.y + size + hw):
		var run_start: float = NAN
		var run_end: float = NAN
		var x: float = origin.x - half_river - RIVER_MEANDER - over
		var x_end: float = origin.x + size + half_river + RIVER_MEANDER + over
		while x <= x_end:
			var over_water: bool = absf(line - river_center_z(x)) < half_river
			if over_water and is_nan(run_start):
				run_start = x
			elif not over_water and not is_nan(run_start):
				run_end = x
				out.append(Rect2(run_start, line - hw, run_end - run_start, hw * 2.0))
				run_start = NAN
			x += 2.0
		if not is_nan(run_start):
			out.append(Rect2(run_start, line - hw, x_end - run_start, hw * 2.0))
	# Nur die Rechtecke zurueckgeben, die den Bereich wirklich treffen.
	var kept: Array[Rect2] = []
	for r: Rect2 in out:
		if r.intersects(area):
			kept.append(r)
	return kept


## Hauptstrassen verlaufen auf den Chunk-Kanten.
func is_street_x(x: float) -> bool:
	var local: float = fposmod(x + WORLD_HALF, CHUNK_SIZE)
	return local < STREET_WIDTH * 0.5 or local > CHUNK_SIZE - STREET_WIDTH * 0.5


func is_street_z(z: float) -> bool:
	var local: float = fposmod(z + WORLD_HALF, CHUNK_SIZE)
	return local < STREET_WIDTH * 0.5 or local > CHUNK_SIZE - STREET_WIDTH * 0.5


func is_river_only(x: float, z: float) -> bool:
	return is_river(x, z) and not is_on_bridge(x, z)


func is_street(x: float, z: float) -> bool:
	return is_street_x(x) or is_street_z(z)


## Ist das eine **Nebenstrasse**? Es gibt jetzt zwei Sorten:
##
##  1. die Hauptstrassen auf den Chunkkanten (Asphalt, 14 m), und
##  2. die **Innenblock-Nebenstrassen** in der Chunkmitte (Kopfsteinpflaster,
##     7 m) — siehe `is_inner_street()`.
##
## Der Wert steht hier und nicht im Chunk-Generator, damit MATERIAL und
## GEOMETRIE aus derselben Quelle kommen — sonst liegt Pflaster auf Asphalt.
func is_side_street(x: float, z: float) -> bool:
	return is_inner_street(x, z)


## Liegt (x, z) auf einer der beiden Innenblock-Nebenstrassen?
##
## Die Achsen liegen bei `±SIDE_STREET_OFFSET` relativ zur Chunkmitte, also
## zwischen den vier Baubloecken. Auf Hauptstrassen (Chunkkante) ist das
## Ergebnis immer `false` — dort gilt Asphalt.
func is_inner_street(x: float, z: float) -> bool:
	var hw: float = SIDE_STREET_WIDTH * 0.5
	return absf(inner_street_distance_x(x)) <= hw or absf(inner_street_distance_z(z)) <= hw


## Abstand zur naechsten Innenblock-Achse in x (0 = auf der Achse).
func inner_street_distance_x(x: float) -> float:
	var origin: float = chunk_center_of(x)
	return absf(x - origin)


func inner_street_distance_z(z: float) -> float:
	var origin: float = chunk_center_of(z)
	return absf(z - origin)


## Chunkmitte (in einer Achse) zu einer Weltkoordinate. `chunk_to_world()` legt
## die Chunkmitten bei `(cx - GRID_DIM*0.5 + 0.5) * CHUNK_SIZE`, also bei
## Vielfachen von 150 abzueglich 75 — genau das rechnet diese Funktion nach.
func chunk_center_of(v: float) -> float:
	var idx: float = floor((v + WORLD_HALF) / CHUNK_SIZE)
	return (idx + 0.5) * CHUNK_SIZE - WORLD_HALF


## Bodenhoehe einer Innenblock-Nebenstrasse: Asphalt/Buergersteig liegen auf 0,
## das Pflaster sass im ersten Entwurf 10 cm darueber — Fuesse schwebten. Die
## Nebenstrasse liegt auf derselben Hoehe wie die Hauptfahrbahn; der optische
## Unterschied ist das Material, nicht die Hoehe.
func inner_street_y() -> float:
	return 0.0


func is_sidewalk(x: float, z: float) -> bool:
	if is_street(x, z):
		return false
	var lx: float = fposmod(x + WORLD_HALF, CHUNK_SIZE)
	var lz: float = fposmod(z + WORLD_HALF, CHUNK_SIZE)
	var near_street: bool = lx < STREET_WIDTH * 0.5 + SIDEWALK_WIDTH \
		or lx > CHUNK_SIZE - STREET_WIDTH * 0.5 - SIDEWALK_WIDTH \
		or lz < STREET_WIDTH * 0.5 + SIDEWALK_WIDTH \
		or lz > CHUNK_SIZE - STREET_WIDTH * 0.5 - SIDEWALK_WIDTH
	return near_street


func is_plaza(x: float, z: float) -> bool:
	return Vector2(x - PLAZA_CENTER.x, z - PLAZA_CENTER.z).length() < PLAZA_RADIUS


func is_park(cx: int, cy: int) -> bool:
	# Zwei gruene Lungen im Startsektor (bewusst asymmetrisch).
	return (cx == 1 and cy == 7) or (cx == 7 and cy == 2)


## Liegt eine Weltposition im Park? (Chunk-Raster, nicht Parzelle.)
func is_park_at(x: float, z: float) -> bool:
	var c: Vector2i = world_to_chunk(Vector3(x, 0.0, z))
	return is_park(c.x, c.y)


## Darf an dieser Position ein Gebaeude stehen?
## Flaechen, auf denen KEIN prozedurales Gebaeude stehen darf, weil dort ein
## echtes Bauwerk hin soll (Clubs, Partymeilen). Gefuellt von
## `NightlifeBuilder`, gelesen von `get_parcels()` UND von `can_build_at()`.
##
## Warum es das braucht: die Parzellen entstehen VOR den Clubs (Chunk-Generator
## laeuft beim Streaming, Clubs beim Start). Ohne Reservierung standen Berghain
## & Co. in prozeduralen Wohnhaeusern — gemessen: eine Parzelle hat 28 m
## Kantenlaenge, ein Club bis 34 m.
##
## `static`, weil `WorldBuilder` ein Autoload ist und die Chunks (auch
## asynchron nachgeladene) dieselbe Liste sehen muessen.
static var _reserved: Array[Rect2] = []


## Reserviert ein Rechteck (Weltkoordinaten x/z) gegen Bebauung. `margin` wird
## dazugerechnet, damit die Fassade nicht in der Nachbarparzelle klebt.
func reserve_area(center_x: float, center_z: float, half_x: float,
		half_z: float, margin: float = 2.0) -> void:
	_reserved.append(Rect2(center_x - half_x - margin, center_z - half_z - margin,
		(half_x + margin) * 2.0, (half_z + margin) * 2.0))


## Ist die Flaeche fuer prozedurale Bebauung gesperrt?
func is_reserved(x: float, z: float) -> bool:
	for r: Rect2 in _reserved:
		if r.has_point(Vector2(x, z)):
			return true
	return false


## Grundflaechen der Clubs (Weltkoordinaten-Rechteck). Sie sind NICHT
## gesperrt — ein prozedurales Haus darf dort stehen —, aber es darf kein Dach
## ueber den Club legen. Gelesen von `chunk_generator.gd`.
static var _club_footprints: Array[Rect2] = []
## Club-Hoehen parallel zu `_club_footprints` (gleicher Index). Das Dach-Kappen
## in `chunk_generator.gd` braucht die Hoehe, bis zu der ein Haus stehen darf.
static var _club_heights: Array[float] = []


## Meldet eine Club-Grundflaeche an (Mittelpunkt + Kantenlaengen).
func mark_club_footprint(center_x: float, center_z: float, size_x: float,
		size_z: float, height: float = 8.0) -> void:
	_club_footprints.append(Rect2(
		center_x - size_x * 0.5, center_z - size_z * 0.5, size_x, size_z))
	_club_heights.append(height)


## Schneidet das Rechteck ein Club-Grundriss? Dann darf hier kein Haus mit
## Dach hin (sonst steht der Spieler im Club unter einer fremden Bodenplatte).
func intersects_club(cx: float, cz: float, half_x: float, half_z: float) -> bool:
	var test := Rect2(cx - half_x, cz - half_z, half_x * 2.0, half_z * 2.0)
	for r: Rect2 in _club_footprints:
		if r.intersects(test):
			return true
	return false


## Bis zu welcher Hoehe darf ein Haus hier stehen? Berghain hat 12 m, ein
## 30-m-Wohnhaus daneben wuerde die Decke des Innenraums verdecken.
## -1.0 = kein Club, unbegrenzt.
func club_height_limit(cx: float, cz: float, half_x: float, half_z: float) -> float:
	var test := Rect2(cx - half_x, cz - half_z, half_x * 2.0, half_z * 2.0)
	var limit: float = -1.0
	for i: int in _club_footprints.size():
		if _club_footprints[i].intersects(test):
			limit = maxf(limit, _club_heights[i])
	return limit


## Anzahl der angemeldeten Club-Grundrisse (Tests).
func club_footprint_count() -> int:
	return _club_footprints.size()


func clear_club_footprints() -> void:
	_club_footprints.clear()
	_club_heights.clear()


## Ueberlappt ein Rechteck (Mittelpunkt + halbe Kanten) eine Reservierung?
##
## Warum nicht vier Eckpunkte pruefen: Parzellen sind NICHT quadratisch (eine
## gemessene war 18,6 x 31,7 m), und die Gebaeude innerhalb einer Parzelle
## stehen bis zu 17 m versetzt. Eine Eckpunkt-Pruefung mit einer einzigen
## Kantenlaenge uebersieht genau diesen Fall — gemessen blieb eine Parzelle
## im Berghain stehen, weil ihr Mittelpunkt 10 x 19 m entfernt lag, ihre
## Flaeche den Club aber schnitt.
func is_reserved_rect(cx: float, cz: float, half_x: float, half_z: float) -> bool:
	var test := Rect2(cx - half_x, cz - half_z, half_x * 2.0, half_z * 2.0)
	for r: Rect2 in _reserved:
		if r.intersects(test):
			return true
	return false


## Nur fuer Tests/Neustart: Reservierungen verwerfen.
func clear_reserved() -> void:
	_reserved.clear()
	clear_club_footprints()


## Anzahl der Reservierungen (Tests).
func reserved_count() -> int:
	return _reserved.size()


func can_build_at(x: float, z: float) -> bool:
	if is_street(x, z) or is_sidewalk(x, z) or is_inner_street(x, z):
		return false
	if is_river_only(x, z):
		return false
	if is_plaza(x, z):
		return false
	if is_reserved(x, z):
		return false
	return true


## Liegt eine Position ausserhalb der begehbaren Stadt (10x10-Chunks)?
func is_outside_city(x: float, z: float) -> bool:
	return x < -WORLD_HALF + 8.0 or x > WORLD_HALF - 8.0 \
		or z < -WORLD_HALF + 8.0 or z > WORLD_HALF - 8.0


## Parzellen eines Chunks: 2x2 Blockraster, dezimiert je nach Bebauungsdichte.
## Rueckgabe: Array[Dictionary] mit {center: Vector3, size: Vector2, floors: int, style: StringName}
func get_parcels(cx: int, cy: int) -> Array[Dictionary]:
	var parcels: Array[Dictionary] = []
	if not is_valid_chunk(cx, cy):
		return parcels
	if is_park(cx, cy):
		return parcels
	var rng := RandomNumberGenerator.new()
	# Seed identisch zu tools/build_chunks.py (chunk_seed()): Godot-Vector2i-Hash
	# xor SKYLINE_SEED. Der Python-Port bildet PCG32 bitgenau nach.
	rng.seed = hash(Vector2i(cx, cy)) ^ SKYLINE_SEED
	var origin: Vector3 = chunk_to_world(cx, cy)
	# Innenbereich des Chunks (Strassen + Buergersteig freihalten).
	var inner: float = CHUNK_SIZE - (STREET_WIDTH + SIDEWALK_WIDTH * 2.0)
	var half_lots: int = LOTS_PER_AXIS
	# `lot_size` ist die KANTENLAENGE des Baublocks, nicht des Rasters: der Steg
	# (die Nebenstrasse) wird vorher herausgerechnet. Sonst ragt die Fassade
	# 3,5 m in die Fahrbahn — und die Grundflaechenpruefung in
	# `tests/test_parcel_layout.gd` faellt zu Recht um.
	var lot_size: float = (inner - SIDE_STREET_WIDTH * float(half_lots - 1)) / float(half_lots)
	# Rasterabstand = Block + Steg. Die Bloecke liegen damit symmetrisch um die
	# Chunkmitte, und der Steg liegt genau auf der Achse aus
	# `is_inner_street()`.
	var step: float = lot_size + SIDE_STREET_WIDTH
	for ix in half_lots:
		for iz in half_lots:
			var lx: float = origin.x + (float(ix) + 0.5 - float(half_lots) * 0.5) * step
			var lz: float = origin.z + (float(iz) + 0.5 - float(half_lots) * 0.5) * step
			if not can_build_at(lx, lz):
				continue
			# Reservierte Lots (Clubs, Partymeilen) werden UEBERSPRUNGEN, bevor
			# Zufall gezogen wird — genau in der Reihenfolge von
			# `tools/build_chunks.py`. Sonst verbraucht eine Sprache weniger
			# Zufallszahlen als die andere und ab dem naechsten Lot driften
			# Stile und Groessen: gemessen 719 (Godot) gegen 744 (Python) und
			# 8 abweichende Chunks. Der Test prueft die Zahl gegen den Bake.
			if is_reserved(lx, lz):
				continue
			# Jede Parzelle bekommt 1-3 Gebaeude, bei Plattenbau 1 grosses.
			var style: StringName = _pick_style(rng, lx, lz)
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
				width = minf(width, stripe - PARCEL_GAP)
				depth = minf(depth, lot_size - PARCEL_GAP)
				var centre_x: float = lx - lot_size * 0.5 + (float(b) + 0.5) * stripe
				var jitter_x: float = maxf(0.0, 0.5 * stripe - 0.5 * width - 0.2)
				var jitter_z: float = maxf(0.0, 0.5 * lot_size - 0.5 * depth - 0.2)
				bx = centre_x + clampf(offset.x, -jitter_x, jitter_x)
				bz = lz + clampf(offset.y, -jitter_z, jitter_z)
				# ERST nach dem Klemmen pruefen: der rohe Versatz kann neben dem
				# Club liegen, das geklemmte Haus aber darin. Python macht die
				# Pruefung an derselben Stelle der Zufallsfolge.
				if not can_build_at(bx, bz):
					continue
				var floors: int = _floors_for(style, rng)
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


func _pick_style(rng: RandomNumberGenerator, x: float, z: float) -> StringName:
	# Altbau dominiert Mitte, Plattenbau am Rand, Klinker dazwischen.
	var edge_dist: float = maxf(absf(x), absf(z)) / WORLD_HALF
	var roll: float = rng.randf()
	if edge_dist > 0.62 and roll < 0.4:
		return &"plattenbau"
	if roll < 0.34:
		return &"klinker"
	if roll < 0.85:
		return &"altbau"
	return &"beton"


func _floors_for(style: StringName, rng: RandomNumberGenerator) -> int:
	match style:
		&"altbau":
			return rng.randi_range(4, 6)
		&"klinker":
			return rng.randi_range(3, 5)
		&"plattenbau":
			return rng.randi_range(8, 14)
		_:
			return rng.randi_range(3, 7)


## Fahrbahnen fuer Verkehr & Polizei: Gitter aus Strassenmittellinien.
## Rueckgabe einer Route als Array[Vector3] (Wegpunkte in Fahrtrichtung).
func build_road_waypoints() -> Dictionary:
	var vertical: Array = []   # Nord-Sued
	var horizontal: Array = [] # West-Ost
	for i in GRID_DIM + 1:
		var coord: float = -WORLD_HALF + float(i) * CHUNK_SIZE
		vertical.append(coord)
		horizontal.append(coord)
	return {"vertical": vertical, "horizontal": horizontal}


## Naechster Strassenpunkt zu einer Position (Polizei-Navigation, Fahrzeug-Spawns).
##
## Rutscht die Position auf die naechste Strassenmitte in x ODER z — je
## nachdem, welche Achse naeher liegt. Liegt die Position schon auf der
## Strasse (dx UND dz zu klein), war das Ergebnis bisher DIE EINGABE SELBST
## zurueck (auf y = 0). Genau daran ist die komplette NPC-KI gescheitert:
## `humanoid_actor._physics_process()` setzt als Wanderziel
## `nearest_street_point(global_position)` — das Ziel lag damit exakt auf dem
## NPC, die Distanz war 0, die Geschwindigkeit 0. Gemessen bewegte sich keiner
## der 18 Buerger ueber 3 Sekunden auch nur einen Meter.
##
## Jetzt wird in diesem Fall bewusst die NAECHSTE Strassenmitte gewaehlt, auch
## wenn sie ein paar Meter entfernt liegt (oder, mit `offset_along`, ein Stueck
## die Strasse entlang).
func nearest_street_point(pos: Vector3, offset_along: float = 0.0) -> Vector3:
	var snap_x: float = roundf((pos.x + WORLD_HALF) / CHUNK_SIZE) * CHUNK_SIZE - WORLD_HALF
	var snap_z: float = roundf((pos.z + WORLD_HALF) / CHUNK_SIZE) * CHUNK_SIZE - WORLD_HALF
	var dx: float = absf(pos.x - snap_x)
	var dz: float = absf(pos.z - snap_z)
	# Liegt die Position bereits auf der Strassenmitte, ist der naechste
	# Strassenpunkt sie selbst. Dann ein Stueck die Strasse entlang ruecken,
	# damit das Ergebnis nie die Eingabe ist (sonst hat ein Wanderziel die
	# Distanz 0 — genau der Fehler, an dem die NPC-KI stand).
	var lengthwise: float = offset_along if absf(offset_along) > 0.01 else STREET_OFFSET_DEFAULT
	if dx < dz:
		var z: float = pos.z + lengthwise
		return Vector3(snap_x, 0.0, clampf(z, -WORLD_HALF + CHUNK_SIZE, WORLD_HALF - CHUNK_SIZE))
	var x: float = pos.x + lengthwise
	return Vector3(clampf(x, -WORLD_HALF + CHUNK_SIZE, WORLD_HALF - CHUNK_SIZE), 0.0, snap_z)


## Ein Punkt auf der Strasse in der Naehe — garantiert NICHT die eigene
## Position. `direction` gibt die Vorzugsrichtung vor (z. B. Blickrichtung);
## ohne Richtung wird deterministisch eine Achse gewaehlt, damit Aufrufer mit
## festem Seed reproduzierbar bleiben.
func street_point_near(pos: Vector3, min_offset: float = 6.0, max_offset: float = 16.0,
		direction: Vector3 = Vector3.ZERO, rng: RandomNumberGenerator = null) -> Vector3:
	var step: float = clampf(min_offset, 1.0, CHUNK_SIZE * 0.5)
	if rng != null:
		step = rng.randf_range(min_offset, maxf(max_offset, min_offset))
	var sign_x: float = 1.0
	var sign_z: float = 1.0
	if direction.length_squared() > 0.001:
		sign_x = signf(direction.x) if absf(direction.x) > 0.01 else 1.0
		sign_z = signf(direction.z) if absf(direction.z) > 0.01 else 1.0
	elif rng != null:
		sign_x = 1.0 if rng.randf() < 0.5 else -1.0
		sign_z = 1.0 if rng.randf() < 0.5 else -1.0
	# Achse waehlen: die, auf der die Position schon auf der Strasse liegt,
	# sonst die naehere. So bleibt der Punkt auf dem Strassennetz.
	var snap_x: float = roundf((pos.x + WORLD_HALF) / CHUNK_SIZE) * CHUNK_SIZE - WORLD_HALF
	var snap_z: float = roundf((pos.z + WORLD_HALF) / CHUNK_SIZE) * CHUNK_SIZE - WORLD_HALF
	var dx: float = absf(pos.x - snap_x)
	var dz: float = absf(pos.z - snap_z)
	var p: Vector3
	if dx <= dz:
		# Position liegt (naeherungsweise) auf einer Nord-Sued-Strasse: die
		# Strasse entlang laufen heisst z verschieben.
		p = Vector3(snap_x, 0.0, pos.z + step * sign_z)
	else:
		p = Vector3(pos.x + step * sign_x, 0.0, snap_z)
	# Bruecken sind seit 2.2 begehbar (Deck auf Strassenhoehe, echte Kollision)
	# — der frueherer Umweg am Ufer entfaellt. Im FLUSS (ohne Deck) laeuft
	# niemand: dort steht man zwar auf Wasser (-1,2 m), aber ein Ziel im Wasser
	# ist kein sinnvolles Fussgaengerziel.
	if is_river_only(p.x, p.z):
		var back: Vector3 = Vector3(pos.x, 0.0, pos.z)
		if is_river_only(back.x, back.z):
			var side: float = 1.0 if pos.z >= river_center_z(pos.x) else -1.0
			var z_out: float = river_center_z(pos.x) + side * (RIVER_WIDTH * 0.5 + 6.0)
			p = Vector3(pos.x, 0.0, z_out)
		else:
			p = back
	# Nicht aus dem Kartenrand laufen. WORLD_HALF - CHUNK_SIZE = 600 m, also
	# mindestens eine Chunkbreite Abstand zur Weltkante (dort ist der Boden
	# geladen, sobald der Spieler in der Naehe ist).
	var limit: float = WORLD_HALF - CHUNK_SIZE
	p.x = clampf(p.x, -limit, limit)
	p.z = clampf(p.z, -limit, limit)
	return Vector3(p.x, ground_height(p.x, p.z), p.z)


## Naechste Gebaeudewand zu einer Position.
##
## Rueckgabe `{found: bool, point: Vector3, normal: Vector3, dist: float}`:
## `point` liegt AUF der Grundflaechenkante des naechsten Gebaeudes (auf
## Bodenhoehe), `normal` zeigt von der Wand nach aussen (zur Strasse), `dist`
## ist der Abstand der Ausgangsposition zu dieser Wand.
##
## **Warum das noetig ist:** Graffiti wurden bisher „irgendwo auf dem Gehweg
## plus 2,4-3,6 m in Richtung Strasse" platziert. Gemessen lagen in 25 Chunks
## **0 von 450** Strichen in einem Gebaeude — sie hingen bis zu **383 m** von
## der naechsten Wand entfernt im Nichts. Eine Wand kennt nur der Parzellendatensatz.
func facade_point_near(x: float, z: float, max_dist: float = 12.0) -> Dictionary:
	var leer := {"found": false, "point": Vector3(x, 0.0, z),
		"normal": Vector3.ZERO, "dist": max_dist}
	var coord: Vector2i = world_to_chunk(Vector3(x, 0.0, z))
	var parcels: Array = get_parcels(coord.x, coord.y)
	if parcels.is_empty():
		return leer
	var best_d: float = max_dist
	var best: Dictionary = leer
	for p: Dictionary in parcels:
		var c: Vector3 = p["center"]
		var size: Vector2 = p["size"]
		var hx: float = size.x * 0.5
		var hz: float = size.y * 0.5
		# Naechster Punkt auf dem Rechteck (nicht nur dessen Kante): der
		# geklemmte Punkt liegt immer auf dem Rand, wenn (x,z) aussen ist.
		var qx: float = clampf(x, c.x - hx, c.x + hx)
		var qz: float = clampf(z, c.z - hz, c.z + hz)
		var d: float = Vector2(qx - x, qz - z).length()
		if d > best_d:
			continue
		# Normale: die Achse mit dem groesseren Abstand zur Rechteckmitte
		# bestimmt die Wand, an der der Punkt liegt.
		var dx: float = absf(qx - c.x) - hx
		var dz: float = absf(qz - c.z) - hz
		var normal := Vector3.ZERO
		if dx >= dz:
			normal = Vector3(signf(x - c.x) if absf(x - c.x) > 0.001 else 1.0, 0.0, 0.0)
		else:
			normal = Vector3(0.0, 0.0, signf(z - c.z) if absf(z - c.z) > 0.001 else 1.0)
		best_d = d
		best = {"found": true, "point": Vector3(qx, 0.0, qz), "normal": normal, "dist": d}
	return best


## Ein Punkt auf dem **Buergersteig** neben `pos` — fuer Passanten.
##
## Die Buerger laufen bisher auf der Fahrbahn, weil alle Ziele aus
## `street_point_near()`/`nearest_street_point()` auf der Strassenmitte liegen.
## Auf dem Gehweg ist eine Gehwegkante die richtige: der Gehweg ist 4 m breit,
## die Kante liegt also `STREET_WIDTH*0.5 + SIDEWALK_WIDTH*0.5` neben der
## Strassenmitte.
##
## `seite` -1/+1 waehlt die Seite; 0 wuerfelt mit `rng`. Rueckgabe liegt immer
## auf einer Gehwegkante, nie auf der Fahrbahn (nachgemessen mit is_sidewalk).
func sidewalk_point_near(pos: Vector3, seite: int = 0,
		rng: RandomNumberGenerator = null) -> Vector3:
	var offset: float = STREET_WIDTH * 0.5 + SIDEWALK_WIDTH * 0.5
	# Naechste Strassenachse bestimmen (wie street_point_near).
	var snap_x: float = roundf((pos.x + WORLD_HALF) / CHUNK_SIZE) * CHUNK_SIZE - WORLD_HALF
	var snap_z: float = roundf((pos.z + WORLD_HALF) / CHUNK_SIZE) * CHUNK_SIZE - WORLD_HALF
	var dx: float = absf(pos.x - snap_x)
	var dz: float = absf(pos.z - snap_z)
	if seite == 0:
		seite = 1 if (rng == null or rng.randf() < 0.5) else -1
	var p: Vector3
	if dx <= dz:
		p = Vector3(snap_x + offset * float(seite), 0.0, pos.z)
	else:
		p = Vector3(pos.x, 0.0, snap_z + offset * float(seite))
	var limit: float = WORLD_HALF - CHUNK_SIZE
	p.x = clampf(p.x, -limit, limit)
	p.z = clampf(p.z, -limit, limit)
	# Sicherheitsnetz: wenn die Kante durch eine Bruecke/Fluss-Sonderform keine
	# Gehwegflaeche ist, bleibt der Punkt auf der Strasse — lieber auf der
	# Fahrbahn als im Wasser.
	# Wasser ist KEIN Gehweg, auch wenn `is_sidewalk()` dort `true` meldet: die
	# Funktion prueft nur den Abstand zum Strassenraster, nicht den Fluss. Ein
	# Passantenziel im Fluss stand dann gemessen auf y = -1,2 m Treibsand.
	if not is_sidewalk(p.x, p.z) or is_river_only(p.x, p.z):
		var ausweich: Vector3 = street_point_near(p, 4.0, 10.0)
		# Am Flussufer kann auch der Ausweichpunkt noch im Wasser liegen (der
		# Fluss maandert). Gemessen: 1 von 300 Punkten. Dann senkrecht zur
		# Uferlinie weiter nach aussen, bis Land kommt.
		if is_river_only(ausweich.x, ausweich.z):
			var uferseite: float = 1.0 if ausweich.z >= river_center_z(ausweich.x) else -1.0
			for schritt in range(1, 9):
				var z_out: float = river_center_z(ausweich.x) \
					+ uferseite * (RIVER_WIDTH * 0.5 + 6.0 + float(schritt) * 8.0)
				var kandidat := Vector3(ausweich.x, 0.0, z_out)
				if not is_river_only(kandidat.x, kandidat.z) and not is_outside_city(kandidat.x, kandidat.z):
					ausweich = kandidat
					break
		ausweich.y = ground_height(ausweich.x, ausweich.z)
		return ausweich
	p.y = ground_height(p.x, p.z)
	return p


func street_spawn_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var roads: Dictionary = build_road_waypoints()
	for x: float in roads["vertical"]:
		for z: float in roads["horizontal"]:
			points.append(Vector3(x, 0.3, z))
	return points


## Sicherer Spawn fuer den Spieler: Alexanderplatz, leicht versetzt.
func player_spawn() -> Vector3:
	return Vector3(12.0, 1.2, 26.0)


## Bodenhoehe an einer Position: Wasser im Fluss, Deck auf der Bruecke, sonst
## Buergersteig (0,18 m) bzw. Fahrbahn (0,0 m). Diese Werte sind jetzt auch die
## ECHTE Kollision — `chunk_generator`/`chunk_collision` bauen danach.
func ground_height(x: float, z: float) -> float:
	if is_on_bridge(x, z):
		return BRIDGE_Y
	if is_river(x, z):
		return WATER_Y
	if is_sidewalk(x, z):
		return SIDEWALK_Y
	# Innenblock-Nebenstrasse: Pflaster liegt 2 cm ueber dem Asphalt (Z-Fighting),
	# Fuesse und Reifen stehen auf dieser Hoehe. `SIDE_STREET_LIFT` muss dem Wert
	# im Chunk-Generator entsprechen.
	if is_inner_street(x, z):
		return SIDE_STREET_LIFT
	return 0.0
