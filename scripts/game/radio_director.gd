class_name RadioDirector
extends RefCounted
## Prozedurales Berliner Autoradio (3 synthetische Sender + 1 MP3-Ordner-Sender).
##
## Sender:
##   0 — Aus
##   1 — 90er Berlin Underground (Boom-Bap HipHop ~92 BPM, Swing-Hats, Rhodes-Stabs, Sub-Bass, Scratch)
##   2 — Berlin Techno 130 BPM (2000er Ostgut/Tresor 130 BPM, 909-Kick, 303-Acid-Filter, Delay-Stabs)
##   3 — Kreuzberg Dancehall (Reggae/Dancehall ~96 BPM, One-Drop/Dembow, Offbeat-Skank, Dub-Bass)
##   4 — Kiez-Tape (MP3-Ordner: scannt user://radio_mp3/, ./radio_mp3/ & res://assets/audio/radio_mp3/)

const RATE: int = 22050
const TAB_SIZE: int = 2048
const DEFAULT_USER_MP3_DIR: String = "user://radio_mp3"
const DEFAULT_ASSET_MP3_DIR: String = "res://assets/audio/radio_mp3"

const STATIONS: Array[String] = [
	"Aus",
	"90er Berlin Underground",
	"Berlin Techno 130 BPM",
	"Kreuzberg Dancehall",
	"Kiez-Tape (MP3-Ordner)",
]

const STATION_KEYS: Array[StringName] = [
	&"",
	&"radio_hiphop",
	&"radio_techno2k",
	&"radio_reggae",
	&"radio_mp3_idle",
]

var custom_mp3_dir: String = ""
var scan_dirs: PackedStringArray = PackedStringArray()
var mp3_paths: Array[String] = []
var mp3_files: PackedStringArray = PackedStringArray():
	get:
		return PackedStringArray(mp3_paths) if not mp3_paths.is_empty() else mp3_files
	set(val):
		mp3_files = val
		mp3_paths.clear()
		for p: String in val:
			mp3_paths.append(p)
var mp3_index: int = 0
var _streams: Dictionary = {}
var _sine_tab: PackedFloat32Array = PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 0x90B32000
	_build_tables()


func _build_tables() -> void:
	_sine_tab.resize(TAB_SIZE)
	for i: int in range(TAB_SIZE):
		_sine_tab[i] = sin(TAU * float(i) / float(TAB_SIZE))


func _osc_sin(phase_cycles: float) -> float:
	var f: float = phase_cycles - floor(phase_cycles)
	var idx: int = int(f * float(TAB_SIZE)) % TAB_SIZE
	if idx < 0:
		idx += TAB_SIZE
	return _sine_tab[idx]


func _osc_saw(phase_cycles: float) -> float:
	var f: float = phase_cycles - floor(phase_cycles)
	return f * 2.0 - 1.0


func _osc_tri(phase_cycles: float) -> float:
	var f: float = phase_cycles - floor(phase_cycles)
	return 4.0 * absf(f - 0.5) - 1.0


func build_all_streams() -> Dictionary:
	_streams.clear()
	_streams[&"radio_hiphop"] = _synth_90s_berlin_hiphop()
	_streams[&"radio_techno2k"] = _synth_2000s_berlin_techno_130()
	_streams[&"radio_reggae"] = _synth_reggae_dancehall()
	_streams[&"radio_mp3_idle"] = _synth_pirate_tape_interlude()
	# Abwaertskompatible & semantische Aliase
	_streams[&"radio_techno"] = _streams[&"radio_techno2k"]
	_streams[&"radio_kiez"] = _streams[&"radio_hiphop"]
	_streams[&"radio_underground"] = _streams[&"radio_hiphop"]
	_streams[&"radio_dancehall"] = _streams[&"radio_reggae"]
	ensure_mp3_folder_ready()
	refresh_mp3_folder()
	return _streams


func build_procedural_streams() -> Dictionary:
	return build_all_streams()


func get_stream(key: StringName) -> AudioStream:
	return _streams.get(key, null) as AudioStream


## --------------------------------------------------------- Sender 1: 90s Berlin Underground HipHop
## 92 BPM, 8 Beats (2 Takte = 5.21739 s) nahtloser Boom-Bap-Loop.
func _synth_90s_berlin_hiphop() -> AudioStreamWAV:
	var bpm: float = 92.0
	var beat: float = 60.0 / bpm
	var dur: float = beat * 8.0
	var n: int = int(round(dur * float(RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	# Cm9 -> Fm9 -> Abmaj7 -> G7 Grundtoene (Hz)
	var bass_roots: Array[float] = [65.41, 65.41, 87.31, 87.31, 51.91, 51.91, 49.00, 61.74]
	var chord_freqs: Array = [
		[261.63, 311.13, 392.00, 466.16],
		[174.61, 207.65, 261.63, 311.13],
		[207.65, 261.63, 311.13, 392.00],
		[196.00, 246.94, 293.66, 349.23],
	]
	var lp_vinyl: float = 0.0
	var lp_rhodes: float = 0.0
	var bass_ph: float = 0.0
	var wobble_ph: float = 0.0

	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var beat_pos: float = t / beat
		var step16: int = int(floor(beat_pos * 4.0)) % 32
		# 62% MPC-Swing fuer ungerade 16tel
		var step_frac: float = fmod(beat_pos * 4.0, 1.0)
		var swing_shift: float = 0.22 if (step16 % 2 == 1) else 0.0
		var st: float = maxf(0.0, (step_frac - swing_shift) * (beat * 0.25))

		# Kick auf 0, 6, 8, 10, 14, 16, 22, 24, 28
		var kick_hits: Array[int] = [0, 6, 8, 10, 14, 16, 22, 24, 28]
		var kick: float = 0.0
		if step16 in kick_hits:
			var k_env: float = exp(-st * 18.0)
			var k_f: float = 48.0 + 105.0 * exp(-st * 45.0)
			kick = _osc_sin(k_f * st) * k_env * 0.85

		# Knackige Boom-Bap Snare auf Beats 1, 3, 5, 7 (Steps 4, 12, 20, 28 -> hier 4,12,20,28)
		var snare: float = 0.0
		if step16 in [4, 12, 20, 28]:
			var s_env: float = exp(-st * 22.0)
			var s_body: float = _osc_sin(195.0 * st) * exp(-st * 30.0)
			var s_noise: float = _rng.randf_range(-1.0, 1.0)
			snare = (s_body * 0.45 + s_noise * 0.65) * s_env * 0.62

		# Swung Closed Hi-Hat auf allen 8teln + Ghost-Hats
		var hat: float = 0.0
		if (step16 % 2 == 0) or (step16 in [3, 7, 15, 23, 31]):
			var h_acc: float = 0.28 if (step16 % 4 == 2) else 0.16
			hat = _rng.randf_range(-1.0, 1.0) * exp(-st * 58.0) * h_acc

		# Warmer Sub-Bass im Boom-Bap-Groove
		var bar_beat: int = int(floor(beat_pos)) % 8
		var b_freq: float = bass_roots[bar_beat]
		if step16 in [7, 15, 23, 31]:
			b_freq *= 1.5
		bass_ph += b_freq / float(RATE)
		var b_env: float = 1.0 - 0.35 * step_frac
		var bass: float = (_osc_sin(bass_ph) * 0.78 + _osc_tri(bass_ph * 2.0) * 0.18) * b_env * 0.48

		# Fender-Rhodes Sample-Chords mit Tape-Wobble & 12-Bit-Charakter
		var chord_idx: int = (int(floor(beat_pos / 2.0))) % 4
		var c_t: float = fmod(t, beat * 2.0)
		var c_env: float = exp(-c_t * 2.3) * (1.0 - exp(-c_t * 70.0))
		wobble_ph += 0.35 / float(RATE)
		var wow: float = 1.0 + 0.004 * _osc_sin(wobble_ph)
		var chord_raw: float = 0.0
		var freqs: Array = chord_freqs[chord_idx]
		for fi: int in range(freqs.size()):
			var cf: float = float(freqs[fi]) * wow
			chord_raw += _osc_sin(cf * t) * 0.24 + _osc_sin(cf * 2.0 * t) * 0.05
		lp_rhodes = lerpf(lp_rhodes, chord_raw * c_env, 0.28)

		# Vinyl-Scratch-Akzent am Taktende (Step 30-31)
		var scratch: float = 0.0
		if step16 >= 30:
			var sc_t: float = fmod(t, beat * 0.5)
			var sc_f: float = 340.0 + 280.0 * _osc_sin(sc_t * 14.0)
			scratch = _osc_saw(sc_f * sc_t) * exp(-sc_t * 9.0) * 0.14

		# Subtiles Vinyl-Knistern
		var crackle: float = 0.0
		if _rng.randf() < 0.004:
			crackle = _rng.randf_range(-0.18, 0.18)
		lp_vinyl = lerpf(lp_vinyl, crackle + _rng.randf_range(-0.015, 0.015), 0.25)

		var mix: float = kick + snare + hat + bass + lp_rhodes * 0.72 + scratch + lp_vinyl
		# SP-1200 Soft-Clip Saturation
		buf[i] = tanh(mix * 1.15) * 0.72

	return _pack_wav_loop(buf)


## --------------------------------------------------------- Sender 2: 2000er Berliner 130 BPM Techno / Elektro
## Exakt 130.0 BPM, 8 Beats (3.6923 s) nahtloser Ostgut/Tresor Acid-Techno-Loop mit Delay.
func _synth_2000s_berlin_techno_130() -> AudioStreamWAV:
	var bpm: float = 130.0
	var beat: float = 60.0 / bpm
	var dur: float = beat * 8.0
	var n: int = int(round(dur * float(RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	# 16tel Acid-Bassline-Muster (Hz, A-Moll / Phrygisch)
	var acid_notes: Array[float] = [
		55.0, 55.0, 110.0, 55.0, 65.41, 55.0, 73.42, 61.74,
		55.0, 82.41, 55.0, 110.0, 65.41, 61.74, 73.42, 55.0,
	]
	var acid_accents: Array[float] = [
		1.0, 0.4, 0.9, 0.5, 0.85, 0.4, 0.95, 0.6,
		1.0, 0.7, 0.45, 1.0, 0.8, 0.5, 0.9, 0.75,
	]
	var acid_ph: float = 0.0
	var lp_acid: float = 0.0
	var bp_acid: float = 0.0
	var delay_len: int = int(round(beat * 0.75 * float(RATE)))
	var delay_buf := PackedFloat32Array()
	delay_buf.resize(delay_len)
	var d_idx: int = 0

	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var bt: float = fmod(t, beat)
		var step16: int = int(floor(t / (beat * 0.25))) % 16
		var st: float = fmod(t, beat * 0.25)

		# Treibender 909 Kick (jeder Beat)
		var kick_env: float = exp(-bt * 11.5)
		var kick_f: float = 46.0 + 135.0 * exp(-bt * 42.0)
		var kick: float = _osc_sin(kick_f * bt) * kick_env * 0.88

		# Offbeat Open Hi-Hat (zwischen den Kicks)
		var off_t: float = fmod(t + beat * 0.5, beat)
		var off_hat: float = _rng.randf_range(-1.0, 1.0) * exp(-off_t * 24.0) * 0.26

		# 909 Clap auf Beat 2 & 4 (jeder zweite Beat)
		var clap_t: float = fmod(t + beat, beat * 2.0)
		var clap: float = 0.0
		if clap_t < 0.14:
			var burst: float = 1.0 if (clap_t < 0.015 or (clap_t > 0.025 and clap_t < 0.04)) else exp(-(clap_t - 0.04) * 28.0)
			clap = _rng.randf_range(-1.0, 1.0) * burst * 0.36

		# 303 Acid Sawtooth + State-Variable Resonanzfilter
		var af: float = acid_notes[step16]
		var acc: float = acid_accents[step16]
		acid_ph += af / float(RATE)
		var raw_saw: float = _osc_saw(acid_ph)
		var lfo: float = 0.5 + 0.5 * _osc_sin(t / dur)
		var cutoff: float = clampf((0.08 + 0.26 * acc + 0.14 * lfo) * exp(-st * (6.0 - 2.5 * acc)), 0.04, 0.55)
		var res: float = 0.52
		var hp: float = raw_saw - lp_acid - (1.0 - res) * bp_acid
		bp_acid += cutoff * hp
		lp_acid += cutoff * bp_acid
		var acid_sig: float = tanh(lp_acid * 1.8) * 0.42

		# Electro-Stab / Detuned Synth Chord auf Steps 2, 10 mit Delay
		var stab: float = 0.0
		if step16 == 2 or step16 == 10:
			var s_env: float = exp(-st * 14.0)
			stab = (_osc_saw(220.0 * st) + _osc_saw(261.63 * 1.006 * st) + _osc_saw(329.63 * 0.994 * st)) * s_env * 0.16
		var delayed: float = delay_buf[d_idx]
		delay_buf[d_idx] = stab + delayed * 0.46
		d_idx = (d_idx + 1) % delay_len

		var mix: float = kick + off_hat + clap + acid_sig + stab + delayed * 0.55
		buf[i] = tanh(mix * 1.05) * 0.76

	return _pack_wav_loop(buf)


## --------------------------------------------------------- Sender 3: Reggae / Dancehall
## 96 BPM, 8 Beats (5.0000 s) mit One-Drop / Dembow, Offbeat-Organ-Skank & tiefem Dub-Bass.
func _synth_reggae_dancehall() -> AudioStreamWAV:
	var bpm: float = 96.0
	var beat: float = 60.0 / bpm
	var dur: float = beat * 8.0
	var n: int = int(round(dur * float(RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)

	# Am -> F -> G -> Em Skank-Akkorde
	var skank_chords: Array = [
		[220.00, 261.63, 329.63],
		[174.61, 220.00, 261.63],
		[196.00, 246.94, 293.66],
		[164.81, 196.00, 246.94],
	]
	# Melodischer Dub-Bass (16 Schritte ueber 2 Takte)
	var bass_pattern: Array[float] = [
		55.0, 0.0, 82.41, 55.0, 65.41, 0.0, 55.0, 73.42,
		43.65, 0.0, 65.41, 49.00, 73.42, 49.00, 41.20, 49.00,
	]
	var bass_ph: float = 0.0
	var d_len: int = int(round(beat * 0.75 * float(RATE)))
	var skank_delay := PackedFloat32Array()
	skank_delay.resize(d_len)
	var sd_idx: int = 0

	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var beat_idx: int = int(floor(t / beat)) % 8
		var bt: float = fmod(t, beat)
		var eighth_idx: int = int(floor(t / (beat * 0.5))) % 16
		var et: float = fmod(t, beat * 0.5)
		var step16: int = int(floor(t / (beat * 0.25))) % 32
		var st16: float = fmod(t, beat * 0.25)

		# Dancehall Dembow + One-Drop Hybrid Kick/Rim
		var kick: float = 0.0
		if step16 % 8 == 0 or step16 % 8 == 6:
			kick = _osc_sin((50.0 + 75.0 * exp(-st16 * 32.0)) * st16) * exp(-st16 * 12.0) * 0.80
		var rim: float = 0.0
		if step16 % 8 == 3 or step16 % 8 == 4:
			var r_env: float = exp(-st16 * 34.0)
			rim = (_osc_sin(740.0 * st16) * 0.55 + _rng.randf_range(-0.6, 0.6)) * r_env * 0.42
		var hat: float = _rng.randf_range(-0.14, 0.14) * exp(-et * 45.0)

		# Klassischer Offbeat-Skank (auf "&" -> bt >= beat * 0.5)
		var skank: float = 0.0
		var chord_idx: int = (beat_idx / 2) % 4
		if bt >= beat * 0.5:
			var sk_t: float = bt - beat * 0.5
			var sk_env: float = exp(-sk_t * 22.0)
			var cf_list: Array = skank_chords[chord_idx]
			for f_v: float in cf_list:
				skank += (_osc_tri(f_v * t) * 0.28 + _osc_sin(f_v * 2.0 * t) * 0.12) * sk_env
		var d_out: float = skank_delay[sd_idx]
		skank_delay[sd_idx] = skank + d_out * 0.42
		sd_idx = (sd_idx + 1) % d_len

		# Schwerer warmer Dub-Subbass
		var bf: float = bass_pattern[eighth_idx]
		var bass: float = 0.0
		if bf > 1.0:
			bass_ph += bf / float(RATE)
			var b_env: float = exp(-et * 3.8)
			bass = (_osc_sin(bass_ph) * 0.85 + _osc_sin(bass_ph * 2.0) * 0.16) * b_env * 0.64

		# Kurze Dub-Melodica-Linie im 2. Takt
		var lead: float = 0.0
		if beat_idx >= 5:
			var lf: float = 440.0 if beat_idx == 5 else (392.0 if beat_idx == 6 else 329.63)
			lead = _osc_tri(lf * t) * exp(-bt * 4.5) * 0.14

		var mix: float = kick + rim + hat + skank * 0.72 + d_out * 0.35 + bass + lead
		buf[i] = tanh(mix) * 0.74

	return _pack_wav_loop(buf)


## --------------------------------------------------------- Sender 4 Fallback: Pirate Cassette Deck
func _synth_pirate_tape_interlude() -> AudioStreamWAV:
	var bpm: float = 100.0
	var beat: float = 60.0 / bpm
	var dur: float = beat * 4.0
	var n: int = int(round(dur * float(RATE)))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var bt: float = fmod(t, beat)
		ph += 110.0 / float(RATE)
		var pad: float = (_osc_sin(ph) * 0.25 + _osc_sin(ph * 1.498) * 0.15) * (0.6 + 0.4 * _osc_sin(t / dur))
		var pulse: float = _osc_sin(58.0 * bt) * exp(-bt * 12.0) * 0.28
		var hiss: float = _rng.randf_range(-0.025, 0.025)
		buf[i] = clampf(pad + pulse + hiss, -0.85, 0.85) * 0.55
	return _pack_wav_loop(buf)


func _pack_wav_loop(buf: PackedFloat32Array) -> AudioStreamWAV:
	var n: int = buf.size()
	# 48-Sample-Crossfade am Loopende gegen Knackser
	var fade: int = mini(48, n / 4)
	for k: int in range(fade):
		var a: float = float(k) / float(fade)
		buf[k] *= a
		buf[n - 1 - k] *= a
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in range(n):
		var v: int = clampi(int(buf[i] * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


## --------------------------------------------------------- MP3-Ordner-Scanner & Playlist
func ensure_mp3_folder_ready() -> void:
	var da := DirAccess.open("user://")
	if da != null and not da.dir_exists("radio_mp3"):
		da.make_dir_recursive("radio_mp3")
	var readme_path: String = DEFAULT_USER_MP3_DIR + "/README.txt"
	if not FileAccess.file_exists(readme_path):
		var f := FileAccess.open(readme_path, FileAccess.WRITE)
		if f != null:
			f.store_string(
				"Lege eigene .mp3-Dateien in diesen Ordner, um sie im Autoradio auf Sender 4\n"
				+ "'Kiez-Tape (MP3-Ordner)' im Spiel abzuspielen.\n"
			)
			f.close()


func set_custom_mp3_dir(dir_path: String) -> int:
	custom_mp3_dir = dir_path.strip_edges()
	return refresh_mp3_folder()


func refresh_mp3_folder() -> int:
	mp3_paths.clear()
	var dirs: Array[String] = []
	if not scan_dirs.is_empty():
		for sd: String in scan_dirs:
			if not sd.is_empty():
				dirs.append(sd)
	else:
		if not custom_mp3_dir.is_empty():
			dirs.append(custom_mp3_dir)
		dirs.append(DEFAULT_USER_MP3_DIR)
		dirs.append("./radio_mp3")
		dirs.append(DEFAULT_ASSET_MP3_DIR)

	var seen: Dictionary = {}
	for dpath: String in dirs:
		var da := DirAccess.open(dpath)
		if da == null:
			continue
		var files: PackedStringArray = da.get_files()
		var sorted: Array[String] = []
		for fn: String in files:
			if fn.to_lower().ends_with(".mp3"):
				sorted.append(fn)
		sorted.sort()
		for fn: String in sorted:
			var full: String = dpath.path_join(fn) if not dpath.ends_with("/") else (dpath + fn)
			if not seen.has(full):
				seen[full] = true
				mp3_paths.append(full)
	if mp3_paths.is_empty():
		mp3_index = 0
	else:
		mp3_index = clampi(mp3_index, 0, mp3_paths.size() - 1)
	return mp3_paths.size()


func mp3_count() -> int:
	return mp3_paths.size()


func current_mp3_path() -> String:
	if mp3_paths.is_empty():
		return ""
	return mp3_paths[clampi(mp3_index, 0, mp3_paths.size() - 1)]


func current_mp3_title() -> String:
	if mp3_paths.is_empty():
		return ""
	return current_mp3_path().get_file().get_basename()


func current_track_label() -> String:
	if mp3_paths.is_empty():
		return "0 MP3s in user://radio_mp3/"
	return current_mp3_title()


func mp3_status_label() -> String:
	if mp3_paths.is_empty():
		return "Kiez-Tape: Ordner leer (user://radio_mp3/)"
	return "Kiez-Tape (%d/%d): %s" % [mp3_index + 1, mp3_paths.size(), current_mp3_title()]


func next_mp3() -> AudioStream:
	if mp3_paths.is_empty():
		return mp3_fallback_stream()
	mp3_index = (mp3_index + 1) % mp3_paths.size()
	var s: AudioStream = current_mp3_stream()
	return s if s != null else mp3_fallback_stream()


func prev_mp3() -> AudioStream:
	if mp3_paths.is_empty():
		return mp3_fallback_stream()
	mp3_index = (mp3_index - 1 + mp3_paths.size()) % mp3_paths.size()
	var s: AudioStream = current_mp3_stream()
	return s if s != null else mp3_fallback_stream()


func mp3_fallback_stream() -> AudioStream:
	if not _streams.has(&"radio_mp3_idle"):
		_streams[&"radio_mp3_idle"] = _synth_pirate_tape_interlude()
	return get_stream(&"radio_mp3_idle")


func current_mp3_stream() -> AudioStream:
	if mp3_paths.is_empty():
		return null
	var path: String = current_mp3_path()
	var stream: AudioStreamMP3 = load_mp3_from_path(path)
	if stream != null:
		stream.loop = mp3_paths.size() == 1
		return stream
	return null


static func load_mp3_from_path(path: String) -> AudioStreamMP3:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var mp3 := AudioStreamMP3.new()
	mp3.data = bytes
	return mp3


func stream_for_station(station_idx: int) -> AudioStream:
	if station_idx == 4:
		if mp3_paths.is_empty():
			refresh_mp3_folder()
		var s: AudioStream = current_mp3_stream()
		return s if s != null else mp3_fallback_stream()
	if station_idx >= 1 and station_idx < STATION_KEYS.size():
		return get_stream(STATION_KEYS[station_idx])
	return null


func station_display_name(station_idx: int) -> String:
	var idx: int = clampi(station_idx, 0, STATIONS.size() - 1)
	if idx == 4:
		if mp3_paths.is_empty():
			return "Kiez-Tape (0 MP3s)"
		return "Kiez-Tape · %s" % current_track_label()
	return STATIONS[idx]
