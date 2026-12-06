extends GutTest
## Metrische Texturskalierung der Fassaden.
##
## Fund (2026-12-02): `assets/textures/manifest.json` enthielt seit Runde I
## die gemessene Kachelgroesse jedes Materialsatzes (`tile_meters`), aber
## **kein einziges GDScript hat die Datei gelesen**. Die Fassade kodierte
## ihren UV-Faktor fest mit 3.0, und das Material multiplizierte noch einmal
## mit 0.5 darauf. Ergebnis: die Klinkertextur lief mit 6.0 m pro Kachel,
## also 2.5x zu grob — die 24-cm-Ziegelfuge war 20 px breit statt 51, und
## das teuer beschaffte Relief war unsichtbar.
##
## Diese Tests halten die Kette Manifest -> UV -> Material fest.

func test_manifest_wird_gelesen() -> void:
	PbrTextures.clear_cache()
	# Die Werte stammen aus dem Manifest und sind in Runde I gegen die
	# tatsaechlichen Pixelgroessen geprueft worden.
	assert_almost_eq(PbrTextures.tile_meters("klinker"), 2.4, 0.01,
		"Klinker deckt 2.4 m je Kachel")
	assert_almost_eq(PbrTextures.tile_meters("beton"), 3.6, 0.01,
		"Beton deckt 3.6 m je Kachel")


func test_unbekanntes_material_ist_null() -> void:
	# 0.0 ist das Signal "unbekannt" — Aufrufer duerfen dann keinen
	# metrischen UV setzen, statt still 1.0 anzunehmen.
	assert_eq(PbrTextures.tile_meters("gibtesnicht"), 0.0)


func test_fassade_nutzt_kachelgroesse_des_stils() -> void:
	var cg: GDScript = load("res://scripts/world/chunk_generator.gd")
	# Klinker und Altbau-Putz haben sehr verschiedene Kachelgroessen
	# (2.4 vs 12.0 m) — genau deshalb war ein fester Faktor 3.0 falsch.
	var k: float = cg.call("_fassade_kachel", &"klinker")
	var a: float = cg.call("_fassade_kachel", &"altbau")
	assert_almost_eq(k, 2.4, 0.01)
	assert_almost_eq(a, 12.0, 0.01)
	assert_gt(a, k * 3.0, "Altbau-Putz ist grobkoerniger als Klinker")


func test_klinkerfuge_ist_sichtbar() -> void:
	# Der eigentliche Zweck: eine 24-cm-Fuge muss auf 512 px mehr als ein
	# Pixel breit sein, sonst wirkt die Wand wie eine Flaeche.
	var cg: GDScript = load("res://scripts/world/chunk_generator.gd")
	var kachel: float = cg.call("_fassade_kachel", &"klinker")
	var mm_pro_px: float = kachel / 512.0 * 1000.0
	var fuge_px: float = 240.0 / mm_pro_px
	assert_gt(fuge_px, 20.0,
		"Ziegelfuge ist %.0f px breit (soll ~51)" % fuge_px)
	assert_lt(fuge_px, 120.0, "und nicht uebertrieben gross (%.0f px)" % fuge_px)


func test_material_skaliert_uv_nicht_doppelt() -> void:
	# Die metrische Skalierung steckt in den Mesh-UVs. Das Material darf
	# nicht ein zweites Mal skalieren — genau das war der Bug.
	var cg: GDScript = load("res://scripts/world/chunk_generator.gd")
	var inst: Node = cg.new()
	add_child_autofree(inst)
	for styl: StringName in [&"klinker", &"altbau", &"plattenbau"]:
		var mat: StandardMaterial3D = inst.call("_facade_material", styl)
		assert_not_null(mat)
		assert_almost_eq(mat.uv1_scale.x, 1.0, 0.001,
			"%s darf uv nicht doppelt skalieren" % styl)


func test_fassade_ohne_manifest_faellt_zurueck() -> void:
	# Ohne Manifest darf nichts abstuerzen und kein UV von 0 entstehen
	# (0 Divisionen in der Textur = einfarbige Wand).
	var cg: GDScript = load("res://scripts/world/chunk_generator.gd")
	PbrTextures.clear_cache()
	var k: float = cg.call("_fassade_kachel", &"klinker")
	assert_gt(k, 0.5, "Rueckfallwert ist brauchbar")


func test_nebenstrasse_kachelt_metrisch() -> void:
	# Dieselbe Falle wie bei der Fassade, nur auf dem Boden: das
	# Strassen-Quad hat UV 0..1 und wird auf 7 m x 250 m gestreckt. Mit dem
	# alten festen uv1_scale (6, 6) war eine Pflasterkachel 41.7 m gross —
	# das 17-fache der gemessenen 2.4 m, also ein verwaschener Fleck.
	var cg: GDScript = load("res://scripts/world/chunk_generator.gd")
	var inst: Node = cg.new()
	add_child_autofree(inst)
	var mat: StandardMaterial3D = inst.call("_side_street_material")
	assert_not_null(mat)
	var kachel: float = PbrTextures.tile_meters("klinker")
	# Querrichtung: 7 m Strassenbreite
	var quer: float = WorldBuilder.SIDE_STREET_WIDTH / mat.uv1_scale.x
	assert_almost_eq(quer, kachel, 0.15, "quer %.2f m je Kachel" % quer)
	# Laengsrichtung: ganze Chunk-Kante
	var lang: float = WorldBuilder.CHUNK_SIZE / mat.uv1_scale.y
	assert_almost_eq(lang, kachel, 0.15, "laengs %.2f m je Kachel" % lang)


func test_boden_asphalt_ist_nah_am_manifest() -> void:
	# Der Boden war schon vorher fast richtig (10.4 statt 9.6 m) — dieser
	# Test haelt fest, dass er nicht durch eine spaetere Aenderung kippt.
	var cg: GDScript = load("res://scripts/world/chunk_generator.gd")
	var inst: Node = cg.new()
	add_child_autofree(inst)
	var mat: StandardMaterial3D = inst.call("_ground_material")
	var kachel: float = WorldBuilder.CHUNK_SIZE / mat.uv1_scale.x
	var soll: float = PbrTextures.tile_meters("asphalt")
	assert_lt(absf(kachel - soll) / soll, 0.25,
		"Bodenkachel %.1f m vs Manifest %.1f m" % [kachel, soll])


func test_clubfront_kachelt_metrisch() -> void:
	# Dritte Fundstelle derselben Falle: BoxMesh hat UV 0..1 pro Seite,
	# `uv1_scale` war fest 0.4 — auf einer 20-m-Wand also 50 m je Kachel
	# statt 3.6 m. Der Club sah aus wie eine einfarbige Flaeche.
	var s: GDScript = load("res://scripts/world/nightlife_builder.gd")
	var inst: Node = s.new()
	add_child_autofree(inst)
	var breite: float = float(inst.get("CLUB_FRONT_WIDTH"))
	var hoehe: float = float(inst.get("CLUB_FRONT_HEIGHT"))
	for d: String in ["Friedrichshain", "Mitte", "Neukoelln"]:
		var mat: StandardMaterial3D = inst.call("_facade_material", d)
		var kw: float = breite / mat.uv1_scale.x
		var kh: float = hoehe / mat.uv1_scale.y
		assert_almost_eq(kw, kh, 0.05, "%s: quer und hoch gleich (%.2f/%.2f)" % [d, kw, kh])
		assert_lt(kw, 6.0, "%s: Kachel ist %.1f m — zu grob" % [d, kw])
		assert_gt(kw, 1.5, "%s: Kachel ist %.1f m — zu fein" % [d, kw])


func test_club_innenraum_kachelt_metrisch() -> void:
	var s: GDScript = load("res://scripts/world/nightlife_builder.gd")
	var inst: Node = s.new()
	add_child_autofree(inst)
	var mat: StandardMaterial3D = inst.call("_interior_material")
	var kw: float = float(inst.get("ROOM_WIDTH")) / mat.uv1_scale.x
	assert_lt(kw, 6.0, "Innenwand-Kachel ist %.1f m" % kw)
	assert_gt(kw, 1.5, "Innenwand-Kachel ist %.1f m" % kw)
