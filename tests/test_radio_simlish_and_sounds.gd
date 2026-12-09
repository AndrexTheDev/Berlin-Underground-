extends GutTest
## Tests fuer das Berliner Radiosystem (3 prozedurale Sender + MP3-Ordner-Loader),
## die vollstaendige SoundBankSynth-Bibliothek und das prozedurale Simlish-
## Dialog- & Sprechblasensystem (`SimlishVoice` + `NpcSpeechBubble`).


func test_radio_has_three_synth_stations_and_mp3_folder_station() -> void:
	assert_eq(VehicleController.RADIO_STATIONS.size(), 5,
		"Aus + 3 prozedurale Berliner Sender + 1 MP3-Ordner")
	var rd := RadioDirector.new()
	var streams: Dictionary = rd.build_procedural_streams()
	for key: StringName in [&"radio_underground", &"radio_techno", &"radio_dancehall",
			&"radio_mp3_idle", &"radio_kiez"]:
		assert_true(streams.has(key), "Radio-Stream '%s' existiert" % String(key))
		var wav := streams[key] as AudioStreamWAV
		assert_not_null(wav, "Radio-Stream '%s' ist gueltiges AudioStreamWAV" % String(key))
		assert_gt(wav.data.size(), 44000, "Radio-Loop '%s' hat nennenswerte Laenge" % String(key))
		assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_FORWARD, "Radio-Loop '%s' loopt nahtlos" % String(key))


func test_radio_mp3_folder_scan_and_auto_next_contract() -> void:
	var tmp_dir: String = "user://test_radio_mp3_tmp"
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var rd := RadioDirector.new()
	rd.scan_dirs = PackedStringArray([tmp_dir])
	assert_eq(rd.refresh_mp3_folder(), 0, "Leerer Ordner hat 0 MP3s")
	assert_true(rd.mp3_status_label().contains("Ordner leer"), "Hinweis bei leerem Ordner")

	# Simuliere MP3-Dateiliste + Auto-Next-Zyklus
	rd.mp3_files = PackedStringArray(["user://a_track.mp3", "user://b_track.mp3"])
	rd.mp3_index = 0
	assert_eq(rd.current_mp3_title(), "a_track", "Erster Tracktitel aus Dateiname")
	rd.next_mp3()
	assert_eq(rd.mp3_index, 1, "Auto-Next wechselt auf Track 2")
	assert_eq(rd.current_mp3_title(), "b_track", "Zweiter Tracktitel korrekt")
	rd.next_mp3()
	assert_eq(rd.mp3_index, 0, "Wrap-Around wieder auf Track 1")

	# Echte WAV/MP3-Fehlerbehandlung beim Laden nicht-vorhandener Datei
	assert_null(rd.current_mp3_stream(), "Fehlende Datei liefert sauber null statt Crash")
	assert_not_null(rd.mp3_fallback_stream(), "Fallback-Stream existiert bei leerem MP3-Ordner")


func test_sound_bank_synth_fills_all_missing_gameplay_sounds() -> void:
	var expected_keys: Array[StringName] = [
		&"gunshot_rifle", &"gunshot_sniper", &"gunshot_silenced", &"gunshot_rocket",
		&"dry_fire", &"knife_slash", &"melee_hit_flesh", &"grenade_pin", &"grenade_throw",
		&"flashbang", &"smoke_hiss", &"fuel_pour", &"canister_pickup", &"bottle_uncork",
		&"car_door_open", &"car_door_close", &"car_engine_start", &"car_skid",
		&"car_crash", &"car_repair", &"skateboard_ollie", &"skateboard_roll",
		&"train_horn", &"dog_bark", &"dog_pant", &"fox_yip", &"fishing_splash",
		&"cat_meow", &"rat_squeak", &"bird_chirp", &"boar_grunt",
		&"deer_call", &"squirrel_chatter", &"insect_buzz",
		&"urine_stream", &"zipper", &"npc_hurt", &"npc_die",
		&"mission_start", &"mission_complete", &"wanted_up", &"gang_recruit",
		&"ui_click", &"ui_confirm", &"ui_error",
	]
	for k: StringName in expected_keys:
		var s: AudioStream = AudioDirector.get_stream(k)
		assert_not_null(s, "SoundBankSynth Sound '%s' im AudioDirector verfuegbar" % String(k))
		if s is AudioStreamWAV:
			assert_gt((s as AudioStreamWAV).data.size(), 1000, "Sound '%s' ist nicht stumm/leer" % String(k))
	assert_gte(AudioDirector.get_bus_index_safe(&"Radio"), 0, "Radio-Audiobus im AudioServer angelegt")


func test_simlish_voice_is_pure_simlish_and_synthesizes_speech() -> void:
	var moods: Array[String] = [
		"greet", "chat", "laugh", "angry", "panic", "pain", "surrender",
		"police", "chill", "phone", "disgust", "alarm", "question",
		"surprise", "drink", "music", "high", "hostage", "threat", "deal",
		"happy", "flirt", "fear", "shop", "drunk", "hurt", "cheer",
		"mission", "whisper", "argument", "angler",
	]
	for i: int in moods.size():
		var m: String = moods[i]
		var u: Dictionary = SimlishVoice.generate_utterance(1000 + i * 37, m)
		var txt: String = String(u.get("text", ""))
		var trans: String = String(u.get("translation", ""))
		assert_false(txt.is_empty(), "Simlish-Spruch fuer Stimmung '%s' nicht leer" % m)
		assert_true(SimlishVoice.is_pure_simlish(txt),
			"Text '%s' fuer '%s' ist reines Simlish ohne echtes DE/EN" % [txt, m])
		assert_false(trans.is_empty(), "Deutsche Uebersetzung fuer '%s' nicht leer" % m)
		assert_gt(trans.length(), 8, "Uebersetzung '%s' fuer '%s' ist ein verstaendlicher Satz" % [trans, m])
		assert_ne(trans, txt, "Uebersetzung unterscheidet sich vom reinen Simlish")
		var wav: AudioStreamWAV = SimlishVoice.synth_voice_clip(100 + i, m)
		assert_not_null(wav, "Simlish-Formant-WAV fuer '%s' erzeugt" % m)
		assert_gt(wav.data.size(), 8000, "Simlish-WAV '%s' hat Hoerdauer" % m)

	assert_false(SimlishVoice.is_pure_simlish("Hallo wie geht es dir"), "Echtdeutsch abgelehnt")
	assert_false(SimlishVoice.is_pure_simlish("What are you doing police"), "Echtenglisch abgelehnt")


func test_npc_speech_bubble_sits_beside_head_and_displays_translation() -> void:
	var actor := HumanoidActor.new()
	add_child_autofree(actor)
	await get_tree().process_frame
	var utt: Dictionary = actor.speak_simlish("police", 2.0)
	assert_false(utt.is_empty(), "HumanoidActor spricht Simlish")
	assert_true(SimlishVoice.is_pure_simlish(String(utt.get("text", ""))),
		"Sprechblasen-Audio-Text bleibt reines Simlish")
	var trans: String = String(utt.get("translation", ""))
	assert_false(trans.is_empty(), "Speak-Resultat enthaelt klare Uebersetzung")
	var bubble: NpcSpeechBubble = actor.behavior.speech_bubble
	assert_not_null(bubble, "NpcSpeechBubble an HumanoidActor angehaengt")
	assert_true(bubble.is_speaking(), "Sprechblase ist aktiv sichtbar")
	assert_eq(bubble.last_translation(), trans, "Sprechblase speichert klare Uebersetzung")
	assert_true(bubble.shown_text().contains(trans),
		"Sichtbarer Sprechblasen-Text enthaelt klare deutsche Uebersetzung")
	assert_gt(absf(bubble.position.x), 0.35, "Sprechblase sitzt seitlich neben dem NPC")
	assert_gt(bubble.position.y, 1.5, "Sprechblase sitzt auf Kopfhoehe")


func test_npc_dialogue_and_cutscene_provide_readable_translations() -> void:
	var actor := HumanoidActor.new()
	actor.is_police = true
	add_child_autofree(actor)
	var player := Node3D.new()
	add_child_autofree(player)
	await get_tree().process_frame
	var talked: Dictionary = NpcDialogueHelper.perform_talk(actor, player)
	var tr_talk: String = String(talked.get("translation", ""))
	assert_false(tr_talk.is_empty(), "NpcDialogueHelper liefert klare Uebersetzung")

	var cd := CutsceneDirector.new()
	add_child_autofree(cd)
	await get_tree().process_frame
	var preset: Dictionary = cd._build_preset("alex_intro", Vector3.ZERO)
	var events: Array = preset.get("events", []) as Array
	var checked: int = 0
	for ev_v: Variant in events:
		var ev: Dictionary = ev_v as Dictionary
		if String(ev.get("type", "")) == "simlish":
			assert_false(String(ev.get("caption", "")).is_empty(),
				"Cutscene-Simlish-Event hat klare deutsche Untertitel-Caption")
			checked += 1
	assert_gt(checked, 0, "Cutscene enthaelt Simlish-Dialogevents mit Untertiteln")
