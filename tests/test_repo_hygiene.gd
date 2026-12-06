extends GutTest
## Repository-Hygiene: das Repo darf keine schweren Binärdateien anziehen.
##
## Hintergrund: der Stand vor diesem Test hatte 131,6 MB im Git — 57 MB Godot,
## 50 MB Python-Wheels, 21,5 MB PNGs, 9,8 MB GLBs. Alles reproduzierbar, nichts
## davon Quellcode. Diese Tests halten die Regel fest, damit sie nicht wieder
## still aufgeweicht wird.
##
## Geprüft wird der ARBEITSBAUM, nicht der Git-Index: `git ls-files` steht einem
## Headless-Test nicht zur Verfügung. Die `.gitignore`-Muster sind der Vertrag.

const GITIGNORE := "res://.gitignore"

## Endungen, die nie getrackt werden dürfen. Addons sind ausgenommen — dort
## liegen Fremd-Fonts und Beispiel-Assets, die zum Quellcode des Addons gehören.
const VERBOTEN: Array[String] = [
	"glb", "gltf", "fbx", "obj", "blend", "dae", "stl", "ply",
	"png", "jpg", "jpeg", "tga", "exr", "hdr", "ktx2", "dds", "psd", "tif",
	"wav", "mp3", "ogg", "flac", "mp4", "webm", "mkv",
	"xz", "whl", "zip", "7z", "rar", "tar", "gz", "exe", "apk", "dmg", "iso",
]

const IMMER_ERLAUBT: Array[String] = ["icon.svg", "assets/README.md"]


func _gitignore() -> String:
	return FileAccess.get_file_as_string(GITIGNORE)


func test_gitignore_blockt_alle_binaerformate() -> void:
	var text: String = _gitignore()
	assert_gt(text.length(), 200, ".gitignore existiert und ist keine Platzhalterdatei")
	for endung: String in VERBOTEN:
		# `*.ext` oder `/dir/*.ext` — beides zählt.
		assert_true(text.contains("." + endung + "\n") or text.contains("." + endung + " "),
			".gitignore blockt .%s" % endung)


func test_gitignore_blockt_engine_und_build_verzeichnisse() -> void:
	var text: String = _gitignore()
	for muster: String in [".godot/", "build/", "__pycache__/", "/worlds/chunks/",
			"/assets/**", "/docs/shots/", "/toolchains/wheels/"]:
		assert_true(text.contains(muster), ".gitignore enthält %s" % muster)


func test_erzeugte_assets_liegen_nicht_im_arbeitsbaum() -> void:
	# Ein frischer Checkout hat worlds/chunks/ und assets/ leer. Liegen hier
	# Dateien, wurden sie erzeugt — das ist erlaubt, aber sie dürfen nicht
	# getrackt werden. Der Test prüft die Gegenseite: dass die Verzeichnisse
	# ignorierbar sind, also ihre Muster in .gitignore stehen (oben), und dass
	# keine schwere Datei UNTERHALB von Nicht-Ignore-Pfaden liegt.
	var befund: Array[String] = []
	_scanne("res://scripts", befund)
	_scanne("res://shaders", befund)
	_scanne("res://scenes", befund)
	_scanne("res://data", befund)
	assert_eq(befund.size(), 0,
		"keine Binärdateien in Quellcode-Verzeichnissen: %s" % str(befund))


func _scanne(pfad: String, befund: Array[String]) -> void:
	var dir := DirAccess.open(pfad)
	if dir == null:
		return
	for unter: String in dir.get_directories():
		_scanne(pfad + "/" + unter, befund)
	for datei: String in dir.get_files():
		if IMMER_ERLAUBT.has(datei) or datei.ends_with(".import"):
			continue
		var endung: String = datei.get_extension().to_lower()
		if VERBOTEN.has(endung):
			befund.append(pfad.trim_prefix("res://") + "/" + datei)


func test_addons_bleiben_unter_dem_dateilimit() -> void:
	# Die Ausnahme fuer Addons (Fremdtexturen, Fonts) heisst NICHT, dass dort
	# alles erlaubt ist. Vorher lag hier die 6,1-MB-`MoonMap.png`; sie ist
	# durch eine prozedurale Mondtextur ersetzt. 1 MB pro Datei ist das
	# Arbeitslimit — auch fuer Fremdcode.
	var befund: Array[String] = []
	_scanne_gross("res://addons", befund)
	assert_eq(befund.size(), 0,
		"keine Datei ueber 1 MB in addons/: %s" % str(befund))


func _scanne_gross(pfad: String, befund: Array[String]) -> void:
	var dir := DirAccess.open(pfad)
	if dir == null:
		return
	for unter: String in dir.get_directories():
		_scanne_gross(pfad + "/" + unter, befund)
	for datei: String in dir.get_files():
		var voll: String = pfad + "/" + datei
		if FileAccess.get_file_as_bytes(voll).size() > 1_000_000:
			befund.append(voll.trim_prefix("res://"))


func test_daten_metadaten_sind_klein_genug() -> void:
	# Metadaten dürfen im Repo bleiben, aber nur als Leichtgewicht. 1 MB ist
	# das Arbeitslimit pro Datei (GitHub-Hardlimit wäre 100 MB).
	for datei: String in ["res://data/lod2_buildings.geojson",
			"res://data/transit_stops.json", "res://data/missions.json"]:
		if not FileAccess.file_exists(datei):
			continue
		var groesse: int = FileAccess.get_file_as_bytes(datei).size()
		assert_lt(groesse, 1_000_000,
			"%s unter 1 MB (ist %d B)" % [datei.get_file(), groesse])


func test_setup_dokumentiert_die_regenerierung() -> void:
	# Die Regel ist nur haltbar, wenn die Regenerierung dokumentiert ist.
	assert_true(FileAccess.file_exists("res://SETUP.md"),
		"SETUP.md erklärt, wie die Assets lokal entstehen")
	var text: String = FileAccess.get_file_as_string("res://SETUP.md")
	for befehl: String in ["build_chunks.py", "blender_export.py",
			"blender_bake_textures.py", "bootstrap_toolchain.sh"]:
		assert_true(text.contains(befehl), "SETUP.md nennt %s" % befehl)
	assert_true(text.contains("prozedural"),
		"SETUP.md sagt, dass das Spiel auch ohne Assets läuft")


func test_eingecheckte_assets_bleiben_unter_dem_budget() -> void:
	# Seit 2026-12-01 liegen Animationen und Texturen FEST im Repo (CC0, siehe
	# ASSETS_LICENSE_MANIFEST.md). Diese Ausnahme darf nicht still wachsen:
	# das Budget deckelt sie, und Skyboxen/Chunk-GLBs bleiben aussen vor.
	#
	# Ohne diesen Test koennte ein spaeterer `git add assets/` die 13 MB
	# Skyboxen mitziehen — die Grenze waere dann erst beim Push sichtbar.
	if not DirAccess.dir_exists_absolute("res://assets/animations"):
		pending("assets/animations fehlt (Thin-Repo) — nichts zu pruefen")
		return
	var gesamt: int = 0
	var befund: Array[String] = []
	for ordner: String in ["res://assets/animations", "res://assets/textures"]:
		var dir := DirAccess.open(ordner)
		if dir == null:
			continue
		for datei: String in dir.get_files():
			if datei.ends_with(".import"):
				continue
			var groesse: int = FileAccess.get_file_as_bytes(ordner + "/" + datei).size()
			gesamt += groesse
			# 1 MB je Datei bleibt die Regel. Ausnahme: die Quaternius-
			# AnimationLibrary ist EINE Datei mit 46 Clips fuer 55 Knoepfe;
			# sie laesst sich nicht sinnvoll aufteilen. Das .gltf ist bereits
			# minifiziert (2,35 -> 1,57 MB, verlustfrei), das .bin sind reine
			# Float-Daten und nicht weiter komprimierbar. Zusammen 3,1 MB —
			# deshalb gilt fuer diese beiden ein eigenes Limit von 3 MB.
			var limit: int = 1_000_000
			if datei.begins_with("AnimationLibrary"):
				limit = 3_000_000
			if groesse > limit:
				befund.append("%s (%.1f MB)" % [datei, groesse / 1048576.0])
	assert_eq(befund.size(), 0, "keine eingecheckte Asset-Datei ueber 1 MB: %s" % str(befund))
	# Budget 6 MB: die 5,2 MB von heute plus Reserve. Wer mehr braucht,
	# aendert bewusst diesen Wert UND ASSETS_LICENSE_MANIFEST.md.
	assert_lt(gesamt, 6_000_000,
		"eingecheckte Assets unter 6 MB (sind %.1f MB)" % [gesamt / 1048576.0])


func test_skyboxen_bleiben_aus_dem_repo() -> void:
	# Die 13 MB HDRIs sind der groesste Einzelposten und per `asset_fetch.py`
	# bitgleich reproduzierbar. Sie duerfen NICHT eingecheckt werden — der
	# Himmel faellt sonst auf den prozeduralen Verlauf zurueck, aber das ist
	# billiger als 13 MB fuer zwei Bilder.
	var text: String = _gitignore()
	assert_true(text.contains("/assets/skyboxes/**"),
		".gitignore sperrt assets/skyboxes/ weiterhin")


func test_export_vorlage_nennt_alle_laufzeit_daten() -> void:
	# `export_presets.cfg` ist gitignored, also muss die Vorlage im Repo
	# stimmen — sonst exportiert jeder sein eigenes Release.
	var path := "res://export_presets.example.cfg"
	assert_true(FileAccess.file_exists(path), "Export-Vorlage liegt im Repo")
	if not FileAccess.file_exists(path):
		return
	var text: String = FileAccess.get_file_as_string(path)
	# Godot liest .cfg mit `;` als Kommentar. Ein `#` macht das Preset still
	# unbrauchbar: "ERROR: Invalid export preset name", Exit 1.
	for line: String in text.split("\n"):
		var trimmed: String = line.strip_edges()
		assert_false(trimmed.begins_with("#"),
			"'.cfg' kennt kein '#': %s" % trimmed.substr(0, 40))
	# Die GeoJSON-Quelle wird vom Export-Filter uebersprungen (TextFile),
	# weil `geojson` nicht in Godots Standardliste steht.
	assert_true(text.contains("data/lod2_buildings.geojson"),
		"LoD2-GeoJSON steht im include_filter")
	assert_true(text.contains("[preset.0]"), "Preset-Abschnitt vorhanden")
	assert_true(text.contains("platform=\"Linux\""), "Zielplattform gesetzt")


func test_keine_verwaisten_uid_dateien() -> void:
	# Godot legt neben jede `.gd` eine `.gd.uid`. Bleibt die `.gd` weg, bleibt
	# die `.uid` liegen — im Baum sah das nach drei Dateien aus, die zu
	# nichts gehoeren (Reste von Wegwerf-Skripten). Sie sind nicht nur
	# unnoetig: eine `.uid`, die auf einen nicht existierenden Pfad zeigt,
	# laesst Godot beim Import warnen, und beim naechsten Anlegen einer
	# gleichnamigen Datei bekommt die einen fremden UID.
	var verwaist: Array[String] = []
	var stapel: Array[String] = ["res://"]
	while not stapel.is_empty():
		var pfad: String = stapel.pop_back()
		var dir := DirAccess.open(pfad)
		if dir == null:
			continue
		for d: String in dir.get_directories():
			if d.begins_with(".") or d == "build" or d == "addons":
				continue
			stapel.append(pfad.path_join(d))
		for f: String in dir.get_files():
			if not f.ends_with(".gd.uid"):
				continue
			var quelle: String = pfad.path_join(f.trim_suffix(".uid"))
			if not FileAccess.file_exists(quelle):
				verwaist.append(pfad.path_join(f))
	assert_eq(verwaist.size(), 0,
		"verwaiste .uid-Dateien ohne .gd: %s" % str(verwaist))
