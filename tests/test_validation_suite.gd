extends GutTest
## Selbsttest der Geometrie-Validierung.
##
## Ein Validator, der nie etwas findet, ist wertlos — und einer, der alles
## meldet, auch. Diese Tests pruefen BEIDES: dass absichtlich eingebaute
## Fehler erkannt werden, und dass korrekte Geometrie durchgeht.
##
## Der Gegenprobe-Test ist der wichtigere von beiden: er haette die 16
## Fehlalarme aus der ersten Kalibrierung (Gebaeudeprofile) verhindert.

var _report: ValidationReport
var _asset: AssetValidator
var _layout: LayoutValidator

func before_each() -> void:
	_report = ValidationReport.new()
	_asset = AssetValidator.new(_report)
	_layout = LayoutValidator.new(_report)

func test_detects_wrong_scale() -> void:
	# Ein "Fahrzeug" mit 40 m Breite statt 1.9 m.
	var root := Node3D.new()
	add_child_autofree(root)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(40.0, 1.6, 4.5)
	mi.mesh = box
	root.add_child(mi)
	_asset.validate_asset(root, "vehicle", "kaputtes_auto")
	assert_gt(_report.errors(), 0, "Falsche Skalierung wird als ERROR erkannt")

func test_detects_floating_pivot() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.9, 1.6, 4.5)
	mi.mesh = box
	mi.position = Vector3(0, 5.0, 0)   # 5 m ueber dem Boden
	root.add_child(mi)
	_asset.validate_asset(root, "vehicle", "schwebendes_auto")
	assert_gt(_report.errors(), 0, "Schwebender Pivot wird als ERROR erkannt")

func test_detects_negative_scale() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	root.scale = Vector3(-1, 1, 1)
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	root.add_child(mi)
	_asset.validate_asset(root, "vehicle", "gespiegelt", false)
	var found: bool = false
	for f in _report.findings:
		if String(f["message"]).contains("Determinant"):
			found = true
	assert_true(found, "Negative Skalierung wird erkannt")

func test_detects_road_blocking_building() -> void:
	var street := StreetGrid.Street.new()
	street.axis = "ns"
	street.at = 0.0
	street.width = 15.0
	street.from = -100.0
	street.to = 100.0
	street.name = "Teststr."
	# Gebaeude MITTEN auf der Fahrbahn.
	var parcelle := {"center": Vector3(0, 0, 0), "size": Vector2(30, 40), "height": 20.0, "yaw": 0.0}
	_layout.check_road_clearance([parcelle], [street], "test")
	assert_gt(_report.errors(), 0, "Gebaeude auf der Fahrbahn wird als ERROR erkannt")

func test_detects_height_jump() -> void:
	var samples: Array[Dictionary] = [
		{"name": "a", "position": Vector3(0, 0.0, 0)},
		{"name": "b", "position": Vector3(1, 2.0, 0)},
	]
	_layout.check_height_jumps(samples, "test")
	assert_gt(_report.errors(), 0, "2-m-Sprung wird als ERROR erkannt")

func test_accepts_water_edge() -> void:
	# Uferkante: Land (0) faellt auf Wasser (-1.2). Das ist die Kaimauer der
	# Spree und BAULICH gewollt — gemessen gibt es 94 solcher Kanten.
	# Ohne diese Ausnahme meldet der Lauf 25 Kacheln mit 1 ERROR.
	var samples: Array[Dictionary] = [
		{"name": "land", "position": Vector3(0, 0.0, 0)},
		{"name": "wasser", "position": Vector3(1, -1.2, 0)},
	]
	_layout.check_height_jumps(samples, "ufer")
	assert_eq(_report.errors(), 0, "Kaimauer am Spree-Ufer ist kein Fehler")


func test_still_rejects_non_water_jump() -> void:
	# Gegenprobe zur Ufer-Ausnahme: ein 1.5-m-Sprung zwischen zwei Niveaus,
	# die keine Wasserlinie sind, MUSS weiter auffallen. Sonst haette die
	# Ausnahme die Pruefung selbst abgeschaltet.
	var samples: Array[Dictionary] = [
		{"name": "a", "position": Vector3(0, 3.0, 0)},
		{"name": "b", "position": Vector3(1, 4.5, 0)},
	]
	_layout.check_height_jumps(samples, "dach")
	assert_gt(_report.errors(), 0, "1.5-m-Sprung ohne Wasserbezug bleibt ERROR")


func test_accepts_clean_geometry() -> void:
	# Gegenprobe: ein korrektes Fahrzeug und eine freie Fahrbahn duerfen
	# NICHTS melden.
	var root := Node3D.new()
	add_child_autofree(root)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.9, 1.6, 4.5)
	mi.mesh = box
	mi.position = Vector3(0, 0.8, 0)
	root.add_child(mi)
	_asset.validate_asset(root, "vehicle", "gutes_auto")
	assert_eq(_report.errors(), 0, "Korrektes Fahrzeug meldet keinen Fehler")


# ------------------------------------------------------------ Konfiguration
func test_all_referenced_categories_have_profiles() -> void:
	# Der Runner benutzt genau diese Kategorien. Fehlt eine, laeuft die
	# Pruefung still ins Leere und meldet "unbekannte Kategorie" als WARN.
	for category: String in ["vehicle", "pedestrian", "building_block",
			"building_small", "building_large", "prop_tree", "prop_street",
			"road_segment"]:
		assert_true(ValidationConfig.has_profile(category),
			"Profil fuer \"%s\" vorhanden" % category)


func test_profile_ranges_are_ordered() -> void:
	# min <= nominal <= max, sonst ist die Spanne sinnlos.
	for category: String in ValidationConfig.categories():
		var p: Dictionary = ValidationConfig.profile(category)
		var lo: Vector3 = p["min"]
		var nom: Vector3 = p["nominal"]
		var hi: Vector3 = p["max"]
		for axis: String in ["x", "y", "z"]:
			assert_true(lo[axis] <= nom[axis],
				"%s.%s: min <= nominal" % [category, axis])
			assert_true(nom[axis] <= hi[axis],
				"%s.%s: nominal <= max" % [category, axis])


# ------------------------------------------------------------ Report
func test_report_json_is_parseable() -> void:
	_report.error("test", "/root/x", Vector3(1, 2, 3), "kaputt",
		{"size": Vector3(4, 5, 6), "name": &"symbol"})
	_report.warn("test", "/root/y", Vector3.INF, "grenzwertig")
	var json_text: String = _report.to_json({"seed": 42})
	var parsed: Variant = JSON.parse_string(json_text)
	assert_not_null(parsed, "JSON ist parsebar")
	if parsed == null:
		return
	var root: Dictionary = parsed
	assert_eq(int(root["summary"]["errors"]), 1, "ERROR-Zahl im JSON")
	assert_eq(int(root["summary"]["warns"]), 1, "WARN-Zahl im JSON")
	assert_eq(int(root["seed"]), 42, "Metadaten im JSON")
	var findings: Array = root["findings"]
	assert_eq(findings.size(), 2, "beide Befunde im JSON")
	# Vector3 muss als Array ankommen, sonst verwirft JSON.stringify ihn.
	var first: Dictionary = findings[0]
	assert_true(first["position"] is Array, "Vector3 als Array serialisiert")
	# Vector3.INF darf nicht als Infinity im JSON stehen (nicht standardkonform).
	assert_null(findings[1]["position"], "Vector3.INF wird null")


func test_report_sorting_is_deterministic() -> void:
	_report.warn("b", "", Vector3(0, 0, 0), "warn")
	_report.error("a", "", Vector3(0, 0, 0), "error")
	_report.info("c", "", Vector3(0, 0, 0), "info")
	var first_order: Array = _report.sorted_findings()
	var second_order: Array = _report.sorted_findings()
	assert_eq(first_order.size(), second_order.size())
	for i in first_order.size():
		assert_eq(String(first_order[i]["message"]),
			String(second_order[i]["message"]), "gleiche Reihenfolge bei Lauf %d" % i)
	assert_eq(int(first_order[0]["severity"]), ValidationReport.Severity.ERROR,
		"ERROR steht vorn")


# ------------------------------------------------------------ Parzellen-AABB
func test_parcel_aabb_matches_generator_transform() -> void:
	# `ChunkGenerator` setzt origin = (center.x, height*0.5, center.z) und
	# skaliert mit (size.x, height, size.y). Die Huelle muss das abbilden.
	var p := {"center": Vector3(100.0, 0.0, 200.0),
		"size": Vector2(30.0, 40.0), "height": 20.0, "yaw": 0.0}
	var box := LayoutValidator.parcel_aabb(p)
	assert_almost_eq(box.position.x, 85.0, 0.01, "linke Kante")
	assert_almost_eq(box.position.z, 180.0, 0.01, "vordere Kante")
	assert_almost_eq(box.size.x, 30.0, 0.01, "Breite")
	assert_almost_eq(box.size.z, 40.0, 0.01, "Tiefe")
	assert_almost_eq(box.size.y, 20.0, 0.01, "Hoehe")


func test_parcel_aabb_grows_for_rotated_buildings() -> void:
	# Eine um 45 Grad gedrehte Box hat eine GROESSERE achsparallele Huelle.
	var straight := LayoutValidator.parcel_aabb({"center": Vector3.ZERO,
		"size": Vector2(30.0, 40.0), "height": 20.0, "yaw": 0.0})
	var rotated := LayoutValidator.parcel_aabb({"center": Vector3.ZERO,
		"size": Vector2(30.0, 40.0), "height": 20.0, "yaw": PI / 4.0})
	assert_gt(rotated.size.x, straight.size.x,
		"gedrehte Huelle ist breiter (lieber Fehlalarm als uebersehene Wand)")
