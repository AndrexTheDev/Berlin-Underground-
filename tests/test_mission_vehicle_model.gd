extends GutTest
## Missionsfahrzeuge sind echte Modelle, keine Quader.
##
## Fund (2026-12-02): `_make_prop("car")` baute einen Wagen aus fünf
## `BoxMesh` — Karosserie, Kabine und vier Räder. Als Missionsschauplatz ist
## das der auffälligste Gegenstand der Szene, und ein Kasten mit aufgesetztem
## Kasten sieht aus wie ein Kasten.
##
## Dabei liegen elf echte Fahrzeugmodelle in `assets/vehicles/models/`
## (Kenney Car Kit, CC0) — sie wurden nur im Fahrzeug-Controller benutzt,
## nicht in den Missionen.

func _builder():
	# `MissionSceneBuilder` ist RefCounted, kein Node — `add_child_autofree`
	# wuerde mit "assign RefCounted to Node" abbrechen. Die Instanz lebt
	# einfach im Test lokal und wird mit ihm freigegeben.
	return (load("res://scripts/game/mission_scene_builder.gd") as GDScript).new()


func _rng(seed_wert: int = 7) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_wert
	return r


func test_fahrzeugmodell_wird_geladen() -> void:
	var b = _builder()
	var parent := Node3D.new()
	add_child_autofree(parent)
	var ok: bool = b.call("_attach_vehicle", parent, "sedan", _rng())
	assert_true(ok, "sedan.glb liegt im Repo und muss laden")
	assert_eq(parent.get_child_count(), 1, "genau ein Modell")
	var meshes := parent.get_child(0).find_children("*", "MeshInstance3D", true, false)
	assert_gt(meshes.size(), 3, "Modell hat Karosserie + Raeder (%d Meshes)" % meshes.size())


func test_fahrzeug_hat_farbe_und_textur() -> void:
	# Die Kenney-GLBs referenzieren ihre colormap.png nicht selbst; ohne
	# Setzen der Textur ist jedes Auto ein weisser Klotz.
	var b = _builder()
	var parent := Node3D.new()
	add_child_autofree(parent)
	b.call("_attach_vehicle", parent, "sedan", _rng())
	var meshes: Array = parent.get_child(0).find_children("*", "MeshInstance3D", true, false)
	var mit_textur: int = 0
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture != null:
				mit_textur += 1
	assert_gt(mit_textur, 0, "mindestens eine Flaeche hat die Farbkarte")


func test_fahrzeug_steht_auf_dem_boden() -> void:
	# Der Modellnullpunkt liegt auf Radmitte, die Raeder reichen darunter.
	# Ohne Korrektur steht der Wagen 0.52 m in der Erde (gemessen).
	var b = _builder()
	var parent := Node3D.new()
	add_child_autofree(parent)
	b.call("_attach_vehicle", parent, "sedan", _rng())
	var car: Node3D = parent.get_child(0)
	var lo: float = 1e9
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var bb: AABB = mi.mesh.get_aabb()
		var xf: Transform3D = car.transform * mi.transform
		for e in 8:
			var p: Vector3 = bb.position + bb.size * Vector3(
				1.0 if (e & 1) else 0.0, 1.0 if (e & 2) else 0.0, 1.0 if (e & 4) else 0.0)
			lo = minf(lo, (xf * p).y)
	assert_almost_eq(lo, 0.0, 0.02, "Unterkante auf der Fahrbahn (ist %.3f)" % lo)


func test_fahrzeug_massstab_wie_auf_der_strasse() -> void:
	# Derselbe Faktor wie `VehicleController.MODELL_MASSSTAB`. Zwei
	# verschiedene Massstaebe fuer dasselbe Asset faellt erst auf einem
	# Screenshot auf, auf dem beide nebeneinander stehen.
	var b = _builder()
	var vc: GDScript = load("res://scripts/vehicles/vehicle_controller.gd")
	var soll: float = vc.get("MODELL_MASSSTAB")
	var ist: float = b.get("MODELL_MASSSTAB")
	assert_almost_eq(ist, soll, 0.001,
		"Missionsmassstab %.4f vs Fahrzeug %.4f" % [ist, soll])


func test_raeder_werden_nicht_umgefaerbt() -> void:
	# Die Kenney-Modelle benutzen fuer alles dieselbe Textur; ein pauschales
	# material_override wuerde auch die Reifen rosa machen.
	var b = _builder()
	var parent := Node3D.new()
	add_child_autofree(parent)
	b.call("_attach_vehicle", parent, "sedan", _rng())
	var karosserie: Color = Color(0, 0, 0, 0)
	var reifen: Color = Color(1, 1, 1, 1)
	for mi: MeshInstance3D in parent.get_child(0).find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var mat: Material = mi.mesh.surface_get_material(0)
		if not mat is StandardMaterial3D:
			continue
		var n: String = String(mi.name).to_lower()
		if n.contains("wheel"):
			reifen = (mat as StandardMaterial3D).albedo_color
		elif n == "body":
			karosserie = (mat as StandardMaterial3D).albedo_color
	assert_ne(karosserie, reifen, "Karosserie ist eingefaerbt, die Raeder nicht")


func test_unbekanntes_modell_meldet_false() -> void:
	# Der Aufrufer baut dann den alten Kasten — kein leeres Node.
	var b = _builder()
	var parent := Node3D.new()
	add_child_autofree(parent)
	assert_false(b.call("_attach_vehicle", parent, "gibtesnicht", _rng()))
	assert_eq(parent.get_child_count(), 0)


func test_kiste_ist_ein_modell() -> void:
	# Fünf Missionen benutzen "crate". Vorher war das ein Würfel (bzw. WoodLog).
	var b = _builder()
	var parent := Node3D.new()
	add_child_autofree(parent)
	var ok: bool = b.call("_attach_prop", parent,
		"res://assets/props/quaternius/Crate.glb", 0.8)
	assert_true(ok, "Crate.glb liegt im Repo")
	assert_eq(parent.get_child_count(), 1)


func test_kiste_steht_auf_dem_boden_und_hat_die_zielhoehe() -> void:
	var b = _builder()
	var parent := Node3D.new()
	add_child_autofree(parent)
	b.call("_attach_prop", parent, "res://assets/props/quaternius/Crate.glb", 0.8)
	var c: Node3D = parent.get_child(0)
	var lo: float = 1e9
	var hi: float = -1e9
	for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = mi.mesh.get_aabb()
		var xf: Transform3D = c.transform * mi.transform
		for e in 8:
			var p: Vector3 = bb.position + bb.size * Vector3(
				1.0 if (e & 1) else 0.0, 1.0 if (e & 2) else 0.0, 1.0 if (e & 4) else 0.0)
			var y: float = (xf * p).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	assert_almost_eq(lo, 0.0, 0.02, "Kiste steht auf dem Gehweg (ist %.3f)" % lo)
	assert_almost_eq(hi - lo, 0.8, 0.03, "Kiste ist 0.8 m hoch")


func test_bsr_tonne_ist_ein_modell() -> void:
	# Bei 14 Mülleimern je Kachel steht die Tonne die ganze Stadt entlang auf
	# Augenhöhe — jetzt lixeira.glb (284 Tris) statt drei nackter Zylinder.
	var s: GDScript = load("res://scripts/world/street_furniture.gd")
	var inst: Node = s.new()
	add_child_autofree(inst)
	var m: Mesh = inst.call("_bsr_mesh")
	assert_not_null(m)
	var v: PackedVector3Array = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_gt(v.size() / 3, 200, "Modell statt drei Zylindern (%d Tris)" % (v.size() / 3))
	var farben: PackedColorArray = (m as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_gt(farben.size(), 0, "Vertex-Farben für Korpus/Deckel/Pfosten")


func test_requisiten_modelle_liegen_im_repo() -> void:
	for p: String in [
		"res://assets/props/quaternius/Crate.glb",
		"res://assets/props/quaternius/Fence.glb",
		"res://assets/props/kaykit/dumpster.gltf",
		"res://assets/props/city/lixeira.glb",
		"res://assets/props/survival/Trashcan.glb",
		"res://assets/props/survival/GasCan.glb",
		"res://assets/props/survival/Axe.glb",
		"res://assets/props/survival/Torch.glb",
	]:
		assert_true(ResourceLoader.exists(p), "%s liegt im Repo" % p)
