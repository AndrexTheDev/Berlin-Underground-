extends GutTest
## Detailgrad der prozeduralen Modelle.
##
## Fund (2026-12-02): mehrere Modelle waren auf dem Niveau von Platzhaltern —
## das Fahrzeug bestand aus zwei ineinandergeschobenen Quadern (24 von 136
## Dreiecken), die Ampel aus einem 8-Segment-Zylinder und einer Box, und
## Parkbaeume hatten eine Krone aus 8x4 Segmenten (Facetten ueber 1 m).
##
## Diese Tests halten die Untergrenzen fest, damit ein spaeteres
## "Aufraeumen" den Detailgrad nicht still zurueckdreht.

func _street() -> Node:
	var s: GDScript = load("res://scripts/world/street_furniture.gd")
	var inst: Node = s.new()
	add_child_autofree(inst)
	return inst


func _dreiecke(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		return (mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
	if mesh is PrimitiveMesh:
		return (mesh as PrimitiveMesh).get_mesh_arrays()[Mesh.ARRAY_VERTEX].size() / 3
	return 0


func _aabb(mesh: Mesh) -> AABB:
	var v: PackedVector3Array
	if mesh is ArrayMesh:
		v = (mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	else:
		v = (mesh as PrimitiveMesh).get_mesh_arrays()[Mesh.ARRAY_VERTEX]
	var bb := AABB(v[0], Vector3.ZERO)
	for p: Vector3 in v:
		bb = bb.expand(p)
	return bb


func test_ampel_hat_schutzdach_und_fuss() -> void:
	# Eine Ampel ohne Schutzdach ist ein Kasten auf einer Stange. Die Hoehe
	# 3.97 m statt 3.9 zeigt, dass das Dach da ist.
	var f: Node = _street()
	var mesh: Mesh = f.call("_ampel_mesh")
	assert_not_null(mesh)
	assert_gt(_dreiecke(mesh), 60, "Ampel hat mehr als einen Zylinder + Box")
	var bb: AABB = _aabb(mesh)
	assert_gt(bb.size.y, 3.9, "Ampel ist ~4 m hoch (ist %.2f)" % bb.size.y)
	assert_almost_eq(bb.position.y, 0.0, 0.02, "Mast steht auf dem Boden")


func test_buegel_ist_ein_bogen() -> void:
	# Der Berliner Fahrradbuegel ist ein U, kein T aus zwei Stangen.
	var f: Node = _street()
	var mesh: Mesh = f.call("_buegel_mesh")
	var bb: AABB = _aabb(mesh)
	assert_gt(bb.size.y, 0.9, "Bogen ragt ueber die Standrohre (%.2f m)" % bb.size.y)
	assert_gt(_dreiecke(mesh), 60, "Bogen ist aussegmentiert")


func test_poller_und_tonne_bleiben() -> void:
	# Diese beiden waren schon in Ordnung — sie duerfen nicht kaputtgehen.
	var f: Node = _street()
	assert_gt(_dreiecke(f.call("_poller_mesh")), 40)
	assert_gt(_dreiecke(f.call("_bsr_mesh")), 80)


func test_baum_fern_lod_ist_billiger() -> void:
	# Der Fern-Ersatz muss deutlich billiger sein, sonst bringt die
	# LOD-Stufe nichts — und er muss dieselbe Hoehe haben, sonst springt
	# die Silhouette beim Uebergang.
	var cg: GDScript = load("res://scripts/world/chunk_generator.gd")
	var inst: Node = cg.new()
	add_child_autofree(inst)
	var nah: Mesh = inst.call("_tree_mesh")
	var fern: Mesh = inst.call("_tree_mesh_far")
	var dn: int = _dreiecke(nah)
	var df: int = _dreiecke(fern)
	assert_gt(dn, df * 5, "Fern-LOD mind. 5x billiger (%d vs %d)" % [dn, df])
	assert_almost_eq(_aabb(fern).size.y, _aabb(nah).size.y, 0.1,
		"gleiche Hoehe, sonst springt der Baum beim LOD-Wechsel")


func test_fahrzeug_ist_kein_quader() -> void:
	# Vorher: Karosserie 1.85 x 0.72 x 4.35 — ein flacher Kasten ohne
	# Motorhaube. Jetzt ist das Profil 1.20 m hoch (Dach ueber dem Chassis).
	var s: GDScript = load("res://scripts/vehicles/vehicle_controller.gd")
	var v: Node3D = s.new()
	add_child_autofree(v)
	var body: Mesh = v.call("_body_mesh")
	var bb: AABB = _aabb(body)
	assert_gt(bb.size.y, 1.0, "Karosserie hat ein Dach (%.2f m)" % bb.size.y)
	assert_gt(_dreiecke(body), 20, "extrudiertes Profil statt zweier Quader")
	# Die Grundflaeche muss dem Chassis entsprechen, sonst passt die
	# Kollision nicht mehr zum Modell.
	var cs: Vector3 = v.get("chassis_size")
	assert_almost_eq(bb.size.z, cs.z, 0.01, "Laenge = chassis_size.z")
	assert_almost_eq(bb.size.x, cs.x, 0.01, "Breite = chassis_size.x")


func test_rad_hat_mehr_als_zehn_segmente() -> void:
	var s: GDScript = load("res://scripts/vehicles/vehicle_controller.gd")
	var v: Node3D = s.new()
	add_child_autofree(v)
	var rad: Mesh = v.call("_wheel_mesh")
	assert_gt(_dreiecke(rad), 60, "20 Segmente statt 10 (Zehneck war sichtbar)")
	# Rund: Breite und Tiefe muessen dem doppelten Radius entsprechen.
	var bb: AABB = _aabb(rad)
	assert_almost_eq(bb.size.x, bb.size.z, 0.02, "Rad ist rund")
