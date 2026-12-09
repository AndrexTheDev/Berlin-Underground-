class_name ValidationReport
extends RefCounted
## Strukturierte Befunde der Geometrie-Validierung.
##
## Getrennt von `AuditReport`: die Audit-Suite liest Quelltext und laeuft ohne
## Welt, hier wird eine echte Szene mit echten Transforms geprueft. Die
## Ausgabeform ist trotzdem gleich aufgebaut (severity/category/…), damit man
## beide Berichte nebeneinander lesen kann.

enum Severity { ERROR, WARN, INFO }

const SEVERITY_NAMES: PackedStringArray = ["ERROR", "WARN", "INFO"]

## Wie viele Einzelbefunde je Kategorie gedruckt werden. Der Rest wird
## gezaehlt, nicht verschwiegen: "… 37 weitere" steht immer da.
const MAX_PER_CATEGORY: int = 6

var findings: Array[Dictionary] = []
var started_usec: int = Time.get_ticks_usec()


## Befund hinzufuegen.
##
## `node_path` — Pfad im Szenenbaum, `position` — Weltposition (Vector3.INF,
## wenn es keine gibt), `metrics` — Messwerte als Dictionary, damit man den
## Befund nachrechnen kann statt ihn zu glauben.
func add(severity: int, category: String, node_path: String, position: Vector3,
		message: String, metrics: Dictionary = {}) -> void:
	findings.append({
		"severity": severity,
		"category": category,
		"node_path": node_path,
		"position": position,
		"message": message,
		"metrics": metrics,
	})


func error(category: String, node_path: String, position: Vector3,
		message: String, metrics: Dictionary = {}) -> void:
	add(Severity.ERROR, category, node_path, position, message, metrics)


func warn(category: String, node_path: String, position: Vector3,
		message: String, metrics: Dictionary = {}) -> void:
	add(Severity.WARN, category, node_path, position, message, metrics)


func info(category: String, node_path: String, position: Vector3,
		message: String, metrics: Dictionary = {}) -> void:
	add(Severity.INFO, category, node_path, position, message, metrics)


func count(severity: int) -> int:
	var n: int = 0
	for f: Dictionary in findings:
		if int(f["severity"]) == severity:
			n += 1
	return n


func errors() -> int:
	return count(Severity.ERROR)


func warns() -> int:
	return count(Severity.WARN)


func has_errors() -> bool:
	return errors() > 0


## Befunde einer Kategorie.
func in_category(category: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f: Dictionary in findings:
		if String(f["category"]) == category:
			out.append(f)
	return out


## Sortiert: ERROR zuerst, dann WARN, dann INFO; innerhalb gleicher Schwere
## nach Kategorie und Position, damit zwei Laeufe dieselbe Reihenfolge ergeben.
func sorted_findings() -> Array[Dictionary]:
	var out: Array[Dictionary] = findings.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["severity"]) != int(b["severity"]):
			return int(a["severity"]) < int(b["severity"])
		if String(a["category"]) != String(b["category"]):
			return String(a["category"]) < String(b["category"])
		var pa: Vector3 = a["position"]
		var pb: Vector3 = b["position"]
		if pa.x != pb.x:
			return pa.x < pb.x
		if pa.z != pb.z:
			return pa.z < pb.z
		return String(a["node_path"]) < String(b["node_path"]))
	return out


func format_finding(f: Dictionary) -> String:
	var out := "[%s] %s — %s" % [SEVERITY_NAMES[int(f["severity"])],
		String(f["category"]), String(f["message"])]
	var node_path: String = String(f["node_path"])
	if node_path != "":
		out += "\n         Node: %s" % node_path
	var pos: Vector3 = f["position"]
	if pos != Vector3.INF:
		out += "\n         Position: (%.1f, %.1f, %.1f)" % [pos.x, pos.y, pos.z]
	var metrics: Dictionary = f["metrics"]
	if not metrics.is_empty():
		var keys: Array = metrics.keys()
		keys.sort()
		var parts: PackedStringArray = []
		for k: Variant in keys:
			parts.append("%s=%s" % [String(k), str(metrics[k])])
		out += "\n         Werte: " + ", ".join(parts)
	return out


## Kompakter Gesamtbericht. Zeigt je Kategorie die schwersten Befunde und
## zaehlt den Rest — ein Bericht mit 400 Zeilen wird nicht gelesen.
func summary() -> String:
	var out: Array[String] = []
	var elapsed_ms: float = (Time.get_ticks_usec() - started_usec) / 1000.0
	out.append("=".repeat(78))
	out.append("GEOMETRIE-VALIDIERUNG")
	out.append("=".repeat(78))

	# Kategorien sammeln und sortieren (deterministisch).
	var by_cat: Dictionary = {}
	for f: Dictionary in findings:
		var cat: String = String(f["category"])
		if not by_cat.has(cat):
			by_cat[cat] = []
		(by_cat[cat] as Array).append(f)
	var cats: Array = by_cat.keys()
	cats.sort()

	for cat: String in cats:
		var list: Array = by_cat[cat]
		var e: int = 0
		var w: int = 0
		var i: int = 0
		for f: Dictionary in list:
			match int(f["severity"]):
				Severity.ERROR: e += 1
				Severity.WARN: w += 1
				_: i += 1
		out.append("  %-30s ERROR %3d   WARN %3d   INFO %3d" % [cat, e, w, i])

	out.append("-".repeat(78))
	out.append("  %-30s ERROR %3d   WARN %3d   INFO %3d" % [
		"GESAMT", errors(), warns(), count(Severity.INFO)])
	out.append("=".repeat(78))

	# Details: ERROR und WARN zeigen, was in die Ausgabe passt.
	var shown: int = 0
	var skipped: int = 0
	for f: Dictionary in sorted_findings():
		if int(f["severity"]) == Severity.INFO:
			continue
		if shown < MAX_PER_CATEGORY * maxi(cats.size(), 1):
			out.append(format_finding(f))
			out.append("")
			shown += 1
		else:
			skipped += 1
	if skipped > 0:
		out.append("  … %d weitere ERROR/WARN nicht gedruckt" % skipped)
		out.append("")

	out.append("-".repeat(78))
	out.append("Laufzeit: %.0f ms" % elapsed_ms)
	return "\n".join(out)


## Maschinenlesbarer Report. `Vector3` wird zu einem Array, weil JSON keine
## Vektoren kennt; `Vector3.INF` wird zu `null`.
func to_json(meta: Dictionary = {}) -> String:
	var entries: Array = []
	for f: Dictionary in sorted_findings():
		var pos: Vector3 = f["position"]
		var metrics: Dictionary = {}
		for k: Variant in (f["metrics"] as Dictionary).keys():
			var v: Variant = (f["metrics"] as Dictionary)[k]
			metrics[String(k)] = _json_safe(v)
		entries.append({
			"severity": SEVERITY_NAMES[int(f["severity"])],
			"category": String(f["category"]),
			"node_path": String(f["node_path"]),
			"position": null if pos == Vector3.INF else [pos.x, pos.y, pos.z],
			"message": String(f["message"]),
			"metrics": metrics,
		})
	var root: Dictionary = {
		"summary": {
			"errors": errors(),
			"warns": warns(),
			"infos": count(Severity.INFO),
			"elapsed_ms": (Time.get_ticks_usec() - started_usec) / 1000.0,
		},
		"findings": entries,
	}
	for k: Variant in meta.keys():
		root[String(k)] = _json_safe(meta[k])
	return JSON.stringify(root, "  ")


## Macht einen Messwert JSON-tauglich. Godot-Typen wie Vector3, StringName und
## Node-Referenzen wuerden `JSON.stringify` sonst stillschweigend verwerfen.
func _json_safe(v: Variant) -> Variant:
	var result: Variant = str(v)
	if v is Vector3:
		var v3: Vector3 = v
		result = [v3.x, v3.y, v3.z]
	elif v is Vector2:
		var v2: Vector2 = v
		result = [v2.x, v2.y]
	elif v is Vector2i:
		var v2i: Vector2i = v
		result = [v2i.x, v2i.y]
	elif v is StringName:
		result = String(v)
	elif v is Node:
		result = String((v as Node).name)
	elif v is Array or v is Dictionary or v is int or v is float or v is bool or v is String:
		result = v
	return result
