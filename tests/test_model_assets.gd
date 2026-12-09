extends GutTest
## Die echten 3D-Modelle: Vollstaendigkeit, Lizenz, Ladbarkeit.
##
## Fund (2026-12-02): Beim Aufraeumen sollten die separaten PNG-Texturen als
## "Redundanz" geloescht werden — sie stecken ja auch im GLB. Das war falsch:
## Godot verlinkt beim Import die Datei `<figur>_<figur>.png`, und ohne sie
## laesst sich die GLB gar nicht mehr laden (`Failed loading resource`).
##
## Dieser Test haelt beide Seiten fest: die Lizenz muss beiliegen, und jede
## Figur muss sich wirklich instanziieren lassen.

const FIGUREN := "res://assets/characters/scitizia/"
const FAHRZEUGE := "res://assets/vehicles/models/"
const WAFFEN := "res://assets/weapons/"


func test_jede_figur_laedt() -> void:
	# Nicht stichprobenartig: eine kaputte GLB im Repo faellt sonst erst auf,
	# wenn genau diese Figur zufaellig einem NPC zugewiesen wird.
	var d: DirAccess = DirAccess.open(FIGUREN)
	if d == null:
		fail_test("Ordner %s fehlt" % FIGUREN)
		return
	var kaputt: Array[String] = []
	var geprueft: int = 0
	for f in d.get_files():
		if not f.ends_with(".glb") or f.ends_with(".import"):
			continue
		geprueft += 1
		var ps: PackedScene = load(FIGUREN + f) as PackedScene
		if ps == null:
			kaputt.append(f)
	assert_eq(kaputt.size(), 0, "kaputte Figuren: %s" % [kaputt])
	assert_gte(geprueft, 20, "mindestens 20 Figuren geprueft (%d)" % geprueft)


func test_jede_figur_hat_ihre_textur() -> void:
	# Die PNG-Abhaengigkeit ist der Punkt, an dem das Aufraeumen schiefging.
	var d: DirAccess = DirAccess.open(FIGUREN)
	if d == null:
		return
	var fehlend: Array[String] = []
	for f in d.get_files():
		if not f.ends_with(".glb") or f.ends_with(".import"):
			continue
		var name: String = f.get_basename()
		var png: String = FIGUREN + name + "_" + name + ".png"
		if not FileAccess.file_exists(png):
			fehlend.append(name)
	assert_eq(fehlend.size(), 0, "Figur ohne Textur: %s" % [fehlend])


func test_alle_drei_quellen_haben_eine_lizenz() -> void:
	# Harte Projektregel: was im Repo liegt, braucht einen Lizenznachweis.
	var paare := {
		FIGUREN + "LICENSE-CC0.txt": "Figuren",
		FAHRZEUGE + "LICENSE-CC0.txt": "Fahrzeuge",
		WAFFEN + "LICENSE-CC0.txt": "Waffen",
	}
	for pfad: String in paare:
		var f: FileAccess = FileAccess.open(pfad, FileAccess.READ)
		if f == null:
			fail_test("%s: keine Lizenzdatei" % paare[pfad])
			continue
		var t: String = f.get_as_text().to_lower()
		f.close()
		assert_true(t.contains("cc0"), "%s: Lizenz ist CC0" % paare[pfad])


func test_fahrzeug_modelle_sind_da() -> void:
	var d: DirAccess = DirAccess.open(FAHRZEUGE)
	if d == null:
		fail_test("Ordner %s fehlt" % FAHRZEUGE)
		return
	var n: int = 0
	for f in d.get_files():
		if f.ends_with(".glb") and not f.ends_with(".import"):
			n += 1
	assert_gte(n, 8, "mindestens acht Fahrzeugmodelle (%d)" % n)


func test_jede_fahrzeug_skin_hat_ein_modell() -> void:
	# `MODELLE` darf nicht auf eine Datei zeigen, die es nicht gibt.
	for skin: StringName in VehicleController.MODELLE:
		var pfad: String = String(VehicleController.MODELLE[skin])
		assert_true(FileAccess.file_exists(pfad),
			"Skin '%s' -> %s existiert" % [skin, pfad.get_file()])


func test_jede_waffe_hat_ein_modell() -> void:
	for id: String in WeaponBuilder.WAFFEN_MODELLE:
		var pfad: String = String(WeaponBuilder.WAFFEN_MODELLE[id])
		assert_true(FileAccess.file_exists(pfad),
			"Waffe '%s' -> %s existiert" % [id, pfad.get_file()])
	# Und die Spiel-IDs, die es wirklich gibt, muessen abgedeckt sein.
	for id2: String in ["pistol", "shotgun", "smg"]:
		assert_true(WeaponBuilder.WAFFEN_MODELLE.has(id2),
			"Spiel-ID '%s' hat ein Modell" % id2)


func test_modelle_bleiben_im_budget() -> void:
	# 1 GB ist die harte Grenze; die Modelle sollen ein Bruchteil davon sein.
	# Bei Ueberschreitung muss jemand entscheiden, nicht der Test scheitern.
	var gesamt: int = 0
	for ordner: String in [FIGUREN, FAHRZEUGE, WAFFEN]:
		gesamt += _ordner_bytes(ordner)
	assert_lt(gesamt, 100 * 1024 * 1024,
		"Modelle unter 100 MB (%.1f MB)" % (float(gesamt) / 1048576.0))


func _ordner_bytes(pfad: String) -> int:
	var d: DirAccess = DirAccess.open(pfad)
	if d == null:
		return 0
	var summe: int = 0
	for f in d.get_files():
		var fa: FileAccess = FileAccess.open(pfad + f, FileAccess.READ)
		if fa != null:
			summe += fa.get_length()
			fa.close()
	return summe


func test_kollisionsquader_laesst_das_fahrzeug_fahren() -> void:
	# Diese Grenze ist teuer erkauft: ein Versuch, die Kollision auf die
	# Modellhoehe (1.60 m) zu heben und die Mitte um 0.30 m anzuheben, liess
	# jeden Wagen GAR NICHT mehr fahren — gemessen 0.00 m/s nach zwei
	# Sekunden Vollgas, weil der Quader auf der Fahrbahn aufsetzte, bevor die
	# Raycast-Federbeine trugen.
	#
	# Der Quader muss deshalb flach bleiben. Der Test haelt die Obergrenze
	# fest, damit niemand sie beim naechsten "das Dach fehlt noch"-Impuls
	# wieder anhebt.
	var v := VehicleController.new()
	add_child_autofree(v)
	var cs: Vector3 = v.chassis_size
	assert_lt(cs.y, 1.0, "Kollisionshoehe bleibt flach (%.2f m)" % cs.y)
	assert_gt(cs.y, 0.4, "und nicht beliebig flach (%.2f m)" % cs.y)
	# Die Breite muss dagegen zum Modell passen, sonst passt es nicht durch
	# Luecken, die es optisch passieren sollte.
	var modelle: Dictionary = VehicleController.MODELLE
	for skin: StringName in modelle:
		var pfad: String = String(modelle[skin])
		if not FileAccess.file_exists(pfad):
			continue
		# Alle Modelle sind auf 1.85 m Breite normiert (MODELL_MASSSTAB).
		assert_almost_eq(cs.x, 1.85, 0.01,
			"Kollisionsbreite = normierte Modellbreite")
		break


func test_neue_cc0_ordner_tiere_vegetation_brandenburg() -> void:
	var dirs: Dictionary = {
		"res://assets/characters/animals/": 13,
		"res://assets/props/vegetation/": 26,
		"res://assets/props/brandenburg/": 8,
	}
	var gesamt_neu: int = 0
	for ordner: String in dirs.keys():
		var lic: FileAccess = FileAccess.open(ordner + "LICENSE-CC0.txt", FileAccess.READ)
		assert_not_null(lic, "LICENSE-CC0.txt in %s" % ordner)
		if lic != null:
			assert_true(lic.get_as_text().to_lower().contains("cc0"), "CC0 in %s" % ordner)
			lic.close()
		var d: DirAccess = DirAccess.open(ordner)
		assert_not_null(d, "Ordner %s existiert" % ordner)
		var count_glb: int = 0
		for f: String in d.get_files():
			if not f.ends_with(".glb") or f.ends_with(".import"):
				continue
			count_glb += 1
			var ps: PackedScene = load(ordner + f) as PackedScene
			assert_not_null(ps, "GLB laedt sauber: %s" % (ordner + f))
		assert_gte(count_glb, int(dirs[ordner]), "Mindestanzahl GLBs in %s" % ordner)
		gesamt_neu += _ordner_bytes(ordner)
	assert_lt(gesamt_neu, 25 * 1024 * 1024, "Neue Asset-Pakete kompakt unter 25 MB")


func test_brandenburg_umland_streaming_und_vegetation() -> void:
	# Ausserhalb BerlinGeo.inside_city() muss is_valid_chunk false sein,
	# waehrend is_brandenburg_chunk das Umland (Felder, Hoefe, Waelder) liefert.
	var bb_coord := Vector2i(82, -32)
	var bb_pos: Vector3 = WorldBuilder.chunk_to_world(bb_coord.x, bb_coord.y)
	assert_false(BerlinGeo.inside_city(bb_pos.x, bb_pos.z),
		"Testpunkt liegt ausserhalb der Berliner Stadtgrenze")
	assert_false(WorldBuilder.is_valid_chunk(bb_coord.x, bb_coord.y),
		"Stadtgrenze bleibt fuer is_valid_chunk unveraendert")
	assert_true(WorldBuilder.is_brandenburg_chunk(bb_coord.x, bb_coord.y),
		"Umland-Chunk wird als Brandenburger Umland erkannt")

	var gen_script: GDScript = load("res://scripts/world/chunk_generator.gd") as GDScript
	var cg: Node3D = gen_script.new()
	add_child_autofree(cg)
	cg.call("generate", bb_coord)
	var root: Node3D = cg.get("chunk_root") as Node3D
	assert_not_null(root.get_node_or_null("BrandenburgGround"), "Brandenburg-Wiese erzeugt")
	assert_not_null(root.get_node_or_null("CountryTrack"), "Brandenburg-Feldweg erzeugt")
	assert_not_null(root.get_node_or_null("Crop_wheat_1"), "Weizenfeld in Brandenburg gespawnt")
	assert_not_null(root.get_node_or_null("Crop_corn_3"), "Maisfeld in Brandenburg gespawnt")
	assert_gt(int(cg.get("prop_count")), 30, "Mindestens 30 Natur-/Dorfobjekte im Umland-Chunk")

