extends GutTest
## Paket 3: O(log N)-Weltabfragen, prozedurale Normalmaps, Signal-Vertrag und
## kontextbezogene NPC-Dialoge / Missions-Cutscenes.

const CG_SCRIPT: GDScript = preload("res://scripts/world/chunk_generator.gd")


func test_worldbuilder_ground_height_is_fast_and_consistent() -> void:
	# Kaltstart einmal ausloesen, danach warm 200 Stichproben messen.
	var warm: float = WorldBuilder.ground_height(0.0, 0.0)
	assert_false(is_nan(warm))
	var probes: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(-279.0, 0.0, 79.0),
		Vector3(1000.0, 0.0, -500.0),
		Vector3(-5000.0, 0.0, 3000.0),
		Vector3(1200.0, 0.0, -2400.0),
		Vector3(-1200.0, 0.0, -1620.0),
	]
	var t0: int = Time.get_ticks_usec()
	for i: int in range(200):
		var p: Vector3 = probes[i % probes.size()]
		var h: float = WorldBuilder.ground_height(p.x, p.z)
		assert_false(is_nan(h), "ground_height darf nicht NaN sein")
	var per_call_usec: float = float(Time.get_ticks_usec() - t0) / 200.0
	assert_lt(per_call_usec, 100.0,
		"ground_height warm unter 100 us (gemessen %.1f us)" % per_call_usec)

	# Karl-Marx-Allee (24 m breit bei z = -2400) + Gehweg daneben pruefen.
	assert_true(WorldBuilder.is_street(1200.0, -2400.0), "Karl-Marx-Allee ist Fahrbahn")
	assert_almost_eq(WorldBuilder.ground_height(1200.0, -2400.0), 0.0, 0.001)
	assert_true(WorldBuilder.is_sidewalk(1200.0, -2385.5), "Buergersteig neben Karl-Marx-Allee")
	assert_almost_eq(WorldBuilder.ground_height(1200.0, -2385.5), WorldBuilder.SIDEWALK_Y, 0.001)
	assert_true(WorldBuilder.is_street_z(-2400.0), "Karl-Marx-Allee in EW-Index")
	assert_almost_eq(WorldBuilder.street_distance_z(-2403.0), 3.0, 0.01)
	assert_true(WorldBuilder._crosses_major_street(1200.0, -2390.0, 4.0, 4.0),
		"crosses_rect findet Ueberlappung mit Karl-Marx-Allee")
	assert_false(WorldBuilder._crosses_major_street(1200.0, -2375.0, 2.0, 2.0),
		"crosses_rect meldet kein Treffer weit abseits")
	var decks: Array[Rect2] = WorldBuilder.bridge_decks(Vector2(-2500.0, -2500.0), 5000.0)
	assert_gt(decks.size(), 0, "Brueckendecks auf major_streets gefunden")


func test_procedural_normal_maps_cached_and_wired() -> void:
	var n_asp: Texture2D = ProceduralTextures.asphalt_normal(64, false)
	var n_asp2: Texture2D = ProceduralTextures.asphalt_normal(64, false)
	var n_cob: Texture2D = ProceduralTextures.cobblestone_normal(64)
	var n_pls: Texture2D = ProceduralTextures.plaster_normal(64)
	var n_pan: Texture2D = ProceduralTextures.panel_normal(64)
	assert_not_null(n_asp)
	assert_eq(n_asp, n_asp2, "Normalmap wird gecacht")
	assert_not_null(n_cob)
	assert_not_null(n_pls)
	assert_not_null(n_pan)
	var img: Image = n_pan.get_image()
	assert_not_null(img)
	var center_px: Color = img.get_pixel(32, 32)
	assert_gt(center_px.b, 0.7, "Tangent-Normal Z/Blue dominiert")

	var udb := UrbanDetailBuilder.new()
	var holder := Node3D.new()
	add_child_autofree(holder)
	udb.build_for_chunk(holder, Vector2i(0, 0))
	assert_not_null(udb._pillar_mesh.material.get("normal_texture"),
		"Litfasssaeule besitzt Normalmap")
	assert_not_null(udb._box_mesh.material.get("normal_texture"),
		"Stromkasten besitzt Normalmap")
	var cg: Node = CG_SCRIPT.new()
	add_child_autofree(cg)
	assert_not_null((cg.call("_sockel_material") as StandardMaterial3D).normal_texture,
		"Sockelmaterial besitzt Normalmap")


func test_fire_reached_signal_emits_vector3() -> void:
	var world := Node3D.new()
	add_child_autofree(world)
	var p := Node3D.new()
	world.add_child(p)
	var fs := FireSystem.new()
	world.add_child(fs)
	fs.setup(p)
	var got: Array = []
	fs.fire_reached.connect(func(pos: Vector3) -> void:
		got.append(pos))
	fs.call("_append_segment", Vector3(4.0, 0.0, 2.0))
	assert_true(fs.ignite_at(0), "Segment entzuendet")
	assert_eq(got.size(), 1, "fire_reached wurde emittiert")
	assert_true(got[0] is Vector3, "fire_reached liefert Vector3")


func test_npc_dialogue_helper_and_mission_contacts() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var player := PlayerController.new()
	root.add_child(player)

	var civ := HumanoidActor.new()
	civ.is_police = false
	root.add_child(civ)
	assert_eq(NpcDialogueHelper.interact_prompt_for(civ), "[E] Ansprechen")

	civ.set_meta(&"gang_member", true)
	assert_eq(NpcDialogueHelper.interact_prompt_for(civ), "[E] Gang-Mitglied ansprechen")

	var cop := HumanoidActor.new()
	cop.is_police = true
	root.add_child(cop)
	assert_eq(NpcDialogueHelper.interact_prompt_for(cop), "[E] Beamten ansprechen")
	var cop_res: Dictionary = NpcDialogueHelper.perform_talk(cop, player)
	assert_eq(String(cop_res.get("mood", "")), "police")

	var ms_root: Node3D = MissionSceneBuilder.build({
		"id": "alex_first_look",
		"title": "Willkommen am Alex",
		"briefing": "Der Brunnen am Alex.",
		"target_pos": [0, 1, 0],
		"target_radius": 10.0,
		"scene": {
			"actors": [
				{"id": "Zeuge", "role": "contact", "count": 1, "radius": 3.0}
			],
		},
	}, root)
	var contact: HumanoidActor = null
	for child: Node in ms_root.find_children("*", "HumanoidActor", true, false):
		contact = child as HumanoidActor
		break
	assert_not_null(contact, "Kontakt-NPC wurde gebaut")
	assert_eq(NpcDialogueHelper.interact_prompt_for(contact), "[E] Kontakt befragen")
	var talk_res: Dictionary = NpcDialogueHelper.perform_talk(contact, player)
	assert_eq(String(talk_res.get("action", "")), "talk_explain")
	assert_eq(String(talk_res.get("briefing", "")), "Der Brunnen am Alex.")


func test_cutscene_director_mission_and_contact_briefing() -> void:
	assert_eq(CutsceneDirector.cutscene_for_mission("alex_first_look"), "alex_intro")
	assert_eq(CutsceneDirector.cutscene_for_mission("kotti_prophet"), "kotti_deal")
	assert_eq(CutsceneDirector.cutscene_for_mission("taxi_wars"), "")

	var root := Node3D.new()
	add_child_autofree(root)
	var player := PlayerController.new()
	root.add_child(player)
	var cd := CutsceneDirector.new()
	root.add_child(cd)
	cd.setup(player, root)

	assert_true(cd.play_for_mission({
		"id": "taxi_wars",
		"title": "Taxikrieg",
		"briefing": "Schnapp dir das Taxi am Alex.",
	}, Vector3.ZERO), "Dynamische Missions-Cutscene startet")
	assert_true(player.cutscene_locked, "Spieler waehrend Cutscene gesperrt")
	cd.skip()
	assert_false(cd.is_playing())
	assert_false(player.cutscene_locked, "Skip entsperrt Spieler wieder")

	var contact := HumanoidActor.new()
	root.add_child(contact)
	contact.global_position = Vector3(2.0, 0.0, -2.0)
	assert_true(cd.play_contact_briefing(contact, "Zeuge", "Schau am Brunnen vorbei."))
	assert_true(cd.is_playing())
	cd.stop_cutscene(true)
	assert_false(cd.is_playing())
	assert_false(player.cutscene_locked)
