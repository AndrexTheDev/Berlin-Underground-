class_name LootIconFactory
extends RefCounted
## Prozedurale Raster-Icons fuer Loot-Items im GLoot-Inventar (gecacht pro Prototyp-ID).

static var _cache: Dictionary = {}


static func icon_for(prototype_id: String) -> ImageTexture:
	if _cache.has(prototype_id):
		return _cache[prototype_id] as ImageTexture
	var def: Dictionary = LootDatabase.item_def(prototype_id)
	var cat: String = String(def.get("category", "misc"))
	var rarity: String = String(def.get("rarity", "common"))
	var base_hex: String = String(def.get("color", "#606870"))
	var base_col := Color.from_string(base_hex, Color(0.45, 0.48, 0.52))
	var accent: Color = LootDatabase.item_rarity_color(rarity)

	var w: int = 36
	var h: int = 36
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	_fill_rounded_badge(img, w, h, base_col.darkened(0.55), accent)
	_draw_category_glyph(img, cat, base_col, accent)

	var tex := ImageTexture.create_from_image(img)
	_cache[prototype_id] = tex
	return tex


static func _fill_rounded_badge(img: Image, w: int, h: int, bg: Color, border: Color) -> void:
	for y: int in range(2, h - 2):
		for x: int in range(2, w - 2):
			var corner: bool = (x < 4 or x >= w - 4) and (y < 4 or y >= h - 4)
			if corner:
				continue
			var on_edge: bool = x == 2 or x == w - 3 or y == 2 or y == h - 3
			img.set_pixel(x, y, border if on_edge else bg)


static func _draw_rect(img: Image, x0: int, y0: int, rw: int, rh: int, col: Color) -> void:
	for y: int in range(maxi(y0, 0), mini(y0 + rh, img.get_height())):
		for x: int in range(maxi(x0, 0), mini(x0 + rw, img.get_width())):
			img.set_pixel(x, y, col)


static func _draw_category_glyph(img: Image, cat: String, base: Color, accent: Color) -> void:
	var hi: Color = base.lightened(0.35)
	match cat:
		"part":
			# Zahnrad / Mechanikblock
			_draw_rect(img, 10, 10, 16, 16, base)
			_draw_rect(img, 14, 7, 8, 22, hi)
			_draw_rect(img, 7, 14, 22, 8, hi)
			_draw_rect(img, 14, 14, 8, 8, Color(0.12, 0.14, 0.16))
		"melee_part":
			# Diagonale Klinge / Schaft
			for i: int in range(18):
				_draw_rect(img, 8 + i, 24 - i, 4, 4, hi if i > 8 else base)
		"ammo":
			# Drei Patronen nebeneinander
			_draw_rect(img, 9, 12, 4, 15, base)
			_draw_rect(img, 16, 10, 4, 17, hi)
			_draw_rect(img, 23, 12, 4, 15, base)
			_draw_rect(img, 9, 9, 4, 3, accent)
			_draw_rect(img, 16, 7, 4, 3, accent)
			_draw_rect(img, 23, 9, 4, 3, accent)
		"medical":
			# Weisses/Rotes Kreuz
			_draw_rect(img, 8, 8, 20, 20, base.darkened(0.2))
			_draw_rect(img, 15, 10, 6, 16, Color(0.95, 0.95, 0.96))
			_draw_rect(img, 10, 15, 16, 6, Color(0.95, 0.95, 0.96))
		"bag":
			# Rucksack-Silhouette
			_draw_rect(img, 9, 10, 18, 19, base)
			_draw_rect(img, 13, 6, 10, 4, hi)
			_draw_rect(img, 12, 17, 12, 9, hi)
		"contraband", "valuable":
			# Paket / Wertsache mit Warnband
			_draw_rect(img, 8, 10, 20, 16, base)
			_draw_rect(img, 8, 16, 20, 3, accent)
			_draw_rect(img, 16, 10, 4, 16, hi)
		"cash":
			# Banknotenbuendel
			_draw_rect(img, 7, 12, 22, 12, Color(0.24, 0.68, 0.34))
			_draw_rect(img, 14, 12, 8, 12, Color(0.88, 0.84, 0.52))
		_:
			_draw_rect(img, 10, 10, 16, 16, base)
