class_name AnimProcedural
extends RefCounted
## Prozedurale GTA-5-Basis-Posen fuer alle 25+ Locomotion-, Kampf-,
## Parkour-, Wasser- und Rauschrollen. Greift als Hauptanimation bei
## Rollen ohne dedizierten UAL1-Clip oder als Fallback.

const CYCLE := {
	"walk": 7.6,
	"walk_variant": 6.8,
	"run": 11.2,
	"sprint": 14.4,
	"crouch_walk": 6.2,
	"drunk_walk": 5.2,
	"swim": 6.4,
	"climb": 6.8,
	"carry": 6.6,
	"slide": 4.0,
}


static func pose(role: String, phase: float, speed_ratio: float = 1.0) -> Dictionary:
	var s := sin(phase)
	var c := cos(phase)
	var p := {}
	match role:
		"walk", "walk_variant":
			var amp := clampf(0.45 + speed_ratio * 0.15, 0.35, 0.65)
			var slouch := 0.08 if role == "walk_variant" else 0.02
			p[&"thigh_l"] = Vector3(s * amp, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-s * amp, 0.0, 0.0)
			p[&"shin_l"] = Vector3(maxf(-c, 0.0) * 0.45, 0.0, 0.0)
			p[&"shin_r"] = Vector3(maxf(c, 0.0) * 0.45, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-s * amp * 0.72, 0.0, -0.06)
			p[&"upperarm_r"] = Vector3(s * amp * 0.72, 0.0, 0.06)
			p[&"forearm_l"] = Vector3(-0.22 - maxf(-s, 0.0) * 0.18, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-0.22 - maxf(s, 0.0) * 0.18, 0.0, 0.0)
			p[&"spine"] = Vector3(slouch, s * 0.04, 0.0)
			p[&"chest"] = Vector3(0.0, -s * 0.07, 0.0)
			p[&"pelvis"] = Vector3(0.0, s * 0.04, c * 0.03)
		"run":
			var amp := 0.85
			p[&"thigh_l"] = Vector3(s * amp, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-s * amp, 0.0, 0.0)
			p[&"shin_l"] = Vector3(maxf(-c, 0.0) * 0.85, 0.0, 0.0)
			p[&"shin_r"] = Vector3(maxf(c, 0.0) * 0.85, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-s * 0.9 - 0.15, 0.0, -0.1)
			p[&"upperarm_r"] = Vector3(s * 0.9 - 0.15, 0.0, 0.1)
			p[&"forearm_l"] = Vector3(-0.95, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-0.95, 0.0, 0.0)
			p[&"spine"] = Vector3(0.14, s * 0.08, 0.0)
			p[&"chest"] = Vector3(0.08, -s * 0.14, 0.0)
		"sprint":
			var amp := 1.05
			p[&"thigh_l"] = Vector3(s * amp, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-s * amp, 0.0, 0.0)
			p[&"shin_l"] = Vector3(maxf(-c, 0.0) * 1.1, 0.0, 0.0)
			p[&"shin_r"] = Vector3(maxf(c, 0.0) * 1.1, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-s * 1.15 - 0.2, 0.0, -0.14)
			p[&"upperarm_r"] = Vector3(s * 1.15 - 0.2, 0.0, 0.14)
			p[&"forearm_l"] = Vector3(-1.25, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-1.25, 0.0, 0.0)
			p[&"spine"] = Vector3(0.24, s * 0.10, 0.0)
			p[&"chest"] = Vector3(0.14, -s * 0.18, 0.0)
		"crouch_idle":
			p[&"thigh_l"] = Vector3(-0.78, 0.0, -0.10)
			p[&"thigh_r"] = Vector3(-0.62, 0.0, 0.10)
			p[&"shin_l"] = Vector3(1.18, 0.0, 0.0)
			p[&"shin_r"] = Vector3(1.02, 0.0, 0.0)
			p[&"spine"] = Vector3(0.28 + s * 0.02, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-0.45, 0.0, -0.14)
			p[&"upperarm_r"] = Vector3(-0.45, 0.0, 0.14)
			p[&"forearm_l"] = Vector3(-0.65, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-0.65, 0.0, 0.0)
		"crouch_walk":
			p[&"thigh_l"] = Vector3(-0.72 + s * 0.42, 0.0, -0.08)
			p[&"thigh_r"] = Vector3(-0.72 - s * 0.42, 0.0, 0.08)
			p[&"shin_l"] = Vector3(1.12 + maxf(-c, 0.0) * 0.35, 0.0, 0.0)
			p[&"shin_r"] = Vector3(1.12 + maxf(c, 0.0) * 0.35, 0.0, 0.0)
			p[&"spine"] = Vector3(0.32, s * 0.06, 0.0)
			p[&"upperarm_l"] = Vector3(-0.52 - s * 0.32, 0.0, -0.14)
			p[&"upperarm_r"] = Vector3(-0.52 + s * 0.32, 0.0, 0.14)
		"air", "jump":
			p[&"thigh_l"] = Vector3(-0.55, 0.0, -0.08)
			p[&"thigh_r"] = Vector3(0.25, 0.0, 0.08)
			p[&"shin_l"] = Vector3(0.70, 0.0, 0.0)
			p[&"shin_r"] = Vector3(0.35, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-0.65, 0.0, -0.45)
			p[&"upperarm_r"] = Vector3(-0.45, 0.0, 0.45)
			p[&"spine"] = Vector3(0.12, 0.0, 0.0)
		"land":
			p[&"thigh_l"] = Vector3(-0.65, 0.0, -0.08)
			p[&"thigh_r"] = Vector3(-0.65, 0.0, 0.08)
			p[&"shin_l"] = Vector3(1.10, 0.0, 0.0)
			p[&"shin_r"] = Vector3(1.10, 0.0, 0.0)
			p[&"spine"] = Vector3(0.24, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(0.25, 0.0, -0.45)
			p[&"upperarm_r"] = Vector3(0.25, 0.0, 0.45)
		"dodge":
			p[&"spine"] = Vector3(0.45, 0.25, -0.35)
			p[&"thigh_l"] = Vector3(-0.85, 0.0, -0.15)
			p[&"thigh_r"] = Vector3(-0.45, 0.0, 0.20)
			p[&"shin_l"] = Vector3(1.25, 0.0, 0.0)
			p[&"shin_r"] = Vector3(0.95, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-1.35, 0.25, -0.25)
			p[&"upperarm_r"] = Vector3(-1.35, -0.25, 0.25)
		"slide":
			p[&"pelvis"] = Vector3(-0.58, 0.0, 0.0)
			p[&"spine"] = Vector3(-0.32, 0.0, 0.12)
			p[&"thigh_l"] = Vector3(-0.95, 0.0, -0.10)
			p[&"shin_l"] = Vector3(0.18, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-0.48, 0.0, 0.18)
			p[&"shin_r"] = Vector3(1.38, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(0.35, 0.0, -0.55)
			p[&"upperarm_r"] = Vector3(-0.65, 0.0, 0.38)
		"climb":
			p[&"spine"] = Vector3(0.16, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-1.68 + s * 0.72, 0.0, -0.16)
			p[&"upperarm_r"] = Vector3(-1.68 - s * 0.72, 0.0, 0.16)
			p[&"forearm_l"] = Vector3(-0.78, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-0.78, 0.0, 0.0)
			p[&"thigh_l"] = Vector3(-0.55 - s * 0.45, 0.0, -0.06)
			p[&"thigh_r"] = Vector3(-0.55 + s * 0.45, 0.0, 0.06)
			p[&"shin_l"] = Vector3(0.85, 0.0, 0.0)
			p[&"shin_r"] = Vector3(0.85, 0.0, 0.0)
		"carry":
			p[&"spine"] = Vector3(-0.08, 0.0, 0.0)
			p[&"thigh_l"] = Vector3(s * 0.40, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-s * 0.40, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-1.05, 0.25, -0.12)
			p[&"upperarm_r"] = Vector3(-1.05, -0.25, 0.12)
			p[&"forearm_l"] = Vector3(-1.25, 0.0, 0.18)
			p[&"forearm_r"] = Vector3(-1.25, 0.0, -0.18)
		"swim", "swim_idle":
			var sp := 1.0 if role == "swim" else 0.42
			p[&"pelvis"] = Vector3(0.95 if role == "swim" else 0.28, 0.0, 0.0)
			p[&"head"] = Vector3(-0.72 if role == "swim" else -0.18, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-1.45 + s * 0.85 * sp, 0.0, -0.42)
			p[&"upperarm_r"] = Vector3(-1.45 - s * 0.85 * sp, 0.0, 0.42)
			p[&"thigh_l"] = Vector3(s * 0.35 * sp, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-s * 0.35 * sp, 0.0, 0.0)
		"melee", "melee_combo", "drunk_melee":
			var sw := 1.65 if role == "melee_combo" else 1.4
			p[&"upperarm_r"] = Vector3(-sw, -0.35 if role == "melee_combo" else 0.0, 0.52)
			p[&"forearm_r"] = Vector3(-0.48, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-0.92, 0.25, -0.22)
			p[&"forearm_l"] = Vector3(-1.15, 0.0, 0.15)
			p[&"chest"] = Vector3(0.18, -0.52, 0.0)
			p[&"spine"] = Vector3(0.12, -0.28, 0.08 if role == "drunk_melee" else 0.0)
		"melee_idle", "block":
			var blk := 1.0 if role == "block" else 0.55
			p[&"upperarm_l"] = Vector3(-1.18 * blk - 0.3, 0.35, -0.18)
			p[&"forearm_l"] = Vector3(-1.45, 0.0, 0.25)
			p[&"upperarm_r"] = Vector3(-1.08 * blk - 0.3, -0.35, 0.18)
			p[&"forearm_r"] = Vector3(-1.35, 0.0, -0.25)
			p[&"chest"] = Vector3(0.08, -0.22, 0.0)
		"gun_idle", "aim":
			p[&"upperarm_r"] = Vector3(-1.42, 0.18, 0.08)
			p[&"forearm_r"] = Vector3(-0.22, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-1.38, -0.34, -0.06)
			p[&"forearm_l"] = Vector3(-0.28, 0.0, 0.0)
			p[&"chest"] = Vector3(0.05, -0.18, 0.0)
		"shoot":
			p[&"upperarm_r"] = Vector3(-1.55, 0.15, 0.08)
			p[&"forearm_r"] = Vector3(-0.18, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-1.40, -0.30, -0.06)
			p[&"chest"] = Vector3(-0.08, -0.18, 0.0)
		"reload":
			p[&"head"] = Vector3(0.20, -0.12, 0.0)
			p[&"upperarm_r"] = Vector3(-0.92, 0.26, 0.10)
			p[&"forearm_r"] = Vector3(-1.25, 0.0, -0.25)
			p[&"upperarm_l"] = Vector3(-0.65 + s * 0.25, -0.26, -0.08)
			p[&"forearm_l"] = Vector3(-1.15 + s * 0.35, 0.0, 0.28)
		"throw":
			p[&"chest"] = Vector3(-0.12, -0.32, 0.0)
			p[&"upperarm_r"] = Vector3(-2.35, 0.0, 0.25)
			p[&"forearm_r"] = Vector3(-0.65, 0.0, 0.0)
		"drunk_idle", "drunk_walk":
			var mv := 0.55 if role == "drunk_walk" else 0.15
			p[&"pelvis"] = Vector3(0.0, s * 0.08, c * 0.12)
			p[&"spine"] = Vector3(0.14, c * 0.10, s * 0.14)
			p[&"head"] = Vector3(0.12, s * 0.16, -c * 0.10)
			p[&"thigh_l"] = Vector3(s * mv, 0.0, -0.08)
			p[&"thigh_r"] = Vector3(-s * mv, 0.0, 0.08)
			p[&"upperarm_l"] = Vector3(-0.20 - s * mv * 0.6, 0.0, -0.24)
			p[&"upperarm_r"] = Vector3(-0.20 + s * mv * 0.6, 0.0, 0.24)
		"hit":
			p[&"spine"] = Vector3(-0.28, 0.18, 0.10)
			p[&"head"] = Vector3(-0.32, -0.16, 0.0)
			p[&"upperarm_l"] = Vector3(-0.45, 0.0, -0.35)
			p[&"upperarm_r"] = Vector3(-0.35, 0.0, 0.35)
		"hood_slide":
			p[&"pelvis"] = Vector3(-0.32, 0.78, 0.54)
			p[&"spine"] = Vector3(0.16, -0.38, -0.42)
			p[&"upperarm_l"] = Vector3(-1.35, 0.22, -0.58)
			p[&"upperarm_r"] = Vector3(-0.55, -0.28, 0.72)
			p[&"thigh_l"] = Vector3(-1.25, 0.18, -0.22)
			p[&"thigh_r"] = Vector3(-0.88, -0.14, 0.18)
		"dive_forward":
			p[&"pelvis"] = Vector3(1.12, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-2.40, 0.10, -0.20)
			p[&"upperarm_r"] = Vector3(-2.40, -0.10, 0.20)
			p[&"thigh_l"] = Vector3(0.28, 0.0, -0.06)
			p[&"thigh_r"] = Vector3(0.22, 0.0, 0.06)
		"drive":
			p[&"thigh_l"] = Vector3(-1.25, 0.0, -0.10)
			p[&"thigh_r"] = Vector3(-1.25, 0.0, 0.10)
			p[&"shin_l"] = Vector3(1.20, 0.0, 0.0)
			p[&"shin_r"] = Vector3(1.20, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-1.05, 0.0, -0.14)
			p[&"upperarm_r"] = Vector3(-1.05, 0.0, 0.14)
			p[&"forearm_l"] = Vector3(-0.55, 0.0, 0.12)
			p[&"forearm_r"] = Vector3(-0.55, 0.0, -0.12)
		"death":
			p[&"spine"] = Vector3(0.35, 0.0, 0.25)
			p[&"head"] = Vector3(0.45, 0.0, 0.20)
		"interact", "work", "emote":
			p[&"spine"] = Vector3(0.18 if role == "interact" else 0.05, s * 0.06, 0.0)
			p[&"upperarm_r"] = Vector3(-0.95 + s * 0.25, 0.0, 0.16)
			p[&"forearm_r"] = Vector3(-0.75, 0.0, 0.0)
			p[&"upperarm_l"] = Vector3(-0.45, 0.0, -0.12)
		_:  # idle, idle_variant
			p[&"chest"] = Vector3(s * 0.025, 0.0, 0.0)
			p[&"head"] = Vector3(s * 0.015, c * 0.04, 0.0)
			p[&"upperarm_l"] = Vector3(0.0, 0.0, -0.08 + s * 0.02)
			p[&"upperarm_r"] = Vector3(0.0, 0.0, 0.08 - s * 0.02)
	return p


static func apply_aim_and_look(pose_dict: Dictionary, aim_pitch: float,
		look_yaw: float) -> Dictionary:
	var out := pose_dict.duplicate()
	var cp: float = clampf(aim_pitch, -0.65, 0.65)
	var ly: float = clampf(look_yaw, -0.75, 0.75)
	if absf(cp) > 0.01:
		var ch: Vector3 = out.get(&"chest", Vector3.ZERO)
		ch.x += cp * 0.45
		out[&"chest"] = ch
		for arm_key: StringName in [&"upperarm_r", &"upperarm_l"]:
			if out.has(arm_key):
				var av: Vector3 = out[arm_key]
				av.x += cp * 0.70
				out[arm_key] = av
	if absf(ly) > 0.01:
		var hd: Vector3 = out.get(&"head", Vector3.ZERO)
		hd.y += ly
		out[&"head"] = hd
	return out


static func phase_step(role: String, delta: float, speed_ratio: float = 1.0) -> float:
	if role in ["idle", "idle_variant", "crouch_idle", "drunk_idle"]:
		return delta * 1.8
	var rate: float = float(CYCLE.get(role, 7.6))
	return delta * rate * maxf(speed_ratio, 0.25)


static func blend(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	var out: Dictionary = {}
	var w := clampf(weight, 0.0, 1.0)
	for k in a.keys():
		var va: Vector3 = a[k]
		var vb: Vector3 = b.get(k, Vector3.ZERO)
		out[k] = va.lerp(vb, w)
	for k in b.keys():
		if not out.has(k):
			out[k] = Vector3.ZERO.lerp(b[k], w)
	return out


static func get_up_pose(t: float) -> Dictionary:
	var k: float = 1.0 - clampf(t, 0.0, 1.0)
	return {
		&"thigh_l": Vector3(-1.2 * k, 0.0, 0.0),
		&"thigh_r": Vector3(-1.1 * k, 0.0, 0.0),
		&"shin_l": Vector3(1.55 * k, 0.0, 0.0),
		&"shin_r": Vector3(1.45 * k, 0.0, 0.0),
		&"spine": Vector3(0.72 * k, 0.0, 0.0),
		&"upperarm_l": Vector3(-0.85 * k, 0.0, -0.14 * k),
		&"upperarm_r": Vector3(-0.85 * k, 0.0, 0.14 * k),
	}
