class_name MissionSceneBuilder
extends RefCounted
## Baut die **Szene** einer Mission: Figuren, Requisiten und Markierungen am
## Zielort — prozedural, aus den Missionsdaten.
##
## Bisher hatte eine Mission nur einen Zielpunkt (`target_pos` + `target_radius`)
## und einen Zaehler. Der Ort war leer: man lief zu einer Koordinate, das Spiel
## zaehlte Ereignisse und belohnte sie. Hier entsteht daraus ein Schauplatz:
## die Gangart der Figuren (aus `data/animations.json`), Wachen, Zivilisten,
## Fahrzeuge und Marker.
##
## Aufbau wie der Rest des Projekts:
##  * **Daten** stehen in `data/missions.json` (`scene`-Block je Mission).
##  * **Geometrie** kommt aus `WeaponBuilder`/Primitiven — keine Binärdatei.
##  * **Figuren** sind `HumanoidActor` mit gesetzter `walk_variant`, damit sie
##    sich unterscheiden (Betrunkenen-Gang am Kotti, hektische Touristen am
##    Fernsehturm).
##  * **Nichts ist Pflicht**: fehlt der `scene`-Block, baut die Funktion nichts
##    und die Mission funktioniert wie vorher.

## Wie viele Figuren eine Szene hoechstens bekommt. Auf 8 GB / Onboard-GPU ist
## das der Deckel: 24 Figuren x 26 Meshes waeren 624 Draw Calls ohne Culling.
const MAX_ACTORS := 24
const MAX_PROPS := 12

var rng := RandomNumberGenerator.new()


static func build(mission: Dictionary, parent: Node3D) -> Node3D:
	var builder := MissionSceneBuilder.new()
	return builder.build_scene(mission, parent)


func build_scene(mission: Dictionary, parent: Node3D) -> Node3D:
	var scene: Dictionary = mission.get("scene", {})
	var root := Node3D.new()
	root.name = "MissionScene_%s" % String(mission.get("id", "?"))
	var ziel: Vector3 = _vec(mission.get("target_pos", [0, 0, 0]))
	root.position = ziel
	if parent != null:
		parent.add_child(root)
	# Feste Zufallsfolge je Mission: dieselbe Mission sieht bei jedem Start
	# gleich aus (sonst steht der Zeuge beim zweiten Versuch woanders, und ein
	# Test kann nichts ueber den Aufbau sagen).
	rng.seed = hash(String(mission.get("id", "")))
	_build_marker(root, mission)
	_build_actors(root, scene)
	_build_props(root, scene)
	return root


func _vec(raw: Variant) -> Vector3:
	if raw is Array and (raw as Array).size() >= 3:
		var a: Array = raw
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


## Bodenmarkierung des Zielbereichs: ein duenner Ring aus Segmenten. Kein
## Shader, kein Decal — 16 Boxen, ein Material, im Frustum-Culling billig.
func _build_marker(root: Node3D, mission: Dictionary) -> void:
	var radius: float = float(mission.get("target_radius", 12.0))
	var ring := Node3D.new()
	ring.name = "ObjectiveRing"
	root.add_child(ring)
	var segments: int = 16 if radius < 30.0 else 24
	var mat: StandardMaterial3D = _mission_material("marker")
	for i in segments:
		var winkel: float = TAU * float(i) / float(segments)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.35, 0.04, radius * 0.4)
		var inst := MeshInstance3D.new()
		inst.mesh = mesh
		inst.material_override = mat
		inst.position = Vector3(cos(winkel) * radius, 0.03, sin(winkel) * radius)
		inst.rotation.y = -winkel
		ring.add_child(inst)
	ring.set_meta(&"objective_radius", radius)


## Figuren der Szene. `roles` kommt aus den Missionsdaten, z. B.
## {"guards": 3, "civilians": 8}. Die Gangart wird aus dem Animationskatalog
## gewaehlt — dieselbe Figur sieht dadurch anders aus als der Nachbar.
func _build_actors(root: Node3D, scene: Dictionary) -> void:
	var catalog: AnimationLibrarySet = HumanoidActor.catalog()
	var actor_root := Node3D.new()
	actor_root.name = "Actors"
	root.add_child(actor_root)
	var anzutreffende: int = 0
	for eintrag: Dictionary in scene.get("actors", []):
		var anzahl: int = mini(int(eintrag.get("count", 1)),
			MAX_ACTORS - anzutreffende)
		if anzahl <= 0:
			continue
		var radius: float = float(eintrag.get("radius", 10.0))
		var gangart_id: String = String(eintrag.get("walk_variant", ""))
		for i in anzahl:
			var actor := HumanoidActor.new()
			actor.name = "%s_%d" % [String(eintrag.get("id", "Actor")), i]
			actor.max_health = float(eintrag.get("health", 100.0))
			actor.health = actor.max_health
			if not gangart_id.is_empty():
				actor.walk_variant = gangart_id
			else:
				var v: Dictionary = catalog.pick_variant(rng)
				if not v.is_empty():
					actor.walk_variant = String(v.get("id", "citizen"))
					actor.walk_speed = 2.2 * float(v.get("speed_scale", 1.0))
			# Position auf einem Kreis um das Ziel, gleichmaessig verteilt mit
			# Streuung — sonst stehen sie in Reih und Glied.
			var winkel: float = TAU * (float(i) + 0.5) / float(anzahl) + rng.randf_range(-0.3, 0.3)
			var distanz: float = radius * rng.randf_range(0.55, 1.0)
			actor.position = Vector3(cos(winkel) * distanz, 0.0,
				sin(winkel) * distanz)
			actor_root.add_child(actor)
			# Rolle erst NACH dem Einhaengen setzen: `apply_mission_role()` merkt
			# sich die Weltposition als Posten, und die ist vor dem Einhaengen 0.
			actor.apply_mission_role(String(eintrag.get("role", "civilian")),
				float(eintrag.get("health", 0.0)))
			anzutreffende += 1


## Requisiten: Fahrzeuge, Kisten, Absperrungen. Bewusst nur Primitive mit
## geteilten Materialien — ein eigener Draw Call pro Kiste waere auf einer
## Onboard-GPU teurer als die Kiste wert ist.
func _build_props(root: Node3D, scene: Dictionary) -> void:
	var prop_root := Node3D.new()
	prop_root.name = "Props"
	root.add_child(prop_root)
	var anzahl: int = 0
	for eintrag: Dictionary in scene.get("props", []):
		var n: int = mini(int(eintrag.get("count", 1)), MAX_PROPS - anzahl)
		if n <= 0:
			continue
		var radius: float = float(eintrag.get("radius", 8.0))
		var art: String = String(eintrag.get("kind", "crate"))
		for i in n:
			var winkel: float = TAU * (float(i) + 0.25) / float(n) + rng.randf_range(-0.2, 0.2)
			var pos: Vector3 = Vector3(cos(winkel), 0.0, sin(winkel)) * radius * rng.randf_range(0.7, 1.0)
			prop_root.add_child(_make_prop(art, pos, rng.randf_range(-PI, PI)))
			anzahl += 1


func _make_prop(kind: String, pos: Vector3, drehung: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Prop_%s" % kind
	root.position = pos
	root.rotation.y = drehung
	match kind:
		"crate", "kiste":
			_add_box(root, Vector3(0.8, 0.8, 0.8), Vector3(0, 0.4, 0), "wood")
		"barrier", "absperrung":
			_add_box(root, Vector3(1.8, 0.12, 0.12), Vector3(0, 0.95, 0), "accent")
			_add_box(root, Vector3(0.1, 0.95, 0.1), Vector3(-0.75, 0.48, 0), "metal_mid")
			_add_box(root, Vector3(0.1, 0.95, 0.1), Vector3(0.75, 0.48, 0), "metal_mid")
		"car", "fahrzeug":
			_add_box(root, Vector3(1.85, 0.72, 4.2), Vector3(0, 0.62, 0), "car_body")
			_add_box(root, Vector3(1.55, 0.55, 2.0), Vector3(0, 1.24, -0.25), "glass")
			for sx: float in [-0.82, 0.82]:
				for sz: float in [-1.35, 1.35]:
					_add_box(root, Vector3(0.22, 0.55, 0.55), Vector3(sx, 0.30, sz), "polymer")
		"dumpster", "container":
			_add_box(root, Vector3(1.4, 1.1, 1.0), Vector3(0, 0.55, 0), "metal_dark")
		_:
			_add_box(root, Vector3(0.6, 0.6, 0.6), Vector3(0, 0.3, 0), "wood")
	return root


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat_key: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = _mission_material(mat_key)
	inst.position = pos
	parent.add_child(inst)


## Materialien werden geteilt (ein `StandardMaterial3D` pro Key fuer alle
## Szenen), wie in `WeaponBuilder` und `HumanoidActor`.
static var _materials: Dictionary = {}

const MATERIAL_COLORS := {
	"marker": Color(0.95, 0.72, 0.12, 0.55),
	"wood": Color(0.42, 0.29, 0.16),
	"metal_mid": Color(0.34, 0.35, 0.37),
	"metal_dark": Color(0.16, 0.17, 0.19),
	"accent": Color(0.72, 0.18, 0.14),
	"polymer": Color(0.10, 0.10, 0.12),
	"glass": Color(0.20, 0.45, 0.60),
	"car_body": Color(0.28, 0.30, 0.38),
}


static func _mission_material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = MATERIAL_COLORS.get(key, Color(0.5, 0.5, 0.5))
	if key == "marker":
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = false
	_materials[key] = mat
	return mat


static func reset_materials() -> void:
	_materials.clear()


## Nur fuer Tests: wie viele Figuren/Requisiten hat eine Szene?
static func count_parts(root: Node) -> Dictionary:
	var out := {"actors": 0, "props": 0, "meshes": 0}
	if root == null:
		return out
	var actor_root: Node = root.get_node_or_null(NodePath("Actors"))
	var prop_root: Node = root.get_node_or_null(NodePath("Props"))
	out["actors"] = actor_root.get_child_count() if actor_root != null else 0
	out["props"] = prop_root.get_child_count() if prop_root != null else 0
	out["meshes"] = _count_meshes(root)
	return out


static func _count_meshes(node: Node) -> int:
	var n: int = 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		n += 1
	for child: Node in node.get_children():
		n += _count_meshes(child)
	return n
