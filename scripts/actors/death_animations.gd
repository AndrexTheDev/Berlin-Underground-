class_name DeathAnimations
extends RefCounted
## Dramatische, prozedurale Action-Film-Sterbeanimationen fuer das 17-Knochen-
## Spielskelett (`HumanoidActor`).
##
## Ablauf: Bevor der Koerper bei Standardtreffern (Pistole, SMG, Nahkampf) in
## die volle Jolt-Ragdoll-Physik uebergeht, spielt er 0,36 s lang eine kurze,
## ausdrucksstarke Todes-Choreografie — greift sich an Hals oder Bauch, zuckt
## beim Kopfschuss herum oder taumelt nach hinten — waehrend Gesicht & Blut-
## fontaenen weiterlaufen. Schwere Explosionen/Schrotflinten/Enthauptungen
## gehen sofort in hochenergetische Ragdoll-Flugbahnen.

enum Kind { THROAT_CLUTCH, GUT_COLLAPSE, HEAD_SNAP_SPIN, BACKWARD_STAGGER }


static func pick_for_hit(bone: StringName, impulse_dir: Vector3, local_forward: Vector3) -> Kind:
	var b: String = String(bone)
	if b == "head":
		return Kind.HEAD_SNAP_SPIN
	if b == "neck" or b == "chest":
		var dot: float = impulse_dir.normalized().dot(local_forward.normalized())
		if dot < 0.0:
			return Kind.THROAT_CLUTCH
		return Kind.BACKWARD_STAGGER
	if b == "spine" or b == "pelvis":
		return Kind.GUT_COLLAPSE
	return Kind.BACKWARD_STAGGER


## Liefert additive Euler-Knochenwinkel fuer `t` in `0.0 .. 1.0`.
static func pose(kind: Kind, t: float, spin_sign: float = 1.0) -> Dictionary:
	var k: float = clampf(t, 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - k, 2.2)
	var p: Dictionary = {}

	match kind:
		Kind.THROAT_CLUTCH:
			# Haende fahren zum Hals, Oberkoerper beugt sich nach hinten, Kopf in Agonie
			var arch: float = -0.35 * sin(k * PI * 0.85) + 0.18 * k
			p[&"pelvis"] = Vector3(0.0, 0.18 * spin_sign * ease_out, 0.0)
			p[&"spine"] = Vector3(arch * 0.6, 0.12 * spin_sign * k, 0.0)
			p[&"chest"] = Vector3(arch, 0.0, 0.08 * spin_sign)
			p[&"neck"] = Vector3(-0.35 * ease_out, 0.0, 0.0)
			p[&"head"] = Vector3(-0.48 * ease_out, 0.25 * spin_sign * k, 0.18 * spin_sign)
			p[&"upperarm_l"] = Vector3(-1.35 * ease_out, -0.35 * ease_out, 0.42 * ease_out)
			p[&"upperarm_r"] = Vector3(-1.25 * ease_out, 0.35 * ease_out, -0.42 * ease_out)
			p[&"forearm_l"] = Vector3(-1.55 * ease_out, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-1.60 * ease_out, 0.0, 0.0)
			p[&"thigh_l"] = Vector3(-0.38 * ease_out, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(0.18 * ease_out, 0.0, 0.0)
			p[&"shin_l"] = Vector3(0.65 * ease_out, 0.0, 0.0)
			p[&"shin_r"] = Vector3(0.32 * ease_out, 0.0, 0.0)

		Kind.GUT_COLLAPSE:
			# Kruemmt sich zusammen, greift an den Bauch, Knie knicken ein
			var fold: float = 0.85 * ease_out
			p[&"pelvis"] = Vector3(0.18 * ease_out, 0.0, 0.0)
			p[&"spine"] = Vector3(fold * 0.55, 0.0, 0.0)
			p[&"chest"] = Vector3(fold * 0.65, 0.08 * spin_sign, 0.0)
			p[&"neck"] = Vector3(0.32 * ease_out, 0.0, 0.0)
			p[&"head"] = Vector3(0.42 * ease_out, -0.15 * spin_sign, 0.0)
			p[&"upperarm_l"] = Vector3(-0.85 * ease_out, -0.45 * ease_out, 0.25 * ease_out)
			p[&"upperarm_r"] = Vector3(-0.85 * ease_out, 0.45 * ease_out, -0.25 * ease_out)
			p[&"forearm_l"] = Vector3(-1.35 * ease_out, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-1.35 * ease_out, 0.0, 0.0)
			p[&"thigh_l"] = Vector3(-0.95 * ease_out, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-0.82 * ease_out, 0.0, 0.0)
			p[&"shin_l"] = Vector3(1.45 * ease_out, 0.0, 0.0)
			p[&"shin_r"] = Vector3(1.30 * ease_out, 0.0, 0.0)

		Kind.HEAD_SNAP_SPIN:
			# Heftiger Peitschenschlag-Kopfrueckwurf + Wirbelsaeulendrehung + Arme fliegen auf
			var whip: float = sin(minf(k * 1.4, 1.0) * PI * 0.7)
			p[&"pelvis"] = Vector3(-0.15 * k, 0.75 * spin_sign * ease_out, 0.0)
			p[&"spine"] = Vector3(-0.28 * whip, 0.35 * spin_sign * ease_out, 0.14 * spin_sign)
			p[&"chest"] = Vector3(-0.32 * whip, 0.28 * spin_sign * ease_out, 0.0)
			p[&"neck"] = Vector3(-0.55 * whip, 0.0, 0.22 * spin_sign)
			p[&"head"] = Vector3(-0.78 * whip, 0.45 * spin_sign, 0.28 * spin_sign)
			p[&"upperarm_l"] = Vector3(-0.30 * ease_out, 0.0, -0.95 * ease_out)
			p[&"upperarm_r"] = Vector3(-0.30 * ease_out, 0.0, 0.95 * ease_out)
			p[&"forearm_l"] = Vector3(-0.25 * ease_out, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-0.25 * ease_out, 0.0, 0.0)
			p[&"thigh_l"] = Vector3(0.25 * ease_out, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(-0.42 * ease_out, 0.0, 0.0)
			p[&"shin_l"] = Vector3(0.35 * ease_out, 0.0, 0.0)
			p[&"shin_r"] = Vector3(0.75 * ease_out, 0.0, 0.0)

		_:
			# BACKWARD_STAGGER: Rueckwaerts-Taumeln mit hochgerissenen Armen
			p[&"pelvis"] = Vector3(-0.20 * ease_out, -0.32 * spin_sign * ease_out, 0.0)
			p[&"spine"] = Vector3(-0.34 * ease_out, 0.0, 0.10 * spin_sign)
			p[&"chest"] = Vector3(-0.26 * ease_out, -0.18 * spin_sign, 0.0)
			p[&"neck"] = Vector3(-0.25 * ease_out, 0.0, 0.0)
			p[&"head"] = Vector3(-0.42 * ease_out, 0.0, -0.20 * spin_sign)
			p[&"upperarm_l"] = Vector3(-0.95 * ease_out, 0.0, -0.65 * ease_out)
			p[&"upperarm_r"] = Vector3(-0.85 * ease_out, 0.0, 0.65 * ease_out)
			p[&"forearm_l"] = Vector3(-0.55 * ease_out, 0.0, 0.0)
			p[&"forearm_r"] = Vector3(-0.45 * ease_out, 0.0, 0.0)
			p[&"thigh_l"] = Vector3(-0.32 * ease_out, 0.0, 0.0)
			p[&"thigh_r"] = Vector3(0.22 * ease_out, 0.0, 0.0)
			p[&"shin_l"] = Vector3(0.55 * ease_out, 0.0, 0.0)
			p[&"shin_r"] = Vector3(0.35 * ease_out, 0.0, 0.0)

	return p
