extends GutTest
## Automatisierte Abnahme fuer die kombinierte Asset-, Grafik- & Animations-Pipeline
## (Batches 1..4): Blender-Shared-Rig-Clips, 1x Spieler-AnimationTree, geteilte
## AnimationLibrary ohne NPC-AnimationTree, Tuer-/Rad-/Karosseriedynamik.


func test_batch1_player_has_single_animation_tree_and_blendspace() -> void:
	var w := Node3D.new()
	add_child_autofree(w)
	var p := PlayerController.new()
	w.add_child(p)
	await get_tree().physics_frame
	await get_tree().physics_frame

	assert_not_null(p.anim_ctrl, "PlayerAnimationController ist initialisiert")
	assert_true(p.anim_ctrl.is_ready(), "PlayerAnimationTree aktiv und bereit")
	var trees: Array = p.find_children("*", "AnimationTree", true, false)
	assert_eq(trees.size(), 1, "Exakt 1x AnimationTree am Spieler")

	var sk: Skeleton3D = p._spieler_modell.get_modell_skeleton()
	var coxa_i: int = sk.find_bone("Coxa_E")
	assert_gte(coxa_i, 0, "Coxa_E am Spielermodell vorhanden")
	var rot_idle: Quaternion = sk.get_bone_pose_rotation(coxa_i)
	for _i: int in 14:
		p.velocity = Vector3(0.0, 0.0, -5.2)
		p.call("_update_player_visual", 0.0167)
		await get_tree().process_frame
	var blend_pos: float = float(p.anim_ctrl.tree.get("parameters/locomotion/blend_position"))
	assert_gt(blend_pos, 0.25, "BlendSpace1D blend_position steigt beim Laufen (%.2f)" % blend_pos)
	var rot_walk: Quaternion = sk.get_bone_pose_rotation(coxa_i)
	assert_gt(rot_idle.angle_to(rot_walk), 0.03, "Laufanimation bewegt Oberschenkel-Knochen")

	# Oberkoerper-OneShot beim Schiessen/Schlagen ohne Fehler
	assert_true(p.anim_ctrl.trigger_upper_action("shoot_recoil"), "OneShot shoot_recoil ausloesbar")
	assert_true(p.anim_ctrl.trigger_upper_action("melee_jab"), "OneShot melee_jab ausloesbar")


func test_batch1_shared_gta_library_reused_without_npc_animation_tree() -> void:
	var w := Node3D.new()
	add_child_autofree(w)
	var a := HumanoidActor.new()
	a.figur_id = "rosa"
	var b := HumanoidActor.new()
	b.figur_id = "piloto_h01"
	w.add_child(a)
	w.add_child(b)
	await get_tree().physics_frame

	assert_eq(a.find_children("*", "AnimationTree", true, false).size(), 0,
		"NPC A besitzt KEINEN AnimationTree")
	assert_eq(b.find_children("*", "AnimationTree", true, false).size(), 0,
		"NPC B besitzt KEINEN AnimationTree")
	var ap_a: AnimationPlayer = a.modell.get_player()
	var ap_b: AnimationPlayer = b.modell.get_player()
	assert_true(ap_a.has_animation_library(&"gta"), "NPC A hat geteilte gta-Library")
	assert_true(ap_b.has_animation_library(&"gta"), "NPC B hat geteilte gta-Library")
	assert_eq(ap_a.get_animation_library(&"gta"), ap_b.get_animation_library(&"gta"),
		"Beide NPCs teilen exakt dieselbe AnimationLibrary-Resource")
	assert_eq(a.modell.gta_clips().size(), 18, "18 geteilte GTA-Clips verfuegbar")


func test_batch1_vehicle_kinematic_wheels_body_dynamics_and_door_tween() -> void:
	var w := Node3D.new()
	add_child_autofree(w)
	var car := VehicleController.new()
	car.skin = &"civilian"
	w.add_child(car)
	car.global_position = Vector3.ZERO
	car.set_kinematic_traffic(true)
	car.set_route(PackedVector3Array([
		Vector3(8.0, 0.0, -6.0),
		Vector3(16.0, 0.0, -18.0),
		Vector3(24.0, 0.0, -4.0),
	]), 11.0)
	await get_tree().physics_frame
	for _i: int in 18:
		await get_tree().physics_frame

	var rad_x: float = car._rad_knoten[0].rotation.x if not car._rad_knoten.is_empty() else 0.0
	assert_gt(absf(rad_x), 0.1, "Kinematisches Verkehrsauto dreht Raeder (rot.x=%.2f)" % rad_x)
	assert_gt(absf(car._body_visual.rotation.z), 0.002,
		"Karosserie wankt in Kurvenfahrt (roll=%.4f)" % car._body_visual.rotation.z)

	assert_not_null(car._driver_door_pivot, "Fahrertuer-Pivot vorhanden")
	car.animate_door_swing(true)
	for _i: int in 8:
		await get_tree().process_frame
	assert_lt(car._driver_door_pivot.rotation.y, -0.25,
		"Fahrertuer schwingt ueber Scharnier-Tween nach aussen (%.2f rad)" % car._driver_door_pivot.rotation.y)


func test_batch2_npc_distance_lod_throttles_and_pauses() -> void:
	var w := Node3D.new()
	add_child_autofree(w)
	var p := PlayerController.new()
	w.add_child(p)
	p.global_position = Vector3.ZERO
	var npc := HumanoidActor.new()
	w.add_child(npc)
	npc.global_position = Vector3(5.0, 0.0, 0.0)
	await get_tree().physics_frame
	assert_eq(npc.lod_tier, 0, "Naher NPC im vollen LOD-Tier 0")
	assert_false(npc.modell.is_lod_paused(), "Naher NPC spielt Animation ab")

	npc.global_position = Vector3(92.0, 0.0, 0.0)
	npc._lod_refresh_t = 0.0
	await get_tree().physics_frame
	assert_eq(npc.lod_tier, 2, "Ferner NPC (>65 m) wechselt in LOD-Tier 2")
	assert_true(npc.modell.is_lod_paused(), "Ferner NPC pausiert Animation fuer iGPU/RAM-Budget")


func test_batch2_npc_smooth_steering_and_curve_banking() -> void:
	var w := Node3D.new()
	add_child_autofree(w)
	var npc := HumanoidActor.new()
	w.add_child(npc)
	npc.global_position = Vector3.ZERO
	await get_tree().physics_frame
	npc.set_nav_direction(Vector3(1.0, 0.0, 0.0), 1.4)
	for _i: int in 4:
		await get_tree().physics_frame
	var root_n: Node3D = npc.modell.get_root_node()
	assert_gt(absf(npc.rotation.y), 0.15, "Sanftes Lenken dreht NPC Richtung Nav-Vektor")
	assert_gt(absf(root_n.rotation.z), 0.002,
		"Kurven-Banking neigt NPC sichtbar (roll=%.4f)" % root_n.rotation.z)


func test_batch2_nightlife_actor_stub_uses_shared_gta_and_lod() -> void:
	var w := Node3D.new()
	add_child_autofree(w)
	var stub := NightlifeCrowd.ActorStub.new()
	w.add_child(stub)
	await get_tree().physics_frame
	assert_eq(stub.find_children("*", "AnimationTree", true, false).size(), 0,
		"Club-Gast besitzt keinen AnimationTree")
	assert_not_null(stub._ap, "Club-Gast hat AnimationPlayer")
	if stub._ap != null:
		assert_true(stub._ap.has_animation_library(&"gta"),
			"Club-Gast bindet geteilte gta-AnimationLibrary ein")


func test_batch3_animated_boar_and_squirrel_clips() -> void:
	for k: String in ["boar", "squirrel"]:
		var cfg: Dictionary = CityLifeDirector.ANIMAL_MODELS.get(k, {}) as Dictionary
		var pth: String = String(cfg.get("path", ""))
		assert_true(ResourceLoader.exists(pth), "Animiertes Tier existiert: %s" % pth)
		var ps: PackedScene = load(pth) as PackedScene
		assert_not_null(ps, "Tier-Scene ladbar: %s" % k)
		var inst: Node3D = ps.instantiate() as Node3D
		add_child_autofree(inst)
		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		assert_not_null(ap, "Tier '%s' besitzt AnimationPlayer" % k)
		if ap != null:
			var clips: PackedStringArray = ap.get_animation_list()
			assert_gte(clips.size(), 3, "Tier '%s' hat Idle/Walk/Run Clips (%d)" % [k, clips.size()])


func test_batch3_shared_sign_textures_and_transit_displays() -> void:
	for fn: String in ["bvg_stop_sign.png", "bvg_daisy_display.png",
			"berlin_street_sign.png", "ampelmann_atlas.png"]:
		var p: String = "res://assets/textures/shared/signs/" + fn
		assert_true(ResourceLoader.exists(p), "2D-Schild/Display vorhanden: %s" % fn)
	var tv := TransitVehicle.new()
	add_child_autofree(tv)
	tv.setup({
		"kind": TransitVehicle.Kind.BUS,
		"line_id": "100",
		"stops": [
			{"name": "Alex", "pos": Vector3.ZERO, "wait_sec": 2.0},
			{"name": "Zoo", "pos": Vector3(0, 0, -40), "wait_sec": 2.0},
		],
	})
	var mon: MeshInstance3D = tv.find_child("InteriorRouteMonitor", true, false) as MeshInstance3D
	assert_not_null(mon, "TransitVehicle besitzt InteriorRouteMonitor")
	if mon != null and mon.material_override is StandardMaterial3D:
		assert_not_null((mon.material_override as StandardMaterial3D).albedo_texture,
			"InteriorRouteMonitor traegt 2D-DAISY-Displaytextur")


func test_batch4_camera_crouch_recoil_and_heli_aerodynamics() -> void:
	var w := Node3D.new()
	add_child_autofree(w)
	var p := PlayerController.new()
	w.add_child(p)
	await get_tree().physics_frame
	p.is_crouching = true
	for _i: int in 8:
		p.camera_rig.tick(0.03, null, "", 0.0, 0.0, 0.0)
	assert_lt(p.camera_pivot.position.y, 1.25, "Kamera senkt sich beim Ducken ab")

	p.play_action("shoot_recoil", 0.35)
	assert_gt(p.camera_rig._recoil_pitch, 0.0, "Schuss triggert Kamera-Rueckstoss")
	for _i: int in 25:
		p.camera_rig.tick(0.04, null, "", 0.0, 0.0, 0.0)
	assert_lt(p.camera_rig._recoil_pitch, 0.004, "Kamera-Rueckstoss klingt sauber auf Null ab")

	var heli := PoliceHelicopter.new()
	w.add_child(heli)
	heli.global_position = Vector3(45.0, 32.0, 45.0)
	var r0: float = heli._main_rotor.rotation.y if heli._main_rotor != null else 0.0
	heli.tick(0.1, p, true, false)
	if heli._main_rotor != null:
		assert_gt(heli._main_rotor.rotation.y, r0, "Helikopter-Hauptrotor dreht")
	if heli._visual_hull != null:
		assert_lt(heli._visual_hull.rotation.x, 0.0, "Helikopter neigt sich beim Vorwaertsflug")
		assert_gt(heli._visual_hull.rotation.z, 0.0, "Helikopter legt sich in die Kurve")


func test_batch3_traffic_light_signal_cycle() -> void:
	StreetFurniture.reset_materials()
	var sf := StreetFurniture.new()
	add_child_autofree(sf)
	sf.build(Vector2i(5, 5), WorldBuilder.chunk_to_world(5, 5), WorldBuilder)
	var gmat: StandardMaterial3D = sf._lens_material(ProceduralTextures.ampelmann(true), Color(0.10, 0.95, 0.30))
	var rmat: StandardMaterial3D = sf._lens_material(ProceduralTextures.ampelmann(false), Color(0.95, 0.16, 0.12))
	StreetFurniture.tick_traffic_lights(2.0)
	assert_gt(gmat.emission_energy_multiplier, rmat.emission_energy_multiplier,
		"Gruenphase leuchtet heller als Rotphase")
	StreetFurniture.tick_traffic_lights(12.0)
	assert_gt(rmat.emission_energy_multiplier, gmat.emission_energy_multiplier,
		"Rotphase wechselt zyklisch auf hell")


func test_batch5_escalator_shader_swing_doors_barrier_and_ampelmann() -> void:
	assert_true(ResourceLoader.exists("res://shaders/escalator_scroll.gdshader"),
		"Rolltreppen-Shader existiert")
	assert_true(ResourceLoader.exists("res://assets/models/animated/props/interior_swing_door.glb"),
		"Eingangstuer-GLB existiert")
	assert_true(ResourceLoader.exists("res://assets/models/animated/vehicles/bvg_barrier_arm.glb"),
		"Schrankenarm-GLB existiert")

	var esc_mat: Material = TransitNetwork._escalator_mat()
	assert_true(esc_mat is ShaderMaterial, "Rolltreppen nutzen ShaderMaterial")

	var ib := InteriorBuilder.new()
	add_child_autofree(ib)
	assert_gt(ib.entries.size(), 0, "InteriorBuilder hat Katalog-Eintraege")
	ib.build_all()
	assert_gt(ib._door_pivots.size(), 0, "Innenraeume erhalten Schwingtueren")
	var first_id: String = String(ib._door_pivots.keys()[0])
	var rec: Dictionary = ib._door_pivots[first_id] as Dictionary
	var left_leaf: Node3D = rec["left"] as Node3D
	ib.update_streaming(left_leaf.global_position)
	assert_true(bool((ib._door_pivots[first_id] as Dictionary)["open"]),
		"Eingangstuer oeffnet bei Spieler-Annaeherung")

	var sf := StreetFurniture.new()
	add_child_autofree(sf)
	StreetFurniture.reset_materials()
	sf.build(Vector2i(5, 5), WorldBuilder.chunk_to_world(5, 5), WorldBuilder)
	var atlas_g: StandardMaterial3D = sf._lens_material(
		load("res://assets/textures/shared/signs/ampelmann_atlas.png") as Texture2D,
		Color(0.10, 0.95, 0.30), true, true)
	assert_almost_eq(atlas_g.uv1_scale.x, 0.5, 0.01, "Ampelmann-Atlas nutzt 0.5-UV-Ausschnitt")
	assert_almost_eq(atlas_g.uv1_offset.x, 0.5, 0.01, "Gruen-Ampelmann liegt bei U=0.5")

	var rb_host := Node3D.new()
	add_child_autofree(rb_host)
	var rb_rng := RandomNumberGenerator.new()
	rb_rng.seed = 42
	var rb: StaticBody3D = PoliceSpikeStrip.spawn_roadblock(rb_host, ib, rb_rng, "")
	assert_not_null(rb.get_node_or_null("RoadblockBarrierArm"),
		"Polizei-Strassensperre traegt animierten Schrankenarm")


func test_batch6_skyline_beacons_transit_taillights_and_police_lightbar() -> void:
	assert_true(ResourceLoader.exists("res://shaders/beacon_blink.gdshader"),
		"Leuchtfeuer-Shader existiert")

	var lm_host := Node3D.new()
	add_child_autofree(lm_host)
	var turm: Node3D = WorldLandmarksBuilder.build_fernsehturm(lm_host, Vector3.ZERO)
	assert_not_null(turm.get_node_or_null("FernsehturmAviationBeacon"),
		"Fernsehturm traegt blinkendes Flugwarnfeuer")
	assert_not_null(turm.get_node_or_null("FernsehturmPanoramaRing"),
		"Fernsehturm traegt Tele-Cafe-Leuchtring")
	var site: Node3D = WorldLandmarksBuilder.build_construction_site(lm_host, Vector3(20.0, 0.0, 0.0), 0.0)
	assert_not_null(site.get_node_or_null("ConstructionBeacon"),
		"Baustelle traegt blinkendes gelbes Warnfeuer")

	var tv := TransitVehicle.new()
	add_child_autofree(tv)
	tv.setup({
		"kind": TransitVehicle.Kind.BUS,
		"line_id": "100",
		"stops": [
			{"pos": Vector3.ZERO, "name": "Alexanderplatz"},
			{"pos": Vector3(0.0, 0.0, 60.0), "name": "Unter den Linden"},
		],
	})
	assert_not_null(tv.get_node_or_null("TailL_-1"), "OePNV-Fahrzeug traegt linkes Ruecklicht")
	assert_not_null(tv.get_node_or_null("TailL_1"), "OePNV-Fahrzeug traegt rechtes Ruecklicht")
	assert_not_null(tv._taillight_mat, "OePNV-Ruecklichtmaterial initialisiert")
	tv.doors_open = true
	tv._step_transit_motion(0.05)
	assert_gt(tv._taillight_mat.emission_energy_multiplier, 2.0,
		"OePNV-Bremslicht leuchtet am Halt stark auf")

	var cop := VehicleController.new()
	cop.skin = &"police"
	add_child_autofree(cop)
	assert_not_null(cop._siren_mat_l, "Streifenwagen besitzt Blaulicht-Material links")
	assert_not_null(cop._siren_mat_r, "Streifenwagen besitzt Rot-/Blaulicht-Material rechts")
	cop.honk()
	assert_true(cop.siren_on, "Sirene schaltet per honk() ein")
	assert_gt(cop._siren_mat_l.emission_energy_multiplier, 2.0,
		"Dach-Blaulicht leuchtet bei aktiver Sirene hell")


func test_batch7_weather_precip_club_neon_and_bullet_tracer() -> void:
	assert_true(ResourceLoader.exists("res://shaders/weather_precip.gdshader"),
		"Niederschlags-Shader existiert")
	assert_true(ResourceLoader.exists("res://shaders/club_neon.gdshader"),
		"Club-Neon-Shader existiert")

	var ws := WeatherSystem.new()
	ws.automatic = false
	ws.force_multimesh_precip = true
	add_child_autofree(ws)
	var sheet := ws.get_node_or_null("WeatherPrecipSheet") as MultiMeshInstance3D
	assert_not_null(sheet, "Compatibility-Niederschlags-MultiMesh vorhanden")
	assert_false(sheet.visible, "Bei klarem Wetter ist Niederschlag ausgeblendet")
	ws.apply_kind("storm", false)
	assert_true(sheet.visible, "Bei Sturm wird Niederschlags-MultiMesh aktiv")
	assert_true(sheet.material_override is ShaderMaterial, "Niederschlag nutzt ShaderMaterial")

	var nl := NightlifeBuilder.new()
	add_child_autofree(nl)
	nl.build()
	var bar_signs := nl.find_children("BarNeonSign", "MeshInstance3D", true, false)
	assert_gt(bar_signs.size(), 0, "Partymeilen-Bars tragen pulsierende BarNeonSign-Leuchten")
	assert_true((bar_signs[0] as MeshInstance3D).material_override is ShaderMaterial,
		"Club-/Bar-Neon nutzt 128-BPM-ShaderMaterial")

	var tr_host := Node3D.new()
	add_child_autofree(tr_host)
	var shooter := Node3D.new()
	tr_host.add_child(shooter)
	PlayerCombatHelper.spawn_bullet_tracer(shooter, Vector3.ZERO, Vector3(0.0, 0.0, -24.0), false)
	var tracer := tr_host.get_node_or_null("BulletTracer") as MeshInstance3D
	assert_not_null(tracer, "Schuss erzeugt Leuchtspur-Tracer im Baum")
	assert_almost_eq(tracer.scale.z, 24.0, 0.1, "Tracer-Laenge entspricht Schussdistanz")


func test_batch8_world_culling_and_track_batching() -> void:
	var surf := TrainSurfSystem.new()
	add_child_autofree(surf)
	surf.setup(null)
	var mms := surf.find_children("*", "MultiMeshInstance3D", true, false)
	assert_gte(mms.size(), 3, "Gleise und Viaduktpfeiler laufen ueber MultiMeshInstance3D")
	var single_meshes := 0
	for c in surf.get_children():
		if c is MeshInstance3D:
			single_meshes += 1
	assert_lte(single_meshes, 10,
		"TrainSurfSystem bleibt kompakt statt 300+ Einzel-MeshInstance3Ds (hat %d)" % single_meshes)

	var nl := NightlifeBuilder.new()
	add_child_autofree(nl)
	nl.build()
	var bar_signs := nl.find_children("BarNeonSign", "MeshInstance3D", true, false)
	assert_gt(bar_signs.size(), 0, "BarNeonSign existiert")
	assert_gt((bar_signs[0] as MeshInstance3D).visibility_range_end, 10.0,
		"BarNeonSign nutzt GPU-Distanz-Culling")
	var nl_lights := nl.find_children("*", "OmniLight3D", true, false)
	assert_gt(nl_lights.size(), 0, "Nightlife-Lichter vorhanden")
	assert_true((nl_lights[0] as OmniLight3D).distance_fade_enabled,
		"Nightlife-OmniLight3Ds nutzen distance_fade fuer iGPU-Lichtcluster")

	var pts := PublicTransitSystem.new()
	add_child_autofree(pts)
	pts.setup(null)
	var discs := pts.find_children("BvgStopDisc", "MeshInstance3D", true, false)
	assert_gt(discs.size(), 0, "BVG-Haltestellenschilder vorhanden")
	assert_gt((discs[0] as MeshInstance3D).visibility_range_end, 10.0,
		"Haltestellenschilder nutzen Distanz-Culling")


func test_batch9_glass_and_transit_vehicle_culling() -> void:
	var gp := DestructibleGlassPane.new()
	gp.pane_visibility_range_end = 115.0
	gp.setup_pane(Vector2(1.8, 1.4), false)
	add_child_autofree(gp)
	var pm := gp.get_node_or_null("PaneMesh") as MeshInstance3D
	assert_not_null(pm, "DestructibleGlassPane baut PaneMesh")
	assert_almost_eq(pm.visibility_range_end, 115.0, 0.1,
		"DestructibleGlassPane uebernimmt pane_visibility_range_end nach _ready()")

	var tv := TransitVehicle.new()
	add_child_autofree(tv)
	tv.setup({
		"kind": TransitVehicle.Kind.BUS,
		"line_id": "100",
		"line_name": "BVG Bus 100",
		"stops": [
			{"name": "Alex", "pos": Vector3(0, 0, 0)},
			{"name": "Zoo", "pos": Vector3(0, 0, 120)},
		],
	})
	var desk := tv.find_child("CabDesk", true, false) as MeshInstance3D
	assert_not_null(desk, "TransitVehicle besitzt CabDesk")
	assert_gt(desk.visibility_range_end, 10.0, "Transit-Innenraum nutzt Distanz-Culling")
	assert_not_null(tv._headlight_mat, "TransitVehicle haelt dynamisches Scheinwerfer-Material")
	var saved_t: float = GameState.game_time
	GameState.game_time = GameState.DAY_LENGTH * 0.5
	tv._step_transit_motion(0.016)
	var day_hl: float = tv._headlight_mat.emission_energy_multiplier
	GameState.game_time = 0.0
	tv._step_transit_motion(0.016)
	var night_hl: float = tv._headlight_mat.emission_energy_multiplier
	GameState.game_time = saved_t
	assert_gt(night_hl, day_hl, "TransitVehicle-Scheinwerfer leuchten nachts staerker als tagsueber")


func test_batch10_full_world_culling_audit() -> void:
	var lz := LightZones.new()
	add_child_autofree(lz)
	var lz_lights := lz.find_children("*", "OmniLight3D", true, false)
	assert_eq(lz_lights.size(), LightZones.POOL_SIZE, "LightZones baut 24 Pool-Lichter")
	assert_true((lz_lights[0] as OmniLight3D).distance_fade_enabled,
		"LightZones-Poollichter nutzen distance_fade fuer iGPU")

	var ws := WorldSpots.new()
	add_child_autofree(ws)
	var k := ws._make_kiosk_spot("TestSpot", Vector3.ZERO, Color.GOLD, Vector3.ONE)
	ws.add_child(k)
	for mi: MeshInstance3D in k.find_children("*", "MeshInstance3D", true, false):
		assert_gt(mi.visibility_range_end, 10.0, "WorldSpots-Kiosk nutzt Distanz-Culling")

	var pg_host := Node3D.new()
	add_child_autofree(pg_host)
	var pg := PlaygroundBuilder.build_playground_into(pg_host, Vector3.ZERO, 0.0, "Test")
	assert_not_null(pg, "PlaygroundBuilder baut Spielplatz")
	for mi: MeshInstance3D in pg.find_children("*", "MeshInstance3D", true, false):
		assert_gt(mi.visibility_range_end, 10.0, "Spielplatz-Meshes nutzen Distanz-Culling")

	var ib := InteriorBuilder.new()
	add_child_autofree(ib)
	ib._init_sign_pool()
	assert_gt(ib._sign_pool.size(), 0, "InteriorBuilder hat Label3D-Pool")
	assert_gt(ib._sign_pool[0].visibility_range_end, 5.0,
		"InteriorBuilder-Label3D-Pool nutzt Distanz-Culling")


func test_batch11_prop_train_actor_vehicle_culling() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	var prop := ChunkPropSpawner.spawn_prop(ChunkPropSpawner.PROP_KINDS[0], Vector3.ZERO, holder)
	var prop_mis := prop.find_children("*", "MeshInstance3D", true, false)
	assert_gt(prop_mis.size(), 0, "ChunkPropSpawner erzeugt MeshInstance3D")
	assert_gt((prop_mis[0] as MeshInstance3D).visibility_range_end, 20.0, "Chunk-Props nutzen Distanz-Culling")

	var wb := WeaponBuilder.build_workbench()
	add_child_autofree(wb)
	var wb_mis := wb.find_children("*", "MeshInstance3D", true, false)
	assert_gt(wb_mis.size(), 0, "Workbench besitzt MeshInstance3D")
	for mi: MeshInstance3D in wb_mis:
		assert_gt(mi.visibility_range_end, 10.0, "Workbench-Meshes nutzen Distanz-Culling")

	var actor := HumanoidActor.new()
	add_child_autofree(actor)
	if actor.modell != null and actor.modell.get_root_node() != null:
		var actor_mis := (actor.modell.get_root_node() as Node3D).find_children("*", "MeshInstance3D", true, false)
		assert_gt(actor_mis.size(), 0, "HumanoidActor-Modell besitzt Meshes")
		for mi: MeshInstance3D in actor_mis:
			assert_gt(mi.visibility_range_end, 40.0, "NPC-Meshes nutzen Distanz-Culling")

	var veh := VehicleController.new()
	veh.skin = &"police"
	add_child_autofree(veh)
	var veh_mis := veh.find_children("*", "MeshInstance3D", true, false)
	assert_gt(veh_mis.size(), 0, "VehicleController besitzt Meshes")
	for mi: MeshInstance3D in veh_mis:
		assert_gt(mi.visibility_range_end, 40.0, "Fahrzeug-Meshes nutzen Distanz-Culling")

	var tss := TrainSurfSystem.new()
	add_child_autofree(tss)
	tss.setup(null)
	var tss_mis := tss.find_children("*", "MeshInstance3D", true, false)
	assert_gt(tss_mis.size(), 0, "TrainSurfSystem besitzt Zug-Meshes")
	for mi: MeshInstance3D in tss_mis:
		assert_gt(mi.visibility_range_end, 50.0, "TrainSurfSystem-Meshes nutzen Distanz-Culling")


func test_batch12_urban_bar_loot_batching() -> void:
	var ch := Node3D.new()
	ch.name = "Chunk_99_99"
	add_child_autofree(ch)
	var udb := UrbanDetailBuilder.new()
	udb.build_for_chunk(ch, Vector2i(99, 99))
	udb.build_for_chunk(ch, Vector2i(99, 99))
	var ud_nodes := ch.find_children("UrbanDetails", "Node3D", false, false)
	assert_eq(ud_nodes.size(), 1, "UrbanDetailBuilder spawnt pro Chunk maximal einmal UrbanDetails")

	var nl := NightlifeBuilder.new()
	add_child_autofree(nl)
	var bar_shells := nl.find_children("BarShell_*", "MultiMeshInstance3D", true, false)
	assert_gt(bar_shells.size(), 0, "NightlifeBuilder batcht Barzeilen-Waende als MultiMesh")
	assert_not_null(nl.find_child("BarFloorMM", true, false), "NightlifeBuilder batcht Bar-Boeden als MultiMesh")
	assert_not_null(nl.find_child("BarBenchMM", true, false), "NightlifeBuilder batcht Bar-Baenke als MultiMesh")
	assert_not_null(nl.find_child("BarTapMM", true, false), "NightlifeBuilder batcht Zapfhaehne als MultiMesh")

	var lp := LootPickupProp.new()
	add_child_autofree(lp)
	lp.setup_pickup("ammo_9mm", 1)
	var lp_mis := lp.find_children("*", "MeshInstance3D", true, false)
	assert_gt(lp_mis.size(), 0, "LootPickupProp besitzt Mesh")
	assert_gt((lp_mis[0] as MeshInstance3D).visibility_range_end, 20.0, "LootPickupProp nutzt Distanz-Culling")

	var lc := LootContainer.new()
	add_child_autofree(lc)
	lc.setup_container("c1", "Kiste", 4, 4, "", "", 1, 2, 1, 1.0)
	var lc_mis := lc.find_children("*", "MeshInstance3D", true, false)
	assert_gt(lc_mis.size(), 0, "LootContainer besitzt Mesh")
	assert_gt((lc_mis[0] as MeshInstance3D).visibility_range_end, 20.0, "LootContainer nutzt Distanz-Culling")

	var blc := BreakableLootCrate.new()
	add_child_autofree(blc)
	blc.setup_crate("crate_street", 30.0)
	var blc_mis := blc.find_children("*", "MeshInstance3D", true, false)
	assert_gt(blc_mis.size(), 0, "BreakableLootCrate besitzt Mesh")
	assert_gt((blc_mis[0] as MeshInstance3D).visibility_range_end, 20.0, "BreakableLootCrate nutzt Distanz-Culling")


func test_batch13_park_culling_and_prototree_weakref() -> void:
	var pb := ParkBuilder.new()
	add_child_autofree(pb)
	var mmis := pb.find_children("*", "MultiMeshInstance3D", true, false)
	assert_gt(mmis.size(), 0, "ParkBuilder erzeugt Park-MultiMeshes")
	for node in mmis:
		var mmi := node as MultiMeshInstance3D
		assert_gt(mmi.visibility_range_end, 100.0,
			"Park-MultiMesh '%s' nutzt Distanz-Culling" % mmi.name)

	var tree := ProtoTree.new()
	var child := tree.create_prototype("base_item")
	var sub := child.inherit("sub_item")
	sub.set_property("weight", 2.5)
	assert_true(sub.inherits("base_item"), "ProtoTree WeakRef bewahrt Vererbung")
	assert_eq(sub.get_property("weight"), 2.5, "ProtoTree WeakRef bewahrt Properties")













