class_name HumanoidActor
extends CharacterBody3D
## Humanoid-NPC mit Ragdoll, Health und vollstaendigem Postal-2-Dismemberment.
##
## Skelett-Struktur (bewusst 13 Kernelemente, KEINE Finger):
##   pelvis -> spine -> chest -> neck -> head
##                        -> upperarm_l/r -> forearm_l/r
##                        -> thigh_l/r -> shin_l/r -> foot_l/r -> toe_l/r
##
## Warum ein manuell aufgebautes Skelett statt Quaternius-Rig?
##   Quaternius-Figuren (CC0) haben ein stark vereinfachtes Rig, dessen
##   PhysicalBone3D-Konvertierung in Godot unvollstaendige Endknochen erzeugt.
##   Der Auftrag verlangt ausdruecklich die manuelle Ergaenzung fehlender
##   Endknochen. Hier wird das Skelett komplett deterministisch erzeugt:
##   identische Knochennamen fuer Meshes, Hitboxen, PhysicalBones und Gibs.
##   Ein optionaler GLB-Skin (Quaternius, CC0) kann spaeter meshes ersetzen,
##   ohne dass die Ragdoll-/Dismemberment-Logik angefasst werden muss.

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
	# Beinkette auf echte Anatomie bei 1,75 m Koerpergroesse: Huefte 0,90,
	# Knie 0,47, Knoechel 0,075 ueber dem Boden.
	#
	# Vorher standen hier -0,06/-0,22/-0,30, zusammen also nur 0,58 m statt
	# 0,83 m. Das Knie lag bei 0,67 m (echt 0,47) und der Fuss bei 0,37 m —
	# die Figur schwebte 0,35 m ueber dem Boden, waehrend die Kapsel sauber
	# aufstand. Genau das war der offene Foot-IK-Punkt aus ROADMAP 0a: es war
	# keine fehlende IK, sondern eine zu kurze Beinkette. Der Test hat den
	# Ist-Zustand korrekt festgehalten ("tiefster Fuss 0,358 m, noch NICHT
	# auf dem Boden"), die Ursache stand aber nirgends.
	#
	# `anim_retarget` misst die Kettenlaengen aus dem Skelett, die Fusshoehen
	# und der Hub skalieren also automatisch mit.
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


## Echtes Modell an das Skelett haengen.
##
## Das Modell ersetzt die Boxen optisch, aber **nicht** die Logik: die
## 13 BoxInstanzen im `LimbBatcher` bleiben bestehen (sie sind die
## Ragdoll-/Dismemberment-Darstellung und werden bei `dismember()` gebraucht),
## werden aber unsichtbar geschaltet, sobald ein Modell da ist. So bleibt jeder
## bestehende Test und jede Kollisionsabfrage gueltig.
func _build_modell() -> void:
	var cm: GDScript = load("res://scripts/actors/character_model.gd")
	if cm == null:
		return
	var fid: String = figur_id
	if fid.is_empty():
		fid = String(cm.call("figur_fuer_seed", get_instance_id()))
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
	# Godot 4.7 bindet die Gelenkgrenzen als Properties "joint_constraints/*"
	# (Cone-Twist: swing_span/twist_span, Hinge: angular_limit_lower/upper).
	# Die frueheren JointLimits-JointConstraints-Objekte existieren ab 4.4+ nicht
	# mehr als eigene Klasse -> Selbstheilung statt toter API.
	var name_str: String = String(bone)
	var is_limb: bool = name_str.begins_with("upperarm") or name_str.begins_with("thigh")
	var is_elbow: bool = name_str.begins_with("forearm") or name_str.begins_with("shin")
	pb.set("joint_offset", Transform3D(Basis.IDENTITY, BONE_LAYOUT[bone]["offset"] as Vector3))
	# Achtung: PhysicalBone3D hat in 4.7 KEIN 'joint_axis'-Property (frueher gab es
	# eine Achse pro Typ). Die Gelenkausrichtung laeuft ueber 'joint_rotation'.
	if is_elbow:
		# Ellenbogen/Knie: Scharnier mit klarer Grenze.
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
		pb.set("joint_rotation", Vector3(0.0, 0.0, PI * 0.5))
		pb.set("joint_constraints/angular_limit_enabled", true)
		pb.set("joint_constraints/angular_limit_lower", -110.0)
		pb.set("joint_constraints/angular_limit_upper", 5.0)
	elif is_limb:
		# Schulter/Huefte: Kegel (Cone-Twist).
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_rotation", Vector3(0.0, 0.0, PI * 0.5))
		pb.set("joint_constraints/swing_span", 80.0)
		pb.set("joint_constraints/twist_span", 60.0)
	else:
		# Wirbel/Hals: eng gefuehrter Kegel.
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_constraints/swing_span", 32.0)
		pb.set("joint_constraints/twist_span", 30.0)
	pb.can_sleep = true
	pb.linear_damp = 0.6
	pb.angular_damp = 1.2


# ------------------------------------------------------------------ Animation
## Zustandsmaschine aufsetzen. Kein `AnimationTree`: siehe `locomotion_state.gd`.
func _setup_animation() -> void:
	loco = LocomotionState.new(catalog())
	loco.variant = walk_variant
	# Phase zufaellig versetzen: ohne das liefen alle Figuren im Gleichschritt,
	# was auf einer belebten Strasse sofort auffaellt.
	_anim_phase = randf() * TAU
	for bone: StringName in BONE_LAYOUT.keys():
		var idx: int = skeleton.find_bone(String(bone))
		if idx >= 0:
			_rest_pose[bone] = skeleton.get_bone_pose_rotation(idx)


## Echte Clips anbinden. Bewusst optimistisch und ohne Fehler: fehlt die Datei
## (THIN-REPO: `assets/` ist nicht eingecheckt) oder passt das Rig nicht, bleibt
## `retarget` null und `_update_animation()` nimmt wie bisher die prozedurale
## Pose. Kein Sonderfall im Spiel, kein Absturz auf einem Rechner ohne Assets.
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
##
## Zwei Dinge muessen jeden Frame passieren, damit eine Figur nicht steif
## dasteht:
##   1. Die Knochen-Globalposen des Spielskeletts auf das Modell-Skelett
##      uebertragen (`knochen_uebernehmen`). Das Spielskelett wird von
##      `_apply_pose()`, von Clips und von den PhysicalBones bewegt — das
##      Modell hat keine eigene Quelle.
##   2. Den Clip zum Zustand abspielen (`spiele_zustand`). Das Modell bringt
##      10 Clips mit; ohne diesen Aufruf bleibt es in seiner A-Pose stehen.
##
## Ohne Modell (Thin-Repo) ist das ein leerer Aufruf.
func _sync_modell() -> void:
	if modell == null:
		return
	# Erst den Clip setzen, dann entscheiden: laeuft ein Clip, treibt der
	# AnimationPlayer das Modell-Skelett selbst (es haengt per
	# BoneAttachment am Spielknochen und folgt der Bewegung). Nur wenn kein
	# Clip laeuft — Ragdoll, Tod, Zustand ohne Gegenstueck — werden die
	# Spielposen uebertragen. Beides gleichzeitig ueberschreibt sich und
	# liess die Figur 30x zu schnell laufen (gemessen: ein Schritt pro Frame).
	if anim_state != "":
		modell.spiele_zustand(anim_state)
	if modell.braucht_knochen_sync():
		modell.knochen_uebernehmen()


## Bewegung auf das Skelett uebertragen. Wird jeden Physik-Frame nach
## `move_and_slide()` gerufen.
##
## Solange keine echten Clips geladen sind (`assets/animations/` fehlt), laeuft
## die prozedurale Variante — die Figur geht sichtbar, statt steif zu gleiten.
## Mit Clips uebernimmt der `AnimationPlayer`; die Zustandslogik bleibt
## dieselbe, deshalb aendert sich hier nur `_apply_skeletal()`.
func _update_animation(delta: float) -> void:
	# `simulator.active` NICHT abfragen: der PhysicsBoneSimulator ist in Godot
	# 4.7 schon im Ruhezustand `active == true` (gemessen), nur seine Kinder
	# sind `inactive`. Die Abfrage liess die Animation also grundsaetzlich
	# aus — die Figuren standen still, obwohl die Zustandsmaschine lief.
	# Zustand kennt das Projekt selbst: `ragdoll_active`.
	# Das sichtbare Modell haengt am Spielskelett und muss in JEDEM Fall
	# mitlaufen — auch im Ragdoll, denn genau dann bewegen sich die
	# PhysicalBones physikalisch und das Modell soll folgen.
	_sync_modell()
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
			# Freie Flaeche (Hof, Park, Platz-Innenraum) — direkt hinlaufen.
			_wander_target = candidate
		else:
			# In der Wand gelandet. `nearest_street_point()` gab hierfrueher DIE
			# EIGENE POSITION zurueck -> Distanz 0 -> Geschwindigkeit 0.
			# Gemessen bewegte sich keiner der 18 Buerger.
			#
			# Zwei Ziele zur Wahl, gewichtet: Buerger laufen in Berlin zu 70 %
			# auf dem Gehweg und zu 30 % ueber die Fahrbahn (ueberquerend).
			# Ohne die Gewichtung klebten alle an der Gehwegkante, das sah
			# gestellt aus; ohne den Gehweg-Anteil lief die ganze Stadt auf
			# der Strasse.
			if randf() < SIDEWALK_WANDER_SHARE:
				_wander_target = WorldBuilder.sidewalk_point_near(global_position)
			else:
				_wander_target = WorldBuilder.street_point_near(
					global_position, 6.0, 18.0, Vector3(cos(angle), 0, sin(angle)))
			# Faellt das Gehwegziel auf die Fahrbahn zurueck (Bruecke, Fluss),
			# nimmt der Buerger den Strassenweg.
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
		if randf() < 0.25:
			var world_pos: Vector3 = bone_world_position(bone)
			GorePool.spawn_decal(world_pos, Vector3.UP, randf_range(0.35, 0.7))


## Baut die Stumpf-Kappe eines Knochens beim ersten Bedarf (Abtrennung).
## Frueher wurde sie fuer alle 13 Knochen in _build_bone_meshes() angelegt und
## unsichtbar geschaltet — das waren 13 unnoetige MeshInstance3D pro NPC.
func _ensure_stump_mesh(parent_bone: StringName) -> MeshInstance3D:
	var existing: MeshInstance3D = _stump_meshes.get(parent_bone, null)
	if existing != null and is_instance_valid(existing):
		return existing
	var layout: Dictionary = BONE_LAYOUT.get(parent_bone, {})
	if layout.is_empty():
		return null
	var size: Vector3 = layout["size"]
	var stump := MeshInstance3D.new()
	stump.name = "Stump_%s" % String(parent_bone)
	var sphere := SphereMesh.new()
	sphere.radius = maxf(size.x, maxf(size.y, size.z)) * 0.9
	sphere.height = sphere.radius * 1.5
	stump.mesh = sphere
	stump.material_override = _stump_material()
	stump.visible = true
	# Die Kappe haengt am Knochen selbst (nicht am Kind), damit sie der
	# Ragdoll-Bewegung folgt.
	var bone_idx: int = skeleton.find_bone(String(parent_bone))
	var attach: BoneAttachment3D = null
	for c in skeleton.get_children():
		if c is BoneAttachment3D and (c as BoneAttachment3D).bone_idx == bone_idx:
			attach = c as BoneAttachment3D
			break
	if attach == null:
		attach = BoneAttachment3D.new()
		attach.name = "Attach_%s" % String(parent_bone)
		attach.bone_idx = bone_idx
		skeleton.add_child(attach)
	attach.add_child(stump)
	# Distanz-Culling wie beim Koerper, sonst reisst die Draw-Call-Bilanz
	# genau dann, wenn eine Abtrennung passiert.
	stump.visibility_range_end = 55.0
	stump.visibility_range_end_margin = 8.0
	_stump_meshes[parent_bone] = stump
	return stump


# ------------------------------------------------------------------ Schaden
func apply_hit(info: Dictionary) -> void:
	if dead:
		# Nach dem Tod treffen Schuesse die Ragdoll -> zusaetzlicher Impuls.
		var bone: StringName = _nearest_bone_to_position(info.get("position", global_position))
		_impulse_bone(bone, info.get("direction", Vector3.UP), 4.0)
		return
	var damage: float = float(info.get("damage", 0.0))
	_last_attacker = info.get("attacker", null)
	health -= damage
	damaged.emit(damage, StringName(info.get("source", &"unknown")))
	var hit_pos: Vector3 = info.get("position", global_position)
	var dir: Vector3 = info.get("direction", Vector3.UP)
	var bone: StringName = _nearest_bone_to_position(hit_pos)
	# Blutspritzer + Fontäne
	GorePool.spawn_decal(hit_pos + dir * -0.4, -dir, randf_range(0.6, 1.4))
	GorePool.spawn_blood_burst(hit_pos, dir, clampf(damage / 30.0, 0.4, 2.0))
	AudioDirector.play_at(&"flesh", hit_pos, 0.8, randf_range(0.9, 1.15))
	if health <= 0.0:
		die(dir, info)
		if bool(info.get("dismember", false)):
			dismember(bone, dir)
		return
	# Nicht toedlich, aber hart genug: umwerfen statt stehen lassen. Nur ab
	# einem gewissen Schaden, sonst zuckt die Figur bei jedem Streifschuss.
	if damage >= 12.0:
		knock_down(dir, info)
	var wants_dismember: bool = bool(info.get("dismember", false))
	if wants_dismember and damage >= dismember_threshold_damage * 0.5:
		dismember(bone, dir)
	elif damage >= dismember_threshold_damage and randf() < 0.25:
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
	if not ragdoll_active and not force:
		return false
	if simulator != null:
		simulator.physical_bones_stop_simulation()
	ragdoll_active = false
	knocked_down = false
	_stun_t = 0.0
	dead = false
	if health <= 0.0:
		health = maxf(max_health * 0.25, 1.0)
	# Knochen in die Ruhepose zurueck, sonst steht die Figur mit Ragdoll-
	# Gliedmassen da (gemessen: Arme blieben nach dem Stoppen haengen).
	reset_animation_pose()
	if capsule != null:
		capsule.disabled = false
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	# Auf den Boden setzen, nicht in die Luft: Die Wurzel bleibt waehrend des
	# Ragdolls stehen, die Knochen sind aber weggelaufen.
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
	# CharacterBody3D-Kapsel deaktivieren, damit sie die Ragdoll nicht blockiert.
	if capsule != null:
		capsule.disabled = true
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_set_collision_disabled_recursive(self)
	simulator.physical_bones_start_simulation()
	ragdoll_active = true
	# Impuls erst nach einem Physik-Frame anwenden (Bones muessen initialisiert sein).
	_apply_post_spawn_impulse(direction, info)
	if is_police:
		GameState.escalate_wanted(2)
	else:
		GameState.escalate_wanted(1)
	died.emit(self)


func _apply_post_spawn_impulse(direction: Vector3, info: Dictionary) -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.physics_frame
	if not is_instance_valid(self):
		return
	var strength: float = float(info.get("impulse", 26.0))
	var bone: StringName = _nearest_bone_to_position(info.get("position", global_position))
	_impulse_bone(bone, direction, strength)


func _impulse_bone(bone: StringName, direction: Vector3, strength: float) -> void:
	var pb: PhysicalBone3D = bone_bones.get(bone, null)
	if pb == null or not is_instance_valid(pb) or not pb.is_inside_tree():
		return
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	pb.apply_central_impulse(dir * strength * pb.mass)


## Deaktiviert die Kapsel-Hitboxen (CombatHitboxes) nach dem Tod — aber NICHT
## die Formen der Ragdoll-Knochen.
##
## Vorher wurden ALLE CollisionShape3D unter dem Actor abgeschaltet, auch die
## der 13 PhysicalBone3D. Startete dann der PhysicalBoneSimulator, fielen die
## Knochen durch die Welt (gemessen: tiefster Knochen bei y = -21 m, 13 von 13
## unter dem Boden). Sichtbar wurde das erst, nachdem die Welt ueberhaupt
## Kollision hatte.
func _set_collision_disabled_recursive(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionShape3D and child != capsule:
			# Formen unterhalb eines PhysicalBone3D gehoeren zur Ragdoll und
			# muessen aktiv bleiben, damit die Leiche auf dem Boden liegt.
			if not (child.get_parent() is PhysicalBone3D):
				(child as CollisionShape3D).disabled = true
		_set_collision_disabled_recursive(child)


# -------------------------------------------------------------- Dismemberment
## Trennt den angegebenen Knochen: Mesh unsichtbar, Stumpf sichtbar,
## Gib-RigidBody mit Blutfontäne, bleibender Schaden ueber Zeit.
func dismember(bone: StringName, direction: Vector3 = Vector3.UP) -> bool:
	if detached.has(bone):
		return false
	var layout: Dictionary = BONE_LAYOUT.get(bone, {})
	if layout.is_empty() or not bool(layout.get("detachable", false)):
		# Nicht abtrennbare Knochen (Pelvis/Neck): nur starker Blutverlust.
		_bleed_timers[bone] = 6.0
		return false
	if String(bone) == String(BONE_HEAD) and not dead:
		# Enthauptung ist immer toedlich.
		health = 0.0
	detached[bone] = true
	# 1) Knochen-Instanz ausblenden (Vorgabe: Mesh verschwindet, Hitbox tot).
	#    Beim MultiMesh geschieht das ueber eine Skalierung auf ~0, weil es
	#    kein per-Instanz-"visible" gibt; sync() schreibt den Transform.
	if _limbs != null:
		_limbs.hide_bone(bone)
		_limbs.sync()
	var hitbox: Area3D = bone_hitboxes.get(bone, null)
	if hitbox != null and is_instance_valid(hitbox):
		hitbox.set_deferred(&"monitorable", false)
		for c in hitbox.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred(&"disabled", true)
	# 2) Stumpf-Kappe am Elternknochen anlegen/sichtbar schalten.
	var parent_bone: StringName = StringName(layout.get("parent", &"chest"))
	var stump: MeshInstance3D = _ensure_stump_mesh(parent_bone)
	if stump != null and is_instance_valid(stump):
		stump.visible = true
	# 3) Gib als RigidBody3D spawnen (budgetiert ueber GorePool).
	_spawn_gib(bone, direction)
	# 4) Dauerblutung am Stumpf.
	_bleed_timers[parent_bone] = 14.0
	AudioDirector.play_at(&"dismember", global_position, 1.0, randf_range(0.9, 1.1))
	GorePool.spawn_blood_burst(global_position + Vector3.UP * 1.2, direction, 1.6)
	dismembered.emit(bone)
	if not dead:
		# Verlust eines Gliedes ist ein schwerer Treffer. Enthauptung (health = 0
		# oben) toetet sofort: Ragdoll startet, Actor bleibt nicht "leblos stehen".
		if health <= 0.0:
			die(direction, {"impulse": 18.0, "position": global_position + Vector3.UP})
		else:
			health = maxf(health - 22.0, 1.0)
	return true


func _spawn_gib(bone: StringName, direction: Vector3) -> void:
	var layout: Dictionary = BONE_LAYOUT[bone]
	var size: Vector3 = layout["size"]
	var gib := RigidBody3D.new()
	gib.name = "Gib_%s" % String(bone)
	gib.collision_layer = 1 << 1  # wie Props (Layer 2) -> kollidiert mit Welt & Charakteren
	gib.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 5)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size * 2.0
	cs.shape = box
	gib.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh_box := BoxMesh.new()
	mesh_box.size = size * 2.0
	mi.mesh = mesh_box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.12, 0.10)
	mat.roughness = 0.4
	mi.material_override = mat
	gib.add_child(mi)
	var spawn_pos: Vector3 = bone_world_position(bone)
	gib.mass = 1.4
	gib.linear_damp = 0.4
	# Registrierung im Pool: gib dem Pool den Node vor dem Einhaengen.
	if not GorePool.register_gib(gib):
		gib.free()
		return
	gib.global_position = spawn_pos
	var dir: Vector3 = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	gib.apply_central_impulse(dir * 14.0 + Vector3.UP * 6.0)
	# Blutfahne hinterher.
	GorePool.spawn_decal(spawn_pos, Vector3.UP, randf_range(0.5, 1.0))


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
