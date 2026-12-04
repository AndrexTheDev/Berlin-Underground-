extends GutTest
## Lizenzhygiene der Animationsquellen.
##
## Das Projekt ist oeffentlich. Ein Mixamo- oder LAFAN1-Clip im Repo waere
## keine Geschmacksfrage, sondern ein Lizenzverstoss — LAFAN1 ist CC BY-NC-ND
## (keine Ableitungen, Retargeting ist eine), Mixamo verbietet die Weitergabe
## der Rohdateien. Diese Tests halten die Grenze, falls spaeter jemand eine
## Quelle ergaenzt.

const DATA := "res://data/animations.json"
const FETCHER := "res://tools/asset_fetch.py"

func _katalog() -> AnimationLibrarySet:
	var cat := AnimationLibrarySet.new()
	assert_true(cat.load_from(), "Katalog laedt")
	return cat


func test_alle_quellen_haben_eine_lizenz() -> void:
	var cat := _katalog()
	assert_gt(cat.sources.size(), 3, "mehrere Quellen dokumentiert")
	for id: Variant in cat.sources.keys():
		var q: Dictionary = cat.sources[id]
		var lizenz: String = String(q.get("license", ""))
		assert_false(lizenz.is_empty(), "Quelle '%s' nennt eine Lizenz" % String(id))
		assert_false(String(q.get("url", "")).is_empty(),
			"Quelle '%s' nennt eine URL" % String(id))
		# Alles, was Namensnennung braucht, muss das sagen — sonst fehlt die
		# Attribution im Spiel.
		if lizenz.contains("BY") and not lizenz.contains("CC0"):
			assert_true(bool(q.get("attribution_required", false)),
				"Quelle '%s' (%s) verlangt Namensnennung und sagt es" % [String(id), lizenz])


func test_keine_verbotene_quelle_wird_benutzt() -> void:
	var cat := _katalog()
	for verboten: Variant in cat.banned.keys():
		assert_false(cat.sources.has(String(verboten)),
			"gesperrte Quelle '%s' steht nicht in den erlaubten Quellen" % String(verboten))
		assert_false(cat.source_allowed(String(verboten)),
			"und ist nicht erlaubt")


func test_jeder_clip_kommt_aus_einer_erlaubten_quelle() -> void:
	var cat := _katalog()
	var genutzt: Dictionary = {}
	for id: Variant in cat.clips.keys():
		var c: Dictionary = cat.clips[id]
		var src: String = String(c.get("source", ""))
		genutzt[src] = true
		assert_true(cat.source_allowed(src),
			"Clip '%s' kommt aus erlaubter Quelle (war: %s)" % [String(id), src])
	# Jede genutzte Quelle muss auch dokumentiert sein.
	for src: Variant in genutzt.keys():
		assert_true(cat.sources.has(String(src)),
			"Quelle '%s' steht im Katalog" % String(src))


func test_cc0_quellen_brauchen_keine_namensnennung() -> void:
	var cat := _katalog()
	for id: Variant in cat.sources.keys():
		var q: Dictionary = cat.sources[id]
		if String(q.get("license", "")) != "CC0-1.0":
			continue
		assert_false(bool(q.get("attribution_required", true)),
			"CC0-Quelle '%s' verlangt keine Namensnennung" % String(id))


func test_fetcher_sperrt_die_lizenzfallen() -> void:
	# Der Sperrliste im Werkzeug muss man trauen koennen: sie ist die letzte
	# Instanz, wenn jemand eine URL in den Katalog traegt.
	var code: String = FileAccess.get_file_as_string(FETCHER)
	assert_false(code.is_empty(), "tools/asset_fetch.py existiert")
	assert_true(code.contains("mixamo.com"), "Mixamo ist gesperrt")
	assert_true(code.contains("lafan1"), "LAFAN1 ist gesperrt")
	assert_true(code.contains("BLOCKED_HOSTS"), "es gibt eine Sperrliste")


func test_fetcher_kennt_die_animationsquelle() -> void:
	var code: String = FileAccess.get_file_as_string(FETCHER)
	assert_true(code.contains("universalanimationlibrary"),
		"der Fetcher kennt die Universal Animation Library")
	assert_true(code.contains("\"animations\""),
		"und hat einen eigenen Animations-Eintrag")


func test_keine_animationsdatei_im_repo() -> void:
	# THIN-REPO: Animationen sind Binaerdateien. Wenn hier eine auftaucht, ist
	# die Pipeline falsch gelaufen (Clips gehoeren nach assets/, nicht ins Repo).
	var dir := DirAccess.open("res://assets")
	if dir == null:
		pass_test("kein assets/-Ordner im Repo")
		return
	for datei: String in dir.get_files():
		assert_false(datei.ends_with(".glb") or datei.ends_with(".gltf")
			or datei.ends_with(".fbx") or datei.ends_with(".bvh"),
			"keine Animations-/Modell-Binaerdatei im Repo (gefunden: %s)" % datei)
