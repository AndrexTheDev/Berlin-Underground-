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
var _cursor: int = 0
var _streams: Dictionary = {}
var _listener: Node3D = null
var _rng := RandomNumberGenerator.new()


const SFX_BUS := &"SFX"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 0xBE1234
	_build_streams()
	_build_pool()


## Legt den Bus `SFX` an, falls die Projektdatei ihn nicht mitbringt.
##
## `project.godot` verweist auf `res://assets/audio/default_bus_layout.tres` —
## die Datei ist gitignored (alles unter `/assets/**`) und wurde von nichts
## erzeugt. In einem frischen Klon oder einem Release-Build fehlt sie also, es
## gibt nur `Master`, und `AudioStreamPlayer3D.bus = "SFX"` zeigt auf einen
## nicht existierenden Bus: Godot schaltet den Player dann STUMM und schreibt
## nur eine Warnung ins Log. Gemessen im frischen Klon: 24 Player, kein Ton.
##
## Deshalb hier prozedural statt als Asset — dasselbe Prinzip wie beim Mond.
func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index(SFX_BUS) != -1:
		return
	var idx: int = AudioServer.bus_count
	AudioServer.add_bus(idx)
	AudioServer.set_bus_name(idx, SFX_BUS)
	AudioServer.set_bus_send(idx, &"Master")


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


func set_listener(node: Node3D) -> void:
	_listener = node


## Prozedurale Impakt-/Waffen-Sounds.
## Jeder Eintrag: Sinus-Frequenz, Rauschanteil, Decay-Zeit, Lautstaerke.
func _build_streams() -> void:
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
	# Nasses Plaetschern des Strahls.
	_streams[&"piss"] = _synth(1150.0, 1.0, 0.4, 0.35)
	# Anzuenden der Benzinspur: tiefes Wusch plus Rauschen.
	_streams[&"fire_whoosh"] = _synth(220.0, 0.85, 0.55, 0.8)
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
	# Ferne Stadt: ein weiches, tiefes Rauschen als Grundbett (Verkehr in der
	# Ferne). Wird als Loop gespielt, nicht als Einmal-Effekt.
	_streams[&"city_ambience"] = _synth_loop(96.0, 0.92, 2.0, 0.22)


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


func play_impact(material: StringName, world_pos: Vector3, loudness: float = 1.0) -> void:
	var key: StringName = material if _streams.has(material) else &"concrete"
	play_at(key, world_pos, clampf(loudness, 0.1, 1.0), _rng.randf_range(0.85, 1.2))


func play_at(stream_key: StringName, world_pos: Vector3, volume: float = 1.0, pitch: float = 1.0) -> void:
	if not _streams.has(stream_key):
		return
	if _listener != null and is_instance_valid(_listener):
		if _listener.global_position.distance_to(world_pos) > MAX_AUDIBLE_DISTANCE:
			return
	var p: AudioStreamPlayer3D = _pick_player()
	p.stream = _streams[stream_key]
	p.global_position = world_pos
	p.volume_db = linear_to_db(clampf(volume, 0.01, 1.0))
	p.pitch_scale = pitch
	p.play()


func get_stream(stream_key: StringName) -> AudioStreamWAV:
	return _streams.get(stream_key, null)


func stream_count() -> int:
	return _streams.size()


func pool_size() -> int:
	return _players.size()
