class_name HumanoidActor
extends CharacterBody3D
## Humanoid-NPC mit Ragdoll, Health, Scitizia-Gesichtsanimation und Dismemberment.

const CHARACTER_MODEL_SCRIPT := preload("res://scripts/actors/character_model.gd")

signal died(actor: HumanoidActor)
signal damaged(amount: float, source: StringName)
signal dismembered(bone_name: StringName)

const BONE_PELVIS := &"pelvis"
const BONE_SPINE := &"spine"
const BONE_CHEST := &"chest"
const BONE_NECK := &"neck"
const BONE_HEAD := &"head"
const BONE_UPPERARM_L := &"upperarm_l"
const BONE_UPPERARM_R := &"upperarm_r"
const BONE_FOREARM_L := &"forearm_l"
const BONE_FOREARM_R := &"forearm_r"
const BONE_THIGH_L := &"thigh_l"
const BONE_THIGH_R := &"thigh_r"
const BONE_SHIN_L := &"shin_l"
const BONE_SHIN_R := &"shin_r"
## Fuss und Zeh: das Projektskelett endete beim Schienbein, damit war die
## Fussposition nicht messbar (Grundlage fuer eine spaetere Fuss-IK). Beide sind
## **nicht abtrennbar** und bekommen **keine** Physik: Postal-2-Dismemberment
## endet am Knie, und eigene Hitboxen/PhysicalBones je Figur sprengten in der
## Missionsszene Jolts Limit von 10 240 Koerpern (gemessen).
const BONE_FOOT_L := &"foot_l"
const BONE_FOOT_R := &"foot_r"
const BONE_TOE_L := &"toe_l"
const BONE_TOE_R := &"toe_r"

## Alle Knochen mit Halbbreite/Halbhoehe fuer Mesh + Kollision (10-15% schmaler
## als das sichtbare Mesh — Vorgabe aus dem Auftrag).
const BONE_LAYOUT := {
	&"pelvis": {"offset": Vector3(0, 0.95, 0), "size": Vector3(0.30, 0.20, 0.20), "parent": &"", "detachable": false},
	&"spine": {"offset": Vector3(0, 0.22, 0), "size": Vector3(0.16, 0.20, 0.12), "parent": &"pelvis", "detachable": true},
	&"chest": {"offset": Vector3(0, 0.38, 0), "size": Vector3(0.19, 0.22, 0.13), "parent": &"spine", "detachable": true},
	&"neck": {"offset": Vector3(0, 0.26, 0), "size": Vector3(0.07, 0.07, 0.07), "parent": &"chest", "detachable": false},
	&"head": {"offset": Vector3(0, 0.18, 0), "size": Vector3(0.11, 0.14, 0.12), "parent": &"neck", "detachable": true},
	&"upperarm_l": {"offset": Vector3(-0.24, 0.10, 0), "size": Vector3(0.07, 0.16, 0.07), "parent": &"chest", "detachable": true},
	&"upperarm_r": {"offset": Vector3(0.24, 0.10, 0), "size": Vector3(0.07, 0.16, 0.07), "parent": &"chest", "detachable": true},
	&"forearm_l": {"offset": Vector3(0, -0.19, 0), "size": Vector3(0.06, 0.15, 0.06), "parent": &"upperarm_l", "detachable": true},
	&"forearm_r": {"offset": Vector3(0, -0.19, 0), "size": Vector3(0.06, 0.15, 0.06), "parent": &"upperarm_r", "detachable": true},
	# Beinkette auf echte Anatomie bei 1,75 m Koerpergroesse (Huefte 0,90, Knie 0,47, Knoechel 0,075)
	&"thigh_l": {"offset": Vector3(-0.11, -0.05, 0), "size": Vector3(0.09, 0.19, 0.09), "parent": &"pelvis", "detachable": true},
	&"thigh_r": {"offset": Vector3(0.11, -0.05, 0), "size": Vector3(0.09, 0.19, 0.09), "parent": &"pelvis", "detachable": true},
	&"shin_l": {"offset": Vector3(0, -0.43, 0), "size": Vector3(0.07, 0.18, 0.07), "parent": &"thigh_l", "detachable": true},
	&"shin_r": {"offset": Vector3(0, -0.43, 0), "size": Vector3(0.07, 0.18, 0.07), "parent": &"thigh_r", "detachable": true},
	# Fuss steht nach vorn ab (z), Sohle knapp unter der Kapselunterkante.
	&"foot_l": {"offset": Vector3(0, -0.395, 0.07), "size": Vector3(0.055, 0.045, 0.13), "parent": &"shin_l", "detachable": false},
	&"foot_r": {"offset": Vector3(0, -0.395, 0.07), "size": Vector3(0.055, 0.045, 0.13), "parent": &"shin_r", "detachable": false},
	&"toe_l": {"offset": Vector3(0, -0.01, 0.12), "size": Vector3(0.05, 0.035, 0.05), "parent": &"foot_l", "detachable": false},
	&"toe_r": {"offset": Vector3(0, -0.01, 0.12), "size": Vector3(0.05, 0.035, 0.05), "parent": &"foot_r", "detachable": false},
}

@export var max_health: float = 100.0
@export var is_police: bool = false
@export var walk_speed: float = 2.2
@export var dismember_threshold_damage: float = 18.0
@export var body_tint: Color = Color(0.62, 0.58, 0.55)

var health: float = 100.0
var dead: bool = false
var ragdoll_active: bool = false
## Aktives Ragdoll (Treffer statt Tod): Die Figur knickt weg, steht nach
## `RAGDOLL_KNOCKDOWN_TIME` wieder auf. `_getup_t` 0..1 ist der Fortschritt der
## prozeduralen Aufsteh-Pose.
var knocked_down: bool = false
var _getup_t: float = 0.0
var _stun_t: float = 0.0
const RAGDOLL_KNOCKDOWN_TIME: float = 1.6
const GETUP_TIME: float = 0.9
## Ab diesem Anteil der Maximal-HP wird ein Treffer zum Sturz statt zum Schaden.
const KNOCKDOWN_HEALTH_SHARE: float = 0.45

## Geteilter Animationskatalog: EIN Satz Clip-Namen fuer alle Figuren. Ein
## zweiter Katalog pro NPC waere auf 8 GB Verschwendung — die Figuren
## unterscheiden sich nur in der Gangart (`variant`), nicht in den Daten.
static var _catalog: AnimationLibrarySet = null
## Gangart dieses NPC (idle/walk-Clip-Auswahl), z. B. "drunk" oder "hurried".
var walk_variant: String = "citizen"
## Zustandsmaschine: aus Geschwindigkeit/Boden wird der Animationszustand.
var loco: LocomotionState = null
## Laufende Phase der prozeduralen Bewegung (pro Figur versetzt, damit 18
## Buerger nicht im Gleichschritt laufen).
var _anim_phase: float = 0.0
## Schwimmt/Hockt die Figur gerade? Setzt die Bewegung, gelesen von der
## Zustandsmaschine.
var _swimming: bool = false
var _crouching: bool = false
var _speed_ratio: float = 0.0
## Ruhepose je Knochen, einmal gemerkt: die prozedurale Animation rechnet
## additiv darauf, statt die Pose jeden Frame neu zu setzen.
var _rest_pose: Dictionary = {}

var skeleton: Skeleton3D = null
## Echtes Charakter-Modell (Scitizia, CC0), oder null im Thin-Repo und als
## Rueckfall. Traegt die sichtbare Figur; das Spielskelett bleibt die Quelle
## der Wahrheit fuer Ragdoll, Trefferzonen und Dismemberment.
var modell = null
## Figur wurde noch nicht aus der Position gewaehlt (`_build_modell` lief vor
## dem Setzen von `global_position`).
var _figur_offen: bool = false
## Figur-ID. Leer = deterministisch aus der Instanz-ID ableiten, damit
## dieselbe Figur nach einem Neuladen gleich aussieht.
@export var figur_id: String = ""
var simulator: PhysicalBoneSimulator3D = null
var visual_root: Node3D = null
var bone_meshes: Dictionary = {}      ## StringName -> MeshInstance3D
var bone_bones: Dictionary = {}       ## StringName -> PhysicalBone3D
var bone_hitboxes: Dictionary = {}    ## StringName -> Area3D
var detached: Dictionary = {}         ## StringName -> true
var capsule: CollisionShape3D = null

var _bleed_timers: Dictionary = {}
var _stump_meshes: Dictionary = {}
var _torso_wound: Node3D = null
var _head_wound: Node3D = null
var _death_anim_active: bool = false
var _death_anim_t: float = 0.0
var _death_anim_duration: float = 0.36
var _death_anim_kind: int = DeathAnimations.Kind.BACKWARD_STAGGER
var _death_anim_spin: float = 1.0
var _death_hit_dir: Vector3 = Vector3.BACK
var _death_hit_info: Dictionary = {}
var _ambient_face_timer: float = 3.5
var _blood_pool_spawned: bool = false
## Bündelung der 13 Koerperteile zu EINEM Draw Call (siehe limb_batcher.gd).
## null = Einzel-Meshes (Fallback, z. B. wenn das Skelett fehlt).
var _limbs: LimbBatcher = null
var _last_attacker: Node = null
var _wander_target: Vector3 = Vector3.ZERO
var _wander_timer: float = 0.0
## Von aussen gesetzte Laufrichtung (Polizei-Verfolgung). Solange gesetzt,
## laeuft der NPC dorthin statt zu wandern.
var _nav_dir: Vector3 = Vector3.ZERO
var _nav_active: bool = false
var _nav_speed_scale: float = 1.0


static func catalog() -> AnimationLibrarySet:
	if _catalog == null:
		_catalog = AnimationLibrarySet.new()
		_catalog.load_from()
	return _catalog


func _ready() -> void:
	add_to_group(&"humanoids")
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	health = max_health
	_build_capsule()
	_build_skeleton()
	_build_bone_meshes()
	_build_modell()
	_build_hitboxes()
	_build_physical_bones()
	_setup_animation()
	_setup_clips()


# ------------------------------------------------------------------ Aufbau
func _build_capsule() -> void:
	capsule = CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.75
	capsule.shape = shape
	capsule.position = Vector3(0, 0.88, 0)
	add_child(capsule)


func _build_skeleton() -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	add_child(skeleton)
	# Wurzel
	var root_idx: int = skeleton.add_bone(String(BONE_PELVIS))
	skeleton.set_bone_rest(root_idx, Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0)))
	skeleton.set_bone_pose_position(root_idx, Vector3(0, 0.95, 0))
	# Restliche Knochen in Eltern-Reihenfolge
	var order: Array = [BONE_SPINE, BONE_CHEST, BONE_NECK, BONE_HEAD,
		BONE_UPPERARM_L, BONE_UPPERARM_R, BONE_FOREARM_L, BONE_FOREARM_R,
		BONE_THIGH_L, BONE_THIGH_R, BONE_SHIN_L, BONE_SHIN_R,
		BONE_FOOT_L, BONE_FOOT_R, BONE_TOE_L, BONE_TOE_R]
	for bone: StringName in order:
		var layout: Dictionary = BONE_LAYOUT[bone]
		var parent: StringName = layout["parent"]
		var parent_idx: int = skeleton.find_bone(String(parent))
		var idx: int = skeleton.add_bone(String(bone))
		skeleton.set_bone_parent(idx, parent_idx)
		var offset: Vector3 = layout["offset"]
		skeleton.set_bone_rest(idx, Transform3D(Basis.IDENTITY, offset))
		skeleton.set_bone_pose_position(idx, offset)
	visual_root = Node3D.new()
	visual_root.name = "Visual"
	skeleton.add_child(visual_root)


## Materialien werden pro Klasse EINMAL erzeugt und von allen Humanoiden geteilt.
## Vorher legte jeder Actor 13 Koerper- und 13 Stumpf-Materialien an (26
## StandardMaterial3D-Instanzen pro NPC): 18 NPCs = 468 Materialien = 468
## eigene Draw Calls, weil Godot ohne gemeinsames Material nicht batchen kann.
## Mit Sharing faellt das auf 2 Materialien pro Frame.
static var _shared_body_material: StandardMaterial3D = null
static var _shared_head_material: StandardMaterial3D = null
static var _shared_stump_material: StandardMaterial3D = null


static func _body_material() -> StandardMaterial3D:
	if _shared_body_material == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.46, 0.45, 0.43)
		mat.roughness = 0.85
		_shared_body_material = mat
	return _shared_body_material


static func _head_material() -> StandardMaterial3D:
	if _shared_head_material == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.46, 0.45, 0.43).lightened(0.16)
		mat.roughness = 0.85
		_shared_head_material = mat
	return _shared_head_material


static func _stump_material() -> StandardMaterial3D:
	if _shared_stump_material == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.36, 0.03, 0.03)
		mat.roughness = 0.35
		_shared_stump_material = mat
	return _shared_stump_material


func _build_bone_meshes() -> void:
	# Ein gemeinsames BoxMesh als Basis; jede Instanz skaliert es auf ihre
	# Knochengroesse (MultiMesh hat nur einen Mesh-Slot, keine 13).
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3.ONE
	_limbs = LimbBatcher.create(skeleton, base_mesh, _body_material())
	if _limbs == null:
		return
	var inst_index: int = 0
	for bone: StringName in LimbBatcher.BONES:
		var layout: Dictionary = BONE_LAYOUT.get(bone, {})
		if layout.is_empty():
			continue
		var size: Vector3 = layout["size"]
		_limbs.set_bone_scale(bone, size * 2.0, Vector3.ONE)
		# Ruhe-Offset: der Knochen selbst sitzt schon an seiner Position; die
		# Box ist zentriert, deshalb keine zusaetzliche Verschiebung.
		_limbs.register_bone(bone, inst_index, Vector3.ZERO)
		inst_index += 1
	skeleton.add_child(_limbs.instance)
	_limbs.sync()


## Echtes Modell an das Skelett haengen (LimbBatcher bleibt unsichtbar fuer Tests/Physik).
func _build_modell() -> void:
	var cm: GDScript = CHARACTER_MODEL_SCRIPT
	if cm == null:
		return
	var fid: String = figur_id
	if fid.is_empty():
		# `_ready()` laeuft, BEVOR der Aufrufer `global_position` setzt (alle
		# Aufrufstellen: `add_child()` dann Position). Hier ist die Position
		# also noch (0,0,0) und als Seed wertlos — dann ein Platzhalter-Flag
		# setzen und die Figur im ersten Frame nachwaehlen
		# (`_figur_nachziehen()`).
		if global_position.length_squared() < 0.0001:
			_figur_offen = true
			fid = String(cm.call("figur_fuer_seed", 0))
		else:
			fid = String(cm.call("figur_fuer_seed", _figur_seed()))
	if fid.is_empty():
		return
	modell = cm.call("instance", self, fid, skeleton)
	if modell == null:
		return
	# Boxen unsichtbar: das Modell zeigt die Figur. Die Knoten bleiben im
	# Baum, damit Ragdoll und Dismemberment unveraendert weiterlaufen.
	if _limbs != null and _limbs.instance != null:
		_limbs.instance.visible = false
	figur_id = fid


## Weltposition eines Knochens. Ersetzt den frueheren Zugriff auf das
## MeshInstance3D des Knochens (das es beim gebuendelten MultiMesh nicht mehr
## gibt) und funktioniert fuer Decals, Gibs und Blutung gleich.
func bone_world_position(bone: StringName) -> Vector3:
	if skeleton != null and is_instance_valid(skeleton):
		var idx: int = skeleton.find_bone(String(bone))
		if idx >= 0:
			return skeleton.global_transform * skeleton.get_bone_global_pose(idx).origin
	return global_position + Vector3.UP


## Fuss-/Zehenknochen: reine Anzeige-Knochen ohne eigene Physik.
## Ein Treffer am Fuss landet auf dem Schienbein (die Boxen ueberlappen).
func _ist_fuss_knochen(bone: StringName) -> bool:
	var n: String = String(bone)
	return n.begins_with("foot") or n.begins_with("toe")


func _build_hitboxes() -> void:
	# Area3D pro Knochen auf Layer 6 (CombatHitboxes) -> gezielte Treffer.
	for bone: StringName in BONE_LAYOUT.keys():
		if _ist_fuss_knochen(bone):
			continue
		var layout: Dictionary = BONE_LAYOUT[bone]
		var area := Area3D.new()
		area.name = "Hitbox_%s" % String(bone)
		area.collision_layer = 1 << 5
		area.collision_mask = 0
		area.monitoring = false
		area.monitorable = false
		area.set_meta(&"bone", bone)
		area.set_meta(&"owner_actor", self)
		var size: Vector3 = layout["size"]
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		# 12 % schmaler als das Mesh.
		box.size = size * 2.0 * 0.88
		cs.shape = box
		area.add_child(cs)
		var bone_idx: int = skeleton.find_bone(String(bone))
		var attach := BoneAttachment3D.new()
		attach.bone_idx = bone_idx
		skeleton.add_child(attach)
		attach.add_child(area)
		bone_hitboxes[bone] = area


func _build_physical_bones() -> void:
	simulator = PhysicalBoneSimulator3D.new()
	simulator.name = "PhysicalBoneSimulator3D"
	skeleton.add_child(simulator)
	for bone: StringName in BONE_LAYOUT.keys():
		if _ist_fuss_knochen(bone):
			continue
		var layout: Dictionary = BONE_LAYOUT[bone]
		var pb := PhysicalBone3D.new()
		pb.name = "PB_%s" % String(bone)
		var bone_idx: int = skeleton.find_bone(String(bone))
		pb.bone_name = bone
		# Layer 4 (RagdollBones) — kollidiert NICHT mit Layer 3 (Charakterkapseln).
		pb.collision_layer = 1 << 3
		pb.collision_mask = (1 << 0) | (1 << 1) | (1 << 3) | (1 << 4)
		var cs := CollisionShape3D.new()
		var shape := CapsuleShape3D.new()
		var size: Vector3 = layout["size"]
		shape.radius = maxf(minf(size.x, size.z) * 0.86, 0.035)
		shape.height = maxf(size.y * 2.0 * 0.86, shape.radius * 2.2)
		cs.shape = shape
		pb.add_child(cs)
		pb.mass = 2.2 if bone == BONE_PELVIS or bone == BONE_CHEST else 1.0
		if bone == BONE_HEAD:
			pb.mass = 1.6
		simulator.add_child(pb)
		bone_bones[bone] = pb
		# 6DOF-Gelenke fuer realistische, aber stabile Ragdolls.
		_configure_joint(pb, bone)


func _configure_joint(pb: PhysicalBone3D, bone: StringName) -> void:
	var name_str: String = String(bone)
	var is_limb: bool = name_str.begins_with("upperarm") or name_str.begins_with("thigh")
	var is_elbow: bool = name_str.begins_with("forearm") or name_str.begins_with("shin")
	pb.set("joint_offset", Transform3D(Basis.IDENTITY, BONE_LAYOUT[bone]["offset"] as Vector3))
	if is_elbow:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
		pb.set("joint_rotation", Vector3(0.0, 0.0, PI * 0.5))
		pb.set("joint_constraints/angular_limit_enabled", true)
		pb.set("joint_constraints/angular_limit_lower", -110.0)
		pb.set("joint_constraints/angular_limit_upper", 5.0)
	elif is_limb:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_rotation", Vector3(0.0, 0.0, PI * 0.5))
		pb.set("joint_constraints/swing_span", 80.0)
		pb.set("joint_constraints/twist_span", 60.0)
	else:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_constraints/swing_span", 32.0)
		pb.set("joint_constraints/twist_span", 30.0)
	pb.can_sleep = true
	pb.linear_damp = 0.6
	pb.angular_damp = 1.2


# ------------------------------------------------------------------ Animation
func _setup_animation() -> void:
	loco = LocomotionState.new(catalog())
	loco.variant = walk_variant
	_anim_phase = randf() * TAU
	for bone: StringName in BONE_LAYOUT.keys():
		var idx: int = skeleton.find_bone(String(bone))
		if idx >= 0:
			_rest_pose[bone] = skeleton.get_bone_pose_rotation(idx)


## Echte Clips anbinden (Thin-Repo faellt sauber auf prozedurale Pose zurueck).
func _setup_clips() -> void:
	var cat := catalog()
	var katalog: Dictionary = AnimRetarget.catalog()
	if not (katalog.get("loaded", false) as bool):
		return
	var quelle: AnimRetarget = AnimRetarget.new()
	if not quelle.load_source():
		return
	retarget = quelle
	# Zustand -> Clip. Der Katalog kennt Rollen (`walk`, `run`, ...); welche
	# Rolle welcher Zustand hat, steht in `states`. Der erste Clip einer Rolle
	# ist der Standard (siehe `clip_for_role`).
	for state_id: Variant in cat.states.keys():
		var zustand: String = String(state_id)
		var eintrag: Dictionary = cat.states[state_id]
		var rolle: String = String(eintrag.get("role", ""))
		var id: String = cat.clip_for_role(rolle)
		if not id.is_empty():
			_clip_for_state[zustand] = id
	# Gangart-Sonderfaelle: `walk` und `idle` kann eine Variante ueberschreiben
	# (Betrunkener, Punk, Tourist — siehe `npc_variants`).
	if not walk_variant.is_empty():
		var v: Dictionary = cat.variant_of(walk_variant)
		var w: String = String(v.get("walk", ""))
		var i: String = String(v.get("idle", ""))
		if not w.is_empty():
			_clip_for_state["walk"] = w
			_clip_for_state["run"] = w
		if not i.is_empty():
			_clip_for_state["idle"] = i
	# Einmal pruefen, ob der wichtigste Clip ueberhaupt in der Datei steht.
	# Sonst lieber ganz prozedural als bei jedem Zustandswechsel ins Leere zu
	# greifen (die Figur wuerde dann in der Ruhepose stehen bleiben).
	if not retarget.play(String(_clip_for_state.get("walk", "walk"))):
		retarget = null
		return
	retarget.play("idle")


## Clip fuer einen Zustand, oder "" wenn es keinen gibt.
func clip_for_state(state_id: String) -> String:
	var id: String = String(_clip_for_state.get(state_id, ""))
	if id.is_empty():
		return ""
	if retarget == null:
		return ""
	return id


## Laufen echte Clips? (fuer HUD und Tests)
func uses_clips() -> bool:
	return retarget != null


## Gangart setzen (nach dem Spawn, z. B. aus `npc_variants`).
func set_walk_variant(variant_id: String) -> void:
	walk_variant = variant_id
	if loco != null:
		loco.variant = variant_id


## Modell an die aktuelle Spielpose haengen und den Zustandsclip setzen.
func _figur_seed() -> int:
	return int(absf(global_position.x * 13.0 + global_position.z * 71.0))


func _figur_nachziehen() -> void:
	if not _figur_offen:
		return
	_figur_offen = false
	var cm: GDScript = CHARACTER_MODEL_SCRIPT
	if cm == null or modell == null:
		return
	var neu: String = String(cm.call("figur_fuer_seed", _figur_seed()))
	if neu == figur_id:
		return
	# Einmal neu aufbauen: das alte Modell haengt an einem BoneAttachment und
	# wird mit ihm frei.
	modell.freigeben()
	modell = null
	var frei: Node3D = null
	for c in skeleton.get_children():
		if c is BoneAttachment3D and String(c.name) == "ModellAnker":
			frei = c as Node3D
			break
	if frei != null:
		frei.name = "ModellAnker_alt"
		frei.queue_free()
	figur_id = neu
	modell = cm.call("instance", self, neu, skeleton)
	if modell == null:
		return
	if _limbs != null and _limbs.instance != null:
		_limbs.instance.visible = false


func _sync_modell() -> void:
	if _figur_offen:
		_figur_nachziehen()
	if modell == null:
		return
	# Bei aktiver Sterbe-Choreografie oder Ragdoll muss der Clip aus sein,
	# damit `knochen_uebernehmen()` die Posen vom Spielskelett uebernimmt.
	if _death_anim_active or ragdoll_active or dead:
		modell.stoppe_clip()
	elif anim_state != "":
		modell.spiele_zustand(anim_state)
	if modell.braucht_knochen_sync():
		modell.knochen_uebernehmen()


func _update_face(delta: float, is_actor_dead: bool) -> void:
	if modell == null:
		return
	var look_off := Vector2.ZERO
	if not is_actor_dead:
		_ambient_face_timer -= delta
		if _ambient_face_timer <= 0.0:
			_ambient_face_timer = randf_range(4.0, 11.0)
			if modell.face != null and role == Role.CIVILIAN and randf() < 0.45:
				modell.face.trigger_talk(randf_range(1.2, 2.8))
	modell.update_face(delta, anim_state, is_actor_dead, look_off)


func _update_animation(delta: float) -> void:
	_sync_modell()
	_update_face(delta, dead)
	if loco == null or dead or ragdoll_active:
		return
	var speed: float = Vector2(velocity.x, velocity.z).length()
	var state_id: String = loco.update(delta, speed, is_on_floor(),
		_swimming, _crouching)
	_speed_ratio = loco.speed_ratio(speed)
	# Echte Clips haben Vorrang. Sie liefern dieselbe Schnittstelle
	# ({knochen: Vector3}), deshalb aendert sich am Rest nichts.
	if _update_clip_animation(state_id, delta):
		return
	var pose: Dictionary = AnimProcedural.pose(String(loco.current_role()),
		_anim_phase, maxf(_speed_ratio, 0.25))
	_anim_phase += AnimProcedural.phase_step(String(loco.current_role()), delta,
		maxf(_speed_ratio, 0.25))
	_apply_pose(pose)
	# Zustand fuer HUD/Tests sichtbar.
	anim_state = state_id


## Clip-Pose fuer einen Zustand setzen. `false`, wenn kein Clip laeuft — dann
## uebernimmt der Aufrufer mit der prozeduralen Pose.
func _update_clip_animation(state_id: String, delta: float) -> bool:
	if retarget == null:
		return false
	var id: String = String(_clip_for_state.get(state_id, ""))
	if id.is_empty():
		return false
	# `hit`/`get_up` sind Aktionen: sie laufen einmal und gehen dann in die
	# Bewegung ueber. Alles andere folgt dem Zustand direkt.
	if id != _clip_id or state_id in ["hit", "get_up", "land", "melee", "shoot"]:
		if _clip_id == id and state_id in ["hit", "get_up", "land", "melee", "shoot"]:
			# Gleicher Einmal-Clip, noch nicht durch: weiterlaufen lassen.
			pass
		elif not retarget.play(id):
			return false
		_clip_id = id
	var laeuft: bool = retarget.advance(delta)
	if not laeuft:
		# Einmal-Clip zu Ende: Zustand zuruecksetzen, damit der naechste Frame
		# wieder die Bewegung zeigt.
		_clip_id = ""
	var pose: Dictionary = retarget.pose()
	if pose.is_empty():
		return false
	_apply_pose(pose)
	anim_state = state_id
	return true


## Additive Pose auf die gemerkte Ruhepose. `Space.SKELETON` nicht noetig: die
## Drehung wird direkt gesetzt, die Position bleibt die Ruhepose (das Skelett
## haengt nicht an einer Animation, die sie ueberschreiben koennte).
func _apply_pose(pose: Dictionary) -> void:
	for bone: Variant in pose.keys():
		var bone_name: StringName = bone
		var idx: int = skeleton.find_bone(String(bone_name))
		if idx < 0:
			continue
		var rest: Variant = _rest_pose.get(bone_name, null)
		if not (rest is Quaternion):
			continue
		var offset: Vector3 = pose[bone]
		var dreh: Quaternion = Quaternion.from_euler(offset)
		skeleton.set_bone_pose_rotation(idx, (rest as Quaternion) * dreh)


## Ruhepose wiederherstellen (Tod, Ragdoll-Ende, Test).
func reset_animation_pose() -> void:
	if skeleton == null:
		return
	for bone: Variant in _rest_pose.keys():
		var idx: int = skeleton.find_bone(String(bone))
		if idx >= 0:
			skeleton.set_bone_pose_rotation(idx, _rest_pose[bone])


## Aktueller Animationszustand als Text — fuer Tests und Debug-HUD.
var anim_state: String = "idle"


# ------------------------------------------------------------- KI & Bewegung
## Rollen aus den Missionsdaten. `mission_scene_builder` setzt sie als Meta
## (`mission_role`); vorher wurde der Wert gesetzt und **nie gelesen** —
## gemessen wanderten die fuenf Wachen aus `kotti_prophet`/`fernsehturm_heist`
## wie Touristen durch die Gegend und hatten 100 HP wie jeder Buerger.
##
##   * `guard`   — steht Posten, dreht sich hoechstens ein Stueck, sieht weiter.
##   * `contact` — steht still und wartet (der Kontaktmann einer Mission).
##   * alles andere — Passant, laeuft umher.
enum Role { CIVILIAN, GUARD, CONTACT }

## Sichtweite je Rolle (m). Eine Wache sieht weiter als ein Buerger — das ist
## der ganze Unterschied im Verhalten, ohne eine eigene Kampf-KI.
const SIGHT_RADIUS := {Role.CIVILIAN: 12.0, Role.GUARD: 24.0, Role.CONTACT: 14.0}
## Postenradius: so weit darf eine Wache von ihrem Posten weg.
const POST_RADIUS: float = 3.0

var role: Role = Role.CIVILIAN
var _post: Vector3 = Vector3.ZERO
var _post_set: bool = false

## Echte Clips: `retarget` haengt am Quaternius-Rig, `_clip_id` ist der Clip,
## der gerade laeuft. Fehlt `assets/animations/`, bleiben beide leer und die
## Figur laeuft prozedural — derselbe Zustandsapparat, nur eine andere
## Pose-Quelle.
var retarget: AnimRetarget = null
var _clip_id: String = ""
## Welche Clip-ID gehoert zu welchem Zustand (aus `data/animations.json`).
var _clip_for_state: Dictionary = {}


## Rolle aus dem Meta lesen und Verhalten anpassen. Wird vom Szenenbauer direkt
## nach dem Setzen des Metas aufgerufen; `_physics_process` liest sie dann.
func apply_mission_role(name_string: String, health_override: float = 0.0) -> void:
	match name_string:
		"guard":
			role = Role.GUARD
		"contact":
			role = Role.CONTACT
		_:
			role = Role.CIVILIAN
	_post = global_position
	_post_set = global_position.length_squared() > 0.01
	set_meta(&"mission_role", name_string)
	set_meta(&"sight_radius", sight_radius())
	# Wachen stecken mehr weg als Buerger. Der Wert kommt aus den Missionsdaten
	# (`health`), sonst gilt der Wachen-Standard — sonst waere eine Wache nach
	# einem Pistolenschuss tot wie jeder Passant.
	if health_override > 0.0:
		max_health = health_override
		health = health_override
	elif role == Role.GUARD and max_health <= 100.0:
		max_health = 140.0
		health = max_health
	if role != Role.CIVILIAN:
		# Wachen und Kontaktleute stehen: kein Wandern, kein Ziel.
		_wander_target = global_position


func sight_radius() -> float:
	return float(SIGHT_RADIUS.get(role, 12.0))


## Steht diese Figur auf Posten (und bewegt sich deshalb nicht)?
func is_on_post() -> bool:
	return role == Role.GUARD or role == Role.CONTACT


## Ist diese Figur ein Zeuge? Eine Wache sieht Verdaechtiges und meldet es —
## ein Passant nicht. Kaeuflich (Wanted-Level) ist das der ganze Unterschied.
func is_witness() -> bool:
	return role == Role.GUARD


## Sieht diese Figur, was an `pos` passiert? Nur die Entfernung, keine
## Sichtlinie: die Wachen stehen im Freien auf Posten, eine Strafe fuer eine
## Wand dazwischen waere teurer als sie wert ist.
func can_witness(pos: Vector3) -> bool:
	return is_witness() and global_position.distance_to(pos) <= sight_radius()


func _physics_process(delta: float) -> void:
	# Nach dem Tod treibt der PhysicalBoneSimulator die Knochen; das MultiMesh
	# muss dem trotzdem jeden Frame folgen, sonst bleibt die Leiche stehen.
	if _limbs != null:
		_limbs.sync()
	if dead:
		_tick_death_anim(delta)
		_sync_modell()
		_update_face(delta, true)
		_tick_bleeding(delta)
		return
	# Aktives Ragdoll: erst liegen, dann aufstehen. Waehrend des Liegens treibt
	# der PhysicalBoneSimulator die Gliedmassen — die Wurzel bleibt stehen.
	if knocked_down:
		_tick_knockdown(delta)
		return
	# Posten: kein Wandern. Die Figur bleibt stehen und schaut sich langsam um
	# (Drehung, keine Bewegung) — wer eine Wache anrempelt, merkt den Unterschied.
	if is_on_post() and not _nav_active:
		if not _post_set and global_position.length_squared() > 0.01:
			_post = global_position
			_post_set = true
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= 24.0 * delta
		_turn_on_post(delta)
		move_and_slide()
		_update_animation(delta)
		_guard_void()
		_tick_bleeding(delta)
		return
	if _nav_active:
		# Verfolgung hat Vorrang vor dem Wandern.
		velocity.x = _nav_dir.x * walk_speed * _nav_speed_scale
		velocity.z = _nav_dir.z * walk_speed * _nav_speed_scale
		if _nav_dir.length_squared() > 0.01:
			look_at(global_position + Vector3(_nav_dir.x, 0, _nav_dir.z), Vector3.UP)
		if not is_on_floor():
			velocity.y -= 24.0 * delta
		move_and_slide()
		_update_animation(delta)
		_guard_void()
		_tick_bleeding(delta)
		return
	_wander_timer -= delta
	if _wander_timer <= 0.0 or _reached_target():
		_wander_timer = randf_range(3.0, 7.0)
		var angle: float = randf() * TAU
		var candidate: Vector3 = global_position + Vector3(cos(angle), 0, sin(angle)) * randf_range(4.0, 14.0)
		if WorldBuilder.can_build_at(candidate.x, candidate.z):
			_wander_target = candidate
		else:
			# 70 % Gehweg, 30 % Fahrbahn
			if randf() < SIDEWALK_WANDER_SHARE:
				_wander_target = WorldBuilder.sidewalk_point_near(global_position)
			else:
				_wander_target = WorldBuilder.street_point_near(
					global_position, 6.0, 18.0, Vector3(cos(angle), 0, sin(angle)))
			if not WorldBuilder.is_sidewalk(_wander_target.x, _wander_target.z) \
					and not WorldBuilder.can_build_at(_wander_target.x, _wander_target.z) \
					and not WorldBuilder.is_street(_wander_target.x, _wander_target.z):
				_wander_target = WorldBuilder.street_point_near(
					global_position, 6.0, 18.0, Vector3(cos(angle), 0, sin(angle)))
		_wander_target.y = WorldBuilder.ground_height(_wander_target.x, _wander_target.z)
	var to_target: Vector3 = _wander_target - global_position
	to_target.y = 0.0
	if to_target.length() > 0.6:
		var dir: Vector3 = to_target.normalized()
		velocity.x = dir.x * walk_speed
		velocity.z = dir.z * walk_speed
		look_at(global_position + dir, Vector3.UP)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= 24.0 * delta
	move_and_slide()
	_update_animation(delta)
	_guard_void()
	_tick_bleeding(delta)


## Langsames Umschauen auf Posten. Kein Zufall pro Frame (das zappelt), sondern
## eine Sinus-Drehung mit rollenspezifischer Periode.
## Ein Frame im aktiven Ragdoll: Sturzzeit runterzaehlen, dann aufstehen und
## fuer `GETUP_TIME` die Aufsteh-Pose zeigen (knieend -> stehend).
func _tick_knockdown(delta: float) -> void:
	for pb: Variant in bone_bones.values():
		var bone: PhysicalBone3D = pb
		if bone != null and is_instance_valid(bone) and bone.global_position.y < VOID_Y:
			# Einzelner Knochen durch den Boden: Ragdoll sofort beenden, sonst
			# haengt die Figur mit einem Arm im Erdreich fest.
			get_up()
			return
	_stun_t = maxf(_stun_t - delta, 0.0)
	if _stun_t > 0.0:
		return
	if ragdoll_active:
		get_up()
	# Aufsteh-Pose: die Figur kniet noch und richtet sich auf.
	_getup_t = minf(_getup_t + delta / GETUP_TIME, 1.0)
	_apply_pose(AnimProcedural.get_up_pose(_getup_t))
	anim_state = "get_up" if _getup_t < 1.0 else "idle"
	if _getup_t >= 1.0:
		reset_animation_pose()
		_getup_t = 0.0
		if loco != null:
			loco.state = "idle"
			loco.action_state = ""
			loco.action_time = 0.0


func _turn_on_post(delta: float) -> void:
	if role == Role.CONTACT:
		return
	_post_turn += delta
	var winkel: float = sin(_post_turn * 0.9) * 0.6
	rotation.y = _post_yaw + winkel


var _post_turn: float = 0.0
var _post_yaw: float = 0.0


## Externe Steuerung (Polizei): laeuft in `direction` statt zu wandern.
## `speed_scale` 1.0 = normale Buerger-Geschwindigkeit (2,2 m/s).
func set_nav_direction(direction: Vector3, speed_scale: float = 1.0) -> void:
	var d: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if d.length_squared() < 0.0001:
		return
	_nav_dir = d.normalized()
	_nav_speed_scale = maxf(speed_scale, 0.1)
	_nav_active = true


func clear_nav_direction() -> void:
	_nav_active = false
	_nav_dir = Vector3.ZERO
	_nav_speed_scale = 1.0


func has_nav_direction() -> bool:
	return _nav_active


## Steht der NPC auf seinem Ziel (oder hat es ueberlaufen)?
## Sicherheitsnetz: faellt der Actor unter die Welt (z. B. weil er aus dem
## geladenen Chunk-Grid gewandert ist), wird er auf den Boden darueber gesetzt.
## Ohne das verschwindet ein Buerger still ins Nichts — gemessen: y = -17,5 m
## und weiter fallend, ohne Fehlermeldung.
const VOID_Y: float = -12.0
## Anteil der Wanderziele auf dem Gehweg (Rest: ueber die Fahrbahn).
## Berliner Fussgaenger laufen am Bordstein, aber nicht ausschliesslich — 0,7
## ist der Wert, bei dem die Stadt belebt statt gestellt wirkt.
const SIDEWALK_WANDER_SHARE: float = 0.7


func _guard_void() -> void:
	if global_position.y > VOID_Y:
		return
	var surface: Vector3 = WorldBuilder.nearest_street_point(global_position)
	surface.y = WorldBuilder.ground_height(surface.x, surface.z) + 1.0
	global_position = surface
	velocity = Vector3.ZERO


func _reached_target() -> bool:
	var to_target: Vector3 = _wander_target - global_position
	to_target.y = 0.0
	return to_target.length() < 1.2


func _tick_bleeding(delta: float) -> void:
	for bone: StringName in _bleed_timers.keys():
		var remaining: float = float(_bleed_timers[bone]) - delta
		_bleed_timers[bone] = remaining
		if remaining <= 0.0:
			_bleed_timers.erase(bone)
			continue
		if randf() < 0.34:
			var world_pos: Vector3 = bone_world_position(bone)
			GorePool.spawn_decal(world_pos, Vector3.UP, randf_range(0.45, 0.90))
			if randf() < 0.35:
				var jet_dir := Vector3(randf_range(-0.35, 0.35), 1.0, randf_range(-0.35, 0.35)).normalized()
				GorePool.spawn_blood_burst(world_pos, jet_dir, 0.85)
		if dead and not _blood_pool_spawned and remaining < 12.0:
			_blood_pool_spawned = true
			GorePool.spawn_blood_pool(bone_world_position(BONE_PELVIS), randf_range(1.4, 2.2))


func _ensure_bone_attachment(bone_name: StringName) -> BoneAttachment3D:
	var bone_idx: int = skeleton.find_bone(String(bone_name))
	if bone_idx < 0:
		return null
	for c in skeleton.get_children():
		if c is BoneAttachment3D and (c as BoneAttachment3D).bone_idx == bone_idx:
			return c as BoneAttachment3D
	var attach := BoneAttachment3D.new()
	attach.name = "Attach_%s" % String(bone_name)
	attach.bone_idx = bone_idx
	skeleton.add_child(attach)
	return attach


## Baut die anatomische Stumpf-Kappe eines Knochens beim ersten Bedarf.
func _ensure_stump_mesh(parent_bone: StringName) -> MeshInstance3D:
	var existing: MeshInstance3D = _stump_meshes.get(parent_bone, null)
	if existing != null and is_instance_valid(existing):
		return existing
	var layout: Dictionary = BONE_LAYOUT.get(parent_bone, {})
	if layout.is_empty():
		return null
	var size: Vector3 = layout["size"]
	var stump: MeshInstance3D = GoreAnatomy.create_stump_node(parent_bone, size)
	var attach: BoneAttachment3D = _ensure_bone_attachment(parent_bone)
	if attach == null:
		stump.free()
		return null
	attach.add_child(stump)
	_stump_meshes[parent_bone] = stump
	return stump


func _ensure_torso_wound(bone: StringName = BONE_CHEST) -> void:
	if _torso_wound != null and is_instance_valid(_torso_wound):
		_torso_wound.visible = true
		return
	var target_bone: StringName = BONE_CHEST if bone != BONE_SPINE else BONE_SPINE
	var attach: BoneAttachment3D = _ensure_bone_attachment(target_bone)
	if attach == null:
		return
	_torso_wound = GoreAnatomy.create_torso_wound()
	attach.add_child(_torso_wound)


func _ensure_head_wound() -> void:
	if detached.has(BONE_HEAD):
		return
	if _head_wound != null and is_instance_valid(_head_wound):
		_head_wound.visible = true
		return
	var attach: BoneAttachment3D = _ensure_bone_attachment(BONE_HEAD)
	if attach == null:
		return
	_head_wound = GoreAnatomy.create_head_wound()
	attach.add_child(_head_wound)


# ------------------------------------------------------------------ Schaden
func apply_hit(info: Dictionary) -> void:
	if dead:
		var hit_bone: StringName = _nearest_bone_to_position(info.get("position", global_position))
		var hit_pos_d: Vector3 = info.get("position", global_position)
		var dir_d: Vector3 = info.get("direction", Vector3.UP)
		_impulse_bone(hit_bone, dir_d, 6.5)
		GorePool.spawn_blood_burst(hit_pos_d, dir_d, 0.9)
		GorePool.spawn_hit_splatter(hit_pos_d, dir_d, 0.85)
		if modell != null and modell.face != null:
			modell.face.add_blood(0.22)
		return
	var damage: float = float(info.get("damage", 0.0))
	_last_attacker = info.get("attacker", null)
	health -= damage
	damaged.emit(damage, StringName(info.get("source", &"unknown")))
	var hit_pos: Vector3 = info.get("position", global_position)
	var dir: Vector3 = info.get("direction", Vector3.UP)
	var bone: StringName = _nearest_bone_to_position(hit_pos)
	var power: float = clampf(damage / 22.0, 0.65, 2.2)

	# Action-Film-Blutspritzer an Waenden/Boden + gerichtete Fontaene
	GorePool.spawn_hit_splatter(hit_pos, dir, power)
	GorePool.spawn_blood_burst(hit_pos, dir, power)
	AudioDirector.play_at(&"flesh", hit_pos, 0.85, randf_range(0.88, 1.15))

	# Gesichtsreaktion (Schmerz-Zucken, Blut auf Gesicht/Kleidung, roter Treffer-Flash)
	if modell != null and modell.face != null:
		modell.face.trigger_pain(0.75, dir)

	# Sichtbare Knochen / Eingeweide bei schweren Rumpf- oder Kopftreffern
	if (bone == BONE_CHEST or bone == BONE_SPINE) and (health < max_health * 0.68 or damage >= 24.0):
		_ensure_torso_wound(bone)
		_bleed_timers[bone] = maxf(float(_bleed_timers.get(bone, 0.0)), 8.0)
	elif bone == BONE_HEAD and (health < max_health * 0.55 or damage >= 24.0):
		_ensure_head_wound()

	if health <= 0.0:
		die(dir, info)
		if bool(info.get("dismember", false)):
			dismember(bone, dir)
		return
	if damage >= 12.0:
		knock_down(dir, info)
	var wants_dismember: bool = bool(info.get("dismember", false))
	if wants_dismember and damage >= dismember_threshold_damage * 0.5:
		dismember(bone, dir)
	elif damage >= dismember_threshold_damage and randf() < 0.30:
		dismember(bone, dir)


## Treffer, der nicht toetet, aber umwirft: kurzes aktives Ragdoll, danach
## steht die Figur wieder auf. Vorher gab es nur "leben" oder "sterben" — ein
## Schuss in die Beine war entweder harmlos oder endgueltig.
##
## Gibt `false` zurueck, wenn der Treffer nicht umwirft (zu wenig Schaden,
## schon am Boden oder tot). Der Aufrufer kann dann normal weiterrechnen.
func knock_down(direction: Vector3 = Vector3.UP, info: Dictionary = {}) -> bool:
	if dead or knocked_down or health <= 0.0:
		return false
	var health_share: float = health / maxf(max_health, 1.0)
	# Nur wer schon angeschlagen ist, geht zu Boden. Ein Streifschuss bei
	# vollen HP soll die Figur nicht jedes Mal umwerfen.
	if health_share > KNOCKDOWN_HEALTH_SHARE:
		return false
	knocked_down = true
	_stun_t = RAGDOLL_KNOCKDOWN_TIME
	_getup_t = 0.0
	# Kapsel aus, Ragdoll an — aber `dead` bleibt false, damit die Figur
	# hinterher weiterlaeuft (und nicht als Leiche liegen bleibt).
	if capsule != null:
		capsule.disabled = true
	# Die Kapsel-Hitboxen der Knochen bleiben AN: der Ragdoll lebt von ihnen.
	# `_set_collision_disabled_recursive()` hier NICHT aufrufen — im `die()`-Pfad
	# schaltet die Funktion die Ragdoll-Formen nachweislich ab (gemessen: alle 13
	# Knochen fielen durch den Boden; hier wurde der Sturz dadurch gar nicht erst
	# ein Sturz, `ragdoll_active` blieb false).
	velocity = Vector3.ZERO
	if simulator != null:
		simulator.physical_bones_start_simulation()
	ragdoll_active = true
	_apply_post_spawn_impulse(direction, info)
	if loco != null:
		loco.trigger("hit", 0.4)
	return true


## Steht die Figur gerade wieder auf (oder liegt sie noch)?
func is_knocked_down() -> bool:
	return knocked_down


## Ragdoll beenden und die Figur auf die Beine stellen. `force` steht auch aus
## dem Tod auf (Wiederbelebung/Test); ohne `force` nur aus dem aktiven Ragdoll.
func get_up(force: bool = false) -> bool:
	if dead and not force:
		return false
	if not ragdoll_active and not _death_anim_active and not force:
		return false
	if simulator != null:
		simulator.physical_bones_stop_simulation()
	ragdoll_active = false
	_death_anim_active = false
	_death_anim_t = 0.0
	_blood_pool_spawned = false
	knocked_down = false
	_stun_t = 0.0
	dead = false
	if health <= 0.0:
		health = maxf(max_health * 0.25, 1.0)
	reset_animation_pose()
	if _torso_wound != null and is_instance_valid(_torso_wound):
		_torso_wound.visible = false
	if _head_wound != null and is_instance_valid(_head_wound):
		_head_wound.visible = false
	if force:
		detached.clear()
		_bleed_timers.clear()
		for stump: Variant in _stump_meshes.values():
			if stump != null and is_instance_valid(stump):
				(stump as MeshInstance3D).visible = false
		if _limbs != null:
			_limbs.show_all_bones()
		for hitbox: Area3D in bone_hitboxes.values():
			if hitbox != null and is_instance_valid(hitbox):
				hitbox.monitorable = true
				for c in hitbox.get_children():
					if c is CollisionShape3D:
						(c as CollisionShape3D).disabled = false
	if modell != null:
		modell.zeige_alle_glieder()
		if modell.face != null:
			if force:
				modell.face.reset()
			else:
				modell.face.set_dead(false)
	if capsule != null:
		capsule.disabled = false
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	if not is_on_floor():
		global_position = Vector3(global_position.x,
			WorldBuilder.ground_height(global_position.x, global_position.z) + 1.0,
			global_position.z)
	if loco != null:
		if not loco.get_up():
			loco.trigger("get_up", GETUP_TIME)
	_getup_t = 0.0
	return true


func die(direction: Vector3 = Vector3.UP, info: Dictionary = {}) -> void:
	if dead:
		return
	dead = true
	health = 0.0
	_blood_pool_spawned = false
	if capsule != null:
		capsule.disabled = true
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_set_collision_disabled_recursive(self)

	var impulse_val: float = float(info.get("impulse", 26.0))
	var src: StringName = StringName(info.get("source", &"unknown"))
	var bone: StringName = _nearest_bone_to_position(info.get("position", global_position))
	var instant_blast: bool = impulse_val >= 95.0 or detached.has(BONE_HEAD) \
		or src in [&"shotgun", &"grenade", &"explosion"]

	if modell != null:
		modell.stoppe_clip()
		if modell.face != null:
			modell.face.trigger_pain(0.5, direction)
			modell.face.set_dead(true)

	# Schwere Brust-/Rueckentreffer bei Explosion/Schrotflinte legen Rippen & Eingeweide frei
	if src in [&"shotgun", &"grenade", &"explosion"] and not detached.has(BONE_CHEST):
		_ensure_torso_wound(bone if bone == BONE_SPINE else BONE_CHEST)
		_spawn_extra_gib(&"organ", global_position + Vector3.UP * 1.1, direction)

	_bleed_timers[bone] = maxf(float(_bleed_timers.get(bone, 0.0)), 14.0)

	if instant_blast:
		_start_death_ragdoll(direction, info, true)
	else:
		_death_anim_active = true
		_death_anim_t = 0.0
		_death_anim_duration = 0.34
		_death_hit_dir = direction.normalized() if direction.length_squared() > 0.001 else Vector3.BACK
		_death_hit_info = info.duplicate()
		var fwd: Vector3 = -global_transform.basis.z
		_death_anim_kind = DeathAnimations.pick_for_hit(bone, _death_hit_dir, fwd)
		_death_anim_spin = -1.0 if randf() < 0.5 else 1.0

	if is_police:
		GameState.escalate_wanted(2)
	else:
		GameState.escalate_wanted(1)
	died.emit(self)


func _tick_death_anim(delta: float) -> void:
	if not _death_anim_active:
		return
	_death_anim_t += delta
	var t: float = clampf(_death_anim_t / maxf(_death_anim_duration, 0.01), 0.0, 1.0)
	_apply_pose(DeathAnimations.pose(_death_anim_kind as DeathAnimations.Kind, t, _death_anim_spin))
	# Taumel-Schritt waehrend der kurzen Sterbe-Choreografie
	var slide := Vector3(_death_hit_dir.x, 0.0, _death_hit_dir.z)
	if slide.length_squared() > 0.001:
		global_position += slide.normalized() * delta * 0.9 * (1.0 - t)
	if randf() < 0.35:
		GorePool.spawn_blood_burst(bone_world_position(BONE_CHEST), _death_hit_dir + Vector3.UP * 0.4, 0.9)
	if t >= 1.0:
		_death_anim_active = false
		_start_death_ragdoll(_death_hit_dir, _death_hit_info, false)


func _start_death_ragdoll(direction: Vector3, info: Dictionary, extra_spin: bool) -> void:
	if ragdoll_active:
		return
	if simulator != null:
		simulator.physical_bones_start_simulation()
	ragdoll_active = true
	_apply_post_spawn_impulse(direction, info, extra_spin)
	if not _blood_pool_spawned:
		_blood_pool_spawned = true
		GorePool.spawn_blood_pool(global_position, randf_range(1.4, 2.2))


func _apply_post_spawn_impulse(direction: Vector3, info: Dictionary, extra_spin: bool = false) -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.physics_frame
	if not is_instance_valid(self):
		return
	var strength: float = float(info.get("impulse", 26.0))
	var bone: StringName = _nearest_bone_to_position(info.get("position", global_position))
	_impulse_bone(bone, direction, strength, extra_spin)


func _impulse_bone(bone: StringName, direction: Vector3, strength: float, extra_spin: bool = false) -> void:
	var pb: PhysicalBone3D = bone_bones.get(bone, null)
	if pb == null or not is_instance_valid(pb) or not pb.is_inside_tree():
		return
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	pb.apply_central_impulse(dir * strength * pb.mass)
	if extra_spin:
		var offset := Vector3(randf_range(-0.14, 0.14), 0.22, randf_range(-0.14, 0.14))
		pb.apply_impulse(dir * strength * 0.45 * pb.mass, offset)


## Deaktiviert die Kapsel-Hitboxen (CombatHitboxes) nach dem Tod — aber NICHT
## die Formen der Ragdoll-Knochen.
func _set_collision_disabled_recursive(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionShape3D and child != capsule:
			if not (child.get_parent() is PhysicalBone3D):
				(child as CollisionShape3D).disabled = true
		_set_collision_disabled_recursive(child)


# -------------------------------------------------------------- Dismemberment
func dismember(bone: StringName, direction: Vector3 = Vector3.UP) -> bool:
	if detached.has(bone):
		return false
	var layout: Dictionary = BONE_LAYOUT.get(bone, {})
	if layout.is_empty() or not bool(layout.get("detachable", false)):
		_bleed_timers[bone] = 8.0
		return false
	if String(bone) == String(BONE_HEAD) and not dead:
		health = 0.0
	detached[bone] = true
	if _limbs != null:
		_limbs.hide_bone(bone)
		_limbs.sync()
	if modell != null:
		modell.verberge_glied(bone)
		if modell.face != null:
			modell.face.add_blood(0.45)
	var hitbox: Area3D = bone_hitboxes.get(bone, null)
	if hitbox != null and is_instance_valid(hitbox):
		hitbox.set_deferred(&"monitorable", false)
		for c in hitbox.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred(&"disabled", true)
	var parent_bone: StringName = StringName(layout.get("parent", &"chest"))
	var stump: MeshInstance3D = _ensure_stump_mesh(parent_bone)
	if stump != null and is_instance_valid(stump):
		stump.visible = true
	if bone == BONE_SPINE or bone == BONE_CHEST:
		_ensure_torso_wound(parent_bone)
	var bone_pos: Vector3 = bone_world_position(bone)
	_spawn_gib(bone, direction)
	if bone == BONE_HEAD or bone == BONE_CHEST or bone == BONE_SPINE:
		_spawn_extra_gib(&"organ", bone_pos, direction)
	_bleed_timers[parent_bone] = 18.0
	AudioDirector.play_at(&"dismember", global_position, 1.0, randf_range(0.9, 1.1))
	GorePool.spawn_blood_burst(bone_pos, direction + Vector3.UP * 0.45, 2.2)
	GorePool.spawn_hit_splatter(bone_pos, direction, 1.55)
	GorePool.spawn_blood_pool(global_position, randf_range(1.5, 2.3))
	dismembered.emit(bone)
	if _death_anim_active and String(bone) == String(BONE_HEAD):
		_death_anim_active = false
		_start_death_ragdoll(direction, {"impulse": 42.0, "position": bone_pos}, true)
	if not dead:
		if health <= 0.0:
			die(direction, {"impulse": 100.0 if String(bone) == String(BONE_HEAD) else 32.0, "position": bone_pos})
		else:
			health = maxf(health - 22.0, 1.0)
	return true


func _spawn_gib(bone: StringName, direction: Vector3) -> void:
	var layout: Dictionary = BONE_LAYOUT[bone]
	var size: Vector3 = layout["size"]
	var gib := RigidBody3D.new()
	gib.name = "Gib_%s" % String(bone)
	gib.collision_layer = 1 << 1
	gib.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 5)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size * 1.8
	cs.shape = box
	gib.add_child(cs)
	var visual: Node3D = GoreAnatomy.create_gib_visual(bone, size)
	gib.add_child(visual)
	var spawn_pos: Vector3 = bone_world_position(bone)
	gib.mass = 1.4
	gib.linear_damp = 0.32
	if not GorePool.register_gib(gib):
		gib.free()
		return
	gib.global_position = spawn_pos
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	gib.apply_central_impulse(dir * 16.0 + Vector3.UP * 7.5 + Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0)))
	gib.angular_velocity = Vector3(randf_range(-10.0, 10.0), randf_range(-10.0, 10.0), randf_range(-10.0, 10.0))
	GorePool.spawn_decal(spawn_pos, Vector3.UP, randf_range(0.6, 1.2))


func _spawn_extra_gib(kind: StringName, spawn_pos: Vector3, direction: Vector3) -> void:
	var gib := RigidBody3D.new()
	gib.name = "Gib_%s" % String(kind)
	gib.collision_layer = 1 << 1
	gib.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 5)
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.11
	cs.shape = sphere
	gib.add_child(cs)
	gib.add_child(GoreAnatomy.create_gib_visual(kind, Vector3(0.09, 0.09, 0.09)))
	gib.mass = 0.85
	gib.linear_damp = 0.35
	if not GorePool.register_gib(gib):
		gib.free()
		return
	gib.global_position = spawn_pos
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	gib.apply_central_impulse(dir * 11.0 + Vector3.UP * 6.5 + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0)))
	gib.angular_velocity = Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))


func is_dismembered(bone: StringName) -> bool:
	return detached.has(bone)


func get_detached_count() -> int:
	return detached.size()


func _nearest_bone_to_position(world_pos: Vector3) -> StringName:
	var best: StringName = BONE_CHEST
	var best_dist: float = INF
	for bone: StringName in bone_hitboxes.keys():
		var area: Area3D = bone_hitboxes[bone]
		if area == null or not is_instance_valid(area):
			continue
		if detached.has(bone):
			continue
		var d: float = area.global_position.distance_squared_to(world_pos)
		if d < best_dist:
			best_dist = d
			best = bone
	return best


func get_health() -> float:
	return health


func is_dead() -> bool:
	return dead
