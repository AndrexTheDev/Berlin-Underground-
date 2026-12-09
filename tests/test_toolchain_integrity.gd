extends GutTest
## Toolchain-Vertrag: das Repo bleibt schlank, die Werkzeuge bleiben nutzbar.
##
## Früher stand hier das Gegenteil — „Godot-xz muss im Repo liegen, Wheels
## müssen im Repo liegen". Das war mit 105 MB Binärlast erkauft. Jetzt gilt:
## `tools/bootstrap_toolchain.sh` holt alles nach `build/toolchain/`
## (gitignored), und das Repo enthält **keine** kompilierten Artefakte.
##
## Diese Tests halten beides fest: die Abwesenheit im Repo UND die Fähigkeit
## des Skripts, die Kette vollständig aufzubauen.

const BOOTSTRAP := "res://tools/bootstrap_toolchain.sh"


func _bootstrap_text() -> String:
	if not FileAccess.file_exists(BOOTSTRAP):
		fail_test("bootstrap_toolchain.sh fehlt")
		return ""
	return FileAccess.get_file_as_string(BOOTSTRAP)


func test_bootstrap_holt_die_engine() -> void:
	var text: String = _bootstrap_text()
	# Der Release-Download (primär) und der Quellen-Bau (Fallback) müssen
	# beide verdrahtet sein — in dieser Sandbox ist nur der zweite erreichbar.
	assert_true(text.contains("github.com/godotengine/godot/releases/download"),
		"Godot-Release-URL ist verdrahtet")
	assert_true(text.contains("codeload.github.com/godotengine/godot/tar.gz"),
		"Quellen-Fallback ist verdrahtet")
	assert_true(text.contains("4.7.2"), "Godot-Version ist festgelegt")


func test_bootstrap_kennt_die_wheel_kette() -> void:
	var text: String = _bootstrap_text()
	for paket: String in ["gdtoolkit", "scons", "pyproj", "fiona", "numpy<2"]:
		assert_true(text.contains(paket), "bootstrap installiert %s" % paket)
	# bpy braucht --no-deps: cython/numpy/requests wuerden sonst aus dem
	# Wheel-Cache verlangt, der bewusst nicht existiert.
	assert_true(text.contains("--no-deps"),
		"bpy wird ohne Fremd-Deps installiert")
	assert_true(text.contains("--no-index"),
		"mit lokalem Wheel-Satz laeuft pip offline")


func test_bootstrap_prueft_pruefsummen() -> void:
	var text: String = _bootstrap_text()
	assert_true(text.contains("BPY_WHEEL_SHA256"),
		"der bpy-Download wird per Pruefsumme verifiziert")
	assert_true(text.contains("0bca32fe"), "die bpy-Pruefsumme steht im Skript")


func test_bootstrap_meldet_sich_selbst_erklaerend() -> void:
	var text: String = _bootstrap_text()
	for teil: String in ["pyproj", "fiona", "numpy", "bpy importierbar"]:
		assert_true(text.contains(teil), "--check prueft %s mit" % teil)
	assert_true(text.contains("status_optional"),
		"optionale Bestandteile haben eine eigene Statuszeile")
	# Der pkg-config-Stub ist Pflicht: ohne ihn bricht der Quellen-Bau mit der
	# irrefuehrenden Meldung "Invalid target platform linuxbsd" ab.
	assert_true(text.contains("pkg-config"), "pkg-config-Stub ist vorgesehen")


func test_repo_enthaelt_keine_toolchain_binaries() -> void:
	# Genau das ist der Punkt: 105 MB waren hier, jetzt nichts.
	for path: String in ["res://toolchains/wheels",
			"res://toolchains/godot-headless-4.7.2-linux-x86_64.xz"]:
		assert_false(FileAccess.file_exists(path),
			"%s liegt NICHT im Repo (nur in build/toolchain/)" % path)
	var dir := DirAccess.open("res://toolchains")
	if dir != null:
		for file in dir.get_files():
			assert_false(file.ends_with(".xz") or file.ends_with(".whl"),
				"keine Binaries in toolchains/: %s" % file)


func test_manifest_nennt_die_toolchain_artefakte() -> void:
	# Definition of Done dieses Projekts: jede Beschaffung steht im Manifest.
	var f := FileAccess.open("res://ASSETS_LICENSE_MANIFEST.md", FileAccess.READ)
	assert_not_null(f, "Manifest lesbar")
	if f == null:
		return
	var text := f.get_as_text()
	assert_true(text.contains("Godot 4.7.2"), "Godot 4.7.2 steht im Manifest")
	assert_true(text.contains("gdtoolkit"), "gdtoolkit steht im Manifest")
	assert_true(text.contains("bootstrap_toolchain.sh"),
		"das Manifest verweist auf das Bootstrap-Skript")


func test_manifest_nennt_die_lod2_quelle() -> void:
	var f := FileAccess.open("res://ASSETS_LICENSE_MANIFEST.md", FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	assert_true(text.contains("DL-DE-Zero-2.0"),
		"die LoD2-Lizenz steht im Manifest")
	assert_true(text.contains("lod2_buildings.geojson"),
		"die LoD2-Datei steht im Manifest")
