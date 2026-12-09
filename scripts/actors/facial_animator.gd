class_name FacialAnimator
extends RefCounted
## Gesichtsanimations-System fuer alle 55 Scitizia-Figuren (CC0).
##
## Arbeitet dreistufig, damit JEDER NPC — auch Hintergrundfiguren ohne
## Morph-Targets — lebendig reagiert:
##   1. 3D-BlendShapes (`boca`, `sorriso`, `sobrancelha`, `franze`) fuer die 31
##      Figuren mit Morph-Targets (`bento`..`zelia`, `piloto_*`), weich
##      interpoliert statt hart geschaltet.
##   2. Pixel-genauer UV-Ausdrucks-Shader (`shaders/character_face.gdshader`)
##      mit 6 Augen-/Brauen-Zellen, 7 Mund-/Visem-Zellen, Augen-Sakkaden,
##      Treffer-Flash und progressiven Blutspritzern — fuer ALLE 55 Figuren.
##   3. Prozedurale Sprech-/Visem-Rhythmik, natuerliches Blinzeln, Kopf-/Hals-
##      Mikrobewegung (Kopf-Ruck bei Treffer, Umschauen, Sprech-Nicken).

enum Mood { NEUTRAL, HAPPY, TALK, ANGRY, FEAR, PAIN, DEAD }

enum EyeExpr { DEFAULT = 0, BLINK = 1, WINCE = 2, WORRIED = 3, ANGRY = 4, SHOCK = 5, TIRED = 6 }
enum MouthExpr {
	DEFAULT = 0,
	PARTED = 1,
	OPEN_TEETH = 2,
	SMILE_SOFT = 3,
	GRIN_WIDE = 4,
	SCREAM_O = 5,
	FROWN = 6,
	GRIN_TOOTHY = 7,
}

static var _face_shader: Shader = null

var mood: Mood = Mood.NEUTRAL
var talk_timer: float = 0.0
var pain_timer: float = 0.0
var fear_timer: float = 0.0
var happy_timer: float = 0.0
var blood_level: float = 0.0
var hit_flash: float = 0.0

var _mesh: MeshInstance3D = null
var _mat: ShaderMaterial = null
var _skeleton: Skeleton3D = null
var _cabeca_idx: int = -1
var _pescoco_idx: int = -1

var _morph_idx: Dictionary = {}  ## String -> int
var _morph_cur: Dictionary = {"boca": 0.0, "sorriso": 0.0, "sobrancelha": 0.0, "franze": 0.0}

var _blink_cooldown: float = 2.0
var _blink_t: float = 0.0
var _saccade_timer: float = 1.2
var _eye_look: Vector2 = Vector2.ZERO
var _eye_look_target: Vector2 = Vector2.ZERO
var _talk_phase: float = 0.0
var _head_recoil: Vector3 = Vector3.ZERO
var _last_eye: int = -1
var _last_mouth: int = -1
var _last_look: Vector2 = Vector2(99.0, 99.0)


static func attach(root: Node3D, seed_val: int = 0) -> FacialAnimator:
	if root == null:
		return null
	var fa := FacialAnimator.new()
	fa._init_from_root(root, seed_val)
	return fa


func _init_from_root(root: Node3D, seed_val: int) -> void:
	_mesh = root.find_child("*", true, false) as MeshInstance3D
	if _mesh == null:
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		if not meshes.is_empty():
			_mesh = meshes[0] as MeshInstance3D
	else:
		# sicherstellen, dass wir wirklich das erste MeshInstance3D greifen
		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		if not meshes.is_empty():
			_mesh = meshes[0] as MeshInstance3D

	_skeleton = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null:
		_cabeca_idx = _skeleton.find_bone("Cabeca")
		_pescoco_idx = _skeleton.find_bone("Pescoco")

	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_val)
	_blink_cooldown = rng.randf_range(1.2, 4.8)
	_talk_phase = rng.randf() * TAU
	_saccade_timer = rng.randf_range(0.6, 2.8)

	if _mesh == null or _mesh.mesh == null:
		return

	# Morph-Targets ermitteln (boca, sorriso, sobrancelha, franze)
	for key: String in ["boca", "sorriso", "sobrancelha", "franze"]:
		var idx: int = _mesh.find_blend_shape_by_name(key)
		if idx >= 0:
			_morph_idx[key] = idx

	# Originaltextur uebernehmen und auf unseren Gesichts-/Haut-Shader heben
	var tex: Texture2D = _extract_albedo_texture(_mesh)
	if tex != null:
		if _face_shader == null:
			_face_shader = load("res://shaders/character_face.gdshader") as Shader
		if _face_shader != null:
			var sm := ShaderMaterial.new()
			sm.shader = _face_shader
			sm.set_shader_parameter(&"albedo_tex", tex)
			sm.set_shader_parameter(&"blood_seed", rng.randf_range(0.5, 95.0))
			var mesh_copy: Mesh = _mesh.mesh.duplicate(false)
			mesh_copy.surface_set_material(0, sm)
			_mesh.mesh = mesh_copy
			_mat = sm


func _extract_albedo_texture(mi: MeshInstance3D) -> Texture2D:
	if mi.material_override is StandardMaterial3D:
		var t: Texture2D = (mi.material_override as StandardMaterial3D).albedo_texture
		if t != null:
			return t
	if mi.mesh != null and mi.mesh.get_surface_count() > 0:
		var smat: Material = mi.get_active_material(0)
		if smat is StandardMaterial3D:
			return (smat as StandardMaterial3D).albedo_texture
		if smat is ShaderMaterial:
			var v: Variant = (smat as ShaderMaterial).get_shader_parameter(&"albedo_tex")
			if v is Texture2D:
				return v as Texture2D
	return null


func has_blend_shapes() -> bool:
	return not _morph_idx.is_empty()


func blend_shape_value(name_key: String) -> float:
	if _mesh == null or not is_instance_valid(_mesh):
		return 0.0
	var idx: int = int(_morph_idx.get(name_key, -1))
	if idx < 0:
		return 0.0
	return _mesh.get_blend_shape_value(idx)


func trigger_pain(duration: float = 0.65, recoil_dir: Vector3 = Vector3.BACK) -> void:
	pain_timer = maxf(pain_timer, duration)
	hit_flash = 1.0
	blood_level = clampf(blood_level + 0.24, 0.0, 1.0)
	_head_recoil = Vector3(
		clampf(-recoil_dir.z * 0.45, -0.5, 0.5),
		clampf(recoil_dir.x * 0.35, -0.45, 0.45),
		clampf(randf_range(-0.22, 0.22), -0.3, 0.3)
	)


func trigger_talk(duration: float = 1.6) -> void:
	talk_timer = maxf(talk_timer, duration)


func trigger_fear(duration: float = 2.4) -> void:
	fear_timer = maxf(fear_timer, duration)


func trigger_happy(duration: float = 2.0) -> void:
	happy_timer = maxf(happy_timer, duration)


func add_blood(amount: float) -> void:
	blood_level = clampf(blood_level + amount, 0.0, 1.0)
	if _mat != null:
		_mat.set_shader_parameter(&"skin_blood", blood_level)


func set_dead(is_dead: bool) -> void:
	if is_dead:
		mood = Mood.DEAD
		blood_level = clampf(maxf(blood_level, 0.42), 0.0, 1.0)
	elif mood == Mood.DEAD:
		mood = Mood.NEUTRAL


func reset() -> void:
	mood = Mood.NEUTRAL
	pain_timer = 0.0
	fear_timer = 0.0
	talk_timer = 0.0
	happy_timer = 0.0
	blood_level = 0.0
	hit_flash = 0.0
	_head_recoil = Vector3.ZERO
	_last_eye = -1
	_last_mouth = -1
	if _mat != null:
		_mat.set_shader_parameter(&"skin_blood", 0.0)
		_mat.set_shader_parameter(&"hit_flash", 0.0)


func update(delta: float, actor_state: String = "idle", is_dead: bool = false,
		look_target_offset: Vector2 = Vector2.ZERO) -> void:
	if _mesh == null or not is_instance_valid(_mesh):
		return
	if is_dead:
		mood = Mood.DEAD
	else:
		pain_timer = maxf(pain_timer - delta, 0.0)
		fear_timer = maxf(fear_timer - delta, 0.0)
		talk_timer = maxf(talk_timer - delta, 0.0)
		happy_timer = maxf(happy_timer - delta, 0.0)
		if pain_timer > 0.0:
			mood = Mood.PAIN
		elif fear_timer > 0.0:
			mood = Mood.FEAR
		elif actor_state in ["shoot", "melee", "push", "work"]:
			mood = Mood.ANGRY
		elif happy_timer > 0.0 or actor_state in ["cheer", "celebrate", "wave"]:
			mood = Mood.HAPPY
		elif talk_timer > 0.0:
			mood = Mood.TALK
		else:
			mood = Mood.NEUTRAL

	hit_flash = maxf(hit_flash - delta * 6.5, 0.0)
	_head_recoil = _head_recoil.lerp(Vector3.ZERO, minf(delta * 9.0, 1.0))

	# Natuerliches Blinzeln (ausser im Tod oder beim Schmerz-Zukneifen)
	if mood == Mood.DEAD or mood == Mood.PAIN:
		_blink_t = 0.0
	else:
		if _blink_t > 0.0:
			_blink_t = maxf(_blink_t - delta, 0.0)
		else:
			_blink_cooldown -= delta
			if _blink_cooldown <= 0.0:
				_blink_t = 0.14
				_blink_cooldown = randf_range(2.3, 5.4)

	# Augen-Sakkaden: zufaelliges kurzes Blickwandern oder Blick aufs Ziel
	_saccade_timer -= delta
	if look_target_offset.length_squared() > 0.02:
		_eye_look_target = Vector2(
			clampf(look_target_offset.x, -1.0, 1.0),
			clampf(look_target_offset.y, -1.0, 1.0)
		)
	elif _saccade_timer <= 0.0:
		_saccade_timer = randf_range(1.3, 3.8)
		_eye_look_target = Vector2(randf_range(-0.85, 0.85), randf_range(-0.35, 0.35))
	_eye_look = _eye_look.lerp(_eye_look_target, minf(delta * 14.0, 1.0))

	# Zielwerte fuer Morphs + Shader-Ausdruecke bestimmen
	var target_boca: float = 0.0
	var target_sorriso: float = 0.0
	var target_sobrancelha: float = 0.0
	var target_franze: float = 0.0
	var eye_idx: int = EyeExpr.DEFAULT
	var mouth_idx: int = MouthExpr.DEFAULT

	match mood:
		Mood.DEAD:
			eye_idx = EyeExpr.TIRED
			mouth_idx = MouthExpr.PARTED if blood_level > 0.6 else MouthExpr.FROWN
			target_boca = 0.32
			target_franze = 0.45
		Mood.PAIN:
			eye_idx = EyeExpr.WINCE
			mouth_idx = MouthExpr.OPEN_TEETH
			target_boca = 0.95
			target_franze = 0.90
		Mood.FEAR:
			eye_idx = EyeExpr.SHOCK
			mouth_idx = MouthExpr.SCREAM_O
			target_boca = 0.80
			target_sobrancelha = 0.95
		Mood.ANGRY:
			eye_idx = EyeExpr.ANGRY
			mouth_idx = MouthExpr.FROWN if actor_state == "shoot" else MouthExpr.PARTED
			target_franze = 0.88
			target_boca = 0.22
		Mood.HAPPY:
			eye_idx = EyeExpr.DEFAULT
			mouth_idx = MouthExpr.GRIN_TOOTHY if actor_state == "celebrate" else MouthExpr.GRIN_WIDE
			target_sorriso = 0.95
			target_sobrancelha = 0.45
		Mood.TALK:
			_talk_phase += delta * 9.5
			var env: float = clampf(0.5 + 0.35 * sin(_talk_phase) + 0.22 * sin(_talk_phase * 2.13 + 0.7), 0.0, 1.0)
			target_boca = env * 0.85
			target_sobrancelha = maxf(0.0, sin(_talk_phase * 0.43)) * 0.45
			target_sorriso = 0.25
			eye_idx = EyeExpr.DEFAULT
			if env < 0.22:
				mouth_idx = MouthExpr.DEFAULT
			elif env < 0.48:
				mouth_idx = MouthExpr.PARTED
			elif env < 0.75:
				mouth_idx = MouthExpr.OPEN_TEETH
			else:
				mouth_idx = MouthExpr.SCREAM_O
		_:
			# Neutral: lebendiges Mikro-Atmen der Lippen/Brauen + Blinzeln
			_talk_phase += delta * 1.4
			target_sorriso = 0.08 + maxf(0.0, sin(_talk_phase)) * 0.08
			eye_idx = EyeExpr.DEFAULT
			mouth_idx = MouthExpr.DEFAULT

	if _blink_t > 0.0:
		eye_idx = EyeExpr.BLINK

	# BlendShapes weich interpolieren (nur dort, wo vorhanden)
	var blend_speed: float = minf(delta * (18.0 if mood == Mood.PAIN else 10.0), 1.0)
	_set_morph("boca", lerpf(float(_morph_cur["boca"]), target_boca, blend_speed))
	_set_morph("sorriso", lerpf(float(_morph_cur["sorriso"]), target_sorriso, blend_speed))
	_set_morph("sobrancelha", lerpf(float(_morph_cur["sobrancelha"]), target_sobrancelha, blend_speed))
	_set_morph("franze", lerpf(float(_morph_cur["franze"]), target_franze, blend_speed))

	# Shader-Parameter aktualisieren (nur bei Aenderung schreiben -> wenig RS-Traffic)
	if _mat != null:
		if eye_idx != _last_eye:
			_mat.set_shader_parameter(&"eye_expr", eye_idx)
			_last_eye = eye_idx
		if mouth_idx != _last_mouth:
			_mat.set_shader_parameter(&"mouth_expr", mouth_idx)
			_last_mouth = mouth_idx
		if _eye_look.distance_squared_to(_last_look) > 0.0004:
			_mat.set_shader_parameter(&"eye_look", _eye_look)
			_last_look = _eye_look
		_mat.set_shader_parameter(&"skin_blood", blood_level)
		_mat.set_shader_parameter(&"hit_flash", hit_flash)


func head_recoil_euler() -> Vector3:
	return _head_recoil


func current_eye_expr() -> int:
	return _last_eye


func current_mouth_expr() -> int:
	return _last_mouth


func _set_morph(key: String, value: float) -> void:
	_morph_cur[key] = value
	var idx: int = int(_morph_idx.get(key, -1))
	if idx >= 0 and _mesh != null and is_instance_valid(_mesh):
		_mesh.set_blend_shape_value(idx, value)
