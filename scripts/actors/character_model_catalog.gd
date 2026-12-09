class_name CharacterModelCatalog
extends RefCounted
## Katalog- und shared-AnimationLibrary-Lader fuer `CharacterModel`.

const BASIS_PFAD := "res://assets/characters/scitizia/"
const CORE_CLIPS_GLB := "res://assets/models/animated/characters/humanoid_core_clips.glb"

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

static var _katalog: Array[String] = []
static var _shared_gta_library: AnimationLibrary = null
static var _shared_gta_checked: bool = false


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


static func clear_caches() -> void:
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
