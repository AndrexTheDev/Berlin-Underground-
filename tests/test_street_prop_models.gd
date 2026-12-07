extends GutTest
## Straßenmöbel sind echte Modelle statt Primitiven.
##
## Fund (2026-12-02): Ampel und Straßenlaterne wurden als Zylinder plus Box
## gebaut. Bei 60 Ampeln und 658 Laternen auf 25 Kacheln sind das zwei der
## häufigsten Objekte der Stadt — eine Laterne ohne Mastfuß, Arm und
## Leuchtkopf fällt genau dort auf, wo man nah dran vorbeiläuft.
##
## Quelle: Quaternius „Modular Streets" (CC0), sechs Modelle in
## `assets/props/street/` mit Lizenznachweis.

const STREET: String = "res://assets/props/street/"


func _street() -> Node:
	var s: GDScript = load("res://scripts/world/street_furniture.gd")
	var inst: Node = s.new()
	add_child_autofree(inst)
	return inst


func _cg() -> Node:
	var s: GDScript = load("res://scripts/world/chunk_generator.gd")
	var inst: Node = s.new()
	add_child_autofree(inst)
	return inst


func _dreiecke(m: Mesh) -> int:
	if m is ArrayMesh:
		return (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
	return 0


func _hoehe(m: Mesh) -> float:
	var v: PackedVector3Array = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo: float = 1e9
	var hi: float = -1e9
	for p: Vector3 in v:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	return hi - lo


func test_ampel_ist_ein_modell() -> void:
	var f: Node = _street()
	var m: Mesh = f.call("_ampel_mesh")
	assert_not_null(m)
	# Die prozedurale Ersatzampel hatte 132 Dreiecke; das Modell hat mehr
	# Bauteile (Mast, Gehäuse, drei Linsen, Schutzdach).
	assert_gt(_dreiecke(m), 200, "Ampel ist ein Modell (%d Tris)" % _dreiecke(m))


func test_ampel_hat_die_richtige_hoehe() -> void:
	# Das Modell ist 0.87 m hoch (Spielzeugmaßstab) und muss auf die
	# Berliner Ampelhöhe skaliert werden.
	var f: Node = _street()
	var m: Mesh = f.call("_ampel_mesh")
	assert_almost_eq(_hoehe(m), 3.95, 0.05, "Ampel ist 3.95 m hoch")


func test_ampel_fuss_steht_auf_null() -> void:
	var f: Node = _street()
	var m: Mesh = f.call("_ampel_mesh")
	var v: PackedVector3Array = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lo: float = 1e9
	for p: Vector3 in v:
		lo = minf(lo, p.y)
	assert_almost_eq(lo, 0.0, 0.02, "Mastfuß auf dem Gehweg (ist %.3f)" % lo)


func test_modelle_tragen_vertex_farben() -> void:
	# Ein MultiMesh hat nur ein Material. Die Quaternius-Modelle bringen ihre
	# Farbe als Materialfarbe je Fläche mit — ohne Umwandlung in Vertex-Farben
	# wäre die Ampel einfarbig grau.
	var f: Node = _street()
	var m: Mesh = f.call("_ampel_mesh")
	var farben: PackedColorArray = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_gt(farben.size(), 0, "Vertex-Farben vorhanden")
	var gesehen: Dictionary = {}
	for c: Color in farben:
		gesehen[c.to_html(false)] = true
	assert_gt(gesehen.size(), 2,
		"mehrere Farben (grün/gelb/rot), gefunden: %d" % gesehen.size())


func test_laterne_ist_ein_modell() -> void:
	var c: Node = _cg()
	var m: Mesh = c.call("_lamp_mesh")
	assert_not_null(m)
	# Vorher: Zylinder mit 6 Segmenten = 24 Dreiecke.
	assert_gt(_dreiecke(m), 500, "Laterne ist ein Modell (%d Tris)" % _dreiecke(m))
	assert_almost_eq(_hoehe(m), 4.8, 0.05, "Laterne ist 4.8 m hoch")


func test_laterne_hat_eine_fernvariante() -> void:
	# 1028 Dreiecke x 658 Laternen wären 676.000 — mehr als die ganze Stadt.
	# Die Fernvariante muss deutlich billiger sein und dieselbe Höhe haben.
	var c: Node = _cg()
	var nah: Mesh = c.call("_lamp_mesh")
	var fern: Mesh = c.call("_lamp_mesh_far")
	assert_gt(_dreiecke(nah), _dreiecke(fern) * 10,
		"Fern-LOD mind. 10x billiger (%d vs %d)" % [_dreiecke(nah), _dreiecke(fern)])
	assert_almost_eq(_hoehe(fern), 4.8 * 0.92, 0.15,
		"Fernlaterne hat fast dieselbe Höhe, sonst springt sie beim LOD-Wechsel")


func test_alle_sechs_modelle_liegen_im_repo() -> void:
	# Der Lizenznachweis ist nur so viel wert wie die Dateien, die er nennt.
	for name: String in ["TrafficLight", "Streetlight_Single",
			"Streetlight_Double", "Sign_Stop", "Sign_NoParking", "Sign_Triangle"]:
		assert_true(ResourceLoader.exists(STREET + name + ".glb"),
			"%s.glb liegt im Repo" % name)


func test_lizenznachweis_existiert() -> void:
	assert_true(FileAccess.file_exists(STREET + "LICENSE-CC0.txt"),
		"Lizenztext fehlt")
