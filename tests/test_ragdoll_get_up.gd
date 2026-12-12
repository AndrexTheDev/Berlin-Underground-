extends GutTest
## Abnahme-Test 0a: "Treffer -> Ragdoll -> get_up -> weiterlaufen".
##
## Vorher gab es nur zwei Zustaende: leben (stehen) oder tot (Ragdoll, bleibt
## liegen). Ein Schuss ins Bein war damit entweder harmlos oder endgueltig.
## `LocomotionState.get_up()` kannte den Uebergang `death -> get_up` schon,
## aber `HumanoidActor` hatte keine Methode, die ihn ausloest: gemessen blieb
## `ragdoll_active` nach einem Nichttod-Treffer fuer immer false, und es gab
## keinen Weg, aus einem laufenden Ragdoll wieder herauszukommen.
##
## Geprueft wird die ganze Kette: umwerfen, liegen, aufstehen, weiterlaufen —
## und dass die Figur dabei nicht durch den Boden faellt.

const FLOOR_SIZE := 200.0


func _world() -> Node3D:
	var world := Node3D.new()
	add_child_autofree(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(FLOOR_SIZE, 1, FLOOR_SIZE)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	world.add_child(floor_body)
	return world


func _actor(world: Node3D, pos: Vector3) -> HumanoidActor:
	var a := HumanoidActor.new()
	world.add_child(a)
	a.global_position = pos
	return a


func test_knockdown_statt_tod_bei_angeschlagener_figur() -> void:
	var world := _world()
	var a := _actor(world, Vector3(0, 1.2, 0))
	await get_tree().physics_frame
	# 40 von 100 HP = 40 % — unter der Schwelle von 45 %.
	a.health = 40.0
	assert_false(a.is_dead(), "Figur lebt")
	var umgeworfen: bool = a.knock_down(Vector3(1, 0.5, 0), {"impulse": 40.0})
	assert_true(umgeworfen, "angeschlagene Figur wird umgeworfen")
	assert_true(a.is_knocked_down(), "Zustand ist 'liegt'")
	assert_true(a.ragdoll_active, "Ragdoll laeuft")
	assert_false(a.is_dead(), "aber sie ist nicht tot")


func test_gesunde_figur_wird_nicht_umgeworfen() -> void:
	var world := _world()
	var a := _actor(world, Vector3(0, 1.2, 0))
	await get_tree().physics_frame
	# Volle HP: ein Streifschuss soll niemanden hinlegen.
	assert_false(a.knock_down(Vector3(1, 0.5, 0)), "volle HP -> kein Sturz")
	assert_false(a.ragdoll_active, "kein Ragdoll")
	assert_false(a.is_knocked_down(), "steht weiter")


func test_tote_figur_wird_nicht_umgeworfen() -> void:
	var world := _world()
	var a := _actor(world, Vector3(0, 1.2, 0))
	await get_tree().physics_frame
	a.health = 20.0
	a.die(Vector3.UP, {"impulse": 20.0})
	assert_true(a.is_dead(), "tot")
	assert_false(a.knock_down(Vector3.UP), "eine Leiche wird nicht umgeworfen")


func test_aufstehen_nach_abgelaufener_sturzzeit() -> void:
	var world := _world()
	var a := _actor(world, Vector3(4, 1.2, 4))
	await get_tree().physics_frame
	a.health = 40.0
	assert_true(a.knock_down(Vector3(1, 0.6, 0), {"impulse": 30.0}), "umgeworfen")
	assert_true(a.ragdoll_active, "Ragdoll laeuft")
	# Sturzzeit + Aufstehzeit abwarten (1,6 s + 0,9 s). Mit Reserve.
	var sekunden: float = HumanoidActor.RAGDOLL_KNOCKDOWN_TIME \
		+ HumanoidActor.GETUP_TIME + 1.2
	for i in int(sekunden * 60.0):
		await get_tree().physics_frame
	assert_false(a.ragdoll_active, "Ragdoll ist beendet")
	assert_false(a.is_knocked_down(), "liegt nicht mehr")
	assert_false(a.is_dead(), "und lebt")
	assert_gt(a.health, 0.0, "mit HP > 0 (kein Scheintod)")
	assert_gt(a.global_position.y, -2.0,
		"steht ueber dem Boden (y = %.2f)" % a.global_position.y)


func test_nach_dem_aufstehen_wird_wieder_gelaufen() -> void:
	var world := _world()
	var a := _actor(world, Vector3(-6, 1.2, 0))
	await get_tree().physics_frame
	a.health = 40.0
	assert_true(a.knock_down(Vector3(0, 1, 0), {"impulse": 20.0}), "umgeworfen")
	for i in int((HumanoidActor.RAGDOLL_KNOCKDOWN_TIME
			+ HumanoidActor.GETUP_TIME + 0.6) * 60.0):
		await get_tree().physics_frame
	var start: Vector3 = a.global_position
	# Weiterlaufen: der Passant bekommt ein Ziel in der Naehe.
	for i in 180:
		await get_tree().physics_frame
	var d: float = Vector2(a.global_position.x - start.x,
		a.global_position.z - start.z).length()
	assert_gt(d, 0.4, "die Figur bewegt sich nach dem Aufstehen wieder (%.2f m)" % d)
	assert_false(a.ragdoll_active, "ohne erneuten Ragdoll")


func test_knochen_fallen_beim_sturz_nicht_durch_den_boden() -> void:
	var world := _world()
	var a := _actor(world, Vector3(0, 1.2, 10))
	await get_tree().physics_frame
	a.health = 40.0
	assert_true(a.knock_down(Vector3(1, 0.2, 0), {"impulse": 60.0}), "umgeworfen")
	var tiefster: float = 999.0
	for i in 90:
		await get_tree().physics_frame
		for bone: Variant in a.bone_bones.values():
			var pb: PhysicalBone3D = bone
			if pb != null and is_instance_valid(pb):
				tiefster = minf(tiefster, pb.global_position.y)
	assert_gt(tiefster, -1.5,
		"kein Knochen unter dem Boden (tiefster: %.2f m)" % tiefster)


func test_aufsteh_pose_geht_von_der_hocke_in_den_stand() -> void:
	# Die prozedurale Aufsteh-Pose muss sich ueber die Zeit aendern, sonst ist
	# "get_up" nur ein Etikett: gemessen war `role` in `AnimProcedural` nicht
	# enthalten und die Figur stand beim Aufstehen still.
	var anfang: Dictionary = AnimProcedural.get_up_pose(0.0)
	var ende: Dictionary = AnimProcedural.get_up_pose(1.0)
	var thigh_a: Vector3 = anfang[&"thigh_l"]
	var thigh_e: Vector3 = ende[&"thigh_l"]
	assert_gt(absf(thigh_a.x), 0.5, "am Anfang ist die Huefte stark gebeugt")
	assert_almost_eq(thigh_e.x, 0.0, 0.01, "am Ende steht die Figur gerade")
	var mitte: Dictionary = AnimProcedural.get_up_pose(0.5)
	var thigh_m: Vector3 = mitte[&"thigh_l"]
	assert_lt(absf(thigh_m.x), absf(thigh_a.x), "in der Mitte schon weniger")
	assert_gt(absf(thigh_m.x), absf(thigh_e.x), "aber noch nicht ganz aufrecht")


func test_explosiver_tod_startet_ragdoll_sofort() -> void:
	var world := _world()
	var a := _actor(world, Vector3(2, 1.2, -6))
	await get_tree().physics_frame
	a.die(Vector3.UP, {"impulse": 30.0, "source": &"explosion"})
	assert_true(a.is_dead(), "Explosion toetet die Figur")
	assert_true(a.ragdoll_active, "Explosiver Tod startet das Ragdoll sofort")
	assert_false(a.get("_death_anim_active"), "Keine vorgelagerte Sterbe-Choreografie")


func test_wiederbelebung_aus_dem_tod() -> void:
	var world := _world()
	var a := _actor(world, Vector3(0, 1.2, -8))
	await get_tree().physics_frame
	a.health = 5.0
	a.die(Vector3.UP, {"impulse": 10.0})
	for i in 30:
		await get_tree().physics_frame
	assert_true(a.is_dead(), "tot")
	assert_true(a.ragdoll_active, "Ragdoll der Leiche")
	assert_true(a.get_up(true), "get_up(force) weckt die Figur")
	assert_false(a.is_dead(), "lebt wieder")
	assert_false(a.ragdoll_active, "Ragdoll beendet")
	assert_gt(a.health, 0.0, "mit Restleben (%.0f HP)" % a.health)
	assert_false(a.get_up(), "ohne force geht es nicht aus dem Stand")
