extends GutTest
## Abnahme: ruhende Strassen-Props werden als MultiMesh gezeichnet.
##
## Vorher kostete jeder sichtbare Prop einen eigenen Draw Call (Benchmark 130,
## davon 16 sichtbare Props einzeln). Jetzt stecken alle ruhenden Props einer
## Art in EINEM MultiMeshInstance3D: gemessen 6 Batches, 15 von 15 sichtbaren
## Props gebatcht, draw_calls_estimate 130 -> 120.

const BATCHER_SCRIPT := "res://scripts/world/prop_batcher.gd"
const CULLER_SCRIPT := "res://scripts/world/prop_culler.gd"

var _world: Node3D
var _player: Node3D
var _batcher: Node
var _culler: Node


func before_each() -> void:
	_world = Node3D.new()
	add_child_autofree(_world)
	_player = Node3D.new()
	_world.add_child(_player)
	_player.global_position = Vector3.ZERO
	_batcher = load(BATCHER_SCRIPT).new()
	_world.add_child(_batcher)
	_batcher.call("set_process", false)
	_culler = load(CULLER_SCRIPT).new()
	_world.add_child(_culler)
	_culler.call("setup", _player)
	(_culler as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_batcher.call("attach_culler", _culler)
	_culler.call("attach_batcher", _batcher)


func after_each() -> void:
	if is_instance_valid(_batcher):
		_batcher.call("reset")


func _make_prop(pos: Vector3, id: StringName = &"crate", size: Vector3 = Vector3.ONE, resting: bool = true) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	prop.prop_id = id
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = StandardMaterial3D.new()
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	prop.add_child(cs)
	_world.add_child(prop)
	prop.global_position = pos
	prop.freeze = resting
	return prop


func _own_mesh_visible(prop: PhysicsProp3D) -> bool:
	for mi: Node in prop.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).visible:
			return true
	return false


## Der Instanz-Puffer liegt im RenderingServer und ist headless nicht
## zuruecklesbar (get_instance_transform liefert dort die Identitaet, gemessen).
## Der Batcher merkt sich deshalb, was er geschrieben hat.
func _instance_transform(prop: PhysicsProp3D) -> Transform3D:
	return _batcher.call("written_transform", prop) as Transform3D


func test_resting_props_of_one_kind_collapse_into_one_batch() -> void:
	var props: Array[PhysicsProp3D] = []
	for i in 5:
		props.append(_make_prop(Vector3(float(i) * 3.0, 0.5, 0.0)))
	await get_tree().physics_frame
	var batched: int = int(_batcher.call("scan"))
	assert_eq(batched, 5, "Alle fuenf ruhenden Kisten werden gebatcht")
	assert_eq(int(_batcher.call("batched_group_count")), 1,
		"Fuenf Kisten = EIN MultiMesh (fuenf Props = ein Draw Call)")
	assert_eq(int(_batcher.call("live_instance_total")), 5, "Fuenf belegte Slots")
	for prop in props:
		assert_true(bool(_batcher.call("is_batched", prop)), "Prop gilt als gebatcht")
		assert_false(_own_mesh_visible(prop),
			"Eigene MeshInstance3D ist aus (sonst zwei Draw Calls fuer ein Objekt)")


func test_different_kinds_get_separate_batches() -> void:
	_make_prop(Vector3(0, 0.5, 0), &"crate")
	_make_prop(Vector3(3, 0.5, 0), &"crate")
	_make_prop(Vector3(6, 0.5, 0), &"barrel")
	await get_tree().physics_frame
	_batcher.call("scan")
	assert_eq(int(_batcher.call("batched_group_count")), 2,
		"Zwei Arten = zwei Batches (Material ist je Art verschieden)")


func test_batch_transform_follows_prop_position_and_size() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3(4, 0.5, -7), &"sign", Vector3(0.9, 1.6, 0.1))
	await get_tree().physics_frame
	# Ein eingefrorener Koerper setzt freeze nur ueber den Static-Modus; der
	# Batcher prueft `sleeping` ODER `freeze`, aber nach EINEM Physik-Frame ist
	# der Koerper im Test noch wach und wuerde korrekt nicht gebatcht.
	prop.freeze = true
	assert_eq(int(_batcher.call("scan")), 1, "Vorbedingung: der Prop wird gebatcht")
	var xf: Transform3D = _instance_transform(prop)
	assert_almost_eq(xf.origin.x, 4.0, 0.01, "X-Position der Instanz folgt dem Prop")
	assert_almost_eq(xf.origin.z, -7.0, 0.01, "Z-Position der Instanz folgt dem Prop")
	var scale: Vector3 = xf.basis.get_scale()
	# Die MultiMesh nutzt eine Einheits-Box, die Groesse steckt im Transform.
	assert_almost_eq(scale.x, 0.9, 0.01, "Breite steckt im Transform")
	assert_almost_eq(scale.y, 1.6, 0.01, "Hoehe steckt im Transform")


func test_awake_prop_is_never_batched() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3(0, 0.5, 0), &"crate", Vector3.ONE, false)
	prop.linear_velocity = Vector3(9, 0, 0)
	await get_tree().physics_frame
	_batcher.call("scan")
	assert_false(bool(_batcher.call("is_batched", prop)),
		"Fliegender Prop bleibt Einzel-Mesh (die Kopie wuerde nachziehen)")
	assert_true(_own_mesh_visible(prop), "Sein eigenes Mesh bleibt sichtbar")


func test_carried_prop_leaves_the_batch() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3(0, 0.5, 0))
	await get_tree().physics_frame
	_batcher.call("scan")
	assert_true(bool(_batcher.call("is_batched", prop)), "Vorbedingung: gebatcht")
	# Aufheben: der Prop muss wieder als echter Koerper gezeichnet werden.
	prop.carried = true
	_batcher.call("sync_now")
	assert_false(bool(_batcher.call("is_batched", prop)),
		"Getragener Prop wird aus dem Batch genommen")
	assert_true(_own_mesh_visible(prop), "Eigenes Mesh wieder an")


func test_culled_prop_is_not_rebatched() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3(0, 0.5, -200))
	await get_tree().physics_frame
	_culler.call("step")
	assert_true(bool(_culler.call("is_culled", prop)), "Vorbedingung: Culler hat ihn aus")
	assert_eq(int(_batcher.call("scan")), 0,
		"Der Culler ist die Autoritaet: ausgeblendete Props werden nicht gebatcht")
	assert_false(bool(_batcher.call("is_batched", prop)),
		"Sonst wuerde die MultiMesh ihn wieder sichtbar machen (Ping-Pong)")


func test_culling_a_batched_prop_removes_it_from_the_batch() -> void:
	var near: PhysicsProp3D = _make_prop(Vector3(10, 0.5, 0))
	await get_tree().physics_frame
	_batcher.call("scan")
	assert_true(bool(_batcher.call("is_batched", near)), "Vorbedingung: gebatcht")
	# Spieler geht weg: jetzt muss der Prop verschwinden, nicht im Batch bleiben.
	near.global_position = Vector3(10, 0.5, -200)
	assert_eq(int(_culler.call("step")), 1, "Der Culler blendet ihn aus")
	assert_false(bool(_batcher.call("is_batched", near)),
		"Gebatchter Prop wird beim Culling aus dem Batch genommen")
	assert_false(_own_mesh_visible(near), "Mesh bleibt aus")


func test_empty_batch_is_kept_without_drawing() -> void:
	# Gegen Node-Churn: der Culler blendet im Sekundentakt ein/aus. Frueher
	# wurde der leere Batch zerstoert und im naechsten Frame neu erzeugt
	# (gemessen: 24 statt 6 Batch-Knoten im Benchmark).
	var prop: PhysicsProp3D = _make_prop(Vector3(0, 0.5, 0))
	await get_tree().physics_frame
	prop.freeze = true
	_batcher.call("scan")
	assert_eq(int(_batcher.call("batched_group_count")), 1, "Ein Batch")
	_batcher.call("unbatch", prop)
	assert_eq(int(_batcher.call("batched_group_count")), 1,
		"Der leere Batch bleibt stehen (kein Knoten-Churn)")
	assert_eq(int(_batcher.call("instance_count_total")), 0, "zeichnet aber keine Instanz")
	# Und er nimmt den Prop ohne neuen Knoten wieder auf.
	_batcher.call("scan")
	assert_eq(int(_batcher.call("live_instance_total")), 1, "Wiederaufnahme im selben Knoten")
	assert_eq(int(_batcher.call("batched_group_count")), 1, "immer noch genau ein Knoten")


func test_dead_prop_releases_its_slot() -> void:
	var keep: PhysicsProp3D = _make_prop(Vector3(0, 0.5, 0))
	var dying: PhysicsProp3D = _make_prop(Vector3(3, 0.5, 0))
	await get_tree().physics_frame
	_batcher.call("scan")
	assert_eq(int(_batcher.call("live_instance_total")), 2, "Zwei belegte Slots")
	dying.queue_free()
	await get_tree().process_frame
	# queue_free() gibt die Node erst frei; die Buchhaltung des Batchers haengt
	# an der Instanz-ID, deshalb ist ein echter Frame + eine Pruefung noetig.
	await get_tree().process_frame
	_batcher.call("sync_now")
	if int(_batcher.call("instance_count_total")) != 1:
		_batcher.call("sync_now")
	assert_eq(int(_batcher.call("live_instance_total")), 1,
		"Der tote Prop gibt seinen Slot frei (keine Leiche im Puffer)")
	assert_eq(int(_batcher.call("instance_count_total")), 1,
		"Die Leerstelle am Ende wird abgeschnitten, nicht nur auf Skalierung 0 gesetzt")
	assert_true(bool(_batcher.call("is_batched", keep)), "Der lebende bleibt gebatcht")


func test_reset_restores_every_mesh_and_drops_all_batches() -> void:
	var props: Array[PhysicsProp3D] = []
	for i in 3:
		props.append(_make_prop(Vector3(float(i) * 2.0, 0.5, 0)))
	await get_tree().physics_frame
	_batcher.call("scan")
	assert_eq(int(_batcher.call("batched_group_count")), 1, "Vorbedingung: ein Batch")
	_batcher.call("reset")
	for prop in props:
		assert_true(_own_mesh_visible(prop), "reset() schaltet jedes eigene Mesh an")
		assert_false(bool(_batcher.call("is_batched", prop)), "reset() loest die Bindung")
	# Leere Batches bleiben als Knoten stehen (sie kosten keinen Draw Call, weil
	# `visible_instance_count = 0`), aber keine Instanz ist mehr belegt.
	assert_eq(int(_batcher.call("live_instance_total")), 0, "Keine belegte Instanz mehr")
	for node: Node in _batcher.call("batch_nodes"):
		assert_eq(int(((node as MultiMeshInstance3D).multimesh as MultiMesh).visible_instance_count), 0,
			"Leerer Batch zeichnet nichts")
