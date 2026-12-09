extends SceneTree
## Einheitlicher Einstiegspunkt fuer alle Audit-Module.
##
##   godot --headless --path . --script res://tests/run_all_audits.gd
##   godot --headless --path . --script res://tests/run_all_audits.gd -- --only=scene_integrity
##   godot --headless --path . --script res://tests/run_all_audits.gd -- --strict
##   godot --headless --path . --script res://tests/run_all_audits.gd -- --only=code_and_perf --verbose
##
## ACHTUNG: Alle Schalter muessen NACH dem `--` stehen. Was davor steht, geht an
## die Engine und kommt in `OS.get_cmdline_user_args()` nicht an — dann laeuft
## der Audit still ohne den gewuenschten Schalter.
##
## Exit-Code 1 bei mindestens einem ERROR, sonst 0. Mit `--strict` zaehlt auch
## ein WARN als Fehlschlag (fuer CI, wenn die Warnungen abgearbeitet sind).
##
## Bewusst `SceneTree` und nicht `MainLoop`: die Module brauchen `load()` und
## in einigen Faellen eine Physikwelt. `SceneTree` stellt beides bereit, ohne
## dass ein Fenster geoeffnet wird (headless).

const MODULES: Array[Dictionary] = [
	{"id": "scene_integrity", "script": "res://scripts/audit/audit_scene_integrity.gd",
		"label": "Szenen / Signale / Autoloads / Input"},
	{"id": "materials_and_shaders", "script": "res://scripts/audit/audit_materials_and_shaders.gd",
		"label": "Shader / Materialien / Asset-Pakete"},
	{"id": "animations_and_states", "script": "res://scripts/audit/audit_animations_and_states.gd",
		"label": "Animationen / Tracks / Zustaende"},
	{"id": "navigation_and_ai", "script": "res://scripts/audit/audit_navigation_and_ai.gd",
		"label": "Navigation / KI-Routen / Erreichbarkeit"},
	{"id": "gameplay_rules", "script": "res://scripts/audit/audit_gameplay_rules.gd",
		"label": "Spiel-Logik / Grenzwerte / Determinismus"},
	{"id": "code_and_perf", "script": "res://scripts/audit/audit_code_and_perf.gd",
		"label": "Code-Hygiene / Hot-Loops / Performance"},
]

var _report: AuditReport
var _scanner: AuditScanner
var _timings: Array[Dictionary] = []


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var only: String = ""
	var strict: bool = false
	var verbose: bool = false
	for a: String in args:
		if a.begins_with("--only="):
			only = a.substr(7)
		elif a == "--strict":
			strict = true
		elif a == "--verbose":
			verbose = true

	_report = AuditReport.new()
	_scanner = AuditScanner.new()

	print("Audit-Lauf gestartet — Godot %s" % Engine.get_version_info().get("string", "?"))
	print("Projekt: %s" % ProjectSettings.globalize_path("res://"))
	print("")

	var ran: int = 0
	var skipped: int = 0
	var total_usec: int = 0
	for mod: Dictionary in MODULES:
		var id: String = String(mod["id"])
		if only != "" and id != only:
			skipped += 1
			continue
		var script_path: String = String(mod["script"])
		var script: GDScript = load(script_path) as GDScript
		if script == null or not script.can_instantiate():
			# Ein Modul mit Parse-Fehler liefert ein GDScript, das nicht
			# instanziierbar ist. Vorher lief der Runner weiter und hing am
			# `new()` — ein Audit, das haengt, ist schlimmer als eines, das
			# einen Fehler meldet.
			_report.error("runner", "load", script_path,
				"Audit-Modul laesst sich nicht laden (Parse-Fehler?)", "", "")
			skipped += 1
			continue
		var instance: Object = script.new(_scanner, _report)
		if instance == null:
			_report.error("runner", "instantiate", script_path,
				"Audit-Modul laesst sich nicht instanziieren", "", "")
			skipped += 1
			continue
		var before_e: int = _report.count(AuditReport.Severity.ERROR)
		var before_w: int = _report.count(AuditReport.Severity.WARN)
		var t0: int = Time.get_ticks_usec()
		print("▶ %-24s %s" % [id, String(mod["label"])])
		instance.call("run")
		var dt: int = Time.get_ticks_usec() - t0
		total_usec += dt
		_timings.append({
			"id": id,
			"usec": dt,
			"errors": _report.count(AuditReport.Severity.ERROR) - before_e,
			"warns": _report.count(AuditReport.Severity.WARN) - before_w,
		})
		print("  ✓ fertig in %6.0f ms — ERROR %d, WARN %d" % [
			dt / 1000.0,
			_report.count(AuditReport.Severity.ERROR) - before_e,
			_report.count(AuditReport.Severity.WARN) - before_w])
		ran += 1

	print("")
	print(_report.summary(20))

	# INFO-Befunde sind Messwerte, keine Fehler — der Bericht unterdrueckt sie.
	# Mit --verbose stehen sie trotzdem da, sonst kann man "0 ERROR / 0 WARN"
	# nicht von "hat gar nicht gemessen" unterscheiden.
	if verbose:
		print("")
		print("INFO-Befunde:")
		for f: Dictionary in _report.sorted_findings():
			if int(f["severity"]) != AuditReport.Severity.INFO:
				continue
			print(_report.format_finding(f))

	# Laufzeiten — Ausreisser sofort sichtbar.
	print("Laufzeiten je Modul:")
	var sorted := _timings.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["usec"]) > int(b["usec"]))
	for t: Dictionary in sorted:
		print("  %-24s %7.1f ms   (%d ERROR, %d WARN)" % [
			String(t["id"]), int(t["usec"]) / 1000.0, int(t["errors"]), int(t["warns"])])
	print("  %-24s %7.1f ms" % ["GESAMT", total_usec / 1000.0])
	print("")

	var msg := "Module: %d gelaufen, %d uebersprungen — ERROR %d, WARN %d" % [
		ran, skipped, _report.count(AuditReport.Severity.ERROR),
		_report.count(AuditReport.Severity.WARN)]
	print(msg)

	var failed: bool = _report.has_errors() or (strict and _report.count(AuditReport.Severity.WARN) > 0)
	if failed:
		print("ERGEBNIS: FEHLGESCHLAGEN%s" % (" (strict: WARN zaehlt)" if strict else ""))
		quit(1)
	else:
		print("ERGEBNIS: OK")
		quit(0)
