class_name PlayerController
extends CharacterBody3D
## GTA-artiger Third-Person-Charakter mit HL2-Physikinteraktion.
##
## Low-End-Annahmen:
##  * CharacterBody3D (kein RigidBody) -> Jolt muss weniger Loesen rechnen.
##  * Kamera = SpringArm3D mit Shape-Cast, kein separater Physics-Prozess.
##  * Alle Interaktionen laufen ueber ein einziges RayCast3D-Setup.

signal entered_vehicle(vehicle: Node3D)
signal died
signal exited_vehicle(vehicle: Node3D)
signal interacted(target: Object)

@export var walk_speed: float = 4.4
@export var run_speed: float = 7.6
@export var sprint_speed: float = 11.2
@export var air_control: float = 0.32
@export var jump_velocity: float = 5.4
@export var mouse_sensitivity: float = 0.0022
@export var max_health: float = 100.0

var health: float = 100.0
var camera_pivot: Node3D = null
var camera: Camera3D = null
var spring_arm: SpringArm3D = null
var carry: GravityCarryComponent = null
var weapon_holder: Node3D = null
## Werkbank-Referenz: liefert die montierten Aufsaetze fuer das Sichtmodell.
## Wird von `main.gd` gesetzt; `null` ist erlaubt (dann ohne Aufsaetze).
var workbench: Workbench = null
## Position des Sichtmodells vor der Kamera (rechts unten im Bild).
const VIEW_MODEL_OFFSET := Vector3(0.22, -0.20, -0.42)
var current_vehicle: Node3D = null
## Das U-Bahn-System (`TransitRide`), gesetzt von `main.gd`. Ohne diese Referenz
## konnte der Spieler nicht einsteigen — das Netz war reine Kulisse.
var transit_ride: Node3D = null
## Ego-Ansicht (Taste V). Standard ist die dritte Person; der Umschalter ist
## rein optional und aendert NUR das Kamera-Rig, nicht die Blickachsen.
var first_person: bool = false

## Wie angeheitert der Spieler ist (0 = nuechtern, 1 = Vollrausch). Steigt mit
## jedem Getraenke-Kauf an der Theke und baut sich ab. Bewusst KEIN
## Promille-System mit Gesundheitsfolgen: das Projekt hat keins, und ein
## erfundener Wert waere eine Mechanik, die niemand pruefen kann.
## Wirkung (alle drei sichtbar, alle drei umkehrbar):
##   * der Sichtschwenk bekommt eine leichte Wellenbewegung (Kamera-Roll),
##   * die Maus reagiert traeger,
##   * die Kapsel laeuft etwas langsamer.
var buzz: float = 0.0
## Abbau je Sekunde. 0,25 pro Drink, 0,02/s -> ein Drink haelt ~12 s.
const BUZZ_DECAY: float = 0.02
const BUZZ_PER_DRINK: float = 0.25

var _base_sensitivity: float = 0.0
var _buzz_phase: float = 0.0

## Kamera-Abstand in der dritten Person (negativ = vor dem Pivot, siehe
## `_build_camera`). In der Ego-Ansicht sitzt die Kamera im Kopf: 0.0.
const THIRD_PERSON_SPRING: float = -3.4
const FIRST_PERSON_SPRING: float = 0.0
## Radius der Charakterkapsel. In der Ego-Ansicht muss die Near-Plane INNERHALB
## der Kapsel liegen, sonst sieht man beim Anlehnen an eine Wand durch sie
## hindurch (0,05 m < 0,36 m).
const FIRST_PERSON_NEAR: float = 0.05
const THIRD_PERSON_NEAR: float = 0.05
## Trageabstand der dritten Person (vorher fest in GravityCarryComponent).
const THIRD_PERSON_CARRY_DISTANCE: float = 2.6
## Trageabstand in der Ego-Ansicht: naeher, sonst schwebt das Objekt dort, wo
## in der dritten Person die Kamera war.
const FIRST_PERSON_CARRY_DISTANCE: float = 1.3

var _pitch: float = 0.0
var _gravity: float = 24.0
var _weapon_cooldown: float = 0.0
var _shoot_ray: RayCast3D = null
var _interact_ray: RayCast3D = null
var _hud: Node = null
var _body_mesh: MeshInstance3D = null
## Knoten mit dem echten Charaktermodell (Scitizia, CC0).
var _modell_root: Node3D = null
var _spieler_modell = null
var _muzzle_light: OmniLight3D = null
var _muzzle_mesh: MeshInstance3D = null
var _muzzle_timer: float = 0.0
var _spark_particles: CPUParticles3D = null
## Postal-2-Mechanik "Pinkeln" (Taste Q). Optional: ohne das System laeuft das
## Spiel unveraendert weiter, `urination` bleibt dann null.
var urination: UrinationSystem = null
## Postal-2-Mechanik "brennbare Benzinspur" (Tasten G/H). Optional.
var fire_system: FireSystem = null
## Postal-2-Mechanik "Skateboard" (Taste B besteigen, X anhaengen/lösen).
var skateboard: SkateboardSystem = null
## Kanister-Vorrat: ohne Kanister legt man keine Spur. Wird durch Aufheben
## eines Benzinkanisters in der Welt aufgefuellt (E auf den Kanister).
var fuel_canisters: int = 0
var _fuel_was_laying: bool = false
## Merkt sich, ob die Anhaengen-Taste gedrueckt war (siehe Skateboard-Zweig).
var _skate_tow_was_pressed: bool = false


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 1 << 2     # Layer 3 Charakterkapseln
	# Kollidiert NICHT mit Ragdoll-Knochen (Layer 4).
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	_build_body()
	_build_camera()
	_build_rays()
	_build_urination()
	_build_fire_system()
	_build_skateboard()
	health = max_health
	# Sichtmodell beim Waffenwechsel neu bauen — sonst zeigte die Hand nach
	# dem Wechsel weiter die alte Waffe (vorher gab es gar kein Modell, nur
	# das HUD-Label). `refresh_view_model()` ist idempotent und raeumt die
	# Kinder selbst auf.
	GameState.weapon_changed.connect(_on_weapon_changed_view_model)
	refresh_view_model()


func _on_weapon_changed_view_model(_index: int, _weapon: Dictionary) -> void:
	refresh_view_model()


func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
	add_child(shape)
	# Echtes Charaktermodell (Scitizia, CC0) statt einer Kapsel. Die Kollision
	# bleibt die Kapsel — sie ist das, was die Steuerung fuehlt; das Modell ist
	# reine Anzeige und haengt an einem eigenen Knoten, damit
	# `refresh_view_model()` (Waffe in der Hand) unveraendert funktioniert.
	_modell_root = Node3D.new()
	_modell_root.name = "Figur"
	_modell_root.rotation.y = PI
	add_child(_modell_root)
	var cm: GDScript = load("res://scripts/actors/character_model.gd")
	var figur: String = ""
	if cm != null:
		figur = String(cm.call("figur_fuer_seed", 7))
	var geladen: bool = false
	if cm != null and not figur.is_empty():
		_spieler_modell = cm.call("instance", _modell_root, figur, null)
		geladen = _spieler_modell != null and _spieler_modell.ist_bereit()
	# Kein Modell im Repo (Thin-Repo): Kapsel als sichtbarer Rueckfall.
	if not geladen:
		var mesh := MeshInstance3D.new()
		_body_mesh = mesh
		var cap := CapsuleMesh.new()
		cap.radius = 0.36
		cap.height = 1.8
		mesh.mesh = cap
		mesh.position = Vector3(0, 0.9, 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.22, 0.24, 0.30)
		mat.roughness = 0.7
		mesh.material_override = mat
		add_child(mesh)


func _build_camera() -> void:
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	camera_pivot.position = Vector3(0, 1.55, 0)
	add_child(camera_pivot)
	spring_arm = SpringArm3D.new()
	spring_arm.name = "SpringArm"
	# NEGATIVE Laenge: der SpringArm zieht die Kamera dann in Blickrichtung
	# VOR den Pivot statt dahinter. Godot zieht bei positiver Laenge entlang
	# -Z, die Kamera schaut aber in +Z — bei +3,4 sass sie hinter dem Spieler
	# und jeder Ray startete HINTER ihm. Gemessen: der Greif-Ray begann bei
	# z = 29,4 (Spieler bei 26) und traf auf dem Weg nach vorn zuerst den
	# eigenen Koerper. Bei -3,4 sitzt die Kamera auf Schritthoehe vor der
	# Brust, das Zielkreuz entspricht dem Strahl und es gibt keine
	# Selbsttreffer mehr (Kamera-Pivot ist der Kopf, nicht die Kapsel).
	spring_arm.spring_length = -3.4
	spring_arm.margin = 0.25
	spring_arm.collision_mask = (1 << 0) | (1 << 1) | (1 << 5)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.28
	spring_arm.shape = sphere
	# Ohne diese Ausnahme kollidiert der SpringArm mit der EIGENEN Kapsel und
	# zieht die Kamera auf 0 m zurueck — sie sass damit direkt im Kopf des
	# Spielers (gemessen: Kamera = Pivot = (0, 1.55, 0), statt 3,4 m dahinter).
	# Folge: die dritte Person existierte nicht, der Spieler stand in seiner
	# eigenen Kamera, und jede Blickrichtungsrechnung ueber `-basis.z` zeigte
	# von der Kapsel weg nach hinten. Genau daran scheiterten Schiessen und
	# Greifen (der Ray traf entweder den Spieler selbst oder ins Nichts).
	spring_arm.add_excluded_object(get_rid())
	camera_pivot.add_child(spring_arm)
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 74.0
	camera.far = 900.0
	camera.current = true
	spring_arm.add_child(camera)
	carry = GravityCarryComponent.new()
	carry.name = "GravityCarry"
	camera.add_child(carry)
	carry.setup(camera, self)
	weapon_holder = Node3D.new()
	weapon_holder.name = "WeaponHolder"
	camera.add_child(weapon_holder)
	_build_muzzle_flash()
	AudioDirector.set_listener(camera)


func _build_muzzle_flash() -> void:
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleLight"
	_muzzle_light.light_color = Color(1.0, 0.78, 0.36)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 9.0
	_muzzle_light.shadow_enabled = false
	_muzzle_light.position = VIEW_MODEL_OFFSET + Vector3(0.0, 0.06, -0.35)
	camera.add_child(_muzzle_light)

	_muzzle_mesh = MeshInstance3D.new()
	_muzzle_mesh.name = "MuzzleStar"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.86, 0.42, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.74, 0.28)
	mat.emission_energy_multiplier = 3.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	_muzzle_mesh.mesh = quad
	_muzzle_mesh.position = VIEW_MODEL_OFFSET + Vector3(0.0, 0.06, -0.35)
	_muzzle_mesh.visible = false
	camera.add_child(_muzzle_mesh)

	_spark_particles = CPUParticles3D.new()
	_spark_particles.name = "ImpactSparks"
	_spark_particles.amount = 14
	_spark_particles.lifetime = 0.28
	_spark_particles.one_shot = true
	_spark_particles.explosiveness = 0.95
	_spark_particles.spread = 48.0
	_spark_particles.gravity = Vector3(0.0, -14.0, 0.0)
	_spark_particles.initial_velocity_min = 3.5
	_spark_particles.initial_velocity_max = 8.5
	_spark_particles.particle_flag_align_y = true
	_spark_particles.scale_amount_min = 0.02
	_spark_particles.scale_amount_max = 0.055
	_spark_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smesh := QuadMesh.new()
	smesh.size = Vector2(0.025, 0.16)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.85, 0.40)
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smesh.material = smat
	_spark_particles.mesh = smesh
	_spark_particles.emitting = false
	add_child(_spark_particles)


## Baut das Sichtmodell der aktuellen Waffe in die Hand. Prozedural (siehe
## `WeaponBuilder`), damit keine Binaerdatei im Repo liegt. Wird bei jedem
## Waffenwechsel und nach jeder Werkbank-Aenderung neu gebaut.
func refresh_view_model() -> void:
	if weapon_holder == null:
		return
	for child: Node in weapon_holder.get_children():
		# Erst abhaengen, dann freigeben: `queue_free()` allein laesst das alte
		# Modell bis zum Frameende im Baum — beim Waffenwechsel standen kurz
		# zwei Waffen in der Hand (im Test gemessen: 2 Kinder direkt nach dem
		# Neuaufbau, 1 nach einem Frame).
		weapon_holder.remove_child(child)
		child.queue_free()
	var weapon: Dictionary = GameState.current_weapon()
	var id: String = String(weapon.get("id", ""))
	var model: Node3D = null
	if bool(weapon.get("melee", false)):
		# Kombiwaffe: beide Teile zusammenbauen; einfache Nahkampfwaffe: nur
		# das Teil mit passender ID, sonst ein neutraler Klotz.
		var combo: Variant = weapon.get("combo_of", null)
		if combo is Array and (combo as Array).size() == 2:
			model = _build_combo_model(String((combo as Array)[0]), String((combo as Array)[1]))
		else:
			model = _build_simple_melee(id)
	else:
		model = WeaponBuilder.build_firearm(id)
		_attach_mounted(model, id)
	weapon_holder.add_child(model)
	model.position = VIEW_MODEL_OFFSET
	model.rotation = Vector3(0.0, PI, 0.0)


## Montierte Aufsaetze an die Marker der Waffe haengen. Quelle ist der
## Werkbank-Zustand, den `main.gd` hier hereinreicht (`workbench`).
func _attach_mounted(model: Node3D, weapon_id: String) -> void:
	if workbench == null:
		return
	for entry: Dictionary in workbench.attachment_data(weapon_id):
		var slot: String = String(entry.get("slot", ""))
		var marker: Node3D = model.get_node_or_null(
			NodePath("Socket_%s" % slot.capitalize())) as Node3D
		if marker == null:
			continue
		var piece: Node3D = WeaponBuilder.build_attachment(String(entry.get("id", "")))
		marker.add_child(piece)


func _build_combo_model(handle_id: String, head_id: String) -> Node3D:
	if workbench == null:
		return WeaponBuilder.build_melee_part({"id": handle_id, "role": "handle"})
	var handle: Dictionary = workbench.database.part(handle_id)
	var head: Dictionary = workbench.database.part(head_id)
	if handle.is_empty() or head.is_empty():
		return WeaponBuilder.build_melee_part({"id": handle_id, "role": "handle"})
	return WeaponBuilder.build_combo(handle, head)


func _build_simple_melee(weapon_id: String) -> Node3D:
	# Die drei Start-Nahkampfwaffen heissen wie Teile, die es in der Werkbank
	# gibt — dann sieht die Machete auch wie eine Machete aus.
	var map := {"machete": "part_machete", "shovel": "part_broom", "fists": ""}
	var part_id: String = String(map.get(weapon_id, ""))
	if part_id.is_empty():
		var dummy := Node3D.new()
		dummy.name = "Fists"
		return dummy
	if workbench != null:
		var part: Dictionary = workbench.database.part(part_id)
		if not part.is_empty():
			return WeaponBuilder.build_melee_part(part)
	return WeaponBuilder.build_melee_part({"id": part_id, "role": "head"})


func _build_urination() -> void:
	urination = UrinationSystem.new()
	urination.name = "Urination"
	add_child(urination)
	urination.setup(self)


func _build_skateboard() -> void:
	skateboard = SkateboardSystem.new()
	skateboard.name = "Skateboard"
	add_child(skateboard)
	skateboard.setup(self)
	# Board neben den Spieler legen, damit es sofort benutzbar ist.
	skateboard.board.global_position = global_position + Vector3(0.8, 0.05, 0.0)


func _build_fire_system() -> void:
	fire_system = FireSystem.new()
	fire_system.name = "FireSystem"
	add_child(fire_system)
	fire_system.setup(self)


func _build_rays() -> void:
	_shoot_ray = RayCast3D.new()
	_shoot_ray.enabled = false
	_shoot_ray.target_position = Vector3(0, 0, -120)
	_shoot_ray.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 5)
	_shoot_ray.collide_with_areas = true
	# Der Ray haengt in der Kamera und startet an deren Ursprung (Hoehe 1.55),
	# also im Inneren der eigenen Kapsel (Radius 0.36 / Hoehe 1.8, Layer 3).
	# Ohne Ausnahme trifft JEDER Schuss den Spieler selbst: gemessen war der
	# erste Treffer "Player" — Schaden an NPCs war damit unmoeglich.
	_shoot_ray.add_exception(self)
	camera.add_child(_shoot_ray)
	_interact_ray = RayCast3D.new()
	_interact_ray.enabled = false
	_interact_ray.target_position = Vector3(0, 0, -3.4)
	_interact_ray.collision_mask = (1 << 0) | (1 << 5) | (1 << 1)
	_interact_ray.add_exception(self)
	camera.add_child(_interact_ray)


## Ein Getraenk. Geklemmt, damit zehn Drinks nicht in einem Dauer-Schwenk enden.
func add_buzz(amount: float) -> void:
	buzz = clampf(buzz + amount, 0.0, 1.0)


## Der Abbau und die Sichtbewegung laufen im `_physics_process`, damit sie nicht
## von der Framerate abhaengen.
func _tick_buzz(delta: float) -> void:
	if buzz > 0.0:
		buzz = maxf(0.0, buzz - BUZZ_DECAY * delta)
	if _base_sensitivity <= 0.0:
		_base_sensitivity = mouse_sensitivity
	# Traeger reagieren: bei Vollrausch 55 % der normalen Empfindlichkeit.
	mouse_sensitivity = _base_sensitivity * (1.0 - 0.45 * buzz)
	if camera != null:
		if buzz > 0.01:
			_buzz_phase += delta * (2.2 + buzz * 1.6)
			# Roll um die Blickachse: das ist der Unterschied zwischen "Kamera
			# schwankt" und "Welt dreht sich". Maximal 2,4 Grad — mehr wird
			# schlecht lesbar.
			camera.rotation.z = sin(_buzz_phase) * deg_to_rad(2.4) * buzz
		elif absf(camera.rotation.z) > 0.0005:
			camera.rotation.z = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if current_vehicle != null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		rotate_y(-motion.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - motion.relative.y * mouse_sensitivity, deg_to_rad(-72.0), deg_to_rad(70.0))
		camera_pivot.rotation.x = _pitch


## Schrittgeraeusch nach Untergrund: auf Kopfsteinpflaster klingt der Schritt
## dumpf, auf Asphalt hell. Der Takt kommt aus der Geschwindigkeit, nicht aus
## einem Timer — so laufen Schritt und Bewegung synchron.
##
## Prozeduraler Sound statt Asset (`AudioDirector` synthetisiert beide Klaenge
## beim Start), und die Materialwahl kommt aus derselben Quelle wie die Optik
## (`WorldBuilder.is_inner_street`).
const STEP_INTERVAL: float = 0.42


func _update_footstep_sound(delta: float) -> void:
	if not is_on_floor():
		_step_accum = 0.0
		return
	var tempo: float = Vector2(velocity.x, velocity.z).length()
	if tempo < 0.6:
		_step_accum = 0.0
		return
	_step_accum += delta * (tempo / 4.0)
	if _step_accum < STEP_INTERVAL:
		return
	_step_accum = 0.0
	var key: StringName = &"footstep"
	if WorldBuilder.is_inner_street(global_position.x, global_position.z):
		key = &"cobble_step"
	AudioDirector.play_at(key, global_position, 0.30, randf_range(1.25, 1.45))


var _step_accum: float = 0.0


func _physics_process(delta: float) -> void:
	# Auch im Fahrzeug abbauen: sonst bliebe man nach zwei Drinks fuer immer
	# angeheitert, wenn man direkt danach einsteigt.
	_tick_buzz(delta)
	if current_vehicle != null:
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = maxf(velocity.y, -1.0)

	var input_dir := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	)
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()
	var basis: Basis = transform.basis
	var direction: Vector3 = (basis.x * input_dir.x + basis.z * input_dir.y)
	direction.y = 0.0
	direction = direction.normalized() if direction.length_squared() > 0.001 else Vector3.ZERO

	var target_speed: float = walk_speed
	# Skateboard: schneller, aber traeger. `speed_factor()`/`accel_factor()`
	# liefern 1.0, wenn man zu Fuss unterwegs ist — kein Sonderfall hier.
	var ride_speed: float = 1.0
	var ride_accel: float = 1.0
	if skateboard != null:
		ride_speed = skateboard.speed_factor()
		ride_accel = skateboard.accel_factor()
	if Input.is_action_pressed("sprint"):
		target_speed = sprint_speed
	elif input_dir.length() > 0.6:
		target_speed = run_speed
	target_speed *= ride_speed
	# Angeheitert laeuft man langsamer (bis 25 % bei Vollrausch). Der Sprint
	# bleibt schneller als der Schritt — sonst waere der Rueckweg aus dem Club
	# eine Strafe statt einer Folge.
	target_speed *= (1.0 - 0.25 * buzz)

	# Hängt ein Fahrzeug am Board (Skateboard-Skit), gehört die horizontale
	# Geschwindigkeit dem SkateboardSystem: es regelt sie per Feder auf den
	# Sollpunkt hinter dem Heck. Das Geh-Modell zieht die Geschwindigkeit sonst
	# jeden Frame gegen 0 zurück — gemessen blieb der Spieler damit exakt im
	# Gleichstand mit dem Auto und der Federabstand (Soll 2,2 m) blieb 5,2 m.
	if skateboard == null or not skateboard.is_towed():
		var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
		var accel: float = (34.0 if is_on_floor() else 34.0 * air_control) * ride_accel
		horizontal = horizontal.move_toward(direction * target_speed, accel * delta)
		velocity.x = horizontal.x
		velocity.z = horizontal.z

	# Solange ein Fahrzeug den Spieler zieht (Skateboard-Skit), macht das
	# SkateboardSystem den Schritt: es ruft `move_and_slide()` selbst auf und
	# braucht die Feder-Geschwindigkeit dafuer in `velocity`.
	if skateboard != null and skateboard.is_towed():
		return
	if is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
		AudioDirector.play_at(&"footstep", global_position, 0.35, 1.4)
	_update_footstep_sound(delta)
	move_and_slide()
	_update_player_visual(delta)
	# Absturzschutz: unter y = -50 wird der Spieler zurueckgesetzt (kein Softlock).
	if global_position.y < -50.0:
		global_position = WorldBuilder.player_spawn()


func _update_player_visual(delta: float) -> void:
	if _spieler_modell == null:
		return
	var state_id: String = "idle"
	if current_vehicle != null:
		state_id = "drive"
	elif not is_on_floor():
		state_id = "jump"
	else:
		var spd: float = Vector2(velocity.x, velocity.z).length()
		if spd > 7.5:
			state_id = "sprint"
		elif spd > 4.2:
			state_id = "run"
		elif spd > 0.5:
			state_id = "walk"
	_spieler_modell.spiele_zustand(state_id)
	_spieler_modell.update_face(delta, state_id, health <= 0.0)


func _process(delta: float) -> void:
	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(_muzzle_timer - delta, 0.0)
		var k: float = _muzzle_timer / 0.055
		if _muzzle_light != null:
			_muzzle_light.light_energy = 4.5 * k
		if _muzzle_mesh != null:
			_muzzle_mesh.visible = _muzzle_timer > 0.0
			_muzzle_mesh.rotation.z += delta * 24.0
	_weapon_cooldown = maxf(_weapon_cooldown - delta, 0.0)
	if current_vehicle != null:
		# Im Fahrzeug: Eingaben gehen ans Fahrzeug, nicht an die Waffe.
		# Ohne diesen Block blieb `set_inputs()` ungerufen und das Fahrzeug
		# stand still — Gas, Lenkung und Handbremse waren definiert, aber
		# niemand las sie.
		_drive_vehicle()
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and Input.is_action_just_pressed("fire"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if Input.is_action_just_pressed("interact"):
		_try_interact()
	if Input.is_action_just_pressed("enter_vehicle"):
		_try_enter_vehicle()
	if Input.is_action_pressed("fire") and _weapon_cooldown <= 0.0:
		_fire()
	# Nachladen. Die Action war definiert, aber nie gelesen: es gab nicht einmal
	# eine `reload()`-Funktion in `GameState`. Ohne Taste laedt `consume_ammo`
	# nur automatisch nach, wenn das Magazin leer ist.
	# Zielwurf. `alt_fire` war definiert und nie gelesen — die Geste fehlte
	# komplett. Bewusst KEIN zweiter Schuss: der primaere Feuerknopf schiesst
	# geradeaus, dieser hier wirft einen koerperlichen Gegenstand im Bogen
	# dorthin, wo der Strahl auftrifft.
	if Input.is_action_just_pressed("alt_fire"):
		_throw_at_aim()
	if Input.is_action_just_pressed("reload"):
		if GameState.reload():
			AudioDirector.play_at(&"footstep", global_position, 0.4, 0.8)
	if Input.is_action_just_pressed("weapon_next"):
		GameState.cycle_weapon(1)
	if Input.is_action_just_pressed("weapon_prev"):
		GameState.cycle_weapon(-1)
	if Input.is_action_just_pressed("toggle_view"):
		set_first_person(not first_person)
	# Debug-Overlay. Die Action war definiert, aber nie gelesen; ohne sie gab
	# es keine Moeglichkeit, Frame-Zeit und Draw Calls im laufenden Spiel zu
	# sehen.
	if Input.is_action_just_pressed("toggle_debug") and _hud != null:
		if _hud.has_method("toggle_debug"):
			_hud.call("toggle_debug")
	if Input.is_action_just_pressed("urinate") and urination != null:
		urination.try_start()
	if fire_system != null:
		# GEDRUECKT HALTEN vergiesst die Spur. Der Kanister wird erst beim
		# Loslassen verbraucht — und `stop_trail()` nur dann, wenn er ueberhaupt
		# verbraucht wurde. Vorher stoppte der Aufruf die Spur nach dem ersten
		# Segment (gemessen: 0,5 m statt 14 m), weil `is_laying()` durch das
		# Loslassen im naechsten Frame false war, ohne dass der Vorrat sank.
		if Input.is_action_pressed("lay_fuel") and fuel_canisters > 0:
			if not fire_system.is_laying():
				if not fire_system.start_trail():
					fuel_canisters = 0
			fire_system.tick(get_process_delta_time())
			_fuel_was_laying = true
		elif _fuel_was_laying:
			fire_system.stop_trail()
			fuel_canisters = maxi(fuel_canisters - 1, 0)
			_fuel_was_laying = false
		if Input.is_action_just_pressed("ignite_fuel"):
			fire_system.ignite_nearest()
	if skateboard != null:
		if Input.is_action_just_pressed("skateboard"):
			if skateboard.is_riding() or skateboard.is_towed():
				skateboard.dismount()
			else:
				skateboard.mount()
		# Anhaengen: Taste HALTEN, loslassen loest wieder.
		if skateboard.is_riding() and Input.is_action_pressed("skate_tow"):
			skateboard.try_attach()
		elif skateboard.is_towed() and not Input.is_action_pressed("skate_tow"):
			# Nur loesen, wenn die Taste WIRKLICH gedrueckt war und wieder
			# losgelassen wurde. Ohne diese Bedingung loeste der erste Frame
			# nach dem Anhaengen sofort wieder (Taste nie gedrueckt) — gemessen:
			# das Anhaengen hielt exakt einen Frame.
			if _skate_tow_was_pressed:
				skateboard.detach()
				_skate_tow_was_pressed = false
		if Input.is_action_pressed("skate_tow"):
			_skate_tow_was_pressed = true


func _try_interact() -> void:
	if carry.is_holding():
		carry.release(false)
		return
	# Benzinkanister zuerst: er ist klein und liegt am Boden, wo der Trage-Ray
	# ihn sonst aufhebt statt ihn zu "benutzen".
	if _try_pickup_canister():
		return
	if carry.try_grab():
		return
	_interact_ray.force_raycast_update()
	if _interact_ray.is_colliding():
		var collider: Object = _interact_ray.get_collider()
		interacted.emit(collider)
		if collider != null and collider.has_method("on_interact"):
			collider.call("on_interact", self)
			return
		# Ein Objekt darf seine Interaktion auch als Callable anmelden. Der
		# Interaktions-Ray trifft bei zusammengesetzten Objekten den
		# `StaticBody3D` (z. B. Werkbank), nicht die Wurzel mit der Logik —
		# also nach oben suchen, bis jemand den Aufruf uebernimmt.
		_call_meta_interact(collider)


## Sucht an `node` und seinen Eltern ein Meta `on_interact` (Callable) und
## ruft es. Gibt true zurueck, wenn jemand den Aufruf uebernommen hat.
func _call_meta_interact(node: Object) -> bool:
	var current: Node = node as Node
	var tiefe: int = 0
	while current != null and tiefe < 4:
		var handler: Variant = current.get_meta(&"on_interact", null)
		if handler is Callable and (handler as Callable).is_valid():
			(handler as Callable).call(self)
			return true
		current = current.get_parent()
		tiefe += 1
	return false


## Kanister im Blickfeld (3,4 m) aufheben. Gibt true zurueck, wenn einer
## aufgehoben wurde — dann wird nicht zusaetzlich getragen/geprueft.
func _try_pickup_canister() -> bool:
	_interact_ray.force_raycast_update()
	if not _interact_ray.is_colliding():
		return false
	var collider: Object = _interact_ray.get_collider()
	if not (collider is PhysicsProp3D):
		return false
	var prop: PhysicsProp3D = collider
	if prop.prop_id != &"canister":
		return false
	var handler: Variant = prop.get_meta(&"on_interact", null)
	if handler is Callable and (handler as Callable).is_valid():
		(handler as Callable).call(self)
	else:
		pickup_canister()
	prop.queue_free()
	return true


func _try_enter_vehicle() -> void:
	var space := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 3.2
	params.shape = sphere
	params.transform = global_transform
	params.collision_mask = 1 << 4  # Layer 5 Fahrzeuge
	params.collide_with_bodies = true
	var hits: Array[Dictionary] = space.intersect_shape(params, 4)
	for hit: Dictionary in hits:
		var node: Object = hit.get("collider")
		if node != null and node.has_method("enter_driver"):
			enter_vehicle(node as Node3D)
			return
	# Kein Auto in Reichweite — vielleicht steht der Spieler auf einem
	# U-Bahn-Bahnsteig. Ohne diesen Zweig war das ganze Netz Kulisse: man lief
	# die Treppe hinunter und stand vor einem Bahnsteig ohne Zug.
	if transit_ride != null and transit_ride.has_method("board"):
		if bool(transit_ride.call("board", self)):
			return


func enter_vehicle(vehicle: Node3D) -> void:
	if vehicle == null or current_vehicle != null:
		return
	current_vehicle = vehicle
	if urination != null:
		urination.cancel()
	visible = false
	collision_layer = 0
	collision_mask = 0
	if vehicle.has_method("enter_driver"):
		vehicle.call("enter_driver", self)
	entered_vehicle.emit(vehicle)


func exit_vehicle() -> void:
	if current_vehicle == null:
		return
	var vehicle: Node3D = current_vehicle
	current_vehicle = null
	visible = true
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	if vehicle.has_method("exit_driver"):
		var exit_pos: Vector3 = vehicle.call("exit_driver")
		global_position = exit_pos + Vector3(1.4, 0.6, 0.0)
	else:
		global_position = vehicle.global_position + Vector3(2.2, 1.0, 0.0)
	velocity = Vector3.ZERO
	exited_vehicle.emit(vehicle)


## Eingaben fuer das aktuell gefahrene Fahrzeug.
##
## `throttle`  -1..1 (vorwaerts/rueckwaerts), `steer` -1..1, `brake` 0..1,
## `handbrake` als Schalter.
##
## Bewusst hier und nicht im `VehicleController`: der Controller weiss nichts
## von Eingabegeraeten (die Verkehrsfahrzeuge werden von `traffic_flow`
## kinematisch gesteuert), und der Spieler weiss, dass er gerade faehrt.
## `move_forward`/`move_back` sind dieselben Actions wie zu Fuss — im
## Fahrzeug bedeuten sie Gas und Bremse.
func _drive_vehicle() -> void:
	var vehicle: Node3D = current_vehicle
	if vehicle == null or not vehicle.has_method("set_inputs"):
		return
	if not vehicle.has_method("enter_driver"):
		return
	# Nur fahren, solange ICH der Fahrer bin. Ein KI-Fahrzeug, das der Spieler
	# als Beifahrer betritt, darf nicht auf Tastendruck reagieren.
	var driver: Variant = vehicle.get("driver")
	if driver != self:
		return
	var throttle: float = 0.0
	if Input.is_action_pressed("move_forward"):
		throttle += 1.0
	if Input.is_action_pressed("move_back"):
		throttle -= 1.0
	var steer: float = 0.0
	if Input.is_action_pressed("move_right"):
		steer -= 1.0
	if Input.is_action_pressed("move_left"):
		steer += 1.0
	# Rueckwaerts ist kein Bremsen: `brake` wirkt nur, wenn nicht beschleunigt
	# wird. Sonst blockierte die Bremse das Gas aus derselben Achse.
	var brake: float = 1.0 if Input.is_action_pressed("jump") and is_zero_approx(throttle) else 0.0
	vehicle.call("set_inputs", throttle, steer, brake,
		Input.is_action_pressed("handbrake"))


func get_camera() -> Camera3D:
	return camera


## Umschalten zwischen dritter Person und Ego-Ansicht.
##
## Bewusst NUR das Rig: `_forward()` und alle vier Aufrufstellen (Schiessen,
## Nahkampf, Trageposition, Wurf) haengen an der Kamera-Blickachse und bleiben
## unveraendert. Genau daran sind fruehere Kamera-Fixes gescheitert.
func set_first_person(enabled: bool) -> void:
	first_person = enabled
	if spring_arm != null:
		spring_arm.spring_length = FIRST_PERSON_SPRING if enabled else THIRD_PERSON_SPRING
		# In der Ego-Ansicht darf der SpringArm die Kamera nicht am Kopf
		# "herausziehen"; der Shape-Cast wuerde bei 0 Laenge ohnehin nichts tun.
		spring_arm.collision_mask = 0 if enabled else ((1 << 0) | (1 << 1) | (1 << 5))
	if camera != null:
		camera.near = FIRST_PERSON_NEAR if enabled else THIRD_PERSON_NEAR
	# Der eigene Koerper wird unsichtbar, die Kapsel bleibt kollidierbar.
	# `visible` auf dem CharacterBody wuerde auch Kamera und Waffe abschalten,
	# deshalb nur das Koerper-Mesh.
	if _body_mesh != null:
		_body_mesh.visible = not enabled
	# Mit echtem Modell gibt es kein Kapsel-Mesh mehr; dann verschwindet der
	# ganze Figur-Knoten. Die Kollisionskapsel bleibt in beiden Faellen
	# unangetastet — sonst waere die Ego-Ansicht ein Durch-die-Wand-Cheat.
	if _modell_root != null:
		_modell_root.visible = not enabled
	if carry != null:
		carry.carry_distance = FIRST_PERSON_CARRY_DISTANCE if enabled else THIRD_PERSON_CARRY_DISTANCE


func is_first_person() -> bool:
	return first_person


# ------------------------------------------------------------------ Kampf
## Wirft einen kleinen Koerper dorthin, wo das Fadenkreuz hinzeigt.
##
## Der Strahl bestimmt das Ziel, die Wurfgeschwindigkeit folgt aus der Distanz
## (Ballistik bei 45 Grad: v = sqrt(d * g)). Ohne die Winkelrechnung flog der
## Gegenstand bei nahen Zielen darueber hinaus und bei fernen davor.
##
## Gibt `false` zurueck, wenn nichts getroffen wurde — dann fliegt der Koerper
## geradeaus so weit wie moeglich.
func _throw_at_aim() -> bool:
	if _shoot_ray == null or camera == null:
		return false
	_shoot_ray.force_raycast_update()
	# Immer in Blickrichtung, auch ohne Treffer: die Fallweite ist dann die
	# Strahllaenge.
	var reach: float = 120.0
	var target: Vector3 = camera.global_position \
		+ (-camera.global_transform.basis.z) * reach
	if _shoot_ray.is_colliding():
		target = _shoot_ray.get_collision_point()
		reach = camera.global_position.distance_to(target)
	if reach < 0.5:
		return false
	var dir: Vector3 = (target - camera.global_position).normalized()
	return _hurl_body(camera.global_position + dir * 0.6, target)


## Erzeugt den geworfenen Koerper und gibt ihm die Bahngeschwindigkeit fuer
## `target`. Getrennt von `_throw_at_aim()`, damit ein Test die Ballistik
## pruefen kann, ohne einen Strahl im Sichtfeld zu brauchen.
func _hurl_body(from: Vector3, target: Vector3) -> bool:
	var flat: Vector3 = Vector3(target.x - from.x, 0.0, target.z - from.z)
	var distance: float = flat.length()
	if distance < 0.3:
		flat = Vector3(0.0, 0.0, -1.0)
		distance = 1.0
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var horizontal: Vector3 = flat.normalized()
	var body := RigidBody3D.new()
	body.mass = 0.8
	body.gravity_scale = 1.0
	var shape := SphereShape3D.new()
	shape.radius = 0.14
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	var hat_grenade: bool = false
	const GRENADE_PATH := "res://assets/weapons/grenade.glb"
	if ResourceLoader.exists(GRENADE_PATH):
		var ps: PackedScene = load(GRENADE_PATH) as PackedScene
		if ps != null:
			var gnode: Node3D = ps.instantiate() as Node3D
			if gnode != null:
				gnode.scale = Vector3.ONE * 1.8
				gnode.position = Vector3(0.0, -0.12, 0.0)
				body.add_child(gnode)
				hat_grenade = true
	if not hat_grenade:
		var mesh_instance := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.14
		sphere.height = 0.28
		mesh_instance.mesh = sphere
		body.add_child(mesh_instance)
	body.collision_layer = 1 << 4
	body.collision_mask = (1 << 0) | (1 << 1) | (1 << 2)
	# In die Welt haengen, sonst hat der Koerper keine Physik.
	var host: Node = get_parent() if get_parent() != null else self
	host.add_child(body)
	body.global_position = from
	# Exakte Ballistik statt 45-Grad-Naeherung: die Formel `v = sqrt(d*g)` gilt
	# nur fuer gleiche Start- und Zielhoehe. Der Spieler wirft aus Augenhoehe
	# auf ein Ziel am Boden — gemessen flog der Koerper dadurch bei 3 m Entfernung
	# 0,86 m zu weit, und dieser Fehler waechst mit der Hoehendifferenz.
	#
	# Stattdessen wird die Flugzeit gewaehlt und daraus die Geschwindigkeit
	# geloest. Beides exakt:
	#   vx = d / t                       (waagerecht)
	#   vy = (dy + 0,5 * g * t^2) / t    (senkrecht, dy = Zielhoehe - Starthoehe)
	# Die Flugzeit waechst mit der Distanz, damit der Bogen bei nahen Zielen
	# flach und bei fernen weit bleibt — so wirft ein Mensch.
	var flight_time: float = clampf(0.45 + distance / 26.0, 0.45, 2.0)
	var dy: float = target.y - from.y
	var vx: float = distance / flight_time
	var vy: float = (dy + 0.5 * maxf(gravity, 1.0) * flight_time * flight_time) / flight_time
	body.linear_velocity = horizontal * vx + Vector3.UP * vy
	# Drall: bewusst nur wenig. Vorher waren es bis zu 6 rad/s um alle drei
	# Achsen; beim Aufprall drehte der Koerper seitlich weg (gemessen 1,4 m
	# Ablage bei 16 m Wurf).
	body.angular_velocity = Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5),
		randf_range(-1.5, 1.5))
	return true


func _fire() -> void:
	var weapon: Dictionary = GameState.current_weapon()
	var weapon_id: String = String(weapon["id"])
	if not GameState.consume_ammo(String(weapon["id"]), 1):
		AudioDirector.play_at(&"melee_swing", global_position, 0.3, 0.7)
		return
	# Feuerrate kommt aus den Waffendaten (`cooldown`), nicht aus Literalen
	# hier. Vorher standen 0.28/0.09/0.85 s in dieser Funktion und der Schaden
	# in `GameState.WEAPONS` — gemessen ergab das 39 DPS fuer die Pistole und
	# 131 fuer die Machete.
	var cooldown: float = float(weapon.get("cooldown", 0.28))
	if bool(weapon["melee"]):
		_weapon_cooldown = cooldown
		AudioDirector.play_at(&"melee_swing", global_position, 0.6, 1.0)
		_melee_hit(weapon)
		return
	var sound_key: StringName = &"gunshot_pistol"
	match weapon_id:
		"shotgun":
			sound_key = &"gunshot_shotgun"
		"smg":
			sound_key = &"gunshot_smg"
		"grenade":
			sound_key = &"explosion"
	_weapon_cooldown = cooldown
	_trigger_muzzle_flash()
	AudioDirector.play_at(sound_key, camera.global_position, 0.9, randf_range(0.94, 1.06))
	_shoot_ray.force_raycast_update()
	if not _shoot_ray.is_colliding():
		return
	var point: Vector3 = _shoot_ray.get_collision_point()
	var collider: Object = _shoot_ray.get_collider()
	var dir: Vector3 = (_shoot_ray.global_transform.basis.z * -1.0).normalized()
	# Ein Schalldaempfer setzt `noise_radius` auf 0 (siehe
	# `data/weapons.json` / `WeaponStats.apply()`). Vorher stieg die Fahndung
	# bei JEDEM Schuss, auch mit Daempfer — der Aufsatz waere reine Anzeige
	# gewesen. Jetzt zaehlt der Wert aus den (ggf. modifizierten) Waffendaten:
	# 0 = niemand hoert es, sonst wie bisher 1 Stufe.
	if float(weapon.get("noise_radius", 60.0)) > 0.5:
		GameState.escalate_wanted(1)
	_spawn_impact_mark(point, _shoot_ray.get_collision_normal(), collider)
	if collider != null and collider.has_method("apply_hit"):
		var damage: float = float(weapon["damage"])
		var shots: int = 6 if weapon_id == "shotgun" else 1
		for s in shots:
			var spread_dir: Vector3 = dir
			if shots > 1:
				spread_dir = (dir + Vector3(randf_range(-0.06, 0.06), randf_range(-0.06, 0.06), randf_range(-0.06, 0.06))).normalized()
			collider.call("apply_hit", {
				"damage": damage / float(shots),
				"position": point,
				"direction": spread_dir,
				"source": StringName(weapon_id),
				"dismember": randf() < float(weapon["dismember_chance"]),
			})
	elif collider is RigidBody3D:
		(collider as RigidBody3D).apply_impulse(dir * float(weapon["damage"]) * 0.6, point - (collider as Node3D).global_position)


## Einschlagmarke an der getroffenen Flaeche.
##
## Vorher erzeugte ein Schuss auf eine Fassade NICHTS — kein Marker, kein
## Staub, kein Geraeusch ausser dem Schuss selbst. Der Spieler konnte nicht
## erkennen, wo er getroffen hat. Der Marker laeuft ueber den vorhandenen
## Decal-Pool (Ring-Buffer, fester Speicher, kein Node-Wachstum).
## Auf einem NPC/Prop ist der Bluteffekt zustaendig, dort kein Marker.
func _trigger_muzzle_flash() -> void:
	_muzzle_timer = 0.055
	if _muzzle_light != null:
		_muzzle_light.light_energy = 4.5
	if _muzzle_mesh != null:
		_muzzle_mesh.visible = true
		_muzzle_mesh.rotation.z = randf() * TAU
	if _spieler_modell != null and _spieler_modell.face != null:
		_spieler_modell.update_face(0.016, "shoot", false)


func _spawn_impact_mark(point: Vector3, normal: Vector3, collider: Object) -> void:
	if collider is Node3D and (collider as Node3D).has_method("apply_hit"):
		return
	if normal.length_squared() < 0.01:
		return
	GorePool.spawn_decal(point, normal, randf_range(0.09, 0.16),
		Color(0.62, 0.60, 0.56, 0.55))
	if _spark_particles != null and _spark_particles.is_inside_tree():
		_spark_particles.global_position = point + normal.normalized() * 0.04
		_spark_particles.direction = normal.normalized()
		_spark_particles.emitting = true
		_spark_particles.restart()


func _melee_hit(weapon: Dictionary) -> void:
	var space := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	# Kombiwaffen aus der Werkbank tragen eine eigene Reichweite (Speer
	# 2,65 m gegen Schlaeger 1,9 m). Ohne sie waere ein Speer nur ein
	# Schlaeger mit anderem Namen.
	sphere.radius = float(weapon.get("reach", 1.6)) + 0.20
	params.shape = sphere
	params.transform = Transform3D(Basis.IDENTITY, camera.global_position - camera.global_transform.basis.z * 1.2)
	params.collision_mask = (1 << 2) | (1 << 5) | (1 << 1) | (1 << 3)
	params.collide_with_bodies = true
	var hits: Array[Dictionary] = space.intersect_shape(params, 6)
	var hit_any: bool = false
	for hit: Dictionary in hits:
		var node: Object = hit.get("collider")
		if node == self or node == null:
			continue
		if node.has_method("apply_hit"):
			hit_any = true
			node.call("apply_hit", {
				"damage": float(weapon["damage"]),
				"position": (node as Node3D).global_position,
				"direction": -camera.global_transform.basis.z,
				"source": StringName(weapon["id"]),
				"dismember": randf() < float(weapon["dismember_chance"]),
			})
		elif node is RigidBody3D:
			hit_any = true
			(node as RigidBody3D).apply_central_impulse(-camera.global_transform.basis.z * 90.0)
	if hit_any:
		AudioDirector.play_at(&"flesh", global_position, 0.8, 1.0)


## Kanister aufheben (E auf einen Benzinkanister). Gibt true zurueck, wenn
## wirklich einer aufgehoben wurde.
func pickup_canister() -> bool:
	fuel_canisters += 1
	AudioDirector.play_at(&"plastic", global_position, 0.6, 1.1)
	return true


func apply_hit(info: Dictionary) -> void:
	if current_vehicle != null:
		return
	if urination != null:
		urination.cancel()
	var damage: float = float(info.get("damage", 0.0))
	health -= damage
	if _spieler_modell != null and _spieler_modell.face != null:
		_spieler_modell.face.trigger_pain(0.65, info.get("direction", Vector3.BACK))
	if health <= 0.0:
		health = 0.0
		GameState.player_died.emit()
		died.emit()
		GameState.set_wanted(0)
		health = max_health
		global_position = WorldBuilder.player_spawn()


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)
