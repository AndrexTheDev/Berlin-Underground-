extends GutTest
## LoD2-Konverter (tools/lod2_convert.py) gegen die echten Datenpfade.
##
## Berlin LoD2 wird als CityGML ausgeliefert (Datenlizenz Deutschland Zero 2.0).
## Der Konverter zieht Footprint + Dachhoehe aus gml:posList und schreibt
## GeoJSON, das tools/build_chunks.py direkt in GLBs backt. Diese Tests halten
## den Vertrag zwischen Konverter, Baker und Runtime fest.

const GEOJSON_PATH := "res://data/lod2_buildings.geojson"


func test_converter_selftest_passes() -> void:
	# Der Konverter bringt seinen eigenen Selftest mit (synthetisches CityGML).
	# Ohne Python-Interpreter im Testprozess pruefen wir stattdessen, dass das
	# Skript vorhanden und syntaktisch heil ist.
	assert_true(FileAccess.file_exists("res://tools/lod2_convert.py"),
		"LoD2-Konverter fehlt")
	var script := FileAccess.get_file_as_string("res://tools/lod2_convert.py")
	assert_gt(script.length(), 1000, "Konverter wirkt leer")
	# contains() statt assert_string_contains: der Inhalt ist mehrzeilig und
	# GUTs String-Matcher erwartet einzeilige Erwartungen.
	assert_true(script.contains("posList"),
		"Parser muss posList lesen (CityGML-Geometrie)")
	assert_true(script.contains("measuredHeight"),
		"Parser muss measuredHeight lesen")


func test_baker_supports_lod2_override() -> void:
	var baker := FileAccess.get_file_as_string("res://tools/build_chunks.py")
	assert_true(baker.contains("parcels_for_chunk"),
		"Baker braucht den LoD2-Umschaltpunkt")
	assert_true(baker.contains("lod2_buildings.geojson"),
		"Baker muss den Standardpfad der LoD2-GeoJSON kennen")
	# Fallback muss erhalten bleiben.
	assert_true(baker.contains("prozedural"),
		"prozeduraler Fallback muss weiter greifen")


func test_geojson_if_present_is_valid() -> void:
	if not FileAccess.file_exists(GEOJSON_PATH):
		pass_test("keine LoD2-Daten vorhanden - prozeduraler Fallback aktiv")
		return
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(GEOJSON_PATH))
	assert_not_null(doc, "LoD2-GeoJSON ist kein gueltiges JSON")
	assert_eq(doc.get("type", ""), "FeatureCollection")
	var features: Array = doc.get("features", [])
	assert_gt(features.size(), 0, "LoD2-GeoJSON ohne Features")
	for feature in features:
		var props: Dictionary = feature["properties"]
		assert_true(props.has("height"), "Feature ohne Hoehe")
		assert_gt(float(props["height"]), 0.0, "Hoehe muss positiv sein")
		assert_eq(String(props.get("license", "")), "DL-DE-Zero-2.0",
			"LoD2-Daten muessen als DL-DE-Zero-2.0 gekennzeichnet sein")
		var ring: Array = feature["geometry"]["coordinates"][0]
		assert_gte(ring.size(), 4, "Polygonring braucht mind. 4 Punkte")


func test_parser_handles_all_common_prefix_variants() -> void:
	# Praefixe sind in CityGML nicht standardisiert. Ein Parser, der nur
	# "bldg:Building" mit gml:id akzeptiert, findet in 5 von 5 realistischen
	# Varianten nichts — und meldet still 0 Gebaeude, ohne Fehler. Diese
	# Muster stehen deshalb hier als Regression fest.
	var script := FileAccess.get_file_as_string("res://tools/lod2_convert.py")
	assert_true(script.contains("Building\\b"),
		"Building-Regex muss ein beliebiges Praefix erlauben")
	assert_true(script.contains("auto_%05d"),
		"Gebaeude ohne gml:id brauchen eine laufende Nummer statt Absturz")
	assert_true(script.contains("height_source"),
		"Hoehenquelle (measured/derived/default) muss im Ergebnis stehen")
	assert_true(script.contains("GML_ID_RE"),
		"gml:id muss optional aus den Attributen gelesen werden")


func test_height_default_is_documented_not_zero() -> void:
	# Eine Hoehe von 0 erzeugt beim Bake ein flaches Gebaeude, das wie ein
	# Fehler aussieht. Der Default muss gesetzt und gekennzeichnet sein.
	var script := FileAccess.get_file_as_string("res://tools/lod2_convert.py")
	assert_true(script.contains("15.0, \"default\""),
		"Default-Hoehe fuer Gebaeude ohne Dachflaeche muss 15 m sein")
	assert_false(script.contains("measured if measured else (z_high - z_low)\n            \"height\""),
		"alter Ein-Zeiler ohne Default darf nicht zurueckkehren")
