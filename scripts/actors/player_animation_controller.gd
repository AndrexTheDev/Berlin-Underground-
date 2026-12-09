class_name PlayerAnimationController
extends RefCounted
## Einziger AnimationTree im Projekt — ausschliesslich fuer den Spieler.
##
## Nutzt exakt die geteilte `"gta"`-AnimationLibrary aus `CharacterModel`
## (`humanoid_core_clips.glb`):
##   * `BlendSpace1D` fuer stufenloses Tempo-Blending (`idle -> walk -> run -> sprint`)
##   * `BlendSpace1D` fuer Geduckt-Stehen / Geduckt-Schleichen
##   * `Transition` fuer Boden / Hocken / Absprung / Flug / Landung / Fahren / Aussteigen
##   * `Blend2` + Oberkoerper-Bone-Filter fuer Waffenhaltung ueber aktiver Beinbewegung
##   * `OneShot` + Oberkoerper-Bone-Filter fuer Rueckstoss, Nahkampf & Interaktion

const UPPER_FILTER_BONES: Array[String] = [
	"Esqueleto/Skeleton3D:Coluna",
	"Esqueleto/Skeleton3D:Peito",
	"Esqueleto/Skeleton3D:Pescoco",
	"Esqueleto/Skeleton3D:Cabeca",
	"Esqueleto/Skeleton3D:Ombro_E",
	"Esqueleto/Skeleton3D:Braco_E",
	"Esqueleto/Skeleton3D:Antebraco_E",
	"Esqueleto/Skeleton3D:Mao_E",
	"Esqueleto/Skeleton3D:Ombro_D",
	"Esqueleto/Skeleton3D:Braco_D",
	"Esqueleto/Skeleton3D:Antebraco_D",
	"Esqueleto/Skeleton3D:Mao_D",
]

var model = null
var tree: AnimationTree = null
var _ready_ok: bool = false
var _speed_param: float = 0.0
var _crouch_param: float = 0.0
var _aim_blend_param: float = 0.0
var _was_on_floor: bool = true
var _jump_start_t: float = 0.0
var _land_t: float = 0.0
var _exit_car_t: float = 0.0
var _using_fallback_pose: bool = false


func setup(character_model) -> bool:
	model = character_model
	_ready_ok = false
	if model == null or not model.ist_bereit():
		return false
	var ap: AnimationPlayer = model.call("get_player") as AnimationPlayer
	var root: Node3D = model.call("get_root_node") as Node3D
	if ap == null or root == null or not ap.has_animation("gta/gta_idle"):
		return false

	var blend_tree := AnimationNodeBlendTree.new()

	# 1. Stehendes / laufendes Tempo-Blending (0.0 .. 1.5)
	var loco_bs := AnimationNodeBlendSpace1D.new()
	loco_bs.min_space = 0.0
	loco_bs.max_space = 1.5
	loco_bs.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	_add_bs_point(loco_bs, "gta/gta_idle", 0.0)
	_add_bs_point(loco_bs, "gta/gta_walk", 0.42)
	_add_bs_point(loco_bs, "gta/gta_run", 0.95)
	_add_bs_point(loco_bs, "gta/gta_sprint", 1.50)
	blend_tree.add_node(&"locomotion", loco_bs, Vector2(-560, -180))

	# 2. Geduckt stehen / schleichen (0.0 .. 1.0)
	var crouch_bs := AnimationNodeBlendSpace1D.new()
	crouch_bs.min_space = 0.0
	crouch_bs.max_space = 1.0
	crouch_bs.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	_add_bs_point(crouch_bs, "gta/gta_crouch_idle", 0.0)
	_add_bs_point(crouch_bs, "gta/gta_crouch_walk", 1.0)
	blend_tree.add_node(&"crouch_space", crouch_bs, Vector2(-560, 0))

	# 3. Einzelzustaende fuer Sprung, Auto & Ausstieg
	_add_anim_node(blend_tree, &"jump_start", "gta/gta_jump_start", Vector2(-560, 140))
	_add_anim_node(blend_tree, &"jump_air", "gta/gta_jump_air", Vector2(-560, 260))
	_add_anim_node(blend_tree, &"jump_land", "gta/gta_jump_land", Vector2(-560, 380))
	_add_anim_node(blend_tree, &"drive", "gta/gta_drive_steer", Vector2(-560, 500))
	_add_anim_node(blend_tree, &"enter_car", "gta/gta_enter_car", Vector2(-560, 620))
	_add_anim_node(blend_tree, &"exit_car", "gta/gta_exit_car", Vector2(-560, 740))

	# 4. Zustands-Umschalter mit weichem Crossfade (0.16 s)
	var mux := AnimationNodeTransition.new()
	mux.xfade_time = 0.16
	mux.input_count = 8
	var mux_names: Array[String] = [
		"locomotion", "crouch", "jump_start", "jump_air",
		"jump_land", "drive", "enter_car", "exit_car",
	]
	for i: int in mux_names.size():
		mux.set_input_name(i, mux_names[i])
	blend_tree.add_node(&"state_mux", mux, Vector2(-240, 120))
	blend_tree.connect_node(&"state_mux", 0, &"locomotion")
	blend_tree.connect_node(&"state_mux", 1, &"crouch_space")
	blend_tree.connect_node(&"state_mux", 2, &"jump_start")
	blend_tree.connect_node(&"state_mux", 3, &"jump_air")
	blend_tree.connect_node(&"state_mux", 4, &"jump_land")
	blend_tree.connect_node(&"state_mux", 5, &"drive")
	blend_tree.connect_node(&"state_mux", 6, &"enter_car")
	blend_tree.connect_node(&"state_mux", 7, &"exit_car")

	# 5. Oberkoerper-Zielpose (Pistole vs. Gewehr) ueber die laufende Basis
	_add_anim_node(blend_tree, &"aim_pistol", "gta/gta_aim_pistol", Vector2(-240, 380))
	_add_anim_node(blend_tree, &"aim_rifle", "gta/gta_aim_rifle", Vector2(-240, 500))
	var aim_mux := AnimationNodeTransition.new()
	aim_mux.xfade_time = 0.12
	aim_mux.input_count = 2
	aim_mux.set_input_name(0, "pistol")
	aim_mux.set_input_name(1, "rifle")
	blend_tree.add_node(&"aim_mux", aim_mux, Vector2(-40, 420))
	blend_tree.connect_node(&"aim_mux", 0, &"aim_pistol")
	blend_tree.connect_node(&"aim_mux", 1, &"aim_rifle")

	var aim_blend := AnimationNodeBlend2.new()
	aim_blend.filter_enabled = true
	for bp: String in UPPER_FILTER_BONES:
		aim_blend.set_filter_path(NodePath(bp), true)
	blend_tree.add_node(&"aim_blend", aim_blend, Vector2(120, 180))
	blend_tree.connect_node(&"aim_blend", 0, &"state_mux")
	blend_tree.connect_node(&"aim_blend", 1, &"aim_mux")

	# 6. Oberkoerper-OneShot (Schuss, Schlag, Interaktion)
	_add_anim_node(blend_tree, &"act_shoot", "gta/gta_shoot_recoil", Vector2(-40, 580))
	_add_anim_node(blend_tree, &"act_jab", "gta/gta_melee_jab", Vector2(-40, 680))
	_add_anim_node(blend_tree, &"act_heavy", "gta/gta_melee_heavy", Vector2(-40, 780))
	_add_anim_node(blend_tree, &"act_interact", "gta/gta_interact", Vector2(-40, 880))
	var act_mux := AnimationNodeTransition.new()
	act_mux.xfade_time = 0.04
	act_mux.input_count = 4
	act_mux.set_input_name(0, "shoot")
	act_mux.set_input_name(1, "jab")
	act_mux.set_input_name(2, "heavy")
	act_mux.set_input_name(3, "interact")
	blend_tree.add_node(&"act_mux", act_mux, Vector2(160, 620))
	blend_tree.connect_node(&"act_mux", 0, &"act_shoot")
	blend_tree.connect_node(&"act_mux", 1, &"act_jab")
	blend_tree.connect_node(&"act_mux", 2, &"act_heavy")
	blend_tree.connect_node(&"act_mux", 3, &"act_interact")

	var upper_shot := AnimationNodeOneShot.new()
	upper_shot.fadein_time = 0.04
	upper_shot.fadeout_time = 0.14
	upper_shot.autorestart = false
	upper_shot.filter_enabled = true
	for bp: String in UPPER_FILTER_BONES:
		upper_shot.set_filter_path(NodePath(bp), true)
	blend_tree.add_node(&"upper_shot", upper_shot, Vector2(360, 220))
	blend_tree.connect_node(&"upper_shot", 0, &"aim_blend")
	blend_tree.connect_node(&"upper_shot", 1, &"act_mux")
	blend_tree.connect_node(&"output", 0, &"upper_shot")

	tree = AnimationTree.new()
	tree.name = "PlayerAnimationTree"
	tree.tree_root = blend_tree
	root.add_child(tree)
	tree.root_node = tree.get_path_to(root)
	tree.anim_player = tree.get_path_to(ap)
	tree.active = true
	tree.set("parameters/state_mux/transition_request", "locomotion")
	tree.set("parameters/aim_mux/transition_request", "pistol")
	tree.set("parameters/aim_blend/blend_amount", 0.0)
	model.call("set_scale_gta_hip", true)
	_ready_ok = true
	return true


func is_ready() -> bool:
	return _ready_ok and tree != null and is_instance_valid(tree)


func notify_jump_start() -> void:
	_jump_start_t = 0.24
	_land_t = 0.0


func notify_exit_car() -> void:
	_exit_car_t = 0.52


func trigger_upper_action(action_id: String) -> bool:
	if not is_ready() or _using_fallback_pose:
		return false
	var kind: String = ""
	match action_id:
		"shoot_recoil":
			kind = "shoot"
		"melee_jab", "window_smash_elbow":
			kind = "jab"
		"melee_heavy_swing", "throw_overhand":
			kind = "heavy"
		"loot_pickup", "wave_hello", "reload_weapon", "rifle_reload":
			kind = "interact"
		_:
			return false
	tree.set("parameters/act_mux/transition_request", kind)
	tree.set("parameters/upper_shot/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true


func update(delta: float, horiz_speed: float, on_floor: bool, in_vehicle: bool,
		crouching: bool, weapon_id: String, first_person: bool,
		custom_action: String, custom_action_t: float, step_phase: float) -> void:
	if model == null or not is_ready():
		return
	var is_builtin_upper: bool = custom_action in [
		"shoot_recoil", "melee_jab", "melee_heavy_swing", "loot_pickup",
		"wave_hello", "throw_overhand", "window_smash_elbow",
		"reload_weapon", "rifle_reload",
	]
	if not custom_action.is_empty() and not is_builtin_upper:
		_using_fallback_pose = true
		if tree.active:
			tree.active = false
		model.call("set_scale_gta_hip", false)
		model.call("apply_action_pose", NpcActionLibrary.evaluate(custom_action, custom_action_t, step_phase), 1.0)
		return
	if _using_fallback_pose:
		_using_fallback_pose = false
		model.call("clear_action_pose")
		model.call("set_scale_gta_hip", true)
		tree.active = true

	if _jump_start_t > 0.0:
		_jump_start_t = maxf(_jump_start_t - delta, 0.0)
	if _land_t > 0.0:
		_land_t = maxf(_land_t - delta, 0.0)
	if _exit_car_t > 0.0:
		_exit_car_t = maxf(_exit_car_t - delta, 0.0)
	if on_floor and not _was_on_floor:
		_land_t = 0.28
	_was_on_floor = on_floor

	var k: float = 1.0 - pow(0.5, maxf(delta, 0.0) / 0.08)
	var target_loco: float = clampf(horiz_speed / 7.5, 0.0, 1.5)
	var target_crouch: float = clampf(horiz_speed / 3.4, 0.0, 1.0)
	_speed_param = lerpf(_speed_param, target_loco, k)
	_crouch_param = lerpf(_crouch_param, target_crouch, k)
	tree.set("parameters/locomotion/blend_position", _speed_param)
	tree.set("parameters/crouch_space/blend_position", _crouch_param)

	var wanted_state: String = "locomotion"
	if in_vehicle:
		wanted_state = "drive"
	elif _exit_car_t > 0.0:
		wanted_state = "exit_car"
	elif not on_floor:
		wanted_state = "jump_start" if _jump_start_t > 0.0 else "jump_air"
	elif _land_t > 0.0 and horiz_speed < 4.5:
		wanted_state = "jump_land"
	elif crouching:
		wanted_state = "crouch"
	tree.set("parameters/state_mux/transition_request", wanted_state)

	var aim_target: float = 0.0
	if not first_person and not in_vehicle:
		if weapon_id in ["pistol", "smg"]:
			tree.set("parameters/aim_mux/transition_request", "pistol")
			aim_target = 0.90 if horiz_speed < 0.8 else 0.72
		elif weapon_id in ["rifle", "shotgun", "sniper", "launcher"]:
			tree.set("parameters/aim_mux/transition_request", "rifle")
			aim_target = 0.92 if horiz_speed < 0.8 else 0.76
	_aim_blend_param = lerpf(_aim_blend_param, aim_target, k)
	tree.set("parameters/aim_blend/blend_amount", _aim_blend_param)


func apply_fallback_visual(character_model, state_id: String, horiz_speed: float,
		weapon_id: String, first_person: bool, act: String, act_t: float, step_phase: float) -> void:
	if character_model == null:
		return
	var eff_act: String = act
	if eff_act.is_empty() and not first_person:
		if weapon_id in ["pistol", "smg"]:
			eff_act = "aim_pistol_walk" if horiz_speed > 0.5 else "aim_pistol_idle"
		elif weapon_id in ["rifle", "shotgun", "sniper", "launcher"]:
			eff_act = "aim_rifle_idle"
	if not eff_act.is_empty():
		character_model.call("apply_action_pose", NpcActionLibrary.evaluate(eff_act, act_t, step_phase), 1.0)
	else:
		character_model.call("clear_action_pose")
		character_model.call("spiele_zustand", state_id)


func _add_bs_point(bs: AnimationNodeBlendSpace1D, anim_name: String, pos: float) -> void:
	var n := AnimationNodeAnimation.new()
	n.animation = StringName(anim_name)
	bs.add_blend_point(n, pos, -1, StringName(anim_name.get_file()))


func _add_anim_node(bt: AnimationNodeBlendTree, node_name: StringName,
		anim_name: String, pos: Vector2) -> void:
	var n := AnimationNodeAnimation.new()
	n.animation = StringName(anim_name)
	bt.add_node(node_name, n, pos)
