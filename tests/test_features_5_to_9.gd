extends GutTest
## Umfassende Integrations- & Unit-Tests fuer die Pakete 5 bis 9:
##   * Paket 5: Welt-Requisiten (Ruinen, Autowracks, Baumhaus, Skate-Rampen)
##   * Paket 6: GTA-5-NPC-Animationen (Prozedural, 90 Aktionen, GLTF-Raw-Clips, Wetter-Schirme)
##   * Paket 7: GTA-5-Spezialfaehigkeit "Zeitlupe" (Modi, Energie, Zeit/Schadens-Skala)
##   * Paket 8: Vollwertiges Wettersystem (7 Modi, Blitze, Grip, Sichtweite, Save)
##   * Paket 9: Online-Koop-Modus (echter ENet-Loopback, Welt/Wetter-Sync, Avatare, Revive, Chat)

const LandmarkScript := preload("res://scripts/world/world_landmarks_builder.gd")
const SpecialScript := preload("res://scripts/game/special_ability_system.gd")
const WeatherScript := preload("res://scripts/world/weather_system.gd")
const KoopScript := preload("res://scripts/net/koop_network_manager.gd")
const AvatarScript := preload("res://scripts/net/remote_player_avatar.gd")
const LobbyScript := preload("res://scripts/ui/koop_lobby_panel.gd")


func test_paket5_landmarks_wreck_treehouse_and_chunk_placement() -> void:
	var parent := Node3D.new()
	add_child_autofree(parent)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	var wreck: Node3D = WorldLandmarksBuilder.build_car_wreck(parent, Vector3.ZERO, 0.4, 7)
	assert_not_null(wreck, "Autowrack muss erstellt werden")
	var interact_node: Node = null
	for c: Node in wreck.get_children():
		if String(c.name).begins_with("WreckInteract_"):
			interact_node = c
			break
	assert_not_null(interact_node, "Autowrack muss interaktiven Koerper besitzen")
	assert_true(bool(interact_node.get_meta(&"interactive", false)))
	var cb: Callable = interact_node.get_meta(&"on_interact") as Callable
	assert_true(cb.is_valid(), "Wrack-Interact-Callback muss gueltig sein")
	cb.call(null)
	assert_true(bool(interact_node.get_meta(&"looted", false)), "Wrack wird beim Durchsuchen als gepluendert markiert")

	var th: Node3D = WorldLandmarksBuilder.build_treehouse_at(parent, Vector3(12, 0, 0), 0.0)
	assert_not_null(th.get_node_or_null("Deck"), "Baumhaus braucht begehbare Plattform")
	assert_not_null(th.get_node_or_null("LadderUp_Treehouse"), "Baumhaus braucht Leiter nach oben")
	assert_not_null(th.get_node_or_null("LadderDown_Treehouse"), "Baumhaus braucht Leiter nach unten")
	var th_crate: Node = th.get_node_or_null("TreehouseCrate")
	assert_not_null(th_crate, "Baumhaus braucht plünderbare Kiste")
	var th_cb: Callable = th_crate.get_meta(&"on_interact") as Callable
	th_cb.call(null)
	assert_true(bool(th_crate.get_meta(&"looted", false)), "Baumhaus-Kiste wird gepluendert")

	var wall: Node3D = WorldLandmarksBuilder.build_berlin_wall_remnant(parent, Vector3(-20, 0, 0), 0.5)
	assert_not_null(wall.get_node_or_null("WallSlab"), "Berliner Mauerrest braucht Mauersegment")

	var ruin: Node3D = WorldLandmarksBuilder.build_ruin(parent, Vector3(-12, 0, 0), 0.2, rng)
	assert_not_null(ruin.get_node_or_null("WallNorth"))
	var site: Node3D = WorldLandmarksBuilder.build_construction_site(parent, Vector3(0, 0, 12), 0.0)
	assert_not_null(site.get_node_or_null("Container"))
	var ramp: Node3D = WorldLandmarksBuilder.build_skate_ramp(parent, Vector3(0, 0, -12), 0.0)
	assert_not_null(ramp.get_node_or_null("Slope"))

	var chunk := Node3D.new()
	parent.add_child(chunk)
	var built: int = WorldLandmarksBuilder.build_for_chunk(chunk, Vector2i(2, 0), [], null)
	assert_gte(built, 2, "Chunk-Landmark-Generator muss mehrere Requisiten setzen")


func test_paket6_gta5_animations_raw_gltf_and_weather_actions() -> void:
	var roles: Array[String] = [
		"idle", "walk", "run", "sprint", "crouch_idle", "crouch_walk", "dodge",
		"slide", "climb", "carry", "swim", "swim_idle", "melee", "melee_combo",
		"block", "gun_idle", "aim", "shoot", "reload", "throw", "drunk_walk", "drive",
	]
	for r: String in roles:
		var p: Dictionary = AnimProcedural.pose(r, 1.1, 0.9)
		assert_false(p.is_empty(), "Prozedurale Pose fuer '%s' darf nicht leer sein" % r)

	var aimed: Dictionary = AnimProcedural.apply_aim_and_look(AnimProcedural.pose("aim", 0.0), -0.35, 0.40)
	assert_true(aimed.has(&"chest") and aimed.has(&"head"))

	var ids: Array[String] = NpcActionLibrary.all_action_ids()
	assert_gte(ids.size(), 88, "Erweiterte GTA-5-Aktionsbibliothek erwartet >= 88 Aktionen (ist %d)" % ids.size())
	for new_act: String in [
		"umbrella_walk", "rain_shelter_huddle", "cold_shiver_walk",
		"dodge_roll_left", "cover_crouch_peek", "melee_combo_finish",
		"rifle_reload", "parkour_vault", "sprint_slide", "swim_forward_stroke",
		"police_radio_talk", "push_heavy_crate",
	]:
		assert_true(NpcActionLibrary.has_action(new_act), "Fehlende Aktion: %s" % new_act)
		var eval: Dictionary = NpcActionLibrary.evaluate(new_act, 0.45, 1.2)
		assert_false((eval.get("bones", {}) as Dictionary).is_empty(), "Leere Knochen bei %s" % new_act)

	var retarget := AnimRetarget.new()
	assert_true(retarget.load_source(), "UAL1 GLTF Rig muss laden")
	assert_true(retarget.has_raw_clip("Sitting_Idle_Loop"), "Ungenutzter GLTF-Clip Sitting_Idle_Loop verfuegbar")
	assert_true(retarget.play_raw_clip("Sitting_Idle_Loop", true), "Direktes Abspielen ungenutzter GLTF-Clips")
	assert_true(retarget.advance(0.1))

	var prop_holder := Node3D.new()
	add_child_autofree(prop_holder)
	var ph := NpcPropHelper.new()
	ph.attach_to_actor(prop_holder, null, null)
	ph.set_prop("umbrella")
	assert_gt(prop_holder.get_child_count(), 0, "Regenschirm-Prop muss angehaengt werden")
	ph.set_prop("radio")
	assert_gt(prop_holder.get_child_count(), 0, "Funkgeraet-Prop muss angehaengt werden")
	ph.clear_prop()

	var ws_rain := WeatherSystem.new()
	ws_rain.automatic = false
	add_child_autofree(ws_rain)
	ws_rain.apply_kind("rain", false)
	var npc_dummy := Node3D.new()
	add_child_autofree(npc_dummy)
	var beh := NpcBehaviorController.new()
	beh.setup(npc_dummy, 99, "civilian")
	var rain_act: String = beh.tick(0.5, true, false, false, false, false, 1.0)
	assert_true(rain_act in ["umbrella_walk", "rain_shelter_huddle"],
		"Passant bei Regen muss Schirm oder Kapuze waehlen (war: %s)" % rain_act)


func test_paket7_special_ability_modes_energy_and_input() -> void:
	assert_true(InputMap.has_action("special_ability"), "Input-Action special_ability muss registriert sein")
	var dummy_player := Node3D.new()
	add_child_autofree(dummy_player)
	var sa := SpecialAbilitySystem.new()
	sa.manage_engine_time = false
	dummy_player.add_child(sa)
	sa.setup(dummy_player)

	assert_false(sa.active)
	assert_almost_eq(sa.energy, 100.0, 0.01)
	assert_true(sa.activate(), "Zeitlupe muss aktivierbar sein")
	assert_true(sa.active)
	sa.step(0.5)
	assert_lt(sa.energy, 99.0, "Energie muss waehrend Zeitlupe sinken")
	assert_gt(sa.blend, 0.5, "Blend muss waehrend Zeitlupe steigen")

	sa.active_mode = "sharpshooter"
	assert_gt(sa.damage_multiplier(false), 1.15)
	sa.active_mode = "kiez_rage"
	assert_gt(sa.damage_multiplier(true), 1.40)
	assert_lt(sa.incoming_damage_multiplier(), 0.70)
	sa.active_mode = "driver_focus"
	assert_gt(sa.driving_steer_multiplier(), 1.20)

	# Aufbrauchen fuehrt zu automatischem Ende + Regen
	sa.energy = 2.0
	sa.step(0.5)
	assert_false(sa.active, "Leere Energie beendet Zeitlupe automatisch")
	var before_regen: float = sa.energy
	sa.step(1.0)
	assert_gt(sa.energy, before_regen, "Energie regeneriert im Normalbetrieb")
	sa.add_energy(25.0)
	assert_gte(sa.energy, before_regen + 20.0)


func test_paket8_full_weather_system_lightning_and_gameplay() -> void:
	var ws := WeatherSystem.new()
	ws.automatic = false
	add_child_autofree(ws)

	for kind_id: String in ["clear", "overcast", "drizzle", "rain", "storm", "snow", "fog"]:
		ws.apply_kind(kind_id, false)
		assert_eq(ws.kind, kind_id)

	ws.apply_kind("storm", false)
	assert_lt(ws.grip_multiplier(), 0.75, "Sturm reduziert Reifen-Grip spuerbar")
	assert_lt(ws.sight_multiplier(), 0.80, "Sturm reduziert Polizei-Sichtweite")
	assert_true(ws.is_precipitating())
	assert_gt(ws.wetness(), 0.65)

	var struck := {"count": 0}
	ws.lightning_struck.connect(func(_s: float) -> void: struck["count"] += 1)
	ws.force_lightning()
	assert_eq(int(struck["count"]), 1, "Gewitterblitz muss Signal ausloesen")

	ws.apply_kind("fog", false)
	assert_lte(ws.sight_multiplier(), 0.55, "Dichter Nebel halbiert die Sichtweite")
	assert_false(ws.is_precipitating())

	# Save-Roundtrip
	var gs_script: GDScript = load("res://scripts/game/game_state.gd") as GDScript
	var fake_gs: Node = gs_script.new()
	add_child_autofree(fake_gs)
	SaveSystem.bind_state_for_test(fake_gs)
	ws.apply_kind("snow", false)
	assert_true(SaveSystem.save_game("test_weather_slot", Vector3(1, 2, 3)))
	var saved_data: Dictionary = SaveSystem.read_save("test_weather_slot")
	assert_eq(String(saved_data.get("weather_kind", "")), "snow")
	SaveSystem.delete_save("test_weather_slot")
	SaveSystem.bind_state_for_test(null)


func test_paket9_koop_loopback_enet_sync_and_revive() -> void:
	var port: int = 24844
	var host_branch := Node3D.new()
	host_branch.name = "HostBranch"
	add_child_autofree(host_branch)
	var client_branch := Node3D.new()
	client_branch.name = "ClientBranch"
	add_child_autofree(client_branch)

	var host_mp := SceneMultiplayer.new()
	var client_mp := SceneMultiplayer.new()
	host_mp.root_path = host_branch.get_path()
	client_mp.root_path = client_branch.get_path()
	get_tree().set_multiplayer(host_mp, host_branch.get_path())
	get_tree().set_multiplayer(client_mp, client_branch.get_path())

	var host_player := CharacterBody3D.new()
	host_player.name = "LocalPlayer"
	host_player.position = Vector3(10, 0, 5)
	host_branch.add_child(host_player)
	var host_weather := WeatherSystem.new()
	host_weather.name = "Weather"
	host_weather.automatic = false
	host_branch.add_child(host_weather)
	host_weather.apply_kind("storm", false)

	var client_player := CharacterBody3D.new()
	client_player.name = "LocalPlayer"
	client_player.position = Vector3(14, 0, 5)
	client_branch.add_child(client_player)
	var client_weather := WeatherSystem.new()
	client_weather.name = "Weather"
	client_weather.automatic = false
	client_branch.add_child(client_weather)

	var host_coop := KoopNetworkManager.new()
	host_coop.name = "KoopNetwork"
	host_branch.add_child(host_coop)
	host_coop.setup(host_player, host_branch, host_weather, null)

	var client_coop := KoopNetworkManager.new()
	client_coop.name = "KoopNetwork"
	client_branch.add_child(client_coop)
	client_coop.setup(client_player, client_branch, client_weather, null)

	var chat_recv := {"msg": ""}
	client_coop.chat_received.connect(func(s: String, m: String) -> void: chat_recv["msg"] = "%s:%s" % [s, m])

	assert_eq(host_coop.host_game(port, "AtzeHost"), OK)
	assert_eq(client_coop.join_game("127.0.0.1", port, "KumpelClient"), OK)

	for _step: int in range(60):
		await get_tree().process_frame
		if host_coop.peer_count() >= 2 and client_coop.peer_count() >= 2 and client_weather.kind == "storm":
			break

	assert_gte(host_coop.peer_count(), 2, "Host muss verbundenen Client zaehlen")
	assert_gte(client_coop.peer_count(), 2, "Client muss Host zaehlen")
	assert_eq(client_weather.kind, "storm", "Client muss Wetter des Hosts uebernehmen")

	# Snapshots + Avatar-Erstellung testen
	for _i: int in range(10):
		host_coop._broadcast_local_snapshot()
		client_coop._broadcast_local_snapshot()
		await get_tree().process_frame
	assert_gt(client_coop.avatars.size(), 0, "Client muss Avatar fuer Host anlegen")
	assert_gt(host_coop.avatars.size(), 0, "Host muss Avatar fuer Client anlegen")

	# Chat-Test
	host_coop.send_chat("Treffen am Alex!")
	for _c: int in range(25):
		await get_tree().process_frame
		if not String(chat_recv["msg"]).is_empty():
			break
	assert_eq(String(chat_recv["msg"]), "AtzeHost:Treffen am Alex!")

	# Koop-Wiederbelebung (Revive) testen
	var revived := {"from": 0}
	client_coop.revive_received.connect(func(pid: int) -> void: revived["from"] = pid)
	var client_id: int = client_mp.get_unique_id()
	host_coop.request_revive(client_id)
	for _rv: int in range(25):
		await get_tree().process_frame
		if int(revived["from"]) > 0:
			break
	assert_gt(int(revived["from"]), 0, "Koop-Wiederbelebung muss beim Client ankommen")

	# Live-Wetterwechsel-Sync & Team-Ping testen
	host_weather.apply_kind("fog", true)
	host_coop.send_map_ping(Vector3(120, 0, -45))
	for _ws: int in range(25):
		await get_tree().process_frame
		if client_weather.kind == "fog" and client_coop.last_ping_pos != Vector3.INF:
			break
	assert_eq(client_weather.kind, "fog", "Wetterwechsel des Hosts synct sofort zum Client")
	assert_almost_eq(client_coop.last_ping_pos.x, 120.0, 0.1, "Karten-Ping muss beim Client ankommen")

	# Lobby-UI-Smoke-Test
	var lobby := KoopLobbyPanel.new()
	add_child_autofree(lobby)
	lobby.setup(host_coop)
	lobby.open_panel()
	assert_true(lobby.visible)
	lobby.close_panel()
	assert_false(lobby.visible)

	client_coop.disconnect_coop()
	host_coop.disconnect_coop()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().set_multiplayer(null, host_branch.get_path())
	get_tree().set_multiplayer(null, client_branch.get_path())
