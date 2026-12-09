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
signal wrecked()
signal trunk_open_requested(vehicle: VehicleController)

const RADIO_STATIONS: Array[String] = [
	"Aus",
	"90er Berlin Underground",
	"Berlin Techno 130 BPM",
	"Kreuzberg Dancehall",
	"Kiez-Tape (MP3-Ordner)",
]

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
	&"firetruck": "res://assets/vehicles/models/firetruck.glb",
	&"sports": "res://assets/vehicles/models/sedan-sports.glb",
	&"luxury_suv": "res://assets/vehicles/models/suv-luxury.glb",
	&"delivery_flat": "res://assets/vehicles/models/delivery-flat.glb",
	&"loader": "res://assets/vehicles/models/tractor-shovel.glb",
	&"race": "res://assets/vehicles/models/race.glb",
	&"motorcycle": "res://assets/vehicles/racing/vehicle-motorcycle.glb",
	&"truck_green": "res://assets/vehicles/racing/vehicle-truck-green.glb",
	&"truck_red": "res://assets/vehicles/racing/vehicle-truck-red.glb",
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
var _fallback_wheels: Array[MeshInstance3D] = []
var interior: VehicleInteriorBuilder = null
var damage_system: VehicleDamageSystem = null
var vehicle_health: float = 100.0
var headlights_on: bool = false
var siren_on: bool = false
var radio_station: int = 0
var _headlights: Array[SpotLight3D] = []
var _siren_light: OmniLight3D = null
var _siren_timer: float = 0.0
var _skid_cooldown: float = 0.0
var _smoke_particles: CPUParticles3D = null
var _radio_player: AudioStreamPlayer = null
var _is_wrecked: bool = false
var _stolen_counted: bool = false
var _swear_panic_timer: float = 0.0
var has_npc_driver: bool = false
var _alarm_timer: float = 0.0
var _siren_yield_timer: float = 0.0
var _siren_check_accum: float = 0.0
var _taillights: Array[MeshInstance3D] = []
var _taillight_mat: StandardMaterial3D = null
var _siren_mat_l: StandardMaterial3D = null
var _siren_mat_r: StandardMaterial3D = null
var _driver_door_pivot: Node3D = null
var _door_tween: Tween = null
var _kinematic_speed: float = 0.0
var _kinematic_steer: float = 0.0
var _prev_kinematic_speed: float = 0.0
var _prev_dyn_speed: float = 0.0
var _body_pitch: float = 0.0
var _body_roll: float = 0.0
var trunk: VehicleTrunk = null
var trunk_id: String = ""


func _ready() -> void:
	add_to_group(&"vehicles")
	collision_layer = 1 << 4  # Layer 5 Fahrzeuge
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	if skin == &"motorcycle":
		engine_force = 6100.0
		top_speed_kmh = 185.0
		max_steer_deg = 34.0
	elif skin == &"sports" or skin == &"race":
		engine_force = 6600.0
		top_speed_kmh = 205.0
		max_steer_deg = 32.0
	elif skin in [&"truck_green", &"truck_red", &"truck", &"firetruck", &"garbage", &"delivery_flat", &"loader"]:
		body_mass = 1600.0
		engine_force = 6600.0
		top_speed_kmh = 135.0
	mass = body_mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.25, 0)
	if trunk_id.is_empty():
		trunk_id = "%s_%d" % [String(skin), abs(name.hash()) % 100000]
	_build_chassis()
	_build_wheels()
	interior = VehicleInteriorBuilder.new()
	interior.name = "Interior"
	add_child(interior)
	interior.build_for(self, _body_visual, skin)
	damage_system = VehicleDamageSystem.new()
	damage_system.name = "DamageSystem"
	add_child(damage_system)
	damage_system.setup(self, _rad_knoten, _fallback_wheels, wheel_points)
	contact_monitor = true
	max_contacts_reported = 6
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_build_taillights()


const GENERATED_SEDAN_GLB := "res://assets/models/generated/vehicles/vehicle_sedan_core.glb"
const GENERATED_TAILLIGHT_GLB := "res://assets/models/generated/vehicles/taillight_bar.glb"
const GENERATED_TAXI_SIGN_GLB := "res://assets/models/generated/vehicles/taxi_sign.glb"


func _build_taillights() -> void:
	if skin == &"motorcycle":
		return
	_taillight_mat = SharedMaterials.tinted_variant(
		"mat_emissive_lamp", Color(0.55, 0.06, 0.06), 0.4)
	_taillight_mat.roughness = 0.2
	var tl_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
		GENERATED_TAILLIGHT_GLB, "", Vector3.ONE, false, true, true)
	var z_back: float = chassis_size.z * 0.48
	for sx: float in [-0.62, 0.62]:
		var tl := MeshInstance3D.new()
		tl.name = "Taillight_%s" % ("L" if sx < 0.0 else "R")
		if tl_mesh != null:
			tl.mesh = tl_mesh
		tl.position = Vector3(sx, 0.24, z_back)
		tl.material_override = _taillight_mat
		tl.visibility_range_end = 110.0
		tl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tl)
		_taillights.append(tl)
	if (skin == &"police" or skin == &"firetruck") and _body_visual != null:
		var bar_mesh: ArrayMesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/buildings/wall_box_uv01.glb",
			"", Vector3(0.46, 0.11, 0.22), false, false, true)
		_siren_mat_l = _create_siren_mat(Color(0.14, 0.48, 1.0))
		_siren_mat_r = _create_siren_mat(Color(1.0, 0.18, 0.14))
		for side: int in [-1, 1]:
			var lamp := MeshInstance3D.new()
			lamp.name = "PoliceRoofBeacon_%s" % ("L" if side < 0 else "R")
			lamp.mesh = bar_mesh
			lamp.position = Vector3(float(side) * 0.28, 0.56, -0.08)
			lamp.material_override = _siren_mat_l if side < 0 else _siren_mat_r
			lamp.visibility_range_end = 150.0
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_body_visual.add_child(lamp)


static func _create_siren_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.20
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.20
	return m


func _exit_tree() -> void:
	trunk = null


func _build_chassis() -> void:
	_body_visual = Node3D.new()
	_body_visual.name = "Body"
	add_child(_body_visual)
	# Echtes Modell, wenn vorhanden. `_modell_instanz()` gibt null zurueck,
	# wenn die GLB fehlt (Thin-Repo) — dann bleibt der prozedurale Weg als
	# Rueckfall, damit das Spiel auch ohne Assets startet.
	var modell: Node3D = _modell_instanz()
	if modell != null:
		AssetStyleHarmonizer.harmonize_tree(modell, float(GraphicsSettings.current().get("style_strength", 0.75)))
		for mi: MeshInstance3D in modell.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name).to_lower().contains("wheel"):
				mi.visibility_range_end = 150.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mi.visibility_range_end = 240.0
		_body_visual.add_child(modell)
		_rad_knoten = _rad_knoten_sammeln(modell)
	else:
		var body_mesh := MeshInstance3D.new()
		body_mesh.mesh = _body_mesh()
		body_mesh.material_override = _skin_material()
		body_mesh.visibility_range_end = 240.0
		_body_visual.add_child(body_mesh)
		var cabin := MeshInstance3D.new()
		cabin.mesh = _glass_mesh()
		cabin.material_override = _glass_material()
		cabin.visibility_range_end = 190.0
		cabin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body_visual.add_child(cabin)
		_build_skin_decals()
	_build_driver_door_pivot()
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
	if pfad.begins_with("res://assets/vehicles/racing/"):
		var tex: Texture2D = load("res://assets/vehicles/racing/colormap.png") as Texture2D
		if tex != null:
			for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				if mi.mesh == null:
					continue
				for s in mi.mesh.get_surface_count():
					var mat: Material = mi.get_active_material(s)
					if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture == null:
						var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						dup.albedo_texture = tex
						if dup.normal_texture == null:
							dup.normal_enabled = true
							dup.normal_texture = ProceduralTextures.panel_normal(64)
							dup.normal_scale = 0.22
						mi.set_surface_override_material(s, dup)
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
	# Radachse im GLB liegt auf X; 90 Grad um Z dreht die Scheibe in (X, Z),
	# passend zu `_build_wheels()` (`wheel.rotation.z = PI * 0.5`).
	var wheel_scale: Vector3 = Vector3.ONE * (WHEEL_RADIUS / 0.34)
	_wheel_cache = SharedMaterials.load_glb_array_mesh(
		GENERATED_SEDAN_GLB, "Wheel_FL", wheel_scale, true, true, true,
		Basis(Vector3.FORWARD, PI * 0.5))
	return _wheel_cache


## Karosserie aus dem modularen Blender-Sedan-GLB (`Body`-Submesh), auf
## `chassis_size` skaliert, sodass Kollision und Fahrverhalten unveraendert bleiben.
func _body_mesh() -> ArrayMesh:
	var scale_v := Vector3(chassis_size.x / 1.85, 1.0, chassis_size.z / 4.35)
	return SharedMaterials.load_glb_array_mesh(
		GENERATED_SEDAN_GLB, "Body", scale_v, false, true, true)


## Fahrgastzellen-Verglasung aus dem Blender-Sedan-GLB (`Glass`-Submesh).
func _glass_mesh() -> ArrayMesh:
	var scale_v := Vector3(chassis_size.x / 1.85, 1.0, chassis_size.z / 4.35)
	return SharedMaterials.load_glb_array_mesh(
		GENERATED_SEDAN_GLB, "Glass", scale_v, false, true, true)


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
		decal.material_override = _decal_material(tex)
		# Normale zeigt nach +-X, Textur laeuft entlang Z (Fahrzeuglaengsachse).
		decal.position = Vector3(seite * (chassis_size.x * 0.5 + 0.012), 0.10, 0)
		decal.rotation = Vector3(0.0, seite * PI * 0.5, 0.0)
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(decal)
	if skin == &"taxi":
		# Taxischild auf dem Dach aus Blender-GLB.
		var kuppel := MeshInstance3D.new()
		kuppel.name = "TaxiSchild"
		kuppel.mesh = SharedMaterials.load_glb_array_mesh(
			GENERATED_TAXI_SIGN_GLB, "", Vector3.ONE, false, true, true)
		kuppel.position = Vector3(0, chassis_size.y * 0.72 + 0.40, -0.18)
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
		wheel.visibility_range_end = 150.0
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _rad_knoten.is_empty():
			wheel.visible = false
		add_child(wheel)
		_fallback_wheels.append(wheel)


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
	_skid_cooldown = maxf(_skid_cooldown - delta, 0.0)
	if kinematic_mode:
		_tick_kinematic(delta)
		_tick_raeder_kinematic(delta)
		var k_accel: float = (_kinematic_speed - _prev_kinematic_speed) / maxf(delta, 0.001)
		_prev_kinematic_speed = _kinematic_speed
		_tick_body_dynamics(delta, _kinematic_speed, _kinematic_steer, k_accel)
		if _taillight_mat != null:
			var yielding: bool = _siren_yield_timer > 0.0 or _kinematic_speed < _route_speed * 0.65
			_taillight_mat.emission_energy_multiplier = 2.6 if yielding else 0.45
		return
	_tick_suspension(delta)
	_tick_drive(delta)
	current_speed_kmh = linear_velocity.length() * 3.6
	var fwd_v: float = linear_velocity.dot(-global_transform.basis.z.normalized())
	var dyn_accel: float = (fwd_v - _prev_dyn_speed) / maxf(delta, 0.001)
	_prev_dyn_speed = fwd_v
	_tick_raeder(delta)
	_tick_body_dynamics(delta, fwd_v, _steer, dyn_accel)
	if damage_system != null:
		damage_system.tick(delta, wheels_grounded, current_speed_kmh, _rad_knoten)
	if interior != null:
		interior.tick(delta, _steer, _throttle, _brake, current_speed_kmh, top_speed_kmh)
	if driver != null and _handbrake and current_speed_kmh > 22.0 and _skid_cooldown <= 0.0:
		_skid_cooldown = 0.45
		AudioDirector.play_at(&"car_skid", global_position, clampf(current_speed_kmh / 90.0, 0.25, 0.72), randf_range(0.92, 1.08))
	if siren_on and _siren_light != null and is_instance_valid(_siren_light):
		_siren_timer += delta
		var blue_phase: bool = fmod(_siren_timer, 0.5) < 0.25
		_siren_light.light_color = Color(0.18, 0.45, 1.0) if blue_phase else Color(1.0, 0.20, 0.18)
		_siren_light.light_energy = 4.2
		if _siren_mat_l != null:
			_siren_mat_l.emission_energy_multiplier = 3.8 if blue_phase else 0.25
		if _siren_mat_r != null:
			_siren_mat_r.emission_energy_multiplier = 0.25 if blue_phase else 3.8
		if fmod(_siren_timer, 1.1) < delta:
			AudioDirector.play_at(&"siren", global_position, 0.45, 1.0 if blue_phase else 0.94)
	if _alarm_timer > 0.0:
		_alarm_timer = maxf(_alarm_timer - delta, 0.0)
		if fmod(_alarm_timer, 0.75) < delta:
			AudioDirector.play_at(&"car_horn", global_position, 0.36, 1.12)
	if _taillight_mat != null:
		var braking: bool = _brake > 0.1 or _handbrake or _throttle < -0.05
		var alarm_flash: bool = _alarm_timer > 0.0 and fmod(_alarm_timer, 0.4) < 0.2
		_taillight_mat.emission_energy_multiplier = 3.2 if (braking or alarm_flash) else (0.9 if headlights_on else 0.25)


static var _door_panel_mesh: BoxMesh = null
static var _door_handle_mesh: BoxMesh = null


func _build_driver_door_pivot() -> void:
	if skin == &"motorcycle" or _body_visual == null:
		return
	var pivot := Node3D.new()
	pivot.name = "DriverDoorPivot"
	pivot.position = Vector3(-chassis_size.x * 0.47, 0.12, -0.44)
	_body_visual.add_child(pivot)
	_driver_door_pivot = pivot
	if _door_panel_mesh == null:
		_door_panel_mesh = BoxMesh.new()
		_door_panel_mesh.size = Vector3(0.05, 0.40, 0.86)
	if _door_handle_mesh == null:
		_door_handle_mesh = BoxMesh.new()
		_door_handle_mesh.size = Vector3(0.03, 0.04, 0.14)
	var panel := MeshInstance3D.new()
	panel.name = "DoorLeaf"
	panel.mesh = _door_panel_mesh
	panel.position = Vector3(0.0, 0.0, 0.43)
	panel.material_override = _skin_material()
	panel.visibility_range_end = 95.0
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(panel)
	var handle := MeshInstance3D.new()
	handle.name = "DoorHandle"
	handle.mesh = _door_handle_mesh
	handle.position = Vector3(-0.03, 0.09, 0.72)
	handle.material_override = SharedMaterials.get_material("mat_metal_props")
	handle.visibility_range_end = 65.0
	handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(handle)


func animate_door_swing(entering: bool) -> void:
	if _driver_door_pivot == null or not is_instance_valid(_driver_door_pivot) or not is_inside_tree():
		return
	if _door_tween != null and _door_tween.is_running():
		_door_tween.kill()
	_door_tween = create_tween()
	var open_angle: float = -0.98 if entering else -0.88
	_door_tween.tween_property(_driver_door_pivot, "rotation:y", open_angle, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_door_tween.tween_interval(0.16)
	_door_tween.tween_property(_driver_door_pivot, "rotation:y", 0.0, 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Raeder mitdrehen und vorn einlenken.
func _tick_raeder(delta: float) -> void:
	var fwd: Vector3 = global_transform.basis.z.normalized()
	var v: float = linear_velocity.dot(fwd)
	_apply_wheel_spin(-v, _steer, delta)


func _tick_raeder_kinematic(delta: float) -> void:
	_apply_wheel_spin(_kinematic_speed, _kinematic_steer, delta)


func _apply_wheel_spin(forward_speed: float, steer_norm: float, delta: float) -> void:
	var dreh: float = forward_speed / WHEEL_RADIUS * delta
	var target_steer_rad: float = clampf(steer_norm, -1.0, 1.0) * deg_to_rad(max_steer_deg)
	var k: float = clampf(delta * 14.0, 0.0, 1.0)
	for rad: Node3D in _rad_knoten:
		if not is_instance_valid(rad):
			continue
		var n_low: String = String(rad.name).to_lower()
		var ist_vorn: bool = n_low.contains("front") or n_low.contains("_fl") or n_low.contains("_fr")
		rad.rotation.x += dreh
		if ist_vorn:
			rad.rotation.y = lerpf(rad.rotation.y, target_steer_rad, k)
	if _rad_knoten.is_empty():
		for wi: int in _fallback_wheels.size():
			var fw: MeshInstance3D = _fallback_wheels[wi]
			if not is_instance_valid(fw):
				continue
			fw.rotation.x += dreh
			if wi < 2:
				fw.rotation.y = lerpf(fw.rotation.y, target_steer_rad, k)


func _tick_body_dynamics(delta: float, forward_speed: float, steer_norm: float, accel_mps2: float) -> void:
	if _body_visual == null or not is_instance_valid(_body_visual):
		return
	var target_pitch: float = clampf(-accel_mps2 * 0.0045, -0.055, 0.055)
	if not kinematic_mode:
		if _brake > 0.1 or _handbrake:
			target_pitch = maxf(target_pitch, 0.042 * clampf(absf(forward_speed) / 8.0, 0.0, 1.0))
		elif absf(_throttle) > 0.15:
			target_pitch -= _throttle * 0.025
	var spd_factor: float = clampf(absf(forward_speed) / 14.0, 0.0, 1.0)
	var target_roll: float = clampf(steer_norm * spd_factor * 0.075, -0.085, 0.085)
	var damp_k: float = 1.0 - pow(0.5, maxf(delta, 0.0) / 0.10)
	_body_pitch = lerpf(_body_pitch, target_pitch, damp_k)
	_body_roll = lerpf(_body_roll, target_roll, damp_k)
	_body_visual.rotation.x = _body_pitch
	_body_visual.rotation.z = _body_roll


func _tick_suspension(delta: float) -> void:
	var up: Vector3 = global_transform.basis.y.normalized()
	for i in _rays.size():
		var ray: RayCast3D = _rays[i]
		ray.force_raycast_update()
		var grounded: bool = ray.is_colliding()
		wheels_grounded[i] = grounded
		if not grounded:
			continue
		var eff_rest: float = rest_length + (damage_system.wheel_rest_offset(i) if damage_system != null else 0.0)
		var hit_dist: float = ray.global_position.distance_to(ray.get_collision_point())
		var compression: float = clampf((eff_rest + WHEEL_RADIUS - hit_dist) / maxf(eff_rest, 0.14), 0.0, 1.5)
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
	var weather_grip: float = 1.0
	if driver != null and is_inside_tree():
		var wn: Node = get_tree().get_first_node_in_group(&"weather_system")
		if wn != null and wn.has_method("grip_multiplier"):
			weather_grip = float(wn.call("grip_multiplier"))
	var drive_mult: float = damage_system.drive_force_multiplier() if damage_system != null else 1.0
	var spd_mult: float = damage_system.top_speed_multiplier() if damage_system != null else 1.0
	var pull_steer: float = damage_system.steer_pull_offset() if damage_system != null else 0.0
	for i in _rays.size():
		if not wheels_grounded[i]:
			continue
		var contact_point: Vector3 = _rays[i].get_collision_point()
		var offset: Vector3 = contact_point - global_position
		var point_vel: Vector3 = linear_velocity + angular_velocity.cross(offset)
		var forward_speed: float = point_vel.dot(forward)
		# Antrieb (Hinterachse 2,3 + Allrad bei starkem Gas)
		if i >= 2 or _throttle > 0.8:
			var drive: float = _throttle * engine_force * lerpf(0.85, 1.0, weather_grip) * drive_mult
			if forward_speed * signf(_throttle) < (top_speed_kmh * spd_mult) / 3.6:
				apply_force(forward * drive, offset)
		# Bremsen
		if _brake > 0.01 or _handbrake:
			var brake: float = -forward_speed * (brake_force if _handbrake else brake_force * _brake) * weather_grip
			apply_force(forward * clampf(brake, -brake_force, brake_force), offset)
		# Seitenfuehrung (Reibung quer — sinkt bei Regen/Schnee & Reifenplatzer)
		var lateral: Vector3 = right * point_vel.dot(right)
		var tire_grip: float = damage_system.lateral_grip_multiplier(i) if damage_system != null else 1.0
		var grip: float = (1.6 if i < 2 else 2.4) * weather_grip * tire_grip
		apply_force(-lateral * mass * grip * 0.1, offset)
		# Lenkkraft an Vorderraedern (inkl. Ziehen bei plattem Vorderreifen)
		if i < 2:
			var eff_steer: float = clampf(_steer + pull_steer * clampf(absf(forward_speed) / 8.0, 0.0, 1.0), -1.25, 1.25)
			var steer: float = eff_steer * deg_to_rad(max_steer_deg)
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
	AudioDirector.play_at(&"car_crash" if speed >= 11.0 else &"concrete",
		global_position, clampf(speed / 22.0, 0.3, 1.0), randf_range(0.86, 1.08))
	if not kinematic_mode and speed >= 13.0:
		take_vehicle_damage((speed - 11.0) * 2.4)
		if interior != null and speed >= 15.0:
			interior.call_deferred(&"shatter_windshield", speed)
		if damage_system != null:
			damage_system.call_deferred(&"check_crash_tire_damage", speed)
	if other is VehicleController and (other as VehicleController).kinematic_mode:
		(other as VehicleController).call_deferred(&"wake_from_impact", linear_velocity * 0.65)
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
	# Bei Diebstahl: KI-Verkehr -> volle Physik + Fahrer rauswerfen.
	var was_traffic: bool = kinematic_mode or has_npc_driver
	if kinematic_mode:
		set_kinematic_traffic(false)
	_crash_lock = maxf(_crash_lock, 0.55)
	if has_npc_driver:
		has_npc_driver = false
		_alarm_timer = 4.2 if skin in [&"civilian", &"van", &"suv", &"sports"] else 0.0
		if damage_system != null:
			damage_system.call_deferred(&"spawn_carjacked_driver", skin, player)
	if was_traffic and is_inside_tree():
		var tm: Node = get_tree().get_first_node_in_group(&"traffic_manager")
		if tm != null and tm.has_method("on_vehicle_stolen"):
			tm.call_deferred(&"on_vehicle_stolen", self)
	if skin == &"civilian" or skin == &"taxi" or skin == &"police":
		GameState.escalate_wanted(2 if skin != &"police" else 3)
	if not _stolen_counted and player != null and player.is_in_group(&"player"):
		_stolen_counted = true
		GameState.record_stat("vehicles_stolen", 1)
	if GameState.night_factor() >= 0.42 and not headlights_on:
		toggle_headlights(true)
	AudioDirector.play_at(&"car_door_close", global_position, 0.65, randf_range(0.94, 1.05))
	AudioDirector.play_at(&"car_engine_start", global_position, 0.55, randf_range(0.95, 1.05))
	driver_entered.emit(player)
	return true


func wake_from_impact(impulse_vel: Vector3 = Vector3.ZERO) -> void:
	if kinematic_mode:
		set_kinematic_traffic(false)
	if impulse_vel.length_squared() > 0.05:
		apply_central_impulse(impulse_vel * mass * 0.55)
		apply_torque_impulse(Vector3(0.0, randf_range(-1.8, 1.8), 0.0) * mass)
	if has_npc_driver:
		_alarm_timer = 3.6
		_swear_panic_timer = 2.8


func apply_hit(info: Dictionary) -> void:
	var dmg: float = float(info.get("damage", 10.0))
	var hit_dir: Vector3 = info.get("direction", Vector3.ZERO) as Vector3
	if kinematic_mode:
		call_deferred(&"wake_from_impact", hit_dir * 4.5)
	take_vehicle_damage(dmg * 0.45)


func exit_driver() -> Vector3:
	var p: Node3D = driver
	driver = null
	set_inputs(0, 0, 0, true)
	if _radio_player != null and is_instance_valid(_radio_player) and _radio_player.playing:
		_radio_player.stop()
	if siren_on:
		siren_on = false
		if _siren_light != null and is_instance_valid(_siren_light):
			_siren_light.light_energy = 0.0
		if _siren_mat_l != null:
			_siren_mat_l.emission_energy_multiplier = 0.20
		if _siren_mat_r != null:
			_siren_mat_r.emission_energy_multiplier = 0.20
	AudioDirector.play_at(&"car_door_open", global_position, 0.62, randf_range(0.94, 1.06))
	driver_exited.emit(p)
	var exit_pos: Vector3 = global_position + global_transform.basis.x * (chassis_size.x * 0.5 + 0.6)
	return exit_pos


func toggle_headlights(force_state: Variant = null) -> bool:
	headlights_on = bool(force_state) if force_state is bool else not headlights_on
	if headlights_on and _headlights.is_empty():
		var z_front: float = -chassis_size.z * 0.48
		for sx: float in [-0.58, 0.58]:
			var sp := SpotLight3D.new()
			sp.position = Vector3(sx, 0.14, z_front)
			sp.spot_range = 34.0
			sp.spot_angle = 36.0
			sp.light_energy = 3.2
			sp.light_color = Color(1.0, 0.95, 0.82)
			sp.shadow_enabled = false
			add_child(sp)
			_headlights.append(sp)
	for sp: SpotLight3D in _headlights:
		if is_instance_valid(sp):
			sp.visible = headlights_on
	AudioDirector.play_ui(&"ui_click", 0.30)
	return headlights_on


func honk() -> void:
	if skin == &"police" or skin == &"firetruck":
		siren_on = not siren_on
		if siren_on and _siren_light == null:
			_siren_light = OmniLight3D.new()
			_siren_light.position = Vector3(0.0, 0.85, 0.0)
			_siren_light.omni_range = 12.0
			_siren_light.shadow_enabled = false
			add_child(_siren_light)
		if _siren_light != null and is_instance_valid(_siren_light):
			_siren_light.visible = siren_on
			_siren_light.light_energy = 4.0 if siren_on else 0.0
		if _siren_mat_l != null:
			_siren_mat_l.emission_energy_multiplier = 3.8 if siren_on else 0.20
		if _siren_mat_r != null:
			_siren_mat_r.emission_energy_multiplier = 0.25 if siren_on else 0.20
		if siren_on:
			AudioDirector.play_at(&"siren", global_position, 0.65, 1.0)
	else:
		AudioDirector.play_at(&"car_horn", global_position, 0.72, randf_range(0.97, 1.03))


func _ensure_radio_player() -> void:
	if _radio_player == null:
		_radio_player = AudioStreamPlayer.new()
		_radio_player.bus = AudioDirector.RADIO_BUS
		_radio_player.volume_db = linear_to_db(0.36)
		_radio_player.finished.connect(_on_radio_track_finished)
		add_child(_radio_player)


func _on_radio_track_finished() -> void:
	if radio_station == 4 and driver != null and AudioDirector.radio != null:
		var next_stream: AudioStream = AudioDirector.radio.next_mp3()
		if next_stream != null and _radio_player != null:
			_radio_player.stream = next_stream
			_radio_player.play()


func cycle_radio() -> String:
	radio_station = (radio_station + 1) % RADIO_STATIONS.size()
	_ensure_radio_player()
	if radio_station == 0:
		_radio_player.stop()
	else:
		var stream: AudioStream = AudioDirector.radio.stream_for_station(radio_station) \
			if AudioDirector.radio != null else null
		if stream == null and radio_station == 2:
			stream = AudioDirector.get_stream(&"radio_techno")
		_radio_player.stream = stream
		if _radio_player.stream != null:
			_radio_player.play()
	AudioDirector.play_ui(&"ui_click", 0.32)
	return radio_name()


func next_radio_track() -> String:
	if radio_station == 4 and AudioDirector.radio != null:
		_ensure_radio_player()
		_radio_player.stream = AudioDirector.radio.next_mp3()
		if _radio_player.stream != null:
			_radio_player.play()
		AudioDirector.play_ui(&"ui_click", 0.30)
	return radio_name()


func radio_name() -> String:
	if radio_station == 4 and AudioDirector.radio != null:
		return AudioDirector.radio.station_display_name(radio_station)
	return RADIO_STATIONS[clampi(radio_station, 0, RADIO_STATIONS.size() - 1)]


func radio_station_title() -> String:
	return RADIO_STATIONS[clampi(radio_station, 0, RADIO_STATIONS.size() - 1)]


func take_vehicle_damage(amount: float) -> void:
	if _is_wrecked or amount <= 0.0:
		return
	vehicle_health = maxf(0.0, vehicle_health - amount)
	if vehicle_health < 35.0 and _smoke_particles == null:
		_smoke_particles = CPUParticles3D.new()
		_smoke_particles.name = "DamageSmoke"
		_smoke_particles.position = Vector3(0.0, 0.35, -chassis_size.z * 0.32)
		_smoke_particles.amount = 14
		_smoke_particles.lifetime = 1.1
		_smoke_particles.gravity = Vector3(0.0, 2.2, 0.0)
		_smoke_particles.initial_velocity_min = 0.6
		_smoke_particles.initial_velocity_max = 1.6
		var quad := QuadMesh.new()
		quad.size = Vector2(0.45, 0.45)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.16, 0.16, 0.18, 0.65)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		quad.material = mat
		_smoke_particles.mesh = quad
		_smoke_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_smoke_particles)
	if _smoke_particles != null and is_instance_valid(_smoke_particles):
		_smoke_particles.emitting = vehicle_health < 35.0
	if vehicle_health <= 0.0:
		_is_wrecked = true
		if driver != null and driver.has_method("exit_vehicle"):
			driver.call("exit_vehicle")
		AudioDirector.play_at(&"explosion", global_position, 0.95, 0.92)
		GorePool.spawn_decal(global_position + Vector3(0.0, 0.2, 0.0), Vector3.UP, 2.6, Color(0.12, 0.10, 0.10))
		wrecked.emit()


func repair_vehicle() -> bool:
	var has_damage: bool = vehicle_health < 99.9 or _is_wrecked
	if damage_system != null and damage_system.blown_count() > 0:
		has_damage = true
	if interior != null:
		for gp: DestructibleGlassPane in interior.get_glass_panes():
			if is_instance_valid(gp) and (gp.is_broken() or gp.is_cracked()):
				has_damage = true
				break
	if not has_damage:
		return false
	vehicle_health = 100.0
	_is_wrecked = false
	if _smoke_particles != null and is_instance_valid(_smoke_particles):
		_smoke_particles.emitting = false
	if damage_system != null:
		damage_system.repair_all()
	if interior != null:
		interior.repair_all_glass()
	AudioDirector.play_at(&"car_repair", global_position, 0.78, randf_range(0.95, 1.06))
	return true


func set_interior_view(enabled: bool) -> void:
	if interior != null:
		interior.set_interior_view(enabled)


func get_driver_head_local_pos() -> Vector3:
	if interior != null:
		return interior.driver_head_local
	return Vector3(-0.34, 0.74, 0.08)


func damage_tire(wheel_idx: int, amount: float = 35.0, hit_pos: Vector3 = Vector3.ZERO,
		hit_dir: Vector3 = Vector3.ZERO) -> bool:
	if damage_system != null:
		return damage_system.damage_tire(wheel_idx, amount, hit_pos, hit_dir)
	return false


func get_blown_tire_count() -> int:
	return damage_system.blown_count() if damage_system != null else 0


func ensure_trunk() -> VehicleTrunk:
	if trunk == null:
		trunk = VehicleTrunk.new()
		if trunk_id.is_empty():
			trunk_id = "%s_%d" % [String(skin), abs(name.hash()) % 100000]
		trunk.setup(self, trunk_id, skin)
	return trunk


func get_trunk_position() -> Vector3:
	return global_position + global_transform.basis.z.normalized() * (chassis_size.z * 0.48)


func get_interact_prompt() -> String:
	var t: VehicleTrunk = ensure_trunk()
	return "[E] Kofferraum (%d Items / %d Waffen)  |  [F] Einsteigen" % [
		t.item_count(), t.trunk_weapons.size()]


func on_interact(player: Node3D) -> void:
	ensure_trunk()
	trunk_open_requested.emit(self)
	var tree: SceneTree = get_tree()
	if tree != null:
		for hud_node: Node in tree.get_nodes_in_group(&"game_hud"):
			if hud_node.has_method("open_vehicle_trunk"):
				hud_node.call("open_vehicle_trunk", self)
				return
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
		# Layer 5 behalten, damit Diebstahl ([F]), Schuesse & Spieler-Crash
		# kinematische Verkehrsautos treffen und aufwecken; Mask 0 gegen Reibung.
		collision_layer = 1 << 4
		collision_mask = 0
	else:
		freeze = false
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		_crash_lock = maxf(_crash_lock, 0.55)
		collision_layer = 1 << 4
		collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	mode_changed.emit(enabled)


func set_route(points: PackedVector3Array, speed: float = 9.0) -> void:
	_route = points
	_route_index = 0
	_route_speed = speed


func _tick_kinematic(delta: float) -> void:
	if _swear_panic_timer > 0.0:
		_swear_panic_timer = maxf(_swear_panic_timer - delta, 0.0)
	if _siren_yield_timer > 0.0:
		_siren_yield_timer = maxf(_siren_yield_timer - delta, 0.0)
	_siren_check_accum += delta
	if _siren_check_accum >= 0.25 and is_inside_tree():
		_siren_check_accum = 0.0
		var p: Node = get_tree().get_first_node_in_group(&"player")
		var cv: Variant = p.get("current_vehicle") if p != null else null
		if cv is VehicleController and (cv as VehicleController).siren_on:
			if (cv as VehicleController).global_position.distance_squared_to(global_position) < 676.0:
				_siren_yield_timer = 0.85
	if _route.is_empty():
		_kinematic_speed = 0.0
		_kinematic_steer = 0.0
		return
	var target: Vector3 = _route[_route_index]
	var to_target: Vector3 = target - global_position
	to_target.y = 0.0
	if to_target.length() < 2.5:
		_route_index = (_route_index + 1) % _route.size()
		return
	var dir: Vector3 = to_target.normalized()
	var spd: float = _route_speed * (1.75 if _swear_panic_timer > 0.0 else (0.32 if _siren_yield_timer > 0.0 else 1.0))
	var pull: Vector3 = global_transform.basis.x * (1.25 * delta) if _siren_yield_timer > 0.0 else Vector3.ZERO
	var next_pos: Vector3 = global_position + dir * spd * delta + pull
	next_pos.y = WorldBuilder.ground_height(next_pos.x, next_pos.z) + chassis_size.y * 0.5 + rest_length
	global_position = next_pos
	var target_basis: Basis = Basis.looking_at(dir, Vector3.UP)
	# Lenkwinkel fuer Vorderrad-Drehung und Kurven-Wanken aus Richtungsabweichung ableiten
	var lat_err: float = (-global_transform.basis.x).dot(dir)
	_kinematic_steer = clampf(lat_err * 2.4, -1.0, 1.0)
	_kinematic_speed = spd
	global_transform.basis = global_transform.basis.slerp(target_basis, clampf(delta * 3.0, 0.0, 1.0))
	current_speed_kmh = spd * 3.6


func react_to_player_swear(style_id: String, swearer: Node3D = null) -> String:
	if _is_wrecked or driver != null:
		return "ignored"
	if skin == &"police":
		if not siren_on:
			honk()
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("escalate_wanted") and (style_id == "cop_bait" or style_id == "aggro_curse"):
			gs.call("escalate_wanted", 1)
		return "police_siren"
	honk()
	var seed_val: int = get_instance_id() + int(float(Time.get_ticks_msec()) / 97.0)
	var utt: Dictionary = SimlishVoice.generate_utterance(seed_val, "driver_rage")
	var gs_u: Node = get_node_or_null("/root/GameState")
	if gs_u != null and gs_u.has_method("emit_subtitle"):
		gs_u.call("emit_subtitle", "Autofahrer", String(utt.get("translation", "")),
			"angry", 2.1, global_position)
	AudioDirector.play_simlish_at("driver_rage", global_position, seed_val, 0.62)
	if style_id in ["panic_yell", "aggro_curse", "middle_finger"]:
		_swear_panic_timer = 3.2
		if not kinematic_mode and swearer != null:
			var push: Vector3 = (global_position - swearer.global_position)
			push.y = 0.0
			if push.length_squared() > 0.01:
				apply_central_impulse(push.normalized() * mass * 2.4)
		return "driver_panic"
	return "driver_honk"


func get_skin() -> StringName:
	return skin


func has_driver() -> bool:
	return driver != null
