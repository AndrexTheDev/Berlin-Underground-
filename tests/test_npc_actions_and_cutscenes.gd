extends GutTest
## Tests fuer GTA-5-Animationsbibliothek (`NpcActionLibrary`), Knochenraum-
## Delta-Layering auf Scitizia (`ScitiziaBoneModifier`), Hand-Props (`NpcPropHelper`),
## Alltags-/Panik-Verhalten (`NpcBehaviorController`) und Live-World-Cutscenes
## (`CutsceneDirector`).


func test_action_library_has_rich_categories_and_valid_poses() -> void:
	var ids: Array[String] = NpcActionLibrary.all_action_ids()
	assert_gte(ids.size(), 60, "Mindestens 60 systematische NPC/Cutscene-Aktionen")
	for cat: String in ["locomotion", "street", "sit_rest", "social", "nightlife_work", "combat", "traversal"]:
		var cat_ids: Array[String] = NpcActionLibrary.actions_in_category(cat)
		assert_gt(cat_ids.size(), 0, "Kategorie '%s' ist gefuellt" % cat)
	for aid: String in ids:
		var ev: Dictionary = NpcActionLibrary.evaluate(aid, 0.65, 1.2, 0.3)
		assert_false(String(ev.get("base_clip", "")).is_empty(), "Aktion '%s' hat base_clip" % aid)
		var bones: Dictionary = ev.get("bones", {}) as Dictionary
		for bk: Variant in bones.keys():
			var v: Vector3 = bones[bk] as Vector3
			assert_true(v.is_finite(), "Knochenwinkel fuer '%s.%s' ist endlich" % [aid, String(bk)])


func test_scitizia_bone_modifier_character_space_layering() -> void:
	if not ResourceLoader.exists(CharacterModel.BASIS_PFAD + "multidao_01.glb"):
		pass_test("Thin-Repo ohne Scitizia-GLB: Uebersprungen")
		return
	var host := Node3D.new()
	add_child_autofree(host)
	var cm: CharacterModel = CharacterModel.instance(host, "multidao_01", null)
	assert_not_null(cm, "Scitizia CharacterModel instanziiert")
	await get_tree().process_frame

	var sk: Skeleton3D = cm.get_modell_skeleton()
	assert_not_null(sk, "Scitizia Skeleton3D vorhanden")
	var hip_idx: int = sk.find_bone("Quadril")
	var arm_idx: int = sk.find_bone("Braco_D")
	var thigh_idx: int = sk.find_bone("Coxa_D")
	assert_gte(hip_idx, 0)
	assert_gte(arm_idx, 0)
	assert_gte(thigh_idx, 0)

	# Live-Pose waehrend Skeleton3D.skeleton_updated erfassen (bevor Skeleton3D
	# am Frame-Ende die Vor-Modifier-Backup-Pose fuer den naechsten Tick herstellt).
	var captured := {"arm": Quaternion.IDENTITY, "hip_y": 0.0, "ticks": 0}
	sk.skeleton_updated.connect(func() -> void:
		captured["arm"] = sk.get_bone_pose_rotation(arm_idx)
		captured["hip_y"] = sk.get_bone_pose_position(hip_idx).y
		captured["ticks"] = int(captured["ticks"]) + 1
	)

	# 1) Upper-Body-only Overlay waehrend Gehen (`andar`): rechter Arm bewegt,
	#    Beine bleiben vom Walk-Clip unberuehrt!
	var walk_eval: Dictionary = NpcActionLibrary.evaluate("walk_phone_call", 0.5, 0.8)
	assert_true(bool(walk_eval.get("upper_only", false)), "walk_phone_call ist upper_only")
	cm.apply_action_pose(walk_eval, 1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var rot_phone: Quaternion = captured["arm"]
	cm.clear_action_pose()
	cm.spiele_clip("andar")
	await get_tree().process_frame
	await get_tree().process_frame
	var rot_plain: Quaternion = captured["arm"]
	assert_gt(int(captured["ticks"]), 0, "Skeleton3D.skeleton_updated wurde ausgeloest")
	assert_gt(rot_phone.angle_to(rot_plain), 0.35,
		"Handy-am-Ohr Overlay dreht Scitizia-Oberarm deutlich im Charakterraum")

	# 2) Ganzkoerper-Hocke (`crouch_hide`) verschiebt Quadril sauber ohne Akkumulation
	var rest_hip_y: float = sk.get_bone_rest(hip_idx).origin.y
	var crouch_eval: Dictionary = NpcActionLibrary.evaluate("crouch_hide", 0.4, 0.0)
	cm.apply_action_pose(crouch_eval, 1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var y1: float = float(captured["hip_y"])
	await get_tree().process_frame
	var y2: float = float(captured["hip_y"])
	assert_lt(y1, rest_hip_y - 0.20, "Hocke senkt Scitizia-Huefte merklich ab")
	assert_almost_eq(y1, y2, 0.02, "Hueft-Offset akkumuliert NICHT ueber Frames")


func test_npc_behavior_and_prop_helper_transitions() -> void:
	var npc := HumanoidActor.new()
	add_child_autofree(npc)
	await get_tree().process_frame
	npc.play_action("idle_phone_call", 2.0, false)
	for _i in 3:
		await get_tree().physics_frame
	assert_eq(npc.active_action, "idle_phone_call", "HumanoidActor fuehrt Aktionspose aus")
	assert_eq(npc.behavior.prop_helper.current_prop(), "phone", "Handy-Requisite in der Hand")

	npc.behavior.stop_action(true)
	npc.is_surrendering = true
	await get_tree().physics_frame
	assert_eq(npc.active_action, "surrender_hands_up", "Uebergaenge zu Ergeben-Animation")

	npc.is_surrendering = false
	npc.is_panicked = true
	npc.velocity = Vector3(3.0, 0.0, 0.0)
	await get_tree().physics_frame
	assert_eq(npc.active_action, "run_panic", "Panik schaltet auf Panik-Laufanimation")


func test_cutscene_catalog_presets_are_complete() -> void:
	var anchor_pos := Vector3(17.0, 0.0, -42.0)
	var ids: Array[String] = CutsceneDirector.list_cutscenes()
	assert_gte(ids.size(), 5, "Der Katalog enthält fünf bekannte Presets")
	for cutscene_id: String in ids:
		var preset: Dictionary = CutsceneCatalog.build_preset(cutscene_id, anchor_pos)
		assert_eq(String(preset.get("id", "")), cutscene_id)
		assert_eq(preset.get("anchor", Vector3.INF), anchor_pos)
		assert_gt((preset.get("camera_shots", []) as Array).size(), 0)
		assert_gt((preset.get("events", []) as Array).size(), 0)
	assert_true(CutsceneCatalog.build_preset("missing_preset", anchor_pos).is_empty())


func test_cutscene_director_plays_locks_player_and_restores_control() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	var player := PlayerController.new()
	world.add_child(player)
	await get_tree().process_frame

	var dir := CutsceneDirector.new()
	world.add_child(dir)
	dir.setup(player, world)
	assert_gte(CutsceneDirector.list_cutscenes().size(), 5, "Mindestens 5 Cutscenes im Katalog")

	var ok: bool = dir.play_cutscene_id("alex_intro", player.global_position)
	assert_true(ok, "Cutscene 'alex_intro' startet")
	assert_true(dir.is_playing(), "Cutscene aktiv")
	assert_true(player.cutscene_locked, "Spieler waehrend Cutscene gesperrt")
	for _i in 4:
		await get_tree().process_frame
	assert_true(dir._cam.current, "Cutscene-Kamera ist aktiv")

	dir.skip()
	await get_tree().process_frame
	assert_false(dir.is_playing(), "Cutscene nach Skip sauber beendet")
	assert_false(player.cutscene_locked, "Spielersteuerung wieder freigegeben")
	assert_true(player.get_camera().current, "Spielerkamera wiederhergestellt")
