extends GutTest
## Prozedurale Texturen der Straßenbild-Runde: Ampelmännchen, Schriftzüge,
## Asphalt/Pflaster/Putz.
##
## Alle Texturen entstehen zur Laufzeit aus Daten — das Repo bleibt textbasiert
## (THIN-REPO-Protokoll). Geprüft wird deshalb das Ergebnis, nicht das Asset:
## die Bitmaske muss die richtige Form haben, der Schriftzug die richtige Zahl
## gesetzter Pixel, und zwei Aufrufe müssen dieselbe Instanz aus dem Cache
## liefern (sonst wüchse der Videospeicher mit jedem Chunk).


func before_each() -> void:
	ProceduralTextures.reset_cache()


func _gesetzte_pixel(tex: Texture2D) -> int:
	var img: Image = tex.get_image()
	var anzahl: int = 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				anzahl += 1
	return anzahl


func test_ampelmann_bitmasken_sind_rechteckig() -> void:
	# Eine Zeile mit anderer Breite würde die Figur unten abschneiden; die
	# Bitmasken werden zeilenweise gezeichnet, nicht als Bild geladen.
	for maske: Array in [ProceduralTextures.RED_MAN, ProceduralTextures.GREEN_MAN]:
		assert_eq(maske.size(), 18, "18 Zeilen (Hut + Körper + Beine)")
		for zeile: String in maske:
			assert_eq(zeile.length(), 15, "jede Zeile 15 Spalten: '%s'" % zeile)


func test_ampelmann_hat_gesetzte_pixel() -> void:
	var rot: Texture2D = ProceduralTextures.ampelmann(false)
	var gruen: Texture2D = ProceduralTextures.ampelmann(true)
	assert_not_null(rot, "roter Mann erzeugt")
	assert_not_null(gruen, "gruener Mann erzeugt")
	if rot == null or gruen == null:
		return
	assert_eq(rot.get_width(), ProceduralTextures.PIXEL_SIZE)
	assert_eq(rot.get_height(), ProceduralTextures.PIXEL_SIZE)
	var rot_px: int = _gesetzte_pixel(rot)
	var gruen_px: int = _gesetzte_pixel(gruen)
	# Gemessen: 954 (rot) und 918 (gruen) von 4096 Pixeln.
	assert_between(rot_px, 700, 1400, "rote Figur fuellt ~23 %% der Flaeche (%d)" % rot_px)
	assert_between(gruen_px, 700, 1400, "gruene Figur fuellt ~22 %% der Flaeche (%d)" % gruen_px)


func test_ampelmann_farben_sind_unterscheidbar() -> void:
	var rot: Image = ProceduralTextures.ampelmann(false).get_image()
	var gruen: Image = ProceduralTextures.ampelmann(true).get_image()
	# Der gruene Mann ist gruener als der rote — auf derselben Bildposition
	# geprueft, damit die Aussage nicht von der Silhouette abhaengt.
	var mitte: int = ProceduralTextures.PIXEL_SIZE / 2
	var p_rot: Color = rot.get_pixel(mitte, mitte)
	var p_gruen: Color = gruen.get_pixel(mitte, mitte)
	assert_gt(p_rot.r, p_rot.g, "roter Mann ist rotdominant")
	assert_gt(p_gruen.g, p_gruen.r, "gruener Mann ist gruendominant")


func test_schriftzug_polizei_ist_lesbar_breit() -> void:
	var band: Texture2D = ProceduralTextures.police_banner()
	assert_not_null(band, "POLIZEI-Band erzeugt")
	if band == null:
		return
	assert_eq(band.get_width(), 256)
	assert_eq(band.get_height(), 64)
	# Schrift weiss auf blau: die weissen Pixel sind die Buchstaben. Bei 7
	# Buchstaben und einer 4x6-Zelle sind das mindestens einige hundert.
	var img: Image = band.get_image()
	var weiss: int = 0
	for y in img.get_height():
		for x in img.get_width():
			var p: Color = img.get_pixel(x, y)
			if p.r > 0.8 and p.g > 0.8 and p.b > 0.8:
				weiss += 1
	assert_gt(weiss, 300, "Buchstaben sind gesetzt (%d weisse Pixel)" % weiss)
	# Kein voller weisser Balken: das waere ein Zeichenfehler.
	assert_lt(weiss, 256 * 64 / 2, "Schrift bleibt Schrift, keine weisse Flaeche")


func test_schriftzug_taxi() -> void:
	var schild: Texture2D = ProceduralTextures.taxi_banner()
	assert_not_null(schild, "TAXI-Schild erzeugt")
	if schild == null:
		return
	assert_eq(schild.get_height(), 48)
	var img: Image = schild.get_image()
	# Dunkle Schrift auf hellem Grund: die dunklen Pixel sind die Buchstaben.
	var dunkel: int = 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).r < 0.3:
				dunkel += 1
	assert_gt(dunkel, 100, "TAXI-Buchstaben gesetzt (%d dunkle Pixel)" % dunkel)


func test_asphalt_nass_ist_dunkler() -> void:
	var trocken: Image = ProceduralTextures.asphalt(64, false).get_image()
	var nass: Image = ProceduralTextures.asphalt(64, true).get_image()
	var summe_trocken: float = 0.0
	var summe_nass: float = 0.0
	for y in 64:
		for x in 64:
			summe_trocken += trocken.get_pixel(x, y).r
			summe_nass += nass.get_pixel(x, y).r
	assert_lt(summe_nass, summe_trocken, "nasser Asphalt ist dunkler als trockener")


func test_kopfsteinpflaster_hat_fugen() -> void:
	var img: Image = ProceduralTextures.cobblestone(64).get_image()
	var dunkel: int = 0
	var hell: int = 0
	for y in 64:
		for x in 64:
			var v: float = img.get_pixel(x, y).r
			if v < 0.14:
				dunkel += 1
			elif v > 0.28:
				hell += 1
	assert_gt(dunkel, 50, "Fugen sind dunkel eingezeichnet (%d)" % dunkel)
	assert_gt(hell, 500, "Steinflaechen sind hell (%d)" % hell)


func test_putz_ist_nicht_einfarbig() -> void:
	var img: Image = ProceduralTextures.plaster(64).get_image()
	var min_v: float = 1.0
	var max_v: float = 0.0
	for y in 64:
		for x in 64:
			var v: float = img.get_pixel(x, y).r
			min_v = minf(min_v, v)
			max_v = maxf(max_v, v)
	assert_gt(max_v - min_v, 0.02, "Putz hat Flecken/Schmutzfahnen (Spanne %.3f)" % (max_v - min_v))
	assert_gt(min_v, 0.6, "Putz bleibt hell genug als Albedo-Multiplikator")


func test_cache_verhindert_neubau() -> void:
	var a: Texture2D = ProceduralTextures.asphalt(64, false)
	var b: Texture2D = ProceduralTextures.asphalt(64, false)
	assert_same(a, b, "zweiter Aufruf liefert dieselbe Textur aus dem Cache")
	var stats: Dictionary = ProceduralTextures.cache_stats()
	assert_gt(int(stats.get("count", 0)), 0, "Cache meldet Texturen")
	assert_gt(int(stats.get("bytes", 0)), 0, "Cache meldet Bytes")


func test_alle_texturen_zusammen_bleiben_klein() -> void:
	# Budget: die vier Standardtexturen muessen deutlich unter einer einzelnen
	# 1K-Karte (4 MB) bleiben, sonst lohnt der prozedurale Weg nicht.
	ProceduralTextures.asphalt(256, false)
	ProceduralTextures.cobblestone(256)
	ProceduralTextures.plaster(256)
	ProceduralTextures.police_banner()
	var stats: Dictionary = ProceduralTextures.cache_stats()
	var bytes: int = int(stats.get("bytes", 0))
	assert_lt(bytes, 4 * 1024 * 1024, "alle Texturen < 4 MB (%d Byte)" % bytes)
