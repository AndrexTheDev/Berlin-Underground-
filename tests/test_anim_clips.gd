extends GutTest
## Echte Clips: Quaternius Universal Animation Library an das projekteigene
## Skelett gebunden (ROADMAP 0a, "Echte Clips anbinden").
##
## Die Abnahme lautete: `tools/animations_import_check.py` meldet Exit 0 **und**
## die Figur spielt ueber den Retarget, ein Test misst eine nicht verschobene
## Hand am Ende eines `Pistol_Shoot`-Clips.
##
## Die Dateien liegen in `assets/animations/` (gitignored, THIN-REPO). Fehlen
## sie — etwa auf einem frischen Klon —, werden die Tests uebersprungen statt
## rot zu werden; das Spiel laeuft dann prozedural weiter.

const SOURCE := "res://assets/animations/AnimationLibrary_Godot_Standard.gltf"


func _quelle_da() -> bool:
	return ResourceLoader.exists(SOURCE)


func _springen(wenn_fehlt: String = "Clips fehlen (THIN-REPO)") -> bool:
	if not _quelle_da():
		pending(wenn_fehlt)
		return true
	return false


func _figur() -> HumanoidActor:
	var world := Node3D.new()
	add_child_autofree(world)
	var a := HumanoidActor.new()
	world.add_child(a)
	a.global_position = Vector3(0, 1.2, 0)
	return a


# --- Katalog und Quelle ------------------------------------------------------
func test_quelle_passt_zum_katalog() -> void:
	if _springen():
		return
	var rt := AnimRetarget.new()
	assert_true(rt.load_source(), "Quelle laedt (%s)" % rt.error)
	assert_false(rt.resolved.is_empty(), "Knochen gemappt")
	assert_eq(rt.resolved.size(), 13, "alle 13 Kernknochen gemappt (%s)" % str(rt.resolved))
	# Die Rigify-Namen sind der Grund fuer das ganze Mapping: das Projektskelett
	# heisst `pelvis`, die Datei `DEF-hips`.
	assert_eq(String(rt.resolved.get("pelvis", "")), "DEF-hips", "Becken gemappt")
	assert_eq(String(rt.resolved.get("shin_l", "")), "DEF-shin.L", "Schienbein links")


func test_clip_namen_werden_uebersetzt() -> void:
	if _springen():
		return
	var rt := AnimRetarget.new()
	rt.load_source()
	# Der Katalog fuehrt die Originalnamen (`Walk_Loop`), Godot importiert sie
	# ohne Endung (`Walk`). Ohne Uebersetzung findet KEIN Clip statt.
	assert_eq(rt.clip_name_for("walk"), "Walk", "walk -> Walk")
	assert_eq(rt.clip_name_for("sprint"), "Sprint", "sprint -> Sprint")
	assert_eq(rt.clip_name_for("death"), "Death01", "death -> Death01")
	assert_eq(rt.clip_name_for("pistol_shoot"), "Pistol_Shoot", "pistol_shoot")
	assert_eq(rt.clip_name_for("walk_formal"), "Walk_Formal", "walk_formal")


func test_alle_clips_der_quelle_sind_spielbar() -> void:
	if _springen():
		return
	var rt := AnimRetarget.new()
	rt.load_source()
	var katalog: Dictionary = AnimRetarget.catalog().get("clips", {})
	var fehlt: Array[String] = []
	var spielbar: int = 0
	for id: Variant in katalog.keys():
		if rt.play(String(id)):
			spielbar += 1
		else:
			fehlt.append(String(id))
	# In der Datei stecken 46 Clips; der Katalog nennt 52, weil 21 aus UAL2
	# stammen (separates Paket, hier nicht vorhanden).
	assert_eq(spielbar, 31, "31 Clips aus UAL1 spielbar (fehlen: %s)" % str(fehlt))
	assert_eq(fehlt.size(), 21, "die 21 UAL2-Clips fehlen erwartungsgemaess")


func test_jeder_clip_bewegt_das_skelett() -> void:
	if _springen():
		return
	var rt := AnimRetarget.new()
	rt.load_source()
	# Ein Clip, der das Skelett nicht bewegt, ist ein Etikett ohne Inhalt.
	var stumm: Array[String] = []
	var gemessen: int = 0
	for id: Variant in (AnimRetarget.catalog().get("clips", {}) as Dictionary).keys():
		if not rt.play(String(id)):
			continue
		if rt.track_count() == 0:
			# `pistol_aim` und `tpose` bestehen nur aus Skalierungsspuren
			# (0,17 s "A_TPose") — das ist kein Fehler, nur keine Bewegung.
			stumm.append(String(id))
			continue
		var minv := Vector3(999.0, 999.0, 999.0)
		var maxv := Vector3(-999.0, -999.0, -999.0)
		for i in 13:
			rt._phase = rt.length() * float(i) / 12.0
			for bone: Variant in rt.pose().keys():
				var v: Vector3 = rt.pose()[bone]
				minv = Vector3(minf(minv.x, v.x), minf(minv.y, v.y), minf(minv.z, v.z))
				maxv = Vector3(maxf(maxv.x, v.x), maxf(maxv.y, v.y), maxf(maxv.z, v.z))
		var spanne: float = maxf(maxv.x - minv.x, maxf(maxv.y - minv.y, maxv.z - minv.z))
		if spanne > 0.05:
			gemessen += 1
		else:
			stumm.append(String(id))
	assert_gt(gemessen, 27, "mindestens 28 Clips bewegen die Knochen (%d)" % gemessen)
	assert_lte(stumm.size(), 3, "hoechstens 3 ohne Bewegung: %s" % str(stumm))


# --- In der Figur ------------------------------------------------------------
func test_figur_haengt_clips_an_und_animiert() -> void:
	if _springen():
		return
	var a := _figur()
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(a.uses_clips(), "Figur nutzt echte Clips")
	var knie: int = a.skeleton.find_bone("shin_l")
	assert_gt(knie, 0, "Knieknochen gefunden")
	# Ueber eine Sekunde laufen lassen und die Drehung im Skelett messen.
	var minx: float = 9.0
	var maxx: float = -9.0
	for i in 90:
		await get_tree().physics_frame
		var e: Vector3 = a.skeleton.get_bone_pose_rotation(knie).get_euler()
		minx = minf(minx, e.x)
		maxx = maxf(maxx, e.x)
	assert_gt(maxx - minx, 0.15,
		"das Knie bewegt sich ueber den Clip (Spanne %.3f rad)" % (maxx - minx))


func test_kette_bleibt_plausibel_mit_clips() -> void:
	if _springen():
		return
	# Der Fehler, den dieser Test festhaelt: lokale Rotationen 1:1 zu kopieren
	# stellte die Kette auf den Kopf — gemessen lag das Becken 1,90 m *ueber*
	# dem Kopf (richtig sind ~1,04 m Abstand Kopf-oben).
	var a := _figur()
	await get_tree().physics_frame
	await get_tree().physics_frame
	for i in 120:
		await get_tree().physics_frame
		var kopf: Vector3 = a.bone_world_position(HumanoidActor.BONE_HEAD)
		var becken: Vector3 = a.bone_world_position(HumanoidActor.BONE_PELVIS)
		assert_gt(kopf.y, becken.y, "Kopf bleibt ueber dem Becken")
		assert_almost_eq(kopf.y - becken.y, 1.02, 0.35,
			"Abstand Kopf-Becken bleibt menschlich")


func test_pistol_shoot_hand_springt_nicht() -> void:
	if _springen():
		return
	var rt := AnimRetarget.new()
	rt.load_source()
	assert_true(rt.play("pistol_shoot"), "Pistol_Shoot spielbar")
	assert_false(rt.is_looping(), "Pistol_Shoot ist ein Einmal-Clip")
	# Der Schuss bewegt den Unterarm, aber das Ende muss in der Naehe des
	# Anfangs liegen (kein Sprung auf die Ruhepose).
	var erst: Quaternion = Quaternion.IDENTITY
	var letzt: Quaternion = Quaternion.IDENTITY
	for i in 31:
		rt._phase = rt.length() * float(i) / 30.0
		var q: Quaternion = Quaternion.from_euler(
			rt.pose().get(&"forearm_r", Vector3.ZERO) as Vector3)
		if i == 0:
			erst = q
		letzt = q
	assert_lt(erst.angle_to(letzt), 1.2,
		"Unterarm springt am Clip-Ende nicht weg (%.2f rad)" % erst.angle_to(letzt))


func test_wache_und_passant_nutzen_dieselbe_quelle() -> void:
	if _springen():
		return
	# Geteilte Daten: die zweite Figur darf nicht erneut 22 ms parsen.
	var a := _figur()
	await get_tree().physics_frame
	var b := _figur()
	await get_tree().physics_frame
	assert_true(a.uses_clips() and b.uses_clips(), "beide Figuren nutzen Clips")
	assert_not_null(a.retarget)
	assert_not_null(b.retarget)
	if a.retarget != null and b.retarget != null:
		assert_eq(a.retarget.resolved.size(), b.retarget.resolved.size(),
			"beide haben dasselbe Mapping")
		assert_eq(a.retarget._quell_ruhe.size(), 13,
			"Ruhepose kommt auch der zweiten Figur an")
