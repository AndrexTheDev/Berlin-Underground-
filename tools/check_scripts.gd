extends SceneTree
## Prueft JEDES GDScript in res:// auf Parse-Fehler — ohne Editor, ohne Tests.
##
## Grund: ein einziger Parse-Fehler laesst Godot die abhaengigen Klassen nicht
## laden ("Could not resolve class ..."), die Folge sind hunderte Folgefehler
## und Tests, die stillschweigend verschwinden. `gdlint` meldet Syntaxfehler
## NICHT zuverlaessig (gemessen: ein fehlender `continue` nach einem `if` ging
## durch), also braucht es diese Pruefung mit der echten Engine.
##
## Aufruf:  godot --headless --path . -s tools/check_scripts.gd
## Exit 0 = alles parst, Exit 1 = mindestens ein Skript kaputt.

func _init() -> void:
	var dateien: Array[String] = []
	_sammle("res://", dateien)
	var kaputt: int = 0
	for pfad: String in dateien:
		var res: Resource = load(pfad)
		if res == null:
			print("KAPUTT: %s" % pfad)
			kaputt += 1
	print("GEPRUEFT=%d KAPUTT=%d" % [dateien.size(), kaputt])
	quit(1 if kaputt > 0 else 0)


func _sammle(pfad: String, out: Array[String]) -> void:
	# addons/, tests/ und build/ ausschliessen: build/ enthaelt den lokalen
	# Engine-Quellbaum inkl. fehlerhafter Syntax-Testfaelle.
	if pfad.begins_with("res://addons") or pfad.begins_with("res://tests") or pfad.begins_with("res://build"):
		return
	var dir := DirAccess.open(pfad)
	if dir == null:
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		var voll: String = pfad.path_join(name) if pfad != "res://" else "res://" + name
		if dir.current_is_dir():
			_sammle(voll, out)
		elif name.ends_with(".gd"):
			out.append(voll)
		name = dir.get_next()
	dir.list_dir_end()
