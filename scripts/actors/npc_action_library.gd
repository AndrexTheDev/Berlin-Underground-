class_name NpcActionLibrary
extends RefCounted
## Umfangreiche GTA-5-Animationsbibliothek fuer Open-World-NPCs, Spieler
## und direkt aus der Spielwelt erzeugte Cutscenes (64 systematische Aktionen
## ueber 8 Kategorien).
##
## Alle Knochenwinkel sind im einheitlichen Charakterraum (Euler XYZ in Radiant):
##   +X Pitch vorwaerts (Beine/Arme vor -> -X), +Y Yaw, +Z Roll.
## `CharacterModel.ScitiziaBoneModifier` transformiert diese Winkel exakt in
## jeden Knochenraum des Scitizia-Rigs, waehrend `HumanoidActor._apply_pose()`
## sie zusaetzlich direkt auf das 17-Knochen-Spielskelett anwendet.

const ACTIONS := {
	# --- A) Locomotion & Gait (10) ---
	"idle_relaxed": {"cat": "locomotion", "base": "parado", "upper": false, "loop": true, "dur": 2.8, "prop": "", "face": "neutral"},
	"idle_alert": {"cat": "locomotion", "base": "parado", "upper": false, "loop": true, "dur": 2.4, "prop": "", "face": "neutral"},
	"idle_nervous": {"cat": "locomotion", "base": "parado", "upper": false, "loop": true, "dur": 2.0, "prop": "", "face": "fear"},
	"idle_cool": {"cat": "locomotion", "base": "parado", "upper": false, "loop": true, "dur": 3.0, "prop": "", "face": "neutral"},
	"walk_casual": {"cat": "locomotion", "base": "andar", "upper": true, "loop": true, "dur": 1.0, "prop": "", "face": "neutral"},
	"walk_hurried": {"cat": "locomotion", "base": "andar", "upper": true, "loop": true, "dur": 0.85, "prop": "", "face": "neutral"},
	"walk_drunk": {"cat": "locomotion", "base": "andar", "upper": false, "loop": true, "dur": 1.4, "prop": "bottle", "face": "tired"},
	"walk_elderly": {"cat": "locomotion", "base": "andar", "upper": false, "loop": true, "dur": 1.35, "prop": "", "face": "tired"},
	"walk_injured_limp": {"cat": "locomotion", "base": "andar", "upper": false, "loop": true, "dur": 1.25, "prop": "", "face": "pain"},
	"run_panic": {"cat": "locomotion", "base": "correr", "upper": true, "loop": true, "dur": 0.65, "prop": "", "face": "fear"},

	# --- B) Everyday Street & Kiez Life (12) ---
	"idle_phone_call": {"cat": "street", "base": "parado", "upper": true, "loop": true, "dur": 3.2, "prop": "phone", "face": "talk"},
	"walk_phone_call": {"cat": "street", "base": "andar", "upper": true, "loop": true, "dur": 1.0, "prop": "phone", "face": "talk"},
	"idle_phone_text": {"cat": "street", "base": "parado", "upper": true, "loop": true, "dur": 2.6, "prop": "phone", "face": "neutral"},
	"walk_phone_text": {"cat": "street", "base": "andar", "upper": true, "loop": true, "dur": 1.0, "prop": "phone", "face": "neutral"},
	"idle_smoke": {"cat": "street", "base": "parado", "upper": true, "loop": true, "dur": 4.0, "prop": "cigarette", "face": "neutral"},
	"walk_smoke": {"cat": "street", "base": "andar", "upper": true, "loop": true, "dur": 1.0, "prop": "cigarette", "face": "neutral"},
	"idle_drink_bottle": {"cat": "street", "base": "parado", "upper": true, "loop": true, "dur": 3.0, "prop": "bottle", "face": "happy"},
	"walk_drink_bottle": {"cat": "street", "base": "andar", "upper": true, "loop": true, "dur": 1.0, "prop": "bottle", "face": "happy"},
	"idle_drink_coffee": {"cat": "street", "base": "parado", "upper": true, "loop": true, "dur": 2.8, "prop": "coffee", "face": "neutral"},
	"lean_wall": {"cat": "street", "base": "parado", "upper": false, "loop": true, "dur": 3.6, "prop": "cigarette", "face": "neutral"},
	"take_photo": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 2.0, "prop": "camera", "face": "happy"},
	"carry_groceries": {"cat": "street", "base": "andar", "upper": true, "loop": true, "dur": 1.0, "prop": "bag", "face": "neutral"},

	# --- C) Sitting, Resting & Ground States (8) ---
	"sit_bench_relaxed": {"cat": "sit_rest", "base": "sentar", "upper": true, "loop": true, "dur": 3.2, "prop": "", "face": "neutral"},
	"sit_bench_talk": {"cat": "sit_rest", "base": "sentar", "upper": true, "loop": true, "dur": 2.6, "prop": "", "face": "talk"},
	"sit_phone": {"cat": "sit_rest", "base": "sentar", "upper": true, "loop": true, "dur": 2.8, "prop": "phone", "face": "neutral"},
	"sit_drink": {"cat": "sit_rest", "base": "sentar", "upper": true, "loop": true, "dur": 3.0, "prop": "bottle", "face": "happy"},
	"sit_slump_drunk": {"cat": "sit_rest", "base": "sentar", "upper": true, "loop": true, "dur": 3.5, "prop": "bottle", "face": "tired"},
	"kneel_inspect": {"cat": "sit_rest", "base": "parado", "upper": false, "loop": true, "dur": 2.4, "prop": "clipboard", "face": "neutral"},
	"crouch_hide": {"cat": "sit_rest", "base": "parado", "upper": false, "loop": true, "dur": 2.0, "prop": "", "face": "fear"},
	"lie_sleep_ground": {"cat": "sit_rest", "base": "parado", "upper": false, "loop": true, "dur": 4.0, "prop": "", "face": "tired"},

	# --- D) Social, Dialogue & Cutscene Gestures (14) ---
	"talk_casual": {"cat": "social", "base": "parado", "upper": true, "loop": true, "dur": 2.2, "prop": "", "face": "talk"},
	"talk_argue": {"cat": "social", "base": "parado", "upper": true, "loop": true, "dur": 2.0, "prop": "", "face": "angry"},
	"talk_explain": {"cat": "social", "base": "parado", "upper": true, "loop": true, "dur": 2.4, "prop": "", "face": "talk"},
	"talk_whisper": {"cat": "social", "base": "parado", "upper": true, "loop": true, "dur": 2.2, "prop": "", "face": "talk"},
	"talk_laugh": {"cat": "social", "base": "parado", "upper": true, "loop": true, "dur": 2.0, "prop": "", "face": "happy"},
	"wave_hello": {"cat": "social", "base": "acenar", "upper": true, "loop": false, "dur": 1.6, "prop": "", "face": "happy"},
	"hail_taxi": {"cat": "social", "base": "parado", "upper": true, "loop": true, "dur": 2.2, "prop": "", "face": "neutral"},
	"point_direction": {"cat": "social", "base": "apontar", "upper": true, "loop": false, "dur": 1.6, "prop": "", "face": "neutral"},
	"shrug_confused": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.5, "prop": "", "face": "neutral"},
	"clap_applause": {"cat": "social", "base": "parado", "upper": true, "loop": true, "dur": 1.8, "prop": "", "face": "happy"},
	"cheer_victory": {"cat": "social", "base": "comemorar", "upper": true, "loop": true, "dur": 1.8, "prop": "", "face": "happy"},
	"beckon_come": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.5, "prop": "", "face": "neutral"},
	"dramatic_salute": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.8, "prop": "", "face": "neutral"},
	"handshake_deal": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 2.0, "prop": "", "face": "happy"},

	# --- E) Nightlife, Music, Sport & Berlin Work (10) ---
	"dance_techno": {"cat": "nightlife_work", "base": "torcer", "upper": true, "loop": true, "dur": 1.85, "prop": "", "face": "happy"},
	"dance_groove": {"cat": "nightlife_work", "base": "comemorar", "upper": false, "loop": true, "dur": 2.0, "prop": "", "face": "happy"},
	"dance_hype": {"cat": "nightlife_work", "base": "torcer", "upper": false, "loop": true, "dur": 1.6, "prop": "", "face": "happy"},
	"bartender_serve": {"cat": "nightlife_work", "base": "empurrar", "upper": true, "loop": true, "dur": 2.4, "prop": "bottle", "face": "happy"},
	"dj_mix": {"cat": "nightlife_work", "base": "torcer", "upper": true, "loop": true, "dur": 2.0, "prop": "", "face": "happy"},
	"fishing_idle": {"cat": "nightlife_work", "base": "parado", "upper": true, "loop": true, "dur": 3.0, "prop": "", "face": "neutral"},
	"fishing_cast": {"cat": "nightlife_work", "base": "parado", "upper": true, "loop": false, "dur": 1.6, "prop": "", "face": "happy"},
	"sweep_work": {"cat": "nightlife_work", "base": "parado", "upper": true, "loop": true, "dur": 1.8, "prop": "broom", "face": "neutral"},
	"repair_kneeling": {"cat": "nightlife_work", "base": "parado", "upper": false, "loop": true, "dur": 2.0, "prop": "wrench", "face": "neutral"},
	"busker_guitar": {"cat": "nightlife_work", "base": "parado", "upper": true, "loop": true, "dur": 2.2, "prop": "guitar", "face": "happy"},

	# --- F) Combat, Crime, Police & Traversal (16) ---
	"aim_pistol_idle": {"cat": "combat", "base": "parado", "upper": true, "loop": true, "dur": 1.8, "prop": "pistol", "face": "angry"},
	"aim_pistol_walk": {"cat": "combat", "base": "andar", "upper": true, "loop": true, "dur": 1.0, "prop": "pistol", "face": "angry"},
	"aim_rifle_idle": {"cat": "combat", "base": "parado", "upper": true, "loop": true, "dur": 1.8, "prop": "rifle", "face": "angry"},
	"shoot_recoil": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.35, "prop": "pistol", "face": "angry"},
	"reload_weapon": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 1.3, "prop": "pistol", "face": "neutral"},
	"melee_jab": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.45, "prop": "", "face": "angry"},
	"melee_heavy_swing": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.65, "prop": "baton", "face": "angry"},
	"throw_overhand": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.70, "prop": "", "face": "angry"},
	"surrender_hands_up": {"cat": "combat", "base": "parado", "upper": false, "loop": true, "dur": 2.0, "prop": "", "face": "fear"},
	"arrested_kneel": {"cat": "combat", "base": "parado", "upper": false, "loop": true, "dur": 2.4, "prop": "", "face": "fear"},
	"handcuffed_stand": {"cat": "combat", "base": "parado", "upper": true, "loop": true, "dur": 2.4, "prop": "", "face": "fear"},
	"cower_cover_head": {"cat": "combat", "base": "parado", "upper": false, "loop": true, "dur": 1.8, "prop": "", "face": "fear"},
	"loot_pickup": {"cat": "combat", "base": "parado", "upper": false, "loop": false, "dur": 1.1, "prop": "", "face": "neutral"},
	"skate_crouch": {"cat": "traversal", "base": "parado", "upper": false, "loop": true, "dur": 1.6, "prop": "", "face": "happy"},
	"urinate_stance": {"cat": "traversal", "base": "parado", "upper": false, "loop": true, "dur": 2.2, "prop": "", "face": "neutral"},
	"drive_steer": {"cat": "traversal", "base": "sentar", "upper": true, "loop": true, "dur": 1.6, "prop": "", "face": "neutral"},
	"swim_tread": {"cat": "traversal", "base": "correr", "upper": false, "loop": true, "dur": 1.2, "prop": "", "face": "neutral"},
	"climb_ladder": {"cat": "traversal", "base": "andar", "upper": false, "loop": true, "dur": 1.1, "prop": "", "face": "neutral"},
	# --- GTA-5 Erweiterung: Wetter, Alltag, Parkour, Deckung, Kampf, Wasser ---
	"umbrella_walk": {"cat": "walk", "base": "andar", "upper": true, "loop": true, "dur": 1.4, "prop": "umbrella", "face": "neutral"},
	"umbrella_idle": {"cat": "idle", "base": "parado", "upper": false, "loop": true, "dur": 2.4, "prop": "umbrella", "face": "neutral"},
	"rain_shelter_huddle": {"cat": "walk", "base": "andar", "upper": true, "loop": true, "dur": 1.4, "prop": "", "face": "annoyed"},
	"cold_shiver_walk": {"cat": "walk", "base": "andar", "upper": true, "loop": true, "dur": 1.2, "prop": "", "face": "annoyed"},
	"check_watch": {"cat": "idle", "base": "parado", "upper": false, "loop": false, "dur": 2.0, "prop": "", "face": "neutral"},
	"tie_shoe": {"cat": "idle", "base": "parado", "upper": false, "loop": false, "dur": 2.2, "prop": "", "face": "neutral"},
	"selfie_pose": {"cat": "social", "base": "parado", "upper": false, "loop": true, "dur": 2.5, "prop": "phone", "face": "happy"},
	"street_stretch": {"cat": "idle", "base": "parado", "upper": false, "loop": false, "dur": 2.4, "prop": "", "face": "neutral"},
	"dodge_roll_left": {"cat": "combat", "base": "correr", "upper": false, "loop": false, "dur": 0.65, "prop": "", "face": "angry"},
	"dodge_roll_right": {"cat": "combat", "base": "correr", "upper": false, "loop": false, "dur": 0.65, "prop": "", "face": "angry"},
	"cover_crouch_peek": {"cat": "combat", "base": "agachar", "upper": false, "loop": true, "dur": 2.2, "prop": "pistol", "face": "angry"},
	"melee_combo_finish": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.72, "prop": "", "face": "angry"},
	"block_guard": {"cat": "combat", "base": "parado", "upper": true, "loop": true, "dur": 1.2, "prop": "", "face": "angry"},
	"rifle_reload": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 1.5, "prop": "rifle", "face": "neutral"},
	"carjack_pull": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 1.1, "prop": "", "face": "angry"},
	"holster_weapon": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.65, "prop": "", "face": "neutral"},
	"parkour_vault": {"cat": "traversal", "base": "saltar", "upper": false, "loop": false, "dur": 0.75, "prop": "", "face": "happy"},
	"sprint_slide": {"cat": "traversal", "base": "correr", "upper": false, "loop": false, "dur": 0.85, "prop": "", "face": "happy"},
	"swim_forward_stroke": {"cat": "traversal", "base": "correr", "upper": false, "loop": true, "dur": 1.1, "prop": "", "face": "neutral"},
	"stumble_drunk": {"cat": "walk", "base": "andar", "upper": false, "loop": true, "dur": 1.5, "prop": "bottle", "face": "drunk"},
	"crowd_boo_jeer": {"cat": "social", "base": "parado", "upper": false, "loop": true, "dur": 1.8, "prop": "", "face": "angry"},
	"sit_bench_chill_legs": {"cat": "sit", "base": "sentar", "upper": false, "loop": true, "dur": 4.2, "prop": "", "face": "happy"},
	"police_radio_talk": {"cat": "work", "base": "parado", "upper": true, "loop": true, "dur": 2.4, "prop": "radio", "face": "neutral"},
	"police_traffic_wave": {"cat": "work", "base": "parado", "upper": true, "loop": true, "dur": 2.0, "prop": "", "face": "neutral"},
	"stand_torch_idle": {"cat": "work", "base": "parado", "upper": true, "loop": true, "dur": 2.5, "prop": "torch", "face": "neutral"},
	"push_heavy_crate": {"cat": "work", "base": "andar", "upper": false, "loop": true, "dur": 1.4, "prop": "", "face": "annoyed"},
	"smoke_cigarette": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 1.6, "prop": "cigarette", "face": "neutral"},
	"smoke_joint": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 2.1, "prop": "joint", "face": "happy"},
	"drink_alcohol": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 1.6, "prop": "vodka_bottle", "face": "happy"},
	"snort_cocaine": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 1.4, "prop": "rolled_note", "face": "angry"},
	"swallow_pill": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 1.2, "prop": "pill_bag", "face": "happy"},
	"melee_hook": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.48, "prop": "", "face": "angry"},
	"grapple_hold": {"cat": "combat", "base": "parado", "upper": true, "loop": true, "dur": 1.4, "prop": "", "face": "angry"},
	"grappled_victim": {"cat": "combat", "base": "parado", "upper": false, "loop": true, "dur": 1.4, "prop": "", "face": "fear"},
	"hostage_taker_hold": {"cat": "combat", "base": "andar", "upper": true, "loop": true, "dur": 1.6, "prop": "pistol", "face": "angry"},
	"hostage_victim_shield": {"cat": "combat", "base": "andar", "upper": false, "loop": true, "dur": 1.4, "prop": "", "face": "fear"},
	"flip_off_bird": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.5, "prop": "middle_finger", "face": "angry"},
	"taunt_aggro": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.4, "prop": "", "face": "angry"},
	"dismiss_spit": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.3, "prop": "", "face": "annoyed"},
	"flex_hood": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.6, "prop": "", "face": "happy"},
	"cower_scared": {"cat": "combat", "base": "parado", "upper": false, "loop": false, "dur": 2.0, "prop": "", "face": "fear"},
	# --- GTA-5 Parkour, Haubenrutschen, Deckung, Inspektion & Emotes ---
	"hood_slide": {"cat": "traversal", "base": "correr", "upper": false, "loop": false, "dur": 0.72, "prop": "", "face": "happy"},
	"dive_forward": {"cat": "traversal", "base": "saltar", "upper": false, "loop": false, "dur": 0.80, "prop": "", "face": "angry"},
	"belly_crawl": {"cat": "traversal", "base": "agachar", "upper": false, "loop": true, "dur": 1.25, "prop": "", "face": "neutral"},
	"sprint_vault_low": {"cat": "traversal", "base": "saltar", "upper": false, "loop": false, "dur": 0.62, "prop": "", "face": "happy"},
	"car_exit_roll": {"cat": "traversal", "base": "correr", "upper": false, "loop": false, "dur": 0.85, "prop": "", "face": "pain"},
	"wall_climb_mantle": {"cat": "traversal", "base": "saltar", "upper": false, "loop": false, "dur": 0.90, "prop": "", "face": "angry"},
	"backflip_stunt": {"cat": "traversal", "base": "saltar", "upper": false, "loop": false, "dur": 0.92, "prop": "", "face": "happy"},
	"peek_corner_left": {"cat": "combat", "base": "agachar", "upper": false, "loop": true, "dur": 1.6, "prop": "pistol", "face": "angry"},
	"peek_corner_right": {"cat": "combat", "base": "agachar", "upper": false, "loop": true, "dur": 1.6, "prop": "pistol", "face": "angry"},
	"weapon_inspect": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 1.9, "prop": "pistol", "face": "neutral"},
	"check_mags": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 1.5, "prop": "rifle", "face": "neutral"},
	"kick_door": {"cat": "combat", "base": "parado", "upper": false, "loop": false, "dur": 0.58, "prop": "", "face": "angry"},
	"window_smash_elbow": {"cat": "combat", "base": "parado", "upper": true, "loop": false, "dur": 0.52, "prop": "", "face": "angry"},
	"tire_slash_crouch": {"cat": "combat", "base": "agachar", "upper": false, "loop": false, "dur": 0.68, "prop": "", "face": "angry"},
	"driver_steer_left": {"cat": "traversal", "base": "sentar", "upper": true, "loop": true, "dur": 1.2, "prop": "", "face": "neutral"},
	"driver_steer_right": {"cat": "traversal", "base": "sentar", "upper": true, "loop": true, "dur": 1.2, "prop": "", "face": "neutral"},
	"driver_reverse_look": {"cat": "traversal", "base": "sentar", "upper": true, "loop": true, "dur": 1.8, "prop": "", "face": "neutral"},
	"passenger_hang_out": {"cat": "combat", "base": "sentar", "upper": true, "loop": true, "dur": 1.5, "prop": "pistol", "face": "angry"},
	"wall_lean_smoke": {"cat": "street", "base": "parado", "upper": false, "loop": true, "dur": 3.5, "prop": "cigarette", "face": "neutral"},
	"arms_crossed_wait": {"cat": "street", "base": "parado", "upper": true, "loop": true, "dur": 2.6, "prop": "", "face": "annoyed"},
	"hands_on_hips": {"cat": "street", "base": "parado", "upper": true, "loop": true, "dur": 2.4, "prop": "", "face": "neutral"},
	"stretch_neck": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 1.8, "prop": "", "face": "neutral"},
	"wipe_brow": {"cat": "street", "base": "parado", "upper": true, "loop": false, "dur": 1.5, "prop": "", "face": "tired"},
	"salute_kiez": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.4, "prop": "", "face": "happy"},
	"gang_sign_flash": {"cat": "social", "base": "parado", "upper": true, "loop": false, "dur": 1.3, "prop": "", "face": "happy"},
	"celebrate_pump": {"cat": "social", "base": "comemorar", "upper": true, "loop": false, "dur": 1.6, "prop": "", "face": "happy"},
}


static func all_action_ids() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in ACTIONS.keys():
		out.append(String(k))
	out.sort()
	return out


static func has_action(action_id: String) -> bool:
	return ACTIONS.has(action_id)


static func actions_in_category(category: String) -> Array[String]:
	var out: Array[String] = []
	for k: Variant in ACTIONS.keys():
		var d: Dictionary = ACTIONS[k] as Dictionary
		if String(d.get("cat", "")) == category:
			out.append(String(k))
	out.sort()
	return out


static func meta(action_id: String) -> Dictionary:
	return (ACTIONS.get(action_id, ACTIONS["idle_relaxed"]) as Dictionary).duplicate()


## Berechnet die vollstaendige Pose inkl. `base_clip`, `upper_only`, `hip_offset_y`,
## `bones` (Knochen -> char-space Euler), `prop` & `face_mood` fuer Zeitpunkt `t` (0..dur).
static func evaluate(action_id: String, t: float, phase: float = 0.0, aux: float = 0.0) -> Dictionary:
	var cfg: Dictionary = ACTIONS.get(action_id, ACTIONS["idle_relaxed"]) as Dictionary
	var dur: float = maxf(float(cfg.get("dur", 2.0)), 0.1)
	var k: float = fmod(t, dur) / dur if bool(cfg.get("loop", true)) else clampf(t / dur, 0.0, 1.0)
	var tau_k: float = k * TAU
	var b: Dictionary = {}
	var hip_y: float = 0.0

	match action_id:
		"idle_relaxed":
			b[&"chest"] = Vector3(0.02 + sin(tau_k) * 0.02, sin(phase * 0.5) * 0.03, 0.0)
			b[&"head"] = Vector3(sin(tau_k * 0.5) * 0.03, sin(tau_k) * 0.14, 0.0)
			b[&"upperarm_l"] = Vector3(0.0, 0.0, -0.04)
			b[&"upperarm_r"] = Vector3(0.0, 0.0, 0.04)
		"idle_alert":
			b[&"spine"] = Vector3(0.04, 0.0, 0.0)
			b[&"head"] = Vector3(0.0, sin(tau_k) * 0.35, 0.0)
			b[&"upperarm_l"] = Vector3(-0.18, 0.0, -0.14)
			b[&"upperarm_r"] = Vector3(-0.18, 0.0, 0.14)
			b[&"forearm_l"] = Vector3(-0.42, 0.0, 0.0)
			b[&"forearm_r"] = Vector3(-0.42, 0.0, 0.0)
		"idle_nervous":
			b[&"spine"] = Vector3(0.10, 0.0, 0.0)
			b[&"head"] = Vector3(0.05, sin(tau_k * 2.0) * 0.45, sin(tau_k) * 0.08)
			b[&"upperarm_l"] = Vector3(-0.35, 0.15, -0.05)
			b[&"forearm_l"] = Vector3(-0.95 + sin(tau_k * 3.0) * 0.12, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.32, -0.15, 0.05)
			b[&"forearm_r"] = Vector3(-0.88 - sin(tau_k * 3.0) * 0.12, 0.0, 0.0)
		"idle_cool":
			b[&"pelvis"] = Vector3(0.0, 0.08, -0.04)
			b[&"chest"] = Vector3(-0.04, -0.06, 0.04)
			b[&"head"] = Vector3(-0.05, sin(tau_k) * 0.12, 0.05)
			b[&"upperarm_l"] = Vector3(-0.35, 0.45, -0.22)
			b[&"forearm_l"] = Vector3(-1.35, 0.0, 0.40)
			b[&"upperarm_r"] = Vector3(-0.38, -0.45, 0.22)
			b[&"forearm_r"] = Vector3(-1.35, 0.0, -0.40)
		"walk_casual":
			b[&"chest"] = Vector3(0.03, sin(phase) * 0.06, 0.0)
			b[&"head"] = Vector3(0.0, sin(phase * 0.5) * 0.05, 0.0)
		"walk_hurried":
			b[&"spine"] = Vector3(0.14, 0.0, 0.0)
			b[&"chest"] = Vector3(0.10, sin(phase) * 0.09, 0.0)
			b[&"upperarm_l"] = Vector3(sin(phase + PI) * 0.25 - 0.15, 0.0, -0.05)
			b[&"forearm_l"] = Vector3(-0.75, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(sin(phase) * 0.25 - 0.15, 0.0, 0.05)
			b[&"forearm_r"] = Vector3(-0.75, 0.0, 0.0)
		"walk_drunk":
			var sw: float = sin(tau_k)
			b[&"pelvis"] = Vector3(0.0, sw * 0.14, sw * 0.11)
			b[&"spine"] = Vector3(0.12, -sw * 0.10, sw * 0.14)
			b[&"head"] = Vector3(0.18 + sin(tau_k * 2.0) * 0.10, sw * 0.22, -sw * 0.12)
			b[&"upperarm_l"] = Vector3(-0.15 + sin(tau_k) * 0.35, 0.0, -0.26)
			b[&"upperarm_r"] = Vector3(-0.55, 0.0, 0.14)
			b[&"forearm_r"] = Vector3(-1.05, 0.0, 0.0)
		"walk_elderly":
			b[&"spine"] = Vector3(0.28, 0.0, 0.0)
			b[&"chest"] = Vector3(0.22, sin(tau_k) * 0.04, 0.0)
			b[&"head"] = Vector3(-0.22, sin(tau_k * 0.5) * 0.08, 0.0)
			b[&"upperarm_l"] = Vector3(0.12, 0.0, -0.10)
			b[&"upperarm_r"] = Vector3(0.12, 0.0, 0.10)
			b[&"forearm_l"] = Vector3(-0.45, 0.0, 0.0)
			b[&"forearm_r"] = Vector3(-0.45, 0.0, 0.0)
		"walk_injured_limp":
			var limp: float = maxf(sin(tau_k), 0.0)
			hip_y = -limp * 0.08
			b[&"spine"] = Vector3(0.18, -0.10, 0.16 * limp)
			b[&"chest"] = Vector3(0.14, 0.08, 0.08)
			b[&"head"] = Vector3(0.16, 0.0, -0.10)
			b[&"upperarm_l"] = Vector3(-0.52, -0.35, 0.18)
			b[&"forearm_l"] = Vector3(-1.25, 0.0, 0.35)
			b[&"thigh_r"] = Vector3(0.12 - limp * 0.28, 0.0, 0.08)
			b[&"shin_r"] = Vector3(limp * 0.45, 0.0, 0.0)
		"run_panic":
			b[&"spine"] = Vector3(0.22, 0.0, 0.0)
			b[&"head"] = Vector3(-0.10, sin(tau_k * 0.5) * 0.55, 0.0)
			b[&"upperarm_l"] = Vector3(-1.35 + sin(tau_k * 2.0) * 0.45, 0.0, -0.32)
			b[&"upperarm_r"] = Vector3(-1.35 - sin(tau_k * 2.0) * 0.45, 0.0, 0.32)
			b[&"forearm_l"] = Vector3(-0.85, 0.0, 0.0)
			b[&"forearm_r"] = Vector3(-0.85, 0.0, 0.0)

		"idle_phone_call", "walk_phone_call":
			b[&"head"] = Vector3(0.05, -0.08, -0.14)
			b[&"upperarm_r"] = Vector3(-1.05, 0.28, 0.34)
			b[&"forearm_r"] = Vector3(-1.82, 0.0, -0.25)
			b[&"upperarm_l"] = Vector3(-0.35, 0.0, -0.10)
			b[&"forearm_l"] = Vector3(-0.75 + sin(tau_k * 2.0) * 0.32, 0.0, 0.12)
		"idle_phone_text", "walk_phone_text", "sit_phone":
			b[&"neck"] = Vector3(0.28, 0.0, 0.0)
			b[&"head"] = Vector3(0.36, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.72, 0.28, -0.12)
			b[&"forearm_r"] = Vector3(-1.18 + sin(tau_k * 3.0) * 0.05, 0.0, -0.22)
			b[&"upperarm_l"] = Vector3(-0.68, -0.26, 0.12)
			b[&"forearm_l"] = Vector3(-1.15, 0.0, 0.22)
		"idle_smoke", "walk_smoke":
			var puff: float = maxf(sin(tau_k), 0.0)
			b[&"head"] = Vector3(-0.14 * puff, 0.06, 0.0)
			b[&"upperarm_r"] = Vector3(lerpf(-0.35, -1.08, puff), lerpf(0.0, 0.26, puff), 0.14)
			b[&"forearm_r"] = Vector3(lerpf(-0.92, -1.85, puff), 0.0, -0.18)
		"idle_drink_bottle", "walk_drink_bottle", "sit_drink":
			var sip: float = maxf(sin(tau_k), 0.0)
			b[&"head"] = Vector3(-0.34 * sip, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(lerpf(-0.32, -1.18, sip), lerpf(0.0, 0.18, sip), 0.12)
			b[&"forearm_r"] = Vector3(lerpf(-0.88, -1.78, sip), 0.0, -0.14)
		"idle_drink_coffee":
			var csip: float = pow(maxf(sin(tau_k), 0.0), 1.5)
			b[&"head"] = Vector3(-0.18 * csip, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(lerpf(-0.52, -0.98, csip), 0.22, 0.05)
			b[&"forearm_r"] = Vector3(lerpf(-1.12, -1.68, csip), 0.0, -0.18)
			b[&"upperarm_l"] = Vector3(-0.45, -0.20, -0.05)
			b[&"forearm_l"] = Vector3(-1.05, 0.0, 0.22)
		"lean_wall":
			b[&"pelvis"] = Vector3(-0.14, 0.18, 0.0)
			b[&"spine"] = Vector3(-0.12, 0.0, 0.06)
			b[&"head"] = Vector3(0.08, sin(tau_k) * 0.28, 0.0)
			b[&"upperarm_l"] = Vector3(-0.32, 0.42, -0.15)
			b[&"forearm_l"] = Vector3(-1.25, 0.0, 0.35)
			b[&"upperarm_r"] = Vector3(-0.85, 0.12, 0.18)
			b[&"forearm_r"] = Vector3(-1.55, 0.0, -0.18)
			b[&"thigh_r"] = Vector3(-0.35, 0.0, 0.08)
			b[&"shin_r"] = Vector3(0.75, 0.0, 0.0)
		"take_photo":
			var hold: float = sin(clampf(k * 1.2, 0.0, 1.0) * PI)
			b[&"head"] = Vector3(0.05 * hold, 0.0, -0.08 * hold)
			b[&"upperarm_l"] = Vector3(-1.18 * hold, -0.30 * hold, 0.10)
			b[&"forearm_l"] = Vector3(-1.55 * hold, 0.0, 0.35 * hold)
			b[&"upperarm_r"] = Vector3(-1.18 * hold, 0.30 * hold, -0.10)
			b[&"forearm_r"] = Vector3(-1.55 * hold, 0.0, -0.35 * hold)
		"carry_groceries":
			b[&"spine"] = Vector3(0.0, 0.0, -0.08)
			b[&"upperarm_r"] = Vector3(0.05, 0.0, 0.24)
			b[&"forearm_r"] = Vector3(-0.22, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(sin(phase) * 0.2, 0.0, -0.12)

		"sit_bench_relaxed":
			b[&"spine"] = Vector3(-0.10, 0.0, 0.0)
			b[&"head"] = Vector3(0.04, sin(tau_k) * 0.22, 0.0)
			b[&"upperarm_l"] = Vector3(-0.20, 0.0, -0.15)
			b[&"upperarm_r"] = Vector3(-0.20, 0.0, 0.15)
		"sit_bench_talk":
			b[&"spine"] = Vector3(-0.04, sin(tau_k) * 0.12, 0.0)
			b[&"head"] = Vector3(sin(tau_k * 3.0) * 0.10, sin(tau_k) * 0.28, 0.0)
			b[&"upperarm_l"] = Vector3(-0.45 + sin(tau_k * 2.0) * 0.22, 0.0, -0.18)
			b[&"forearm_l"] = Vector3(-1.10 + cos(tau_k * 2.0) * 0.32, 0.0, 0.25)
			b[&"upperarm_r"] = Vector3(-0.45 - sin(tau_k * 2.0) * 0.22, 0.0, 0.18)
			b[&"forearm_r"] = Vector3(-1.10 - cos(tau_k * 2.0) * 0.32, 0.0, -0.25)
		"sit_slump_drunk":
			b[&"spine"] = Vector3(0.32, sin(tau_k) * 0.14, sin(tau_k * 0.5) * 0.10)
			b[&"head"] = Vector3(0.45 + sin(tau_k * 2.0) * 0.14, 0.0, 0.16)
			b[&"upperarm_l"] = Vector3(0.18, 0.0, -0.18)
			b[&"upperarm_r"] = Vector3(0.18, 0.0, 0.18)
		"kneel_inspect":
			hip_y = -0.44
			b[&"spine"] = Vector3(0.36, 0.0, 0.0)
			b[&"head"] = Vector3(0.28, sin(tau_k) * 0.18, 0.0)
			b[&"thigh_l"] = Vector3(-1.15, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.35, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(0.15, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.55, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.75, 0.15, 0.0)
			b[&"forearm_r"] = Vector3(-1.05 + sin(tau_k * 2.0) * 0.12, 0.0, 0.0)
		"crouch_hide":
			hip_y = -0.36
			b[&"spine"] = Vector3(0.42, 0.0, 0.0)
			b[&"head"] = Vector3(-0.22, sin(tau_k) * 0.28, 0.0)
			b[&"thigh_l"] = Vector3(-1.05, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-0.98, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.48, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.42, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-0.65, -0.2, -0.15)
			b[&"upperarm_r"] = Vector3(-0.65, 0.2, 0.15)
		"lie_sleep_ground":
			hip_y = -0.78
			b[&"pelvis"] = Vector3(1.52, 0.0, 0.15)
			b[&"spine"] = Vector3(0.08 + sin(tau_k) * 0.04, 0.0, 0.0)
			b[&"head"] = Vector3(0.12, 0.28, 0.12)
			b[&"upperarm_l"] = Vector3(-0.35, 0.0, -0.45)
			b[&"upperarm_r"] = Vector3(-0.65, 0.30, 0.25)
			b[&"thigh_l"] = Vector3(-0.25, 0.0, -0.08)
			b[&"shin_l"] = Vector3(0.45, 0.0, 0.0)

		"talk_casual":
			b[&"chest"] = Vector3(0.04, sin(tau_k) * 0.14, 0.0)
			b[&"head"] = Vector3(sin(tau_k * 3.0) * 0.12, sin(tau_k) * 0.22, 0.0)
			b[&"upperarm_l"] = Vector3(-0.38 + sin(tau_k * 2.0) * 0.22, -0.15, -0.14)
			b[&"forearm_l"] = Vector3(-1.05 + cos(tau_k * 2.0) * 0.35, 0.0, 0.18)
			b[&"upperarm_r"] = Vector3(-0.42 - sin(tau_k * 2.0) * 0.22, 0.15, 0.14)
			b[&"forearm_r"] = Vector3(-1.10 - cos(tau_k * 2.0) * 0.35, 0.0, -0.18)
		"talk_argue":
			b[&"spine"] = Vector3(0.14, sin(tau_k * 2.0) * 0.16, 0.0)
			b[&"head"] = Vector3(-0.10 + sin(tau_k * 4.0) * 0.14, sin(tau_k * 2.0) * 0.18, 0.0)
			b[&"upperarm_r"] = Vector3(-1.05 + sin(tau_k * 3.0) * 0.38, 0.0, 0.22)
			b[&"forearm_r"] = Vector3(-0.55 + cos(tau_k * 3.0) * 0.45, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-0.62 - sin(tau_k * 3.0) * 0.25, 0.0, -0.26)
			b[&"forearm_l"] = Vector3(-1.15, 0.0, 0.24)
		"talk_explain":
			var wide: float = absf(sin(tau_k))
			b[&"chest"] = Vector3(0.05, sin(tau_k) * 0.10, 0.0)
			b[&"head"] = Vector3(sin(tau_k * 2.0) * 0.10, 0.0, sin(tau_k) * 0.12)
			b[&"upperarm_l"] = Vector3(-0.52, -0.35 * wide, -0.38 * wide)
			b[&"forearm_l"] = Vector3(-1.05, 0.0, 0.20)
			b[&"upperarm_r"] = Vector3(-0.52, 0.35 * wide, 0.38 * wide)
			b[&"forearm_r"] = Vector3(-1.05, 0.0, -0.20)
		"talk_whisper":
			b[&"spine"] = Vector3(0.22, 0.10, 0.0)
			b[&"head"] = Vector3(0.08, 0.25, -0.10)
			b[&"upperarm_r"] = Vector3(-0.92, 0.35, 0.15)
			b[&"forearm_r"] = Vector3(-1.75, 0.0, -0.25)
		"talk_laugh":
			var bob: float = sin(tau_k * 4.0)
			b[&"spine"] = Vector3(-0.22 + bob * 0.08, 0.0, 0.0)
			b[&"head"] = Vector3(-0.28 + bob * 0.12, sin(tau_k) * 0.12, 0.0)
			b[&"upperarm_l"] = Vector3(-0.48, 0.22, -0.22)
			b[&"forearm_l"] = Vector3(-1.15 + bob * 0.15, 0.0, 0.30)
			b[&"upperarm_r"] = Vector3(-0.48, -0.22, 0.22)
			b[&"forearm_r"] = Vector3(-1.15 + bob * 0.15, 0.0, -0.30)
		"wave_hello":
			b[&"head"] = Vector3(-0.06, 0.0, 0.08)
			b[&"upperarm_r"] = Vector3(-2.35, 0.0, 0.42 + sin(tau_k * 3.0) * 0.22)
			b[&"forearm_r"] = Vector3(-0.45 + sin(tau_k * 3.0) * 0.35, 0.0, 0.0)
		"hail_taxi":
			b[&"spine"] = Vector3(-0.05, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-2.75, 0.0, 0.22 + sin(tau_k * 2.0) * 0.14)
			b[&"forearm_r"] = Vector3(-0.18, 0.0, 0.0)
		"point_direction":
			var reach: float = sin(clampf(k * 1.15, 0.0, 1.0) * PI)
			b[&"chest"] = Vector3(0.06 * reach, -0.22 * reach, 0.0)
			b[&"upperarm_r"] = Vector3(-1.52 * reach, 0.08, 0.10)
			b[&"forearm_r"] = Vector3(-0.12 * reach, 0.0, 0.0)
		"shrug_confused":
			var sh: float = sin(k * PI)
			b[&"head"] = Vector3(0.04, 0.0, 0.24 * sh)
			b[&"upperarm_l"] = Vector3(-0.48 * sh, 0.0, -0.58 * sh)
			b[&"forearm_l"] = Vector3(-1.15 * sh, 0.0, 0.35 * sh)
			b[&"upperarm_r"] = Vector3(-0.48 * sh, 0.0, 0.58 * sh)
			b[&"forearm_r"] = Vector3(-1.15 * sh, 0.0, -0.35 * sh)
		"clap_applause":
			var cl: float = absf(sin(tau_k * 3.0))
			b[&"upperarm_l"] = Vector3(-0.65, -0.22, lerpf(0.18, -0.18, cl))
			b[&"forearm_l"] = Vector3(-1.25, 0.0, lerpf(0.45, 0.05, cl))
			b[&"upperarm_r"] = Vector3(-0.65, 0.22, lerpf(-0.18, 0.18, cl))
			b[&"forearm_r"] = Vector3(-1.25, 0.0, lerpf(-0.45, -0.05, cl))
		"cheer_victory":
			var ch: float = sin(tau_k * 2.0)
			b[&"chest"] = Vector3(-0.14, 0.0, ch * 0.08)
			b[&"upperarm_l"] = Vector3(-2.55 + ch * 0.22, 0.0, -0.38)
			b[&"upperarm_r"] = Vector3(-2.55 - ch * 0.22, 0.0, 0.38)
			b[&"forearm_l"] = Vector3(-0.35, 0.0, 0.0)
			b[&"forearm_r"] = Vector3(-0.35, 0.0, 0.0)
		"beckon_come":
			var bk: float = sin(tau_k * 2.0)
			b[&"upperarm_r"] = Vector3(-1.15, 0.12, 0.12)
			b[&"forearm_r"] = Vector3(-0.75 - absf(bk) * 0.95, 0.0, 0.0)
		"dramatic_salute":
			var sal: float = sin(k * PI)
			b[&"spine"] = Vector3(-0.08 * sal, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-1.45 * sal, 0.32 * sal, 0.55 * sal)
			b[&"forearm_r"] = Vector3(-2.10 * sal, 0.0, -0.25 * sal)
		"handshake_deal":
			var shake: float = sin(k * PI)
			var pump: float = sin(tau_k * 3.0) * 0.18 * shake
			b[&"spine"] = Vector3(0.10 * shake, -0.15 * shake, 0.0)
			b[&"upperarm_r"] = Vector3(-0.85 * shake + pump, 0.08, 0.0)
			b[&"forearm_r"] = Vector3(-0.55 * shake + pump, 0.0, 0.0)

		"dance_techno":
			var pulse: float = sin(tau_k * 2.0)
			hip_y = -absf(pulse) * 0.07
			b[&"pelvis"] = Vector3(0.0, sin(tau_k) * 0.15, pulse * 0.06)
			b[&"chest"] = Vector3(0.08 + pulse * 0.10, -sin(tau_k) * 0.12, 0.0)
			b[&"head"] = Vector3(0.18 * maxf(pulse, 0.0), 0.0, sin(tau_k) * 0.10)
			b[&"upperarm_l"] = Vector3(-0.75 + pulse * 0.25, 0.0, -0.24)
			b[&"forearm_l"] = Vector3(-1.35 + pulse * 0.35, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.75 - pulse * 0.25, 0.0, 0.24)
			b[&"forearm_r"] = Vector3(-1.35 - pulse * 0.35, 0.0, 0.0)
		"dance_groove":
			var sw_g: float = sin(tau_k)
			hip_y = -absf(sin(tau_k * 2.0)) * 0.05
			b[&"pelvis"] = Vector3(0.0, sw_g * 0.22, sw_g * 0.12)
			b[&"chest"] = Vector3(0.04, -sw_g * 0.24, -sw_g * 0.10)
			b[&"upperarm_l"] = Vector3(-0.65 + cos(tau_k) * 0.35, 0.0, -0.45)
			b[&"upperarm_r"] = Vector3(-0.65 - cos(tau_k) * 0.35, 0.0, 0.45)
		"dance_hype":
			var hp: float = absf(sin(tau_k * 2.0))
			hip_y = hp * 0.08
			b[&"chest"] = Vector3(-0.10, sin(tau_k) * 0.18, 0.0)
			b[&"upperarm_l"] = Vector3(-2.35 + sin(tau_k * 2.0) * 0.3, 0.0, -0.35)
			b[&"upperarm_r"] = Vector3(-2.35 - sin(tau_k * 2.0) * 0.3, 0.0, 0.35)
		"bartender_serve":
			var wipe: float = sin(tau_k * 2.0)
			b[&"spine"] = Vector3(0.16, wipe * 0.18, 0.0)
			b[&"upperarm_r"] = Vector3(-0.92, wipe * 0.45, 0.18)
			b[&"forearm_r"] = Vector3(-0.95, 0.0, -wipe * 0.28)
			b[&"upperarm_l"] = Vector3(-0.45, 0.0, -0.18)
			b[&"forearm_l"] = Vector3(-1.10, 0.0, 0.0)
		"dj_mix":
			var mix_b: float = sin(tau_k * 2.0)
			b[&"head"] = Vector3(0.16 + mix_b * 0.12, -0.15, -0.18)
			b[&"upperarm_l"] = Vector3(-1.15, -0.25, -0.35)
			b[&"forearm_l"] = Vector3(-1.75, 0.0, 0.22)
			b[&"upperarm_r"] = Vector3(-0.78, 0.18, 0.16)
			b[&"forearm_r"] = Vector3(-0.95 + sin(tau_k * 4.0) * 0.22, 0.0, 0.0)
		"fishing_idle":
			b[&"spine"] = Vector3(-0.04, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.72 + sin(tau_k) * 0.06, 0.08, 0.12)
			b[&"forearm_r"] = Vector3(-0.88, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-0.62, -0.18, -0.10)
			b[&"forearm_l"] = Vector3(-0.92, 0.0, 0.18)
		"fishing_cast":
			var cast_p: float = sin(k * PI)
			b[&"spine"] = Vector3(lerpf(-0.22, 0.28, k), 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-2.15 + cast_p * 1.45, 0.0, 0.10)
			b[&"forearm_r"] = Vector3(-0.45, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.85 + cast_p * 1.25, -0.18, -0.10)
		"sweep_work":
			var swp: float = sin(tau_k * 2.0)
			b[&"spine"] = Vector3(0.24, swp * 0.22, 0.0)
			b[&"upperarm_l"] = Vector3(-0.75 + swp * 0.28, -0.15, -0.12)
			b[&"forearm_l"] = Vector3(-0.75, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.55 - swp * 0.28, 0.15, 0.12)
			b[&"forearm_r"] = Vector3(-0.85, 0.0, 0.0)
		"repair_kneeling":
			hip_y = -0.44
			b[&"spine"] = Vector3(0.38, 0.0, 0.0)
			b[&"thigh_l"] = Vector3(-1.12, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.38, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(0.10, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.58, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.95, 0.10, 0.15)
			b[&"forearm_r"] = Vector3(-0.95 + sin(tau_k * 3.0) * 0.35, 0.0, 0.0)
		"busker_guitar":
			var strum: float = sin(tau_k * 4.0)
			b[&"chest"] = Vector3(0.06, sin(tau_k) * 0.10, 0.0)
			b[&"head"] = Vector3(0.14 + sin(tau_k * 2.0) * 0.08, -0.15, 0.08)
			b[&"upperarm_l"] = Vector3(-0.72, -0.45, -0.25)
			b[&"forearm_l"] = Vector3(-1.25, 0.0, 0.35)
			b[&"upperarm_r"] = Vector3(-0.65, 0.35, 0.18)
			b[&"forearm_r"] = Vector3(-1.15 + strum * 0.25, 0.0, -0.20)

		"aim_pistol_idle", "aim_pistol_walk":
			b[&"chest"] = Vector3(0.04, -0.12, 0.0)
			b[&"head"] = Vector3(0.02, 0.12, 0.0)
			b[&"upperarm_r"] = Vector3(-1.48, 0.14, 0.05)
			b[&"forearm_r"] = Vector3(-0.14, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.42, -0.32, -0.06)
			b[&"forearm_l"] = Vector3(-0.36, 0.0, 0.28)
		"aim_rifle_idle":
			b[&"chest"] = Vector3(0.06, -0.32, 0.0)
			b[&"head"] = Vector3(0.06, 0.30, -0.06)
			b[&"upperarm_r"] = Vector3(-1.15, 0.28, 0.25)
			b[&"forearm_r"] = Vector3(-1.45, 0.0, -0.12)
			b[&"upperarm_l"] = Vector3(-1.32, -0.35, -0.10)
			b[&"forearm_l"] = Vector3(-0.62, 0.0, 0.32)
		"shoot_recoil":
			var rec: float = sin(k * PI)
			b[&"chest"] = Vector3(-0.14 * rec, -0.12, 0.0)
			b[&"head"] = Vector3(-0.16 * rec, 0.10, 0.0)
			b[&"upperarm_r"] = Vector3(-1.48 - 0.32 * rec, 0.14, 0.05)
			b[&"forearm_r"] = Vector3(-0.14 - 0.18 * rec, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.42 - 0.26 * rec, -0.32, -0.06)
		"reload_weapon":
			var rel: float = sin(k * PI)
			b[&"head"] = Vector3(0.22 * rel, -0.12, 0.0)
			b[&"upperarm_r"] = Vector3(-0.92, 0.28, 0.10)
			b[&"forearm_r"] = Vector3(-1.25, 0.0, -0.28)
			b[&"upperarm_l"] = Vector3(lerpf(-0.35, -0.95, rel), -0.28, -0.08)
			b[&"forearm_l"] = Vector3(lerpf(-0.65, -1.55, rel), 0.0, 0.30)
		"melee_jab":
			var punch: float = sin(k * PI)
			b[&"chest"] = Vector3(0.10 * punch, -0.45 * punch, 0.0)
			b[&"upperarm_r"] = Vector3(-1.55 * punch - 0.35, 0.0, 0.12)
			b[&"forearm_r"] = Vector3(-1.15 * (1.0 - punch), 0.0, 0.0)
		"melee_heavy_swing":
			var sw_m: float = sin(k * PI)
			b[&"chest"] = Vector3(0.20 * sw_m, lerpf(-0.55, 0.65, k), 0.0)
			b[&"upperarm_r"] = Vector3(-1.45 * sw_m - 0.30, lerpf(-0.45, 0.75, k), 0.38)
			b[&"forearm_r"] = Vector3(-0.45, 0.0, 0.0)
		"throw_overhand":
			var th: float = k
			b[&"chest"] = Vector3(lerpf(-0.25, 0.32, th), lerpf(-0.35, 0.40, th), 0.0)
			b[&"upperarm_r"] = Vector3(lerpf(-2.75, -0.55, th), 0.0, 0.25)
			b[&"forearm_r"] = Vector3(lerpf(-0.85, -0.10, th), 0.0, 0.0)
		"surrender_hands_up":
			hip_y = -0.06
			b[&"spine"] = Vector3(-0.04, 0.0, 0.0)
			b[&"head"] = Vector3(0.05, sin(tau_k) * 0.22, 0.0)
			b[&"upperarm_l"] = Vector3(-2.55, 0.0, -0.45)
			b[&"forearm_l"] = Vector3(-0.55, 0.0, 0.15)
			b[&"upperarm_r"] = Vector3(-2.55, 0.0, 0.45)
			b[&"forearm_r"] = Vector3(-0.55, 0.0, -0.15)
			b[&"thigh_l"] = Vector3(-0.18, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-0.18, 0.0, 0.0)
			b[&"shin_l"] = Vector3(0.32, 0.0, 0.0)
			b[&"shin_r"] = Vector3(0.32, 0.0, 0.0)
		"arrested_kneel":
			hip_y = -0.46
			b[&"spine"] = Vector3(0.08, 0.0, 0.0)
			b[&"head"] = Vector3(0.28, sin(tau_k) * 0.16, 0.0)
			b[&"thigh_l"] = Vector3(-0.45, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-0.45, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.85, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.85, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-2.10, 0.0, -0.55)
			b[&"forearm_l"] = Vector3(-1.95, 0.0, 0.35)
			b[&"upperarm_r"] = Vector3(-2.10, 0.0, 0.55)
			b[&"forearm_r"] = Vector3(-1.95, 0.0, -0.35)
		"handcuffed_stand":
			b[&"spine"] = Vector3(0.10, 0.0, 0.0)
			b[&"head"] = Vector3(0.30, sin(tau_k) * 0.12, 0.0)
			b[&"upperarm_l"] = Vector3(0.45, 0.0, 0.25)
			b[&"forearm_l"] = Vector3(-0.75, 0.0, 0.45)
			b[&"upperarm_r"] = Vector3(0.45, 0.0, -0.25)
			b[&"forearm_r"] = Vector3(-0.75, 0.0, -0.45)
		"cower_cover_head":
			hip_y = -0.42
			var flinch: float = sin(tau_k * 3.0) * 0.05
			b[&"spine"] = Vector3(0.55 + flinch, 0.0, 0.0)
			b[&"head"] = Vector3(0.45, 0.0, 0.0)
			b[&"thigh_l"] = Vector3(-1.15, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-1.10, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.62, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.58, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-2.05, 0.35, -0.25)
			b[&"forearm_l"] = Vector3(-1.85, 0.0, 0.25)
			b[&"upperarm_r"] = Vector3(-2.05, -0.35, 0.25)
			b[&"forearm_r"] = Vector3(-1.85, 0.0, -0.25)
		"loot_pickup":
			var dip: float = sin(k * PI)
			hip_y = -0.28 * dip
			b[&"spine"] = Vector3(0.68 * dip, 0.0, 0.0)
			b[&"thigh_l"] = Vector3(-0.68 * dip, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-0.68 * dip, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.15 * dip, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.15 * dip, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-1.05 * dip, 0.0, 0.0)
		"skate_crouch":
			hip_y = -0.22
			b[&"pelvis"] = Vector3(0.0, 1.05, 0.0)
			b[&"spine"] = Vector3(0.24, -0.65, 0.0)
			b[&"head"] = Vector3(-0.10, -0.45, 0.0)
			b[&"thigh_l"] = Vector3(-0.48, 0.0, -0.24)
			b[&"thigh_r"] = Vector3(-0.38, 0.0, 0.24)
			b[&"shin_l"] = Vector3(0.75, 0.0, 0.0)
			b[&"shin_r"] = Vector3(0.65, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-0.35, 0.0, -0.65)
			b[&"upperarm_r"] = Vector3(-0.35, 0.0, 0.65)
		"urinate_stance":
			b[&"pelvis"] = Vector3(-0.08, 0.0, 0.0)
			b[&"spine"] = Vector3(-0.12, 0.0, 0.0)
			b[&"head"] = Vector3(0.28, sin(tau_k) * 0.14, 0.0)
			b[&"thigh_l"] = Vector3(0.0, 0.0, -0.14)
			b[&"thigh_r"] = Vector3(0.0, 0.0, 0.14)
			b[&"upperarm_r"] = Vector3(-0.55, 0.35, -0.15)
			b[&"forearm_r"] = Vector3(-0.95, 0.0, -0.25)
			b[&"upperarm_l"] = Vector3(-0.32, -0.25, 0.12)
			b[&"forearm_l"] = Vector3(-0.85, 0.0, 0.22)
		"drive_steer":
			var st: float = clampf(aux, -1.0, 1.0) * 0.45
			b[&"spine"] = Vector3(-0.08, 0.0, -st * 0.15)
			b[&"upperarm_l"] = Vector3(-1.05, 0.0, -0.14)
			b[&"forearm_l"] = Vector3(-0.55 + st * 0.35, 0.0, 0.12)
			b[&"upperarm_r"] = Vector3(-1.05, 0.0, 0.14)
			b[&"forearm_r"] = Vector3(-0.55 - st * 0.35, 0.0, -0.12)
		"swim_tread":
			hip_y = -0.22
			b[&"pelvis"] = Vector3(0.95, 0.0, 0.0)
			b[&"head"] = Vector3(-0.75, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.45 + sin(tau_k) * 0.85, 0.0, -0.45)
			b[&"upperarm_r"] = Vector3(-1.45 - sin(tau_k) * 0.85, 0.0, 0.45)
		"climb_ladder":
			var alt: float = sin(tau_k)
			b[&"spine"] = Vector3(0.14, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.65 + alt * 0.75, 0.0, -0.15)
			b[&"forearm_l"] = Vector3(-0.75, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-1.65 - alt * 0.75, 0.0, 0.15)
			b[&"forearm_r"] = Vector3(-0.75, 0.0, 0.0)
		_:
			hip_y = NpcActionPosesExtra.evaluate(action_id, k, tau_k, phase, aux, b)

	return {
		"base_clip": String(cfg.get("base", "parado")),
		"upper_only": bool(cfg.get("upper", false)),
		"hip_offset_y": hip_y,
		"bones": b,
		"prop": String(cfg.get("prop", "")),
		"face_mood": String(cfg.get("face", "neutral")),
		"loop": bool(cfg.get("loop", true)),
		"duration": dur,
	}
