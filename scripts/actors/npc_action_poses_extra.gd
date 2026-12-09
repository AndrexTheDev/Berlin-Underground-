class_name NpcActionPosesExtra
extends RefCounted
## Zusaetzliche GTA-5-Aktionsposen (Wetter-Schirme, Deckungs-Spaehen,
## Ausweichrolle, Nachladen, Kombo-Finisher, Parkour, Schwimmen, Polizei).


static func evaluate(action_id: String, k: float, tau_k: float,
		phase: float, _aux: float, b: Dictionary) -> float:
	var hip_y: float = 0.0
	match action_id:
		"umbrella_walk", "umbrella_idle":
			b[&"upperarm_r"] = Vector3(-1.32 + sin(phase * 0.6) * 0.04, 0.14, 0.22)
			b[&"forearm_r"] = Vector3(-1.12, 0.0, -0.18)
			b[&"head"] = Vector3(0.06, sin(tau_k) * 0.14, 0.0)
			if action_id == "umbrella_idle":
				b[&"upperarm_l"] = Vector3(-0.35, -0.25, -0.14)
				b[&"forearm_l"] = Vector3(-0.95, 0.0, 0.35)
		"rain_shelter_huddle", "cold_shiver_walk":
			var shiv: float = sin(tau_k * 7.0) * 0.06
			b[&"spine"] = Vector3(0.24, shiv, 0.0)
			b[&"head"] = Vector3(0.30, 0.0, shiv * 0.6)
			b[&"upperarm_l"] = Vector3(-0.62, 0.42, 0.25)
			b[&"forearm_l"] = Vector3(-1.45, 0.0, 0.55)
			b[&"upperarm_r"] = Vector3(-0.62, -0.42, -0.25)
			b[&"forearm_r"] = Vector3(-1.45, 0.0, -0.55)
		"check_watch":
			b[&"head"] = Vector3(0.32, 0.22, 0.0)
			b[&"upperarm_l"] = Vector3(-0.88, 0.28, -0.15)
			b[&"forearm_l"] = Vector3(-1.38, 0.0, 0.42)
		"tie_shoe":
			var dip: float = sin(k * PI)
			hip_y = -0.45 * dip
			b[&"spine"] = Vector3(0.75 * dip, 0.0, 0.0)
			b[&"thigh_l"] = Vector3(-1.15 * dip, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.55 * dip, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.05 * dip, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-1.05 * dip, 0.0, 0.0)
		"selfie_pose":
			b[&"head"] = Vector3(-0.10, -0.18, 0.14)
			b[&"upperarm_r"] = Vector3(-1.42, 0.25, 0.22)
			b[&"forearm_r"] = Vector3(-0.35, 0.0, -0.15)
			b[&"upperarm_l"] = Vector3(-0.65, -0.22, -0.45)
		"street_stretch":
			var st: float = sin(k * PI)
			b[&"spine"] = Vector3(-0.18 * st, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-2.65 * st, 0.0, -0.22)
			b[&"upperarm_r"] = Vector3(-2.65 * st, 0.0, 0.22)
		"dodge_roll_left", "dodge_roll_right":
			var dir_s: float = -1.0 if action_id == "dodge_roll_left" else 1.0
			var r_curve: float = sin(k * PI)
			hip_y = -0.35 * r_curve
			b[&"pelvis"] = Vector3(0.35 * r_curve, 0.0, dir_s * 0.48 * r_curve)
			b[&"spine"] = Vector3(0.65 * r_curve, 0.0, dir_s * 0.30 * r_curve)
			b[&"thigh_l"] = Vector3(-0.95 * r_curve, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-0.85 * r_curve, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.45 * r_curve, 0.25, -0.25)
			b[&"upperarm_r"] = Vector3(-1.45 * r_curve, -0.25, 0.25)
		"cover_crouch_peek":
			hip_y = -0.38
			var peek: float = maxf(0.0, sin(tau_k))
			b[&"spine"] = Vector3(0.32 - peek * 0.18, peek * 0.35, 0.0)
			b[&"thigh_l"] = Vector3(-0.92, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-0.82, 0.0, 0.0)
			b[&"shin_l"] = Vector3(1.38, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.28, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-1.35 * peek - 0.35, 0.18, 0.08)
		"melee_combo_finish":
			var p_k: float = sin(k * PI)
			b[&"chest"] = Vector3(0.24 * p_k, lerpf(0.55, -0.75, k), 0.0)
			b[&"upperarm_r"] = Vector3(-1.72 * p_k - 0.25, 0.0, 0.38)
			b[&"upperarm_l"] = Vector3(-1.35 * (1.0 - p_k) - 0.25, 0.0, -0.22)
		"block_guard":
			b[&"chest"] = Vector3(0.10, -0.25, 0.0)
			b[&"upperarm_l"] = Vector3(-1.28, 0.42, -0.18)
			b[&"forearm_l"] = Vector3(-1.62, 0.0, 0.35)
			b[&"upperarm_r"] = Vector3(-1.22, -0.42, 0.18)
			b[&"forearm_r"] = Vector3(-1.55, 0.0, -0.35)
		"rifle_reload":
			var rel: float = sin(k * PI)
			b[&"head"] = Vector3(0.22 * rel, -0.14, 0.0)
			b[&"upperarm_r"] = Vector3(-1.12, 0.22, 0.12)
			b[&"forearm_r"] = Vector3(-1.05, 0.0, -0.25)
			b[&"upperarm_l"] = Vector3(lerpf(-0.55, -1.15, rel), -0.35, -0.06)
			b[&"forearm_l"] = Vector3(lerpf(-0.75, -1.55, rel), 0.0, 0.28)
		"carjack_pull", "push_heavy_crate":
			var pull: float = sin(k * PI)
			b[&"spine"] = Vector3(0.32 if action_id == "push_heavy_crate" else -0.20 * pull, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.42, 0.15, -0.12)
			b[&"upperarm_r"] = Vector3(-1.42, -0.15, 0.12)
			b[&"forearm_l"] = Vector3(-0.55, 0.0, 0.0)
			b[&"forearm_r"] = Vector3(-0.55, 0.0, 0.0)
		"holster_weapon":
			var h_k: float = sin(k * PI)
			b[&"upperarm_r"] = Vector3(-0.45 * h_k, -0.35 * h_k, 0.42 * h_k)
			b[&"forearm_r"] = Vector3(-0.85 * h_k, 0.0, -0.22)
		"parkour_vault":
			var v_k: float = sin(k * PI)
			hip_y = 0.28 * v_k
			b[&"spine"] = Vector3(0.38 * v_k, 0.0, 0.22 * v_k)
			b[&"thigh_l"] = Vector3(-1.15 * v_k, 0.0, -0.25)
			b[&"thigh_r"] = Vector3(-0.85 * v_k, 0.0, 0.25)
			b[&"upperarm_l"] = Vector3(-1.25 * v_k, 0.0, -0.20)
		"sprint_slide":
			hip_y = -0.44
			b[&"pelvis"] = Vector3(-0.58, 0.0, 0.0)
			b[&"spine"] = Vector3(-0.32, 0.0, 0.14)
			b[&"thigh_l"] = Vector3(-0.98, 0.0, -0.10)
			b[&"shin_l"] = Vector3(0.18, 0.0, 0.0)
			b[&"thigh_r"] = Vector3(-0.48, 0.0, 0.18)
			b[&"shin_r"] = Vector3(1.38, 0.0, 0.0)
		"swim_forward_stroke":
			hip_y = -0.22
			b[&"pelvis"] = Vector3(1.05, 0.0, 0.0)
			b[&"head"] = Vector3(-0.78, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.55 + sin(tau_k) * 1.05, 0.0, -0.35)
			b[&"upperarm_r"] = Vector3(-1.55 - sin(tau_k) * 1.05, 0.0, 0.35)
		"stumble_drunk":
			b[&"pelvis"] = Vector3(0.0, sin(tau_k) * 0.14, cos(tau_k) * 0.18)
			b[&"spine"] = Vector3(0.18, sin(tau_k * 0.5) * 0.20, -cos(tau_k) * 0.16)
			b[&"upperarm_l"] = Vector3(-0.45, 0.0, -0.55)
			b[&"upperarm_r"] = Vector3(-0.45, 0.0, 0.55)
		"crowd_boo_jeer":
			var pump: float = maxf(0.0, sin(tau_k * 2.0))
			b[&"head"] = Vector3(-0.18, sin(tau_k) * 0.25, 0.0)
			b[&"upperarm_r"] = Vector3(-2.35 - 0.25 * pump, 0.0, 0.18)
			b[&"upperarm_l"] = Vector3(-1.45, 0.0, -0.28)
		"sit_bench_chill_legs":
			hip_y = -0.38
			b[&"spine"] = Vector3(-0.14, 0.0, 0.0)
			b[&"thigh_l"] = Vector3(-1.42, -0.10, -0.06)
			b[&"thigh_r"] = Vector3(-1.22, 0.14, 0.18)
			b[&"shin_l"] = Vector3(1.38, 0.0, 0.0)
			b[&"shin_r"] = Vector3(1.10, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-0.18, 0.0, -0.45)
			b[&"upperarm_r"] = Vector3(-0.22, 0.0, 0.42)
		"police_radio_talk":
			b[&"head"] = Vector3(0.12, 0.22, -0.10)
			b[&"upperarm_l"] = Vector3(-1.05, 0.28, -0.14)
			b[&"forearm_l"] = Vector3(-1.42, 0.0, 0.28)
			b[&"upperarm_r"] = Vector3(-0.25, 0.0, 0.18)
		"police_traffic_wave":
			var w: float = sin(tau_k * 2.0)
			b[&"upperarm_r"] = Vector3(-1.48 + w * 0.52, 0.25, 0.32)
			b[&"forearm_r"] = Vector3(-0.55 + w * 0.35, 0.0, 0.0)
		"stand_torch_idle":
			b[&"upperarm_r"] = Vector3(-1.35 + sin(phase * 0.5) * 0.05, 0.10, 0.18)
			b[&"forearm_r"] = Vector3(-0.95, 0.0, 0.0)
		"smoke_cigarette", "smoke_joint":
			var puff: float = sin(clampf(k * 1.15, 0.0, 1.0) * PI)
			var slow_tilt: float = 0.20 if action_id == "smoke_joint" else 0.10
			b[&"head"] = Vector3(-0.22 * puff, 0.08 * sin(tau_k), 0.0)
			b[&"spine"] = Vector3(-slow_tilt * puff, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.62 - 0.72 * puff, 0.25, 0.14)
			b[&"forearm_r"] = Vector3(-0.78 - 0.78 * puff, 0.0, -0.32)
			b[&"upperarm_l"] = Vector3(-0.22, 0.0, -0.14)
		"drink_alcohol":
			var sip: float = sin(k * PI)
			b[&"head"] = Vector3(-0.48 * sip, 0.0, 0.06 * sin(tau_k))
			b[&"spine"] = Vector3(-0.18 * sip, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-0.45 - 1.25 * sip, 0.18, 0.12)
			b[&"forearm_r"] = Vector3(-0.65 - 1.10 * sip, 0.0, -0.22)
		"snort_cocaine":
			var dip: float = sin(minf(k * 1.4, 1.0) * PI)
			var snap_back: float = maxf(0.0, (k - 0.72) / 0.28)
			b[&"spine"] = Vector3(0.42 * dip - 0.14 * snap_back, 0.0, 0.0)
			b[&"head"] = Vector3(0.38 * dip - 0.34 * snap_back, sin(k * 14.0) * 0.06, 0.0)
			b[&"upperarm_r"] = Vector3(-1.15 * dip - 0.35, 0.35, 0.10)
			b[&"forearm_r"] = Vector3(-1.35 * dip - 0.55, 0.0, -0.28)
		"swallow_pill":
			var toss: float = sin(k * PI)
			b[&"head"] = Vector3(-0.42 * toss, 0.0, 0.0)
			b[&"upperarm_r"] = Vector3(-1.35 * toss - 0.25, 0.22, 0.14)
			b[&"forearm_r"] = Vector3(-1.55 * toss - 0.45, 0.0, -0.25)
		"melee_hook":
			var hk: float = sin(k * PI)
			b[&"chest"] = Vector3(0.14 * hk, lerpf(-0.45, 0.68, k), 0.0)
			b[&"upperarm_l"] = Vector3(-1.42 * hk - 0.18, 0.45 * hk, -0.48)
			b[&"forearm_l"] = Vector3(-1.25 * hk, 0.0, 0.52)
			b[&"upperarm_r"] = Vector3(-0.85, -0.25, 0.18)
		"grapple_hold":
			b[&"spine"] = Vector3(0.14, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.25, 0.32, -0.18)
			b[&"forearm_l"] = Vector3(-1.15, 0.0, 0.45)
			b[&"upperarm_r"] = Vector3(-1.25, -0.32, 0.18)
			b[&"forearm_r"] = Vector3(-1.15, 0.0, -0.45)
		"grappled_victim":
			var struggle: float = sin(tau_k * 2.5) * 0.09
			b[&"spine"] = Vector3(0.22, struggle, struggle * 0.7)
			b[&"head"] = Vector3(0.18, -struggle, 0.0)
			b[&"upperarm_l"] = Vector3(-0.95, 0.25, -0.38)
			b[&"upperarm_r"] = Vector3(-0.95, -0.25, 0.38)
		"hostage_taker_hold":
			b[&"spine"] = Vector3(0.08, -0.14, 0.0)
			b[&"head"] = Vector3(0.04, 0.12, -0.06)
			b[&"upperarm_l"] = Vector3(-1.32, 0.45, -0.24)
			b[&"forearm_l"] = Vector3(-1.45, 0.0, 0.62)
			b[&"upperarm_r"] = Vector3(-1.38, -0.18, 0.16)
			b[&"forearm_r"] = Vector3(-0.92, 0.0, -0.42)
		"hostage_victim_shield":
			var tremble: float = sin(tau_k * 3.5) * 0.05
			b[&"spine"] = Vector3(-0.08, tremble, 0.0)
			b[&"head"] = Vector3(0.26, -0.22 + tremble, 0.12)
			b[&"upperarm_l"] = Vector3(-2.15, 0.28, -0.32)
			b[&"forearm_l"] = Vector3(-1.15, 0.0, 0.28)
			b[&"upperarm_r"] = Vector3(-2.15, -0.28, 0.32)
			b[&"forearm_r"] = Vector3(-1.15, 0.0, -0.28)
		"flip_off_bird":
			var thrust: float = sin(clampf(k * 1.4, 0.0, 1.0) * PI)
			var jab: float = sin(tau_k * 2.0) * 0.08
			b[&"spine"] = Vector3(-0.08 * thrust, -0.10, 0.0)
			b[&"head"] = Vector3(-0.06, 0.08, 0.05 * jab)
			b[&"upperarm_r"] = Vector3(-1.45 - 0.18 * thrust + jab, 0.12, 0.10)
			b[&"forearm_r"] = Vector3(-0.42 - 0.15 * thrust, 0.0, -0.08)
			b[&"upperarm_l"] = Vector3(-0.32, 0.0, -0.24)
		"taunt_aggro":
			var pump_t: float = sin(tau_k * 2.0)
			b[&"spine"] = Vector3(0.18, pump_t * 0.12, 0.0)
			b[&"head"] = Vector3(-0.14, pump_t * 0.16, 0.0)
			b[&"upperarm_l"] = Vector3(-1.28 + pump_t * 0.28, -0.24, -0.45)
			b[&"forearm_l"] = Vector3(-0.85, 0.0, 0.32)
			b[&"upperarm_r"] = Vector3(-1.28 - pump_t * 0.28, 0.24, 0.45)
			b[&"forearm_r"] = Vector3(-0.85, 0.0, -0.32)
		"dismiss_spit":
			var snap: float = sin(k * PI)
			b[&"head"] = Vector3(0.16 * snap, -0.42 * snap, -0.12 * snap)
			b[&"upperarm_r"] = Vector3(-0.82 * snap, -0.45 * snap, 0.48 * snap)
			b[&"forearm_r"] = Vector3(-0.55 * snap, 0.0, 0.18)
		"flex_hood":
			var beat: float = absf(sin(tau_k * 2.0))
			b[&"spine"] = Vector3(-0.12, 0.0, 0.0)
			b[&"head"] = Vector3(-0.14, sin(tau_k) * 0.18, 0.0)
			b[&"upperarm_l"] = Vector3(-1.12, 0.42 + beat * 0.22, -0.38)
			b[&"forearm_l"] = Vector3(-1.68, 0.0, 0.42)
			b[&"upperarm_r"] = Vector3(-1.12, -0.42 - beat * 0.22, 0.38)
			b[&"forearm_r"] = Vector3(-1.68, 0.0, -0.42)
		"cower_scared":
			var shiv: float = sin(tau_k * 4.0) * 0.06
			hip_y = -0.32
			b[&"spine"] = Vector3(0.45, shiv, 0.0)
			b[&"head"] = Vector3(0.35, -shiv * 1.4, 0.0)
			b[&"thigh_l"] = Vector3(-0.62, 0.0, -0.12)
			b[&"thigh_r"] = Vector3(-0.62, 0.0, 0.12)
			b[&"shin_l"] = Vector3(0.95, 0.0, 0.0)
			b[&"shin_r"] = Vector3(0.95, 0.0, 0.0)
			b[&"upperarm_l"] = Vector3(-1.85, 0.35, -0.25)
			b[&"forearm_l"] = Vector3(-1.75, 0.0, 0.45)
			b[&"upperarm_r"] = Vector3(-1.85, -0.35, 0.25)
			b[&"forearm_r"] = Vector3(-1.75, 0.0, -0.45)
	return hip_y
