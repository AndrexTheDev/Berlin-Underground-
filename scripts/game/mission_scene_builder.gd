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
##  * **Geometrie**: Fahrzeuge sind echte GLB-Modelle (`assets/vehicles/`),
##    Requisiten wie Kisten und Absperrungen bleiben Primitive — bei einem
##    Menschen, der eine Kiste ansieht, ist der Unterschied zwischen einem
##    Quader und einem Kistenmodell null, und ein GLB waere ein Draw Call
##    mehr. Ein Auto ist dagegen der auffaelligste Gegenstand der Szene: das
##    war ein Kasten mit fuenf Quadern und ist jetzt ein Modell.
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
	_build_actors(root, scene, mission)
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
	var seg_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", Vector3(0.35, 0.04, radius * 0.4), false, false, true)
	for i in segments:
		var winkel: float = TAU * float(i) / float(segments)
		var inst := MeshInstance3D.new()
		inst.mesh = seg_mesh
		inst.material_override = mat
		inst.position = Vector3(cos(winkel) * radius, 0.03, sin(winkel) * radius)
		inst.rotation.y = -winkel
		ring.add_child(inst)
	ring.set_meta(&"objective_radius", radius)


## Figuren der Szene. `roles` kommt aus den Missionsdaten, z. B.
## {"guards": 3, "civilians": 8}. Die Gangart wird aus dem Animationskatalog
## gewaehlt — dieselbe Figur sieht dadurch anders aus als der Nachbar.
func _build_actors(root: Node3D, scene: Dictionary, mission: Dictionary = {}) -> void:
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
			var role_name: String = String(eintrag.get("role", "civilian"))
			actor.apply_mission_role(role_name, float(eintrag.get("health", 0.0)))
			if role_name == "contact" and not mission.is_empty():
				actor.set_meta(&"mission_id", String(mission.get("id", "")))
				actor.set_meta(&"mission_title", String(mission.get("title", "")))
				actor.set_meta(&"mission_briefing", String(mission.get("briefing", "")))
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
			# Echte Holzkiste (Quaternius, CC0) statt eines Wuerfels — die
			# haeufigste Requisite der Missionen (fuenf Szenen).
			if not _attach_prop(root, "res://assets/props/quaternius/Crate.glb", 0.8):
				_add_box(root, Vector3(0.8, 0.8, 0.8), Vector3(0, 0.4, 0), "wood")
		"barrier", "absperrung":
			if not _attach_prop(root, "res://assets/props/quaternius/Fence.glb", 0.95):
				_add_box(root, Vector3(1.8, 0.12, 0.12), Vector3(0, 0.95, 0), "accent")
				_add_box(root, Vector3(0.1, 0.95, 0.1), Vector3(-0.75, 0.48, 0), "metal_mid")
				_add_box(root, Vector3(0.1, 0.95, 0.1), Vector3(0.75, 0.48, 0), "metal_mid")
		"car", "fahrzeug":
			# Echtes Modell statt fuenf Quadern. Faellt bei fehlenden Assets
			# auf die alte Kastenform zurueck, damit die Mission auch im
			# Thin-Repo einen Wagen hat.
			if not _attach_vehicle(root, "sedan", rng):
				_add_box(root, Vector3(1.85, 0.72, 4.2), Vector3(0, 0.62, 0), "car_body")
				_add_box(root, Vector3(1.55, 0.55, 2.0), Vector3(0, 1.24, -0.25), "glass")
				for sx: float in [-0.82, 0.82]:
					for sz: float in [-1.35, 1.35]:
						_add_box(root, Vector3(0.22, 0.55, 0.55), Vector3(sx, 0.30, sz), "polymer")
		"truck", "laster":
			if not _attach_vehicle(root, "truck", rng):
				_add_box(root, Vector3(2.0, 1.0, 5.0), Vector3(0, 0.8, 0), "metal_dark")
		"dumpster", "container":
			if not _attach_prop(root, "res://assets/props/kaykit/dumpster.gltf", 1.1):
				_add_box(root, Vector3(1.4, 1.1, 1.0), Vector3(0, 0.55, 0), "metal_dark")
		"bin", "muelleimer":
			if not _attach_prop(root, "res://assets/props/city/lixeira.glb", 1.05):
				_add_box(root, Vector3(0.6, 1.0, 0.6), Vector3(0, 0.5, 0), "metal_dark")
		"sign", "schild":
			if not _attach_prop(root, "res://assets/props/street/Sign_Stop.glb", 1.8):
				_add_box(root, Vector3(0.9, 1.6, 0.1), Vector3(0, 0.8, 0), "accent")
		"barrel", "fass":
			if not _attach_prop(root, "res://assets/props/quaternius/Barrel.glb", 0.95):
				_add_box(root, Vector3(0.6, 0.95, 0.6), Vector3(0, 0.48, 0), "metal_mid")
		_:
			if not _attach_prop(root, "res://assets/props/quaternius/Crate.glb", 0.6):
				_add_box(root, Vector3(0.6, 0.6, 0.6), Vector3(0, 0.3, 0), "wood")
	return root


## Haengt ein echtes Requisitenmodell an `parent` und normiert es auf
## `ziel_hoehe` Meter. Gibt false zurueck, wenn die GLB fehlt.
##
## Anders als bei den Fahrzeugen wird hier NICHT der gemeinsame Massstab
## benutzt: eine Kiste hat keine Referenzgroesse wie ein Auto, sie muss einfach
## in die Szene passen. Der Fuss wird auf y=0 gesetzt, damit sie auf dem
## Gehweg steht statt darin.
static func _attach_prop(parent: Node3D, pfad: String, ziel_hoehe: float) -> bool:
	if not ResourceLoader.exists(pfad):
		return false
	var ps: PackedScene = load(pfad) as PackedScene
	if ps == null:
		return false
	var root: Node3D = ps.instantiate() as Node3D
	if root == null:
		return false
	var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
	var lo: float = 1e9
	var hi: float = -1e9
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		var bb: AABB = mi.mesh.get_aabb()
		var xf: Transform3D = mi.transform
		var pnode: Node = mi.get_parent()
		while pnode != null and pnode != root:
			if pnode is Node3D:
				xf = (pnode as Node3D).transform * xf
			pnode = pnode.get_parent()
		for e in 8:
			var p: Vector3 = bb.position + bb.size * Vector3(
				1.0 if (e & 1) else 0.0, 1.0 if (e & 2) else 0.0,
				1.0 if (e & 4) else 0.0)
			var y: float = (xf * p).y
			lo = minf(lo, y)
			hi = maxf(hi, y)
	var h: float = hi - lo
	if h <= 0.0001:
		root.free()
		return false
	var f: float = ziel_hoehe / h
	root.scale = Vector3.ONE * f
	root.position.y = -lo * f
	parent.add_child(root)
	return true


## Haengt ein echtes Fahrzeugmodell an `parent`. Gibt false zurueck, wenn die
## GLB fehlt — der Aufrufer baut dann den alten Kasten.
##
## Drei Dinge muessen nachgeholt werden, die die GLB nicht mitbringt:
##   1. **Farbatlas**: die Kenney-Modelle sind vollstaendig weiss; die Farbe
##      steckt in `colormap.png` und die UVs zeigen darauf. Ohne das Setzen
##      der Textur ist jedes Auto ein weisser Klotz. (Godot setzt die Textur
##      beim Import nicht, weil die GLB sie nicht referenziert.)
##   2. **Massstab**: die Kenney-Fahrzeuge sind Spielzeugmassstab (Sedan
##      2.55 m). Hier wird NICHT auf eine Wunschlaenge normiert, sondern
##      derselbe Faktor benutzt wie im Fahrzeug-Controller
##      (`MODELL_MASSSTAB` = 1.2333) — sonst waere das geparkte Auto in der
##      Mission 4.4 m lang und 2.24 m hoch, waehrend dasselbe Modell auf der
##      Strasse 3.39 m lang und 1.60 m hoch ist. Zwei Massstaebe fuer dasselbe
##      Asset sind genau die Art Fehler, die man erst auf einem Screenshot
##      nebeneinander sieht.
##   3. **Bodenkontakt**: der Modellnullpunkt liegt in der Radmitte, nicht auf
##      dem Boden. Ohne Verschiebung schwebt der Wagen.
## Muss zu `VehicleController.MODELL_MASSSTAB` passen.
const MODELL_MASSSTAB: float = 1.2333


static var _fahrzeug_cache: Dictionary = {}


static func _attach_vehicle(parent: Node3D, modell: String, rng: RandomNumberGenerator) -> bool:
	var pfad: String = "res://assets/vehicles/models/%s.glb" % modell
	if not ResourceLoader.exists(pfad):
		return false
	var inst: Node3D = _fahrzeug_instanz(pfad)
	if inst == null:
		return false
	# Farbe: Variante je Aufruf, damit nicht alle Wagen gleich aussehen.
	var farben: Array[Color] = [
		Color(0.62, 0.16, 0.14), Color(0.74, 0.72, 0.68),
		Color(0.16, 0.22, 0.34), Color(0.20, 0.30, 0.22),
		Color(0.30, 0.30, 0.32),
	]
	var farbe: Color = farben[rng.randi_range(0, farben.size() - 1)]
	_faerbe_fahrzeug(inst, farbe)
	parent.add_child(inst)
	return true


## Baut (oder kopiert) eine Fahrzeuginstanz, normiert auf `ZIEL_LAENGE` und mit
## dem Radmittelpunkt auf y=0. Das Ergebnis wird zwischengespeichert, weil
## `duplicate()` billiger ist als ein GLB-Import je Requisite.
static func _fahrzeug_instanz(pfad: String) -> Node3D:
	var meta: Dictionary = _fahrzeug_cache.get(pfad, {})
	if meta.is_empty():
		var ps: PackedScene = load(pfad) as PackedScene
		if ps == null:
			return null
		var probe: Node3D = ps.instantiate() as Node3D
		if probe == null:
			return null
		var tex: Texture2D = load("res://assets/vehicles/racing/colormap.png") as Texture2D
		if tex == null:
			tex = load("res://assets/vehicles/models/%s_colormap.png" % pfad.get_file().get_basename()) as Texture2D
		var meshes: Array = probe.find_children("*", "MeshInstance3D", true, false)
		var bb := AABB()
		var first: bool = true
		for mi: MeshInstance3D in meshes:
			if mi.mesh == null:
				continue
			var mbb: AABB = mi.mesh.get_aabb()
			var xf: Transform3D = mi.transform
			for ecke in 8:
				var p: Vector3 = mbb.position + mbb.size * Vector3(
					1.0 if (ecke & 1) else 0.0,
					1.0 if (ecke & 2) else 0.0,
					1.0 if (ecke & 4) else 0.0)
				var wp: Vector3 = xf * p
				if first:
					bb = AABB(wp, Vector3.ZERO)
					first = false
				else:
					bb = bb.expand(wp)
		probe.free()
		meta = {
			"scene": ps,
			"tex": tex,
			"y_offset": -bb.position.y * MODELL_MASSSTAB,
		}
		_fahrzeug_cache[pfad] = meta
	var cached_ps: PackedScene = meta["scene"] as PackedScene
	var root: Node3D = cached_ps.instantiate() as Node3D
	if root == null:
		return null
	var tex_cached: Texture2D = meta["tex"] as Texture2D
	if tex_cached != null:
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					var smat := mat as StandardMaterial3D
					smat.albedo_texture = tex_cached
					if smat.normal_texture == null:
						smat.normal_enabled = true
						smat.normal_texture = ProceduralTextures.panel_normal(64)
						smat.normal_scale = 0.22
	root.scale = Vector3.ONE * MODELL_MASSSTAB
	root.position.y = float(meta["y_offset"])
	return root


## Faerbt nur die Karosserie, nicht Reifen und Scheiben: die Kenney-Modelle
## benutzen fuer alles dieselbe Textur, ein `material_override` wuerde also
## auch die Raeder umfaerben.
static func _faerbe_fahrzeug(root: Node3D, farbe: Color) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var n: String = String(mi.name).to_lower()
		if n.contains("wheel") or n.contains("tyre") or n.contains("tire"):
			continue
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D:
				var dup: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				dup.albedo_color = farbe
				mi.mesh.surface_set_material(s, dup)


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat_key: String) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = SharedMaterials.load_glb_array_mesh(
		"res://assets/models/generated/buildings/wall_box_uv01.glb",
		"", size, false, false, true)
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
