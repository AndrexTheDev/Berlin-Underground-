class_name FirstPersonBodyView
extends Node3D
## GTA-5-Konsolen-Ego-Koerper & -Arme:
##   * Zwei artikulierte Arme + Unterarme + Haende + 5 einzelne Finger je Hand
##     (Daumen, Zeigefinger, **Mittelfinger**, Ringfinger, kleiner Finger)
##   * Sichtbarer Unterkoerper (Torso, Beine, Schuhe), wenn man in Ego nach unten
##     blickt ODER waehrend `hood_slide` / `kick_door` / `sprint_slide`
##   * Zeigt ALLE Aktionen direkt in der Ego-Perspektive:
##       - Mittelfinger-Geste (`middle_finger` / `flip_off_bird` / `cop_bait`)
##         zu Fuss UND ueber dem Lenkrad im Fahrzeug!
##       - Motorhauben-Rutschen (`hood_slide`): Hand stuetzt auf Haube, Beine schwingen vor!
##       - Parkour-Vault, Hechtsprung (`dive_forward`), Tritt (`kick_door`), Ellbogenschlag,
##         Waffen-Inspektion (`weapon_inspect`), Nachladen, Nahkampf, Rauchen, Trinken, Emotes
##       - Im Auto in Ego: Beide Haende greifen & drehen aktiv das Lenkrad!

var player: Node3D = null
var camera: Camera3D = null

var _arms_root: Node3D = null
var _legs_root: Node3D = null
var _arm_l: Dictionary = {}
var _arm_r: Dictionary = {}
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _torso_look: Node3D = null

var _skin_mat: StandardMaterial3D = null
var _sleeve_mat: StandardMaterial3D = null
var _pants_mat: StandardMaterial3D = null
var _shoe_mat: StandardMaterial3D = null

var _bob_phase: float = 0.0
var _swear_timer: float = 0.0
var _swear_style: String = ""


func setup(owner_player: Node3D, cam: Camera3D) -> void:
	player = owner_player
	camera = cam
	_init_materials()
	_build_arms_rig()
	_build_legs_rig()
	sync_wardrobe_colors()
	set_ego_visible(false)


func _init_materials() -> void:
	_skin_mat = StandardMaterial3D.new()
	_skin_mat.albedo_color = Color(0.84, 0.67, 0.55)
	_skin_mat.roughness = 0.72
	_sleeve_mat = StandardMaterial3D.new()
	_sleeve_mat.albedo_color = Color(0.16, 0.18, 0.22)
	_sleeve_mat.roughness = 0.80
	_pants_mat = StandardMaterial3D.new()
	_pants_mat.albedo_color = Color(0.14, 0.16, 0.20)
	_pants_mat.roughness = 0.85
	_shoe_mat = StandardMaterial3D.new()
	_shoe_mat.albedo_color = Color(0.09, 0.09, 0.10)
	_shoe_mat.roughness = 0.78


func sync_wardrobe_colors() -> void:
	if GameState.wardrobe == null or _sleeve_mat == null:
		return
	var eq: Dictionary = GameState.wardrobe.equipped
	var jid: String = String(eq.get("jacket", "none_jacket"))
	var tid: String = String(eq.get("torso", "hoodie_grey"))
	var lid: String = String(eq.get("legs", "jeans_dark"))
	var top_id: String = tid if jid == "none_jacket" or jid.is_empty() else jid
	var top_col := Color(0.18, 0.20, 0.24)
	if GameState.wardrobe.catalog.has(top_id):
		var item: Dictionary = GameState.wardrobe.catalog[top_id] as Dictionary
		if item.has("color") and item["color"] is Array and (item["color"] as Array).size() >= 3:
			var arr: Array = item["color"] as Array
			top_col = Color(float(arr[0]), float(arr[1]), float(arr[2]))
		elif "bvg" in top_id:
			top_col = Color(0.90, 0.72, 0.10)
		elif "leather" in top_id:
			top_col = Color(0.10, 0.10, 0.12)
		elif "camo" in top_id or "tactical" in top_id:
			top_col = Color(0.18, 0.24, 0.18)
	_sleeve_mat.albedo_color = top_col
	if _pants_mat != null and GameState.wardrobe.catalog.has(lid):
		var litem: Dictionary = GameState.wardrobe.catalog[lid] as Dictionary
		if litem.has("color") and litem["color"] is Array and (litem["color"] as Array).size() >= 3:
			var larr: Array = litem["color"] as Array
			_pants_mat.albedo_color = Color(float(larr[0]), float(larr[1]), float(larr[2]))


func _build_arms_rig() -> void:
	if camera == null:
		return
	_arms_root = Node3D.new()
	_arms_root.name = "FirstPersonArms"
	camera.add_child(_arms_root)
	_arm_l = _create_arm_side(-1.0, "ArmL")
	_arm_r = _create_arm_side(1.0, "ArmR")


func _create_arm_side(side: float, label: String) -> Dictionary:
	var root := Node3D.new()
	root.name = label
	root.position = Vector3(side * 0.24, -0.26, -0.14)
	_arms_root.add_child(root)

	# Oberarm / Aermel
	var upper := Node3D.new()
	upper.name = "Upper"
	root.add_child(upper)
	_add_limb_box(upper, "UpperSleeve", Vector3(0.078, 0.078, 0.22), Vector3(0.0, 0.0, -0.10), _sleeve_mat)

	# Unterarm
	var forearm := Node3D.new()
	forearm.name = "Forearm"
	forearm.position = Vector3(0.0, 0.0, -0.20)
	upper.add_child(forearm)
	_add_limb_box(forearm, "ForearmSleeve", Vector3(0.068, 0.068, 0.14), Vector3(0.0, 0.0, -0.06), _sleeve_mat)
	_add_limb_box(forearm, "WristSkin", Vector3(0.056, 0.054, 0.09), Vector3(0.0, 0.0, -0.16), _skin_mat)

	# Handflaeche + 5 Finger (Daumen, Zeige-, MITTEL-, Ring-, Kleiner Finger)
	var hand := Node3D.new()
	hand.name = "Hand"
	hand.position = Vector3(0.0, 0.0, -0.21)
	forearm.add_child(hand)
	_add_limb_box(hand, "Palm", Vector3(0.072, 0.026, 0.078), Vector3(0.0, 0.0, -0.036), _skin_mat)

	var fingers: Dictionary = {}
	var finger_specs: Array[Dictionary] = [
		{"id": "thumb", "pos": Vector3(-side * 0.040, 0.002, -0.024), "len": 0.044, "w": 0.015},
		{"id": "index", "pos": Vector3(-side * 0.024, 0.004, -0.074), "len": 0.054, "w": 0.013},
		{"id": "middle", "pos": Vector3(-side * 0.006, 0.005, -0.076), "len": 0.062, "w": 0.014},
		{"id": "ring", "pos": Vector3(side * 0.012, 0.004, -0.074), "len": 0.054, "w": 0.013},
		{"id": "pinky", "pos": Vector3(side * 0.028, 0.002, -0.070), "len": 0.044, "w": 0.011},
	]
	for fs: Dictionary in finger_specs:
		var fp := Node3D.new()
		fp.name = "Finger_" + String(fs["id"])
		fp.position = fs["pos"] as Vector3
		hand.add_child(fp)
		var flen: float = float(fs["len"])
		var fw: float = float(fs["w"])
		_add_limb_box(fp, "Seg", Vector3(fw, fw, flen), Vector3(0.0, 0.0, -flen * 0.5), _skin_mat)
		fingers[String(fs["id"])] = fp

	return {"root": root, "upper": upper, "forearm": forearm, "hand": hand, "fingers": fingers}


func _build_legs_rig() -> void:
	if player == null:
		return
	_legs_root = Node3D.new()
	_legs_root.name = "FirstPersonLowerBody"
	player.add_child(_legs_root)

	_torso_look = Node3D.new()
	_torso_look.name = "TorsoLower"
	_torso_look.position = Vector3(0.0, 1.04, 0.05)
	_legs_root.add_child(_torso_look)
	_add_limb_box(_torso_look, "JacketChest", Vector3(0.34, 0.36, 0.20), Vector3(0.0, 0.0, 0.0), _sleeve_mat)

	_leg_l = Node3D.new()
	_leg_l.name = "LegL"
	_leg_l.position = Vector3(-0.11, 0.84, 0.0)
	_legs_root.add_child(_leg_l)
	_add_limb_box(_leg_l, "ThighL", Vector3(0.14, 0.42, 0.14), Vector3(0.0, -0.21, 0.0), _pants_mat)
	_add_limb_box(_leg_l, "ShinL", Vector3(0.12, 0.38, 0.12), Vector3(0.0, -0.58, 0.0), _pants_mat)
	_add_limb_box(_leg_l, "ShoeL", Vector3(0.12, 0.09, 0.24), Vector3(0.0, -0.78, -0.05), _shoe_mat)

	_leg_r = Node3D.new()
	_leg_r.name = "LegR"
	_leg_r.position = Vector3(0.11, 0.84, 0.0)
	_legs_root.add_child(_leg_r)
	_add_limb_box(_leg_r, "ThighR", Vector3(0.14, 0.42, 0.14), Vector3(0.0, -0.21, 0.0), _pants_mat)
	_add_limb_box(_leg_r, "ShinR", Vector3(0.12, 0.38, 0.12), Vector3(0.0, -0.58, 0.0), _pants_mat)
	_add_limb_box(_leg_r, "ShoeR", Vector3(0.12, 0.09, 0.24), Vector3(0.0, -0.78, -0.05), _shoe_mat)


func _add_limb_box(parent: Node3D, bname: String, sz: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = bname
	var is_cyl_limb: bool = bname.begins_with("Thigh") or bname.begins_with("Shin")
	var glb_path: String = "res://assets/models/generated/props/unit_capsule_limb.glb" \
		if is_cyl_limb else "res://assets/models/generated/buildings/unit_box_beveled.glb"
	mi.mesh = SharedMaterials.load_glb_array_mesh(glb_path, "", sz, false, false, true)
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func trigger_swear_gesture(style_id: String, dur: float = 1.6) -> void:
	_swear_style = style_id
	_swear_timer = dur


func set_ego_visible(ego: bool) -> void:
	if _arms_root != null:
		_arms_root.visible = ego
	if _legs_root != null:
		_legs_root.visible = false


func is_ego_arms_visible() -> bool:
	return _arms_root != null and _arms_root.visible


func is_middle_finger_extended() -> bool:
	if _swear_timer <= 0.0 or _arm_r.is_empty():
		return false
	var fingers: Dictionary = _arm_r.get("fingers", {}) as Dictionary
	var mid: Node3D = fingers.get("middle") as Node3D
	var idx: Node3D = fingers.get("index") as Node3D
	return mid != null and idx != null and absf(mid.rotation.x) < 0.25 and absf(idx.rotation.x) > 0.7


func tick(delta: float, ego_enabled: bool, cur_vehicle: Node3D,
		action_id: String, action_t: float, action_dur: float,
		weapon_id: String, spd: float, pitch: float) -> void:
	if _swear_timer > 0.0:
		_swear_timer = maxf(0.0, _swear_timer - delta)
	set_ego_visible(ego_enabled)
	if not ego_enabled:
		return

	_bob_phase += delta * (7.2 + clampf(spd, 0.0, 12.0) * 0.65)
	var k: float = clampf(action_t / maxf(action_dur, 0.05), 0.0, 1.0) if action_dur > 0.0 else 0.0
	var in_veh: bool = cur_vehicle != null and is_instance_valid(cur_vehicle) and not (cur_vehicle is TransitVehicle)

	# 1. Unterkoerper sichtbar beim Hinabblicken ODER beim Haubenrutschen/Tritt/Slide!
	var show_legs: bool = not in_veh and (pitch < -0.22 or action_id in ["hood_slide", "kick_door", "sprint_slide", "dive_forward"])
	if _legs_root != null:
		_legs_root.visible = show_legs
		if show_legs:
			_animate_legs(delta, action_id, k, spd)

	# 2. Aktives Fluchen / Mittelfinger (zu Fuss ODER im Fahrzeug ueberm Lenkrad!)
	if _swear_timer > 0.0 and _swear_style in ["middle_finger", "cop_bait", "taunt_aggro", "dismiss_spit", "flex_hood", "aggro_curse", "panic_yell"]:
		_animate_swear_in_ego(delta, in_veh)
		if in_veh:
			_animate_driving_hand(_arm_l, -1.0, cur_vehicle, delta)
		else:
			_reset_arm(_arm_l, -1.0, delta, Vector3(-0.22, -0.28, -0.18), Vector3(-0.35, 0.0, 0.0))
		return

	# 3. Im Fahrzeug: Linke Hand am Lenkrad, rechte Hand schiesst bei Drive-By oder greift Lenkrad
	if in_veh:
		_animate_driving_hand(_arm_l, -1.0, cur_vehicle, delta)
		if action_id == "shoot_recoil":
			var rec: float = sin(k * PI) * 0.08
			_pose_arm(_arm_r, delta, Vector3(0.08, -0.14 + rec * 0.4, -0.34 + rec),
				Vector3(0.06 + rec, 0.04, 0.0), Vector3(0.18, 0.0, 0.0), Vector3.ZERO)
		else:
			_animate_driving_hand(_arm_r, 1.0, cur_vehicle, delta)
		return

	# 4. Spezifische Parkour-/Kampf-/Alltagsaktionen sichtbar in Ego
	if not action_id.is_empty():
		_animate_action_arms(delta, action_id, k)
		return

	# 5. Standard-Idle / Laufen / gehaltene Waffe in Ego
	_animate_default_weapon_arms(delta, weapon_id, spd)


func _animate_legs(delta: float, action_id: String, k: float, spd: float) -> void:
	var s: float = sin(_bob_phase)
	var amp: float = clampf(spd / 7.5, 0.0, 1.0) * 0.55
	var tl := Vector3(s * amp, 0.0, 0.0)
	var tr := Vector3(-s * amp, 0.0, 0.0)
	var root_rot := Vector3.ZERO
	var root_pos := Vector3.ZERO
	if action_id == "hood_slide":
		var arc: float = sin(k * PI)
		tl = Vector3(1.18 * arc, 0.25 * arc, 0.15)
		tr = Vector3(0.95 * arc, 0.25 * arc, -0.15)
		root_rot = Vector3(0.25 * arc, 0.72 * arc, 0.45 * arc)
		root_pos = Vector3(0.0, 0.35 * arc, -0.45 * arc)
	elif action_id == "kick_door":
		var kick: float = sin(clampf(k * 1.3, 0.0, 1.0) * PI)
		tr = Vector3(1.58 * kick, 0.0, 0.0)
		root_pos = Vector3(0.0, 0.12 * kick, -0.28 * kick)
	elif action_id == "sprint_slide" or action_id == "dive_forward":
		tl = Vector3(1.15, 0.0, -0.1)
		tr = Vector3(0.85, 0.0, 0.1)
		root_pos = Vector3(0.0, -0.18, -0.35)
	_legs_root.position = _legs_root.position.lerp(root_pos, clampf(delta * 14.0, 0.0, 1.0))
	_legs_root.rotation = _legs_root.rotation.lerp(root_rot, clampf(delta * 14.0, 0.0, 1.0))
	if _leg_l != null:
		_leg_l.rotation = _leg_l.rotation.lerp(tl, clampf(delta * 14.0, 0.0, 1.0))
	if _leg_r != null:
		_leg_r.rotation = _leg_r.rotation.lerp(tr, clampf(delta * 14.0, 0.0, 1.0))


func _animate_swear_in_ego(delta: float, in_veh: bool) -> void:
	var pump: float = sin(Time.get_ticks_msec() * 0.011) * 0.08
	var is_bird: bool = _swear_style in ["middle_finger", "cop_bait"]
	var root_p: Vector3 = Vector3(0.06 if in_veh else 0.12, -0.12 + pump * 0.3, -0.32)
	_pose_arm(_arm_r, delta, root_p, Vector3(0.85 + pump, 0.12, -0.06), Vector3(0.32, 0.0, 0.0), Vector3(0.18, 0.0, 0.0))
	var fingers: Dictionary = _arm_r.get("fingers", {}) as Dictionary
	if is_bird:
		_set_finger_curls(fingers, {"thumb": -1.0, "index": -1.55, "middle": 0.06, "ring": -1.55, "pinky": -1.55})
	else:
		_set_finger_curls(fingers, {"thumb": -1.1, "index": -1.4, "middle": -1.4, "ring": -1.4, "pinky": -1.4})


func _animate_driving_hand(arm: Dictionary, side: float, veh: Node3D, delta: float) -> void:
	var steer: float = float(veh.get("_steer")) if "_steer" in veh else 0.0
	var is_moto: bool = veh.get("skin") == &"motorcycle"
	var turn_y: float = -side * steer * (0.06 if is_moto else 0.11)
	var turn_z: float = -side * steer * 0.12
	var root_p := Vector3(side * (0.20 if is_moto else 0.17), -0.22 + turn_y, -0.36 + turn_z)
	_pose_arm(arm, delta, root_p, Vector3(0.18, -side * 0.15, 0.0), Vector3(0.25, 0.0, 0.0), Vector3(-0.20, 0.0, 0.0))
	var fingers: Dictionary = arm.get("fingers", {}) as Dictionary
	_set_finger_curls(fingers, {"thumb": -0.7, "index": -1.1, "middle": -1.1, "ring": -1.1, "pinky": -1.1})


func _animate_action_arms(delta: float, action_id: String, k: float) -> void:
	var arc: float = sin(k * PI)
	match action_id:
		"hood_slide":
			# Linke Hand drueckt auf Haube, rechter Arm schwingt zur Balance
			_pose_arm(_arm_l, delta, Vector3(-0.18, -0.22, -0.34), Vector3(-0.15 * arc, 0.18, 0.25), Vector3(0.10, 0.0, 0.0), Vector3(-0.35, 0.0, 0.0))
			_pose_arm(_arm_r, delta, Vector3(0.28, -0.18 + 0.12 * arc, -0.26), Vector3(0.45 * arc, -0.35, -0.35), Vector3(0.30, 0.0, 0.0), Vector3.ZERO)
		"parkour_vault", "sprint_vault_low", "wall_climb_mantle":
			_pose_arm(_arm_l, delta, Vector3(-0.20, -0.20 + 0.14 * arc, -0.36), Vector3(-0.22 * arc, 0.15, 0.0), Vector3(0.15, 0.0, 0.0), Vector3(-0.4, 0, 0))
			_pose_arm(_arm_r, delta, Vector3(0.20, -0.20 + 0.14 * arc, -0.36), Vector3(-0.22 * arc, -0.15, 0.0), Vector3(0.15, 0.0, 0.0), Vector3(-0.4, 0, 0))
		"dive_forward":
			_pose_arm(_arm_l, delta, Vector3(-0.22, -0.14, -0.44), Vector3(0.15, 0.10, 0.0), Vector3(0.10, 0.0, 0.0), Vector3.ZERO)
			_pose_arm(_arm_r, delta, Vector3(0.22, -0.14, -0.44), Vector3(0.15, -0.10, 0.0), Vector3(0.10, 0.0, 0.0), Vector3.ZERO)
		"melee_jab", "melee_hook", "melee_combo_finish", "window_smash_elbow":
			var punch: float = sin(k * PI)
			_pose_arm(_arm_r, delta, Vector3(0.16 - 0.14 * punch, -0.14, -0.28 - 0.26 * punch),
				Vector3(0.12, 0.24 * punch, -0.32 * punch), Vector3(0.22, 0.0, 0.0), Vector3.ZERO)
			_pose_arm(_arm_l, delta, Vector3(-0.22, -0.24, -0.22), Vector3(0.35, 0.2, 0.0), Vector3(0.45, 0.0, 0.0), Vector3.ZERO)
		"block_guard":
			_pose_arm(_arm_l, delta, Vector3(-0.12, -0.12, -0.32), Vector3(0.45, -0.38, 0.42), Vector3(0.65, 0, 0), Vector3.ZERO)
			_pose_arm(_arm_r, delta, Vector3(0.12, -0.12, -0.32), Vector3(0.45, 0.38, -0.42), Vector3(0.65, 0, 0), Vector3.ZERO)
		"weapon_inspect", "check_mags":
			var tw: float = sin(k * PI)
			_pose_arm(_arm_r, delta, Vector3(0.12, -0.14, -0.30), Vector3(0.25, 0.55 * tw, 0.42 * tw), Vector3(0.45, 0.2, 0.0), Vector3.ZERO)
			_pose_arm(_arm_l, delta, Vector3(-0.14, -0.18, -0.28), Vector3(0.22, -0.42 * tw, -0.22 * tw), Vector3(0.42, 0, 0), Vector3.ZERO)
		"reload_weapon", "rifle_reload":
			var dip: float = sin(k * PI)
			_pose_arm(_arm_l, delta, Vector3(-0.10, -0.26 - 0.12 * dip, -0.34), Vector3(0.25, -0.25, 0.0), Vector3(0.55, 0.0, 0.0), Vector3.ZERO)
			_pose_arm(_arm_r, delta, Vector3(0.20, -0.18, -0.34), Vector3(0.12, 0.08, 0.18 * dip), Vector3(0.25, 0, 0), Vector3.ZERO)
		"smoke_cigarette", "smoke_joint", "drink_alcohol", "snort_cocaine", "swallow_pill", "wipe_brow", "salute_kiez":
			_pose_arm(_arm_r, delta, Vector3(0.14, -0.06 * arc - 0.16, -0.26 + 0.08 * arc),
				Vector3(0.72 * arc + 0.15, 0.32 * arc, -0.18), Vector3(0.85 * arc, 0.0, 0.0), Vector3.ZERO)
			_reset_arm(_arm_l, -1.0, delta, Vector3(-0.24, -0.28, -0.16), Vector3(-0.25, 0.0, 0.0))
		"celebrate_pump", "gang_sign_flash", "wave_hello":
			var pump: float = absf(sin(k * TAU)) * 0.12
			_pose_arm(_arm_r, delta, Vector3(0.18, -0.08 + pump, -0.32), Vector3(0.85, 0.18, -0.12), Vector3(0.42, 0, 0), Vector3.ZERO)
			_pose_arm(_arm_l, delta, Vector3(-0.18, -0.14 + pump * 0.5, -0.30), Vector3(0.65, -0.15, 0.12), Vector3(0.32, 0, 0), Vector3.ZERO)
		"tire_slash_crouch":
			_pose_arm(_arm_r, delta, Vector3(0.16, -0.30, -0.38), Vector3(-0.45 * arc, 0.35 * arc, 0.2), Vector3(0.2, 0, 0), Vector3.ZERO)
			_reset_arm(_arm_l, -1.0, delta, Vector3(-0.24, -0.28, -0.18), Vector3(-0.2, 0, 0))
		_:
			_pose_arm(_arm_r, delta, Vector3(0.18, -0.16, -0.30), Vector3(0.35 * arc, 0.18 * arc, 0.0), Vector3(0.35, 0, 0), Vector3.ZERO)
			_pose_arm(_arm_l, delta, Vector3(-0.18, -0.20, -0.26), Vector3(0.25 * arc, -0.15 * arc, 0.0), Vector3(0.30, 0, 0), Vector3.ZERO)


func _animate_default_weapon_arms(delta: float, weapon_id: String, spd: float) -> void:
	var bob: float = sin(_bob_phase) * clampf(spd / 8.0, 0.0, 1.0) * 0.018
	var bob_x: float = cos(_bob_phase * 0.5) * clampf(spd / 8.0, 0.0, 1.0) * 0.012
	if weapon_id == "fists" or weapon_id.is_empty():
		_pose_arm(_arm_l, delta, Vector3(-0.24 + bob_x, -0.28 + bob, -0.22), Vector3(0.10, -0.12, 0.05), Vector3(0.22, 0, 0), Vector3.ZERO)
		_pose_arm(_arm_r, delta, Vector3(0.24 - bob_x, -0.28 - bob, -0.22), Vector3(0.10, 0.12, -0.05), Vector3(0.22, 0, 0), Vector3.ZERO)
		_set_finger_curls(_arm_l.get("fingers", {}) as Dictionary, {"thumb": -0.35, "index": -0.55, "middle": -0.55, "ring": -0.55, "pinky": -0.55})
		_set_finger_curls(_arm_r.get("fingers", {}) as Dictionary, {"thumb": -0.35, "index": -0.55, "middle": -0.55, "ring": -0.55, "pinky": -0.55})
	elif weapon_id in ["rifle", "shotgun", "smg", "sniper", "launcher", "sandbox_tool"]:
		_pose_arm(_arm_r, delta, Vector3(0.21 + bob_x, -0.23 + bob, -0.24), Vector3(0.06, 0.04, 0.0), Vector3(0.18, 0, 0), Vector3.ZERO)
		_pose_arm(_arm_l, delta, Vector3(-0.08 + bob_x, -0.25 + bob, -0.34), Vector3(0.12, -0.32, 0.0), Vector3(0.25, 0, 0), Vector3.ZERO)
		_set_finger_curls(_arm_r.get("fingers", {}) as Dictionary, {"thumb": -0.6, "index": -0.9, "middle": -1.1, "ring": -1.1, "pinky": -1.1})
		_set_finger_curls(_arm_l.get("fingers", {}) as Dictionary, {"thumb": -0.6, "index": -1.0, "middle": -1.0, "ring": -1.0, "pinky": -1.0})
	else:
		# Pistole, Messer, Schlagstock, Molotow, Granate, Lasso
		_pose_arm(_arm_r, delta, Vector3(0.21 + bob_x, -0.23 + bob, -0.25), Vector3(0.08, 0.05, 0.0), Vector3(0.20, 0, 0), Vector3.ZERO)
		_pose_arm(_arm_l, delta, Vector3(-0.24 - bob_x, -0.30 - bob, -0.20), Vector3(0.05, -0.10, 0.0), Vector3(0.18, 0, 0), Vector3.ZERO)
		_set_finger_curls(_arm_r.get("fingers", {}) as Dictionary, {"thumb": -0.7, "index": -0.85, "middle": -1.15, "ring": -1.15, "pinky": -1.15})
		_set_finger_curls(_arm_l.get("fingers", {}) as Dictionary, {"thumb": -0.2, "index": -0.35, "middle": -0.35, "ring": -0.35, "pinky": -0.35})


func _pose_arm(arm: Dictionary, delta: float, root_pos: Vector3,
		upper_rot: Vector3, fore_rot: Vector3, hand_rot: Vector3) -> void:
	if arm.is_empty():
		return
	var k: float = clampf(delta * 16.0, 0.0, 1.0)
	var r: Node3D = arm["root"] as Node3D
	var u: Node3D = arm["upper"] as Node3D
	var f: Node3D = arm["forearm"] as Node3D
	var h: Node3D = arm["hand"] as Node3D
	r.position = r.position.lerp(root_pos, k)
	u.rotation = u.rotation.lerp(upper_rot, k)
	f.rotation = f.rotation.lerp(fore_rot, k)
	h.rotation = h.rotation.lerp(hand_rot, k)


func _reset_arm(arm: Dictionary, side: float, delta: float, pos: Vector3, rot: Vector3) -> void:
	_pose_arm(arm, delta, Vector3(side * absf(pos.x), pos.y, pos.z), rot, Vector3.ZERO, Vector3.ZERO)
	_set_finger_curls(arm.get("fingers", {}) as Dictionary, {"thumb": -0.2, "index": -0.35, "middle": -0.35, "ring": -0.35, "pinky": -0.35})


func _set_finger_curls(fingers: Dictionary, curls: Dictionary) -> void:
	for k: Variant in curls.keys():
		var fn: Node3D = fingers.get(String(k)) as Node3D
		if fn != null:
			fn.rotation.x = float(curls[k])


static func build_muzzle_and_sparks(owner: Node3D, camera: Camera3D, vm_offset: Vector3) -> Dictionary:
	var light := OmniLight3D.new()
	light.name = "MuzzleLight"
	light.light_color = Color(1.0, 0.78, 0.36)
	light.light_energy = 0.0
	light.omni_range = 9.0
	light.shadow_enabled = false
	light.position = vm_offset + Vector3(0.0, 0.06, -0.35)
	camera.add_child(light)

	var mesh := MeshInstance3D.new()
	mesh.name = "MuzzleStar"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.86, 0.42, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.74, 0.28)
	mat.emission_energy_multiplier = 3.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	mesh.mesh = quad
	mesh.position = vm_offset + Vector3(0.0, 0.06, -0.35)
	mesh.visible = false
	camera.add_child(mesh)

	var sparks := CPUParticles3D.new()
	sparks.name = "ImpactSparks"
	sparks.amount = 14
	sparks.lifetime = 0.28
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.spread = 48.0
	sparks.gravity = Vector3(0.0, -14.0, 0.0)
	sparks.initial_velocity_min = 3.5
	sparks.initial_velocity_max = 8.5
	sparks.particle_flag_align_y = true
	sparks.scale_amount_min = 0.02
	sparks.scale_amount_max = 0.055
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smesh := QuadMesh.new()
	smesh.size = Vector2(0.025, 0.16)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.85, 0.40)
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smesh.material = smat
	sparks.mesh = smesh
	sparks.emitting = false
	owner.add_child(sparks)
	return {"light": light, "mesh": mesh, "sparks": sparks}
