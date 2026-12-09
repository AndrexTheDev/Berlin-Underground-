extends GutTest
## Paket 12: Raumakustik-System (Bus-Hierarchie, DSP-Effekte, Zonen-Transitions,
## Club-Bass-Tiefpass vor dem Eingang, U-Bahn-Tunnel-Hall, PauseMenu-Kompatibilitaet).


func test_subbus_hierarchy_under_sfx() -> void:
	for sub: StringName in AudioDirector.SFX_SUBBUSES:
		var idx: int = AudioDirector.get_bus_index_safe(sub)
		assert_ne(idx, -1, "Subbus %s muss angelegt sein" % String(sub))
		assert_eq(AudioServer.get_bus_send(idx), AudioDirector.SFX_BUS,
			"Subbus %s muss an SFX senden, damit Lautstaerkeregler wirkt" % String(sub))
		assert_gte(AudioServer.get_bus_effect_count(idx), 2,
			"Subbus %s braucht LowPass + Reverb DSP-Slots" % String(sub))


func test_pause_menu_sfx_slider_unchanged() -> void:
	var prev: float = AudioDirector.get_bus_linear(&"SFX")
	AudioDirector.set_bus_linear(&"SFX", 0.35)
	assert_almost_eq(AudioDirector.get_bus_linear(&"SFX"), 0.35, 0.03)
	AudioDirector.set_bus_linear(&"SFX", prev)


func test_acoustic_presets_and_blending() -> void:
	var open_p: Dictionary = AcousticPresets.preset_for("outdoor_open")
	var club_p: Dictionary = AcousticPresets.preset_for("club_interior")
	var tunnel_p: Dictionary = AcousticPresets.preset_for("underground_tunnel")
	var forest_p: Dictionary = AcousticPresets.preset_for("rural_forest")
	assert_lt(float(open_p["club_lpf_hz"]), 500.0,
		"Draussen vor dem Club muss Musik auf tiefen Bass gefiltert sein")
	assert_gt(float(club_p["club_lpf_hz"]), 15000.0,
		"Im Club muss Musik volle Hoehen oeffnen")
	assert_lt(float(club_p["ambience_lpf_hz"]), 700.0,
		"Im Club muss Strassenlaerm stark gedaempft sein")
	assert_gt(float(tunnel_p["wet"]), float(open_p["wet"]),
		"U-Bahn-Tunnel braucht deutlich mehr Hall als offene Strasse")
	assert_lt(float(forest_p["exterior_lpf_hz"]), float(open_p["exterior_lpf_hz"]),
		"Wald daempft Hoehen weicher als offene Stadtflaeche")
	var half: Dictionary = AcousticPresets.blend_presets("outdoor_open", "club_interior", 0.5)
	assert_almost_eq(float(half["club_lpf_hz"]),
		(float(open_p["club_lpf_hz"]) + float(club_p["club_lpf_hz"])) * 0.5, 1.0)


func test_acoustic_director_zones_and_club_transition() -> void:
	var nightlife := NightlifeBuilder.new()
	nightlife.enabled = false
	nightlife.build_lights = false
	add_child(nightlife)
	nightlife.build()

	var player := Node3D.new()
	player.position = Vector3(0.0, 0.0, 0.0)
	add_child(player)

	var dir := AcousticDirector.new()
	add_child(dir)
	dir.setup(player, nightlife, null, null, null)

	var out_eval: Dictionary = dir.force_evaluate_at(Vector3(0.0, 0.0, 0.0))
	assert_eq(String(out_eval["zone"]), "outdoor_open")
	assert_almost_eq(dir.indoor_factor, 0.0, 0.01)
	assert_eq(dir.route_bus_for_sound(Vector3(5.0, 0.0, 0.0), &"gunshot_pistol"),
		AudioDirector.EXTERIOR_SFX_BUS)
	assert_eq(dir.route_bus_for_sound(Vector3(5.0, 0.0, 0.0), &"club_techno"),
		AudioDirector.CLUB_MUSIC_BUS)
	assert_eq(dir.route_bus_for_sound(Vector3(0.0, 0.0, 0.0), &"rain_ambience"),
		AudioDirector.AMBIENCE_BUS)

	var club_bus: int = AudioDirector.get_bus_index_safe(&"ClubMusic")
	var clpf := AudioServer.get_bus_effect(club_bus, 0) as AudioEffectLowPassFilter
	assert_not_null(clpf)
	assert_lt(clpf.cutoff_hz, 450.0, "Vor dem Club muss Tiefpass um ~320 Hz sitzen")

	var forest_eval: Dictionary = dir.force_evaluate_at(Vector3(26000.0, 0.0, 0.0))
	assert_eq(String(forest_eval["zone"]), "rural_forest")

	player.position = Vector3(0.0, -7.5, 0.0)
	var tunnel_eval: Dictionary = dir.force_evaluate_at(Vector3(0.0, -7.5, 0.0))
	assert_eq(String(tunnel_eval["zone"]), "underground_tunnel")
	assert_true(dir.is_underground)
	assert_eq(dir.route_bus_for_sound(Vector3(2.0, -7.5, 0.0), &"footstep"),
		AudioDirector.INTERIOR_SFX_BUS)
	var int_bus: int = AudioDirector.get_bus_index_safe(&"InteriorSFX")
	var irev := AudioServer.get_bus_effect(int_bus, 1) as AudioEffectReverb
	assert_gt(irev.wet, 0.45)

	var bh_info: Dictionary = nightlife.interior_of("berghain")
	if not bh_info.is_empty():
		var v: Dictionary = bh_info["venue"] as Dictionary
		var door_origin: Vector3 = bh_info["center"] as Vector3
		var inside_pos := Vector3(float(v.get("world_x", 0.0)), WorldBuilder.SIDEWALK_Y,
			float(v.get("world_z", 0.0))) + door_origin + Vector3(0.0, 0.5, -4.0)
		var club_eval: Dictionary = dir.force_evaluate_at(inside_pos)
		assert_eq(String(club_eval["zone"]), "club_interior")
		assert_gt(dir.indoor_factor, 0.9)
		assert_gt(clpf.cutoff_hz, 12000.0, "Im Club muss ClubMusic wieder voll oeffnen")

	dir.force_evaluate_at(Vector3(0.0, 0.0, 0.0))
	dir.queue_free()
	player.queue_free()
	nightlife.queue_free()
	await get_tree().process_frame


func test_weather_and_crowd_route_to_acoustic_buses() -> void:
	var weather := WeatherSystem.new()
	weather.automatic = false
	add_child(weather)
	var ra: AudioStreamPlayer = weather.get_node_or_null("RainAudio") as AudioStreamPlayer
	assert_not_null(ra)
	assert_eq(ra.bus, AudioDirector.AMBIENCE_BUS)

	var crowd := NightlifeCrowd.new()
	add_child(crowd)
	crowd.call("_ensure_music_player")
	var mp: AudioStreamPlayer3D = crowd.get_node_or_null("ClubTechnoPlayer") as AudioStreamPlayer3D
	assert_not_null(mp)
	assert_eq(mp.bus, AudioDirector.CLUB_MUSIC_BUS)
	assert_gte(mp.max_distance, 40.0, "Bass soll vor der Clubtuer schon auf Distanz hoerbar sein")

	weather.queue_free()
	crowd.queue_free()
	await get_tree().process_frame
