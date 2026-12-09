extends Node
## AudioDirector — zentraler, gedeckelter Sound-Pool.
##
## Warum kein AudioStreamPlayer3D pro Prop?
##   Bei 300+ physikalischen Strassenobjekten waeren das 300 Nodes + 300
##   AudioServer-Streams. Stattdessen: fester Pool von 24 Playern, Round-Robin,
##   Distanz-Culling relativ zur Kamera. Das ist der groesste Einzelgewinn fuer
##   iGPU + 8 GB RAM.
##
## Asset-Strategie: alle Sounds werden prozedural erzeugt (AudioStreamWAV aus
## Sinus/Rausch-Envelopes). Das haelt das Repo frei von urheberrechtlich
## problematischen Samples und ist zu 100 % lizenzsicher (eigene Generierung).

const POOL_SIZE: int = 24
const MAX_AUDIBLE_DISTANCE: float = 48.0
const STREAM_RATE: int = 22050

var _players: Array[AudioStreamPlayer3D] = []
var _occluded_players: Array[AudioStreamPlayer3D] = []
var _occluded_cursor: int = 0
var _ui_players: Array[AudioStreamPlayer] = []
var _ui_cursor: int = 0
var _cursor: int = 0
var _streams: Dictionary = {}
var _listener: Node3D = null
var _rng := RandomNumberGenerator.new()


const SFX_BUS := &"SFX"
const RADIO_BUS := &"Radio"
const AMBIENCE_BUS := &"Ambience"
const EXTERIOR_SFX_BUS := &"ExteriorSFX"
const INTERIOR_SFX_BUS := &"InteriorSFX"
const CLUB_MUSIC_BUS := &"ClubMusic"
const OCCLUDED_SFX_BUS := &"OccludedSFX"
const SFX_SUBBUSES: Array[StringName] = [
	AMBIENCE_BUS,
	EXTERIOR_SFX_BUS,
	INTERIOR_SFX_BUS,
	CLUB_MUSIC_BUS,
	OCCLUDED_SFX_BUS,
]

var radio: RadioDirector = null
var _acoustic_director: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 0xBE1234
	radio = RadioDirector.new()
	_build_streams()
	_build_pool()


func set_acoustic_director(node: Node) -> void:
	_acoustic_director = node


func get_acoustic_director() -> Node:
	return _acoustic_director


func _ensure_sfx_bus() -> void:
	for bname: StringName in [SFX_BUS, RADIO_BUS]:
		if AudioServer.get_bus_index(bname) != -1:
			continue
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bname)
		AudioServer.set_bus_send(idx, &"Master")
	var main_sfx_idx: int = AudioServer.get_bus_index(SFX_BUS)
	if main_sfx_idx != -1 and AudioServer.get_bus_effect_count(main_sfx_idx) == 0:
		_install_subbus_effects(SFX_BUS, main_sfx_idx)
	for sub: StringName in SFX_SUBBUSES:
		var sidx: int = AudioServer.get_bus_index(sub)
		if sidx == -1:
			sidx = AudioServer.bus_count
			AudioServer.add_bus(sidx)
			AudioServer.set_bus_name(sidx, sub)
			AudioServer.set_bus_send(sidx, SFX_BUS)
		if AudioServer.get_bus_effect_count(sidx) == 0:
			_install_subbus_effects(sub, sidx)


func _install_subbus_effects(sub: StringName, bus_idx: int) -> void:
	var lpf := AudioEffectLowPassFilter.new()
	lpf.cutoff_hz = 19500.0
	lpf.resonance = 0.5
	var rev := AudioEffectReverb.new()
	rev.room_size = 0.35
	rev.damping = 0.60
	rev.wet = 0.10
	rev.dry = 0.95
	match sub:
		SFX_BUS:
			AudioServer.add_bus_effect(bus_idx, lpf, 0)
			AudioServer.add_bus_effect(bus_idx, rev, 1)
			AudioServer.set_bus_effect_enabled(bus_idx, 1, false)
			var sdel := AudioEffectDelay.new()
			sdel.dry = 1.0
			sdel.tap1_active = true
			sdel.tap1_delay_ms = 68.0
			sdel.tap1_level_db = -16.0
			sdel.tap2_active = true
			sdel.tap2_delay_ms = 142.0
			sdel.tap2_level_db = -22.0
			AudioServer.add_bus_effect(bus_idx, sdel, 2)
			AudioServer.set_bus_effect_enabled(bus_idx, 2, false)
		AMBIENCE_BUS:
			lpf.cutoff_hz = 16500.0
			AudioServer.add_bus_effect(bus_idx, lpf, 0)
			AudioServer.add_bus_effect(bus_idx, rev, 1)
		EXTERIOR_SFX_BUS:
			AudioServer.add_bus_effect(bus_idx, lpf, 0)
			var edel := AudioEffectDelay.new()
			edel.dry = 1.0
			edel.tap1_active = true
			edel.tap1_delay_ms = 68.0
			edel.tap1_level_db = -16.0
			edel.tap2_active = true
			edel.tap2_delay_ms = 142.0
			edel.tap2_level_db = -22.0
			AudioServer.add_bus_effect(bus_idx, edel, 1)
			AudioServer.set_bus_effect_enabled(bus_idx, 1, false)
			AudioServer.add_bus_effect(bus_idx, rev, 2)
			AudioServer.set_bus_effect_enabled(bus_idx, 2, false)
		INTERIOR_SFX_BUS:
			lpf.cutoff_hz = 18500.0
			AudioServer.add_bus_effect(bus_idx, lpf, 0)
			rev.wet = 0.24
			AudioServer.add_bus_effect(bus_idx, rev, 1)
			var idel := AudioEffectDelay.new()
			idel.dry = 1.0
			idel.tap1_active = true
			idel.tap1_delay_ms = 115.0
			idel.tap1_level_db = -12.0
			idel.tap2_active = true
			idel.tap2_delay_ms = 230.0
			idel.tap2_level_db = -18.0
			AudioServer.add_bus_effect(bus_idx, idel, 2)
			AudioServer.set_bus_effect_enabled(bus_idx, 2, false)
		CLUB_MUSIC_BUS:
			lpf.cutoff_hz = 320.0
			AudioServer.add_bus_effect(bus_idx, lpf, 0)
			rev.room_size = 0.72
			rev.wet = 0.16
			AudioServer.add_bus_effect(bus_idx, rev, 1)
		OCCLUDED_SFX_BUS:
			lpf.cutoff_hz = 620.0
			AudioServer.add_bus_effect(bus_idx, lpf, 0)
			rev.room_size = 0.52
			rev.wet = 0.24
			AudioServer.add_bus_effect(bus_idx, rev, 1)


func _build_pool() -> void:
	_ensure_sfx_bus()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.bus = SFX_BUS
		p.max_distance = MAX_AUDIBLE_DISTANCE
		p.unit_size = 8.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.85
		add_child(p)
		_players.append(p)
	for k in 6:
		var op := AudioStreamPlayer3D.new()
		op.bus = OCCLUDED_SFX_BUS
		op.max_distance = MAX_AUDIBLE_DISTANCE
		op.unit_size = 7.0
		op.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		op.panning_strength = 0.85
		add_child(op)
		_occluded_players.append(op)
	for j in 3:
		var up := AudioStreamPlayer.new()
		up.bus = SFX_BUS
		add_child(up)
		_ui_players.append(up)


func set_listener(node: Node3D) -> void:
	_listener = node


## Prozedurale Impakt-/Waffen-Sounds.
## Jeder Eintrag: Sinus-Frequenz, Rauschanteil, Decay-Zeit, Lautstaerke.
## Echte Sounds aus `assets/audio/` (Kenney, CC0 1.0) -> synthetischer Ersatz.
##
## Die Dateien sind seit 2026-12-01 eingecheckt; fehlt eine (aelterer
## Checkout, geloeschte Datei), wird der prozedurale Stream genommen. Das Spiel
## klingt dann anders, aber es klingt — ein fehlender Sound darf kein Fehler
## sein.
##
## Nur Ereignisse mit echtem Gegenstueck sind zugeordnet. `explosion`,
## `dismember`, `piss` und `siren` haben in den Kenney-Paketen kein passendes
## Gegenstueck und bleiben synthetisch: eine UI-Klickdatei als Explosion zu
## spielen waere schlechter als der Synthesizer.
const FILE_STREAMS: Dictionary = {
	&"gunshot_pistol": "blaster.ogg",
	&"gunshot_smg": "blaster_repeater.ogg",
	&"gunshot_shotgun": "blaster_repeater.ogg",
	&"melee_swing": "weapon_change.ogg",
	&"weapon_switch": "weapon_change.ogg",
	&"jump": "jump_a.ogg",
	&"jump_b": "jump_b.ogg",
	&"jump_c": "jump_c.ogg",
	&"land": "land.ogg",
	&"npc_hurt": "enemy_hurt.ogg",
	&"npc_die": "enemy_destroy.ogg",
	&"enemy_attack": "enemy_attack.ogg",
	&"footstep": "walking.ogg",
	&"glass": "placement-a.ogg",
	&"wood": "placement-b.ogg",
	&"plastic": "placement-c.ogg",
	&"placement_d": "placement-d.ogg",
	&"ui_place": "placement-d.ogg",
	&"metal": "removal-a.ogg",
	&"concrete": "removal-b.ogg",
	&"removal_c": "removal-c.ogg",
	&"ui_remove": "removal-c.ogg",
	&"bsr_deckel": "removal-d.ogg",
	&"ui_rotate": "rotate.ogg",
	&"taser_zap": "blaster.ogg",
	&"city_ambience": "ambience.ogg",
	&"ui_click": "ui/click_001.wav",
	&"ui_confirm": "ui/confirmation_001.wav",
	&"pickup": "ui/drop_001.wav",
	&"ui_error": "ui/error_001.wav",
	&"ui_open": "ui/open_001.wav",
	&"ui_close": "ui/close_001.wav",
}

## Klaenge, die SYNTHETISCH bleiben muessen, mit Begruendung.
##
## Gemessen (2026-12-01, Dauer je Datei):
##   * `toggle.ogg` ist 0,01 s und `rotate.ogg` 0,03 s — das sind Klick-
##     Fragmente, kein hörbares Ampelticken. Ein 10-ms-Sample klingt nach
##     nichts; der Synthesizer liefert 50 ms mit definierter Tonhoehe.
##   * `cobble_step` braucht einen DUMPFEREN Klang als `footstep`. Beide auf
##     `walking.ogg` zu legen macht den Unterschied kaputt, den der Test
##     `test_kopfstein_klingt_dumpfer_als_asphalt` festhaelt.
##   * `explosion`, `dismember`, `siren`, `piss`, `engine`, `fire_whoosh`
##     haben in den Kenney-Paketen kein Gegenstueck.
const SYNTH_ONLY: Array[StringName] = [
	&"ampel_rot", &"ampel_gruen", &"cobble_step", &"explosion", &"dismember",
	&"siren", &"piss", &"engine", &"fire_whoosh", &"gunshot_shotgun",
	&"melee_swing", &"voice_comment",
]

const AUDIO_DIR: String = "res://assets/audio"


## Laedt die echte Datei, wenn es sie gibt. Sonst null.
func _load_file_stream(key: StringName) -> AudioStream:
	if not FILE_STREAMS.has(key):
		return null
	var pfad: String = "%s/%s" % [AUDIO_DIR, FILE_STREAMS[key]]
	if not ResourceLoader.exists(pfad):
		return null
	return load(pfad) as AudioStream


func _build_streams() -> void:
	_assign_procedural()
	# Danach die echten Dateien darueberlegen. Getrennt, damit die Reihenfolge
	# eindeutig ist: prozedural ist die Grundlage, die Datei gewinnt.
	for key: StringName in FILE_STREAMS:
		var stream: AudioStream = _load_file_stream(key)
		if stream != null:
			_streams[key] = stream
	# Radio-Sender (90er HipHop, 2000er 130 BPM Techno, Reggae/Dancehall, MP3-Ordner)
	if radio == null:
		radio = RadioDirector.new()
	var radio_streams: Dictionary = radio.build_all_streams()
	for rkey: Variant in radio_streams.keys():
		_streams[rkey] = radio_streams[rkey]
	# Alle fehlenden Gameplay-Soundeffekte & prozedurale Simlish-Stimmen
	SoundBankSynth.fill_missing_streams(_streams, _rng)
	SimlishVoice.build_voice_bank(_streams)
	# Die Stadtatmosphaere ist ein Loop — das muss am Stream stehen, sonst
	# hoert man nach 63 s Stille.
	var ambience: AudioStream = _streams.get(&"city_ambience")
	if ambience is AudioStreamOggVorbis:
		(ambience as AudioStreamOggVorbis).loop = true


func _synth_club_loop() -> AudioStreamWAV:
	# 128 BPM (0.46875 s/Beat -> 4 Beats = 1.875 s nahtloser Berliner Techno-Kick/Bass-Loop)
	var duration: float = 1.875
	var samples: int = int(float(STREAM_RATE) * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var beat_len: float = duration / 4.0
	for i in samples:
		var t: float = float(i) / float(STREAM_RATE)
		var bt: float = fmod(t, beat_len)
		var env: float = exp(-bt * 11.0)
		var kick_freq: float = 48.0 + 95.0 * exp(-bt * 34.0)
		var kick: float = sin(TAU * kick_freq * bt) * env
		var offbeat_t: float = fmod(t + beat_len * 0.5, beat_len)
		var sub_bass: float = sin(TAU * 55.0 * t) * exp(-offbeat_t * 6.0) * 0.45
		var hat: float = _rng.randf_range(-0.18, 0.18) * exp(-offbeat_t * 28.0)
		var s: int = clampi(int((kick * 0.65 + sub_bass + hat) * 0.62 * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = STREAM_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples
	return wav


## Die synthetischen Streams, unveraendert wie zuvor.
func _assign_procedural() -> void:
	_streams[&"wood"] = _synth(180.0, 0.55, 0.10, 0.75)
	_streams[&"metal"] = _synth(760.0, 0.25, 0.34, 0.6)
	_streams[&"concrete"] = _synth(110.0, 0.7, 0.08, 0.7)
	_streams[&"plastic"] = _synth(420.0, 0.45, 0.07, 0.55)
	_streams[&"glass"] = _synth(1450.0, 0.35, 0.22, 0.5)
	_streams[&"flesh"] = _synth(95.0, 0.9, 0.14, 0.9)
	_streams[&"explosion"] = _synth(48.0, 1.0, 0.75, 1.0)
	_streams[&"gunshot_pistol"] = _synth(240.0, 0.85, 0.16, 0.95)
	_streams[&"gunshot_shotgun"] = _synth(70.0, 1.0, 0.42, 1.0)
	_streams[&"gunshot_smg"] = _synth(300.0, 0.7, 0.09, 0.8)
	_streams[&"melee_swing"] = _synth(620.0, 0.6, 0.11, 0.45)
	_streams[&"dismember"] = _synth(140.0, 0.95, 0.28, 0.85)
	_streams[&"siren"] = _synth(880.0, 0.05, 0.9, 0.5)
	_streams[&"engine"] = _synth(72.0, 0.35, 0.5, 0.45)
	_streams[&"footstep"] = _synth(150.0, 0.8, 0.06, 0.35)
	# Kommentar eines Passanten (z. B. "Ey! Nicht hier!" beim Pinkeln). Bewusst
	# ein kurzer, tonhoehenvariierter Laut statt eines Dialogsystems.
	_streams[&"voice_comment"] = _synth(320.0, 0.35, 0.18, 0.5)
	_streams[&"piss"] = _synth(1150.0, 1.0, 0.4, 0.35)
	_streams[&"fire_extinguish"] = _synth(1680.0, 0.96, 0.45, 0.55)
	_streams[&"fire_whoosh"] = _synth(220.0, 0.85, 0.55, 0.8)
	_streams[&"dog_bark"] = _synth_bark()
	_streams[&"lasso_throw"] = _synth(440.0, 0.72, 0.22, 0.52)
	_streams[&"lasso_tie"] = _synth(280.0, 0.55, 0.15, 0.55)
	_streams[&"train_bell"] = _synth_train_bell()
	_streams[&"pump_fill"] = _synth(340.0, 0.45, 0.28, 0.48)
	_streams[&"cash_register"] = _synth_cash()
	# --- Strassenbild-Runde -------------------------------------------------
	# Ampelmännchen-Ticken beim Umschalten: das trockene Doppelklicken der
	# Ost-Ampeln, hoch und kurz. Zwei Toene, damit es nicht wie ein Metronom
	# klingt (der Wechsel zwischen Rot und Gruen ist ein anderer Ton).
	_streams[&"ampel_rot"] = _synth(1320.0, 0.02, 0.05, 0.28)
	_streams[&"ampel_gruen"] = _synth(1760.0, 0.02, 0.05, 0.24)
	# BSR-Muelltonne: Blechdeckel auf Blech, kurz und scheppernd.
	_streams[&"bsr_deckel"] = _synth(540.0, 0.55, 0.12, 0.45)
	# Kopfsteinpflaster unter Reifen/Fuessen: dumpfes Mahlen statt Asphalt-
	# Klacken. Eigener Kanal, weil das Material den Klang macht, nicht das
	# Ereignis.
	_streams[&"cobble_step"] = _synth(190.0, 0.75, 0.07, 0.30)
	_streams[&"reload"] = _synth(520.0, 0.35, 0.14, 0.45)
	_streams[&"car_horn"] = _synth_horn()
	_streams[&"club_techno"] = _synth_club_loop()
	_streams[&"slowmo_enter"] = _synth(145.0, 0.35, 0.38, 0.55)
	_streams[&"slowmo_exit"] = _synth(380.0, 0.25, 0.26, 0.45)
	_streams[&"thunder"] = _synth(52.0, 0.96, 1.35, 0.95)
	_streams[&"rain_ambience"] = _synth_loop(260.0, 0.95, 1.8, 0.16)
	# Ferne Stadt: ein weiches, tiefes Rauschen als Grundbett (Verkehr in der
	# Ferne). Wird als Loop gespielt, nicht als Einmal-Effekt.
	_streams[&"city_ambience"] = _synth_loop(96.0, 0.92, 2.0, 0.22)


func set_time_scale_fx(scale_val: float) -> void:
	if AudioServer.get_bus_count() > 0:
		AudioServer.playback_speed_scale = clampf(scale_val, 0.42, 1.0)


func stream_for(stream_key: StringName) -> AudioStream:
	return _streams.get(stream_key, null) as AudioStream


func _synth_horn() -> AudioStreamWAV:
	var duration: float = 0.34
	var samples: int = int(float(STREAM_RATE) * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t: float = float(i) / float(STREAM_RATE)
		var env: float = minf(t * 25.0, 1.0) * minf((duration - t) * 20.0, 1.0)
		var wave: float = (sin(TAU * 415.0 * t) + 0.8 * sin(TAU * 523.0 * t)) * 0.42
		data.encode_s16(i * 2, clampi(int(wave * env * 32767.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = STREAM_RATE
	wav.data = data
	return wav


func _synth_bark() -> AudioStreamWAV:
	var duration: float = 0.28
	var samples: int = int(float(STREAM_RATE) * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t: float = float(i) / float(STREAM_RATE)
		var pulse: float = 1.0 if (t < 0.11 or t > 0.16) else 0.0
		var local_t: float = t if t < 0.13 else (t - 0.16)
		var env: float = pulse * exp(-maxf(local_t, 0.0) * 26.0)
		var freq: float = 340.0 - 150.0 * clampf(local_t * 10.0, 0.0, 1.0)
		var wave: float = (sin(TAU * freq * t) + 0.45 * sin(TAU * freq * 2.1 * t) + _rng.randf_range(-0.25, 0.25)) * 0.55
		data.encode_s16(i * 2, clampi(int(wave * env * 32767.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = STREAM_RATE
	wav.data = data
	return wav


func _synth_train_bell() -> AudioStreamWAV:
	var duration: float = 0.55
	var samples: int = int(float(STREAM_RATE) * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t: float = float(i) / float(STREAM_RATE)
		var freq: float = 659.25 if t < 0.22 else 523.25
		var local_t: float = t if t < 0.22 else (t - 0.22)
		var env: float = exp(-local_t * 7.5)
		var wave: float = (sin(TAU * freq * t) + 0.35 * sin(TAU * freq * 2.0 * t)) * 0.45
		data.encode_s16(i * 2, clampi(int(wave * env * 32767.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = STREAM_RATE
	wav.data = data
	return wav


func _synth_cash() -> AudioStreamWAV:
	var duration: float = 0.26
	var samples: int = int(float(STREAM_RATE) * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t: float = float(i) / float(STREAM_RATE)
		var freq: float = 1174.6 if t < 0.10 else 1567.98
		var env: float = exp(-t * 11.0)
		var wave: float = sin(TAU * freq * t) * 0.42
		data.encode_s16(i * 2, clampi(int(wave * env * 32767.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = STREAM_RATE
	wav.data = data
	return wav


func _synth_radio_loop(bpm: float, bass_hz: float) -> AudioStreamWAV:
	var beat_len: float = 60.0 / bpm
	var duration: float = beat_len * 4.0
	var samples: int = int(float(STREAM_RATE) * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t: float = float(i) / float(STREAM_RATE)
		var step_idx: int = int(floor(t / (beat_len * 0.5))) % 8
		var note_mult: float = [1.0, 1.0, 1.189, 1.0, 1.334, 1.189, 1.498, 1.189][step_idx]
		var bt: float = fmod(t, beat_len)
		var kick: float = sin(TAU * (52.0 + 75.0 * exp(-bt * 30.0)) * bt) * exp(-bt * 10.0)
		var bass: float = sin(TAU * bass_hz * note_mult * t) * 0.42
		var s: float = clampf((kick * 0.48 + bass * 0.55) * 0.45, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = STREAM_RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples
	return wav


func _synth(freq: float, noise_mix: float, decay: float, volume: float) -> AudioStreamWAV:
	var count: int = int(STREAM_RATE * maxf(decay, 0.02))
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for i in count:
		var t: float = float(i) / STREAM_RATE
		var env: float = exp(-t / maxf(decay * 0.35, 0.005))
		phase += TAU * freq * (1.0 + 0.6 * env) / STREAM_RATE
		var tone: float = sin(phase)
		var noise: float = _rng.randf_range(-1.0, 1.0)
		var sample: float = lerpf(tone, noise, noise_mix) * env * volume
		sample = clampf(sample, -1.0, 1.0)
		var v: int = int(sample * 32767.0)
		data.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = STREAM_RATE
	stream.stereo = false
	stream.data = data
	return stream


## Endlos-Schleife fuer das Stadtgrundbett: dieselbe Synthese, aber ohne
## abklingende Huelle — sonst waere die Stadt alle zwei Sekunden still.
## `AudioStreamWAV.loop_mode` macht daraus einen nahtlosen Loop.
func _synth_loop(freq: float, noise_mix: float, length: float,
		volume: float) -> AudioStreamWAV:
	var stream: AudioStreamWAV = _synth(freq, noise_mix, length, volume)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(STREAM_RATE * length)
	return stream


func _pick_player() -> AudioStreamPlayer3D:
	var p: AudioStreamPlayer3D = _players[_cursor]
	_cursor = (_cursor + 1) % POOL_SIZE
	return p


func _pick_occluded_player() -> AudioStreamPlayer3D:
	if _occluded_players.is_empty():
		return _pick_player()
	var p: AudioStreamPlayer3D = _occluded_players[_occluded_cursor]
	_occluded_cursor = (_occluded_cursor + 1) % _occluded_players.size()
	return p


func play_impact(material: StringName, world_pos: Vector3, loudness: float = 1.0) -> void:
	var key: StringName = material if _streams.has(material) else &"concrete"
	play_at(key, world_pos, clampf(loudness, 0.1, 1.0), _rng.randf_range(0.85, 1.2))


func play_at(stream_key: StringName, world_pos: Vector3, volume: float = 1.0, pitch: float = 1.0) -> void:
	if not _streams.has(stream_key):
		return
	if _listener != null and is_instance_valid(_listener):
		if _listener.global_position.distance_to(world_pos) > MAX_AUDIBLE_DISTANCE:
			return
	var target_bus: StringName = SFX_BUS
	var vol: float = volume
	if _acoustic_director != null and is_instance_valid(_acoustic_director) \
			and _acoustic_director.has_method("route_bus_for_sound"):
		target_bus = _acoustic_director.call("route_bus_for_sound", world_pos, stream_key)
	var p: AudioStreamPlayer3D
	if target_bus == OCCLUDED_SFX_BUS:
		p = _pick_occluded_player()
		vol *= 0.65
	else:
		p = _pick_player()
		p.bus = SFX_BUS
	p.stream = _streams[stream_key]
	p.global_position = world_pos
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.0))
	p.pitch_scale = pitch
	p.play()


func play_at_bus(stream_key: StringName, world_pos: Vector3, bus_name: StringName,
		volume: float = 1.0, pitch: float = 1.0) -> void:
	if not _streams.has(stream_key):
		return
	if _listener != null and is_instance_valid(_listener):
		if _listener.global_position.distance_to(world_pos) > MAX_AUDIBLE_DISTANCE:
			return
	_ensure_sfx_bus()
	var p: AudioStreamPlayer3D = _pick_occluded_player() if bus_name == OCCLUDED_SFX_BUS else _pick_player()
	if p.bus != OCCLUDED_SFX_BUS and bus_name == SFX_BUS:
		p.bus = SFX_BUS
	p.stream = _streams[stream_key]
	p.global_position = world_pos
	p.volume_db = linear_to_db(clampf(volume, 0.01, 1.0))
	p.pitch_scale = pitch
	p.play()


func play_simlish_at(mood: String, world_pos: Vector3, seed_val: int = 0,
		volume: float = 0.72) -> void:
	if _listener != null and is_instance_valid(_listener):
		if _listener.global_position.distance_to(world_pos) > MAX_AUDIBLE_DISTANCE:
			return
	var reg: int = absi(seed_val) % 3
	var key := StringName("simlish_%s_%d" % [mood, reg])
	if not _streams.has(key):
		key = StringName("simlish_%s" % mood)
	if not _streams.has(key):
		key = &"simlish_chat_1"
	if not _streams.has(key):
		key = &"voice_comment"
	var target_bus: StringName = SFX_BUS
	var vol: float = volume
	if _acoustic_director != null and is_instance_valid(_acoustic_director) \
			and _acoustic_director.has_method("route_bus_for_sound"):
		target_bus = _acoustic_director.call("route_bus_for_sound", world_pos, key)
	var p: AudioStreamPlayer3D
	if target_bus == OCCLUDED_SFX_BUS:
		p = _pick_occluded_player()
		vol *= 0.65
	else:
		p = _pick_player()
		p.bus = SFX_BUS
	p.stream = _streams.get(key)
	p.global_position = world_pos
	p.volume_db = linear_to_db(clampf(vol, 0.01, 1.0))
	p.pitch_scale = _rng.randf_range(0.92, 1.09)
	p.play()


## Rueckgabe ist `AudioStream`, nicht `AudioStreamWAV`: seit 2026-12-01 sind
## die echten Sounddateien .ogg (`AudioStreamOggVorbis`). Aufrufer, die den
## Typ brauchen, muessen casten — die WAV-Typisierung war eine Annahme aus der
## Zeit, als alles synthetisiert wurde.
func get_stream(stream_key: StringName) -> AudioStream:
	return _streams.get(stream_key, null)


func stream_count() -> int:
	return _streams.size()


func pool_size() -> int:
	return _players.size()


func play_ui(stream_key: StringName, volume: float = 0.55) -> void:
	if not _streams.has(stream_key) or _ui_players.is_empty():
		return
	var p: AudioStreamPlayer = _ui_players[_ui_cursor]
	_ui_cursor = (_ui_cursor + 1) % _ui_players.size()
	p.stream = _streams[stream_key]
	p.volume_db = linear_to_db(clampf(volume, 0.01, 1.0))
	p.play()


func set_bus_linear(bus_name: StringName, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.005)
	AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(linear, 0.001, 1.0)))


func get_bus_linear(bus_name: StringName) -> float:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1 or AudioServer.is_bus_mute(idx):
		return 0.0 if idx != -1 and AudioServer.is_bus_mute(idx) else 1.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(idx)), 0.0, 1.0)


func get_bus_index_safe(bus_name: StringName) -> int:
	_ensure_sfx_bus()
	return AudioServer.get_bus_index(bus_name)
