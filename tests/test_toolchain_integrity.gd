extends GutTest
## Toolchain-Sicherung: was im Repo liegen MUSS, damit ein frischer Checkout
## offline lauffähig ist.
##
## Hintergrund: die Sandbox setzt den Arbeitsbaum zwischen Sitzungen gelegentlich
## auf den Ausgangscommit zurück. Alles, was nur unter `build/` (gitignored) lag,
## ist dann weg. Diese Tests prüfen die Dateien, die im Repo liegen und den
## Neuaufbau tragen — nicht den entpackten Zustand.


func test_godot_cache_liegt_im_repo() -> void:
	var path: String = "res://toolchains/godot-headless-4.7.2-linux-x86_64.xz"
	assert_true(FileAccess.file_exists(path), "Godot-xz liegt im Repo")
	var size: int = int(FileAccess.open(path, FileAccess.READ).get_length())
	# 57 MB gepackt. Kleiner waere ein abgebrochener Download, groesser ein
	# versehentlich entpacktes Binary.
	assert_gt(size, 40 * 1024 * 1024, "Godot-xz ist vollstaendig (> 40 MB)")
	assert_lt(size, 80 * 1024 * 1024, "Godot-xz ist noch gepackt (< 80 MB)")


func test_python_wheels_liegen_im_repo() -> void:
	# Ohne diese Wheels braucht jeder frische Checkout PyPI fuer `gdlint`.
	var dir := DirAccess.open("res://toolchains/wheels")
	assert_not_null(dir, "Wheel-Verzeichnis existiert")
	if dir == null:
		return
	var names: Array[String] = []
	for file in dir.get_files():
		if file.ends_with(".whl"):
			names.append(file)
	assert_gt(names.size(), 5, "mehrere Wheels vorhanden")
	var joined := " ".join(names).to_lower()
	# Die zwei, ohne die die Pruefkette nicht laeuft.
	assert_true(joined.contains("gdtoolkit"), "gdtoolkit-Wheel liegt dabei")
	assert_true(joined.contains("scons"), "scons-Wheel liegt dabei")


func test_wheel_satz_deckt_die_umgebung() -> void:
	# Der Satz im Repo ist genau das, was `pip freeze` ausgibt. Fehlt ein
	# Wheel, bricht `pip install --no-index` in einer frischen venv ab.
	var dir := DirAccess.open("res://toolchains/wheels")
	if dir == null:
		fail_test("Wheel-Verzeichnis fehlt")
		return
	var names := ""
	for file in dir.get_files():
		names += " " + file.to_lower()
	# Abhaengigkeiten von gdtoolkit, die sonst still nachgeladen werden muessten.
	for pkg: String in ["lark", "radon", "mando", "docopt", "colorama", "pyyaml", "regex"]:
		assert_true(names.contains(pkg), "Wheel fuer %s liegt dabei" % pkg)
	# numpy ist der einzige echte Laufzeit-Baustein (bpy braucht es) und muss
	# < 2 sein: bpy 4.5.9 ist gegen die 1.x-C-ABI gebaut.
	assert_true(names.contains("numpy-1."),
		"numpy 1.x liegt dabei (bpy 4.5.9 braucht die 1.x-C-ABI)")
	assert_true(names.contains("pyproj"),
		"pyproj liegt dabei (tools/lod2_reproject.py nach kaltem Bootstrap)")
	# fiona ist der einzige Weg zu GML/GPKG ohne System-GDAL: das Wheel bringt
	# GDAL 3.9.2 mit. `pip install gdal` scheitert hier an gdal-config.
	assert_true(names.contains("fiona"), "fiona liegt dabei (GDAL-Alternativpfad)")
	for pkg: String in ["attrs", "click", "cligj", "certifi"]:
		assert_true(names.contains(pkg), "fiona-Abhaengigkeit %s liegt dabei" % pkg)
	assert_false(names.contains("numpy-2."),
		"kein numpy 2.x im Repo — das bricht bpy mitten im Lauf")


func test_bootstrap_kennt_offline_pfade() -> void:
	# Der Nachweis, dass die Sicherung nicht nur Dateien sind, sondern benutzt
	# wird: das Skript muss beide Offline-Quellen kennen.
	var f := FileAccess.open("res://tools/bootstrap_toolchain.sh", FileAccess.READ)
	assert_not_null(f, "bootstrap_toolchain.sh lesbar")
	if f == null:
		return
	var text := f.get_as_text()
	assert_true(text.contains("--no-index"), "pip laeuft mit --no-index (offline)")
	assert_true(text.contains("toolchains/wheels") or text.contains("REPO_WHEELS"),
		"Repo-Wheels sind verdrahtet")
	assert_true(text.contains("BPY_WHEEL_CACHE"), "bpy-Cache ist verdrahtet")
	# Der Wheel-Cache ist nur Beschleuniger und wird nach der Installation
	# geloescht; $HOME/.cache faellt aus dem Snapshot, deshalb /tmp.
	assert_true(text.contains("/tmp/bpy-wheels"),
		"bpy-Cache liegt unter /tmp (ueberlebt keinen Snapshot, ist egal)")
	assert_true(text.contains("BPY_WHEEL_SHA256"),
		"der bpy-Download wird per Pruefsumme verifiziert")
	assert_true(text.contains("--no-deps"),
		"bpy wird ohne Fremd-Deps installiert (cython/numpy sonst im Cache noetig)")
	# `--check` muss die GANZE Kette pruefen, nicht nur Godot und gdlint.
	for teil: String in ["pyproj", "fiona", "numpy", "bpy importierbar"]:
		assert_true(text.contains(teil),
			"--check prueft %s mit" % teil)
	# Ein fehlender Wheel-Cache ist kein Mangel — sonst meldet --check bei
	# jedem sauberen Lauf "FEHLT" und man sucht einen Fehler, der keiner ist.
	assert_true(text.contains("status_optional"),
		"der optionale Wheel-Cache hat eine eigene Statuszeile")


func test_manifest_nennt_die_toolchain_artefakte() -> void:
	# Definition of Done dieses Projekts: jeder Fetch steht im Manifest.
	var f := FileAccess.open("res://ASSETS_LICENSE_MANIFEST.md", FileAccess.READ)
	assert_not_null(f, "Manifest lesbar")
	if f == null:
		return
	var text := f.get_as_text()
	# Das Manifest beschreibt die Toolchain jetzt als "nicht im Repo, per Skript
	# reproduzierbar" — die Godot-Version muss dort trotzdem stehen, damit
	# Versionsdrift auffällt.
	assert_true(text.contains("Godot 4.7.2"), "Godot 4.7.2 steht im Manifest")
	assert_true(text.contains("gdtoolkit"), "gdtoolkit steht im Manifest")
	assert_true(text.contains("bpy"), "bpy-Herkunft steht im Manifest")
