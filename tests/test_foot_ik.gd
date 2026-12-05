extends GutTest
## Fuss-IK: Was ist gebaut, was wirkt — und was (noch) nicht.
##
## Der Abnahmepunkt aus ROADMAP 0a war "Fuss bleibt auf einer Treppenstufe
## stehen, gemessene Abweichung < 2 cm". Dieses Ziel ist **nicht** erreicht.
## Was hier steht, ist der Unterbau: ein echter Fussknochen im Skelett und eine
## belastbare Fusshoehen-Messung aus den Clips. Beides fehlte vorher komplett —
## ohne Fussknochen war "steht der Fuss am Boden" gar nicht messbar.
##
## Gemessen (dieser Lauf, Figur auf einer 40x40-Platte):
##   ohne IK-Anbindung: tiefster Fuss 0,358 m ueber dem Boden
##   mit der (wieder entfernten) Absenkung: 0,349 m — 9 mm, wirkungslos
## Deshalb ist die Absenkung NICHT im Physics-Tick. Was hilft, ist offen.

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


func test_figur_steht_auf_dem_boden_aber_fuesse_schweben() -> void:
	# Das ist der **offene** Punkt, ausdruecklich als Messung festgehalten:
	# die Kapsel steht auf dem Boden, der Fuss haengt 0,35 m darueber. Der Test
	# dokumentiert den Ist-Zustand, damit der Abnahmepunkt nicht als erledigt
	# durchgeht, und schlaegt fehl, sobald sich etwas messbar verbessert.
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
		for b: StringName in [HumanoidActor.BONE_FOOT_L, HumanoidActor.BONE_FOOT_R]:
			tief = minf(tief, a.bone_world_position(b).y)
	# 0,35 m gemessen. Die Schranke ist bewusst weit: sie soll den Befund
	# festhalten, nicht eine Zielgroesse vortaeuschen.
	assert_lt(tief, 0.40, "tiefster Fuss unter 0,40 m (gemessen %.3f)" % tief)
	assert_gt(tief, 0.05, "und noch NICHT auf dem Boden (gemessen %.3f) — Fuss-IK offen" % tief)
