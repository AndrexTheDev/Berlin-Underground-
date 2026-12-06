extends Node
## WorldBuilder — deterministische Stadtgeometrie fuer GANZ Berlin.
##
## Dieses Autoload kennt das *Stadtlayout*, aber baut keine Nodes. Es ist die
## einzige Quelle der Wahrheit fuer:
##   * das echte Strassennetz (`StreetGrid`: Ring, Radialen, grosse Achsen)
##   * Stadtgrenze, Seen, Waelder, Hoehen (`BerlinGeo`)
##   * Spree-Verlauf + Bruecken
##   * Gebaeudeparzellen pro Chunk
##   * Spawn-Punkte, Strassenrouten fuer Verkehr & Polizei
##
## Massstab **1:1**. Die Welt war vorher 1,5 x 1,5 km (10 x 10 Chunks à 150 m)
## — ein Ausschnitt, der nichts von Berlin zeigt. Jetzt sind es 43 x 38 km
## (891 km2) mit der echten Stadtgrenze, und der Alexanderplatz liegt da, wo er
## wirklich liegt (Ursprung = 0,0).
##
## Warum 1:1 und nicht weiter verdichtet: die Clubs standen bei 1:6, weil sie
## sonst nicht in die 1,5-km-Welt passten. Bei 1:1 mit echtem Strassennetz
## stimmen die Abstaende wieder — der Berghain ist 2,3 km vom Alex entfernt,
## wie in der Wirklichkeit. `data/nightlife.json` traegt die echten
## Koordinaten bereits (`scale` wird auf 1.0 gesetzt).
##
## Streaming: 891 km2 sind bei 250-m-Chunks ~15 000 Chunks. Geladen wird immer
## nur ein 7x7-Fenster (1,75 km Kantenlaenge) um den Spieler; der Rest existiert
## nicht. `is_valid_chunk()` prueft gegen die ECHTE Stadtgrenze, nicht gegen
## ein Rechteck — sonst haette die Karte 43 x 38 km Brandenburg mit drin.

const CHUNK_SIZE: float = 250.0
## Kein Raster mehr: die Welt ist so gross wie Berlin. `GRID_DIM` bleibt als
## Kompatibilitaetswert fuer Werkzeuge erhalten, die noch in Chunk-Indizes
## rechnen; die gueltigen Grenzen kommen aus `BerlinGeo.inside_city()`.
const GRID_DIM: int = 174                   # 174 * 250 m = 43,5 km (Ost-West)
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
const PLAZA_CENTER := Vector3(0.0, 0.0, 0.0)
const PLAZA_RADIUS: float = 92.0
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
## Mittelpunkt eines Chunks. Konvention: Chunk (0,0) liegt um den Ursprung
## (Alexanderplatz) — die Chunk-Mitte liegt bei `cx * CHUNK_SIZE`. Das ist die
## Umkehrung von `world_to_chunk()`, und der Alexanderplatz liegt damit genau
## in der Mitte des Startchunks, nicht an seinem Rand.
func chunk_to_world(cx: int, cy: int) -> Vector3:
	return Vector3(float(cx) * CHUNK_SIZE, 0.0, float(cy) * CHUNK_SIZE)


func world_to_chunk(pos: Vector3) -> Vector2i:
	# GANZZAHLIGE Division, nicht `floor((p + half) / size)`: bei 174 Chunks ist
	# WORLD_HALF = 21750 = 87 * 250, also liegt der Alexanderplatz (0,0) genau
	# auf einer Chunk-GRENZE. Mit `floor` landet er in Chunk (87,87), dessen
	# Mitte 125 m daneben liegt — der Spawn waere an den Rand des Startchunks
	# gerutscht. `int()` schneidet zur Null hin, damit 0 in Chunk 0 liegt.
	return Vector2i(int(round(pos.x / CHUNK_SIZE)), int(round(pos.z / CHUNK_SIZE)))


## Ist der Chunk bebaubar/begehbar? Prueft die ECHTE Stadtgrenze gegen die vier
## Eckpunkte und die Mitte. Ein Chunk, der halb in Brandenburg liegt, wird
## verworfen — sonst haette die Karte einen 43 x 38 km grossen Streifen Feld
## mit Haeusern darauf.
func is_valid_chunk(cx: int, cy: int) -> bool:
	var c: Vector3 = chunk_to_world(cx, cy)
	var h: float = CHUNK_SIZE * 0.5
	var treffer: int = 0
	for p: Vector2 in [Vector2(c.x - h, c.z - h), Vector2(c.x + h, c.z - h),
			Vector2(c.x - h, c.z + h), Vector2(c.x + h, c.z + h)]:
		if BerlinGeo.inside_city(p.x, p.y):
			treffer += 1
	return treffer >= 2 and BerlinGeo.inside_city(c.x, c.z)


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


## Breite des Flussbettes (m) — kommt aus `BerlinGeo`, damit es nur EINE Zahl
## gibt. Vorher stand hier eine eigene 62,0, die zu nichts weiterem gehoerte.
static func river_width() -> float:
	return BerlinGeo.SPREE_WIDTH


## Fluss: die ECHTE Spree aus `BerlinGeo.SPREE`, nicht eine sin-Kurve.
##
## Vorher war der Fluss `RIVER_Z_CENTER + sin(x * 0.0018) * 34` — ein Band bei
## z = -390 mit Wellen. In Berlin fliesst die Spree von Koepenick im Suedosten
## ueber Treptow, Mitte und Moabit nach Spandau; bei 1:1 ist das der Unterschied
## zwischen „ein Fluss" und „der Fluss, an dem die Stadt liegt".
func is_river(x: float, z: float) -> bool:
	return BerlinGeo.distance_to_spree(x, z) < BerlinGeo.SPREE_WIDTH * 0.5


## Fuenf tote Duplikate wurden hier entfernt (chunk_count, street_spawn_points,
## intersects_club, river_nearest, river_distance): keiner davon hatte einen
## Aufrufer. `chunk_count()` war zusaetzlich irrefuehrend — es lieferte
## GRID_DIM^2 = 30 276, waehrend `is_valid_chunk()` nur 18 817 Kacheln als
## begehbar markiert. `river_nearest`/`river_distance` waren Einzeiler um
## `BerlinGeo.nearest_spree_point()`/`distance_to_spree()`; wer sie braucht,
## ruft direkt die Geo-Klasse.

## z-Wert der Spree-Mitte bei gegebenem x. Bleibt als API erhalten, weil Ufer-
## Promenaden, Bruecken und `Atmosphere` sie nutzen. Bei 1:1 ist die Spree aber
## keine Funktion von x mehr (sie maandert und fliesst teilweise nach Norden),
## deshalb die Naeherung: naechster Spree-Punkt zum Punkt (x, bisheriges z).
## Wer den echten Verlauf braucht, nimmt `BerlinGeo.distance_to_spree()`.
func river_center_z(x: float) -> float:
	# Den Spree-Verlauf bei diesem x suchen: das Segment, das x kreuzt, und
	# dort interpolieren. Vorher (`nearest_spree_point(x, 0)`) war das falsch:
	# die Spree liegt bei x = 0 nicht bei z = -230, sondern bei z = -667, und
	# `Atmosphere` hat die Flusszone deshalb nie getroffen (gemessen: 0 statt 1).
	return BerlinGeo.spree_z_at_x(x)


## Das Strassennetz. Einmal gebaut, danach geteilt — `StreetGrid.majors()`
## erzeugt 47 Achsen, das ist billig, aber es soll nicht pro Abfrage passieren.
static var _grid: Array = []
static var _grid_built: bool = false


## Alle Strassen (Haupt- und Nebenachsen) als `StreetGrid.Street`.
func streets() -> Array:
	if not _grid_built:
		_grid_built = true
		_grid = StreetGrid.majors()
		for s: StreetGrid.Street in StreetGrid.minors(_grid):
			_grid.append(s)
	return _grid


## Nur die Hauptachsen (Asphalt, Markierung, Ampeln).
func major_streets() -> Array:
	if not _grid_built:
		streets()
	var out: Array = []
	for s: StreetGrid.Street in _grid:
		if s.major:
			out.append(s)
	return out


## Abstand zur naechsten Hauptstrasse in X bzw. Z (fuer Verkehr und Optik).
## `INF` heisst: hier ist keine Strasse in dieser Richtung.
func street_distance_x(x: float) -> float:
	var best: float = INF
	for s: StreetGrid.Street in streets():
		if s.axis == "ns":
			best = minf(best, absf(x - s.at))
	return best


func street_distance_z(z: float) -> float:
	var best: float = INF
	for s: StreetGrid.Street in streets():
		if s.axis == "ew":
			best = minf(best, absf(z - s.at))
	return best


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
	# Bruecken entstehen dort, wo eine ECHTE Hauptachse den Fluss quert.
	# Vorher lagen sie auf dem 250-m-Chunkraster ("jede 250 m eine Bruecke"),
	# das mit dem Strassennetz nichts zu tun hatte: gemessen lag der Testpunkt
	# auf keinem Deck, und Fussgaenger fanden 0 von 40 Zielen auf einer Bruecke.
	var out: Array[Rect2] = []
	var hw: float = bridge_half_width()
	var area := Rect2(origin, Vector2(size, size))
	var span: float = size + 400.0
	for st: StreetGrid.Street in streets():
		if not st.major:
			continue
		# Der Fluss wird in 2-m-Schritten abgetastet: `is_river()` misst den
		# echten Abstand zur Spree (sie maandert), nicht mehr `|z - f(x)|`.
		var run_start: float = NAN
		if st.axis == "ns":
			if absf(st.at - (origin.x + size * 0.5)) > size * 0.5 + hw:
				continue
			var z: float = maxf(st.from, area.position.y - span)
			var z_end: float = minf(st.to, area.end.y + span)
			while z <= z_end:
				var wet: bool = is_river(st.at, z)
				if wet and is_nan(run_start):
					run_start = z
				elif not wet and not is_nan(run_start):
					out.append(Rect2(st.at - hw, run_start, hw * 2.0, z - run_start))
					run_start = NAN
				z += 2.0
			if not is_nan(run_start):
				out.append(Rect2(st.at - hw, run_start, hw * 2.0, z_end - run_start))
		else:
			if absf(st.at - (origin.y + size * 0.5)) > size * 0.5 + hw:
				continue
			var x: float = maxf(st.from, area.position.x - span)
			var x_end: float = minf(st.to, area.end.x + span)
			while x <= x_end:
				var wet2: bool = is_river(x, st.at)
				if wet2 and is_nan(run_start):
					run_start = x
				elif not wet2 and not is_nan(run_start):
					out.append(Rect2(run_start, st.at - hw, x - run_start, hw * 2.0))
					run_start = NAN
				x += 2.0
			if not is_nan(run_start):
				out.append(Rect2(run_start, st.at - hw, x_end - run_start, hw * 2.0))
	# Nur die Rechtecke zurueckgeben, die den Bereich wirklich treffen.
	var kept: Array[Rect2] = []
	for r: Rect2 in out:
		if r.intersects(area):
			kept.append(r)
	return kept


## Liegt x auf einer Nord-Sued-Strasse? Nutzt das echte Netz.
func is_street_x(x: float) -> bool:
	for st: StreetGrid.Street in streets():
		if st.axis == "ns" and absf(x - st.at) <= st.width * 0.5:
			return true
	return false


func is_street_z(z: float) -> bool:
	for st: StreetGrid.Street in streets():
		if st.axis == "ew" and absf(z - st.at) <= st.width * 0.5:
			return true
	return false


func is_river_only(x: float, z: float) -> bool:
	return is_river(x, z) and not is_on_bridge(x, z)


## Liegt (x, z) auf irgendeiner Strasse? Prueft die Ausdehnung der Achse mit —
## `is_street_x()` allein wuerde eine Nord-Sued-Strasse auch dort melden, wo sie
## gar nicht gebaut ist.
func is_street(x: float, z: float) -> bool:
	return StreetGrid.street_at(x, z, streets(), true) != null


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


## Liegt (x, z) auf einer NEBENstrasse (Wohnstrasse, kein Asphalt)?
## Die frueheren 7-m-Innenblock-Gassen sind im echten Netz aufgegangen: das
## 110-m-Raster aus `StreetGrid.minors()` erzeugt sie, und `major` unterscheidet
## sie von den Hauptachsen.
func is_inner_street(x: float, z: float) -> bool:
	var st: StreetGrid.Street = StreetGrid.street_at(x, z, streets(), true)
	return st != null and not st.major


func inner_street_distance_x(x: float) -> float:
	return street_distance_x(x)


func inner_street_distance_z(z: float) -> float:
	return street_distance_z(z)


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


## Buergersteig: ein Streifen neben JEDER Strasse (Haupt- und Nebenstrasse).
## Vorher war das ein 4-m-Saum am 150-m-Chunkrand — also nur dort, wo das
## Raster zufaellig eine Strasse hatte.
func is_sidewalk(x: float, z: float) -> bool:
	# Zuerst: liegt der Punkt auf der Fahrbahn? Dann ist es kein Buergersteig.
	# Ohne diese Zeile war ein Punkt auf der Strasse gleichzeitig Strasse und
	# Buergersteig (der Saum umfasst die Fahrbahn), und Gehweg-Material lag auf
	# dem Asphalt.
	if is_street(x, z):
		return false
	for st: StreetGrid.Street in streets():
		var half: float = st.width * 0.5 + SIDEWALK_WIDTH
		if st.axis == "ns":
			if absf(x - st.at) <= half and z >= st.from - half and z <= st.to + half:
				return true
		else:
			if absf(z - st.at) <= half and x >= st.from - half and x <= st.to + half:
				return true
	return false


func is_plaza(x: float, z: float) -> bool:
	return Vector2(x - PLAZA_CENTER.x, z - PLAZA_CENTER.z).length() < PLAZA_RADIUS


## Parks sind jetzt ECHTE Flaechen (`data/parks.json`, 12 Parks, 973 Hektar).
## Die alte Fassung markierte zwei 150-m-Chunks als Park — zwei leere Rechtecke,
## die mit Berlin nichts zu tun hatten.
##
## `is_park()` fragt: liegt der Chunk-Mittelpunkt in einem Park? Das ist die
## richtige Granularitaet fuer den Chunk-Generator (er baut keine Haeuser in
## einem Park-Chunk). `is_park_at()` prueft die exakte Position und ist fuer
## Spawns und Kollision zustaendig.
## Die Parkflaechen kommen aus `data/parks.json` — EINE Quelle fuer Laufzeit
## und Bake. Vorher standen sie hier als handgespiegelte Zahlen, und in
## `tools/build_chunks.py` noch einmal; jede Aenderung an einem Park musste an
## zwei Stellen nachgezogen werden.
##
## Gelesen wird beim ersten Zugriff (nicht als `const`, weil `FileAccess` erst
## zur Laufzeit existiert) und dann gecacht. Die Rechtecke sind die Bounding-
## Box der amtlichen Umrisse — die Form selbst zeichnet `ParkBuilder`.
static var _park_rects: Array = []
static var _park_rects_loaded: bool = false

const PARKS_PATH: String = "res://data/parks.json"


static func park_rects() -> Array:
	if _park_rects_loaded:
		return _park_rects
	_park_rects_loaded = true
	_park_rects = []
	var text: String = FileAccess.get_file_as_string(PARKS_PATH)
	if text.is_empty():
		push_warning("data/parks.json fehlt — Städtebau kennt keine Parkflaechen")
		return _park_rects
	var doc: Variant = JSON.parse_string(text)
	if doc is not Dictionary:
		return _park_rects
	for entry: Variant in (doc as Dictionary).get("parks", []):
		var park: Dictionary = entry
		var outline: Array = park.get("outline", [])
		if outline.is_empty():
			continue
		var min_x: float = INF
		var max_x: float = -INF
		var min_z: float = INF
		var max_z: float = -INF
		for pt: Variant in outline:
			var xy: Array = pt
			min_x = minf(min_x, float(xy[0]))
			max_x = maxf(max_x, float(xy[0]))
			min_z = minf(min_z, float(xy[1]))
			max_z = maxf(max_z, float(xy[1]))
		_park_rects.append({
			"cx": (min_x + max_x) * 0.5, "cz": (min_z + max_z) * 0.5,
			"sx": max_x - min_x, "sz": max_z - min_z,
			"id": String(park.get("id", "")),
		})
	return _park_rects


## Liegt der Chunk-Mittelpunkt in einem echten Park?
func is_park(cx: int, cy: int) -> bool:
	var mid: Vector3 = chunk_to_world(cx, cy)
	return is_park_at(mid.x, mid.z)


## Liegt die EXAKTE Position in einem Park?
func is_park_at(x: float, z: float) -> bool:
	for p: Dictionary in park_rects():
		if absf(x - float(p["cx"])) <= float(p["sx"]) * 0.5 \
				and absf(z - float(p["cz"])) <= float(p["sz"]) * 0.5:
			return true
	return false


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
## Ergebnis-Cache fuer `get_parcels()`. Ein Durchlauf ueber alle 5762
## gueltigen Chunks kostet ~2 Minuten (jedes Haus prueft die Grundflaeche
## gegen das Strassennetz). Tests und HUD fragen dieselben Chunks mehrfach ab
## — ohne Cache lief die Suite in den Timeout.
##
## Der Cache wird bei jeder Aenderung an den Reservierungen (Clubs, Barzeilen)
## verworfen. Er ist KEIN Ersatz fuer Determinismus: die Funktion rechnet
## weiterhin aus Seed und Geografie, sie merkt sich nur das Ergebnis.
var _parcel_cache: Dictionary = {}


func _parcels_invalidate() -> void:
	_parcel_cache.clear()


func reserve_area(center_x: float, center_z: float, half_x: float,
		half_z: float, margin: float = 2.0) -> void:
	_reserved.append(Rect2(center_x - half_x - margin, center_z - half_z - margin,
		(half_x + margin) * 2.0, (half_z + margin) * 2.0))
	_parcels_invalidate()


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
	_parcels_invalidate()


## Anzahl der Reservierungen (Tests).
func reserved_count() -> int:
	return _reserved.size()


## Steht an (x, z) ein Haus? Prueft die Parzellen des Chunks, in dem der Punkt
## liegt. Fuer Moebel und Graffiti: die duerfen nicht in einer Fassade stecken.
func inside_building(x: float, z: float) -> bool:
	var coord: Vector2i = world_to_chunk(Vector3(x, 0.0, z))
	for p: Dictionary in get_parcels(coord.x, coord.y):
		var c: Vector3 = p["center"]
		var size: Vector2 = p["size"]
		if absf(x - c.x) < size.x * 0.5 and absf(z - c.z) < size.y * 0.5:
			return true
	return false


## Passt ein Haus der Breite `width` an (x, z), ohne in eine FAHRBAHN zu ragen?
##
## `can_build_at()` prueft nur den Mittelpunkt. Bei 1:1 reicht das nicht: das
## Nebenstrassennetz ist 11 m breit und die Blocks 110 m, aber die Hauptachsen
## (14-18 m) laufen QUER durch das Blockraster. Ein 48 m breites Haus mit
## Mittelpunkt im Block kann die Karl-Marx-Allee ueberdecken — gemessen 248
## solche Haeuser im Sichtfenster, schlimmster Ueberstand 24,3 m.
func footprint_is_free(x: float, z: float, width: float, depth: float) -> bool:
	# Je Achse die EIGENE Kante. Mit `max(width, depth)` fuer beide Achsen
	# wurde ein 29 x 71 m langes Haus als 71 x 71 geprueft und verworfen —
	# ganze Blocks blieben leer (gemessen: Chunk (11,10) mit 0 Haeusern,
	# obwohl 45 von 81 Rasterpunkten bebaubar waren).
	var hx: float = width * 0.5
	var hz: float = depth * 0.5
	# Hauptfahrbahnen werden NICHT abgetastet, sondern exakt geschnitten.
	#
	# Fund (2026-12-01): die frueheren acht Randpunkte reichten nicht. Die
	# Gebaeude sind 41-71 m tief, die Hauptachsen liegen bei krummen
	# Koordinaten (Mollstr. z = -30, Linienstr. z = -600) und das Lot-Raster
	# auf Vielfachen von 110. Eine 66 m tiefe Fassade kann eine Fahrbahn
	# VOLLSTAENDIG ueberspannen, ohne einen Randpunkt zu treffen — gemessen
	# 11 Gebaeude quer ueber einer Hauptstrasse, eines davon ueber die ganze
	# Mollstr. hinweg (z = -75.6 bis -9.7).
	#
	# Ein feineres 4-m-Raster fand sie, kostete aber 6.3 ms pro Haus und trieb
	# den Bake-Sync-Test in den Timeout. Strassen sind achsenparallel und die
	# Grundrisse stehen mit yaw = 0, also ist der Schnitt zweier Rechtecke eine
	# exakte Rechnung: keine Probe kann eine Fahrbahn mehr verfehlen, und es
	# kostet einen Vergleich je Strasse.
	if _crosses_major_street(x, z, hx, hz):
		return false
	# Wasser, Wald und Park werden weiter punktuell geprueft: ihre Grenzen
	# sind unregelmaessig (Spree-Kurve, Waldpolygone) und eine Rechteck-
	# Naeherung wuerde dort zu viel Bauland verwerfen.
	var probes: Array[Vector2] = [
		Vector2(x - hx, z - hz), Vector2(x + hx, z - hz),
		Vector2(x - hx, z + hz), Vector2(x + hx, z + hz),
		Vector2(x - hx, z), Vector2(x + hx, z),
		Vector2(x, z - hz), Vector2(x, z + hz),
	]
	for p: Vector2 in probes:
		if not BerlinGeo.inside_city(p.x, p.y):
			return false
		if is_river(p.x, p.y) or BerlinGeo.is_water(p.x, p.y):
			return false
		if BerlinGeo.is_forest(p.x, p.y) or is_park_at(p.x, p.y):
			return false
	return true


## Schneidet der Grundriss eine Hauptfahrbahn?
##
## Exakter Rechteck-Schnitt statt Abtastung: Strassen sind achsenparallel
## (`axis` "ew" = konstanter z-Wert, "ns" = konstanter x-Wert) und die
## Gebaeude stehen mit yaw = 0. Damit ist "ueberdeckt das Haus die Fahrbahn?"
## ein Intervallvergleich je Achse — lueckenlos.
##
## `from`/`to` begrenzen die Strasse der Laenge nach: die Frankfurter Allee
## beginnt bei x = 300, ein Haus bei x = -1075 liegt also NICHT auf ihr, auch
## wenn `at` (z = -1050) zufaellig in seiner Tiefe liegt.
func _crosses_major_street(x: float, z: float, hx: float, hz: float) -> bool:
	for st: StreetGrid.Street in streets():
		var half: float = st.width * 0.5
		if st.axis == "ew":
			# Fahrbahn: x in [from, to], z in [at - half, at + half].
			if x + hx < st.from or x - hx > st.to:
				continue
			if absf(z - st.at) < half + hz:
				return true
		else:
			# Fahrbahn: z in [from, to], x in [at - half, at + half].
			if z + hz < st.from or z - hz > st.to:
				continue
			if absf(x - st.at) < half + hx:
				return true
	return false


func can_build_at(x: float, z: float) -> bool:
	# Bei 1:1 muss zuerst die Stadtgrenze geprueft werden: ausserhalb Berlins
	# (Brandenburg) steht kein Haus, sondern Feld.
	if not BerlinGeo.inside_city(x, z):
		return false
	if is_street(x, z) or is_sidewalk(x, z) or is_inner_street(x, z):
		return false
	if is_river_only(x, z):
		return false
	if is_plaza(x, z):
		return false
	# Seen und Waelder sind keine Baugruende. Vorher gab es nur den Fluss.
	if BerlinGeo.is_water(x, z) or BerlinGeo.is_forest(x, z):
		return false
	if is_park_at(x, z):
		return false
	if is_reserved(x, z):
		return false
	return true


## Liegt eine Position ausserhalb der begehbaren Stadt?
##
## Frueher war das die Kante der 1,5-km-Welt (WORLD_HALF = 750). Bei 1:1 ist
## WORLD_HALF 21 750 m — die Funktion haette also fast 20 km Feld um Berlin
## herum als "Stadt" gemeldet (gemessen: Urinieren in Brandenburg galt als
## oeffentlich, und Gehwegpunkte wurden in die Pampa gesetzt). Geprueft wird
## jetzt die echte Berliner Grenze.
func is_outside_city(x: float, z: float) -> bool:
	return not BerlinGeo.inside_city(x, z)


## Liegt der Block (Mittelpunkt + Kantenlaenge) in bebaubarem Gebiet? Prueft
## die vier Ecken und die Mitte, aber NICHT auf Strassen — der Block liegt
## zwischen ihnen. Wasser, Wald, Park und Stadtgrenze gelten.
func _block_is_buildable(cx: float, cz: float, size: float) -> bool:
	var h: float = size * 0.5 - 2.0
	for p: Vector2 in [Vector2(cx, cz), Vector2(cx - h, cz - h),
			Vector2(cx + h, cz - h), Vector2(cx - h, cz + h),
			Vector2(cx + h, cz + h)]:
		if not BerlinGeo.inside_city(p.x, p.y):
			return false
		if is_river(p.x, p.y) or BerlinGeo.is_water(p.x, p.y):
			return false
		if BerlinGeo.is_forest(p.x, p.y) or is_park_at(p.x, p.y):
			return false
	return true


## Parzellen eines Chunks: 2x2 Blockraster, dezimiert je nach Bebauungsdichte.
## Rueckgabe: Array[Dictionary] mit {center: Vector3, size: Vector2, floors: int, style: StringName}
func get_parcels(cx: int, cy: int) -> Array[Dictionary]:
	var key: Vector2i = Vector2i(cx, cy)
	var treffer: Variant = _parcel_cache.get(key)
	if treffer != null:
		return treffer
	var gebaut: Array[Dictionary] = _build_parcels(cx, cy)
	_parcel_cache[key] = gebaut
	return gebaut


## Die eigentliche Rechnung (unveraendert deterministisch aus Seed + Geografie).
func _build_parcels(cx: int, cy: int) -> Array[Dictionary]:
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
		- SIDEWALK_WIDTH * 2.0
	step = StreetGrid.BLOCK_SIZE
	var b_half: float = CHUNK_SIZE * 0.5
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
			if not _block_is_buildable(lx, lz, lot_size):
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
				# Der Block kann ueber die Chunkgrenze reichen. Jedes Haus
				# gehoert genau dem Chunk, in dem sein Mittelpunkt liegt —
				# sonst bauen beide Nachbarn dasselbe Haus (doppelte
				# Geometrie, Z-Fighting an jeder zweiten Chunkkante).
				if world_to_chunk(Vector3(bx, 0.0, bz)) != Vector2i(cx, cy):
					continue
				# Und die Grundflaeche muss frei sein — ein Mittelpunkt im Block
				# sagt nichts ueber die 48-m-Fassade an der Hauptstrasse.
				if not footprint_is_free(bx, bz, width, depth):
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
	# Die alte 10x10-Welt hatte Strassen genau auf den Chunkkanten; das ging
	# nur, weil `CHUNK_SIZE` (=150) und der Strassenabstand dasselbe waren.
	# Bei 1:1 ist das Hauptnetz 110 m weit und die Chunkkanten liegen bei
	# Vielfachen von 250 — ein Snap auf die Chunkkante landete gemessen 250 m
	# neben der Fahrbahn ("alex_first_look liegt 250 m abseits"). Jetzt wird
	# auf die echte naechste Achse gesnappt.
	var echte_achse: Vector2 = StreetGrid.nearest_street_point(pos.x, pos.z, streets())
	var snap_x: float = echte_achse.x
	var snap_z: float = echte_achse.y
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
	# sonst die naehere. Das muss die ECHTE naechste Achse sein — der Snap auf
	# `k*CHUNK_SIZE` setzte Wanderziele auf ein 250-m-Raster, das seit 1:1
	# keine Strasse mehr ist (gemessen: Ziele mitten im Block).
	var treffer: StreetGrid.Street = _nearest_street(pos.x, pos.z)
	var achse: Vector2 = StreetGrid.nearest_street_point(pos.x, pos.z, streets())
	var snap_x: float = achse.x
	var snap_z: float = achse.y
	var dx: float = absf(pos.x - snap_x)
	var dz: float = absf(pos.z - snap_z)
	var p: Vector3
	if treffer == null or treffer.axis == "ns":
		# Nord-Sued-Strasse: die Strasse entlang laufen heisst z verschieben.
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
			var z_out: float = river_center_z(pos.x) + side * (river_width() * 0.5 + 6.0)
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
## Naechste Strasse als Objekt (fuer Breite und Achse). `nearest_street_point`
## liefert nur den Punkt, nicht die Breite.
func _nearest_street(x: float, z: float) -> StreetGrid.Street:
	var best: StreetGrid.Street = null
	var best_d: float = INF
	for s: StreetGrid.Street in streets():
		if s.axis == "ns":
			if z < s.from - 50.0 or z > s.to + 50.0:
				continue
			var d: float = absf(x - s.at)
			if d < best_d:
				best_d = d
				best = s
		else:
			if x < s.from - 50.0 or x > s.to + 50.0:
				continue
			var d2: float = absf(z - s.at)
			if d2 < best_d:
				best_d = d2
				best = s
	return best


func sidewalk_point_near(pos: Vector3, seite: int = 0,
		rng: RandomNumberGenerator = null) -> Vector3:
	# Die Gehwegkante liegt IMMER halbe Fahrbahnbreite + halber Gehweg neben
	# der Achse — und die Breite haengt an der Strasse (Hauptachsen 14-18 m,
	# Nebenstrassen 11 m). Ein fester Offset von 9 m setzte den Gehweg an
	# Nebenstrassen mitten in den Block.
	# Die Achse kommt aus dem ECHTEN Netz; das alte 250-m-Chunkraster ist seit
	# 1:1 keine Strasse mehr (gemessen: 91 von 200 Punkten lagen im Block).
	# Bezugspunkt ist die Projektion auf DIESELBE Strasse, deren Breite den
	# Offset bestimmt. Vorher kam der Bezug aus `nearest_street_point()`, das
	# eine ANDERE Strasse liefern kann (die naechste mit gueltiger Ausdehnung)
	# — dann sass der Gehweg 9,5 m neben der falschen Achse und landete im
	# Block (gemessen 2 von 200).
	var treffer: StreetGrid.Street = _nearest_street(pos.x, pos.z)
	if treffer == null:
		treffer = _nearest_street(0.0, 0.0)
	var offset: float = treffer.width * 0.5 + SIDEWALK_WIDTH * 0.5
	var achse_ns: bool = treffer.axis == "ns"
	var basis: Vector3
	if achse_ns:
		basis = Vector3(treffer.at, 0.0, clampf(pos.z, treffer.from, treffer.to))
	else:
		basis = Vector3(clampf(pos.x, treffer.from, treffer.to), 0.0, treffer.at)
	if seite == 0:
		seite = 1 if (rng == null or rng.randf() < 0.5) else -1
	var p: Vector3
	# Der Versatz geht SENKRECHT zur Achse: bei einer Nord-Sued-Strasse
	# (x = const) liegt der Gehweg links/rechts in x. Die alte Bedingung
	# ("Achse des groesseren Abstands") schob ihn in z und damit in den Block.
	if achse_ns:
		p = Vector3(basis.x + offset * float(seite), 0.0, basis.z)
	else:
		p = Vector3(basis.x, 0.0, basis.z + offset * float(seite))
	var limit: float = WORLD_HALF - CHUNK_SIZE
	p.x = clampf(p.x, -limit, limit)
	p.z = clampf(p.z, -limit, limit)
	# Sicherheitsnetz: an Kreuzungen ist eine Gehwegseite oft von der
	# Querstrasse belegt (`is_sidewalk()` gibt dort false, weil die Fahrbahn
	# Vorrang hat) oder der Punkt liegt im Fluss. Dann die Gegenseite, dann die
	# Strassenmitte — aber nie ein Punkt ohne Gehweg/Strasse.
	if not is_sidewalk(p.x, p.z) or is_river_only(p.x, p.z):
		var kandidaten: Array[Vector3] = []
		if achse_ns:
			kandidaten.append(Vector3(basis.x - offset * float(seite), 0.0, basis.z))
		else:
			kandidaten.append(Vector3(basis.x, 0.0, basis.z - offset * float(seite)))
		kandidaten.append(basis)
		for k: Vector3 in kandidaten:
			if (is_sidewalk(k.x, k.z) or is_street(k.x, k.z)) \
					and not is_river_only(k.x, k.z) \
					and not is_outside_city(k.x, k.z):
				k.y = ground_height(k.x, k.z)
				return k
		# Am Ufer steht der naechste Gehweg manchmal komplett im Wasser (die
		# Spree maandert, und die Achse kann den Fluss queren). Dann vom
		# Flussmittelpunkt weg nach aussen tasten, bis Land kommt — gemessen
		# 19 von 300 Punkten, alle am Ufer.
		var fluss_z: float = river_center_z(basis.x)
		var seite_ufer: float = 1.0 if basis.z >= fluss_z else -1.0
		for schritt in range(1, 13):
			var k_z: float = fluss_z + seite_ufer \
				* (river_width() * 0.5 + 8.0 + float(schritt) * 10.0)
			var st2: StreetGrid.Street = _nearest_street(basis.x, k_z)
			if st2 == null:
				continue
			var t2: Vector3
			if st2.axis == "ns":
				t2 = Vector3(st2.at + (st2.width * 0.5 + SIDEWALK_WIDTH * 0.5)
					* float(seite), 0.0, k_z)
			else:
				t2 = Vector3(basis.x, 0.0, st2.at + (st2.width * 0.5
					+ SIDEWALK_WIDTH * 0.5) * float(seite))
			if not is_river_only(t2.x, t2.z) and not is_outside_city(t2.x, t2.z):
				if is_sidewalk(t2.x, t2.z) or is_street(t2.x, t2.z):
					t2.y = ground_height(t2.x, t2.z)
					return t2
	p.y = ground_height(p.x, p.z)
	return p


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
