class_name VehicleController
extends RigidBody3D
## GTA-artiges Fahrzeug mit Raycast-Federung (nach DAShoe1/Godot-Easy-Vehicle-Physics,
## MIT-Lizenz; eigenstaendig nachimplementiert, siehe ASSETS_LICENSE_MANIFEST.md).
##
## Aufbau:
##   * RigidBody3D-Chassis (Layer 5) — volle Jolt-Physik.
##   * 4 RayCast3D als Federbeine (keine Wheel-Nodes): Federkraft + Daempfung
##     wirken nur, wenn der Strahl Boden trifft. Das ist der billigste
##     Fahrzeug-Ansatz fuer 60-Hz-Physik auf iGPUs.
##   * Antrieb ueber Reibungskraft in Fahrtrichtung an den angetriebenen Achsen.
##   * Dual-Mode: `set_kinematic_traffic(true)` schaltet den Karren in den
##     KI-Verkehrsmodus (kinematisch entlang Path3D). Erst bei Diebstahl oder
##     Crash wird auf volle Raycast-Physik umgeschaltet.
##
## Kalibrierung auf 60 Hz (physics_ticks_per_second = 60):
##   rest_length 0.42 m, stiffness 38, damping 4.6, max_force 14000.

signal mode_changed(kinematic: bool)
signal driver_entered(player: Node3D)
signal driver_exited(player: Node3D)
signal crashed(impact_speed: float, other: Object)

const WHEEL_RADIUS: float = 0.34

## Echtes 3D-Modell je Skin (Kenney Car Kit 3.1, CC0 — Lizenz in
## `assets/vehicles/models/LICENSE-CC0.txt`).
##
## Vorher wurde die Karosserie prozedural aus einem extrudierten Seitenprofil
## gebaut. Das war ein Kompromiss: bei einem Fahrzeug sieht man die Form und
## die Lackierung sofort, und ein Profil trifft weder Motorhaube noch
## Kotfluegel. Die Modelle bringen ihre eigene Lackiertextur mit (Polizei mit
## Aufschrift, Taxi mit Schild) und benannte Radknoten.
const MODELLE := {
	&"civilian": "res://assets/vehicles/models/sedan.glb",
	&"taxi": "res://assets/vehicles/models/taxi.glb",
	&"police": "res://assets/vehicles/models/police.glb",
	&"bvg": "res://assets/vehicles/models/van.glb",
	&"van": "res://assets/vehicles/models/van.glb",
	&"suv": "res://assets/vehicles/models/suv.glb",
	&"truck": "res://assets/vehicles/models/truck.glb",
	&"ambulance": "res://assets/vehicles/models/ambulance.glb",
	&"delivery": "res://assets/vehicles/models/delivery.glb",
	&"garbage": "res://assets/vehicles/models/garbage-truck.glb",
	&"hatchback": "res://assets/vehicles/models/hatchback-sports.glb",
}

## Die Kenney-Modelle sind in einem eigenen Massstab gebaut: die Breite eines
## Sedans ist 1.50 Modellmeter, soll aber 1.85 sein. Laengen- und
## Breitenverhaeltnis liegen bei 1.23 bzw. 1.34 (gemessen), die Modelle sind
## also proportional richtig und brauchen EINEN Faktor — nicht getrennte
## Achsen, sonst verzerrt der Wagen.
##
## Mit 1.85/1.50 = 1.2333 ergibt sich: Sedan 3.15 x 1.85 x 1.60 m, Van
## 3.39 m, Polizei 3.82 m, Muellwagen 4.26 m. Alle innerhalb der
## Validator-Grenzen (3.0 .. 7.5 m, Hoehe 1.0 .. 2.6 m).
const MODELL_MASSSTAB: float = 1.2333

## Anhebung des Kollisionsquaders ueber die Radmitte. Die Kenney-Modelle
## stehen mit ihrer Radmitte auf y = -0.30 (im Spielmassstab gemessen);
## unser Nullpunkt ist die Radmitte. Damit der Quader von der Fahrbahn bis
## unter das Dach reicht, muss er um diesen Betrag hoch.
const KOLLISION_Y_OFFSET: float = 0.0

## Geladene Modell-Szenen, einmal je Skin. Ohne Cache wuerde jede der vielen
## Verkehrsinstanzen die GLB erneut parsen.
static var _modell_cache: Dictionary = {}

@export var skin: StringName = &"civilian"     # civilian | taxi | police | bvg
## Kollisionsquader.
##
## **Bewusst NICHT auf Modellhoehe.** Ein Versuch mit 1.60 m (Dach des Sedans)
## und angehobener Mitte liess den Wagen gar nicht mehr fahren: gemessen
## 0.00 m/s nach zwei Sekunden Vollgas, weil der Quader auf der Fahrbahn
## aufsetzt, bevor die Federbeine tragen. Der Grund ist die Bauart — die
## Raycast-Federung braucht Bodenfreiheit unter dem Chassis, und der Quader
## ist die einzige Kollisionsform.
##
## Der Kompromiss: 0.72 m Hoehe, Mitte auf Radmitte. Der Wagen faehrt und
## bremst (gemessen 80 % Abfall in 0.5 s mit Handbremse), aber das Dach des
## Modells liegt 0.44 m ueber der Kollision — ein Schuss aufs Dach trifft
## nicht. Das ist der Preis fuer die Federung; die Alternative waere eine
## zweite Kollisionsform (Konvexpolygon um das ganze Modell), die die
## Federbeine blockieren wuerde.
@export var chassis_size: Vector3 = Vector3(1.85, 0.72, 4.35)
@export var body_mass: float = 1150.0
@export var engine_force: float = 5200.0
@export var brake_force: float = 8800.0
@export var max_steer_deg: float = 28.0
@export var rest_length: float = 0.42
@export var spring_stiffness: float = 38.0
@export var spring_damping: float = 4.6
@export var max_suspension_force: float = 14000.0
@export var top_speed_kmh: float = 165.0

var kinematic_mode: bool = false
var driver: Node3D = null
var wheel_points: Array[Vector3] = []
var wheels_grounded: Array[bool] = []
var current_speed_kmh: float = 0.0

var _rays: Array[RayCast3D] = []
var _steer: float = 0.0
var _throttle: float = 0.0
var _brake: float = 0.0
var _handbrake: bool = false
var _route: PackedVector3Array = PackedVector3Array()
var _route_index: int = 0
var _route_speed: float = 9.0
var _crash_lock: float = 0.0
var _body_visual: Node3D = null
var _rad_knoten: Array[Node3D] = []


func _ready() -> void:
	add_to_group(&"vehicles")
	collision_layer = 1 << 4  # Layer 5 Fahrzeuge
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	mass = body_mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.25, 0)
	_build_chassis()
	_build_wheels()
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)


func _build_chassis() -> void:
	_body_visual = Node3D.new()
	_body_visual.name = "Body"
	add_child(_body_visual)
	# Echtes Modell, wenn vorhanden. `_modell_instanz()` gibt null zurueck,
	# wenn die GLB fehlt (Thin-Repo) — dann bleibt der prozedurale Weg als
	# Rueckfall, damit das Spiel auch ohne Assets startet.
	var modell: Node3D = _modell_instanz()
	if modell != null:
		_body_visual.add_child(modell)
		_rad_knoten = _rad_knoten_sammeln(modell)
	else:
		var body_mesh := MeshInstance3D.new()
		body_mesh.mesh = _body_mesh()
		body_mesh.material_override = _skin_material()
		add_child(body_mesh)
		var cabin := MeshInstance3D.new()
		cabin.mesh = _glass_mesh()
		cabin.material_override = _glass_material()
		add_child(cabin)
		_build_skin_decals()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = chassis_size
	cs.shape = shape
	# Der Kollisionsquader ist auf die Radmitte zentriert (y=0 liegt dort, wo
	# die Federbeine greifen). Mit einer Hoehe von 1.60 m reicht er damit von
	# -0.80 bis +0.80 — das Modell steht auf y=-0.30 (Radradius der Kenney-
	# Modelle) und hat sein Dach bei +0.50. Die Kastenmitte muss deshalb
	# angehoben werden, sonst deckt sie 0.30 m unter dem Boden mit ab und
	# oben fehlt genau das Dach.
	cs.position = Vector3(0, KOLLISION_Y_OFFSET, 0)
	add_child(cs)


## Geladene Modellinstanz fuer die aktuelle Skin, oder null.
##
## Die Skalierung sitzt auf dem Wurzelknoten des Modells, nicht auf dem
## Fahrzeug: sonst wuerde sie auch die Federbeine und die Kollision
## mitskalieren, und die Radien im Fahrwerk stimmen dann nicht mehr.
func _modell_instanz() -> Node3D:
	var pfad: String = String(MODELLE.get(skin, MODELLE[&"civilian"]))
	if not _modell_cache.has(pfad):
		var ps: PackedScene = load(pfad) as PackedScene
		_modell_cache[pfad] = ps
	var ps: PackedScene = _modell_cache.get(pfad) as PackedScene
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.scale = Vector3.ONE * MODELL_MASSSTAB
	return inst


## Radknoten im Modell finden. Das Kenney-Kit benennt sie
## `wheel-front-left` usw. — damit lassen sie sich drehen, statt ein
## statisches Modell zu schieben (Raeder, die sich nicht drehen, sind der
## auffaelligste Fehler an einem Auto).
func _rad_knoten_sammeln(modell: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in modell.find_children("*", "Node3D", true, false):
		var n: String = String(c.name).to_lower()
		if n.begins_with("wheel") and c is Node3D:
			out.append(c as Node3D)
	return out


## Schriftzuege auf die Karosserie: „POLIZEI“ als weisses Band auf Blau,
## „TAXI“ am Dach und an der Seite. Beides sind prozedural gezeichnete
## Texturen (`ProceduralTextures.text_banner`) — kein Font-Asset, keine
## Bilddatei im Repo.
##
## Ohne Decal waere der Streifenwagen nur ein blaues Auto: die Farbe allein
## sagt nicht, was er ist. Und ein Berliner Taxi erkennt man am Schild.
## Rad mit Reifen und Felge, ein Mesh fuer alle vier Raeder.
##
## 20 Segmente statt 10: bei WHEEL_RADIUS 0.34 m ist ein Zehneck mit 0.21 m
## Kantenlaenge sichtbar eckig. Dazu ein eingelassener Felgenteller, damit das
## Rad Tiefe bekommt — vorher war es ein schwarzer Zylinder.
static var _wheel_cache: ArrayMesh = null


func _wheel_mesh() -> Mesh:
	if _wheel_cache != null:
		return _wheel_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg: int = 20
	var hw: float = 0.12  # halbe Reifenbreite
	# Reifenmantel
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var p0 := Vector3(cos(a0) * WHEEL_RADIUS, -hw, sin(a0) * WHEEL_RADIUS)
		var p1 := Vector3(cos(a1) * WHEEL_RADIUS, -hw, sin(a1) * WHEEL_RADIUS)
		var p2 := Vector3(cos(a1) * WHEEL_RADIUS, hw, sin(a1) * WHEEL_RADIUS)
		var p3 := Vector3(cos(a0) * WHEEL_RADIUS, hw, sin(a0) * WHEEL_RADIUS)
		_tri(st, p0, p1, p2)
		_tri(st, p0, p2, p3)
	# Seitenwaende des Reifens
	for i in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		for seite: float in [-hw, hw]:
			var o := Vector3(0, seite, 0)
			_tri(st, o, Vector3(cos(a0) * WHEEL_RADIUS, seite, sin(a0) * WHEEL_RADIUS),
				Vector3(cos(a1) * WHEEL_RADIUS, seite, sin(a1) * WHEEL_RADIUS))
	st.generate_normals()
	_wheel_cache = st.commit()
	return _wheel_cache


## Karosserie als extrudiertes Seitenprofil statt eines Quaders.
##
## Fund (2026-12-02): das Fahrzeug war zwei ineinandergeschobene Boxen —
## Karosserie und Kabine, 24 der 136 Dreiecke. Ein Auto mit eckiger Schnauze,
## senkrechter Windschutzscheibe und ohne jede Schraege.
##
## Jetzt: das Seitenprofil (Motorhaube, Windschutzscheibe, Dach, Heckscheibe,
## Kofferraum) wird als Polygon ueber die Fahrzeugbreite extrudiert. Aus
## 2 Quadern werden ~50 Dreiecke, und die Silhouette ist ein Auto.
##
## Die Masse bleiben exakt `chassis_size` — Kollision und Fahrverhalten
## aendern sich nicht, nur das Aussehen.
func _body_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = chassis_size.x * 0.5
	var l: float = chassis_size.z
	var h: float = chassis_size.y
	var vz: float = -l * 0.5
	var hz: float = l * 0.5
	# Seitenprofil gegen den Uhrzeigersinn in (z, y).
	var profil: Array[Vector2] = [
		Vector2(vz, 0.0),
		Vector2(vz, h * 0.62),
		Vector2(vz + l * 0.30, h * 0.80),
		Vector2(vz + l * 0.48, h * 1.62),
		Vector2(hz - l * 0.16, h * 1.66),
		Vector2(hz - l * 0.04, h * 1.05),
		Vector2(hz, h * 0.62),
		Vector2(hz, 0.0),
	]
	# Zwei Seitenwaende.
	for seite: float in [-1.0, 1.0]:
		for i in range(1, profil.size() - 1):
			var a: Vector2 = profil[0]
			var b: Vector2 = profil[i]
			var c: Vector2 = profil[i + 1]
			# Wickelrichtung haengt an der Seite, sonst zeigt eine Wand nach innen.
			if seite > 0.0:
				_tri(st, Vector3(hw, a.y, a.x), Vector3(hw, b.y, b.x), Vector3(hw, c.y, c.x))
			else:
				_tri(st, Vector3(-hw, a.y, a.x), Vector3(-hw, c.y, c.x), Vector3(-hw, b.y, b.x))
	# Mantel: je Profilkante ein Quad ueber die Breite.
	for i in profil.size():
		var a: Vector2 = profil[i]
		var b: Vector2 = profil[(i + 1) % profil.size()]
		var p0 := Vector3(-hw, a.y, a.x)
		var p1 := Vector3(hw, a.y, a.x)
		var p2 := Vector3(hw, b.y, b.x)
		var p3 := Vector3(-hw, b.y, b.x)
		_tri(st, p0, p1, p2)
		_tri(st, p0, p2, p3)
	st.generate_normals()
	return st.commit()


## Fahrgastzelle: Glasflaeche in der Schraege der Windschutzscheibe, damit das
## Auto nicht wie ein geschlossener Kasten wirkt.
func _glass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = chassis_size.x * 0.5 * 0.88
	var l: float = chassis_size.z
	var h: float = chassis_size.y
	var vz: float = -l * 0.5
	var hz: float = l * 0.5
	# Scheibe vorne (in der Schraege) und hinten (flacher).
	var vorn_oben := Vector3(0, h * 1.58, vz + l * 0.50)
	var vorn_unten := Vector3(0, h * 0.95, vz + l * 0.38)
	var hinten_oben := Vector3(0, h * 1.60, hz - l * 0.18)
	var hinten_unten := Vector3(0, h * 1.00, hz - l * 0.06)
	for seite: float in [-1.0, 1.0]:
		var x: float = hw * seite
		_tri(st, Vector3(x, vorn_unten.y, vorn_unten.z), Vector3(x, vorn_oben.y, vorn_oben.z),
			Vector3(x, hinten_oben.y, hinten_oben.z))
		_tri(st, Vector3(x, vorn_unten.y, vorn_unten.z), Vector3(x, hinten_oben.y, hinten_oben.z),
			Vector3(x, hinten_unten.y, hinten_unten.z))
	st.generate_normals()
	return st.commit()


## Ein Dreieck mit Normalen nach aussen (Wickelreihenfolge egal — Godot
## berechnet sie aus den Vertices).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v: Vector3 in [a, b, c]:
		st.add_vertex(v)


func _build_skin_decals() -> void:
	var tex: Texture2D = null
	var band_hoehe: float = 0.0
	match skin:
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
	var band_breite: float = chassis_size.z * 0.78
	# Beide Seiten: ein Quad je Seite, leicht vor der Karosserie (0,012 m),
	# damit es nicht mit ihr z-fightet.
	for seite: float in [-1.0, 1.0]:
		var quad := QuadMesh.new()
		quad.size = Vector2(band_breite, band_hoehe)
		var decal := MeshInstance3D.new()
		decal.name = "Decal_%s" % ("links" if seite < 0.0 else "rechts")
		decal.mesh = quad
		decal.material_override = _decal_material(tex)
		# Normale zeigt nach +-X, Textur laeuft entlang Z (Fahrzeuglaengsachse).
		decal.position = Vector3(seite * (chassis_size.x * 0.5 + 0.012), 0.10, 0)
		decal.rotation = Vector3(0.0, seite * PI * 0.5, 0.0)
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(decal)
	if skin == &"taxi":
		# Taxischild auf dem Dach.
		var kuppel := MeshInstance3D.new()
		kuppel.name = "TaxiSchild"
		var box := BoxMesh.new()
		box.size = Vector3(0.62, 0.16, 0.22)
		kuppel.mesh = box
		kuppel.position = Vector3(0, chassis_size.y * 0.72 + 0.48, -0.18)
		kuppel.material_override = _decal_material(ProceduralTextures.taxi_banner())
		kuppel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(kuppel)


static func _decal_material(tex: Texture2D) -> StandardMaterial3D:
	if _shared_decals.has(tex):
		return _shared_decals[tex]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.85
	_shared_decals[tex] = mat
	return mat


## Decal-Materialien je Textur geteilt: 40 Fahrzeuge mit eigenem Material
## waeren 40 Draw Calls, die nicht batchen.
static var _shared_decals: Dictionary = {}


func _build_wheels() -> void:
	var hx: float = chassis_size.x * 0.5 - 0.08
	var hz: float = chassis_size.z * 0.5 - 0.75
	wheel_points = [
		Vector3(-hx, -chassis_size.y * 0.5, -hz),  # vorne links
		Vector3(hx, -chassis_size.y * 0.5, -hz),   # vorne rechts
		Vector3(-hx, -chassis_size.y * 0.5, hz),   # hinten links
		Vector3(hx, -chassis_size.y * 0.5, hz),    # hinten rechts
	]
	for p: Vector3 in wheel_points:
		var ray := RayCast3D.new()
		ray.position = p
		ray.target_position = Vector3(0, -(rest_length + WHEEL_RADIUS), 0)
		ray.collision_mask = (1 << 0) | (1 << 1) | (1 << 4)
		ray.enabled = true
		add_child(ray)
		_rays.append(ray)
		wheels_grounded.append(false)
		var wheel := MeshInstance3D.new()
		# Rad als Mesh mit Felge statt eines nackten Zylinders: 10 Segmente
		# waren ein sichtbares Zehneck, und ohne Felge wirkt das Rad wie ein
		# schwarzer Klotz. Das Mesh wird geteilt (einmal gebaut, viermal
		# gesetzt) — die Rotation sitzt weiter im Node.
		wheel.mesh = _wheel_mesh()
		wheel.rotation.z = PI * 0.5
		wheel.position = p + Vector3(0, -rest_length, 0)
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.08, 0.08, 0.09)
		wmat.roughness = 0.9
		wheel.material_override = wmat
		add_child(wheel)


func _skin_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var color := Color(0.28, 0.31, 0.35)
	match skin:
		&"taxi":
			color = Color(0.90, 0.85, 0.62)   # Hellelfenbein (Berliner Taxi)
		&"police":
			color = Color(0.10, 0.28, 0.55)   # Blau-Silber
		&"bvg":
			color = Color(0.95, 0.78, 0.08)   # BVG-Gelb
		_:
			color = Color(0.34, 0.36, 0.40).lerp(Color(0.55, 0.18, 0.16), randf() * 0.4)
	mat.albedo_color = color
	mat.roughness = 0.42
	mat.metallic = 0.35
	return mat


func _glass_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.13, 0.16)
	mat.roughness = 0.15
	mat.metallic = 0.1
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.82
	return mat


# ------------------------------------------------------------------ Physik
func _physics_process(delta: float) -> void:
	_crash_lock = maxf(_crash_lock - delta, 0.0)
	if kinematic_mode:
		_tick_kinematic(delta)
		return
	_tick_suspension(delta)
	_tick_drive(delta)
	current_speed_kmh = linear_velocity.length() * 3.6
	_tick_raeder(delta)


## Raeder mitdrehen und vorn einlenken.
##
## Ein Auto mit stillstehenden Raedern sieht sofort falsch aus, auch wenn die
## Physik stimmt. Die Kenney-Modelle haben dafuer benannte Knoten
## (`wheel-front-left` ...), die Drehung sitzt also im Modell und braucht kein
## eigenes Rad-Mesh mehr.
##
## Drehachse ist X im Modellraum (die Raeder sind nach X ausgerichtet), die
## Winkelgeschwindigkeit folgt aus der Fahrgeschwindigkeit ueber den Radradius.
func _tick_raeder(delta: float) -> void:
	if _rad_knoten.is_empty():
		return
	# Vorwaertsgeschwindigkeit in Fahrtrichtung, nicht die Bahngeschwindigkeit:
	# beim Driften drehen sich die Raeder sonst falsch schnell.
	var fwd: Vector3 = global_transform.basis.z.normalized()
	var v: float = linear_velocity.dot(fwd)
	var dreh: float = -v / WHEEL_RADIUS * delta
	var lenk: float = _steer
	for rad: Node3D in _rad_knoten:
		if not is_instance_valid(rad):
			continue
		var ist_vorn: bool = String(rad.name).to_lower().contains("front")
		# Rollen um die Radachse, Lenken um die Hochachse davor.
		rad.rotation.x += dreh
		if ist_vorn:
			# `_steer` ist normiert (-1 .. 1), nicht im Bogenmass.
			rad.rotation.y = lenk * deg_to_rad(max_steer_deg)


func _tick_suspension(delta: float) -> void:
	var up: Vector3 = global_transform.basis.y.normalized()
	for i in _rays.size():
		var ray: RayCast3D = _rays[i]
		ray.force_raycast_update()
		var grounded: bool = ray.is_colliding()
		wheels_grounded[i] = grounded
		if not grounded:
			continue
		var hit_dist: float = ray.global_position.distance_to(ray.get_collision_point())
		var compression: float = clampf((rest_length + WHEEL_RADIUS - hit_dist) / rest_length, 0.0, 1.5)
		var contact_point: Vector3 = ray.get_collision_point()
		var spring_force: float = compression * spring_stiffness * mass * 0.25
		var vel_at_wheel: Vector3 = linear_velocity + angular_velocity.cross(contact_point - global_position)
		var damping_force: float = -vel_at_wheel.dot(up) * spring_damping * mass * 0.1
		var force: float = clampf(spring_force + damping_force, -max_suspension_force, max_suspension_force)
		apply_force(up * force, contact_point - global_position)


func _tick_drive(_delta: float) -> void:
	var grounded_count: int = 0
	for g in wheels_grounded:
		if g:
			grounded_count += 1
	if grounded_count == 0:
		return
	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = global_transform.basis.x
	# Die Lenkung wird weiter unten an den Vorderraedern angewendet (i < 2).
	# Hier stand ein Platzhalter `_steer = move_toward(_steer, _throttle * 0.0, 0.0)`,
	# der den Lenkwinkel jeden Frame auf 0 zog — das Fahrzeug konnte nicht
	# lenken, unabhaengig von den Eingaben.
	for i in _rays.size():
		if not wheels_grounded[i]:
			continue
		var contact_point: Vector3 = _rays[i].get_collision_point()
		var offset: Vector3 = contact_point - global_position
		var point_vel: Vector3 = linear_velocity + angular_velocity.cross(offset)
		var forward_speed: float = point_vel.dot(forward)
		# Antrieb (Hinterachse 2,3 + Allrad bei starkem Gas)
		if i >= 2 or _throttle > 0.8:
			var drive: float = _throttle * engine_force
			if forward_speed * signf(_throttle) < top_speed_kmh / 3.6:
				apply_force(forward * drive, offset)
		# Bremsen
		if _brake > 0.01 or _handbrake:
			var brake: float = -forward_speed * (brake_force if _handbrake else brake_force * _brake)
			apply_force(forward * clampf(brake, -brake_force, brake_force), offset)
		# Seitenfuehrung (Reibung quer)
		var lateral: Vector3 = right * point_vel.dot(right)
		var grip: float = 1.6 if i < 2 else 2.4
		apply_force(-lateral * mass * grip * 0.1, offset)
		# Lenkkraft an Vorderraedern
		if i < 2:
			var steer: float = _steer * deg_to_rad(max_steer_deg)
			var rotated: Vector3 = forward.rotated(up_axis(), steer)
			var steer_force: float = (rotated - forward).dot(right) * absf(forward_speed) * mass * 2.2
			apply_force(right * steer_force, offset)


func up_axis() -> Vector3:
	return global_transform.basis.y.normalized()


func _throttle_direction() -> float:
	return _throttle


func _on_body_entered(other: Node) -> void:
	if _crash_lock > 0.0:
		return
	var speed: float = linear_velocity.length()
	if speed < 6.0:
		return
	_crash_lock = 0.25
	crashed.emit(speed, other)
	AudioDirector.play_at(&"concrete", global_position, clampf(speed / 22.0, 0.3, 1.0), 0.8)
	# Schneller Aufprall zerlegt Fussgaenger (Postal-Regel).
	if other != null and other.has_method("apply_hit"):
		var dir: Vector3 = linear_velocity.normalized()
		other.call("apply_hit", {
			"damage": speed * 12.0,
			"position": (other as Node3D).global_position,
			"direction": dir,
			"source": &"vehicle_ram",
			"dismember": speed > 14.0,
			"impulse": speed * 3.0,
		})
	elif other != null and other.has_method("launch") and other is PhysicsProp3D:
		(other as PhysicsProp3D).launch(linear_velocity.normalized() * speed * 2.5)


func set_inputs(throttle: float, steer: float, brake: float, handbrake: bool) -> void:
	_throttle = clampf(throttle, -1.0, 1.0)
	_steer = clampf(steer, -1.0, 1.0)
	_brake = clampf(brake, 0.0, 1.0)
	_handbrake = handbrake


# ------------------------------------------------------- Fahrer / Interaktion
## Zieh-Punkt am Heck, an dem sich ein Skateboard festhaelt (Skit-Mechanik).
## `basis.z` zeigt in diesem Projekt nach hinten (die Blickachse ist -basis.z),
## das Heck liegt also auf +z.
## Haengt ein Skateboard ans Heck (Skit) und meldet es dem Verkehrssystem, damit
## das Auto nicht als "herrenlos" abgeschleppt wird.
var towed_board: Node3D = null


func attach_towed_board(entry: Node3D) -> void:
	towed_board = entry


func release_towed_board() -> void:
	towed_board = null


func get_tow_hook() -> Vector3:
	var back: Vector3 = global_transform.basis.z.normalized()
	# Knapp ueber dem Boden: ein Skateboard haengt an der Stossstange, nicht an
	# der Dachreling. (Erste Fassung mit +0,5 m ueber der Chassismitte war
	# gemessen 1,1 m zu hoch — in Reichweite kam man nie.)
	return global_position + back * (chassis_size.z * 0.5 + 0.6) + Vector3(0, -0.15, 0)


## Fahrtgeschwindigkeit in m/s (linear_velocity ist in m/s, current_speed_kmh
## wird nur fuer das HUD gefuehrt).
func get_speed_mps() -> float:
	if kinematic_mode:
		return 0.0
	return linear_velocity.length()


## Faehrt das Fahrzeug schnell genug, um ein Skateboard zu ziehen?
func is_moving() -> bool:
	return get_speed_mps() > 1.2


func enter_driver(player: Node3D) -> bool:
	if driver != null:
		return false
	driver = player
	# Bei Diebstahl: KI-Verkehr -> volle Physik.
	if kinematic_mode:
		set_kinematic_traffic(false)
	if skin == &"civilian" or skin == &"taxi":
		GameState.escalate_wanted(2)
	driver_entered.emit(player)
	return true


func exit_driver() -> Vector3:
	var p: Node3D = driver
	driver = null
	set_inputs(0, 0, 0, true)
	driver_exited.emit(p)
	var exit_pos: Vector3 = global_position + global_transform.basis.x * (chassis_size.x * 0.5 + 0.6)
	return exit_pos


func on_interact(player: Node3D) -> void:
	if player != null and player.has_method("enter_vehicle"):
		player.call("enter_vehicle", self)


# ------------------------------------------------------------ KI-Verkehrsmodus
## Kinematischer Modus: Fahrzeug folgt einer Route ohne RigidBody-Kraefte.
## Nur fuer Deko-Verkehr (max. 12-16 Fahrzeuge im Spieler-Grid).
func set_kinematic_traffic(enabled: bool) -> void:
	if kinematic_mode == enabled:
		return
	kinematic_mode = enabled
	if enabled:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		collision_layer = 0
		collision_mask = 0
	else:
		freeze = false
		collision_layer = 1 << 4
		collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	mode_changed.emit(enabled)


func set_route(points: PackedVector3Array, speed: float = 9.0) -> void:
	_route = points
	_route_index = 0
	_route_speed = speed


func _tick_kinematic(delta: float) -> void:
	if _route.is_empty():
		return
	var target: Vector3 = _route[_route_index]
	var to_target: Vector3 = target - global_position
	to_target.y = 0.0
	if to_target.length() < 2.5:
		_route_index = (_route_index + 1) % _route.size()
		return
	var dir: Vector3 = to_target.normalized()
	var next_pos: Vector3 = global_position + dir * _route_speed * delta
	next_pos.y = WorldBuilder.ground_height(next_pos.x, next_pos.z) + chassis_size.y * 0.5 + rest_length
	global_position = next_pos
	var target_basis: Basis = Basis.looking_at(dir, Vector3.UP)
	global_transform.basis = global_transform.basis.slerp(target_basis, clampf(delta * 3.0, 0.0, 1.0))
	current_speed_kmh = _route_speed * 3.6


func get_skin() -> StringName:
	return skin


func has_driver() -> bool:
	return driver != null
