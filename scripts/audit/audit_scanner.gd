class_name AuditScanner
extends RefCounted
## Gemeinsame Basis aller Audit-Module: Dateien finden, Quelltext lesen,
## Funktionen und ihre Rumpfzeilen bestimmen, GDScript grob maskieren.
##
## Bewusst textbasiert. Ein echter Parser waere besser, aber GDScript bietet
## headless keinen oeffentlichen AST-Zugriff; `GDScript.new()` +
## `reload()` liefert nur Fehler, keine Struktur. Fuer die Pruefungen hier
## (Hot-Loop-Muster, Signal-Vertraege, verwaiste Pfade) reicht ein
## zeilenweiser Blick mit sauberem Maskieren von Kommentaren und Strings —
## wichtig, weil sonst ein `#` in einem String als Kommentar gilt und die
## halbe Datei verschwindet.

## Ordner, die nie geprueft werden: Fremd-Addons bringen eigenen Code mit,
## der nicht unser Vertrag ist.
const SKIP_DIRS: Array[String] = ["res://addons/", "res://build/",
	"res://.godot/", "res://tools/vendor/"]

## Verzeichnisse, in denen Produktionscode liegt.
const CODE_DIRS: Array[String] = ["res://scripts/", "res://tests/", "res://tools/"]


## Alle Dateien unter `root` mit einer der Endungen, rekursiv.
## `skip_dirs` erweitert SKIP_DIRS.
func files_with_extension(root: String, extension: String,
		skip_dirs: Array[String] = []) -> Array[String]:
	var out: Array[String] = []
	_walk(root, extension, skip_dirs, out)
	out.sort()
	return out


func _walk(dir_path: String, extension: String, skip_dirs: Array[String],
		out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := dir_path.path_join(name) if dir_path.ends_with("/") \
			else dir_path + "/" + name
		if dir.current_is_dir():
			var skip: bool = false
			for s: String in SKIP_DIRS:
				if (full + "/").begins_with(s) or (s + "/") == full + "/":
					skip = true
			for s: String in skip_dirs:
				if (full + "/").begins_with(s):
					skip = true
			if not skip:
				_walk(full, extension, skip_dirs, out)
		elif name.ends_with(extension):
			out.append(full)
		name = dir.get_next()
	dir.list_dir_end()


## Sichtbare Produktionsskripte (ohne Addons, ohne Build).
func production_scripts() -> Array[String]:
	return files_with_extension("res://scripts", ".gd")


func all_scripts() -> Array[String]:
	var out: Array[String] = []
	for d: String in CODE_DIRS:
		out.append_array(files_with_extension(d, ".gd"))
	out.sort()
	return out


static func read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	return text


func read_lines(path: String) -> PackedStringArray:
	return read_text(path).split("\n")


## Ersetzt Kommentare und String-Inhalte durch Leerzeichen, BEHAELT aber die
## Zeilenstruktur. Damit stimmen Zeilennummern und Klammerbilanz, ohne dass
## Text in Strings als Code gilt.
##
## Maskiert werden:
##   `# ...`            bis Zeilenende
##   `" ... "` und `' ... '`  inkl. `"""`/`'''`
## Nicht maskiert werden Zahlen — sie koennten sonst Divisions-Nenner
## verschlucken.
func mask_code(text: String) -> String:
	var out := PackedStringArray()
	var i: int = 0
	var n: int = text.length()
	var in_line_comment: bool = false
	var in_string: bool = false
	var quote: String = ""
	while i < n:
		var c: String = text[i]
		if in_line_comment:
			if c == "\n":
				in_line_comment = false
				out.append(c)
			else:
				out.append(" ")
			i += 1
			continue
		if in_string:
			if c == "\\" and i + 1 < n:
				out.append("  ")
				i += 2
				continue
			if c == quote:
				# Dreifach-Anfuehrungszeichen beenden?
				if quote == "\"" and text.substr(i, 3) == "\"\"\"":
					out.append("   ")
					i += 3
					in_string = false
					continue
				if quote == "'" and text.substr(i, 3) == "'''":
					out.append("   ")
					i += 3
					in_string = false
					continue
				out.append(" ")
				in_string = false
				i += 1
				continue
			out.append("\n" if c == "\n" else " ")
			i += 1
			continue
		if c == "#":
			in_line_comment = true
			out.append(" ")
			i += 1
			continue
		if text.substr(i, 3) == "\"\"\"":
			in_string = true
			quote = "\""
			out.append("   ")
			i += 3
			continue
		if text.substr(i, 3) == "'''":
			in_string = true
			quote = "'"
			out.append("   ")
			i += 3
			continue
		if c == "\"" or c == "'":
			in_string = true
			quote = c
			out.append(" ")
			i += 1
			continue
		out.append(c)
		i += 1
	return "".join(out)


## Funktionsbereiche einer GDScript-Datei.
##
## Rueckgabe: je Funktion ein Dictionary
##   name      String — Funktionsname (`_process`, `_physics_process`, …)
##   line      int    — 1-basierte Zeile der `func`-Deklaration
##   body_start int   — erste Zeile des Rumpfes (nach dem `:`)
##   body_end  int    — letzte Zeile des Rumpfes (1-basiert, inklusiv)
##   args      int    — Anzahl Parameter
##
## Erkannt wird ueber Einrueckung: der Rumpf endet bei der ersten
## nicht-leeren Zeile, deren Einrueckung <= der der `func`-Zeile ist.
## Das ist die Regel, nach der GDScript tatsaechlich parst — eine
## Klammerzaehlung waere hier falscher, weil String-Literale und
## mehrzeilige Lambdas sonst daneben liegen.
func functions(text: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var masked := mask_code(text)
	var lines := masked.split("\n")
	var raw_lines := text.split("\n")
	var i: int = 0
	while i < lines.size():
		var line: String = lines[i]
		var stripped: String = line.strip_edges(false, true)
		if stripped.begins_with("func "):
			var indent: int = _indent_of(line)
			var name: String = _func_name(stripped)
			var args: int = _func_arg_count(raw_lines[i] if i < raw_lines.size() else stripped)
			var body_start: int = i + 1
			var body_end: int = i
			var j: int = i + 1
			while j < lines.size():
				var l: String = lines[j]
				if l.strip_edges() == "":
					j += 1
					continue
				if _indent_of(l) <= indent:
					break
				body_end = j
				j += 1
			out.append({
				"name": name,
				"line": i + 1,
				"body_start": body_start + 1,
				"body_end": body_end + 1,
				"args": args,
			})
			i = maxi(i + 1, j)
			continue
		i += 1
	return out


func _indent_of(line: String) -> int:
	var n: int = 0
	for c in line:
		if c == "\t":
			n += 1
		elif c == " ":
			n += 1
		else:
			break
	return n


func _func_name(stripped: String) -> String:
	var rest: String = stripped.substr(5).strip_edges()
	var paren: int = rest.find("(")
	if paren < 0:
		return rest.strip_edges()
	return rest.substr(0, paren).strip_edges()


func _func_arg_count(raw_line: String) -> int:
	var open: int = raw_line.find("(")
	if open < 0:
		return 0
	var close: int = raw_line.find(")", open)
	if close < 0:
		return -1
	var args: String = raw_line.substr(open + 1, close - open - 1).strip_edges()
	if args == "":
		return 0
	return args.split(",").size()


## Zeilen aus `from`..`to` (1-basiert, inklusiv) eines maskierten Textes.
func body_lines(masked: String, from_line: int, to_line: int) -> PackedStringArray:
	var all := masked.split("\n")
	var out := PackedStringArray()
	var lo: int = maxi(0, from_line - 1)
	var hi: int = mini(all.size() - 1, to_line - 1)
	for i in range(lo, hi + 1):
		out.append(all[i])
	return out


## Rekursive Verzeichnisgroesse in Bytes.
func dir_size(path: String) -> int:
	var total: int = 0
	var dir := DirAccess.open(path)
	if dir == null:
		return 0
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name.begins_with("."):
			name = dir.get_next()
			continue
		var full := path.path_join(name) if path.ends_with("/") else path + "/" + name
		if dir.current_is_dir():
			total += dir_size(full)
		else:
			total += _file_size(full)
		name = dir.get_next()
	dir.list_dir_end()
	return total


func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n: int = f.get_length()
	f.close()
	return n


## Alle Zeilen, in denen `needle` vorkommt — als [zeile, text].
func grep_lines(path: String, needle: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lines := read_lines(path)
	for i in lines.size():
		if lines[i].contains(needle):
			out.append({"line": i + 1, "text": lines[i]})
	return out
