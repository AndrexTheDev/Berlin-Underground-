class_name AuditReport
extends RefCounted
## Sammelstelle fuer Befunde aller Audit-Module.
##
## Ein Befund ist strukturiert, nicht ein Satz Text: Schweregrad, Bereich,
## Pfad, Messwert, Ursache und ein Vorschlag zur Behebung. Nur so laesst sich
## ein Bericht sortieren, filtern und mit Exit-Code auswerten.
##
## Schweregrade:
##   ERROR  — klarer Defekt: etwas ist kaputt, fehlt oder widerspricht sich.
##            Der Lauf endet mit Exit-Code 1.
##   WARN   — verdaechtig: funktioniert heute, ist aber eine Falle. Der Lauf
##            bleibt gruen, der Befund steht im Bericht.
##   INFO   — Messwert ohne Wertung (Zaehlungen, Groessen, Zeiten).
##
## Bewusst KEIN `push_error`/`push_warning`: die Audits laufen headless und
## werden maschinell ausgewertet. Godot wuerde dieselbe Meldung zusaetzlich in
## den Log schreiben und die Ausgabe unlesbar machen.

enum Severity { ERROR, WARN, INFO }

const SEVERITY_NAMES: Array[String] = ["ERROR", "WARN", "INFO"]

## Ein Befund als Dictionary:
##   severity  int   — Severity-Enum
##   category  String — Modulname, z. B. "scene_integrity"
##   area      String — Kurzbereich, z. B. "preload", "signal", "shader"
##   path      String — Datei oder Ressource (res://…)
##   message   String — was gemessen wurde
##   cause     String — warum es passiert
##   fix       String — was zu tun ist (darf leer sein)
##   values    Dictionary — Zahlen, die die Aussage belegen
var findings: Array[Dictionary] = []

## Zaehler je Kategorie fuer die Zusammenfassung.
var per_category: Dictionary = {}
## Zaehler je Schweregrad.
var per_severity: Dictionary = {0: 0, 1: 0, 2: 0}


func add(severity: int, category: String, area: String, path: String,
		message: String, cause: String = "", fix: String = "",
		values: Dictionary = {}) -> Dictionary:
	var f := {
		"severity": severity,
		"category": category,
		"area": area,
		"path": path,
		"message": message,
		"cause": cause,
		"fix": fix,
		"values": values,
	}
	findings.append(f)
	per_category[category] = int(per_category.get(category, 0)) + 1
	per_severity[severity] = int(per_severity.get(severity, 0)) + 1
	return f


func error(category: String, area: String, path: String, message: String,
		cause: String = "", fix: String = "", values: Dictionary = {}) -> Dictionary:
	return add(Severity.ERROR, category, area, path, message, cause, fix, values)


func warn(category: String, area: String, path: String, message: String,
		cause: String = "", fix: String = "", values: Dictionary = {}) -> Dictionary:
	return add(Severity.WARN, category, area, path, message, cause, fix, values)


func info(category: String, area: String, path: String, message: String,
		values: Dictionary = {}) -> Dictionary:
	return add(Severity.INFO, category, area, path, message, "", "", values)


func errors() -> Array[Dictionary]:
	return _with_severity(Severity.ERROR)


func warns() -> Array[Dictionary]:
	return _with_severity(Severity.WARN)


func count(severity: int) -> int:
	return int(per_severity.get(severity, 0))


func has_errors() -> bool:
	return count(Severity.ERROR) > 0


## Befunde eines Bereichs, damit ein Modul nur seine eigenen zaehlen kann.
func count_for(category: String, severity: int = -1) -> int:
	var n: int = 0
	for f: Dictionary in findings:
		if String(f["category"]) != category:
			continue
		if severity >= 0 and int(f["severity"]) != severity:
			continue
		n += 1
	return n


func _with_severity(severity: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in findings:
		if int(f["severity"]) == severity:
			out.append(f)
	return out


## Eine Zeile pro Befund, feste Spalten, damit `grep` und Auge beide arbeiten
## koennen. Messwerte haengen als `k=v` hinten dran.
func format_finding(f: Dictionary) -> String:
	var line := "[%s] %s/%s %s" % [
		SEVERITY_NAMES[int(f["severity"])],
		String(f["category"]),
		String(f["area"]),
		String(f["path"]),
	]
	line += "\n         " + String(f["message"])
	if String(f["cause"]) != "":
		line += "\n         Ursache: " + String(f["cause"])
	if String(f["fix"]) != "":
		line += "\n         Fix: " + String(f["fix"])
	var values: Dictionary = f["values"]
	if not values.is_empty():
		var parts: Array[String] = []
		for k: String in values:
			parts.append("%s=%s" % [k, str(values[k])])
		line += "\n         Werte: " + ", ".join(parts)
	return line


## Sortiert nach Schweregrad (ERROR zuerst), dann Kategorie, dann Pfad.
func sorted_findings() -> Array[Dictionary]:
	var out: Array[Dictionary] = findings.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["severity"]) != int(b["severity"]):
			return int(a["severity"]) < int(b["severity"])
		if String(a["category"]) != String(b["category"]):
			return String(a["category"]) < String(b["category"])
		return String(a["path"]) < String(b["path"]))
	return out


## Kompakter Gesamtbericht. `top` steuert, wie viele ERROR/WARN ausgedruckt
## werden — der Rest steht in der Zaehlung.
func summary(top: int = 12) -> String:
	var out: Array[String] = []
	out.append("=".repeat(78))
	out.append("AUDIT-BERICHT")
	out.append("=".repeat(78))
	var cats: Array = per_category.keys()
	cats.sort()
	for c: String in cats:
		var e: int = 0
		var w: int = 0
		var i: int = 0
		for f: Dictionary in findings:
			if String(f["category"]) != c:
				continue
			match int(f["severity"]):
				Severity.ERROR: e += 1
				Severity.WARN: w += 1
				_: i += 1
		out.append("  %-26s ERROR %3d   WARN %3d   INFO %3d" % [c, e, w, i])
	out.append("-".repeat(78))
	out.append("  %-26s ERROR %3d   WARN %3d   INFO %3d" % [
		"GESAMT", count(Severity.ERROR), count(Severity.WARN),
		count(Severity.INFO)])
	out.append("=".repeat(78))
	var shown: int = 0
	for f: Dictionary in sorted_findings():
		if int(f["severity"]) == Severity.INFO:
			continue
		if shown >= top:
			var rest: int = count(Severity.ERROR) + count(Severity.WARN) - shown
			out.append("  … %d weitere Befunde (nicht gedruckt)" % rest)
			break
		out.append(format_finding(f))
		shown += 1
	out.append("-".repeat(78))
	return "\n".join(out)
