class_name SoundBankSynth
extends RefCounted
## Prozedurale Synthese saemtlicher bisher fehlender Gameplay-Soundeffekte:
## Waffen (Gewehr, Sniper, Schalldaempfer, Rakete, Leer-Klick, Granaten,
## Rauch/Flashbang, Messer, Faust), Fahrzeuge & Skate & Bahn (Autotuer auf/zu,
## Reifenquietschen, Crash, Reparatur-Ratsche, Anlasser, Skateboard Ollie/Roll,
## S-Bahn-Horn), Welt/Natur/Interaktion (Wasser, Schwimmen, Benzin-Giessen,
## Flasche entkorken, Tuer auf/zu, Fuchs-Bellen, Hund-Hecheln/Knurren, Angeln,
## Kamera, Handy-Ping, Trinken, Rauchen, Husten, Mission/Fahndung/Levelup).

const RATE: int = 22050


static func fill_missing_streams(streams: Dictionary, rng: RandomNumberGenerator) -> void:
	# --- Waffen & Taktik ---
	streams[&"gunshot_rifle"] = _synth_crack(rng, 210.0, 0.21, 0.92, 0.90)
	streams[&"gunshot_sniper"] = _synth_crack(rng, 145.0, 0.36, 0.96, 1.0)
	streams[&"gunshot_silenced"] = _synth_silenced(rng)
	streams[&"gunshot_rocket"] = _synth_rocket(rng)
	streams[&"dry_fire"] = _synth_click(rng, 2200.0, 0.035, 0.55)
	streams[&"grenade_pin"] = _synth_click(rng, 3100.0, 0.055, 0.52)
	streams[&"grenade_throw"] = _synth_whoosh(rng, 420.0, 180.0, 0.18, 0.55)
	streams[&"smoke_hiss"] = _synth_filtered_noise(rng, 0.72, 0.45, 0.85)
	streams[&"flashbang"] = _synth_flashbang(rng)
	streams[&"melee_hit_flesh"] = _synth_thud(rng, 105.0, 0.14, 0.85)
	streams[&"melee_block"] = _synth_thud(rng, 210.0, 0.11, 0.78)
	streams[&"melee_counter"] = _synth_crack(rng, 320.0, 0.16, 0.45, 0.82)
	streams[&"bottle_smash"] = _synth_bottle_smash(rng)
	streams[&"grapple_grab"] = _synth_whoosh(rng, 260.0, 140.0, 0.14, 0.56)
	streams[&"hostage_grab"] = _synth_click(rng, 1650.0, 0.08, 0.62)
	streams[&"police_standoff"] = _synth_chime(660.0, 520.0, 0.28)
	streams[&"knife_slash"] = _synth_whoosh(rng, 1400.0, 380.0, 0.14, 0.52)
	streams[&"hogtie_struggle"] = _synth_thud(rng, 165.0, 0.18, 0.48)

	# --- Fahrzeuge, Skateboard & Bahn ---
	streams[&"car_door_open"] = _synth_car_door(rng, true)
	streams[&"car_door_close"] = _synth_car_door(rng, false)
	streams[&"car_engine_start"] = _synth_engine_start(rng)
	streams[&"car_skid"] = _synth_tire_skid(rng)
	streams[&"car_crash"] = _synth_crash(rng)
	streams[&"car_repair"] = _synth_ratchet(rng)
	streams[&"tire_blowout"] = _synth_tire_blowout(rng)
	streams[&"rim_scrape"] = _synth_rim_scrape(rng)
	streams[&"glass_crack"] = _synth_glass_crack(rng)
	streams[&"glass_shatter"] = _synth_bottle_smash(rng)
	streams[&"hood_slide"] = _synth_whoosh(rng, 520.0, 145.0, 0.24, 0.58)
	streams[&"parkour_vault"] = _synth_thud(rng, 185.0, 0.14, 0.54)
	streams[&"dive_whoosh"] = _synth_whoosh(rng, 380.0, 95.0, 0.28, 0.60)
	streams[&"kick_breach"] = _synth_thud(rng, 92.0, 0.18, 0.84)
	streams[&"skateboard_roll"] = _synth_filtered_noise(rng, 0.28, 0.25, 0.35)
	streams[&"skateboard_ollie"] = _synth_pop(rng, 320.0, 0.11, 0.62)
	streams[&"train_horn"] = _synth_train_horn()
	streams[&"s_bahn_chime"] = _synth_sbahn_chime()
	streams[&"tram_bell"] = _synth_tram_bell()
	streams[&"bus_doors"] = _synth_filtered_noise(rng, 0.38, 0.34, 0.55)
	streams[&"re_horn"] = _synth_chime(218.0, 275.0, 0.45)

	# --- GMod-Sandbox & Spielplatz-Physik ---
	streams[&"boing_spring"] = _synth_boing()
	streams[&"cannon_boom"] = _synth_crack(rng, 92.0, 0.42, 0.94, 0.96)
	streams[&"balloon_pop"] = _synth_pop(rng, 880.0, 0.08, 0.72)
	streams[&"thruster_ignite"] = _synth_filtered_noise(rng, 0.48, 0.46, 0.75)
	streams[&"beartrap_snap"] = _synth_click(rng, 960.0, 0.11, 0.85)
	streams[&"physgun_hum"] = _synth_chime(540.0, 680.0, 0.14)

	# --- Umwelt, Wasser, Tiere & NPC-Aktionen ---
	streams[&"water_splash"] = _synth_filtered_noise(rng, 0.42, 0.35, 0.65)
	streams[&"swim_stroke"] = _synth_whoosh(rng, 320.0, 160.0, 0.26, 0.44)
	streams[&"fuel_pour"] = _synth_pour(rng)
	streams[&"canister_pickup"] = _synth_click(rng, 420.0, 0.09, 0.55)
	streams[&"bottle_uncork"] = _synth_pop(rng, 680.0, 0.09, 0.58)
	streams[&"door_open"] = _synth_door_creak(rng, true)
	streams[&"door_close"] = _synth_door_creak(rng, false)
	streams[&"fox_yip"] = _synth_fox_yip(rng)
	streams[&"dog_pant"] = _synth_filtered_noise(rng, 0.24, 0.18, 0.25)
	streams[&"dog_growl"] = _synth_growl(rng)
	streams[&"cat_meow"] = _synth_cat_meow(rng)
	streams[&"rat_squeak"] = _synth_rat_squeak(rng)
	streams[&"bird_chirp"] = _synth_bird_chirp(rng)
	streams[&"boar_grunt"] = _synth_boar_grunt(rng)
	streams[&"deer_call"] = _synth_deer_call(rng)
	streams[&"squirrel_chatter"] = _synth_squirrel_chatter(rng)
	streams[&"insect_buzz"] = _synth_insect_buzz(rng)
	streams[&"fishing_splash"] = _synth_filtered_noise(rng, 0.32, 0.30, 0.48)
	streams[&"urine_stream"] = _synth_filtered_noise(rng, 0.55, 0.52, 0.36)
	streams[&"zipper"] = _synth_whoosh(rng, 1650.0, 2950.0, 0.14, 0.46)
	streams[&"camera_shutter"] = _synth_click(rng, 2750.0, 0.06, 0.50)
	streams[&"phone_chime"] = _synth_chime(880.0, 1174.66, 0.22)
	streams[&"drink_gulp"] = _synth_pop(rng, 240.0, 0.16, 0.42)
	streams[&"smoke_inhale"] = _synth_filtered_noise(rng, 0.35, 0.14, 0.22)
	streams[&"cough"] = _synth_cough(rng)
	streams[&"lighter_flick"] = _synth_lighter(rng)
	streams[&"snort_inhale"] = _synth_snort(rng)
	streams[&"pill_swallow"] = _synth_pop(rng, 340.0, 0.09, 0.38)
	streams[&"spit_sound"] = _synth_whoosh(rng, 980.0, 340.0, 0.14, 0.62)
	streams[&"crowd_gasp"] = _synth_pop(rng, 520.0, 0.18, 0.45)
	streams[&"taunt_hey"] = _synth_chime(330.0, 440.0, 0.18)

	# --- Mission & Status ---
	streams[&"mission_start"] = _synth_chime(440.0, 659.25, 0.38)
	streams[&"mission_complete"] = _synth_fanfare()
	streams[&"wanted_up"] = _synth_chime(587.33, 440.0, 0.30)
	streams[&"gang_recruit"] = _synth_chime(523.25, 783.99, 0.32)
	streams[&"ui_levelup"] = _synth_fanfare()


static func _make_wav(buf: PackedFloat32Array) -> AudioStreamWAV:
	var n: int = buf.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in range(n):
		data.encode_s16(i * 2, clampi(int(buf[i] * 32767.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _synth_crack(rng: RandomNumberGenerator, freq: float, dur: float,
		noise_mix: float, vol: float) -> AudioStreamWAV:
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t / maxf(dur * 0.22, 0.008))
		var body: float = sin(TAU * (freq + 260.0 * exp(-t * 85.0)) * t)
		var nz: float = rng.randf_range(-1.0, 1.0)
		var echo: float = rng.randf_range(-0.35, 0.35) * exp(-maxf(t - 0.04, 0.0) * 14.0)
		buf[i] = clampf((lerpf(body, nz, noise_mix) * env + echo * 0.4) * vol, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_silenced(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.11
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t * 48.0)
		var thwip: float = sin(TAU * (480.0 - 290.0 * minf(t * 25.0, 1.0)) * t)
		var air: float = rng.randf_range(-0.55, 0.55)
		buf[i] = clampf((thwip * 0.45 + air * 0.55) * env * 0.72, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_rocket(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.52
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var pop: float = sin(TAU * 90.0 * t) * exp(-t * 26.0)
		var roar_env: float = minf(t * 18.0, 1.0) * exp(-t * 4.5)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.16)
		buf[i] = clampf((pop * 0.55 + lp * roar_env * 1.3) * 0.85, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_click(rng: RandomNumberGenerator, freq: float, dur: float,
		vol: float) -> AudioStreamWAV:
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t / maxf(dur * 0.25, 0.003))
		var ping: float = sin(TAU * freq * t) + 0.5 * sin(TAU * freq * 1.72 * t)
		buf[i] = clampf((ping * 0.65 + rng.randf_range(-0.35, 0.35)) * env * vol, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_whoosh(rng: RandomNumberGenerator, f0: float, f1: float,
		dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var k: float = t / maxf(dur, 0.01)
		var env: float = sin(k * PI)
		var f: float = lerpf(f0, f1, k)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), clampf(f / float(RATE) * 4.0, 0.02, 0.5))
		buf[i] = clampf((lp * 1.4 + sin(TAU * f * 0.4 * t) * 0.2) * env * vol, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_filtered_noise(rng: RandomNumberGenerator, dur: float,
		cutoff: float, vol: float) -> AudioStreamWAV:
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = minf(t * 25.0, 1.0) * exp(-t / maxf(dur * 0.55, 0.05))
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), clampf(cutoff, 0.03, 0.8))
		buf[i] = clampf(lp * env * vol * 1.4, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_flashbang(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.65
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var pop: float = (sin(TAU * 160.0 * t) + rng.randf_range(-1.0, 1.0)) * exp(-t * 22.0)
		var ring: float = sin(TAU * 3420.0 * t) * exp(-t * 3.8) * 0.32
		buf[i] = clampf((pop * 0.78 + ring) * 0.85, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_thud(rng: RandomNumberGenerator, freq: float, dur: float,
		vol: float) -> AudioStreamWAV:
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t / maxf(dur * 0.3, 0.01))
		var body: float = sin(TAU * (freq - freq * 0.45 * minf(t * 14.0, 1.0)) * t)
		buf[i] = clampf((body * 0.75 + rng.randf_range(-0.4, 0.4)) * env * vol, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_car_door(rng: RandomNumberGenerator, is_open: bool) -> AudioStreamWAV:
	var dur: float = 0.22
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var latch: float = sin(TAU * (820.0 if is_open else 480.0) * t) * exp(-t * 48.0) * 0.55
		var clunk_t: float = maxf(0.0, t - (0.04 if is_open else 0.02))
		var clunk_f: float = 180.0 if is_open else 88.0
		var clunk: float = sin(TAU * clunk_f * clunk_t) * exp(-clunk_t * (26.0 if is_open else 18.0))
		var snap: float = rng.randf_range(-0.3, 0.3) * exp(-clunk_t * 35.0)
		buf[i] = clampf((latch + clunk + snap) * 0.65, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_engine_start(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.65
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var crank: float = 0.6 + 0.4 * sin(TAU * 7.5 * t) if t < 0.35 else 1.0
		var freq: float = lerpf(48.0, 115.0, clampf((t - 0.30) * 4.0, 0.0, 1.0))
		freq = lerpf(freq, 76.0, clampf((t - 0.45) * 4.5, 0.0, 1.0))
		ph += freq / float(RATE)
		var env: float = minf(t * 20.0, 1.0) * exp(-maxf(t - 0.38, 0.0) * 5.0)
		var s: float = (sin(TAU * ph) + 0.45 * sin(TAU * ph * 2.0) + rng.randf_range(-0.18, 0.18)) * crank * env
		buf[i] = clampf(s * 0.55, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_tire_skid(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.42
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = sin((t / dur) * PI)
		var squeal: float = sin(TAU * (1180.0 + 95.0 * sin(TAU * 18.0 * t)) * t)
		var grit: float = rng.randf_range(-0.35, 0.35)
		buf[i] = clampf((squeal * 0.65 + grit) * env * 0.42, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_crash(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.52
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var bang: float = sin(TAU * 72.0 * t) * exp(-t * 14.0)
		var crunch: float = rng.randf_range(-1.0, 1.0) * exp(-t * 9.5)
		var glass: float = sin(TAU * 2380.0 * t) * exp(-maxf(t - 0.05, 0.0) * 14.0) * 0.25
		buf[i] = clampf((bang * 0.65 + crunch * 0.72 + glass) * 0.82, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_ratchet(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.48
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var bt: float = fmod(t, 0.09)
		var env: float = exp(-bt * 45.0) * exp(-t * 1.5)
		var clank: float = sin(TAU * 920.0 * bt) * 0.6 + sin(TAU * 1540.0 * bt) * 0.4
		buf[i] = clampf((clank + rng.randf_range(-0.3, 0.3)) * env * 0.58, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_pop(rng: RandomNumberGenerator, freq: float, dur: float,
		vol: float) -> AudioStreamWAV:
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t / maxf(dur * 0.35, 0.01))
		var f: float = freq * (1.0 + 0.9 * clampf(t / dur, 0.0, 1.0))
		buf[i] = clampf((sin(TAU * f * t) * 0.75 + rng.randf_range(-0.25, 0.25)) * env * vol, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_train_horn() -> AudioStreamWAV:
	var dur: float = 0.78
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = minf(t * 14.0, 1.0) * minf((dur - t) * 10.0, 1.0)
		var h: float = sin(TAU * 293.66 * t) * 0.5 + sin(TAU * 369.99 * t) * 0.45 + sin(TAU * 587.33 * t) * 0.2
		buf[i] = clampf(h * env * 0.55, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_pour(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.45
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var gurgle: float = 0.65 + 0.35 * sin(TAU * 13.0 * t)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		var env: float = sin((t / dur) * PI)
		buf[i] = clampf(lp * gurgle * env * 0.52, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_door_creak(rng: RandomNumberGenerator, is_open: bool) -> AudioStreamWAV:
	var dur: float = 0.26
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var f: float = lerpf(280.0, 410.0, t / dur) if is_open else 120.0
		var env: float = exp(-t * (10.0 if is_open else 22.0))
		buf[i] = clampf((sin(TAU * f * t) * 0.55 + rng.randf_range(-0.3, 0.3)) * env * 0.50, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_fox_yip(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.24
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var k: float = t / dur
		var env: float = sin(k * PI)
		var f: float = 720.0 + 480.0 * sin(k * PI)
		buf[i] = clampf((sin(TAU * f * t) * 0.72 + rng.randf_range(-0.22, 0.22)) * env * 0.45, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_growl(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.42
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var am: float = 0.6 + 0.4 * sin(TAU * 28.0 * t)
		var env: float = sin((t / dur) * PI)
		var w: float = (sin(TAU * 110.0 * t) + 0.5 * sin(TAU * 165.0 * t) + rng.randf_range(-0.35, 0.35)) * am
		buf[i] = clampf(w * env * 0.45, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_cough(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.30
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var pulse: float = 1.0 if (t < 0.10 or (t > 0.14 and t < 0.25)) else 0.0
		var env: float = pulse * exp(-fmod(t, 0.14) * 20.0)
		buf[i] = clampf((sin(TAU * 165.0 * t) * 0.5 + rng.randf_range(-0.7, 0.7)) * env * 0.52, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_chime(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var half: float = dur * 0.45
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var f: float = f0 if t < half else f1
		var lt: float = t if t < half else (t - half)
		var env: float = exp(-lt * 10.0) * minf(lt * 80.0, 1.0)
		buf[i] = clampf((sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t)) * env * 0.42, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_fanfare() -> AudioStreamWAV:
	var dur: float = 0.62
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var idx: int = mini(int(t / 0.12), 3)
		var lt: float = t - float(idx) * 0.12
		var f: float = notes[idx]
		var env: float = exp(-lt * (8.0 if idx < 3 else 4.2))
		buf[i] = clampf((sin(TAU * f * t) + 0.3 * sin(TAU * f * 1.5 * t)) * env * 0.40, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_lighter(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.24
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var spark: float = (sin(TAU * 3200.0 * t) * 0.4 + rng.randf_range(-0.8, 0.8)) * exp(-t * 65.0)
		var flame: float = rng.randf_range(-0.35, 0.35) * minf(t * 25.0, 1.0) * exp(-maxf(t - 0.06, 0.0) * 14.0)
		buf[i] = clampf((spark * 0.75 + flame * 0.65) * 0.58, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_snort(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.28
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var hp_prev: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var nz: float = rng.randf_range(-1.0, 1.0)
		var hp: float = nz - hp_prev * 0.72
		hp_prev = nz
		var env: float = sin(clampf(t / dur, 0.0, 1.0) * PI) * (0.55 + 0.45 * clampf(t * 14.0, 0.0, 1.0))
		buf[i] = clampf(hp * env * 0.56, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_bottle_smash(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.36
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t * 12.0)
		var shards: float = (sin(TAU * 2850.0 * t) * 0.45 + sin(TAU * 4120.0 * t) * 0.35 + rng.randf_range(-0.6, 0.6))
		var tinkle: float = sin(TAU * 5240.0 * t) * exp(-maxf(t - 0.08, 0.0) * 16.0) * 0.35
		buf[i] = clampf((shards * env + tinkle) * 0.68, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_cat_meow(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.38
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var k: float = t / dur
		var env: float = sin(k * PI)
		var f: float = lerpf(460.0, 760.0, sin(k * PI * 0.8)) - k * 210.0
		var sig: float = sin(TAU * f * t) * 0.65 + sin(TAU * f * 2.0 * t) * 0.28 + rng.randf_range(-0.08, 0.08)
		buf[i] = clampf(sig * env * 0.44, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_rat_squeak(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.16
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var k: float = t / dur
		var f: float = 2800.0 + 1100.0 * sin(k * PI)
		var env: float = sin(k * PI) * exp(-t * 8.0)
		buf[i] = clampf((sin(TAU * f * t) * 0.8 + rng.randf_range(-0.15, 0.15)) * env * 0.42, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_bird_chirp(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.28
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var bt: float = fmod(t, 0.13)
		var f: float = 2150.0 + 1450.0 * sin((bt / 0.13) * PI)
		var env: float = sin(clampf(bt / 0.13, 0.0, 1.0) * PI) * exp(-t * 2.0)
		buf[i] = clampf((sin(TAU * f * t) * 0.85 + rng.randf_range(-0.08, 0.08)) * env * 0.40, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_boar_grunt(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.36
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var am: float = 0.55 + 0.45 * sin(TAU * 36.0 * t)
		var f: float = lerpf(92.0, 68.0, t / dur)
		var env: float = sin((t / dur) * PI)
		var sig: float = (sin(TAU * f * t) + 0.6 * sin(TAU * f * 1.5 * t) + rng.randf_range(-0.45, 0.45)) * am
		buf[i] = clampf(sig * env * 0.52, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_deer_call(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.54
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var k: float = t / dur
		var f: float = lerpf(190.0, 125.0, k)
		var env: float = sin(k * PI)
		var sig: float = sin(TAU * f * t) * 0.60 + sin(TAU * f * 2.0 * t) * 0.32 + rng.randf_range(-0.14, 0.14)
		buf[i] = clampf(sig * env * 0.48, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_squirrel_chatter(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.30
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var bt: float = fmod(t, 0.06)
		var env: float = exp(-bt * 48.0) * sin((t / dur) * PI)
		var f: float = 1600.0 + 700.0 * sin(TAU * 18.0 * t)
		buf[i] = clampf((sin(TAU * f * t) * 0.65 + rng.randf_range(-0.35, 0.35)) * env * 0.44, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_insect_buzz(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.36
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = sin((t / dur) * PI)
		var f: float = 215.0 + 18.0 * sin(TAU * 9.0 * t)
		var wing: float = sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.35 + sin(TAU * f * 3.0 * t) * 0.20
		buf[i] = clampf((wing + rng.randf_range(-0.12, 0.12)) * env * 0.36, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_sbahn_chime() -> AudioStreamWAV:
	# Ikonischer Berliner S-Bahn-Dreiklang vor Tuerschluss
	var dur: float = 0.72
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var freqs: Array[float] = [523.25, 659.25, 783.99]
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var slot: int = mini(int(t / 0.22), 2)
		var lt: float = t - float(slot) * 0.22
		var env: float = minf(lt * 40.0, 1.0) * exp(-lt * 6.5)
		var sig: float = sin(TAU * freqs[slot] * t) * 0.65 + sin(TAU * freqs[slot] * 2.0 * t) * 0.18
		buf[i] = clampf(sig * env * 0.55, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_tram_bell() -> AudioStreamWAV:
	var dur: float = 0.44
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var lt: float = fmod(t, 0.21)
		var env: float = exp(-lt * 11.0)
		var sig: float = sin(TAU * 1380.0 * t) * 0.6 + sin(TAU * 2760.0 * t) * 0.3
		buf[i] = clampf(sig * env * 0.58, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_boing() -> AudioStreamWAV:
	var dur: float = 0.38
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t * 5.2)
		var f: float = 175.0 + 360.0 * (1.0 - exp(-t * 8.0)) + sin(TAU * 22.0 * t) * 28.0
		buf[i] = clampf(sin(TAU * f * t) * env * 0.65, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_tire_blowout(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.68
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var pop_env: float = exp(-t * 28.0)
		var hiss_env: float = exp(-t * 4.2) * (1.0 - exp(-t * 95.0))
		var pop: float = (sin(TAU * lerpf(190.0, 52.0, minf(t * 14.0, 1.0)) * t)
			+ rng.randf_range(-0.6, 0.6)) * pop_env
		var hiss: float = rng.randf_range(-0.55, 0.55) * hiss_env
		buf[i] = clampf((pop * 0.78 + hiss * 0.55), -1.0, 1.0)
	return _make_wav(buf)


static func _synth_rim_scrape(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.32
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = sin((t / dur) * PI)
		var grind: float = sin(TAU * 720.0 * t) * 0.25 + sin(TAU * 1380.0 * t) * 0.20
		var sparks: float = rng.randf_range(-0.48, 0.48)
		buf[i] = clampf((grind + sparks) * env * 0.45, -1.0, 1.0)
	return _make_wav(buf)


static func _synth_glass_crack(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur: float = 0.22
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i: int in range(n):
		var t: float = float(i) / float(RATE)
		var env: float = exp(-t * 16.0)
		var ring: float = sin(TAU * 3650.0 * t) * 0.42 + sin(TAU * 5240.0 * t) * 0.28
		var snap: float = rng.randf_range(-0.65, 0.65) * exp(-t * 42.0)
		buf[i] = clampf((ring + snap) * env * 0.72, -1.0, 1.0)
	return _make_wav(buf)

