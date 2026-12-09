extends GutTest
## Schutz gegen stilles Ueberspringen: GUT meldet ein Testskript, das nicht
## parst, nur als „Ignoring script ... because it does not extend GutTest" — der
## Lauf bleibt gruen, die Tests fehlen einfach. Genau das ist in dieser Runde
## passiert: nach einer kaputten Zuweisung fielen 9 Tests aus der Bilanz
## (385 -> 376), ohne dass ein Test fehlschlug.
##
## Dieser Test zaehlt die Dateien im Testordner und vergleicht sie mit der Zahl
## der tatsaechlich geladenen Skripte.

func test_alle_testskripte_werden_geladen() -> void:
	var dir := DirAccess.open("res://tests")
	assert_not_null(dir, "Testordner lesbar")
	if dir == null:
		return
	var dateien: Array[String] = []
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if name.begins_with("test_") and name.ends_with(".gd"):
			dateien.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	assert_gt(dateien.size(), 40, "Testordner enthaelt die Suite (%d Dateien)" % dateien.size())
	# Jedes Skript muss parsen: `load()` liefert null, wenn das nicht klappt.
	var kaputt: Array[String] = []
	for datei: String in dateien:
		var skript: Resource = load("res://tests/%s" % datei)
		if skript == null:
			kaputt.append(datei)
	assert_eq(kaputt.size(), 0, "Skripte mit Ladefehler: %s" % [kaputt])


func test_testskripte_erben_von_guttest() -> void:
	# Ein Testskript ohne GutTest wird von GUT ignoriert (nicht als Fehler).
	var dir := DirAccess.open("res://tests")
	if dir == null:
		return
	var fremd: Array[String] = []
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while name != "":
		if name.begins_with("test_") and name.ends_with(".gd"):
			var res: Resource = load("res://tests/%s" % name)
			if res is GDScript:
				var skript: GDScript = res
				# Aus dem QUELLTEXT lesen, nicht aus der Klasse fragen:
				# `get_instance_base_type()` liefert fuer Testskripte in diesem
				# Projekt durchgaengig `Node` (gemessen an allen 65 Dateien),
				# weil GutTest im Ladepfad des Tests nicht als Basisklasse
				# aufgeloest wird. `new()` zu rufen ist noch fragiler — es
				# wirft, wenn irgendetwas am Skript nicht laedt, und der Test
				# schlaegt dann fehl, obwohl die Vererbung stimmt.
				#
				# Die `extends`-Zeile ist die einzige verlaessliche Quelle.
				var quelle: String = skript.source_code
				var erbt: bool = false
				for zeile: String in quelle.split("\n"):
					var z: String = zeile.strip_edges()
					if z.begins_with("extends"):
						erbt = z.contains("GutTest")
						break
				if not erbt:
					fremd.append(name)
		name = dir.get_next()
	dir.list_dir_end()
	assert_eq(fremd.size(), 0, "nicht von GutTest abgeleitet: %s" % [fremd])
