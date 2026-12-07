extends GutTest
## Nachweis fuer Runde K: alle aus der Naehe sichtbaren Requisiten,
## Strassen-Props, Parkmoebel, Skateboard und Nahkampfteile nutzen echte
## CC0-3D-Modelle statt prozeduraler Box-/Zylinder-Platzhalter.


const MAIN_SCRIPT := preload("res://scripts/main.gd")


func _mesh_count(node: Node) -> int:
	var n: int = 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		n += 1
	for c: Node in node.get_children():
		n += _mesh_count(c)
	return n


func _tri_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var total: int = 0
	for s in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(s)
		var raw_idx: Variant = arr[Mesh.ARRAY_INDEX]
		if raw_idx is PackedInt32Array and (raw_idx as PackedInt32Array).size() > 0:
			total += (raw_idx as PackedInt32Array).size() / 3
		else:
			var v: Variant = arr[Mesh.ARRAY_VERTEX]
			if v is PackedVector3Array:
				total += (v as PackedVector3Array).size() / 3
	return total


func test_skateboard_laedt_echtes_modell() -> void:
	var sk := SkateboardSystem.new()
	add_child_autofree(sk)
	sk.setup(null)
	assert_not_null(sk.board, "Skateboard-Koerper gebaut")
	var modell: Node = sk.board.get_node_or_null(NodePath("Modell"))
	assert_not_null(modell, "Skateboard nutzt echtes GLB-Modell statt Deck-Box")
	var tris: int = 0
	for mi: MeshInstance3D in modell.find_children("*", "MeshInstance3D", true, false):
		tris += _tri_count(mi.mesh)
	assert_gt(tris, 100, "Skateboard-GLB hat echte Geometrie (%d Tris)" % tris)


func test_main_prop_kinds_sind_alle_echte_modelle() -> void:
	var main_inst: Node = MAIN_SCRIPT.new()
	add_child_autofree(main_inst)
	var kinds: Array = main_inst.get("PROP_KINDS")
	assert_eq(kinds.size(), 7, "alle 7 PROP_KINDS definiert")
	for kind: Dictionary in kinds:
		var id: String = String(kind["id"])
		var m: Mesh = main_inst.call("_prop_mesh", kind)
		assert_false(m is BoxMesh, "Prop '%s' ist echtes Modell, kein BoxMesh" % id)
		var tris: int = _tri_count(m)
		assert_gt(tris, 80, "Prop '%s' hat echte Polygonzahl (%d Tris)" % [id, tris])
		var farben: PackedColorArray = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		assert_gt(farben.size(), 0, "Prop '%s' traegt Vertex-Farben" % id)
		var mat: StandardMaterial3D = main_inst.call("_prop_material", kind)
		assert_true(mat.vertex_color_use_as_albedo,
			"Prop '%s'-Material nutzt Vertex-Farben" % id)
		if id == "sign":
			var aabb: AABB = m.get_aabb()
			assert_gt(aabb.size.x, aabb.size.z,
				"Schild '%s' zeigt Flaeche nach +Z (dx=%.2f > dz=%.2f)" % [id, aabb.size.x, aabb.size.z])


func test_prop_batcher_batcht_echte_arraymeshes_ohne_doppelte_skalierung() -> void:
	var batcher: PropBatcher = PropBatcher.new()
	var world := Node3D.new()
	add_child_autofree(world)
	world.add_child(batcher)
	batcher.set_process(false)
	var main_inst: Node = MAIN_SCRIPT.new()
	add_child_autofree(main_inst)
	var kinds: Array = main_inst.get("PROP_KINDS")
	var kind: Dictionary = kinds[0]
	var prop := PhysicsProp3D.new()
	prop.prop_id = kind["id"]
	var mi := MeshInstance3D.new()
	mi.mesh = main_inst.call("_prop_mesh", kind)
	mi.material_override = main_inst.call("_prop_material", kind)
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = kind["size"]
	cs.shape = bs
	prop.add_child(cs)
	world.add_child(prop)
	prop.freeze = true
	await get_tree().physics_frame
	assert_eq(batcher.scan(), 1, "ArrayMesh-Prop wird gebatcht")
	var xf: Transform3D = batcher.written_transform(prop)
	var scale: Vector3 = xf.basis.get_scale()
	assert_almost_eq(scale.y, 1.0, 0.01, "Gebacktes ArrayMesh wird nicht doppelt skaliert")


func test_park_lampen_und_baenke_sind_echte_modelle() -> void:
	var pb := ParkBuilder.new()
	add_child_autofree(pb)
	var park := {
		"id": "testpark", "kind": "stadtpark", "hectares": 16,
		"center_x": 0.0, "center_z": 0.0, "size_x": 100.0, "size_z": 100.0,
		"outline": [[-50, -50], [50, -50], [50, 50], [-50, 50]],
	}
	var root := Node3D.new()
	add_child_autofree(root)
	pb.call("_build_lighting", root, park)
	var lamps := root.get_node_or_null(NodePath("LampPoles")) as MultiMeshInstance3D
	assert_not_null(lamps, "LampPoles erzeugt")
	assert_gt(_tri_count(lamps.multimesh.mesh), 200,
		"Parklaternen nutzen echtes Modell statt 5-Kant-Zylinder")
	var benches := root.get_node_or_null(NodePath("ParkBenches")) as MultiMeshInstance3D
	assert_not_null(benches, "ParkBenches mit echten Baenken erzeugt")
	assert_gt(_tri_count(benches.multimesh.mesh), 200, "Parkbaenke nutzen echtes Modell")


func test_missions_requisiten_sind_echte_modelle() -> void:
	var builder = (load("res://scripts/game/mission_scene_builder.gd") as GDScript).new()
	for art: String in ["crate", "barrier", "dumpster", "bin", "sign", "barrel"]:
		var node: Node3D = builder.call("_make_prop", art, Vector3.ZERO, 0.0)
		add_child_autofree(node)
		var tris: int = 0
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			tris += _tri_count(mi.mesh)
		assert_gt(tris, 50, "Missions-Requisite '%s' ist echtes Modell (%d Tris)" % [art, tris])


func test_nahkampf_und_granate_nutzen_modelle() -> void:
	var db := WeaponDatabase.new()
	assert_true(db.load_from())
	for pid: String in ["part_knife", "part_hatchet", "part_grenade", "part_torch"]:
		var part: Dictionary = db.part(pid)
		var node: Node3D = WeaponBuilder.build_melee_part(part)
		add_child_autofree(node)
		var tris: int = 0
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			tris += _tri_count(mi.mesh)
		assert_gt(tris, 100, "Waffenteil '%s' nutzt echtes GLB (%d Tris)" % [pid, tris])
	var host := Node3D.new()
	add_child_autofree(host)
	var pc_script: GDScript = load("res://scripts/actors/player_controller.gd")
	var pc = pc_script.new()
	host.add_child(pc)
	var ok: bool = pc.call("_hurl_body", Vector3(0, 1.5, 0), Vector3(0, 0, -6))
	assert_true(ok, "_hurl_body wirft Projektil")
	var b_tris: int = 0
	for rb: RigidBody3D in host.find_children("*", "RigidBody3D", true, false):
		for mi: MeshInstance3D in rb.find_children("*", "MeshInstance3D", true, false):
			b_tris += _tri_count(mi.mesh)
	assert_gt(b_tris, 200, "Geworfene Granate nutzt grenade.glb (%d Tris)" % b_tris)
