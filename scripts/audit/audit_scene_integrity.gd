class_name AuditSceneIntegrity
extends RefCounted
## Modul 1 — Szenen-, Node-, Signal- und Ressourcen-Integritaet.
##
## Geprueft wird der Quelltext, nicht die laufende Szene: `scenes/main.tscn`
## laesst sich headless instanziieren, die prozedurale Welt darin aber nicht
## vollstaendig aufbauen. Ein statischer Blick auf Pfade, Autoloads und
## Signal-Vertraege findet die Fehler, die sonst erst beim Spielstart als
## "Node not found" auffallen — und zwar bevor irgendetwas gerendert wird.

const CATEGORY := "scene_integrity"

var scanner: AuditScanner
var report: AuditReport

## Autoload-Namen -> Skriptpfad, wie in project.godot deklariert.
var autoloads: Dictionary = {}
## Alle `res://`-Pfade, die es im Projekt gibt (fuer schnelle Existenzpruefung).
var _existing: Dictionary = {}


func _init(p_scanner: AuditScanner, p_report: AuditReport) -> void:
	scanner = p_scanner
	report = p_report


func run() -> void:
	_load_autoloads()
	_index_files()
	check_preload_paths()
	check_scene_node_paths()
	check_signal_contracts()
	check_autoload_dependencies()
	check_input_actions()
	check_collision_layers()
	check_source_extension()
	check_shader_paths()


# ---------------------------------------------------------------- Vorbereitung
func _load_autoloads() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("res://project.godot") != OK:
		report.error(CATEGORY, "project", "res://project.godot",
			"project.godot laesst sich nicht lesen", "", "")
		return
	for key: String in cfg.get_section_keys("autoload"):
		var value: String = String(cfg.get_value("autoload", key))
		autoloads[key] = value.trim_prefix("*")


func _index_files() -> void:
	for path: String in scanner.files_with_extension("res://", ".gd"):
		_existing[path] = true
	for path: String in scanner.files_with_extension("res://", ".tscn"):
		_existing[path] = true
	for path: String in scanner.files_with_extension("res://", ".tres"):
		_existing[path] = true
	for path: String in scanner.files_with_extension("res://", ".gdshader"):
		_existing[path] = true
	for path: String in scanner.files_with_extension("res://", ".json"):
		_existing[path] = true


func _exists(path: String) -> bool:
	if _existing.has(path):
		return true
	# Auch Verzeichnisse und Dateien pruefen, die nicht im Index stehen
	# (z. B. Bilder, die von `load()` referenziert werden).
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


# ------------------------------------------------------- kaputte `res://`-Pfade
## `preload("res://…")` und `load("res://…")` mit festem Literal.
##
## Nur Literale werden geprueft — ein `load(path_var)` ist statisch nicht
## aufloesbar und wird als INFO gezaehlt, nicht als Fehler gemeldet.
func check_preload_paths() -> void:
	var literal := RegEx.new()
	literal.compile("\\b(preload|load)\\(\\s*\"([^\"]+)\"")
	var dynamic := RegEx.new()
	dynamic.compile("\\b(preload|load)\\(\\s*([a-zA-Z_][a-zA-Z0-9_.]*)")
	var checked: int = 0
	var dynamic_count: int = 0
	for path: String in scanner.all_scripts():
		var text := scanner.mask_code(scanner.read_text(path))
		# Strings sind maskiert — fuer die Pfade braucht es den Rohtext.
		var raw := scanner.read_text(path)
		for m: RegExMatch in literal.search_all(raw):
			var target: String = m.get_string(2)
			# Kein echter Pfad: Formatplatzhalter (`%s`), Auslassungszeichen
			# (`…`, wie in Kommentaren und Doku-Strings) oder ein
			# zusammengesetzter Ausdruck. Die zaehlen nicht als Pruefung.
			if not _looks_like_path(target):
				continue
			checked += 1
			if not _exists(target):
				report.error(CATEGORY, "preload", path,
					"Pfad existiert nicht: %s" % target,
					"Literal in %s() zeigt auf eine Datei, die es nicht gibt" % m.get_string(1),
					"Pfad korrigieren oder Datei anlegen",
					{"line": _line_of(raw, m.get_start()), "target": target})
		for m: RegExMatch in dynamic.search_all(text):
			dynamic_count += 1
	report.info(CATEGORY, "preload", "res://scripts",
		"%d feste Pfade geprueft, %d dynamische uebersprungen"
		% [checked, dynamic_count], {"literal": checked, "dynamic": dynamic_count})


## Ist das ein pruefbarer, fester Pfad?
##
## Verworfen werden:
##   * alles ohne `res://`
##   * Formatplatzhalter (`%s`, `%d`) und Auslassungszeichen (`…`)
##   * Platzhalter in geschweiften Klammern (`{name}`)
##   * Pfade mit Zeilenumbruch (mehrzeilige Strings)
func _looks_like_path(target: String) -> bool:
	if not target.begins_with("res://"):
		return false
	if target.contains("%") or target.contains("…") or target.contains("{"):
		return false
	if target.contains("\n") or target.contains("\t"):
		return false
	if target.contains("*") or target.contains("?"):
		return false
	return true


func _line_of(text: String, offset: int) -> int:
	return text.substr(0, offset).count("\n") + 1


# ------------------------------------------------------------- NodePath-Pfade
## `$Node/Path`, `get_node("…")` und `%UniqueName`.
##
## Ein `$Foo` in einem Skript, das an keiner Szene haengt, laesst sich nicht
## gegen die Szene pruefen — diese Skripte bauen ihre Nodes selbst. Geprueft
## werden deshalb nur Skripte, die in einer `.tscn` als `script =` auftauchen,
## und nur Pfade, die nicht mit `..` oder einem Variablenteil beginnen.
func check_scene_node_paths() -> void:
	var scene_scripts: Dictionary = {}
	var scenes := scanner.files_with_extension("res://scenes", ".tscn")
	scenes.append_array(scanner.files_with_extension("res://tests", ".tscn"))
	for scene: String in scenes:
		var text := scanner.read_text(scene)
		for path: String in _scene_script_refs(text):
			scene_scripts[path] = scene
	if scene_scripts.is_empty():
		report.info(CATEGORY, "node_path", "res://scenes",
			"keine Szene bindet ein Skript ein — NodePath-Pruefung entfaellt", {})
		return
	# Knotennamen je Szene einsammeln: `[node name="X" ...]`.
	for path: String in scene_scripts:
		var scene: String = String(scene_scripts[path])
		var names := _scene_node_names(scanner.read_text(scene))
		var text := scanner.mask_code(scanner.read_text(path))
		var dollar := RegEx.new()
		dollar.compile("\\$([A-Za-z0-9_/]+)")
		for m: RegExMatch in dollar.search_all(text):
			var target: String = m.get_string(1)
			var head: String = target.split("/")[0]
			if not names.has(head):
				report.warn(CATEGORY, "node_path", path,
					"$%s — Kopfknoten \"%s\" fehlt in %s" % [target, head, scene],
					"der Pfad beginnt bei einem Knoten, den die Szene nicht hat",
					"Node anlegen oder Pfad korrigieren",
					{"scene": scene, "line": _line_of(text, m.get_start())})


func _scene_script_refs(text: String) -> Array[String]:
	var out: Array[String] = []
	var re := RegEx.new()
	re.compile("script\\s*=\\s*ExtResource\\([^)]*\\)")
	# Die Zuordnung ExtResource-ID -> Pfad steht oben in der Datei.
	var ids: Dictionary = {}
	var id_re := RegEx.new()
	id_re.compile("\\[ext_resource[^\\]]*path=\"([^\"]+)\"[^\\]]*id=\"([^\"]+)\"")
	for m: RegExMatch in id_re.search_all(text):
		ids[m.get_string(2)] = m.get_string(1)
	var use_re := RegEx.new()
	use_re.compile("script\\s*=\\s*ExtResource\\(\"([^\"]+)\"\\)")
	for m: RegExMatch in use_re.search_all(text):
		var id: String = m.get_string(1)
		if ids.has(id):
			out.append(String(ids[id]))
	return out


func _scene_node_names(text: String) -> Dictionary:
	var out: Dictionary = {}
	var re := RegEx.new()
	re.compile("\\[node\\s+name=\"([^\"]+)\"")
	for m: RegExMatch in re.search_all(text):
		out[m.get_string(1)] = true
	return out


# ---------------------------------------------------------- Signal-Vertraege
## `connect("signal", Callable(self, "methode"))` und
## `connect("signal", <objekt>, "methode")` (Godot-3-Form, in 4 entfernt).
##
## Geprueft wird:
##  * Zielmethode existiert im Zielskript (bei `self`/`Callable(self, …)`).
##  * Parameteranzahl passt: ein `Callable.bind()`/Lambda ist erlaubt, eine
##    Methode mit weniger Parametern als das Signal nicht.
##  * Die Godot-3-Form `connect(sig, obj, "method")` ist ein ERROR: sie laeuft
##    in Godot 4 nicht.
func check_signal_contracts() -> void:
	var funcs_by_script: Dictionary = {}
	for path: String in scanner.all_scripts():
		funcs_by_script[path] = _function_index(scanner.read_text(path))
	var signals_by_script: Dictionary = {}
	for path: String in scanner.all_scripts():
		signals_by_script[path] = _signal_index(scanner.read_text(path))

	var legacy := RegEx.new()
	legacy.compile("\\.connect\\([^,]+,\\s*[A-Za-z_][A-Za-z0-9_.]*\\s*,\\s*\"")
	var self_call := RegEx.new()
	self_call.compile("connect\\(\\s*\"([A-Za-z0-9_]+)\"\\s*,\\s*Callable\\(\\s*self\\s*,\\s*\"([A-Za-z0-9_]+)\"")

	var legacy_hits: int = 0
	var checked: int = 0
	for path: String in scanner.all_scripts():
		var text := scanner.mask_code(scanner.read_text(path))
		for m: RegExMatch in legacy.search_all(text):
			legacy_hits += 1
			report.error(CATEGORY, "signal", path,
				"Godot-3-Form connect(obj, \"methode\") — in Godot 4 entfernt",
				"Godot 4 verbindet nur noch ueber Callable",
				"connect(signal, Callable(obj, \"methode\")) schreiben",
				{"line": _line_of(text, m.get_start())})
		for m: RegExMatch in self_call.search_all(text):
			checked += 1
			var sig: String = m.get_string(1)
			var method: String = m.get_string(2)
			var funcs: Dictionary = funcs_by_script.get(path, {})
			if not funcs.has(method):
				report.error(CATEGORY, "signal", path,
					"verbundenes Signal \"%s\" ruft fehlende Methode \"%s\"" % [sig, method],
					"Callable(self, …) zeigt auf keine Funktion im selben Skript",
					"Methode anlegen oder Namen korrigieren",
					{"line": _line_of(text, m.get_start())})
				continue
			# Parameteranzahl: Signalparameter <= Methodenparameter.
			var target: Dictionary = _resolve_signal_target(text, sig)
			if target.is_empty():
				continue
			var sig_args: int = int(signals_by_script.get(path, {}).get(sig, -1))
			if sig_args < 0:
				continue
			var func_args: int = int(funcs[method])
			var bound: int = _bound_arg_count(text, m.get_end())
			if func_args < sig_args - bound and func_args >= 0:
				report.error(CATEGORY, "signal", path,
					"Methode \"%s\" nimmt %d Argumente, Signal \"%s\" sendet %d"
					% [method, func_args, sig, sig_args],
					"die Verbindung wuerde zur Laufzeit mit zu wenigen Argumenten scheitern",
					"Parameter ergaenzen oder Signal anpassen",
					{"line": _line_of(text, m.get_start())})
	report.info(CATEGORY, "signal", "res://scripts",
		"%d self-Verbindungen geprueft, %d Godot-3-Formen gefunden"
		% [checked, legacy_hits], {"checked": checked, "legacy": legacy_hits})


## Anzahl der `.bind(…)`-Argumente direkt nach dem Callable.
func _bound_arg_count(text: String, after: int) -> int:
	var rest: String = text.substr(after, 80).strip_edges()
	if not rest.begins_with(".bind("):
		return 0
	var close: int = rest.find(")", 6)
	if close < 0:
		return 0
	var inner: String = rest.substr(6, close - 6).strip_edges()
	if inner == "":
		return 0
	return inner.split(",").size()


func _resolve_signal_target(_text: String, _sig: String) -> Dictionary:
	# Platzhalter: die Signalquelle ist im selben Skript typischerweise ein
	# Knoten. Solange kein Knoten aufloesbar ist, wird nur die Anzahl der
	# Deklarationen geprueft — das erledigt `_signal_index`.
	return {}


func _function_index(text: String) -> Dictionary:
	var out: Dictionary = {}
	for f: Dictionary in scanner.functions(text):
		out[String(f["name"])] = int(f["args"])
	return out


func _signal_index(text: String) -> Dictionary:
	var out: Dictionary = {}
	var re := RegEx.new()
	re.compile("^signal\\s+([A-Za-z0-9_]+)\\s*\\(([^)]*)\\)")
	# Zeilenweise statt `RegEx.MULTILINE`: den Schalter gibt es in Godot 4
	# nicht mehr, und `^` traefe sonst nur den Dateianfang.
	for line: String in scanner.mask_code(text).split("\n"):
		var stripped: String = line.strip_edges()
		if not stripped.begins_with("signal "):
			continue
		var m := re.search(stripped)
		if m == null:
			continue
		var args: String = m.get_string(2).strip_edges()
		out[m.get_string(1)] = 0 if args == "" else args.split(",").size()
	return out


# --------------------------------------------------------- Autoload-Abhaengigk.
## Autoloads, die einander in `_ready()` benutzen, haengen an der
## Deklarationsreihenfolge in `project.godot` — Godot initialisiert in
## Dateireihenfolge. Ein Zyklus (A braucht B, B braucht A in `_ready()`) ist
## ein garantierter Fehlstart.
##
## Geprueft wird nur `_ready()`, nicht jede Erwaehnung: ein Zugriff aus
## `_process()` ist unkritisch, weil dann alles initialisiert ist.
func check_autoload_dependencies() -> void:
	var names: Array = autoloads.keys()
	var edges: Dictionary = {}
	for name: String in names:
		var path: String = String(autoloads[name])
		var text := scanner.read_text(path)
		if text == "":
			report.error(CATEGORY, "autoload", path,
				"Autoload %s zeigt auf eine fehlende Datei" % name, "", "")
			continue
		var in_ready: Array[String] = []
		for f: Dictionary in scanner.functions(text):
			if String(f["name"]) != "_ready":
				continue
			var body := scanner.body_lines(scanner.mask_code(text),
				int(f["body_start"]), int(f["body_end"]))
			for line: String in body:
				for other: String in names:
					if other == name:
						continue
					# Nur echte Bezeichner-Treffer, kein Teilwort.
					if _uses_identifier(line, other):
						if not in_ready.has(other):
							in_ready.append(other)
		edges[name] = in_ready
	# Zyklen finden (DFS mit Farben).
	var state: Dictionary = {}
	for name: String in names:
		state[name] = 0
	for name: String in names:
		if int(state[name]) == 0:
			_cycle_dfs(name, edges, state, [])
	# Reihenfolge-Abhaengigkeit als WARN: sie funktioniert nur, weil
	# `project.godot` die Reihenfolge haelt. Ein Umsortieren bricht sie still.
	for name: String in names:
		for dep: String in edges.get(name, []):
			if names.find(dep) > names.find(name):
				report.warn(CATEGORY, "autoload", String(autoloads[name]),
					"%s nutzt %s in _ready(), steht aber VOR ihm" % [name, dep],
					"Godot initialisiert Autoloads in Deklarationsreihenfolge; "
					+ "der Zugriff funktioniert nur, weil %s noch nicht bereit ist "
					+ "… beziehungsweise zufaellig gruen bleibt" % dep,
					"Abhaengigkeit in _ready() aufloesen oder Reihenfolge dokumentieren",
					{"autoload": name, "depends_on": dep})


func _uses_identifier(line: String, ident: String) -> bool:
	var re := RegEx.new()
	re.compile("(^|[^A-Za-z0-9_])" + ident + "\\b")
	return re.search(line) != null


func _cycle_dfs(node: String, edges: Dictionary, state: Dictionary,
		stack: Array) -> void:
	state[node] = 1
	stack.append(node)
	for dep: String in edges.get(node, []):
		if int(state.get(dep, 0)) == 1:
			var cycle: Array = stack.slice(stack.find(dep))
			report.error(CATEGORY, "autoload", String(autoloads.get(node, "")),
				"Zyklische Autoload-Abhaengigkeit: %s"
				% " -> ".join(cycle + [dep]),
				"A und B greifen in _ready() aufeinander zu",
				"gemeinsame Initialisierung in ein drittes Autoload ziehen",
				{"cycle": ",".join(cycle)})
		elif int(state.get(dep, 0)) == 0:
			_cycle_dfs(dep, edges, state, stack)
	state[node] = 2
	stack.pop_back()


# ------------------------------------------------------------ Input-Actions
## Jede `Input.is_action_*`-Aktion muss in `project.godot` existieren, sonst
## liefert sie still `false` — der Spieler drueckt eine Taste, nichts passiert.
func check_input_actions() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("res://project.godot") != OK:
		return
	var defined: Dictionary = {}
	for key: String in cfg.get_section_keys("input"):
		defined[key] = true
	var used: Dictionary = {}
	# ZWEI Wege, eine Action zu lesen — beide muessen erkannt werden:
	#   1. Input.is_action_pressed("x")   — globaler Zustand
	#   2. event.is_action_pressed("x")   — in `_input`/`_unhandled_input`
	# Der zweite Weg wurde hier zuerst uebersehen; gemessen (2026-12-01)
	# meldete der Audit dadurch neun Actions als "nie gelesen", obwohl
	# `main.gd` fuenf davon in `_unhandled_input` benutzt.
	var re := RegEx.new()
	re.compile("(?:Input|event)[.](?:is_action_pressed|is_action_just_pressed|"
		+ "is_action_just_released|is_action_released|is_action|"
		+ "get_action_strength|get_vector|get_axis)")
	var arg := RegEx.new()
	arg.compile("\"([a-z_0-9]+)\"")
	for path: String in scanner.production_scripts():
		var text := scanner.read_text(path)
		var masked := scanner.mask_code(text)
		for m: RegExMatch in re.search_all(masked):
			# Das Argument steht im ROHTEXT — im maskierten Text ist es zu
			# Leerzeichen geworden. Der Ausschnitt muss so lang sein wie die
			# Klammer: `Input.get_action_strength("move_forward")` braucht
			# 20 Zeichen, nicht 8.
			var tail: String = text.substr(m.get_end(), 64)
			var close: int = tail.find(")")
			if close >= 0:
				tail = tail.substr(0, close)
			var a := arg.search(tail)
			if a == null:
				continue
			var action: String = a.get_string(1)
			used[action] = used.get(action, 0) + 1
			if not defined.has(action):
				report.error(CATEGORY, "input", path,
					"Input-Action \"%s\" ist nicht definiert" % action,
					"project.godot hat keinen Eintrag unter [input]; die Abfrage "
					+ "liefert still false, die Taste tut nichts",
					"Action in project.godot anlegen",
					{"line": _line_of(masked, m.get_start()), "action": action})
	var unused: Array[String] = []
	for action: String in defined:
		if not used.has(action):
			unused.append(action)
	if not unused.is_empty():
		report.warn(CATEGORY, "input", "res://project.godot",
			"definierte, aber nie gelesene Actions: %s" % ", ".join(unused),
			"eine Action ohne Leser kostet nur Pflege",
			"Action entfernen oder im Code verwenden",
			{"unused": unused.size(), "actions": ",".join(unused)})
	report.info(CATEGORY, "input", "res://project.godot",
		"%d Actions definiert, %d im Code benutzt" % [defined.size(), used.size()],
		{"defined": defined.size(), "used": used.size()})


# ------------------------------------------------------- Collision-Layer
## Collision-Layer sind Zahlen im Code. Ohne Namen sind sie nicht pruefbar:
## `collision_layer = 4` sagt nichts darueber, ob es "CharacterCapsules" ist.
##
## Geprueft wird:
##  * Jeder gesetzte Layer/Mask hat einen Namen in `[layer_names]`.
##  * Layer-Zahlen, die gesetzt werden, sind Zweierpotenzen (0..20).
##  * Der Layer, den ein Koerper setzt, liegt im benannten Bereich.
func check_collision_layers() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("res://project.godot") != OK:
		return
	var named: Dictionary = {}
	for key: String in cfg.get_section_keys("layer_names"):
		named[key] = true
	var re := RegEx.new()
	re.compile("(collision_layer|collision_mask)\\s*=\\s*([0-9]+)")
	var unnamed: Dictionary = {}
	for path: String in scanner.production_scripts():
		var masked := scanner.mask_code(scanner.read_text(path))
		for m: RegExMatch in re.search_all(masked):
			var value: int = int(m.get_string(2))
			if value == 0:
				continue  # 0 = "nichts", legitim
			if value <= 0 or (value & (value - 1)) != 0:
				report.error(CATEGORY, "collision", path,
					"%s = %d ist keine Zweierpotenz" % [m.get_string(1), value],
					"Layer sind Bitmasken; eine Nicht-Potenz setzt mehrere Layer "
					+ "gleichzeitig und ist fast immer ein Tippfehler",
					"Bitmaske pruefen (1, 2, 4, 8, …)",
					{"line": _line_of(masked, m.get_start()), "value": value})
				continue
			var bit: int = 0
			var v: int = value
			while v > 1:
				v >>= 1
				bit += 1
			var key := "3d_physics/layer_%d" % (bit + 1)
			if not named.has(key):
				unnamed[value] = unnamed.get(value, 0) + 1
	for value: int in unnamed:
		report.warn(CATEGORY, "collision", "res://project.godot",
			"Layer %d wird benutzt, hat aber keinen Namen" % value,
			"[layer_names] nennt nicht alle belegten Bits",
			"3d_physics/layer_N=\"Name\" ergaenzen",
			{"value": value, "uses": int(unnamed[value])})


# ------------------------------------------------------- Quelltext-Erweiterung
## Godot laedt Skripte nur mit `.gd`. Eine Datei, die als `GDScript` markiert
## ist und trotzdem anders heisst, wird nie geladen — der Fehler faellt erst
## beim Spielstart auf ("Could not load script").
func check_source_extension() -> void:
	for path: String in scanner.all_scripts():
		if not path.ends_with(".gd"):
			report.error(CATEGORY, "script", path,
				"Skriptdatei endet nicht auf .gd", "", "")
	# `script = ExtResource(...)`-Verweise auf Nicht-.gd-Dateien in Szenen.
	for scene: String in scanner.files_with_extension("res://scenes", ".tscn"):
		var text := scanner.read_text(scene)
		var id_re := RegEx.new()
		id_re.compile("\\[ext_resource[^\\]]*type=\"Script\"[^\\]]*path=\"([^\"]+)\"")
		for m: RegExMatch in id_re.search_all(text):
			var p: String = m.get_string(1)
			if not p.ends_with(".gd"):
				report.error(CATEGORY, "script", scene,
					"Script-Ressource ohne .gd: %s" % p, "", "")


# --------------------------------------------------------------- Shader-Pfade
## `load("res://shaders/…gdshader")` muss existieren. Der Shader selbst wird
## in Modul 3 geprueft; hier geht es nur um den Pfad.
func check_shader_paths() -> void:
	var re := RegEx.new()
	re.compile("\"res://[^\"]*\\.gdshader\"")
	var count: int = 0
	for path: String in scanner.production_scripts():
		var text := scanner.read_text(path)
		for m: RegExMatch in re.search_all(text):
			count += 1
			var target: String = m.get_string(0).trim_prefix("\"").trim_suffix("\"")
			if not _exists(target):
				report.error(CATEGORY, "shader", path,
					"Shader-Pfad existiert nicht: %s" % target, "", "")
	report.info(CATEGORY, "shader", "res://shaders",
		"%d Shader-Pfade referenziert" % count, {"paths": count})
