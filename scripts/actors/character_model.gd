class_name CharacterModel
extends RefCounted
## Echtes Charakter-Modell am Spielskelett mit Gesichtsanimation & Gore-Anbindung.
##
## Quelle der Modelle: **Scitizia: people**, 55 Figuren, CC0-1.0
## (`assets/characters/scitizia/LICENSE-CC0.txt`).
##   * 19 Knochen, dieselbe Hierarchie in allen Dateien
##   * 10 Clips: parado, andar, correr, empurrar, comemorar, acenar, pular,
##     sentar, torcer, apontar
##   * 31 Figuren mit 4 Morph-Targets (boca, sorriso, sobrancelha, franze)
##   * Alle 55 Figuren mit 6 Augen-/Brauen- und 7 Mund-Ausdruckszellen im Atlas

## Scitizia-Knochenname -> Spielknochen (`HumanoidActor.BONE_*`).
const KNOCHEN_MAP := {
	"Quadril": &"pelvis",
	"Coluna": &"spine",
	"Peito": &"chest",
	"Pescoco": &"neck",
	"Cabeca": &"head",
	"Braco_E": &"upperarm_l",
	"Antebraco_E": &"forearm_l",
	"Mao_E": &"forearm_l",
	"Braco_D": &"upperarm_r",
	"Antebraco_D": &"forearm_r",
	"Mao_D": &"forearm_r",
	"Coxa_E": &"thigh_l",
	"Canela_E": &"shin_l",
	"Pe_E": &"foot_l",
	"Coxa_D": &"thigh_r",
	"Canela_D": &"shin_r",
	"Pe_D": &"foot_r",
}

## Spielknochen -> abzutrennende Modellknochen inkl. Kinder.
const DISMEMBER_MODELL_KNOCHEN := {
	&"head": ["Cabeca"],
	&"forearm_l": ["Antebraco_E", "Mao_E"],
	&"upperarm_l": ["Braco_E", "Antebraco_E", "Mao_E"],
	&"forearm_r": ["Antebraco_D", "Mao_D"],
	&"upperarm_r": ["Braco_D", "Antebraco_D", "Mao_D"],
	&"shin_l": ["Canela_E", "Pe_E"],
	&"thigh_l": ["Coxa_E", "Canela_E", "Pe_E"],
	&"shin_r": ["Canela_D", "Pe_D"],
	&"thigh_r": ["Coxa_D", "Canela_D", "Pe_D"],
}

## Spiel-Zustand -> Clip im Modell.
const ZUSTAND_CLIP := {
	"idle": "parado",
	"walk": "andar",
	"run": "correr",
	"sprint": "correr",
	"crouch": "andar",
	"crouch_idle": "sentar",
	"crouch_walk": "andar",
	"dodge": "pular",
	"slide": "sentar",
	"climb": "andar",
	"carry": "andar",
	"reload": "empurrar",
	"melee_combo": "apontar",
	"block": "empurrar",
	"swim_idle": "parado",
	"drunk_idle": "parado",
	"drunk_walk": "andar",
	"air": "pular",
	"land": "pular",
	"push": "empurrar",
	"cheer": "comemorar",
	"wave": "acenar",
	"jump": "pular",
	"sit": "sentar",
	"point": "apontar",
	"hit": "parado",
	"death": "parado",
	"get_up": "parado",
	"melee": "apontar",
	"shoot": "apontar",
	"drive": "sentar",
	"swim": "correr",
	"work": "empurrar",
	"celebrate": "torcer",
}

const BEWUSST_OHNE_CLIP: Array[String] = []
const BASIS_PFAD := "res://assets/characters/scitizia/"
const CORE_CLIPS_GLB := "res://assets/models/animated/characters/humanoid_core_clips.glb"
const GTA_REF_HIP_Y: float = 0.896877

## Bevorzugte geteilte GTA-5-Clips fuer den jeweiligen Zustand (in `&"gta"`).
const GTA_ZUSTAND_CLIP := {
	"idle": "gta/gta_idle",
	"walk": "gta/gta_walk",
	"run": "gta/gta_run",
	"sprint": "gta/gta_sprint",
	"crouch": "gta/gta_crouch_idle",
	"crouch_idle": "gta/gta_crouch_idle",
	"crouch_walk": "gta/gta_crouch_walk",
	"air": "gta/gta_jump_air",
	"jump": "gta/gta_jump_start",
	"land": "gta/gta_jump_land",
	"drive": "gta/gta_drive_steer",
	"enter_car": "gta/gta_enter_car",
	"exit_car": "gta/gta_exit_car",
	"melee": "gta/gta_melee_jab",
	"melee_combo": "gta/gta_melee_heavy",
	"shoot": "gta/gta_shoot_recoil",
	"work": "gta/gta_interact",
	"reload": "gta/gta_interact",
	"point": "gta/gta_aim_pistol",
}

const GTA_LOOP_CLIPS := {
	"gta_idle": true,
	"gta_walk": true,
	"gta_run": true,
	"gta_sprint": true,
	"gta_crouch_idle": true,
	"gta_crouch_walk": true,
	"gta_jump_air": true,
	"gta_drive_steer": true,
	"gta_aim_pistol": true,
	"gta_aim_rifle": true,
}

static var _szene_cache: Dictionary = {}
static var _katalog: Array[String] = []
static var _shared_gta_library: AnimationLibrary = null
static var _shared_gta_checked: bool = false


const SPIEL_TO_MODELL := {
	&"pelvis": "Quadril",
	&"spine": "Coluna",
	&"chest": "Peito",
	&"neck": "Pescoco",
	&"head": "Cabeca",
	&"upperarm_l": "Braco_E",
	&"forearm_l": "Antebraco_E",
	&"hand_l": "Mao_E",
	&"upperarm_r": "Braco_D",
	&"forearm_r": "Antebraco_D",
	&"hand_r": "Mao_D",
	&"thigh_l": "Coxa_E",
	&"shin_l": "Canela_E",
	&"foot_l": "Pe_E",
	&"thigh_r": "Coxa_D",
	&"shin_r": "Canela_D",
	&"foot_r": "Pe_D",
}

const UPPER_BONE_KEYS := {
	"Coluna": true, "Peito": true, "Pescoco": true, "Cabeca": true,
	"Ombro_E": true, "Braco_E": true, "Antebraco_E": true, "Mao_E": true,
	"Ombro_D": true, "Braco_D": true, "Antebraco_D": true, "Mao_D": true,
}

## Modifier nach AnimationPlayer & Knochen-Sync: haelt abgetrennte Glieder
## ausgeblendet, ueberlagert Kopf-Mikrogestik und rechnet GTA-5-Aktionsposen
## sauber in den jeweiligen Knochenraum jedes Scitizia-Rigs um.
class ScitiziaBoneModifier extends SkeletonModifier3D:
	var hidden_indices: PackedInt32Array = PackedInt32Array()
	var cabeca_idx: int = -1
	var quadril_idx: int = -1
	var rest_hip_y: float = GTA_REF_HIP_Y
	var scale_gta_hip: bool = false
	var player_ref: AnimationPlayer = null
	var head_offset_euler: Vector3 = Vector3.ZERO
	var action_offsets: Dictionary = {}   ## modell_bone_name -> Vector3 char-space Euler
	var action_blend: float = 0.0
	var hip_offset_y: float = 0.0
	var upper_only: bool = false
	var _bone_idx_cache: Dictionary = {}

	func _process_modification_with_delta(_delta: float) -> void:
		_apply_modifications()

	func _process_modification() -> void:
		_apply_modifications()

	func _apply_modifications() -> void:
		var sk: Skeleton3D = get_skeleton()
		if sk == null:
			return
		for idx: int in hidden_indices:
			if idx >= 0 and idx < sk.get_bone_count():
				sk.set_bone_pose_scale(idx, Vector3(0.0001, 0.0001, 0.0001))
		if quadril_idx >= 0 and action_blend <= 0.002:
			var uses_gta: bool = scale_gta_hip
			if not uses_gta and player_ref != null and is_instance_valid(player_ref):
				uses_gta = player_ref.current_animation.begins_with("gta/")
			if uses_gta and absf(rest_hip_y - GTA_REF_HIP_Y) > 0.001:
				var qpos: Vector3 = sk.get_bone_pose_position(quadril_idx)
				var delta_y: float = qpos.y - GTA_REF_HIP_Y
				qpos.y = rest_hip_y + delta_y * (rest_hip_y / GTA_REF_HIP_Y)
				sk.set_bone_pose_position(quadril_idx, qpos)
		if action_blend > 0.002 and (not action_offsets.is_empty() or absf(hip_offset_y) > 0.002):
			if absf(hip_offset_y) > 0.002 and quadril_idx >= 0:
				var qpos: Vector3 = sk.get_bone_pose_position(quadril_idx)
				qpos.y = rest_hip_y + hip_offset_y * action_blend
				sk.set_bone_pose_position(quadril_idx, qpos)
			const ORDER: Array[String] = [
				"Quadril", "Coluna", "Peito", "Pescoco", "Cabeca",
				"Braco_E", "Antebraco_E", "Mao_E",
				"Braco_D", "Antebraco_D", "Mao_D",
				"Coxa_E", "Canela_E", "Pe_E",
				"Coxa_D", "Canela_D", "Pe_D",
			]
			for mname: String in ORDER:
				if not action_offsets.has(mname):
					continue
				if upper_only and not UPPER_BONE_KEYS.has(mname):
					continue
				if not _bone_idx_cache.has(mname):
					_bone_idx_cache[mname] = sk.find_bone(mname)
				var bidx: int = int(_bone_idx_cache[mname])
				if bidx < 0:
					continue
				var euler: Vector3 = (action_offsets[mname] as Vector3) * action_blend
				if euler.length_squared() < 0.00001:
					continue
				var g_basis: Basis = sk.get_bone_global_pose(bidx).basis
				var local_rot := Basis(Quaternion.from_euler(euler))
				var delta_basis: Basis = g_basis.inverse() * local_rot * g_basis
				var cur_rot: Quaternion = sk.get_bone_pose_rotation(bidx)
				sk.set_bone_pose_rotation(bidx, (cur_rot * Quaternion(delta_basis)).normalized())
		if cabeca_idx >= 0 and head_offset_euler.length_squared() > 0.00001:
			var cur: Quaternion = sk.get_bone_pose_rotation(cabeca_idx)
			sk.set_bone_pose_rotation(cabeca_idx, cur * Quaternion.from_euler(head_offset_euler))


static func shared_gta_library() -> AnimationLibrary:
	if _shared_gta_checked:
		return _shared_gta_library
	_shared_gta_checked = true
	if not ResourceLoader.exists(CORE_CLIPS_GLB):
		return null
	var ps: PackedScene = load(CORE_CLIPS_GLB) as PackedScene
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return null
	var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation_library(&""):
		var src_lib: AnimationLibrary = ap.get_animation_library(&"")
		var lib := AnimationLibrary.new()
		for anim_name: StringName in src_lib.get_animation_list():
			var anim: Animation = src_lib.get_animation(anim_name)
			if anim != null:
				var anim_copy: Animation = anim.duplicate() as Animation
				anim_copy.loop_mode = Animation.LOOP_LINEAR if GTA_LOOP_CLIPS.has(String(anim_name)) else Animation.LOOP_NONE
				lib.add_animation(anim_name, anim_copy)
		_shared_gta_library = lib
	inst.free()
	return _shared_gta_library


static func clear_shared_caches() -> void:
	_szene_cache.clear()
	_shared_gta_library = null
	_shared_gta_checked = false


static func figuren() -> Array[String]:
	if not _katalog.is_empty():
		return _katalog
	var d: DirAccess = DirAccess.open(BASIS_PFAD)
	if d == null:
		return _katalog
	for f in d.get_files():
		if f.ends_with(".glb"):
			_katalog.append(f.get_basename())
	_katalog.sort()
	return _katalog


static func figur_fuer_seed(seed_wert: int) -> String:
	var alle: Array[String] = figuren()
	if alle.is_empty():
		return ""
	return alle[absi(seed_wert) % alle.size()]


## Baut das Modell fuer einen Spielknochen-Traeger (oder direkt an `parent`,
## wenn `skelett == null`, z. B. beim Spieler-Sichtmodell).
static func instance(parent: Node3D, figur_id: String,
		skelett: Skeleton3D) -> CharacterModel:
	if figur_id.is_empty() or parent == null:
		return null
	var ps: PackedScene = _szene_cache.get(figur_id) as PackedScene
	if ps == null:
		ps = load(BASIS_PFAD + figur_id + ".glb") as PackedScene
		if ps == null:
			return null
		_szene_cache[figur_id] = ps
	var root: Node3D = ps.instantiate() as Node3D
	if root == null:
		return null
	var m: CharacterModel = (load("res://scripts/actors/character_model.gd") as GDScript).new()
	m.figur_id = figur_id
	m._root = root
	m._spiel_skelett = skelett
	m._anhaengen(parent)
	return m


var figur_id: String = ""
var face: FacialAnimator = null
var _root: Node3D = null
var _spiel_skelett: Skeleton3D = null
var _modell_skelett: Skeleton3D = null
var _player: AnimationPlayer = null
var _aktueller_clip: String = ""
var _anhaenge: Array[BoneAttachment3D] = []
var _modifier: ScitiziaBoneModifier = null
var _verdeckte_knochen: Dictionary = {}  ## String -> true
var _lod_paused: bool = false
var _bank_roll: float = 0.0


func _anhaengen(parent: Node3D) -> void:
	_modell_skelett = _root.find_child("Skeleton3D", true, false) as Skeleton3D
	_player = _root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player != null:
		var gta_lib: AnimationLibrary = shared_gta_library()
		if gta_lib != null and not _player.has_animation_library(&"gta"):
			_player.add_animation_library(&"gta", gta_lib)
	var attached_via_bone: bool = false
	if _modell_skelett != null and _spiel_skelett != null:
		var idx: int = _spiel_skelett.find_bone("pelvis")
		if idx >= 0:
			var att := BoneAttachment3D.new()
			att.name = "ModellAnker"
			att.bone_name = "pelvis"
			_spiel_skelett.add_child(att)
			att.add_child(_root)
			_anhaenge.append(att)
			attached_via_bone = true
	if not attached_via_bone:
		parent.add_child(_root)
	if _spiel_skelett != null:
		for mi: MeshInstance3D in _root.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 135.0
			mi.visibility_range_end_margin = 10.0

	if _modell_skelett != null:
		_modifier = ScitiziaBoneModifier.new()
		_modifier.name = "ScitiziaBoneModifier"
		_modifier.cabeca_idx = _modell_skelett.find_bone("Cabeca")
		_modifier.quadril_idx = _modell_skelett.find_bone("Quadril")
		if _modifier.quadril_idx >= 0:
			_modifier.rest_hip_y = _modell_skelett.get_bone_rest(_modifier.quadril_idx).origin.y
		_modifier.player_ref = _player
		_modell_skelett.add_child(_modifier)

	face = FacialAnimator.attach(_root, hash(figur_id))


func verberge_glied(spiel_bone: StringName) -> void:
	if _modell_skelett == null or _modifier == null:
		return
	var names: Array = DISMEMBER_MODELL_KNOCHEN.get(spiel_bone, [])
	if names.is_empty():
		return
	var changed: bool = false
	for bn: String in names:
		if not _verdeckte_knochen.has(bn):
			_verdeckte_knochen[bn] = true
			var idx: int = _modell_skelett.find_bone(bn)
			if idx >= 0:
				_modell_skelett.set_bone_pose_scale(idx, Vector3(0.0001, 0.0001, 0.0001))
			changed = true
	if changed:
		var packed := PackedInt32Array()
		for bn_key: String in _verdeckte_knochen.keys():
			var idx: int = _modell_skelett.find_bone(bn_key)
			if idx >= 0:
				packed.append(idx)
		_modifier.hidden_indices = packed


func zeige_alle_glieder() -> void:
	_verdeckte_knochen.clear()
	if _modifier != null:
		_modifier.hidden_indices = PackedInt32Array()
	if _modell_skelett != null:
		for i in _modell_skelett.get_bone_count():
			_modell_skelett.set_bone_pose_scale(i, Vector3.ONE)


func stoppe_clip() -> void:
	if _player != null and _player.is_playing():
		_player.stop()
	_aktueller_clip = ""


func knochen_uebernehmen() -> void:
	if _modell_skelett == null or _spiel_skelett == null:
		return
	for modell_name: String in KNOCHEN_MAP:
		if _verdeckte_knochen.has(modell_name):
			continue
		var spiel_bone: StringName = KNOCHEN_MAP[modell_name]
		var mi: int = _modell_skelett.find_bone(modell_name)
		var si: int = _spiel_skelett.find_bone(String(spiel_bone))
		if mi < 0 or si < 0:
			continue
		var global_pose: Transform3D = _spiel_skelett.get_bone_global_pose(si)
		_modell_skelett.set_bone_global_pose(mi, global_pose)


func braucht_knochen_sync() -> bool:
	if _lod_paused or _modell_skelett == null or _spiel_skelett == null:
		return false
	return _player == null or not _player.is_playing()


func set_lod_paused(paused: bool) -> void:
	if _lod_paused == paused:
		return
	_lod_paused = paused
	if _player != null and is_instance_valid(_player):
		if paused:
			_player.pause()
		elif not _aktueller_clip.is_empty():
			_player.play(_aktueller_clip, 0.08)
	if _modifier != null and is_instance_valid(_modifier):
		_modifier.active = not paused


func is_lod_paused() -> bool:
	return _lod_paused


func set_curve_bank(roll_rad: float) -> void:
	if _root == null or not is_instance_valid(_root):
		return
	_bank_roll = lerpf(_bank_roll, clampf(roll_rad, -0.14, 0.14), 0.22)
	_root.rotation.z = _bank_roll


func randomize_clip_phase(seed_val: int) -> void:
	if _player == null or _aktueller_clip.is_empty():
		return
	if not _player.has_animation(_aktueller_clip):
		return
	var anim: Animation = _player.get_animation(_aktueller_clip)
	if anim != null and anim.length > 0.05:
		var offset: float = fmod(absf(float(seed_val)) * 0.173, anim.length)
		_player.seek(offset, true)


func update_face(delta: float, actor_state: String = "idle", is_dead: bool = false,
		look_offset: Vector2 = Vector2.ZERO) -> void:
	if _lod_paused or face == null:
		return
	face.update(delta, actor_state, is_dead, look_offset)
	if _modifier != null:
		var euler: Vector3 = face.head_recoil_euler()
		if not is_dead and face.mood == FacialAnimator.Mood.TALK:
			euler.x += sin(Time.get_ticks_msec() * 0.011) * 0.06
		_modifier.head_offset_euler = euler


func spiele_zustand(zustand: String, blend_sec: float = 0.18, speed_scale: float = 1.0) -> bool:
	if _player == null or _lod_paused:
		return false
	var gta_clip: String = String(GTA_ZUSTAND_CLIP.get(zustand, ""))
	if not gta_clip.is_empty() and _player.has_animation(gta_clip):
		return spiele_clip(gta_clip, blend_sec, speed_scale)
	var clip: String = String(ZUSTAND_CLIP.get(zustand, ""))
	if clip.is_empty():
		return false
	return spiele_clip(clip, blend_sec, speed_scale)


func spiele_clip(clip: String, blend_sec: float = 0.18, speed_scale: float = 1.0) -> bool:
	if _player == null or _lod_paused or not _player.has_animation(clip):
		return false
	if clip == _aktueller_clip and _player.is_playing():
		_player.speed_scale = speed_scale
		return true
	var first_start: bool = _aktueller_clip.is_empty()
	_player.play(clip, maxf(blend_sec, 0.0), speed_scale)
	_aktueller_clip = clip
	if first_start:
		randomize_clip_phase(hash(figur_id) + get_instance_id())
	return true


func set_scale_gta_hip(enabled: bool) -> void:
	if _modifier != null:
		_modifier.scale_gta_hip = enabled


func get_player() -> AnimationPlayer:
	return _player


func get_root_node() -> Node3D:
	return _root


func gta_clips() -> Array[String]:
	var out: Array[String] = []
	if _player == null or not _player.has_animation_library(&"gta"):
		return out
	var lib: AnimationLibrary = _player.get_animation_library(&"gta")
	if lib == null:
		return out
	for n in lib.get_animation_list():
		out.append(String(n))
	return out


func apply_action_pose(eval: Dictionary, blend: float = 1.0) -> void:
	if eval.is_empty():
		clear_action_pose()
		return
	var base_clip: String = String(eval.get("base_clip", "parado"))
	if base_clip == "parado" and _player != null and _player.has_animation("gta/gta_idle"):
		base_clip = "gta/gta_idle"
	elif base_clip == "andar" and _player != null and _player.has_animation("gta/gta_walk"):
		base_clip = "gta/gta_walk"
	elif base_clip == "correr" and _player != null and _player.has_animation("gta/gta_run"):
		base_clip = "gta/gta_run"
	elif base_clip == "sentar" and _player != null and _player.has_animation("gta/gta_crouch_idle"):
		base_clip = "gta/gta_crouch_idle"
	if not base_clip.is_empty():
		spiele_clip(base_clip, 0.14)
	if _modifier == null:
		return
	var bones: Dictionary = eval.get("bones", {}) as Dictionary
	var mapped: Dictionary = {}
	for k: Variant in bones.keys():
		var mname: String = String(SPIEL_TO_MODELL.get(StringName(k), ""))
		if not mname.is_empty():
			mapped[mname] = bones[k]
	_modifier.action_offsets = mapped
	_modifier.action_blend = clampf(blend, 0.0, 1.0)
	_modifier.hip_offset_y = float(eval.get("hip_offset_y", 0.0))
	_modifier.upper_only = bool(eval.get("upper_only", false))
	if _modell_skelett != null and _modell_skelett.get_bone_count() > 0:
		_modell_skelett.set_bone_pose_rotation(0, _modell_skelett.get_bone_pose_rotation(0))


func clear_action_pose() -> void:
	if _modifier == null:
		return
	_modifier.action_offsets.clear()
	_modifier.action_blend = 0.0
	_modifier.hip_offset_y = 0.0
	_modifier.upper_only = false
	if _modell_skelett != null and _modell_skelett.get_bone_count() > 0:
		_modell_skelett.set_bone_pose_rotation(0, _modell_skelett.get_bone_pose_rotation(0))


func get_modell_skeleton() -> Skeleton3D:
	return _modell_skelett


func clips() -> Array[String]:
	var out: Array[String] = []
	if _player == null:
		return out
	if _player.has_animation_library(&""):
		var lib: AnimationLibrary = _player.get_animation_library(&"")
		if lib != null:
			for n in lib.get_animation_list():
				out.append(String(n))
			return out
	for n in _player.get_animation_list():
		out.append(String(n))
	return out


func freigeben() -> void:
	var had_attachments: bool = not _anhaenge.is_empty()
	for a: BoneAttachment3D in _anhaenge:
		if is_instance_valid(a):
			a.queue_free()
	_anhaenge.clear()
	if not had_attachments and _root != null and is_instance_valid(_root) and _root.get_parent() != null:
		_root.queue_free()
	_root = null
	_player = null
	_modell_skelett = null
	_spiel_skelett = null
	_modifier = null
	face = null
	_verdeckte_knochen.clear()


func ist_bereit() -> bool:
	return _root != null and is_instance_valid(_root)


func hat_skelett() -> bool:
	return _modell_skelett != null
