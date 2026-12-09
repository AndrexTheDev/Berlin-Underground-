class_name ProceduralTextures
extends RefCounted
## Alle Texturen, die dieses Projekt braucht, werden zur Laufzeit gezeichnet:
## Ampelmännchen, „POLIZEI“/„TAXI“-Schriftzuege, Asphalt, Kopfsteinpflaster,
## Fassadenputz, Graffiti-Wand.
##
## Warum gezeichnet statt geladen: eine einzige 2K-PBR-Textur belegt 16 MB
## unkomprimiert im Videospeicher, und auf 8 GB Shared Memory ist das der
## Unterschied zwischen „laeuft“ und „ruckelt“. Diese Bilder sind 64–512 px und
## kosten ein paar Millisekunden beim Start — danach 0 Byte Nachladen.
##
## Alle Ergebnisse werden **gecacht** (static Dictionary): zweimal anfordern
## liefert dasselbe `ImageTexture`-Objekt, nicht zwei Kopien im VRAM.
##
## Der Stil ist bewusst grob: Godot zeigt sie auf einer Onboard-GPU ohne
## anisotrope Filterung, feine Details wuerden flimmern.

## Groesse der Ampelmännchen-Vorlagen. 64 px reicht: die Ampel ist im Spiel
## nie groesser als ~40 px auf dem Bildschirm.
const PIXEL_SIZE := 64

static var _cache: Dictionary = {}


static func reset_cache() -> void:
	_cache.clear()


static func _cached(key: String) -> Texture2D:
	var t: Variant = _cache.get(key, null)
	return t as Texture2D if t is Texture2D else null


static func _store(key: String, tex: Texture2D) -> Texture2D:
	_cache[key] = tex
	return tex


## Bild als Texture, mit Nearest-Filter: die Ampelmännchen sind Pixel-Art und
## sollen beim Vergroessern kantig bleiben (so wie die echten Leuchten).
static func _to_texture(img: Image, pixel_art: bool = false) -> ImageTexture:
	if pixel_art:
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	return tex


# ---------------------------------------------------------------- Ampelmännchen
## Das Ampelmännchen: gruener Mann im Schritt mit Hut, roter Mann mit
## ausgestreckten Armen und Hut. Erfunden 1961 von Karl Peglau, offiziell
## eingefuehrt am 13.10.1961 — der Hut kam auf Wunsch der Gestaltung (Vorbild
## war ein Sommerfoto Erich Honeckers mit Strohhut), die Finger fielen aus
## technischen Gruenden weg.
##
## Hier wird es **pixelweise** gezeichnet, nicht als Bild geladen: ein
## 13x19-Raster als Bitmaske. Das ist ein Datenblock von 247 Zeichen pro
## Figur und damit beliebig oft skalierbar.
static func ampelmann(green: bool) -> Texture2D:
	var key: String = "ampelmann_%s" % ("green" if green else "red")
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(PIXEL_SIZE, PIXEL_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var maske: Array[String] = GREEN_MAN if green else RED_MAN
	var farbe: Color = Color(0.36, 0.95, 0.42) if green else Color(0.95, 0.22, 0.18)
	var zeilen: int = maske.size()
	var spalten: int = (maske[0] as String).length()
	var px: int = PIXEL_SIZE / maxi(spalten, zeilen)
	var y0: int = (PIXEL_SIZE - zeilen * px) / 2
	var x0: int = (PIXEL_SIZE - spalten * px) / 2
	for y in zeilen:
		var zeile: String = maske[y]
		for x in spalten:
			if zeile[x] != "#":
				continue
			for dy in px:
				for dx in px:
					var px_x: int = x0 + x * px + dx
					var px_y: int = y0 + y * px + dy
					if px_x < 0 or px_y < 0 or px_x >= PIXEL_SIZE or px_y >= PIXEL_SIZE:
						continue
					img.set_pixel(px_x, px_y, farbe)
	return _store(key, _to_texture(img, true))


## 13 Spalten breit. `#` = an, `.` = aus, `H` = Hut (gleiche Farbe; getrennt
## gezeichnet, damit die Silhouette lesbar bleibt).
## 15 Spalten breit. Der rote Mann steht frontal mit ausgestreckten Armen
## (die Arme bilden die Sperre), der gruene geht im Schritt mit einem Arm nach
## vorn (der Arm zeigt die Richtung). Beide mit Hut.
const RED_MAN: Array[String] = [
	".....#####.....",
	"....#######....",
	".....#####.....",
	".....#####.....",
	".....#####.....",
	"......###......",
	"..###########..",
	"..###########..",
	"..#..#####..#..",
	".....#####.....",
	".....#####.....",
	"....#######....",
	"....##...##....",
	"....##...##....",
	"....##...##....",
	"....##...##....",
	"...###...###...",
	"..####...####..",
]

const GREEN_MAN: Array[String] = [
	"....#####......",
	"...#######.....",
	"....#####......",
	"....#####......",
	"....#####......",
	".....###.......",
	"...#######.....",
	"..#########....",
	".#####.####....",
	"####...####....",
	"##.....####....",
	".......###.....",
	"......####.....",
	".....##.##.....",
	"....##...##....",
	"...##.....##...",
	"..###.....###..",
	".####....####..",
]



# ------------------------------------------------------- Schilder / Schriftzug
## Prozedurale Bitmap-Schrift. Kein Font-Asset, keine TTF-Datei: ein 5x7-Raster
## je Zeichen reicht fuer „POLIZEI“, „TAXI“ und „BSR“, und es sieht nach
## lackiertem Blech aus statt nach Systemschrift.
const GLYPHS := {
	"P": [".###.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
	"O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
	"I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
	"Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
	"T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
	"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
	"B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
	"S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
	"R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
	" ": [".....", ".....", ".....", ".....", ".....", ".....", "....."],
}


## Zeichnet einen Schriftzug auf eine Textur. `breite`/`hoehe` in Pixeln; die
## Zeichen werden so skaliert, dass der Text die Breite zu ~85 % fuellt.
## `hintergrund` mit Alpha 0 ergibt ein Decal, das man auf die Karosserie legt.
static func text_banner(text: String, farbe: Color, hintergrund: Color,
		breite: int = 256, hoehe: int = 64) -> Texture2D:
	var key: String = "banner_%s_%d_%d_%s" % [text, breite, hoehe, farbe.to_html()]
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(breite, hoehe, false, Image.FORMAT_RGBA8)
	img.fill(hintergrund)
	if text.is_empty():
		return _store(key, _to_texture(img))
	# Glyphenbreite: 5 Spalten + 1 Abstand.
	var zeichen: int = text.length()
	var gesamt_spalten: int = zeichen * 6 - 1
	var px: int = maxi(int(float(breite) * 0.85 / float(gesamt_spalten)),
		int(float(hoehe) * 0.62 / 7.0))
	px = maxi(px, 1)
	var text_breite: int = gesamt_spalten * px
	var text_hoehe: int = 7 * px
	var x0: int = (breite - text_breite) / 2
	var y0: int = (hoehe - text_hoehe) / 2
	for i in zeichen:
		var ch: String = text.substr(i, 1).to_upper()
		var glyph: Array = GLYPHS.get(ch, GLYPHS[" "])
		for gy in 7:
			var zeile: String = glyph[gy]
			for gx in 5:
				if zeile[gx] != "#":
					continue
				for dy in px:
					for dx in px:
						var px_x: int = x0 + i * 6 * px + gx * px + dx
						var px_y: int = y0 + gy * px + dy
						if px_x < 0 or px_y < 0 or px_x >= breite or px_y >= hoehe:
							continue
						img.set_pixel(px_x, px_y, farbe)
	return _store(key, _to_texture(img))


## „POLIZEI“ auf blauem Band fuer die Streifenwagen.
static func police_banner() -> Texture2D:
	return text_banner("POLIZEI", Color(0.97, 0.97, 0.95),
		Color(0.06, 0.20, 0.42), 256, 64)


## „TAXI“ auf Schwarz fuer das Taxischild — Berliner Taxis tragen es am Dach
## und an der Seite.
static func taxi_banner() -> Texture2D:
	return text_banner("TAXI", Color(0.06, 0.06, 0.06),
		Color(0.93, 0.88, 0.62), 128, 48)


# --------------------------------------------------------------- Boden/Asphalt
## Asphalt: feines Rauschen mit Langkorn (Fahrspur-Rillen) darueber. Zwei
## Rausch-Ebenen, keine Normalmap — die iGPU wuerde sie nicht nutzen.
static func asphalt(size: int = 256, nass: bool = false) -> Texture2D:
	var key: String = "asphalt_%d_%s" % [size, str(nass)]
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xA5FA17
	var basis: Color = Color(0.13, 0.135, 0.14) if not nass else Color(0.085, 0.09, 0.10)
	for y in size:
		for x in size:
			# Langkorn: Rillen entlang X, wie von Reifen plattgefahren.
			var rille: float = sin(float(y) * 0.19 + float(x) * 0.012) * 0.012
			var korn: float = rng.randf() * 0.035
			# Grobe helle Flecken (Reparaturflicken, Ölreste)
			var fleck: float = 0.0
			var fx: float = float((x / 32) * 32) / float(size)
			var fy: float = float((y / 32) * 32) / float(size)
			if fposmod(fx * 13.7 + fy * 7.3, 1.0) > 0.82:
				fleck = 0.03
			var v: float = basis.r + korn + rille + fleck
			img.set_pixel(x, y, Color(v, v * 1.01, v * 1.03))
	return _store(key, _to_texture(img))


## Kopfsteinpflaster fuer Nebenstrassen. Fugen als dunkle Linien, Steine als
## abgerundete helle Flecken —Berliner Nebenstrassen sind grob gepflastert,
## nicht fein.
static func cobblestone(size: int = 256) -> Texture2D:
	var key: String = "cobble_%d" % size
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xC0BB1E
	var stein: int = 16
	for y in size:
		var reihe: int = y / stein
		for x in size:
			# Versetzte Reihen wie beim echten Pflaster.
			var versatz: int = 0 if reihe % 2 == 0 else stein / 2
			var sx: int = (x + versatz) % stein
			var sy: int = y % stein
			var fuge: bool = sx <= 1 or sy <= 1
			var v: float = 0.0
			if fuge:
				v = 0.10 + rng.randf() * 0.02
			else:
				var kante: float = minf(float(mini(sx, stein - sx)),
					float(mini(sy, stein - sy))) / float(stein)
				v = 0.30 + kante * 0.10 + rng.randf() * 0.03
			img.set_pixel(x, y, Color(v * 1.02, v * 0.99, v * 0.94))
	return _store(key, _to_texture(img))


## Fassadenputz: fleckig, mit vertikalen Schmutzstreifen unter den Fenstern.
## Ersetzt eine 2K-Textur durch 256 px und passt farblich zu jeder Fassade
## (die Farbe kommt per `albedo_color` aus dem Chunk-Generator).
static func plaster(size: int = 256) -> Texture2D:
	var key: String = "plaster_%d" % size
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x91A57E
	for y in size:
		for x in size:
			var fleck: float = sin(float(x) * 0.07) * cos(float(y) * 0.05) * 0.03
			# Vertikale Schmutzfahnen: alle 32 px eine dunkle Ader.
			var fahne: float = 0.0
			if (x % 32) < 3:
				fahne = -0.02
				if y > size / 2:
					fahne = -0.035
			var korn: float = rng.randf() * 0.02
			var v: float = 0.86 + fleck + fahne + korn
			img.set_pixel(x, y, Color(v, v * 0.99, v * 0.96))
	return _store(key, _to_texture(img))


# ------------------------------------------------------------------ Normalmaps
## Erzeugt aus einer Graustufen-/Albedo-Textur eine gecachte Tangent-Space-
## Normalmap (Sobel-Gradient ueber die Luminanz). Dadurch reagieren Asphalt,
## Pflaster, Putz und Blech im Fallback-Pfad auch auf Laternen und Sonne.
static func _normal_from_tex(src_tex: Texture2D, key: String, strength: float = 2.4) -> Texture2D:
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var src_img: Image = src_tex.get_image() if src_tex != null else null
	if src_img == null:
		return null
	var w: int = src_img.get_width()
	var h: int = src_img.get_height()
	var nrm := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		var ym: int = (y - 1 + h) % h
		var yp: int = (y + 1) % h
		for x in w:
			var xm: int = (x - 1 + w) % w
			var xp: int = (x + 1) % w
			var l_val: float = src_img.get_pixel(xm, y).get_luminance()
			var r_val: float = src_img.get_pixel(xp, y).get_luminance()
			var u_val: float = src_img.get_pixel(x, ym).get_luminance()
			var d_val: float = src_img.get_pixel(x, yp).get_luminance()
			var dx: float = (l_val - r_val) * strength
			var dy: float = (u_val - d_val) * strength
			var v := Vector3(dx, dy, 1.0).normalized()
			nrm.set_pixel(x, y, Color(v.x * 0.5 + 0.5, v.y * 0.5 + 0.5, v.z * 0.5 + 0.5))
	return _store(key, _to_texture(nrm))


static func asphalt_normal(size: int = 256, nass: bool = false) -> Texture2D:
	var key: String = "asphalt_nrm_%d_%s" % [size, str(nass)]
	return _normal_from_tex(asphalt(size, nass), key, 2.8)


static func cobblestone_normal(size: int = 256) -> Texture2D:
	var key: String = "cobble_nrm_%d" % size
	return _normal_from_tex(cobblestone(size), key, 3.6)


static func plaster_normal(size: int = 256) -> Texture2D:
	var key: String = "plaster_nrm_%d" % size
	return _normal_from_tex(plaster(size), key, 2.2)


static func panel_normal(size: int = 64) -> Texture2D:
	var key: String = "panel_nrm_%d" % size
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xB1EC4
	for y in size:
		for x in size:
			var edge: bool = x <= 1 or y <= 1 or x >= size - 2 or y >= size - 2
			var gx: float = (0.28 if x <= 1 else (-0.28 if x >= size - 2 else 0.0)) + rng.randf_range(-0.04, 0.04)
			var gy: float = (0.28 if y <= 1 else (-0.28 if y >= size - 2 else 0.0)) + rng.randf_range(-0.04, 0.04)
			if not edge:
				gy += sin(float(y) * 0.6) * 0.02
			var n := Vector3(gx, gy, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	return _store(key, _to_texture(img))


static func glass_crack_tex(size: int = 128) -> Texture2D:
	var key: String = "glass_crack_%d" % size
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.75, 0.88, 0.96, 0.26))
	var cx: float = float(size) * 0.5
	var cy: float = float(size) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x61A55
	var rays: int = 14
	for r_idx: int in range(rays):
		var ang: float = TAU * float(r_idx) / float(rays) + rng.randf_range(-0.15, 0.15)
		var max_rad: float = float(size) * rng.randf_range(0.32, 0.48)
		var steps: int = int(max_rad)
		var wobble: float = 0.0
		for s: int in range(steps):
			wobble += rng.randf_range(-0.04, 0.04)
			var px: int = clampi(int(cx + cos(ang + wobble) * float(s)), 0, size - 1)
			var py: int = clampi(int(cy + sin(ang + wobble) * float(s)), 0, size - 1)
			img.set_pixel(px, py, Color(0.95, 0.98, 1.0, 0.90))
			if px + 1 < size:
				img.set_pixel(px + 1, py, Color(0.85, 0.92, 0.98, 0.65))
	for ring: float in [0.14, 0.26, 0.38]:
		var rad: float = float(size) * ring
		for seg: int in range(64):
			var a: float = TAU * float(seg) / 64.0
			var j: float = rad + sin(a * 7.0) * 2.5
			var px: int = clampi(int(cx + cos(a) * j), 0, size - 1)
			var py: int = clampi(int(cy + sin(a) * j), 0, size - 1)
			img.set_pixel(px, py, Color(0.96, 0.98, 1.0, 0.85))
	return _store(key, _to_texture(img))


static func speedo_dial_tex(size: int = 128, redline: bool = false) -> Texture2D:
	var key: String = "speedo_dial_%d_%s" % [size, str(redline)]
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.05, 0.06, 0.08, 1.0))
	var cx: float = float(size) * 0.5
	var cy: float = float(size) * 0.5
	var r_outer: float = float(size) * 0.46
	for y: int in range(size):
		for x: int in range(size):
			var d: float = Vector2(float(x) - cx, float(y) - cy).length()
			if d <= r_outer and d >= r_outer - 3.5:
				img.set_pixel(x, y, Color(0.55, 0.60, 0.66, 1.0))
			elif d < r_outer - 3.5:
				img.set_pixel(x, y, Color(0.07, 0.09, 0.12, 1.0))
	for t_idx: int in range(13):
		var frac: float = float(t_idx) / 12.0
		var ang: float = lerpf(deg_to_rad(135.0), deg_to_rad(405.0), frac)
		var col: Color = Color(0.96, 0.26, 0.20, 1.0) if (redline and frac >= 0.72) else Color(0.88, 0.94, 1.0, 1.0)
		for dist_k: int in range(int(r_outer * 0.68), int(r_outer * 0.90)):
			var px: int = clampi(int(cx + cos(ang) * float(dist_k)), 0, size - 1)
			var py: int = clampi(int(cy + sin(ang) * float(dist_k)), 0, size - 1)
			img.set_pixel(px, py, col)
			if px + 1 < size:
				img.set_pixel(px + 1, py, col)
	return _store(key, _to_texture(img))


static func radial_ridge_normal(size: int = 128, cache_tag: String = "crack_norm") -> Texture2D:
	var key: String = "%s_%d" % [cache_tag, size]
	var vorhanden: Texture2D = _cached(key)
	if vorhanden != null:
		return vorhanden
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var cx: float = float(size) * 0.5
	var cy: float = float(size) * 0.5
	for y: int in range(size):
		for x: int in range(size):
			var dx: float = float(x) - cx
			var dy: float = float(y) - cy
			var d: float = maxf(sqrt(dx * dx + dy * dy), 1.0)
			var ridge: float = sin(d * 0.35 + atan2(dy, dx) * 9.0) * 0.28
			var nx: float = clampf(0.5 + (dx / d) * ridge, 0.0, 1.0)
			var ny: float = clampf(0.5 + (dy / d) * ridge, 0.0, 1.0)
			img.set_pixel(x, y, Color(nx, ny, 0.94))
	return _store(key, _to_texture(img))


# ------------------------------------------------------------------- Nachweis
## Fuer Tests und Budget-Doku: wie viele Texturen und wie viel Videospeicher
## hat der Cache belegt? Rohdaten = Breite*Hoehe*4 Byte.
static func cache_stats() -> Dictionary:
	var anzahl: int = 0
	var bytes: int = 0
	for key: Variant in _cache.keys():
		var tex: Texture2D = _cache[key]
		if tex == null:
			continue
		anzahl += 1
		var img: Image = tex.get_image()
		if img != null:
			bytes += img.get_width() * img.get_height() * 4
	return {"count": anzahl, "bytes": bytes}
