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
	"crouch_walk": "andar",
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

static var _szene_cache: Dictionary = {}
static var _katalog: Array[String] = []


## Modifier nach AnimationPlayer & Knochen-Sync: haelt abgetrennte Glieder
## ausgeblendet und ueberlagert Kopf-Mikrogestik / Treffer-Ruck.
class ScitiziaBoneModifier extends SkeletonModifier3D:
	var hidden_indices: PackedInt32Array = PackedInt32Array()
	var cabeca_idx: int = -1
	var head_offset_euler: Vector3 = Vector3.ZERO

	func _process_modification() -> void:
		var sk: Skeleton3D = get_skeleton()
		if sk == null:
			return
		for idx: int in hidden_indices:
			if idx >= 0 and idx < sk.get_bone_count():
				sk.set_bone_pose_scale(idx, Vector3(0.0001, 0.0001, 0.0001))
		if cabeca_idx >= 0 and head_offset_euler.length_squared() > 0.00001:
			var cur: Quaternion = sk.get_bone_pose_rotation(cabeca_idx)
			sk.set_bone_pose_rotation(cabeca_idx, cur * Quaternion.from_euler(head_offset_euler))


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


func _anhaengen(parent: Node3D) -> void:
	_modell_skelett = _root.find_child("Skeleton3D", true, false) as Skeleton3D
	_player = _root.find_child("AnimationPlayer", true, false) as AnimationPlayer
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

	if _modell_skelett != null:
		_modifier = ScitiziaBoneModifier.new()
		_modifier.name = "ScitiziaBoneModifier"
		_modifier.cabeca_idx = _modell_skelett.find_bone("Cabeca")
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
	if _modell_skelett == null or _spiel_skelett == null:
		return false
	return _player == null or not _player.is_playing()


func update_face(delta: float, actor_state: String = "idle", is_dead: bool = false,
		look_offset: Vector2 = Vector2.ZERO) -> void:
	if face == null:
		return
	face.update(delta, actor_state, is_dead, look_offset)
	if _modifier != null:
		var euler: Vector3 = face.head_recoil_euler()
		if not is_dead and face.mood == FacialAnimator.Mood.TALK:
			euler.x += sin(Time.get_ticks_msec() * 0.011) * 0.06
		_modifier.head_offset_euler = euler


func spiele_zustand(zustand: String) -> bool:
	if _player == null:
		return false
	var clip: String = String(ZUSTAND_CLIP.get(zustand, ""))
	if clip.is_empty():
		return false
	if clip == _aktueller_clip and _player.is_playing():
		return true
	if not _player.has_animation(clip):
		return false
	_player.play(clip)
	_aktueller_clip = clip
	return true


func spiele_clip(clip: String) -> bool:
	if _player == null or not _player.has_animation(clip):
		return false
	_player.play(clip)
	_aktueller_clip = clip
	return true


func clips() -> Array[String]:
	var out: Array[String] = []
	if _player == null:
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
