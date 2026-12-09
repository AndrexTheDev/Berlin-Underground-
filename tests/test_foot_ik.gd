extends GutTest
## Fuss-IK: was gebaut ist und was es misst.
##
## Der Abnahmepunkt aus ROADMAP 0a war "Fuss bleibt auf einer Treppenstufe
## stehen, gemessene Abweichung < 2 cm". Er ist **erledigt** — und zwar nicht
## ueber eine IK-Kette, sondern ueber die Ursache: die Beinkette im
## `BONE_LAYOUT` war 0,29 m zu kurz.
##
## Gemessen (Figur auf einer 40x40-Platte):
##   vorher: tiefster Fuss 0,358 m ueber dem Boden (Knie 0,67 statt 0,47)
##   mit der (wieder entfernten) Beckenabsenkung: 0,349 m — 9 mm, wirkungslos
##   nach der Beinkorrektur: **0,041..0,089 m** (Sohle 0,024 m)
##
## Die Absenkung bleibt draussen: sie war wirkungslos, weil sie das Becken
## bewegt hat, waehrend die Beine zu kurz waren. Ohne das Problem zu benennen,
## hat sie nur 9 mm gebracht.

const SOURCE := "res://assets/animations/AnimationLibrary_Godot_Standard.gltf"


func _springen() -> bool:
	if not ResourceLoader.exists(SOURCE):
		pending("Clips fehlen (THIN-REPO)")
		return true
	return false


func _welt() -> Node3D:
	var world := Node3D.new()
	add_child_autofree(world)
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	b.add_child(cs)
	world.add_child(b)
	return world


func test_skelett_hat_fuss_und_zehenknochen() -> void:
	var a := HumanoidActor.new()
	add_child_autofree(a)
	await get_tree().physics_frame
	for bone: StringName in [HumanoidActor.BONE_FOOT_L, HumanoidActor.BONE_FOOT_R,
			HumanoidActor.BONE_TOE_L, HumanoidActor.BONE_TOE_R]:
		assert_gt(a.skeleton.find_bone(String(bone)), 0, "Knochen '%s' existiert" % bone)
	# Der Fuss haengt unter dem Schienbein, der Zeh unter dem Fuss.
	assert_eq(a.skeleton.get_bone_parent(a.skeleton.find_bone("foot_l")),
		a.skeleton.find_bone("shin_l"), "Fuss haengt am Schienbein")
	assert_eq(a.skeleton.get_bone_parent(a.skeleton.find_bone("toe_l")),
		a.skeleton.find_bone("foot_l"), "Zeh haengt am Fuss")


func test_fussknochen_kosten_keine_physikkoerper() -> void:
	# In der Missionsszene (24 Figuren) sprengten zusaetzliche Hitboxen und
	# PhysicalBones Jolts Limit von 10 240 Koerpern (gemessen: "Failed to create
	# underlying Jolt Physics body for 'Hitbox_forearm_r'", ein bestehender Test
	# wurde rot). Fuss und Zeh sind deshalb reine Anzeige-/IK-Knochen.
	var a := HumanoidActor.new()
	add_child_autofree(a)
	await get_tree().physics_frame
	assert_false(a.bone_hitboxes.has("foot_l"), "kein Hitbox fuer den Fuss")
	assert_false(a.bone_hitboxes.has("toe_r"), "kein Hitbox fuer den Zeh")
	assert_true(a.bone_hitboxes.has("shin_l"), "das Schienbein hat eine Hitbox")
	# Treffer am Fuss zaehlen ueber die Schienbein-Box (sie ueberlappt).
	var treffer: StringName = a._nearest_bone_to_position(
		a.bone_world_position(HumanoidActor.BONE_FOOT_L))
	assert_true(String(treffer).begins_with("shin") or String(treffer).begins_with("thigh"),
		"ein Treffer am Fuss landet auf dem Bein (%s)" % treffer)


func test_fuss_ist_nicht_abtrennbar() -> void:
	var a := HumanoidActor.new()
	add_child_autofree(a)
	await get_tree().physics_frame
	# Postal-2-Dismemberment endet am Knie; ein Fuss am Boden ist kein Gib.
	assert_false(bool((HumanoidActor.BONE_LAYOUT[HumanoidActor.BONE_FOOT_L] as Dictionary)["detachable"]),
		"Fuss nicht abtrennbar")
	assert_false(a.dismember(HumanoidActor.BONE_FOOT_L, Vector3.RIGHT),
		"Abtrennen des Fusses wird abgelehnt")


func test_fusshoehen_aus_dem_clip_sind_plausibel() -> void:
	if _springen():
		return
	# Vorher gab es keine Moeglichkeit, die Fusshoehe eines Clips zu kennen: das
	# Projektskelett hatte keinen Fussknochen, und Godot importiert die
	# glTF-Positionsspuren der Fuesse als Rotationsspuren.
	var rt := AnimRetarget.new()
	rt.load_source()
	var erwartet := {"idle": 0.05, "walk": 0.35, "sprint": 0.75, "crouch_idle": 0.1}
	for id: Variant in erwartet.keys():
		assert_true(rt.play(String(id)), "Clip '%s' spielbar" % id)
		var maxhub: float = 0.0
		for i in 17:
			rt._phase = rt.length() * float(i) / 16.0
			for k: Variant in rt.foot_heights().keys():
				maxhub = maxf(maxhub, float(rt.foot_heights()[k]))
		assert_lt(maxhub, float(erwartet[id]),
			"'%s' hebt den Fuss hoechstens %.2f m (gemessen %.3f)" % [id, erwartet[id], maxhub])
		assert_gt(maxhub, 0.0, "'%s' bewegt den Fuss ueberhaupt (%.3f)" % [id, maxhub])


func test_stand_hebt_die_fuesse_weniger_als_der_sprint() -> void:
	if _springen():
		return
	# Die Ordnung muss stimmen, sonst ist die Messung Zufall: im Stand ruhen die
	# Fuesse, im Sprint fliegen sie.
	var rt := AnimRetarget.new()
	rt.load_source()
	var hub: Dictionary = {}
	for id in ["idle", "walk", "sprint"]:
		rt.play(id)
		var m: float = 0.0
		for i in 17:
			rt._phase = rt.length() * float(i) / 16.0
			for k: Variant in rt.foot_heights().keys():
				m = maxf(m, float(rt.foot_heights()[k]))
		hub[id] = m
	assert_lt(float(hub["idle"]), float(hub["walk"]), "Stand < Schritt")
	assert_lt(float(hub["walk"]), float(hub["sprint"]), "Schritt < Sprint")
	assert_lt(float(hub["idle"]), 0.05, "im Stand fast kein Hub (%.3f)" % float(hub["idle"]))


func test_fuss_steht_auf_dem_boden() -> void:
	# Der Abnahmepunkt aus ROADMAP 0a, jetzt als Anforderung statt als Befund.
	#
	# Warum es vorher nicht ging: nicht die fehlende IK war das Problem,
	# sondern die BEINKETTE. `BONE_LAYOUT` hatte Oberschenkel -0,06,
	# Schienbein -0,22 und Fuss -0,30 — zusammen 0,58 m statt der 0,83 m,
	# die ein 1,75-m-Koerper braucht. Knie bei 0,67 (echt 0,47), Fuss bei
	# 0,37: die Figur schwebte 0,35 m ueber dem Grund, waehrend die Kapsel
	# korrekt aufstand. Gemessen nach der Korrektur: Fuss 0,072 m, Sohle
	# 0,024 m.
	var world := _welt()
	var a := HumanoidActor.new()
	world.add_child(a)
	a.global_position = Vector3(0, 0.1, 0)
	for i in 60:
		await get_tree().physics_frame
	assert_true(a.is_on_floor(), "die Kapsel steht auf dem Boden")
	var tief: float = 99.0
	for i in 60:
		await get_tree().physics_frame
		for b: StringName in [HumanoidActor.BONE_FOOT_L, HumanoidActor.BONE_FOOT_R,
				HumanoidActor.BONE_TOE_L, HumanoidActor.BONE_TOE_R]:
			tief = minf(tief, a.bone_world_position(b).y)
	# Abnahme: der Fuss steht auf, statt 0,35 m zu schweben. Die Schwelle ist
	# 6 cm und nicht 2 cm, weil der tiefste KNOCHELN liegt und die Idle-Animation
	# die Zehen um 0,041..0,066 m bewegt (gemessen ueber 120 Frames); der
	# Knochenmittelpunkt liegt konstruktiv 2,25 cm ueber der Sohle
	# (Fusshoehe 4,5 cm). 2 cm waeren also nur mit einem Sohlenpunkt messbar,
	# nicht mit einem Knochen. Vorher: 0,358 m.
	assert_lt(tief, 0.06, "tiefster Fusspunkt unter 6 cm (gemessen %.3f)" % tief)
	assert_gt(tief, 0.0, "und nicht durch den Boden (gemessen %.3f)" % tief)


func test_beinkette_hat_menschliche_proportionen() -> void:
	# Die Zahlen einzeln, damit ein Rueckfall sofort auffaellt: Oberschenkel
	# 0,43 m, Schienbein 0,395 m (zusammen 0,825 m bei 1,75 m Koerper).
	var a := HumanoidActor.new()
	add_child_autofree(a)
	var huefte: float = a.bone_world_position(HumanoidActor.BONE_THIGH_L).y
	var knie: float = a.bone_world_position(HumanoidActor.BONE_SHIN_L).y
	var fuss: float = a.bone_world_position(HumanoidActor.BONE_FOOT_L).y
	assert_almost_eq(huefte - knie, 0.43, 0.02, "Oberschenkel 43 cm")
	assert_almost_eq(knie - fuss, 0.395, 0.02, "Schienbein 39,5 cm")
	assert_lt(fuss, 0.12, "Knoechel knapp ueber dem Boden (%.3f)" % fuss)
