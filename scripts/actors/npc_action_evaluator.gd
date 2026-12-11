extends RefCounted
## Computes bone-space poses from action ids and their metadata.
## All bone angles use character-space Euler XYZ in radians: +X is pitch,
## +Y yaw, and +Z roll. `ScitiziaBoneModifier` maps these to each imported rig,
## while `HumanoidActor` applies them to the procedural 17-bone skeleton.

const ActionData := preload("res://scripts/actors/npc_action_data.gd")
const ExtraPoses := preload("res://scripts/actors/npc_action_poses_extra.gd")

## Berechnet die vollstaendige Pose inkl. `base_clip`, `upper_only`, `hip_offset_y`,
## `bones` (Knochen -> char-space Euler), `prop` & `face_mood` fuer Zeitpunkt `t` (0..dur).
static func evaluate(action_id: String, t: float, phase: float = 0.0, aux: float = 0.0) -> Dictionary:
	var cfg: Dictionary = ActionData.ACTIONS.get(action_id, ActionData.ACTIONS["idle_relaxed"]) as Dictionary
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
			hip_y = ExtraPoses.evaluate(action_id, k, tau_k, phase, aux, b)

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
