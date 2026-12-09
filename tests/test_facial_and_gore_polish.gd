extends GutTest
## Abnahme fuer Phase B:
##   1. Scitizia-Gesichtsanimation (Sprite-Swap auf allen 55 Figuren + Morphs auf 31 + Sakkaden + Blut)
##   2. ScitiziaBoneModifier (SkeletonModifier3D fuer abgetrennte Gliedmassen & Kopf-Recoil)
##   3. Todeschoreografie + Ragdoll-Modell-Sync + GoreAnatomy-Wunden/CC0-Gibs + get_up()-Reset
##   4. Flache GorePool-Ausrichtung (FACE_Y, billboard_mode == 0.0)
##   5. Spieler-CharacterModel + MuzzleLight + ImpactSparks
##   6. Half-Life-2-Grafik-Upgrades (Fenster-Shader, Wasser-Shader, Sockel/Attika-PBR, BounceLight)

const CHUNK_GEN_SCRIPT := preload("res://scripts/world/chunk_generator.gd")
const ENV_SETUP_SCRIPT := preload("res://scripts/world/world_environment_setup.gd")
const PARK_BUILDER_SCRIPT := preload("res://scripts/world/park_builder.gd")


func _host_model(figur: String) -> Dictionary:
	var host := Node3D.new()
	add_child_autofree(host)
	var cm: CharacterModel = CharacterModel.instance(host, figur, null)
	return {"host": host, "cm": cm}


func test_facial_animator_morph_und_non_morph_scitizia() -> void:
	if not FileAccess.file_exists("res://assets/characters/scitizia/bento.glb"):
		pending("Scitizia-Assets fehlen (Thin-Repo)")
		return
	for figur: String in ["bento", "multidao_01"]:
		var res: Dictionary = _host_model(figur)
		var cm: CharacterModel = res["cm"]
		assert_not_null(cm, "%s laedt mit skelett=null" % figur)
		assert_true(cm.ist_bereit(), "%s ist bereit" % figur)
		assert_not_null(cm.face, "%s hat FacialAnimator" % figur)
		assert_not_null(cm.face._mat, "%s hat Gesichts-ShaderMaterial" % figur)

		cm.face.trigger_pain(0.8, Vector3(0.4, 0.2, 0.0))
		cm.update_face(0.05, "hit", false)
		var mat: ShaderMaterial = cm.face._mat
		assert_eq(int(mat.get_shader_parameter(&"eye_expr")),
			FacialAnimator.EyeExpr.WINCE, "%s zeigt Schmerz-Augen" % figur)
		assert_eq(int(mat.get_shader_parameter(&"mouth_expr")),
			FacialAnimator.MouthExpr.OPEN_TEETH, "%s zeigt Schmerz-Mund" % figur)

		cm.face.add_blood(0.65)
		cm.update_face(0.05, "dead", true)
		assert_eq(int(mat.get_shader_parameter(&"eye_expr")),
			FacialAnimator.EyeExpr.TIRED, "%s zeigt tote Augen" % figur)
		assert_gt(float(mat.get_shader_parameter(&"skin_blood")), 0.3,
			"%s zeigt Gesichtsblut" % figur)

		cm.face.reset()
		cm.update_face(0.05, "idle", false)
		assert_almost_eq(float(mat.get_shader_parameter(&"skin_blood")), 0.0, 0.01,
			"%s setzt Blut nach reset zurueck" % figur)


func test_dismember_bone_modifier_versteckt_kopf_und_resettet() -> void:
	if not FileAccess.file_exists("res://assets/characters/scitizia/bento.glb"):
		pending("Scitizia-Assets fehlen (Thin-Repo)")
		return
	var res: Dictionary = _host_model("bento")
	var cm: CharacterModel = res["cm"]
	assert_not_null(cm._modifier, "ScitiziaBoneModifier am Skelett angehaengt")
	cm.verberge_glied(&"head")
	assert_true(cm._verdeckte_knochen.has("Cabeca"),
		"Kopf-Knochen in _verdeckte_knochen registriert")
	assert_gt(cm._modifier.hidden_indices.size(), 0,
		"Kopf-Knochenindex im Modifier registriert")
	cm.zeige_alle_glieder()
	assert_eq(cm._verdeckte_knochen.size(), 0,
		"zeige_alle_glieder() leert _verdeckte_knochen wieder")
	assert_eq(cm._modifier.hidden_indices.size(), 0,
		"zeige_alle_glieder() leert hidden_indices wieder")


func test_death_animations_posen_und_auswahl() -> void:
	assert_eq(DeathAnimations.pick_for_hit(&"head", Vector3.FORWARD, Vector3.FORWARD),
		DeathAnimations.Kind.HEAD_SNAP_SPIN, "Kopfschuss waehlt HEAD_SNAP_SPIN")
	assert_eq(DeathAnimations.pick_for_hit(&"spine", Vector3.FORWARD, Vector3.FORWARD),
		DeathAnimations.Kind.GUT_COLLAPSE, "Bauchtreffer waehlt GUT_COLLAPSE")
	var p: Dictionary = DeathAnimations.pose(DeathAnimations.Kind.THROAT_CLUTCH, 0.85)
	assert_true(p.has(&"upperarm_l") and p.has(&"head"),
		"THROAT_CLUTCH animiert Arme und Kopf")


func test_gore_anatomy_normiert_cc0_knochen_und_baut_wunden() -> void:
	var stump_arm: MeshInstance3D = GoreAnatomy.create_stump_node(&"upperarm_r", Vector3(0.08, 0.20, 0.08))
	add_child_autofree(stump_arm)
	assert_not_null(stump_arm, "Stumpf wird gebaut")
	assert_gt(stump_arm.get_child_count(), 0, "Stumpf enthaelt herausragenden Knochen")

	var skull_gib: Node3D = GoreAnatomy.create_gib_visual(&"head", Vector3(0.18, 0.22, 0.18))
	add_child_autofree(skull_gib)
	assert_not_null(skull_gib, "Schaedel-Gib gebaut")
	var smesh: Mesh = GoreAnatomy.skull_mesh()
	assert_not_null(smesh, "Schaedel-Mesh gebaut")
	var aabb: AABB = smesh.get_aabb()
	var max_dim: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	assert_lt(max_dim, 0.6,
		"Schaedel-Mesh trotz GLB-Scale 100 auf anatomische Groesse normiert (%.2f m)" % max_dim)

	var torso_wound: Node3D = GoreAnatomy.create_torso_wound()
	add_child_autofree(torso_wound)
	assert_not_null(torso_wound, "Brustwunde mit Rippen gebaut")
	assert_gte(torso_wound.get_child_count(), 5, "Brustwunde zeigt Fleisch, Rippen und Organe")


func test_blood_splat_shader_ist_flach_auf_oberflaeche() -> void:
	var host := Node3D.new()
	add_child_autofree(host)
	GorePool.bind_world(host)
	GorePool.clear_all()
	GorePool.spawn_decal(Vector3(0.0, 0.0, 0.0), Vector3.UP, 0.55)
	assert_gt(GorePool.active_decals, 0, "Blutdecal gespawnt")
	GorePool.clear_all()
	var sh_text: String = FileAccess.get_file_as_string("res://shaders/blood_splat.gdshader")
	assert_true(sh_text.contains("uniform float billboard_mode : hint_range(0.0, 1.0) = 0.0;"),
		"Blutspritzer stehen standardmaessig NICHT senkrecht im Raum")


func after_each() -> void:
	GorePool.clear_all()


func test_humanoid_actor_stagger_ragdoll_sync_und_get_up_reset() -> void:
	var npc := HumanoidActor.new()
	npc.position = Vector3(4.0, 0.0, 4.0)
	add_child_autofree(npc)
	npc.die(Vector3.FORWARD, {"impulse": 15.0, "weapon": "pistol"})
	assert_true(npc.dead, "NPC ist tot")
	if npc.modell != null and npc.modell.ist_bereit():
		assert_false(npc.ragdoll_active,
			"leichter Treffer startet erst kurzen Todes-Taumel")
		for _i in 35:
			await get_tree().physics_frame
		assert_true(npc.ragdoll_active,
			"nach Stagger-Dauer uebernimmt Jolt-Ragdoll innerhalb 0,5 s")
	npc.dismember(&"upperarm_r", Vector3.UP)
	assert_true(npc.is_dismembered(&"upperarm_r"), "Gliedmasse abgetrennt")
	npc.get_up(true)
	assert_false(npc.dead, "get_up belebt NPC wieder")
	assert_false(npc.ragdoll_active, "get_up beendet Ragdoll")
	assert_eq(npc.get_detached_count(), 0, "get_up setzt abgetrennte Gliedmassen zurueck")


func test_spieler_hat_muzzle_flash_und_character_model() -> void:
	var pc := PlayerController.new()
	add_child_autofree(pc)
	await get_tree().process_frame
	var mlight: Node = pc.camera.get_node_or_null("MuzzleLight")
	assert_true(mlight is OmniLight3D, "Spieler hat OmniLight3D-Muendungsfeuer")
	assert_false((mlight as OmniLight3D).shadow_enabled, "Muendungsfeuer bleibt schattenlos")
	var sparks: Node = pc.get_node_or_null("ImpactSparks")
	assert_true(sparks is CPUParticles3D, "Spieler hat Einschlagfunken")
	pc.call("_trigger_muzzle_flash")
	assert_gt((mlight as OmniLight3D).light_energy, 1.0, "Muendungsfeuer leuchtet bei Schuss")


func test_hl2_grafik_shader_wasser_und_radiosity() -> void:
	var win_sh: Shader = load("res://shaders/hl2_window.gdshader") as Shader
	var wat_sh: Shader = load("res://shaders/hl2_water.gdshader") as Shader
	assert_not_null(win_sh, "HL2-Fenstershader existiert")
	assert_not_null(wat_sh, "HL2-Wassershader existiert")

	var env_host := Node3D.new()
	add_child_autofree(env_host)
	ENV_SETUP_SCRIPT.build_into(env_host, false)
	assert_not_null(env_host.get_node_or_null("Sun"), "Sun erstellt")
	var bounce: Node = env_host.get_node_or_null("BounceLight")
	assert_true(bounce is DirectionalLight3D, "Radiosity-BounceLight vorhanden")
	assert_false((bounce as DirectionalLight3D).shadow_enabled, "BounceLight schattenlos")

	var gen: Node = CHUNK_GEN_SCRIPT.new()
	add_child_autofree(gen)
	var wmat: Material = gen.call("_window_material")
	assert_true(wmat is ShaderMaterial, "Fenster nutzen ShaderMaterial")
	var wamat: Material = gen.call("_water_material")
	assert_true(wamat is ShaderMaterial, "Spree-Wasser nutzt ShaderMaterial")
	CHUNK_GEN_SCRIPT.apply_wetness(1.0)
	assert_almost_eq(float((wmat as ShaderMaterial).get_shader_parameter(&"night_amount")),
		1.0, 0.01, "apply_wetness schaltet Nachtfenster an")
	assert_almost_eq(float((wamat as ShaderMaterial).get_shader_parameter(&"night_amount")),
		1.0, 0.01, "apply_wetness schaltet Nachtwasser um")
	CHUNK_GEN_SCRIPT.apply_wetness(0.0)

	var pb: Node = PARK_BUILDER_SCRIPT.new()
	add_child_autofree(pb)
	var pmat: Material = pb.call("_water_material")
	assert_true(pmat is ShaderMaterial, "Parkgewaesser nutzen HL2-Wassershader")
