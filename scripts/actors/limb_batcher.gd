class_name LimbBatcher
extends RefCounted
## Bündelt die Koerperteile eines Humanoiden zu EINEM MultiMeshInstance3D.
##
## Ausgangslage: jeder NPC bestand aus 13 MeshInstance3D (ein BoxMesh pro
## Knochen). Im Benchmark mit 18 NPCs waren das 234 Draw Calls — der groesste
## Einzelposten des Frames, mehr als die ganze Stadt (83).
##
## Warum MultiMesh und kein Skin-Mesh?
##   Ein geskinntes Mesh waere der klassische Weg, haengt aber an der
##   BoneAttachment-Kette und am PhysicalBoneSimulator. Genau die wird hier
##   gebraucht (Ragdoll + Dismemberment). Ein MultiMesh mit Identity-Skeleton
##   und 13 Instanz-Transforms kommt ohne Skin aus: das Skelett treibt nur noch
##   die Transforms, das Mesh wird daraus jeden Frame neu geschrieben.
##
## Kosten: 1 Draw Call pro NPC statt 13. Der Preis ist ein Transform-Update pro
## Frame fuer jeden lebenden NPC (13 set_instance_transform-Aufrufe). Bei
## NPC_CULL_DISTANCE = 55 m und 18 NPCs ist das deutlich billiger als 234 Draw
## Calls, aber es ist CPU-Arbeit — deshalb wird bei weiter entfernten NPCs
## nicht mehr geschrieben (Culling macht die Distanz-Abschaltung).

## Reihenfolge der Instanzen im MultiMesh. Sie ist die Identitaet der Instanz:
## Index i gehoert immer zu BONES[i]. Aenderungen hier brechen das Batching.
const BONES: Array[StringName] = [
	&"pelvis", &"spine", &"chest", &"neck", &"head",
	&"upperarm_l", &"upperarm_r", &"forearm_l", &"forearm_r",
	&"thigh_l", &"thigh_r", &"shin_l", &"shin_r",
]

## Wie stark die Instanz geschrumpft wird, wenn ein Knochen abgetrennt ist.
## 0.001 waere "unsichtbar", aber MultiMesh hat kein per-Instanz-visible; eine
## Skalierung auf null kann bei manchen Treibern NaN-Normalen erzeugen.
const DETACHED_SCALE: float = 0.001

var multimesh: MultiMesh = null
var instance: MultiMeshInstance3D = null
var _skeleton: Skeleton3D = null
var _bone_index: Dictionary = {}   ## StringName -> MultiMesh-Instanzindex
var _local_offset: Dictionary = {} ## StringName -> Vector3 (Restposition)
var _hidden: Dictionary = {}       ## StringName -> true (abgetrennt)
var _last_transforms: Array[Transform3D] = []


## Baut das MultiMesh fuer ein Skelett. `box_mesh` muss die gemeinsame Box sein
## (gleiche Groesse fuer alle Instanzen, Skalierung kommt aus dem Transform).
static func create(skeleton: Skeleton3D, box_mesh: Mesh, material: Material) -> LimbBatcher:
	if skeleton == null or box_mesh == null:
		return null
	var b := LimbBatcher.new()
	b._skeleton = skeleton
	b.multimesh = MultiMesh.new()
	b.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	b.multimesh.mesh = box_mesh
	b.multimesh.instance_count = LimbBatcher.BONES.size()
	b.multimesh.visible_instance_count = -1
	b.instance = MultiMeshInstance3D.new()
	b.instance.name = "Limbs"
	b.instance.multimesh = b.multimesh
	b.instance.material_override = material
	b.instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return b


func register_bone(bone: StringName, inst_index: int, rest_offset: Vector3) -> void:
	_bone_index[bone] = inst_index
	_local_offset[bone] = rest_offset


## Berechnet den Instanz-Transform eines Knochens. Einzige Quelle der Wahrheit
## fuer sync() UND fuer Tests: der MultiMesh-Puffer selbst ist GPU-seitig
## gepuffert (set_instance_transform wird erst im naechsten Frame lesbar), also
## darf ein Test nicht ueber get_instance_transform() pruefen.
func transform_for(bone: StringName) -> Transform3D:
	if multimesh == null or _skeleton == null or not is_instance_valid(_skeleton):
		return Transform3D.IDENTITY
	var bone_idx: int = _skeleton.find_bone(String(bone))
	if bone_idx < 0:
		return Transform3D.IDENTITY
	var pose: Transform3D = _skeleton.get_bone_global_pose(bone_idx)
	if _hidden.has(bone):
		# MultiMesh hat kein per-Instanz-"visible": Abtrennung ueber Skalierung.
		return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * DETACHED_SCALE), pose.origin)
	# WICHTIG: get_bone_global_pose() liefert bereits die Ruheposition des
	# Knochens relativ zum Skeleton3D. Die Ruheposition darf NICHT ein zweites
	# Mal addiert werden, sonst liegen alle Teile uebereinander.
	return Transform3D(pose.basis * _scale_for(bone), pose.origin)


## Schreibt alle Instanz-Transforms neu. Wird pro Frame aufgerufen.
func sync() -> void:
	if multimesh == null or _skeleton == null:
		return
	if not is_instance_valid(_skeleton):
		return
	if _last_transforms.size() != BONES.size():
		_last_transforms.resize(BONES.size())
	for i in BONES.size():
		var bone: StringName = BONES[i]
		var inst: int = int(_bone_index.get(bone, -1))
		if inst < 0 or _skeleton.find_bone(String(bone)) < 0:
			continue
		var xform: Transform3D = transform_for(bone)
		# Nur schreiben, wenn sich wirklich etwas geaendert hat: ein
		# MultiMesh-Transform-Update kostet einen CPU-Upload pro Frame.
		if _last_transforms[i].is_equal_approx(xform):
			continue
		_last_transforms[i] = xform
		multimesh.set_instance_transform(inst, xform)


var _scales: Dictionary = {}  ## StringName -> Basis mit Knochengroesse


func set_bone_scale(bone: StringName, size: Vector3, base_size: Vector3) -> void:
	var s := Vector3(
		size.x / maxf(base_size.x, 0.0001),
		size.y / maxf(base_size.y, 0.0001),
		size.z / maxf(base_size.z, 0.0001)
	)
	_scales[bone] = Basis.IDENTITY.scaled(s)


func _scale_for(bone: StringName) -> Basis:
	return _scales.get(bone, Basis.IDENTITY)


## Blendet eine Instanz aus (Abtrennung). Wird ueber sync() geschrieben.
func hide_bone(bone: StringName) -> void:
	_hidden[bone] = true


func show_all_bones() -> void:
	_hidden.clear()
	sync()


func is_hidden(bone: StringName) -> bool:
	return _hidden.has(bone)


func instance_index(bone: StringName) -> int:
	return int(_bone_index.get(bone, -1))


func visible_instance_count() -> int:
	return BONES.size() - _hidden.size()
