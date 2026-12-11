class_name VehicleInteriorParts
extends RefCounted
## Shared low-level material and mesh-part factories for vehicle cockpits.


static func create_material(col: Color, rough: float = 0.75, metal: float = 0.08,
		emit: bool = false, emit_e: float = 1.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_e
	return m


static func add_box_part(parent: Node3D, p_name: String, sz: Vector3, pos: Vector3,
		mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = p_name
	var glb_path := "res://assets/models/generated/vehicles/cockpit_pillar_trim.glb"
	if p_name.begins_with("Dashboard") or p_name == "CenterConsole":
		glb_path = "res://assets/models/generated/vehicles/cockpit_dashboard_shell.glb"
	elif p_name.ends_with("PedalPad"):
		glb_path = "res://assets/models/generated/vehicles/cockpit_pedal_pad.glb"
	elif p_name.begins_with("PoliceMDT") or p_name.begins_with("Taxameter") \
			or p_name.begins_with("Emergency") or p_name.begins_with("Radio") \
			or p_name == "SirenControlBar":
		glb_path = "res://assets/models/generated/vehicles/cockpit_specialty_console.glb"
	mi.mesh = SharedMaterials.load_glb_array_mesh(glb_path, "", Vector3.ONE, false, false, true)
	mi.scale = sz
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func add_cylinder_part(parent: Node3D, p_name: String, r: float, h: float, pos: Vector3,
		mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = p_name
	mi.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/roads/ubahn_tunnel_tube.glb",
		"", Vector3.ONE, false, false, true)
	mi.scale = Vector3(r, h, r)
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
