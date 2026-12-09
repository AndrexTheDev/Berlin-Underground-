extends GutTest
## Abnahme fuer die PBR-Texturen und den HDRI-Himmel.
##
## Die Assets liegen NICHT im Git (Thin-Repo). Deshalb prueft diese Datei
## beide Wege:
##   * **mit** Assets: Karten werden geladen und auf das Material gesetzt,
##   * **ohne** Assets: `apply()`/`build()` melden ehrlich "nichts da", und die
##     Aufrufer fallen auf die prozeduralen Texturen zurueck.
##
## Der zweite Fall ist der wichtigere: ein frischer Klon hat die Dateien nicht,
## und das Spiel darf daran nicht scheitern.

const TEXTURE_DIR := "res://assets/textures"
const SKY_DIR := "res://assets/skyboxes"


func before_each() -> void:
	PbrTextures.clear_cache()


func _has_assets() -> bool:
	return DirAccess.dir_exists_absolute(TEXTURE_DIR) \
		and FileAccess.file_exists("%s/asphalt021_color.jpg" % TEXTURE_DIR)


# ---------------------------------------------------------- Mit Assets
func test_albedo_wird_geladen_wenn_vorhanden() -> void:
	if not _has_assets():
		pending("assets/textures fehlt (Thin-Repo) — Fetch-Ziel 'pbr_berlin' nicht gelaufen")
		return
	var tex: Texture2D = PbrTextures.albedo("asphalt021")
	assert_not_null(tex, "Asphalt-Albedo geladen")
	assert_gt(tex.get_width(), 0, "Textur hat eine Breite")


func test_alle_sieben_sets_haben_drei_karten() -> void:
	if not _has_assets():
		pending("assets/textures fehlt (Thin-Repo)")
		return
	var fehlend: Array[String] = []
	for set_name: String in ["asphalt021", "bricks066", "concrete012", "grass004",
			"ground037", "metal063", "road001"]:
		for map_name: String in ["color", "normalgl", "roughness"]:
			var path: String = "%s/%s_%s.jpg" % [TEXTURE_DIR, set_name, map_name]
			if not FileAccess.file_exists(path):
				fehlend.append(path)
	assert_eq(fehlend.size(), 0, "vollstaendige Sets: %s" % str(fehlend))


func test_apply_setzt_normal_und_rauheit() -> void:
	if not _has_assets():
		pending("assets/textures fehlt (Thin-Repo)")
		return
	var mat := StandardMaterial3D.new()
	var ok: bool = PbrTextures.apply(mat, "asphalt021")
	assert_true(ok, "Material wurde belegt")
	assert_not_null(mat.albedo_texture, "Albedo gesetzt")
	assert_true(mat.normal_enabled, "Normalmap aktiviert")
	assert_not_null(mat.normal_texture, "Normalmap gesetzt")
	assert_not_null(mat.roughness_texture, "Rauheitskarte gesetzt")
	assert_eq(mat.roughness_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_RED,
		"Rauheit kommt aus dem Rotkanal (ambientCG liefert Graustufen)")


func test_zwischenspeicher_liefert_dieselbe_textur() -> void:
	if not _has_assets():
		pending("assets/textures fehlt (Thin-Repo)")
		return
	var a: Texture2D = PbrTextures.albedo("road001")
	var b: Texture2D = PbrTextures.albedo("road001")
	assert_same(a, b, "zweiter Zugriff kommt aus dem Zwischenspeicher")


# --------------------------------------------------------- Ohne Assets
func test_fehlendes_set_meldet_false() -> void:
	var mat := StandardMaterial3D.new()
	assert_false(PbrTextures.apply(mat, "gibtesnicht"),
		"unbekanntes Set -> false, kein Absturz")
	assert_null(mat.albedo_texture, "Material bleibt unveraendert")


func test_fehlende_textur_ist_null() -> void:
	assert_null(PbrTextures.texture("gibtesnicht", "color"),
		"fehlende Datei -> null")


func test_hdri_ohne_datei_ist_null() -> void:
	# Der Fehlerpfad ist mit einem Dateinamen pruefbar, den es nie gibt —
	# `build()` nimmt den Namen als Parameter. Vorher stand hier ein
	# `pending`, sobald die HDRI vorhanden war: der Test verschwand also
	# genau dann, wenn das Asset da war, und damit auch die Zusicherung,
	# dass der Aufrufer ohne HDRI auf den prozeduralen Himmel zurueckfaellt.
	assert_null(HdriSky.build("gibtesnicht_2k.hdr"),
		"ohne HDRI kein Himmel (Aufrufer nimmt den prozeduralen)")
	assert_false(HdriSky.apply_to(Environment.new(), "gibtesnicht_2k.hdr"),
		"apply_to meldet ehrlich false")
	# Und mit der vorhandenen Datei muss es umgekehrt sein.
	if FileAccess.file_exists("%s/urban_street_01_2k.hdr" % SKY_DIR):
		assert_not_null(HdriSky.build(), "mit Datei entsteht ein Sky")


func test_hdri_wird_gebaut_wenn_vorhanden() -> void:
	if not FileAccess.file_exists("%s/urban_street_01_2k.hdr" % SKY_DIR):
		pending("assets/skyboxes fehlt (Thin-Repo) — Fetch-Ziel 'pbr_berlin' nicht gelaufen")
		return
	var sky: Sky = HdriSky.build()
	assert_not_null(sky, "Sky gebaut")
	assert_true(sky.sky_material is PanoramaSkyMaterial, "Panorama-Material")


# ------------------------------------------------------- Chunk-Material
func test_bodenmaterial_nutzt_pbr_wenn_vorhanden() -> void:
	if not _has_assets():
		pending("assets/textures fehlt (Thin-Repo)")
		return
	# Der ChunkGenerator haelt Materialien statisch; ein frischer Zugriff baut
	# das Bodenmaterial neu. Danach muss das Normal aktiv sein.
	var gen := ChunkGenerator.new()
	add_child_autofree(gen)
	var mat: StandardMaterial3D = gen.call("_ground_material")
	assert_not_null(mat, "Bodenmaterial existiert")
	assert_true(mat.normal_enabled,
		"Boden hat ein Normal (vorher: flaechiges Grau ohne Relief)")
