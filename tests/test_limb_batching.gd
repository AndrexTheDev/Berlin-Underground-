extends GutTest
## Abnahme-Test: die Koerperteile eines NPC werden zu EINEM Draw Call gebuendelt.
##
## Vorher: 13 MeshInstance3D pro NPC x 18 NPCs = 234 Draw Calls (groesster
## Einzelposten des Frames, mehr als die ganze Stadt mit 83).
## Nachher: 1 MultiMeshInstance3D pro NPC = 18.
##
## Der Test prueft nicht nur die Anzahl, sondern dass die Instanz-Transforms
## wirklich den Knochen folgen — sonst waere der NPC unsichtbar oder falsch
## zusammengesetzt, und der Draw-Call-Gewinn waere wertlos.

var _actor: HumanoidActor


func before_each() -> void:
	_actor = HumanoidActor.new()
	add_child_autofree(_actor)
	await get_tree().process_frame


func _limb_mesh() -> MultiMeshInstance3D:
	if _actor == null or _actor.skeleton == null:
		return null
	for child in _actor.skeleton.get_children():
		if child is MultiMeshInstance3D:
			return child as MultiMeshInstance3D
	return null


func test_body_is_a_single_multimesh_instead_of_thirteen_meshes() -> void:
	var mmi: MultiMeshInstance3D = _limb_mesh()
	assert_not_null(mmi, "Koerper haengt als MultiMeshInstance3D am Skelett")
	if mmi == null:
		return
	assert_eq(mmi.multimesh.instance_count, LimbBatcher.BONES.size(),
		"13 Knochen = 13 Instanzen in einem MultiMesh")
	# KEINE einzelnen Koerper-Boxen mehr. Seit dem Umbau auf echte Modelle
	# bringt die Figur aber genau EINE MeshInstance3D mit — die des
	# Charaktermodells (durchgehendes Skinned-Mesh, Scitizia). Erlaubt sind
	# also 0 (kein Modell im Repo) oder 1 (Modell vorhanden), nie 13.
	var body_meshes: int = 0
	for node in _actor.find_children("*", "MeshInstance3D", true, false):
		body_meshes += 1
	assert_between(body_meshes, 0, 1,
		"keine einzelnen Koerper-Boxen (nur das Modell-Mesh, %d gefunden)" % body_meshes)


func test_instance_transforms_follow_bones() -> void:
	# Geprueft wird transform_for() — die Funktion, die sync() in den
	# MultiMesh-Puffer schreibt. Ein Readback ueber get_instance_transform()
	# ist nicht moeglich: MultiMesh ist GPU-seitig gepuffert, geschriebene
	# Transforms werden erst im naechsten Frame lesbar (im Test verifiziert:
	# selbst ein direktes set_instance_transform war sofort wieder Identity).
	var batcher: LimbBatcher = _actor.get("_limbs")
	assert_not_null(batcher, "LimbBatcher vorhanden")
	if batcher == null:
		return
	var worst: float = 0.0
	for bone in LimbBatcher.BONES:
		var idx: int = _actor.skeleton.find_bone(String(bone))
		var expected: Vector3 = _actor.skeleton.get_bone_global_pose(idx).origin
		var actual: Vector3 = batcher.transform_for(bone).origin
		worst = maxf(worst, (expected - actual).length())
	assert_lt(worst, 0.001,
		"jede Instanz sitzt auf ihrem Knochen (max. Abweichung %.4f m)" % worst)


func test_head_instances_sit_above_pelvis() -> void:
	# Plausibilitaetsprobe, die ein vertauschtes Instanz-Mapping aufdeckt:
	# beim Menschen liegt der Kopf ueber dem Becken.
	var batcher: LimbBatcher = _actor.get("_limbs")
	if batcher == null:
		fail_test("LimbBatcher fehlt")
		return
	var head_y: float = batcher.transform_for(&"head").origin.y
	var pelvis_y: float = batcher.transform_for(&"pelvis").origin.y
	assert_gt(head_y, pelvis_y + 0.5,
		"Kopf (%.2f) liegt ueber Becken (%.2f)" % [head_y, pelvis_y])


func test_dismembered_bone_is_scaled_to_near_zero() -> void:
	var batcher: LimbBatcher = _actor.get("_limbs")
	if batcher == null:
		fail_test("LimbBatcher fehlt")
		return
	var before: float = batcher.transform_for(&"forearm_r").basis.get_scale().x
	_actor.dismember(HumanoidActor.BONE_FOREARM_R, Vector3.RIGHT)
	await get_tree().process_frame
	var after: float = batcher.transform_for(&"forearm_r").basis.get_scale().x
	assert_gt(before, 0.0, "Unterarm ist vor der Abtrennung sichtbar skaliert")
	assert_lt(after, 0.01, "abgetrennter Unterarm ist ausgeblendet (Skalierung %.4f)" % after)


func test_bone_world_position_matches_skeleton() -> void:
	# Der Helfer ersetzt den frueheren Zugriff auf das MeshInstance3D und wird
	# von Decals, Gibs und Blutung benutzt.
	_actor.global_position = Vector3(10.0, 1.2, -4.0)
	var head_pos: Vector3 = _actor.bone_world_position(HumanoidActor.BONE_HEAD)
	var pelvis_pos: Vector3 = _actor.bone_world_position(HumanoidActor.BONE_PELVIS)
	assert_almost_eq(head_pos.y, pelvis_pos.y + 1.02, 0.15,
		"Kopf sitzt rund 1 m ueber dem Becken")
	assert_almost_eq(pelvis_pos.x, 10.0, 0.05, "Weltposition beruecksichtigt den Actor")
	assert_almost_eq(head_pos.x, 10.0, 0.12, "Kopf folgt der Weltposition des Actors")
