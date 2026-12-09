class_name NpcBehaviorController
extends RefCounted
## Autonomes GTA-5-Alltags-, Gespraechs- & Reaktionsverhalten fuer HumanoidActors.
##
## Haelt `humanoid_actor.gd` unter dem Zeilenlimit und steuert abwechslungsreiche
## Kiez-Handlungen, zufaellige NPC-zu-NPC-Gespraeche auf Simlish inkl.
## Sprechblasen neben dem Kopf sowie passende Reaktionen auf Panik, Treffer
## und Kampf.

const STREET_WALK_POOL: Array[String] = [
	"walk_casual", "walk_casual", "walk_phone_call", "walk_phone_text",
	"walk_smoke", "walk_drink_bottle", "carry_groceries", "walk_hurried",
]
const STREET_IDLE_POOL: Array[String] = [
	"idle_phone_text", "idle_phone_call", "idle_smoke", "idle_drink_coffee",
	"idle_drink_bottle", "take_photo", "idle_cool", "idle_relaxed", "shrug_confused",
	"check_watch", "selfie_pose", "street_stretch",
]

var actor: Node = null
var speech_bubble: NpcSpeechBubble = null
var prop_helper: NpcPropHelper = null
var _rng := RandomNumberGenerator.new()
var _persona: String = "chill_kiez"
var _walk_action: String = "walk_casual"
var _idle_action: String = "idle_relaxed"
var _override_action: String = ""
var _override_timer: float = 0.0
var _override_dur: float = 0.0
var _action_clock: float = 0.0
var _alive_time: float = 0.0
var _last_action: String = ""
var _action_blend: float = 0.0
var _prev_bones: Dictionary = {}
var _has_umbrella: bool = false
var _weather_node: Node = null
var _combat_roll_timer: float = 3.5
var cutscene_locked: bool = false
var _pause_timer: float = 0.0
var _pause_cooldown: float = 6.0
var _chat_cooldown: float = 8.0
var _simlish_cooldown: float = 7.0
var _reply_timer: float = -1.0
var _reply_mood: String = "chat"
var _converse_partner: Node3D = null
var _converse_timer: float = 0.0
var _street_aggro_cd: float = 0.0
var _panic_timer: float = 0.0
var _initialized: bool = false


func setup(owner_actor: Node, seed_val: int, role_name: String) -> void:
	actor = owner_actor
	_rng.seed = int(abs(seed_val)) + 1337
	_pause_cooldown = _rng.randf_range(4.0, 14.0)
	_chat_cooldown = _rng.randf_range(5.0, 18.0)
	_simlish_cooldown = _rng.randf_range(4.0, 16.0)
	_has_umbrella = _rng.randf() < 0.65
	_combat_roll_timer = _rng.randf_range(2.5, 5.5)
	_pick_persona(role_name)
	_attach_components()
	_initialized = true


func _attach_components() -> void:
	if actor == null or not (actor is Node3D):
		return
	if speech_bubble == null:
		speech_bubble = NpcSpeechBubble.new()
		speech_bubble.name = "SimlishBubble"
		actor.add_child(speech_bubble)
	if prop_helper == null:
		prop_helper = NpcPropHelper.new()
		var mdl: Variant = actor.get("modell")
		var m_skel: Skeleton3D = mdl.get_modell_skeleton() if mdl != null and mdl.has_method("get_modell_skeleton") else null
		var f_skel: Skeleton3D = actor.get("skeleton") as Skeleton3D
		prop_helper.attach_to_actor(actor as Node3D, m_skel, f_skel)


func reattach_props() -> void:
	if prop_helper == null or actor == null:
		return
	var mdl: Variant = actor.get("modell")
	var m_skel: Skeleton3D = mdl.get_modell_skeleton() if mdl != null and mdl.has_method("get_modell_skeleton") else null
	var f_skel: Skeleton3D = actor.get("skeleton") as Skeleton3D
	prop_helper.attach_to_actor(actor as Node3D, m_skel, f_skel)


func play_action(action_id: String, duration: float = -1.0, lock_ai: bool = false) -> void:
	if not NpcActionLibrary.has_action(action_id):
		return
	var meta: Dictionary = NpcActionLibrary.meta(action_id)
	_override_action = action_id
	_action_clock = 0.0
	_override_dur = duration if duration > 0.0 else (-1.0 if bool(meta.get("loop", true)) else float(meta.get("dur", 1.8)))
	_override_timer = _override_dur
	cutscene_locked = lock_ai


func stop_action(unlock_ai: bool = true) -> void:
	_override_action = ""
	_override_timer = 0.0
	if unlock_ai:
		cutscene_locked = false


func speak_simlish(mood: String = "chat", duration: float = -1.0) -> Dictionary:
	if speech_bubble == null:
		_attach_components()
	var seed_val: int = actor.get_instance_id() + int(float(Time.get_ticks_msec()) / 137.0)
	var data: Dictionary = speech_bubble.say_mood(seed_val, mood, duration) if speech_bubble != null else SimlishVoice.generate_utterance(seed_val, mood)
	if actor is Node3D:
		var a3d := actor as Node3D
		if a3d.is_inside_tree():
			var ad: Node = a3d.get_node_or_null("/root/AudioDirector")
			if ad != null and ad.has_method("play_simlish_at"):
				ad.call("play_simlish_at", mood, a3d.global_position, seed_val, 0.58)
			var gs: Node = a3d.get_node_or_null("/root/GameState")
			if gs != null and gs.has_method("emit_subtitle"):
				gs.call("emit_subtitle", _subtitle_speaker_name(),
					String(data.get("translation", "")), mood,
					float(data.get("duration", 2.2)), a3d.global_position)
		var mdl: Variant = actor.get("modell")
		if mdl != null and mdl.get("face") != null and mdl.face.has_method("trigger_talk"):
			mdl.face.trigger_talk(float(data.get("duration", 2.0)))
	return data


func _subtitle_speaker_name() -> String:
	var label: String = "Kiez-Bewohner"
	if actor == null:
		label = "Person"
	elif actor.get("is_police") == true:
		label = "Polizei"
	elif actor.has_meta(&"hostage_of") or actor.get("is_panicked") == true:
		label = "Geisel"
	elif actor.has_meta(&"gang_member") or actor.name.begins_with("GangMember_"):
		label = "Crew"
	elif actor.has_meta(&"faction_id"):
		var fid: String = String(actor.get_meta(&"faction_id", ""))
		if fid == "arab_clan":
			label = "Kiez-Clan"
		elif fid == "linksautonome":
			label = "Autonome"
		elif fid == "neo_nazis":
			label = "Rechtsradikale"
		else:
			label = "Fraktion"
	elif actor.has_meta(&"mission_role"):
		var role: String = String(actor.get_meta(&"mission_role", ""))
		if role == "contact":
			label = "Kontakt"
		elif role == "guard":
			label = "Wache"
		elif role == "bartender":
			label = "Barkeeper"
		elif role == "club_guest":
			label = "Clubgast"
		elif role == "angler":
			label = "Angler"
	elif actor.get("is_hostile") == true:
		label = "Gegner"
	return label


func on_actor_dead() -> void:
	stop_action(true)
	if speech_bubble != null:
		speech_bubble.hide_bubble()
	if prop_helper != null:
		prop_helper.clear_prop()
	var mdl: Variant = actor.get("modell") if actor != null else null
	if mdl != null and mdl.has_method("clear_action_pose"):
		mdl.clear_action_pose()


func _pick_persona(role_name: String) -> void:
	if role_name == "police":
		_persona = "cop"
		_walk_action = "walk_hurried"
		_idle_action = "idle_alert"
		return
	if role_name == "gang" or role_name == "faction":
		_persona = "crew"
		_walk_action = "walk_casual"
		_idle_action = "idle_cool"
		return
	if role_name == "contact" or role_name == "boss":
		_persona = "fixer"
		_walk_action = "walk_phone_call"
		_idle_action = "idle_phone_call"
		return
	var roll: int = _rng.randi_range(0, 99)
	if roll < 18:
		_persona = "phone"
		_walk_action = "walk_phone_text" if _rng.randf() < 0.55 else "walk_phone_call"
		_idle_action = "idle_phone_text"
	elif roll < 34:
		_persona = "smoker"
		_walk_action = "walk_smoke"
		_idle_action = "idle_smoke"
	elif roll < 48:
		_persona = "drinker"
		_walk_action = "walk_drunk" if _rng.randf() < 0.30 else "walk_drink_bottle"
		_idle_action = "idle_drink_bottle"
	elif roll < 60:
		_persona = "shopper"
		_walk_action = "carry_groceries"
		_idle_action = "idle_relaxed"
	elif roll < 70:
		_persona = "tourist"
		_walk_action = "walk_casual"
		_idle_action = "take_photo"
	elif roll < 80:
		_persona = "elder"
		_walk_action = "walk_elderly"
		_idle_action = "idle_relaxed"
	else:
		_persona = "chill_kiez"
		_walk_action = STREET_WALK_POOL[_rng.randi_range(0, STREET_WALK_POOL.size() - 1)]
		_idle_action = STREET_IDLE_POOL[_rng.randi_range(0, STREET_IDLE_POOL.size() - 1)]


func is_conversing() -> bool:
	return _converse_timer > 0.0


func is_pausing() -> bool:
	return _pause_timer > 0.0


func tick(delta: float, is_moving: bool, is_panicked: bool, is_hostile: bool,
		is_surrendering: bool, has_gun: bool, hp_ratio: float) -> String:
	if not _initialized:
		return ""
	_alive_time += delta
	_action_clock += delta
	if not _override_action.is_empty():
		if _override_timer > 0.0:
			_override_timer -= delta
			if _override_timer <= 0.0:
				_override_action = ""
				cutscene_locked = false
		if not _override_action.is_empty():
			return _override_action
	if _alive_time < 0.25 and not is_panicked and not is_hostile and not is_surrendering:
		return ""
	_pause_cooldown = maxf(_pause_cooldown - delta, 0.0)
	_chat_cooldown = maxf(_chat_cooldown - delta, 0.0)
	_simlish_cooldown = maxf(_simlish_cooldown - delta, 0.0)
	if _reply_timer > 0.0:
		_reply_timer -= delta
		if _reply_timer <= 0.0 and actor != null and actor.has_method("speak_simlish"):
			actor.call("speak_simlish", _reply_mood, 2.2)

	var out: String = ""
	var is_swim: bool = actor != null and actor.get("_swimming") == true
	if is_swim:
		return "swim_forward_stroke" if is_moving else "swim_tread"
	if is_surrendering or is_panicked or is_hostile:
		_converse_timer = 0.0
		_pause_timer = 0.0
		out = _tick_reactive_state(delta, is_moving, is_panicked, is_hostile, is_surrendering, has_gun)
	elif _converse_timer > 0.0:
		_converse_timer -= delta
		if _converse_partner != null and is_instance_valid(_converse_partner) and actor is Node3D:
			var a3d := actor as Node3D
			var dir: Vector3 = _converse_partner.global_position - a3d.global_position
			dir.y = 0.0
			if dir.length_squared() > 0.04:
				a3d.look_at(a3d.global_position + dir, Vector3.UP)
		out = _idle_action
	elif _pause_timer > 0.0:
		_pause_timer -= delta
		out = _idle_action
	elif hp_ratio < 0.45 and is_moving:
		out = "walk_injured_limp"
	elif _persona != "cop" and _pause_cooldown <= 0.0 and is_moving:
		_pause_cooldown = _rng.randf_range(9.0, 20.0)
		if _rng.randf() < 0.45:
			_pause_timer = _rng.randf_range(2.6, 5.2)
			_idle_action = STREET_IDLE_POOL[_rng.randi_range(0, STREET_IDLE_POOL.size() - 1)]
			_maybe_speak_idle()
			out = _idle_action
	if out.is_empty():
		if _persona != "cop" and _chat_cooldown <= 0.0:
			_chat_cooldown = _rng.randf_range(10.0, 22.0)
			_try_start_street_chat()
		if _simlish_cooldown <= 0.0 and _walk_action == "walk_phone_call" and actor.has_method("speak_simlish"):
			_simlish_cooldown = _rng.randf_range(8.0, 15.0)
			actor.call("speak_simlish", "phone", 2.1)
		out = _weather_action(is_moving)
	return out


func _weather_kind() -> String:
	if _weather_node != null and is_instance_valid(_weather_node):
		return String(_weather_node.get("kind"))
	var tree := actor.get_tree() if actor != null and actor.is_inside_tree() else null
	if tree != null:
		var wg: Node = tree.get_first_node_in_group(&"weather_system")
		if wg != null:
			_weather_node = wg
			return String(wg.get("kind"))
	return "clear"


func _weather_action(is_moving: bool) -> String:
	var w: String = _weather_kind()
	if w == "rain" or w == "storm" or w == "drizzle":
		if _persona == "cop":
			return "walk_hurried" if is_moving else "police_radio_talk"
		if _has_umbrella:
			return "umbrella_walk" if is_moving else "umbrella_idle"
		return "rain_shelter_huddle"
	if w == "snow" and is_moving and _persona != "cop":
		return "cold_shiver_walk"
	return _walk_action if is_moving else _idle_action


func _tick_reactive_state(delta: float, is_moving: bool, is_panicked: bool,
		is_hostile: bool, is_surrendering: bool, has_gun: bool) -> String:
	if is_surrendering:
		if _simlish_cooldown <= 0.0 and actor.has_method("speak_simlish"):
			_simlish_cooldown = _rng.randf_range(4.5, 8.0)
			actor.call("speak_simlish", "surrender", 2.4)
		return "surrender_hands_up"
	if is_panicked:
		_panic_timer += delta
		if _panic_timer >= 11.5:
			_panic_timer = 0.0
			actor.set("is_panicked", false)
			if actor.has_method("clear_nav_direction"):
				actor.call("clear_nav_direction")
		elif _simlish_cooldown <= 0.0 and actor.has_method("speak_simlish"):
			_simlish_cooldown = _rng.randf_range(3.5, 6.5)
			actor.call("speak_simlish", "panic" if _rng.randf() < 0.7 else "alarm", 2.2)
		return "run_panic" if is_moving else "cower_cover_head"
	_panic_timer = 0.0
	_combat_roll_timer -= delta
	if is_hostile and not has_gun and actor != null and actor.get("is_police") != true \
			and not actor.has_meta(&"faction_id"):
		_tick_street_brawl(delta)
	if has_gun:
		if _combat_roll_timer <= 0.0:
			_combat_roll_timer = _rng.randf_range(4.5, 8.5)
			if _persona == "cop":
				play_action("police_radio_talk" if _rng.randf() < 0.45 else "reload_weapon", 1.4, false)
			else:
				play_action("reload_weapon" if _rng.randf() < 0.6 else "dodge_roll_left", 1.1, false)
		return "aim_pistol_walk" if is_moving else "aim_pistol_idle"
	if _combat_roll_timer <= 0.0:
		_combat_roll_timer = _rng.randf_range(3.2, 6.0)
		var roll_act: String = ["block_guard", "dodge_roll_right", "melee_combo_finish"][_rng.randi_range(0, 2)]
		play_action(roll_act, 0.8, false)
	return "walk_hurried" if is_moving else "talk_argue"


func _tick_street_brawl(delta: float) -> void:
	_street_aggro_cd = maxf(_street_aggro_cd - delta, 0.0)
	if not (actor is Node3D) or not actor.is_inside_tree():
		return
	var a3d := actor as Node3D
	var tree: SceneTree = a3d.get_tree()
	var p: Node3D = tree.get_first_node_in_group(&"player") as Node3D if tree != null else null
	if p == null or not is_instance_valid(p):
		return
	var to_p: Vector3 = p.global_position - a3d.global_position
	to_p.y = 0.0
	var dist: float = to_p.length()
	if dist > 26.0:
		actor.set("is_hostile", false)
		if actor.has_method("clear_nav_direction"):
			actor.call("clear_nav_direction")
		return
	var dir: Vector3 = to_p.normalized() if dist > 0.01 else Vector3.FORWARD
	if dist > 1.85 and actor.has_method("set_nav_direction"):
		actor.call("set_nav_direction", dir, 1.32)
	elif actor.has_method("clear_nav_direction"):
		actor.call("clear_nav_direction")
		a3d.look_at(a3d.global_position + dir, Vector3.UP)
	if dist <= 2.1 and _street_aggro_cd <= 0.0:
		_street_aggro_cd = 1.25
		play_action("melee_hook" if _rng.randf() < 0.5 else "melee_jab", 0.48, false)
		if p.has_method("apply_hit"):
			p.call("apply_hit", {
				"damage": 5.5,
				"position": p.global_position + Vector3.UP,
				"direction": dir,
				"source": &"melee",
				"dismember": false,
				"attacker": a3d,
			})
		var ad: Node = a3d.get_node_or_null("/root/AudioDirector")
		if ad != null and ad.has_method("play_at"):
			ad.call("play_at", &"melee_hit_flesh", p.global_position, 0.65, 1.0)


func _maybe_speak_idle() -> void:
	if _idle_action == "idle_phone_call" and actor.has_method("speak_simlish"):
		actor.call("speak_simlish", "phone", 2.2)
	elif _simlish_cooldown <= 0.0 and actor.has_method("speak_simlish"):
		_simlish_cooldown = _rng.randf_range(10.0, 20.0)
		actor.call("speak_simlish", "chill" if _rng.randf() < 0.5 else "greet", 2.0)


func start_conversation(partner: Node3D, action_id: String, duration: float,
		speak_first: bool, mood: String) -> void:
	_converse_partner = partner
	_converse_timer = duration
	_pause_timer = 0.0
	_idle_action = action_id
	if speak_first:
		if actor != null and actor.has_method("speak_simlish"):
			actor.call("speak_simlish", mood, minf(duration, 2.5))
	else:
		_reply_timer = 1.15
		_reply_mood = mood


func _try_start_street_chat() -> void:
	if actor == null or not actor.is_inside_tree() or not (actor is Node3D):
		return
	var a3d := actor as Node3D
	var tree: SceneTree = a3d.get_tree()
	if tree == null:
		return
	var my_id: int = actor.get_instance_id()
	for other_var: Variant in tree.get_nodes_in_group(&"pedestrians"):
		var other := other_var as Node3D
		if other == null or other == a3d or not is_instance_valid(other):
			continue
		if my_id >= other.get_instance_id():
			continue
		if other.get("dead") == true or other.get("is_panicked") == true or other.get("is_hostile") == true:
			continue
		var ob: Variant = other.get("behavior")
		if ob is NpcBehaviorController and (ob as NpcBehaviorController).is_conversing():
			continue
		var dist_sq: float = a3d.global_position.distance_squared_to(other.global_position)
		if dist_sq > 10.24 or dist_sq < 0.36:
			continue
		var dur: float = _rng.randf_range(3.4, 5.4)
		var mood_a: String = ["greet", "chat", "laugh", "question"][_rng.randi_range(0, 3)]
		var mood_b: String = ["chat", "laugh", "surprise", "chill"][_rng.randi_range(0, 3)]
		var act_a: String = ["talk_casual", "talk_explain", "wave_hello", "talk_laugh"][_rng.randi_range(0, 3)]
		var act_b: String = ["talk_casual", "talk_laugh", "talk_explain", "talk_casual"][_rng.randi_range(0, 3)]
		start_conversation(other, act_a, dur, true, mood_a)
		if ob is NpcBehaviorController:
			(ob as NpcBehaviorController).start_conversation(a3d, act_b, dur, false, mood_b)
		return


func apply_visual(delta: float, action_id: String, anim_phase: float,
		mdl: Variant, base_pose: Dictionary) -> Dictionary:
	if action_id.is_empty():
		_action_blend = maxf(_action_blend - delta * 6.0, 0.0)
		if _action_blend <= 0.005:
			if mdl != null and mdl.has_method("clear_action_pose"):
				mdl.clear_action_pose()
			if prop_helper != null:
				prop_helper.clear_prop()
		return base_pose
	if action_id != _last_action:
		_last_action = action_id
		_action_clock = 0.0
	_action_blend = minf(_action_blend + delta * 6.5, 1.0)
	var eval: Dictionary = NpcActionLibrary.evaluate(action_id, _action_clock, anim_phase)
	if mdl != null and mdl.has_method("apply_action_pose"):
		mdl.apply_action_pose(eval, _action_blend)
	if prop_helper != null:
		prop_helper.set_prop(String(eval.get("prop", "")))
	var action_bones: Dictionary = eval.get("bones", {}) as Dictionary
	var target: Dictionary = action_bones if not bool(eval.get("upper_only", false)) else base_pose.duplicate()
	if bool(eval.get("upper_only", false)):
		for bk: Variant in action_bones.keys():
			target[bk] = action_bones[bk]
	var smooth_w: float = clampf(delta * 10.0, 0.15, 1.0)
	if not _prev_bones.is_empty() and smooth_w < 0.99:
		target = AnimProcedural.blend(_prev_bones, target, smooth_w)
	_prev_bones = target.duplicate()
	return target
