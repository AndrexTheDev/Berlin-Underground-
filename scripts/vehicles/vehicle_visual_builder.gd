class_name VehicleVisualBuilder
extends RefCounted
## Baut Karosserie, Raeder und skin-spezifische Fahrzeugdetails.


static func build_taillights(vehicle: VehicleController) -> void:
	if vehicle.skin == &"motorcycle":
		return
	vehicle._taillight_mat = SharedMaterials.tinted_variant(
		"mat_emissive_lamp", Color(0.55, 0.06, 0.06), 0.4)
	vehicle._taillight_mat.roughness = 0.2
	var tl_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		VehicleController.GENERATED_TAILLIGHT_GLB, "", Vector3.ONE, false, true, true)
	var z_back: float = vehicle.chassis_size.z * 0.48
	for sx: float in [-0.62, 0.62]:
		var tl := MeshInstance3D.new()
		tl.name = "Taillight_%s" % ("L" if sx < 0.0 else "R")
		if tl_mesh != null:
			tl.mesh = tl_mesh
		tl.position = Vector3(sx, 0.24, z_back)
		tl.material_override = vehicle._taillight_mat
		tl.visibility_range_end = 110.0
		tl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vehicle.add_child(tl)
		vehicle._taillights.append(tl)
	if (vehicle.skin == &"police" or vehicle.skin == &"firetruck") and vehicle._body_visual != null:
		var bar_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/wall_box_uv01.glb",
			"", Vector3(0.46, 0.11, 0.22), false, false, true)
		vehicle._siren_mat_l = VehicleController._create_siren_mat(Color(0.14, 0.48, 1.0))
		vehicle._siren_mat_r = VehicleController._create_siren_mat(Color(1.0, 0.18, 0.14))
		for side: int in [-1, 1]:
			var lamp := MeshInstance3D.new()
			lamp.name = "PoliceRoofBeacon_%s" % ("L" if side < 0 else "R")
			lamp.mesh = bar_mesh
			lamp.position = Vector3(float(side) * 0.28, 0.56, -0.08)
			lamp.material_override = vehicle._siren_mat_l if side < 0 else vehicle._siren_mat_r
			lamp.visibility_range_end = 150.0
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vehicle._body_visual.add_child(lamp)


static func build_chassis(vehicle: VehicleController) -> void:
	vehicle._body_visual = Node3D.new()
	vehicle._body_visual.name = "Body"
	vehicle.add_child(vehicle._body_visual)
	# Echtes Modell, wenn vorhanden. `_modell_instanz()` gibt null zurueck,
	# wenn die GLB fehlt (Thin-Repo) — dann bleibt der prozedurale Weg als
	# Rueckfall, damit das Spiel auch ohne Assets startet.
	var modell: Node3D = vehicle._modell_instanz()
	if modell != null:
		AssetStyleHarmonizer.harmonize_tree(modell, float(GraphicsSettings.current().get("style_strength", 0.75)))
		for mi: MeshInstance3D in modell.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name).to_lower().contains("wheel"):
				mi.visibility_range_end = 150.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.visibility_range_end = 240.0
		vehicle._body_visual.add_child(modell)
		vehicle._rad_knoten = vehicle._rad_knoten_sammeln(modell)
	else:
		var body_mesh := MeshInstance3D.new()
		body_mesh.mesh = vehicle._body_mesh()
		body_mesh.material_override = vehicle._skin_material()
		body_mesh.visibility_range_end = 240.0
		vehicle._body_visual.add_child(body_mesh)
		var cabin := MeshInstance3D.new()
		cabin.mesh = vehicle._glass_mesh()
		cabin.material_override = vehicle._glass_material()
		cabin.visibility_range_end = 190.0
		cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vehicle._body_visual.add_child(cabin)
		vehicle._build_skin_decals()
	vehicle._build_driver_door_pivot()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = vehicle.chassis_size
	cs.shape = shape
	# Der Kollisionsquader ist auf die Radmitte zentriert (y=0 liegt dort, wo
	# die Federbeine greifen). Mit einer Hoehe von 1.60 m reicht er damit von
	# -0.80 bis +0.80 — das Modell steht auf y=-0.30 (Radradius der Kenney-
	# Modelle) und hat sein Dach bei +0.50. Die Kastenmitte muss deshalb
	# angehoben werden, sonst deckt sie 0.30 m unter dem Boden mit ab und
	# oben fehlt genau das Dach.
	cs.position = Vector3(0, VehicleController.KOLLISION_Y_OFFSET, 0)
	vehicle.add_child(cs)


static func build_skin_decals(vehicle: VehicleController) -> void:
	var tex: Texture2D = null
	var band_hoehe: float = 0.0
	match vehicle.skin:
		&"police":
			tex = ProceduralTextures.police_banner()
			band_hoehe = 0.34
		&"taxi":
			tex = ProceduralTextures.taxi_banner()
			band_hoehe = 0.26
		_:
			return
	if tex == null:
		return
	var band_breite: float = vehicle.chassis_size.z * 0.78
	var decal_quad: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/window_quad_unit.glb",
		"", Vector3.ONE, false, false, true)
	# Beide Seiten: ein Quad je Seite, leicht vor der Karosserie (0,012 m),
	# damit es nicht mit ihr z-fightet.
	for seite: float in [-1.0, 1.0]:
		var decal := MeshInstance3D.new()
		decal.name = "Decal_%s" % ("links" if seite < 0.0 else "rechts")
		decal.mesh = decal_quad
		decal.scale = Vector3(band_breite, band_hoehe, 1.0)
		decal.material_override = VehicleController._decal_material(tex)
		# Normale zeigt nach +-X, Textur laeuft entlang Z (Fahrzeuglaengsachse).
		decal.position = Vector3(seite * (vehicle.chassis_size.x * 0.5 + 0.012), 0.10, 0)
		decal.rotation = Vector3(0.0, seite * PI * 0.5, 0.0)
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vehicle.add_child(decal)
	if vehicle.skin == &"taxi":
		# Taxischild auf dem Dach aus Blender-GLB.
		var kuppel := MeshInstance3D.new()
		kuppel.name = "TaxiSchild"
		kuppel.mesh = SharedMaterials.load_glb_array_mesh(
			VehicleController.GENERATED_TAXI_SIGN_GLB, "", Vector3.ONE, false, true, true)
		kuppel.position = Vector3(0, vehicle.chassis_size.y * 0.72 + 0.40, -0.18)
		kuppel.material_override = VehicleController._decal_material(ProceduralTextures.taxi_banner())
		kuppel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vehicle.add_child(kuppel)


static func build_wheels(vehicle: VehicleController) -> void:
	var hx: float = vehicle.chassis_size.x * 0.5 - 0.08
	var hz: float = vehicle.chassis_size.z * 0.5 - 0.75
	vehicle.wheel_points = [
		Vector3(-hx, -vehicle.chassis_size.y * 0.5, -hz),  # vorne links
		Vector3(hx, -vehicle.chassis_size.y * 0.5, -hz),   # vorne rechts
		Vector3(-hx, -vehicle.chassis_size.y * 0.5, hz),   # hinten links
		Vector3(hx, -vehicle.chassis_size.y * 0.5, hz),    # hinten rechts
	]
	for p: Vector3 in vehicle.wheel_points:
		var ray := RayCast3D.new()
		ray.position = p
		ray.target_position = Vector3(0, -(vehicle.rest_length + VehicleController.WHEEL_RADIUS), 0)
		ray.collision_mask = (1 << 0) | (1 << 1) | (1 << 4)
		ray.enabled = true
		vehicle.add_child(ray)
		vehicle._rays.append(ray)
		vehicle.wheels_grounded.append(false)
		var wheel := MeshInstance3D.new()
		# Rad als Mesh mit Felge statt eines nackten Zylinders: 10 Segmente
		# waren ein sichtbares Zehneck, und ohne Felge wirkt das Rad wie ein
		# schwarzer Klotz. Das Mesh wird geteilt (einmal gebaut, viermal
		# gesetzt) — die Rotation sitzt weiter im Node.
		wheel.mesh = vehicle._wheel_mesh()
		wheel.rotation.z = PI * 0.5
		wheel.position = p + Vector3(0, -vehicle.rest_length, 0)
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.08, 0.08, 0.09)
		wmat.roughness = 0.9
		wheel.material_override = wmat
		wheel.visibility_range_end = 150.0
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not vehicle._rad_knoten.is_empty():
			wheel.visible = false
		vehicle.add_child(wheel)
		vehicle._fallback_wheels.append(wheel)
