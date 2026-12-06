class_name AuditCodeAndPerf
extends RefCounted
## Modul 6 — Code-Hygiene, Hot-Loops und Performance-Invarianten.
##
## Zwei Ebenen, klar getrennt:
##  * STATISCH — Muster im Quelltext, die in `_process`/`_physics_process`
##    teuer sind: `get_node`, `find_child`, `load`, `instantiate`, `print`.
##    Sie sind im Einzelfall billig und in einer Schleife toedlich.
##  * LAUFZEIT — echte Messungen: wie lange baut die Welt, wie viele Nodes
##    entstehen, was sagt `Performance.get_monitor()`. Ohne GPU sind nur die
##    CPU- und Objektzaehler aussagekraeftig; `RENDER_TOTAL_DRAW_CALLS` bleibt
##    im Dummy-Renderer 0 und wird deshalb NICHT bewertet.

const CATEGORY := "code_and_perf"

## Ab dieser Zeilenzahl gilt ein Skript als Monolith. 500 ist die Grenze, ab
## der man beim Suchen mehr Zeit mit Scrollen als mit Lesen verbringt.
const MONOLITH_LINES := 500

## Aufrufe, die in einem Hot-Loop nichts zu suchen haben.
## Schluessel = Muster, Wert = Begruendung.
const HOT_PATTERNS: Dictionary = {
	"get_node(": "BaumSuche pro Frame statt einmal in _ready()",
	"find_child(": "rekursive Suche ueber alle Kinder pro Frame",
	"find_children(": "rekursive Suche ueber alle Kinder pro Frame",
	"get_tree().get_nodes_in_group(": "alle Gruppenmitglieder pro Frame einsammeln",
	# `load(`/`preload(` nur als FUNKTIONSAUFRUF. `GameState.reload()` enthaelt
	# die Zeichenfolge "load(" ebenfalls — im ersten Lauf meldete der Audit
	# dadurch einen ERROR fuer eine Methode, die nichts laedt.
	"load(": "Ressource pro Frame von der Platte",
	"preload(": "Ressource pro Frame von der Platte",
	"instantiate(": "Node pro Frame erzeugen (kein Pooling)",
	"print(": "Ausgabe pro Frame — im Release ein Bremsklotz",
}

## Hot-Loop-Funktionen, in denen die Muster geprueft werden.
const HOT_FUNCS: Array[String] = ["_process", "_physics_process", "_draw",
	"_integrate_forces"]

var scanner: AuditScanner
var report: AuditReport


func _init(p_scanner: AuditScanner, p_report: AuditReport) -> void:
	scanner = p_scanner
	report = p_report


func run() -> void:
	check_hot_loops()
	check_script_sizes()
	check_unused_signals()
	check_class_name_and_types()
	check_print_in_production()
	measure_runtime()


## Steht `pattern` (z. B. "load(") als eigenstaendiger Funktionsaufruf in der
## Zeile, ohne Bezeichner davor? `load(...)` ja, `GameState.reload(...)` nein.
func _is_bare_call(line: String, pattern: String) -> bool:
	var idx: int = line.find(pattern)
	while idx != -1:
		if idx == 0:
			return true
		var before: String = line[idx - 1]
		if before == ".":
			# `ResourceLoader.load()` laedt wirklich eine Ressource — das ist
			# derselbe Fall wie `load()`. `GameState.reload()` dagegen nicht:
			# dort ist der Bezeichner vor dem Punkt Teil des Namens.
			var is_loader: bool = line.substr(0, idx).ends_with("ResourceLoader.")
			if is_loader:
				return true
			idx = line.find(pattern, idx + 1)
			continue
		# Ein Bezeichnerzeichen davor heisst: Teil eines anderen Namens.
		if before.is_valid_identifier():
			idx = line.find(pattern, idx + 1)
			continue
		return true
	return false


# --------------------------------------------------------------- Hot-Loops
## Sucht teure Muster im Rumpf von `_process`/`_physics_process`.
##
## Bewusst nur im Rumpf, nicht in der ganzen Datei: `get_node` in `_ready()`
## ist voellig richtig. Und bewusst mit Zeilenangabe, damit man den Fund
## beurteilen kann statt ihn zu glauben.
func check_hot_loops() -> void:
	var total_hits: int = 0
	var files_hit: int = 0
	for path: String in scanner.production_scripts():
		if path.begins_with("res://scripts/audit/"):
			continue
		var raw := scanner.read_text(path)
		var masked := scanner.mask_code(raw)
		var lines := masked.split("\n")
		var raw_lines := raw.split("\n")
		var found: Array[Dictionary] = []
		for f: Dictionary in scanner.functions(raw):
			var fname: String = String(f["name"])
			if not fname in HOT_FUNCS:
				continue
			var from_line: int = int(f["body_start"])
			var to_line: int = int(f["body_end"])
			for i in range(from_line - 1, mini(to_line, raw_lines.size())):
				var line_raw: String = raw_lines[i]
				var line_masked: String = lines[i] if i < lines.size() else ""
				for pattern: String in HOT_PATTERNS:
					# Im maskierten Text suchen (Kommentare/Strings raus),
					# aber im Rohtext zaehlen, ob es ein echtes Vorkommen ist.
					if not line_masked.contains(pattern):
						continue
					# `load(`/`preload(` muessen als eigenstaendiger Aufruf
					# beginnen. `GameState.reload()` und `ResourceLoader.load()`
					# sind Methodenaufrufe — bei `ResourceLoader.load()` waere
					# der Befund berechtigt, bei `reload()` nicht.
					if pattern in ["load(", "preload("] and not _is_bare_call(
							line_masked, pattern):
						continue
					found.append({
						"line": i + 1,
						"func": fname,
						"pattern": pattern,
						"why": String(HOT_PATTERNS[pattern]),
						"text": line_raw.strip_edges().left(70),
					})
		if found.is_empty():
			continue
		files_hit += 1
		total_hits += found.size()
		var sample: Array[String] = []
		for h: Dictionary in found.slice(0, 4):
			sample.append("%s():%d %s" % [String(h["func"]), int(h["line"]),
				String(h["pattern"])])
		# `print` in einem Hot-Loop ist ein WARN, alles andere ein ERROR:
		# eine BaumSuche pro Frame kann das Spiel auf 20 fps druecken, ein
		# print kostet "nur" Zeit und Log-Volumen.
		var nur_print: bool = true
		for h: Dictionary in found:
			if String(h["pattern"]) != "print(":
				nur_print = false
		var msg := "%d teure Aufrufe in Hot-Loops: %s" % [found.size(),
			", ".join(sample)]
		if nur_print:
			report.warn(CATEGORY, "hot_loop", path, msg,
				"print() in _process schreibt jeden Frame in den Log",
				"Debug-Ausgabe hinter eine Bedingung oder in eine eigene "
				+ "Debug-Konstante legen",
				{"hits": found.size()})
		else:
			report.error(CATEGORY, "hot_loop", path, msg,
				"in %s() laeuft das jeden Frame" % String(found[0]["func"]),
				"Aufruf einmal in _ready() cachen oder eine Referenz halten",
				{"hits": found.size()})
	report.info(CATEGORY, "hot_loop", "res://scripts",
		"%d Dateien mit teuren Aufrufen in Hot-Loops, %d Treffer gesamt"
		% [files_hit, total_hits], {"files": files_hit, "hits": total_hits})


# ------------------------------------------------------------ Skriptgroessen
func check_script_sizes() -> void:
	var too_big: Array[Dictionary] = []
	var total_lines: int = 0
	for path: String in scanner.production_scripts():
		# Das Audit-Verzeichnis zaehlt nicht mit: seine Dateien sind Werkzeug,
		# nicht Spiel. Sie hier zu melden ist ein Selbstbezug, der die echten
		# Monolithen in der Liste nach hinten schiebt.
		if path.begins_with("res://scripts/audit/"):
			continue
		var n: int = scanner.read_lines(path).size()
		total_lines += n
		if n > MONOLITH_LINES:
			too_big.append({"path": path, "lines": n})
	too_big.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["lines"]) > int(b["lines"]))
	# EIN Befund statt 16: sechzehn gleichlautende Warnungen sind kein Bericht,
	# sie sind eine Wand. Der Bericht ist zum Lesen da; was man ohnehin nicht
	# an einem Nachmittag zerlegt, gehoert in eine Liste im Befund.
	if not too_big.is_empty():
		var names: Array[String] = []
		for entry: Dictionary in too_big:
			names.append("%s (%d)" % [String(entry["path"]).get_file(),
				int(entry["lines"])])
		report.warn(CATEGORY, "size", "res://scripts",
			"%d Skripte ueber %d Zeilen: %s"
			% [too_big.size(), MONOLITH_LINES, ", ".join(names)],
			"ein Skript dieser Groesse laesst sich nicht mehr ueberblicken; "
			+ "Aenderungen treffen leicht das Falsche. Groesstes: %s"
			% String(too_big[0]["path"]),
			"in Teilaufgaben zerlegen (Build, Geometrie, Daten); die kleineren "
			+ "(500-600 Zeilen) zuerst, die grossen brauchen ein eigenes Konzept",
			{"count": too_big.size(), "max_lines": int(too_big[0]["lines"])})
	report.info(CATEGORY, "size", "res://scripts",
		"%d Skripte, %d Zeilen gesamt, %d ueber %d Zeilen"
		% [scanner.production_scripts().size(), total_lines,
			too_big.size(), MONOLITH_LINES],
		{"scripts": scanner.production_scripts().size(), "lines": total_lines})


# --------------------------------------------------------------- tote Signale
## Ein deklariertes Signal, das nie `emit`tet wird, ist eine Schnittstelle, die
## es nicht gibt. Ein `await` darauf haengt fuer immer.
func check_unused_signals() -> void:
	var dead: Array[Dictionary] = []
	var total: int = 0
	for path: String in scanner.production_scripts():
		if path.begins_with("res://scripts/audit/"):
			continue
		var raw := scanner.read_text(path)
		var masked := scanner.mask_code(raw)
		var decl := RegEx.new()
		decl.compile("^signal\\s+([A-Za-z0-9_]+)")
		for line: String in masked.split("\n"):
			var s: String = line.strip_edges()
			if not s.begins_with("signal "):
				continue
			var m := decl.search(s)
			if m == null:
				continue
			total += 1
			var name: String = m.get_string(1)
			# Wird es irgendwo im Projekt emittiert?
			var emitter := name + ".emit("
			var found_emit: bool = false
			for other: String in scanner.production_scripts():
				if scanner.read_text(other).contains(emitter):
					found_emit = true
					break
			if not found_emit:
				dead.append({"path": path, "signal": name})
	for d: Dictionary in dead:
		report.warn(CATEGORY, "signal", String(d["path"]),
			"Signal \"%s\" wird nirgends emittiert" % String(d["signal"]),
			"die Deklaration verspricht einen Ereignisstrom, den es nicht gibt; "
			+ "ein `await` darauf haengt fuer immer",
			"Signal entfernen oder emit ergaenzen",
			{"signal": String(d["signal"])})
	report.info(CATEGORY, "signal", "res://scripts",
		"%d Signale deklariert, %d ohne emit" % [total, dead.size()],
		{"signals": total, "dead": dead.size()})


# ------------------------------------------------- class_name und Typen
## Skripte, die als Typ benutzt werden (`const X := MeinTyp.new()`), brauchen
## `class_name`. Und kritische Schnittstellen sollten typisiert sein:
## eine Funktion ohne Rueckgabetyp ist eine Stelle, an der `null` entkommt.
func check_class_name_and_types() -> void:
	var no_class: Array[String] = []
	var untyped: Array[Dictionary] = []
	for path: String in scanner.production_scripts():
		var raw := scanner.read_text(path)
		var masked := scanner.mask_code(raw)
		# class_name-Erkennung
		if not masked.contains("class_name "):
			# Nur melden, wenn der Dateiname auf eine Klasse hindeutet, die
			# anderswo mit `ClassName.new()` benutzt wird.
			var base: String = path.get_file().get_basename()
			var pascal: String = _to_pascal(base)
			var used := false
			for other: String in scanner.production_scripts():
				if other == path:
					continue
				if scanner.read_text(other).contains(pascal + ".new("):
					used = true
					break
			if used:
				no_class.append(path)
		# Unypisierte Funktionen in kritischen Dateien
		if path.contains("/world/") or path.contains("/game/") or path.contains("/actors/"):
			for f: Dictionary in scanner.functions(raw):
				var fname: String = String(f["name"])
				if fname.begins_with("_"):
					continue
				var line: String = scanner.read_lines(path)[int(f["line"]) - 1]
				if not line.contains("->"):
					untyped.append({"path": path, "func": fname,
						"line": int(f["line"])})
	for p: String in no_class:
		report.error(CATEGORY, "class_name", p,
			"wird als Typ benutzt (…new()), hat aber kein class_name",
			"ohne class_name ist der Typ im Projekt nicht bekannt und die "
			+ "Nutzung scheitert beim ersten Lauf",
			"class_name ergaenzen ins Skript")
	if untyped.size() > 0:
		var sample: Array[String] = []
		for u: Dictionary in untyped.slice(0, 6):
			sample.append("%s:%s" % [String(u["path"]).get_file(), String(u["func"])])
		report.info(CATEGORY, "types", "res://scripts",
			"%d oeffentliche Funktionen ohne Rueckgabetyp: %s%s"
			% [untyped.size(), ", ".join(sample),
				" …" if untyped.size() > 6 else ""],
			{"untyped": untyped.size()})
	else:
		report.info(CATEGORY, "types", "res://scripts",
			"alle oeffentlichen Funktionen in world/game/actors haben Rueckgabetypen",
			{})


func _to_pascal(snake: String) -> String:
	var out := ""
	for part: String in snake.split("_"):
		if part == "":
			continue
		out += part.substr(0, 1).to_upper() + part.substr(1)
	return out


# ---------------------------------------------------- print in Produktion
## `print` ausserhalb von Debug-Schaltern kostet im Release Zeit und macht den
## Log unlesbar. Gezaehlt wird pro Datei, ohne Hot-Loop-Bezug.
func check_print_in_production() -> void:
	var by_file: Dictionary = {}
	var total: int = 0
	for path: String in scanner.production_scripts():
		if path.begins_with("res://scripts/audit/"):
			continue
		var masked := scanner.mask_code(scanner.read_text(path))
		var n: int = 0
		for line: String in masked.split("\n"):
			if line.strip_edges().begins_with("print("):
				n += 1
		if n > 0:
			total += n
			by_file[path] = n
	# Schwelle: eine Handvoll ist normal (Startmeldungen), ab 10 wird es Log-Spam.
	var loud: Array[Dictionary] = []
	for path: String in by_file:
		if int(by_file[path]) >= 10:
			loud.append({"path": path, "count": int(by_file[path])})
	loud.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["count"]) > int(b["count"]))
	for entry: Dictionary in loud:
		report.warn(CATEGORY, "print", String(entry["path"]),
			"%d print-Aufrufe" % int(entry["count"]),
			"jede Ausgabe landet im Release-Log; bei 60 fps summiert sich das",
			"hinter eine Debug-Konstante legen oder entfernen",
			{"count": int(entry["count"])})
	report.info(CATEGORY, "print", "res://scripts",
		"%d print-Aufrufe in %d Dateien" % [total, by_file.size()],
		{"total": total, "files": by_file.size()})


# ------------------------------------------------------------- Laufzeit
## Echte Messungen. Was hier zaehlt:
##  * Bauzeit der Weltgeneratoren — ein Ausreisser heisst Ladezeit.
##  * Objekt- und Node-Zaehler — muessen nach dem Abbau zurueckgehen, sonst
##    leckt jeder Chunk.
##
## NICHT bewertet wird `RENDER_TOTAL_DRAW_CALLS`: der `dummy`-Renderer meldet
## immer 0. Eine Zahl, die im Test Aufschluss gibt, aber in dieser Umgebung
## konstant 0 ist, waere ein Fehlalarm-Generator.
func _street_count(wb: Node) -> int:
	var result: Variant = wb.call("streets")
	return (result as Array).size() if result is Array else 0


func measure_runtime() -> void:
	var monitors: Dictionary = {
		"OBJECT_COUNT": Performance.get_monitor(Performance.OBJECT_COUNT),
		"OBJECT_NODE_COUNT": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"OBJECT_RESOURCE_COUNT": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"MEMORY_STATIC": Performance.get_monitor(Performance.MEMORY_STATIC),
	}
	report.info(CATEGORY, "runtime", "res://",
		"Objekte %d, Nodes %d, Ressourcen %d, Speicher %.1f MB"
		% [int(monitors["OBJECT_COUNT"]), int(monitors["OBJECT_NODE_COUNT"]),
			int(monitors["OBJECT_RESOURCE_COUNT"]),
			float(monitors["MEMORY_STATIC"]) / 1048576.0], monitors)

	# Weltgenerator: Bauzeit und Nodezahl einer Kachel.
	# ACHTUNG: `load()` liefert das GDScript-Objekt, nicht eine Instanz.
	# `script.call("methode")` findet dort nichts und liefert null — der
	# Fehler faellt nicht auf, weil das Ergebnis nur in einer Rechnung landet.
	var script: GDScript = load("res://scripts/world/world_builder.gd")
	if script == null:
		report.error(CATEGORY, "runtime", "res://scripts/world/world_builder.gd",
			"Weltgenerator laedt nicht", "", "")
		return
	var wb: Node = script.new()
	if wb == null:
		report.error(CATEGORY, "runtime", "res://scripts/world/world_builder.gd",
			"Weltgenerator laesst sich nicht instanziieren", "", "")
		return

	# KALTSTART getrennt messen. `streets()` baut beim ersten Zugriff das
	# komplette Strassengitter (766 Street-Objekte); das ist ein einmaliger
	# Preis und darf nicht als "Abfrage zu langsam" gemeldet werden. Genau
	# diese Vermischung machte den ersten Bericht wertlos: er meldete 10 ms
	# fuer 4 Abfragen, davon waren ~9 ms einmaliger Gitteraufbau.
	var before_objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var t0: int = Time.get_ticks_usec()
	var chunk_size: float = float(wb.call("get_chunk_size"))
	var cold_usec: int = Time.get_ticks_usec() - t0
	var built: int = int(Performance.get_monitor(Performance.OBJECT_COUNT)) - before_objects

	t0 = Time.get_ticks_usec()
	float(wb.call("ground_height", 0.0, 0.0))
	var grid_usec: int = Time.get_ticks_usec() - t0
	report.info(CATEGORY, "runtime", "res://scripts/world/world_builder.gd",
		"Kaltstart: chunk %d m, get_chunk_size %.3f ms, Gitteraufbau %.1f ms (%d Objekte)"
		% [int(chunk_size), cold_usec / 1000.0, grid_usec / 1000.0, built],
		{"chunk": chunk_size, "grid_usec": grid_usec, "objects": built})

	# WARM: der Preis, den das Spiel pro Abfrage zahlt.
	var probes: Array[Vector3] = [Vector3(0, 0, 0), Vector3(-279, 0, 79),
		Vector3(1000, 0, -500), Vector3(-5000, 0, 3000)]
	var samples: int = 200
	t0 = Time.get_ticks_usec()
	var valid: int = 0
	for i: int in range(samples):
		var p: Vector3 = probes[i % probes.size()]
		var h: float = float(wb.call("ground_height", p.x, p.z))
		if not is_nan(h):
			valid += 1
	var warm_usec: int = Time.get_ticks_usec() - t0
	var per_call_usec: float = float(warm_usec) / float(samples)
	report.info(CATEGORY, "runtime", "res://scripts/world/world_builder.gd",
		"ground_height: %.1f us pro Aufruf warm (%d Stichproben, %d gueltig)"
		% [per_call_usec, samples, valid],
		{"usec": per_call_usec, "samples": samples, "valid": valid})

	# Schwelle 100 us: darunter ist es fuer Einzelabfragen unkritisch.
	# `ground_height` laeuft aber in Schleifen (Gebaeudeplatzierung, Aktoren),
	# deshalb ist die Zahl ueberhaupt berichtenswert.
	# Gemessen (2026-12-01): 189 us pro Aufruf. Die Abfrage laeuft linear ueber
	# das gesamte Strassengitter. Wo sie aufgerufen wird, entscheidet ueber die
	# Schwere:
	#   * `humanoid_actor.get_up()` — einmalig beim Aufstehen, unkritisch.
	#   * `vehicle_controller` pro Physik-Frame — hier waere es toedlich.
	# Eine pauschale Warnung ohne diese Unterscheidung waere Panikmache.
	if per_call_usec > 100.0:
		report.warn(CATEGORY, "runtime", "res://scripts/world/world_builder.gd",
			"ground_height kostet %.0f us pro Aufruf" % per_call_usec,
			"die Abfrage laeuft linear ueber alle %d Strassen statt in einem "
			% _street_count(wb) + "Raster; in einer Schleife ueber tausende Punkte sind das Sekunden",
			"Treffer in einem Raster vorab berechnen (wie light_zones) statt "
			+ "pro Punkt zu suchen — ODER jeden Aufruf pro Physik-Frame verbieten",
			{"usec": per_call_usec})

	wb.free()
	# Nach dem Freigeben darf nichts uebrig bleiben. 766 Street-Objekte sind
	# Referenztypen und werden von Godot selbst eingesammelt; gemeldet wird
	# deshalb nur ein *Wachstum*, kein absoluter Stand.
	if built > 2000:
		report.warn(CATEGORY, "runtime", "res://scripts/world/world_builder.gd",
			"%d Objekte beim Gitteraufbau" % built,
			"ein Strassengitter sollte nicht tausende Objekte erzeugen",
			"Streets als PackedFloat32Array statt als Objekte halten",
			{"objects": built})
	var after: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	report.info(CATEGORY, "runtime", "res://",
		"%d Objekte im Speicher nach Weltgenerator-Probe (vorher %d)"
		% [after, before_objects], {"after": after, "before": before_objects})
