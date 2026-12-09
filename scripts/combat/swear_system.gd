class_name SwearSystem
extends Node
## Erweitertes GTA-5-Fluch-, Gesten- & Provokationssystem mit situativen
## NPC-Reaktionen (Mittelfinger zurück, Faustkampf, Panik/Flucht, Kleingeld,
## Crew-Push, Polizei-Verwarnung bis hin zur Fahndung).

signal sworn(style_id: String, reacted_count: int, summary: Dictionary)

const STYLES: Array[Dictionary] = [
	{
		"id": "middle_finger",
		"label": "Mittelfinger",
		"desc": "Zeigt den Stinkefinger & beleidigt Passanten",
		"action": "flip_off_bird",
		"mood": "taunt",
		"sound": &"taunt_hey",
		"radius": 18.0,
		"aggro_bias": 0.44,
		"color": Color(0.95, 0.28, 0.22),
	},
	{
		"id": "aggro_curse",
		"label": "Kiez-Pöbelei",
		"desc": "Schreit Umstehende aggressiv an (hohe Kampf-/Fluchtrate)",
		"action": "taunt_aggro",
		"mood": "angry",
		"sound": &"taunt_hey",
		"radius": 20.0,
		"aggro_bias": 0.58,
		"color": Color(0.96, 0.52, 0.14),
	},
	{
		"id": "dismiss_spit",
		"label": "Ausspucken",
		"desc": "Verächtlich ausspucken & abwinken",
		"action": "dismiss_spit",
		"mood": "disgust",
		"sound": &"spit_sound",
		"radius": 14.0,
		"aggro_bias": 0.34,
		"color": Color(0.68, 0.82, 0.26),
	},
	{
		"id": "flex_hood",
		"label": "Kiez-Ansage",
		"desc": "Pusht eigene Gang (+Moral/HP) & provoziert Rivalen",
		"action": "flex_hood",
		"mood": "cheer",
		"sound": &"gang_recruit",
		"radius": 18.0,
		"aggro_bias": 0.25,
		"color": Color(0.26, 0.86, 0.52),
	},
	{
		"id": "cop_bait",
		"label": "Bullen-Köder",
		"desc": "Provoziert Polizei gezielt (löst sofort Fahndung aus)",
		"action": "flip_off_bird",
		"mood": "cop_taunt",
		"sound": &"taunt_hey",
		"radius": 26.0,
		"aggro_bias": 0.72,
		"color": Color(0.28, 0.56, 0.98),
	},
	{
		"id": "panic_yell",
		"label": "Chaos-Schrei",
		"desc": "Löst Massenpanik & Flucht im großen Umkreis aus",
		"action": "taunt_aggro",
		"mood": "threat",
		"sound": &"crowd_gasp",
		"radius": 24.0,
		"aggro_bias": 0.14,
		"color": Color(0.96, 0.82, 0.20),
	},
]

var player: Node3D = null
var selected_style_idx: int = 0
var cooldown: float = 0.0
var last_summary: Dictionary = {}

var _swear_strikes: Dictionary = {}
var _vm_root: Node3D = null
var _vm_timer: float = 0.0
var _vm_dur: float = 1.35
var _rng := RandomNumberGenerator.new()


func setup(p_player: Node3D) -> void:
	player = p_player
	_rng.seed = 0xB3E17


func _process(delta: float) -> void:
	cooldown = maxf(cooldown - delta, 0.0)
	_tick_viewmodel(delta)


func current_style() -> Dictionary:
	return STYLES[clampi(selected_style_idx, 0, STYLES.size() - 1)]


func set_style_by_id(style_id: String) -> bool:
	for i: int in range(STYLES.size()):
		if String(STYLES[i].get("id", "")) == style_id:
			selected_style_idx = i
			return true
	return false


func style_index_of(style_id: String) -> int:
	for i: int in range(STYLES.size()):
		if String(STYLES[i].get("id", "")) == style_id:
			return i
	return 0


func perform_swear(style_id: String = "") -> Dictionary:
	if player == null or not is_instance_valid(player):
		return {"ok": false, "reason": "no_player"}
	if cooldown > 0.0 and style_id.is_empty():
		return {"ok": false, "reason": "cooldown"}
	if not style_id.is_empty():
		set_style_by_id(style_id)
	var cfg: Dictionary = current_style()
	var eff_id: String = String(cfg.get("id", "middle_finger"))
	var action_id: String = String(cfg.get("action", "flip_off_bird"))
	var mood: String = String(cfg.get("mood", "taunt"))
	var snd: StringName = cfg.get("sound", &"taunt_hey") as StringName
	cooldown = 0.85

	if player.has_method("play_action"):
		player.call("play_action", action_id, 1.45)
	_show_viewmodel_gesture(eff_id)

	var line_data: Dictionary = {}
	if player.has_method("speak_simlish"):
		line_data = player.call("speak_simlish", mood, 2.2) as Dictionary
	else:
		line_data = SimlishVoice.generate_utterance(_rng.randi(), mood)
	if player.is_inside_tree():
		var ad: Node = player.get_node_or_null("/root/AudioDirector")
		if ad != null and ad.has_method("play_at"):
			ad.call("play_at", snd, player.global_position, 0.72, _rng.randf_range(0.92, 1.08))
		var gs: Node = player.get_node_or_null("/root/GameState")
		if gs != null:
			if gs.has_method("emit_subtitle"):
				gs.call("emit_subtitle", "Du", String(line_data.get("translation", "")),
					mood, 2.2, player.global_position)
			if gs.has_method("record_stat"):
				gs.call("record_stat", "swears_uttered", 1)

	var summary: Dictionary = _dispatch_npc_reactions(cfg)
	summary["ok"] = true
	summary["style_id"] = eff_id
	summary["label"] = String(cfg.get("label", ""))
	summary["translation"] = String(line_data.get("translation", ""))
	last_summary = summary
	sworn.emit(eff_id, int(summary.get("total", 0)), summary)
	return summary


func _dispatch_npc_reactions(cfg: Dictionary) -> Dictionary:
	var summary := {
		"total": 0,
		"flipped_back": 0,
		"hostile": 0,
		"panicked": 0,
		"annoyed": 0,
		"police_warned": 0,
		"police_wanted": 0,
		"gang_cheered": 0,
		"k9_alerted": 0,
		"vehicles_reacted": 0,
		"loot_eur": 0,
	}
	var tree: SceneTree = player.get_tree() if player.is_inside_tree() else null
	if tree == null:
		return summary
	var radius: float = float(cfg.get("radius", 18.0))
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() > 0.001:
		fwd = fwd.normalized()
	else:
		fwd = Vector3.FORWARD

	var seen: Dictionary = {}
	for grp: StringName in [&"pedestrians", &"police_officers", &"gang_members"]:
		for n: Node in tree.get_nodes_in_group(grp):
			if not (n is Node3D) or not is_instance_valid(n):
				continue
			var nid: int = n.get_instance_id()
			if seen.has(nid):
				continue
			seen[nid] = true
			var a3d := n as Node3D
			var dist: float = player.global_position.distance_to(a3d.global_position)
			if dist > radius:
				continue
			if dist > 9.5:
				var to_npc: Vector3 = a3d.global_position - player.global_position
				to_npc.y = 0.0
				if to_npc.length_squared() > 0.01 and fwd.dot(to_npc.normalized()) < 0.05:
					continue
			_react_actor(a3d, cfg, summary)

	var cur_veh: Variant = player.get("current_vehicle")
	var style_id: String = String(cfg.get("id", "middle_finger"))
	for v_var: Variant in tree.get_nodes_in_group(&"vehicles"):
		if not (v_var is Node3D) or not is_instance_valid(v_var) or v_var == cur_veh:
			continue
		var v3d := v_var as Node3D
		if player.global_position.distance_to(v3d.global_position) <= radius + 8.0:
			if v3d.has_method("react_to_player_swear"):
				var vres: String = String(v3d.call("react_to_player_swear", style_id, player))
				if vres != "ignored":
					summary["total"] = int(summary["total"]) + 1
					summary["vehicles_reacted"] = int(summary["vehicles_reacted"]) + 1
					if vres == "police_siren":
						summary["police_warned"] = int(summary["police_warned"]) + 1

	for dog_var: Variant in tree.get_nodes_in_group(&"police_k9"):
		if not (dog_var is Node3D) or not is_instance_valid(dog_var):
			continue
		var dog := dog_var as Node3D
		if player.global_position.distance_to(dog.global_position) <= radius + 4.0:
			summary["total"] = int(summary["total"]) + 1
			summary["k9_alerted"] = int(summary["k9_alerted"]) + 1
			var ad: Node = player.get_node_or_null("/root/AudioDirector")
			if ad != null and ad.has_method("play_at"):
				ad.call("play_at", &"dog_growl", dog.global_position, 0.72, 1.0)
	return summary


func _react_actor(npc: Node3D, cfg: Dictionary, summary: Dictionary) -> void:
	if npc.get("dead") == true or npc.get("hogtied") == true or npc.get("knocked_down") == true:
		return
	var style_id: String = String(cfg.get("id", "middle_finger"))
	summary["total"] = int(summary["total"]) + 1
	var nid: int = npc.get_instance_id()
	var strikes: int = int(_swear_strikes.get(nid, 0)) + 1
	_swear_strikes[nid] = strikes

	var to_player: Vector3 = player.global_position - npc.global_position
	to_player.y = 0.0
	var to_dir: Vector3 = to_player.normalized() if to_player.length_squared() > 0.01 else Vector3.FORWARD
	var away_dir: Vector3 = -to_dir
	var beh: Variant = npc.get("behavior")

	if npc.has_meta(&"hostage_of"):
		if npc.has_method("speak_simlish"):
			npc.call("speak_simlish", "hostage", 2.0)
		return

	if npc.has_meta(&"gang_member") or npc.name.begins_with("GangMember_"):
		summary["gang_cheered"] = int(summary["gang_cheered"]) + 1
		if beh != null and beh.has_method("play_action"):
			beh.call("play_action", "cheer_victory", 1.8, false)
		if npc.has_method("speak_simlish"):
			npc.call("speak_simlish", "cheer", 2.0)
		if style_id == "flex_hood":
			var cur_hp: float = float(npc.get("health"))
			var max_hp: float = float(npc.get("max_health"))
			npc.set("health", minf(cur_hp + 8.0, max_hp))
		return

	if npc.get("is_police") == true:
		npc.look_at(npc.global_position + to_dir, Vector3.UP)
		var gs: Node = player.get_node_or_null("/root/GameState")
		var cur_wanted: int = int(gs.get("wanted_level")) if gs != null else 0
		if style_id == "cop_bait" or strikes >= 2 or cur_wanted > 0:
			summary["police_wanted"] = int(summary["police_wanted"]) + 1
			npc.set("is_hostile", true)
			if beh != null and beh.has_method("play_action"):
				beh.call("play_action", "aim_pistol_idle", 2.2, false)
			if npc.has_method("speak_simlish"):
				npc.call("speak_simlish", "police", 2.4)
			if gs != null and gs.has_method("escalate_wanted"):
				gs.call("escalate_wanted", 1)
		else:
			summary["police_warned"] = int(summary["police_warned"]) + 1
			if beh != null and beh.has_method("play_action"):
				beh.call("play_action", "point_direction", 1.8, false)
			if npc.has_method("speak_simlish"):
				npc.call("speak_simlish", "police", 2.2)
		return

	var is_guard_or_faction: bool = int(npc.get("role")) == 1 or npc.has_meta(&"faction_id")
	if is_guard_or_faction:
		summary["hostile"] = int(summary["hostile"]) + 1
		summary["flipped_back"] = int(summary["flipped_back"]) + 1
		npc.set("is_hostile", true)
		npc.set("is_panicked", false)
		npc.look_at(npc.global_position + to_dir, Vector3.UP)
		if npc.has_method("set_nav_direction"):
			npc.call("set_nav_direction", to_dir, 1.25)
		if beh != null and beh.has_method("play_action"):
			beh.call("play_action", "flip_off_bird" if _rng.randf() < 0.55 else "taunt_aggro", 1.8, false)
		if npc.has_method("speak_simlish"):
			npc.call("speak_simlish", "threat", 2.2)
		if npc.has_meta(&"faction_id"):
			npc.set_meta(&"swear_aggro_until", Time.get_ticks_msec() + 18000)
			var fid: String = String(npc.get_meta(&"faction_id", ""))
			var gs_f: Node = player.get_node_or_null("/root/GameState")
			if gs_f != null and gs_f.has_method("change_faction_rep") and not fid.is_empty():
				gs_f.call("change_faction_rep", fid, -4)
		return

	# Zivilist: je nach Stil, Wiederholung & Kiez-Temperament reagieren
	var aggro_bias: float = float(cfg.get("aggro_bias", 0.42)) + (0.12 if strikes >= 2 else 0.0)
	var roll: float = _rng.randf()
	if style_id == "panic_yell" or roll > aggro_bias + 0.22:
		summary["panicked"] = int(summary["panicked"]) + 1
		npc.set("is_panicked", true)
		npc.set("is_hostile", false)
		if npc.has_method("set_nav_direction"):
			npc.call("set_nav_direction", away_dir, 1.55)
		if beh != null and beh.has_method("play_action"):
			beh.call("play_action", "cower_scared" if _rng.randf() < 0.45 else "surrender_hands_up", 1.9, false)
		if npc.has_method("speak_simlish"):
			npc.call("speak_simlish", "panic" if style_id == "panic_yell" else "fear", 2.2)
		if (style_id == "aggro_curse" or style_id == "panic_yell") and _rng.randf() < 0.24:
			var drop_eur: int = _rng.randi_range(5, 18)
			summary["loot_eur"] = int(summary["loot_eur"]) + drop_eur
			var gs_m: Node = player.get_node_or_null("/root/GameState")
			if gs_m != null and gs_m.has_method("add_money"):
				gs_m.call("add_money", drop_eur)
		if strikes >= 2:
			var gs_c: Node = player.get_node_or_null("/root/GameState")
			if gs_c != null and gs_c.has_method("report_crime_event"):
				gs_c.call("report_crime_event", 5.5, player.global_position)
	elif roll < aggro_bias:
		summary["hostile"] = int(summary["hostile"]) + 1
		summary["flipped_back"] = int(summary["flipped_back"]) + 1
		npc.set("is_hostile", true)
		npc.set("is_panicked", false)
		npc.look_at(npc.global_position + to_dir, Vector3.UP)
		if npc.has_method("set_nav_direction"):
			npc.call("set_nav_direction", to_dir, 1.25)
		if beh != null and beh.has_method("play_action"):
			beh.call("play_action", "flip_off_bird", 1.7, false)
		if npc.has_method("speak_simlish"):
			npc.call("speak_simlish", "taunt", 2.3)
	else:
		summary["annoyed"] = int(summary["annoyed"]) + 1
		npc.look_at(npc.global_position + to_dir, Vector3.UP)
		if beh != null and beh.has_method("play_action"):
			beh.call("play_action", "crowd_boo_jeer", 1.7, false)
		if npc.has_method("speak_simlish"):
			npc.call("speak_simlish", "disgust", 2.1)


func _ensure_viewmodel() -> void:
	if _vm_root != null and is_instance_valid(_vm_root):
		return
	if player == null or not is_instance_valid(player):
		return
	var cam: Camera3D = player.get("camera") as Camera3D
	if cam == null:
		return
	_vm_root = Node3D.new()
	_vm_root.name = "SwearGestureVM"
	_vm_root.visible = false
	cam.add_child(_vm_root)

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.84, 0.68, 0.55)
	skin_mat.roughness = 0.72
	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.14, 0.16, 0.20)
	sleeve_mat.roughness = 0.85

	var forearm := MeshInstance3D.new()
	var fcyl := CylinderMesh.new()
	fcyl.top_radius = 0.042
	fcyl.bottom_radius = 0.048
	fcyl.height = 0.34
	forearm.mesh = fcyl
	forearm.material_override = sleeve_mat
	forearm.position = Vector3(0.0, -0.17, 0.06)
	forearm.rotation.x = 0.35
	forearm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vm_root.add_child(forearm)

	var palm := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(0.085, 0.090, 0.042)
	palm.mesh = pbox
	palm.material_override = skin_mat
	palm.position = Vector3(0.0, 0.02, 0.0)
	palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vm_root.add_child(palm)

	var bird := MeshInstance3D.new()
	bird.name = "MiddleFinger"
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.011
	bcyl.bottom_radius = 0.013
	bcyl.height = 0.11
	bird.mesh = bcyl
	bird.material_override = skin_mat
	bird.position = Vector3(0.0, 0.115, 0.0)
	bird.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vm_root.add_child(bird)

	for fx: float in [-0.024, 0.024, 0.042]:
		var curled := MeshInstance3D.new()
		var cbox := BoxMesh.new()
		cbox.size = Vector3(0.018, 0.036, 0.042)
		curled.mesh = cbox
		curled.material_override = skin_mat
		curled.position = Vector3(fx, 0.062, -0.014)
		curled.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vm_root.add_child(curled)


func _show_viewmodel_gesture(style_id: String) -> void:
	_ensure_viewmodel()
	if _vm_root == null:
		return
	var is_fp: bool = player.get("first_person") == true
	var in_veh: bool = player.get("current_vehicle") != null
	_vm_root.visible = is_fp or in_veh or style_id == "middle_finger" or style_id == "cop_bait"
	var bird_node: Node3D = _vm_root.get_node_or_null("MiddleFinger") as Node3D
	if bird_node != null:
		bird_node.visible = style_id in ["middle_finger", "cop_bait"]
	_vm_timer = _vm_dur
	var fp_body: Variant = player.get("fp_body")
	if fp_body != null and fp_body.has_method("trigger_swear_gesture"):
		fp_body.call("trigger_swear_gesture", style_id, _vm_dur)


func _tick_viewmodel(delta: float) -> void:
	if _vm_root == null or not is_instance_valid(_vm_root):
		return
	if _vm_timer <= 0.0:
		_vm_root.visible = false
		return
	_vm_timer = maxf(_vm_timer - delta, 0.0)
	var k: float = 1.0 - (_vm_timer / _vm_dur)
	var raise: float = sin(clampf(k * 1.15, 0.0, 1.0) * PI)
	var is_fp: bool = player != null and is_instance_valid(player) and player.get("first_person") == true
	var in_veh: bool = player != null and is_instance_valid(player) and player.get("current_vehicle") != null
	var fp_body: Variant = player.get("fp_body") if player != null and is_instance_valid(player) else null
	var using_fp_rig: bool = is_fp and fp_body != null and fp_body.has_method("is_ego_arms_visible") and bool(fp_body.call("is_ego_arms_visible"))
	if using_fp_rig:
		# FirstPersonBodyView zeigt den artikulierten 5-Finger-Arm in Ego; legacy Mesh-Kinder ausblenden
		for ch: Node in _vm_root.get_children():
			if ch is Node3D:
				(ch as Node3D).visible = false
		_vm_root.visible = true
	elif is_fp or in_veh:
		for ch: Node in _vm_root.get_children():
			if ch is Node3D:
				(ch as Node3D).visible = true
		var side_x: float = -0.30 if in_veh else -0.18
		var dist_z: float = -0.58 if in_veh else -0.44
		_vm_root.position = Vector3(side_x, -0.32 + raise * 0.24, dist_z)
		_vm_root.rotation = Vector3(-0.12, 0.14 if in_veh else 0.08, sin(k * TAU * 2.0) * 0.08)
	else:
		_vm_root.visible = false
