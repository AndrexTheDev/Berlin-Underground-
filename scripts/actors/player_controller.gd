class_name PlayerController
extends CharacterBody3D

const PlayerCombatHelper = preload("res://scripts/actors/player_combat_helper.gd")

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
var workbench: Workbench = null
const VIEW_MODEL_OFFSET := Vector3(0.22, -0.20, -0.42)
var current_vehicle: Node3D = null
var transit_ride: Node3D = null
var public_transit: PublicTransitSystem = null
var sandbox_tool: GmodSandboxTool = null
var first_person: bool = false

var buzz: float = 0.0
const BUZZ_DECAY: float = 0.02
const BUZZ_PER_DRINK: float = 0.25
var _base_sensitivity: float = 0.0
var _buzz_phase: float = 0.0

const THIRD_PERSON_SPRING: float = -3.4
const FIRST_PERSON_SPRING: float = 0.0
const FIRST_PERSON_NEAR: float = 0.05
const THIRD_PERSON_NEAR: float = 0.05
const THIRD_PERSON_CARRY_DISTANCE: float = 2.6
const FIRST_PERSON_CARRY_DISTANCE: float = 1.3

var _pitch: float = 0.0
var _gravity: float = 24.0
var _weapon_cooldown: float = 0.0
var _shoot_ray: RayCast3D = null
var _interact_ray: RayCast3D = null
var _hud: Node = null
var _body_mesh: MeshInstance3D = null
var _modell_root: Node3D = null
var _spieler_modell = null
var _muzzle_light: OmniLight3D = null
var _muzzle_mesh: MeshInstance3D = null
var _muzzle_timer: float = 0.0
var _spark_particles: CPUParticles3D = null
var urination: UrinationSystem = null
var fire_system: FireSystem = null
var skateboard: SkateboardSystem = null
var fuel_canisters: int = 0
var alcohol_bottles: int = 1
var active_fuel_kind: int = 0
var lasso: LassoSystem = null
var dual_wield: DualWieldSystem = null
var melee_combat: MeleeCombatSystem = null
var hostage_system: HostageSystem = null
var special_ability: SpecialAbilitySystem = null
var swear_system: SwearSystem = null
var camera_rig: PlayerCameraRig = null
var fp_body: FirstPersonBodyView = null
var parkour: PlayerParkourSystem = null
var _swear_hold_t: float = 0.0
var _swear_wheel_opened: bool = false
var train_surf: Node = null
var _fuel_was_laying: bool = false
## Merkt sich, ob die Anhaengen-Taste gedrueckt war (siehe Skateboard-Zweig).
var _skate_tow_was_pressed: bool = false
var _was_on_floor: bool = true
var _last_air_vy: float = 0.0
var tactical_inventory: Dictionary = {"flash": 0, "smoke": 0}
var active_grenade_kind: String = "frag"
var cutscene_locked: bool = false
var _player_action: String = ""
var _player_action_t: float = 0.0
var _player_action_dur: float = 0.0
var _player_speech: NpcSpeechBubble = null
var anim_ctrl: PlayerAnimationController = null
var is_crouching: bool = false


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
	_build_lasso_and_dual()
	special_ability = SpecialAbilitySystem.new()
	special_ability.name = "SpecialAbility"
	add_child(special_ability)
	special_ability.setup(self)
	swear_system = SwearSystem.new()
	swear_system.name = "SwearSystem"
	add_child(swear_system)
	swear_system.setup(self)
	parkour = PlayerParkourSystem.new()
	parkour.name = "PlayerParkour"
	add_child(parkour)
	parkour.setup(self)
	_player_speech = NpcSpeechBubble.new()
	_player_speech.name = "SimlishBubble"
	add_child(_player_speech)
	health = max_health
	GameState.weapon_changed.connect(_on_weapon_changed_view_model)
	GameState.offhand_weapon_changed.connect(_on_offhand_changed_view_model)
	GameState.rpg_state_changed.connect(refresh_wardrobe_visuals)
	refresh_view_model()
	refresh_wardrobe_visuals()


func _on_offhand_changed_view_model(_index: int, _weapon: Dictionary) -> void:
	if dual_wield != null:
		dual_wield.refresh_model()
	if is_inside_tree():
		AudioDirector.play_at(&"weapon_switch", global_position, 0.35, randf_range(1.04, 1.15))


func _on_weapon_changed_view_model(_index: int, _weapon: Dictionary) -> void:
	refresh_view_model()
	if is_inside_tree():
		AudioDirector.play_at(&"weapon_switch", global_position, 0.45, randf_range(0.95, 1.06))


func refresh_wardrobe_visuals() -> void:
	if not is_inside_tree() or _modell_root == null or not is_instance_valid(_modell_root):
		return
	GameState.ensure_rpg_systems()
	if GameState.wardrobe != null:
		GameState.wardrobe.apply_visual_accessories(_modell_root)
	if fp_body != null:
		fp_body.sync_wardrobe_colors()


func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0, 0.9, 0)
	add_child(shape)
	# Echtes Charaktermodell (Scitizia, CC0), Kapsel bleibt fuer Physik.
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
	if geladen:
		anim_ctrl = PlayerAnimationController.new()
		anim_ctrl.setup(_spieler_modell)
	# Kein Modell im Repo (Thin-Repo): Fallback-Figur statt Kapsel.
	if not geladen:
		var mesh := MeshInstance3D.new()
		_body_mesh = mesh
		mesh.mesh = SharedMaterials.load_glb_array_mesh(
			"res://assets/models/generated/props/club_guest_fallback.glb",
			"", Vector3(1.0, 1.15, 1.0), false, false, true)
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
	# Negative Laenge zieht die Kamera in Blickrichtung hinter den Pivot.
	spring_arm.spring_length = -3.4
	spring_arm.margin = 0.25
	spring_arm.collision_mask = (1 << 0) | (1 << 1) | (1 << 5)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.28
	spring_arm.shape = sphere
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
	camera_rig = PlayerCameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.setup(self, camera_pivot, spring_arm, camera)
	fp_body = FirstPersonBodyView.new()
	fp_body.name = "FirstPersonBodyView"
	add_child(fp_body)
	fp_body.setup(self, camera)
	var mz: Dictionary = FirstPersonBodyView.build_muzzle_and_sparks(self, camera, VIEW_MODEL_OFFSET)
	_muzzle_light = mz.get("light") as OmniLight3D
	_muzzle_mesh = mz.get("mesh") as MeshInstance3D
	_spark_particles = mz.get("sparks") as CPUParticles3D
	AudioDirector.set_listener(camera)


## Baut das Sichtmodell der aktuellen Waffe in die Hand. Prozedural (siehe
## `WeaponBuilder`), damit keine Binaerdatei im Repo liegt. Wird bei jedem
## Waffenwechsel und nach jeder Werkbank-Aenderung neu gebaut.
func refresh_view_model() -> void:
	PlayerCombatHelper.rebuild_view_model(weapon_holder, workbench, VIEW_MODEL_OFFSET)


func _build_combo_model(handle_id: String, head_id: String) -> Node3D:
	return PlayerCombatHelper.build_combo_model(workbench, handle_id, head_id)


func _build_simple_melee(weapon_id: String) -> Node3D:
	return PlayerCombatHelper.build_simple_melee(workbench, weapon_id)


func _build_lasso_and_dual() -> void:
	lasso = LassoSystem.new()
	lasso.name = "LassoSystem"
	add_child(lasso)
	lasso.setup(self)
	dual_wield = DualWieldSystem.new()
	dual_wield.name = "DualWieldSystem"
	add_child(dual_wield)
	dual_wield.setup(self, camera)
	melee_combat = MeleeCombatSystem.new()
	melee_combat.name = "MeleeCombatSystem"
	add_child(melee_combat)
	melee_combat.setup(self, camera)
	hostage_system = HostageSystem.new()
	hostage_system.name = "HostageSystem"
	add_child(hostage_system)
	hostage_system.setup(self)
	sandbox_tool = GmodSandboxTool.new()
	add_child(sandbox_tool)
	sandbox_tool.setup(self, camera)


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
	_shoot_ray.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4) | (1 << 5)
	_shoot_ray.collide_with_areas = true
	_shoot_ray.add_exception(self)
	camera.add_child(_shoot_ray)
	_interact_ray = RayCast3D.new()
	_interact_ray.enabled = false
	_interact_ray.target_position = Vector3(0, 0, -3.4)
	_interact_ray.collision_mask = (1 << 0) | (1 << 4) | (1 << 5) | (1 << 1)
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
	var status_alc: float = GameState.body_status.alc_level if GameState.body_status != null else 0.0
	var eff_alc: float = maxf(buzz, status_alc)
	var leg_pen: float = GameState.body_status.leg_injury if GameState.body_status != null else 0.0
	# Traeger reagieren: bei Vollrausch 55 % der normalen Empfindlichkeit.
	mouse_sensitivity = _base_sensitivity * (1.0 - 0.45 * eff_alc)
	if camera != null:
		if eff_alc > 0.01:
			_buzz_phase += delta * (2.2 + eff_alc * 1.6)
			camera.rotation.z = sin(_buzz_phase) * deg_to_rad(2.4) * eff_alc
		elif leg_pen > 0.25 and Vector2(velocity.x, velocity.z).length() > 0.8:
			_buzz_phase += delta * 6.5
			camera.rotation.z = sin(_buzz_phase) * deg_to_rad(1.1) * leg_pen
		elif absf(camera.rotation.z) > 0.0005:
			camera.rotation.z = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		if current_vehicle != null and not (current_vehicle is TransitVehicle):
			if camera_rig != null:
				camera_rig.handle_vehicle_mouse_motion(motion.relative, mouse_sensitivity)
			return
		if current_vehicle is TransitVehicle:
			camera_pivot.rotate_y(-motion.relative.x * mouse_sensitivity)
		else:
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
		_apply_vehicle_physics_inputs()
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
	var ride_speed: float = 1.0
	var ride_accel: float = 1.0
	if skateboard != null:
		ride_speed = skateboard.speed_factor()
		ride_accel = skateboard.accel_factor()
	var wants_sprint: bool = Input.is_action_pressed("sprint") and direction.length_squared() > 0.01
	var exhaust_block: bool = false
	if GameState.body_status != null:
		exhaust_block = GameState.body_status.is_exhausted()
		var cold_lvl: float = 0.0
		var weather_node: Node = get_parent().get_node_or_null("Weather") if get_parent() != null else null
		if weather_node != null and "current_state" in weather_node:
			if int(weather_node.get("current_state")) > 0:
				cold_lvl = 0.55
		var wr: float = GameState.wardrobe.weather_resist() if GameState.wardrobe != null else 0.0
		var body_res: Dictionary = GameState.body_status.tick(
			delta, wants_sprint and not exhaust_block, cold_lvl, wr)
		var bleed_loss: float = float(body_res.get("bleed_hp_loss", 0.0))
		if bleed_loss > 0.0 and health > 1.0:
			health = maxf(1.0, health - bleed_loss)
	if InputMap.has_action(&"crouch") and Input.is_action_just_pressed("crouch"):
		is_crouching = not is_crouching
	if wants_sprint and not exhaust_block:
		is_crouching = false
		target_speed = sprint_speed
	elif is_crouching:
		target_speed = walk_speed * 0.56
	elif input_dir.length() > 0.6:
		target_speed = run_speed
	target_speed *= ride_speed
	var status_alc: float = GameState.body_status.alc_level if GameState.body_status != null else 0.0
	var eff_alc: float = maxf(buzz, status_alc)
	target_speed *= (1.0 - 0.25 * eff_alc)
	if GameState.wardrobe != null:
		target_speed *= GameState.wardrobe.mobility_mod()
	if GameState.body_status != null:
		target_speed *= GameState.body_status.speed_multiplier()
	if cutscene_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_update_player_visual(delta)
		return
	if skateboard == null or not skateboard.is_towed():
		var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
		var accel: float = (34.0 if is_on_floor() else 34.0 * air_control) * ride_accel
		horizontal = horizontal.move_toward(direction * target_speed, accel * delta)
		velocity.x = horizontal.x
		velocity.z = horizontal.z
	if skateboard != null and skateboard.is_towed():
		_update_player_visual(delta)
		return
	if parkour != null:
		parkour.tick(delta)
	var jump_keys: Array[StringName] = [&"jump", &"jump_b", &"jump_c"]
	if is_on_floor() and Input.is_action_just_pressed("jump"):
		var did_parkour: bool = parkour != null and parkour.try_contextual_jump_parkour(direction, wants_sprint)
		if not did_parkour:
			is_crouching = false
			velocity.y = jump_velocity
			if anim_ctrl != null:
				anim_ctrl.notify_jump_start()
			AudioDirector.play_at(jump_keys[randi() % jump_keys.size()],
				global_position, 0.45, randf_range(0.95, 1.08))
	if not is_on_floor():
		_last_air_vy = velocity.y
	_update_footstep_sound(delta)
	move_and_slide()
	if is_on_floor() and not _was_on_floor and _last_air_vy < -5.2:
		AudioDirector.play_at(&"land", global_position, 0.48, randf_range(0.92, 1.05))
		_last_air_vy = 0.0
	_was_on_floor = is_on_floor()
	_update_player_visual(delta)
	if global_position.y < -50.0:
		global_position = WorldBuilder.player_spawn()


func play_action(action_id: String, duration: float = 0.8) -> void:
	if not NpcActionLibrary.has_action(action_id):
		return
	_player_action = action_id
	_player_action_t = 0.0
	_player_action_dur = duration
	if anim_ctrl != null:
		anim_ctrl.trigger_upper_action(action_id)
	if action_id == "shoot_recoil" and camera_rig != null:
		camera_rig.trigger_recoil(0.024, randf_range(-0.008, 0.008))


func on_substance_consumed(res: Dictionary) -> void:
	PlayerCombatHelper.on_substance_consumed(self, res)


func speak_simlish(mood: String = "chat", duration: float = 2.2) -> Dictionary:
	var sv: int = get_instance_id() + int(float(Time.get_ticks_msec()) / 137.0)
	var data: Dictionary = _player_speech.say_mood(sv, mood, duration) if _player_speech != null else SimlishVoice.generate_utterance(sv, mood)
	if is_inside_tree():
		AudioDirector.play_simlish_at(mood, global_position, sv, 0.62)
	if _spieler_modell != null and _spieler_modell.face != null:
		_spieler_modell.face.trigger_talk(float(data.get("duration", 2.0)))
	return data


func _update_player_visual(delta: float) -> void:
	if _spieler_modell == null:
		return
	var state_id: String = "idle"
	var spd: float = Vector2(velocity.x, velocity.z).length()
	if current_vehicle != null:
		state_id = "drive"
	elif not is_on_floor():
		state_id = "jump"
	elif is_crouching:
		state_id = "crouch_walk" if spd > 0.35 else "crouch_idle"
	elif spd > 7.5:
		state_id = "sprint"
	elif spd > 4.2:
		state_id = "run"
	elif spd > 0.5:
		state_id = "walk"
	var act: String = ""
	if _player_action_dur > 0.0:
		_player_action_t += delta
		if _player_action_t >= _player_action_dur:
			_player_action = ""
			_player_action_dur = 0.0
		else:
			act = _player_action
	if act.is_empty():
		if skateboard != null and (skateboard.is_riding() or skateboard.is_towed()):
			act = "skate_crouch"
		elif urination != null and urination.active:
			act = "urinate_stance"
	var wid: String = String(GameState.current_weapon().get("id", "fists"))
	if anim_ctrl != null and anim_ctrl.is_ready():
		anim_ctrl.update(delta, spd, is_on_floor(), current_vehicle != null,
			is_crouching, wid, first_person, act, _player_action_t, _step_accum * 4.0)
	elif anim_ctrl != null:
		anim_ctrl.apply_fallback_visual(_spieler_modell, state_id, spd, wid, first_person, act, _player_action_t, _step_accum * 4.0)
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
	var sub_fov: float = 0.0
	if GameState.body_status != null:
		sub_fov = GameState.body_status.stim_level * 6.5 \
			+ GameState.body_status.ecstasy_level * 4.5 \
			- GameState.body_status.weed_level * 3.0
	if special_ability != null and Input.is_action_just_pressed("special_ability"):
		special_ability.toggle()
	if Input.is_action_just_pressed("toggle_view"):
		cycle_camera_mode()
	if camera_rig != null:
		var sa_fov: float = special_ability.fov_offset() if special_ability != null else 0.0
		var act_k: float = clampf(_player_action_t / maxf(_player_action_dur, 0.05), 0.0, 1.0) if _player_action_dur > 0.0 else 0.0
		camera_rig.tick(delta, current_vehicle, _player_action, act_k, sa_fov, sub_fov)
	elif special_ability != null and camera != null and current_vehicle == null:
		camera.fov = lerpf(camera.fov, 74.0 + special_ability.fov_offset() + sub_fov, 0.25)
	if fp_body != null:
		var wid_cur: String = String(GameState.current_weapon().get("id", "fists"))
		var spd_cur: float = Vector2(velocity.x, velocity.z).length()
		fp_body.tick(delta, first_person, current_vehicle, _player_action, _player_action_t, _player_action_dur, wid_cur, spd_cur, _pitch)
	if sandbox_tool != null and InputMap.has_action(&"sandbox_activate") and Input.is_action_just_pressed("sandbox_activate"):
		var thr_on: bool = sandbox_tool.toggle_thrusters()
		if _hud != null and _hud.has_method("show_toast"):
			_hud.call("show_toast", "Thruster & Kanonen: %s" % ("AN" if thr_on else "AUS"), 1.6)
	if sandbox_tool != null and InputMap.has_action(&"sandbox_mode") and Input.is_action_just_pressed("sandbox_mode"):
		if String(GameState.current_weapon().get("id", "")) == "sandbox_tool":
			var mi: Dictionary = sandbox_tool.cycle_mode(1)
			if _hud != null and _hud.has_method("show_toast"):
				_hud.call("show_toast", "Toolgun: %s" % String(mi["label"]), 1.8)
		else:
			GameState.select_weapon(GameState.weapon_index_of("sandbox_tool"))
	if current_vehicle != null:
		if current_vehicle is TransitVehicle:
			(current_vehicle as TransitVehicle).handle_passenger_input(self, delta)
		else:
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
	if Input.is_action_just_pressed("reload"):
		if GameState.reload():
			var rw_id: String = String(GameState.current_weapon().get("id", ""))
			play_action("rifle_reload" if rw_id in ["rifle", "shotgun", "smg", "sniper"] else "reload_weapon", 1.2)
			AudioDirector.play_at(&"reload", global_position, 0.55, randf_range(0.96, 1.04))
	if Input.is_action_just_pressed("weapon_next"):
		GameState.cycle_weapon(1)
	if Input.is_action_just_pressed("weapon_prev"):
		GameState.cycle_weapon(-1)
	if InputMap.has_action(&"inspect_emote") and Input.is_action_just_pressed("inspect_emote") and parkour != null:
		parkour.trigger_inspect_or_emote(String(GameState.current_weapon().get("id", "fists")))
	if InputMap.has_action(&"breach_kick") and Input.is_action_just_pressed("breach_kick") and parkour != null:
		parkour.trigger_breach_kick_or_smash(camera)
	if Input.is_action_just_pressed("toggle_debug") and _hud != null:
		if _hud.has_method("toggle_debug"):
			_hud.call("toggle_debug")
	if Input.is_action_just_pressed("urinate") and urination != null:
		urination.try_start()
	_handle_swear_and_wheels(delta)
	if dual_wield != null:
		dual_wield.handle_input(self, delta, lasso, _hud)
	elif Input.is_action_just_pressed("alt_fire"):
		if not bool(GameState.current_weapon().get("melee", false)):
			_throw_at_aim()
	if melee_combat != null:
		var is_melee_cur: bool = bool(GameState.current_weapon().get("melee", false))
		var off_empty: bool = GameState.current_offhand_weapon().is_empty()
		var no_lasso: bool = lasso == null or not lasso.is_dragging()
		melee_combat.set_blocking(is_melee_cur and off_empty and no_lasso and Input.is_action_pressed("alt_fire"))
		if Input.is_action_just_pressed("melee_grapple"):
			if hostage_system != null and hostage_system.is_holding_hostage():
				hostage_system.release_hostage(true)
			else:
				melee_combat.try_grapple_or_shove()
		if Input.is_action_just_pressed("throw_melee"):
			if carry != null and carry.is_holding():
				carry.release(true)
			elif is_melee_cur:
				melee_combat.throw_melee_weapon(GameState.current_weapon())
		if Input.is_action_just_pressed("dodge"):
			var sx: float = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
			var sz: float = Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
			var wants_sp: bool = Input.is_action_pressed("sprint") and sz < -0.2
			if wants_sp and parkour != null:
				parkour.trigger_dive_or_roll(Vector2(sx, sz), true)
			else:
				melee_combat.try_dodge(transform.basis.x * sx + transform.basis.z * sz)
	if hostage_system != null:
		if Input.is_action_just_pressed("take_hostage"):
			hostage_system.try_toggle_hostage()
		elif hostage_system.is_holding_hostage() and Input.is_action_just_pressed("alt_fire"):
			hostage_system.execute_hostage()
	if fire_system != null:
		fire_system.handle_player_input(self, delta)
	if skateboard != null:
		if Input.is_action_just_pressed("skateboard"):
			if skateboard.is_riding() or skateboard.is_towed():
				skateboard.dismount()
			else:
				skateboard.mount()
		if skateboard.is_riding() and Input.is_action_pressed("skate_tow"):
			skateboard.try_attach()
		elif skateboard.is_towed() and not Input.is_action_pressed("skate_tow"):
			if _skate_tow_was_pressed:
				skateboard.detach()
				_skate_tow_was_pressed = false
		elif not skateboard.is_riding() and not skateboard.is_towed() and Input.is_action_just_pressed("skate_tow") and parkour != null:
			parkour.trigger_breach_kick_or_smash(camera)
		if Input.is_action_pressed("skate_tow"):
			_skate_tow_was_pressed = true


func _try_interact() -> void:
	if lasso != null and lasso.try_hogtie_bound_target():
		return
	if carry.is_holding():
		carry.release(false)
		return
	if _try_pickup_canister() or carry.try_grab():
		return
	var hit_handled: bool = false
	_interact_ray.force_raycast_update()
	if _interact_ray.is_colliding():
		var collider: Object = _interact_ray.get_collider()
		interacted.emit(collider)
		if collider != null and collider.has_method("on_interact"):
			collider.call("on_interact", self)
			hit_handled = true
		else:
			hit_handled = _call_meta_interact(collider)
		if not hit_handled and collider != null and collider.has_method("interact_talk"):
			collider.call("interact_talk", self)
			play_action("wave_hello", 1.2)
			speak_simlish("greet", 1.8)
			hit_handled = true
	if not hit_handled and train_surf != null and train_surf.has_method("mount_nearest_train_roof"):
		train_surf.call("mount_nearest_train_roof", self)


## Sucht an `node` und seinen Eltern ein Meta `on_interact` (Callable) und
## ruft es. Gibt true zurueck, wenn jemand den Aufruf uebernommen hat.
func _call_meta_interact(node: Object) -> bool:
	var current: Node = node as Node
	var tiefe: int = 0
	while current != null and tiefe < 4:
		if current.has_meta(&"on_interact"):
			var handler: Variant = current.get_meta(&"on_interact")
			if handler is Callable and (handler as Callable).is_valid():
				(handler as Callable).call(self)
				return true
		current = current.get_parent()
		tiefe += 1
	return false


## Kanister oder losen Loot-Gegenstand im Blickfeld (3,4 m) aufheben.
## Gibt true zurueck, wenn etwas aufgehoben wurde — dann wird nicht
## zusaetzlich getragen/geprueft.
func _try_pickup_canister() -> bool:
	_interact_ray.force_raycast_update()
	if not _interact_ray.is_colliding():
		return false
	var collider: Object = _interact_ray.get_collider()
	if collider is LootPickupProp:
		(collider as LootPickupProp).pickup_by(self)
		return true
	if not (collider is PhysicsProp3D):
		return false
	var prop: PhysicsProp3D = collider
	if prop.prop_id != &"canister":
		return false
	if prop.has_meta(&"on_interact"):
		var handler: Variant = prop.get_meta(&"on_interact")
		if handler is Callable and (handler as Callable).is_valid():
			(handler as Callable).call(self)
		else:
			pickup_canister()
	else:
		pickup_canister()
	prop.queue_free()
	return true


func get_interact_hint() -> String:
	if hostage_system != null and hostage_system.is_holding_hostage():
		return hostage_system.get_interact_prompt()
	if lasso != null and (lasso.is_dragging() or lasso.has_tethers() or not lasso.pending_anchor.is_empty()):
		return lasso.get_interact_prompt()
	if sandbox_tool != null and String(GameState.current_weapon().get("id", "")) == "sandbox_tool":
		return sandbox_tool.get_hud_status()
	if _interact_ray == null:
		return public_transit.get_nearest_prompt(global_position) if public_transit != null else ""
	_interact_ray.force_raycast_update()
	if not _interact_ray.is_colliding():
		return ""
	var collider: Object = _interact_ray.get_collider()
	var current: Node = collider as Node
	var tiefe: int = 0
	var result: String = ""
	while current != null and tiefe < 4 and result.is_empty():
		if current.has_method("get_interact_prompt"):
			result = String(current.call("get_interact_prompt"))
		elif current.has_meta(&"on_interact"):
			var handler: Variant = current.get_meta(&"on_interact")
			if handler is Callable and (handler as Callable).is_valid():
				result = NpcDialogueHelper.interact_hint_for_node(current)
		else:
			result = NpcDialogueHelper.interact_prompt_for(current)
		current = current.get_parent()
		tiefe += 1
	if result.is_empty() and public_transit != null:
		result = public_transit.get_nearest_prompt(global_position)
	return result


func _try_enter_vehicle() -> void:
	var space := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 3.2
	params.shape = sphere
	params.transform = global_transform
	params.collision_mask = 1 << 4  # Layer 5 Fahrzeuge
	params.collide_with_bodies = true
	var hits: Array[Dictionary] = space.intersect_shape(params, 6)
	var best_veh: Node3D = null
	var best_d2: float = INF
	for hit: Dictionary in hits:
		var node: Object = hit.get("collider")
		if node is Node3D and node.has_method("enter_driver"):
			var cand := node as Node3D
			if not cand.visible:
				continue
			var d2: float = cand.global_position.distance_squared_to(global_position)
			if d2 < best_d2:
				best_d2 = d2
				best_veh = cand
	if best_veh != null:
		enter_vehicle(best_veh)
		return
	if public_transit != null and public_transit.try_board_nearest(self):
		return
	if transit_ride != null and transit_ride.has_method("board"):
		if bool(transit_ride.call("board", self)):
			return


func enter_vehicle(vehicle: Node3D) -> void:
	if vehicle == null or current_vehicle != null:
		return
	current_vehicle = vehicle
	is_crouching = false
	if urination != null:
		urination.cancel()
	if skateboard != null:
		skateboard.stow_for_vehicle(true)
	visible = false
	collision_layer = 0
	collision_mask = 0
	if vehicle.has_method("enter_driver"):
		vehicle.call("enter_driver", self)
	if vehicle.has_method("animate_door_swing"):
		vehicle.call("animate_door_swing", true)
	if camera_rig != null:
		camera_rig.on_entered_vehicle(vehicle)
	entered_vehicle.emit(vehicle)


func exit_vehicle() -> void:
	if current_vehicle == null:
		return
	var vehicle: Node3D = current_vehicle
	current_vehicle = null
	is_crouching = false
	visible = true
	collision_layer = 1 << 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4) | (1 << 5)
	if vehicle.has_method("exit_driver"):
		var exit_pos: Vector3 = vehicle.call("exit_driver")
		global_position = exit_pos + Vector3(1.4, 0.6, 0.0)
	else:
		global_position = vehicle.global_position + Vector3(2.2, 1.0, 0.0)
	if vehicle.has_method("animate_door_swing"):
		vehicle.call("animate_door_swing", false)
	if anim_ctrl != null:
		anim_ctrl.notify_exit_car()
	if skateboard != null:
		skateboard.stow_for_vehicle(false)
	if camera_rig != null:
		camera_rig.on_exited_vehicle(vehicle)
	elif camera_pivot != null:
		camera_pivot.rotation.y = 0.0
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
func _apply_vehicle_physics_inputs() -> void:
	var vehicle: Node3D = current_vehicle
	if vehicle == null or not vehicle.has_method("set_inputs"):
		return
	if vehicle.get("driver") != self:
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
	var brake: float = 1.0 if Input.is_action_pressed("jump") and is_zero_approx(throttle) else 0.0
	if special_ability != null:
		steer *= special_ability.driving_steer_multiplier()
	vehicle.call("set_inputs", throttle, steer, brake,
		Input.is_action_pressed("handbrake"))


func _drive_vehicle() -> void:
	var vehicle: Node3D = current_vehicle
	if vehicle == null or not vehicle.has_method("set_inputs"):
		return
	if not vehicle.has_method("enter_driver"):
		return
	# Nur fahren, solange ICH der Fahrer bin. Ein KI-Fahrzeug, das der Spieler
	# als Beifahrer betritt, darf nicht auf Tastendruck reagieren.
	if vehicle.get("driver") != self:
		return
	_apply_vehicle_physics_inputs()
	if Input.is_action_just_pressed("weapon_next"):
		GameState.cycle_weapon(1)
	if Input.is_action_just_pressed("weapon_prev"):
		GameState.cycle_weapon(-1)
	if Input.is_action_pressed("fire") and _weapon_cooldown <= 0.0:
		trigger_drive_by_shot()
	if Input.is_action_just_pressed("vehicle_lights") and vehicle.has_method("toggle_headlights"):
		vehicle.call("toggle_headlights")
	if (Input.is_action_just_pressed("urinate") or Input.is_action_just_pressed("ignite_fuel")) \
			and vehicle.has_method("honk"):
		vehicle.call("honk")
	if Input.is_action_just_pressed("vehicle_radio") and vehicle.has_method("cycle_radio"):
		var st_name: String = String(vehicle.call("cycle_radio"))
		if _hud != null and _hud.has_method("show_toast"):
			_hud.call("show_toast", "Radio: %s" % st_name, 1.8)
	if Input.is_action_just_pressed("skateboard") and vehicle.has_method("next_radio_track"):
		var tr_name: String = String(vehicle.call("next_radio_track"))
		if _hud != null and _hud.has_method("show_toast"):
			_hud.call("show_toast", "Track: %s" % tr_name, 1.8)
	if Input.is_action_just_pressed("reload"):
		if not GameState.reload():
			repair_current_vehicle()
		else:
			AudioDirector.play_at(&"reload", global_position, 0.55, randf_range(0.96, 1.04))
	if lasso != null and lasso.has_tethers() and Input.is_action_just_pressed("ignite_fuel"):
		lasso.release_lasso()
	_handle_swear_and_wheels(get_physics_process_delta_time())


func trigger_drive_by_shot() -> bool:
	if current_vehicle == null or current_vehicle is TransitVehicle:
		return false
	var res: Dictionary = PlayerCombatHelper.execute_drive_by_fire(self, current_vehicle, _shoot_ray, camera, _hud)
	_weapon_cooldown = float(res.get("cooldown", 0.25))
	return bool(res.get("fired", false))


func repair_current_vehicle() -> bool:
	return PlayerCombatHelper.repair_vehicle_with_cost(self, current_vehicle, _hud)


func get_camera() -> Camera3D:
	return camera


## Umschalten zwischen GTA-5-Kameramodi (Nah -> Mittel -> Fern -> Ego-Perspektive).
func cycle_camera_mode() -> int:
	if camera_rig == null:
		set_first_person(not first_person)
		return 3 if first_person else 1
	var next_mode: PlayerCameraRig.CameraMode = camera_rig.cycle_mode()
	set_camera_mode(int(next_mode))
	return int(next_mode)


func set_camera_mode(mode_idx: int) -> void:
	var mode: PlayerCameraRig.CameraMode = clampi(mode_idx, 0, 3) as PlayerCameraRig.CameraMode
	if camera_rig != null:
		camera_rig.set_mode(mode)
	first_person = (mode == PlayerCameraRig.CameraMode.FIRST_PERSON)
	_apply_first_person_visibility(first_person)
	if camera_rig != null and current_vehicle != null:
		camera_rig.tick(0.0, current_vehicle, "", 0.0, 0.0, 0.0)
	if _hud != null and _hud.has_method("show_toast") and camera_rig != null:
		_hud.call("show_toast", "Kamera: %s" % camera_rig.get_mode_label(), 1.4)


func set_first_person(enabled: bool) -> void:
	first_person = enabled
	if camera_rig != null:
		camera_rig.set_first_person(enabled)
	else:
		if spring_arm != null:
			spring_arm.spring_length = FIRST_PERSON_SPRING if enabled else THIRD_PERSON_SPRING
			spring_arm.collision_mask = 0 if enabled else ((1 << 0) | (1 << 1) | (1 << 5))
		if camera != null:
			camera.near = FIRST_PERSON_NEAR if enabled else THIRD_PERSON_NEAR
	_apply_first_person_visibility(enabled)
	if camera_rig != null and current_vehicle != null:
		camera_rig.tick(0.0, current_vehicle, "", 0.0, 0.0, 0.0)


func _apply_first_person_visibility(enabled: bool) -> void:
	if _body_mesh != null:
		_body_mesh.visible = not enabled
	if _modell_root != null:
		_modell_root.visible = not enabled
	if carry != null:
		carry.carry_distance = FIRST_PERSON_CARRY_DISTANCE if enabled else THIRD_PERSON_CARRY_DISTANCE
	if fp_body != null:
		fp_body.set_ego_visible(enabled)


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
func grant_tactical(kind: String, amount: int) -> void:
	if not (kind in ["flash", "smoke"]) or amount <= 0:
		return
	tactical_inventory[kind] = int(tactical_inventory.get(kind, 0)) + amount
	active_grenade_kind = kind


func _throw_at_aim(explosive_fuse_sec: float = 0.0, damage: float = 140.0,
		grenade_kind: String = "frag") -> bool:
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
	return _hurl_body(camera.global_position + dir * 0.6, target,
		explosive_fuse_sec, damage, grenade_kind)


func _hurl_body(from: Vector3, target: Vector3,
		explosive_fuse_sec: float = 0.0, damage: float = 140.0,
		grenade_kind: String = "frag") -> bool:
	return PlayerCombatHelper.hurl_body(self, from, target, explosive_fuse_sec, damage, grenade_kind)


func _detonate_grenade(body: RigidBody3D, damage: float,
		grenade_kind: String = "frag") -> void:
	TacticalGrenade.detonate(body, damage, grenade_kind, self)


func _use_lasso_action() -> void:
	if lasso == null:
		return
	if lasso.is_dragging():
		lasso.reel_in(0.85)
	else:
		lasso.throw_lasso()


func _throw_or_launch_weapon(weapon: Dictionary) -> void:
	var wid: String = String(weapon.get("id", ""))
	if wid == "launcher":
		play_action("shoot_recoil", 0.45)
		AudioDirector.play_at(&"gunshot_rocket", camera.global_position, 0.95, randf_range(0.95, 1.05))
		_trigger_muzzle_flash()
		_shoot_ray.force_raycast_update()
		var blast_pt: Vector3 = _shoot_ray.get_collision_point() if _shoot_ray.is_colliding() \
			else (camera.global_position - camera.global_transform.basis.z * 42.0)
		DualWieldSystem.trigger_rocket_blast(self, blast_pt, self, float(weapon.get("damage", 160.0)), fire_system)
		return
	play_action("throw_overhand", 0.65)
	AudioDirector.play_at(&"grenade_pin", camera.global_position, 0.48, 1.0)
	AudioDirector.play_at(&"grenade_throw", camera.global_position, 0.60, randf_range(0.92, 1.08))
	var gkind: String = "frag"
	if active_grenade_kind != "frag" and int(tactical_inventory.get(active_grenade_kind, 0)) > 0:
		gkind = active_grenade_kind
		tactical_inventory[gkind] = int(tactical_inventory.get(gkind, 1)) - 1
		if int(tactical_inventory[gkind]) <= 0:
			active_grenade_kind = "frag"
	_throw_at_aim(1.35, float(weapon["damage"]), gkind)


func _fire() -> void:
	if carry != null and carry.is_holding():
		carry.release(true)
		_weapon_cooldown = 0.25
		return
	var weapon: Dictionary = GameState.current_weapon()
	var weapon_id: String = String(weapon["id"])
	if weapon_id == "lasso":
		_weapon_cooldown = float(weapon.get("cooldown", 0.45))
		play_action("throw_overhand", 0.55)
		_use_lasso_action()
	elif weapon_id == "sandbox_tool" and sandbox_tool != null:
		if Input.is_action_just_pressed("fire"):
			_weapon_cooldown = 0.14
			play_action("shoot_recoil", 0.20)
			sandbox_tool.primary_fire()
	elif not GameState.consume_ammo(weapon_id, 1):
		AudioDirector.play_at(&"dry_fire", global_position, 0.48, randf_range(0.96, 1.04))
	elif bool(weapon["melee"]):
		var cooldown: float = float(weapon.get("cooldown", 0.28))
		if melee_combat != null:
			_weapon_cooldown = melee_combat.perform_attack(weapon, Input.is_action_pressed("sprint"))
		else:
			_weapon_cooldown = cooldown
			play_action("melee_heavy_swing" if weapon_id in ["machete", "shovel", "pipe"] else "melee_jab", 0.48)
			var m_snd: StringName = &"knife_slash" if weapon_id in ["machete", "knife"] else &"melee_swing"
			AudioDirector.play_at(m_snd, global_position, 0.62, randf_range(0.94, 1.08))
			_melee_hit(weapon)
	elif weapon_id == "grenade" or weapon_id == "launcher":
		_weapon_cooldown = float(weapon.get("cooldown", 0.28))
		_throw_or_launch_weapon(weapon)
	else:
		_weapon_cooldown = float(weapon.get("cooldown", 0.28))
		play_action("shoot_recoil", 0.24)
		_trigger_muzzle_flash()
		_execute_firearm_shot(weapon)


func _execute_firearm_shot(weapon: Dictionary) -> void:
	if hostage_system != null:
		hostage_system.notify_player_aggression()
	var weapon_id: String = String(weapon["id"])
	var sound_key: StringName = &"gunshot_pistol"
	var has_sil: bool = workbench != null and String(workbench.mounted.get(weapon_id, {}).get("muzzle", "")) == "muzzle_suppressor"
	if has_sil or float(weapon.get("noise_radius", 60.0)) <= 18.0:
		sound_key = &"gunshot_silenced"
	else:
		match weapon_id:
			"shotgun":
				sound_key = &"gunshot_shotgun"
			"smg":
				sound_key = &"gunshot_smg"
			"rifle":
				sound_key = &"gunshot_rifle"
			"sniper":
				sound_key = &"gunshot_sniper"
			"launcher":
				sound_key = &"gunshot_rocket"
			"grenade":
				sound_key = &"explosion"
	AudioDirector.play_at(sound_key, camera.global_position, 0.9, randf_range(0.94, 1.06))
	var loud: bool = float(weapon.get("noise_radius", 60.0)) > 0.5
	if loud:
		var wanted_before: int = GameState.wanted_level
		GameState.report_crime_event(14.0, global_position)
		if GameState.wanted_level <= wanted_before:
			GameState.escalate_wanted(1)
	_shoot_ray.force_raycast_update()
	var muzzle_p: Vector3 = _muzzle_mesh.global_position if _muzzle_mesh != null else camera.global_position
	var aim_fwd: Vector3 = (-_shoot_ray.global_transform.basis.z).normalized()
	var end_p: Vector3 = _shoot_ray.get_collision_point() if _shoot_ray.is_colliding() else (muzzle_p + aim_fwd * 52.0)
	PlayerCombatHelper.spawn_bullet_tracer(self, muzzle_p, end_p, has_sil)
	if not _shoot_ray.is_colliding():
		return
	var point: Vector3 = _shoot_ray.get_collision_point()
	var collider: Object = _shoot_ray.get_collider()
	var dir: Vector3 = (_shoot_ray.global_transform.basis.z * -1.0).normalized()
	var aim_err: float = GameState.body_status.aim_spread_rad() if GameState.body_status != null else 0.0
	if aim_err > 0.0005:
		dir = (dir + Vector3(
			randf_range(-aim_err, aim_err),
			randf_range(-aim_err, aim_err),
			randf_range(-aim_err, aim_err))).normalized()
	var damage: float = float(weapon["damage"]) * (special_ability.damage_multiplier(false) if special_ability != null else 1.0)
	if collider != null and collider.has_meta(&"destructible_glass"):
		var gp := collider.get_meta(&"destructible_glass") as DestructibleGlassPane
		if gp != null:
			gp.damage_glass(damage, point, dir)
			if gp.state == DestructibleGlassPane.State.SHATTERED:
				_shoot_ray.force_raycast_update()
				if not _shoot_ray.is_colliding():
					return
				point = _shoot_ray.get_collision_point()
				collider = _shoot_ray.get_collider()
			else:
				return
	if collider != null and collider.has_meta(&"vehicle_tire_idx"):
		var vds := collider.get_meta(&"vehicle_damage_sys") as VehicleDamageSystem
		var widx: int = int(collider.get_meta(&"vehicle_tire_idx"))
		if vds != null:
			vds.damage_tire(widx, damage, point, dir)
			GameState.report_crime_event(6.0, point)
			return
	if not (collider is Area3D):
		_spawn_impact_mark(point, _shoot_ray.get_collision_normal(), collider)
	var hit_target: Object = collider
	var hit_bone: Variant = &""
	if hit_target != null and not hit_target.has_method("apply_hit") and hit_target.has_meta(&"owner_actor"):
		var own: Variant = hit_target.get_meta(&"owner_actor")
		hit_bone = hit_target.get_meta(&"bone", &"")
		if own is Object and is_instance_valid(own) and (own as Object).has_method("apply_hit"):
			hit_target = own as Object
	if hit_target != null and hit_target.has_method("apply_hit"):
		var shots: int = 6 if weapon_id == "shotgun" else 1
		if special_ability != null:
			special_ability.add_energy(10.0)
		for s in shots:
			var spread_dir: Vector3 = dir
			if shots > 1:
				spread_dir = (dir + Vector3(randf_range(-0.06, 0.06), randf_range(-0.06, 0.06), randf_range(-0.06, 0.06))).normalized()
			hit_target.call("apply_hit", {
				"damage": damage / float(shots),
				"position": point,
				"direction": spread_dir,
				"source": StringName(weapon_id),
				"dismember": randf() < float(weapon["dismember_chance"]),
				"attacker": self,
				"bone": hit_bone,
			})
	elif collider != null and collider.has_meta(&"apply_hit_proxy"):
		(collider.get_meta(&"apply_hit_proxy") as Callable).call()
	elif collider is RigidBody3D:
		(collider as RigidBody3D).apply_impulse(dir * float(weapon["damage"]) * 0.6, point - (collider as Node3D).global_position)


## Einschlagmarke & Muendungsblitz (Decal-Ring-Buffer).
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
	PlayerCombatHelper.spawn_impact_mark(point, normal, collider, fire_system, _spark_particles)


func _melee_hit(weapon: Dictionary) -> void:
	PlayerCombatHelper.execute_melee_hit(self, camera, weapon, special_ability)


func _has_witness_nearby(radius: float) -> bool:
	return PlayerCombatHelper.has_police_witness_nearby(self, radius)


func pickup_canister() -> bool:
	fuel_canisters += 1
	play_action("loot_pickup", 0.7)
	AudioDirector.play_at(&"canister_pickup", global_position, 0.62, 1.05)
	return true


func pickup_alcohol() -> bool:
	alcohol_bottles += 1
	play_action("loot_pickup", 0.7)
	AudioDirector.play_at(&"bottle_uncork", global_position, 0.58, 1.08)
	return true


func apply_hit(info: Dictionary) -> void:
	if current_vehicle != null:
		if current_vehicle.has_method("apply_hit"):
			current_vehicle.call("apply_hit", info)
		return
	if urination != null:
		urination.cancel()
	var eff_info: Dictionary = melee_combat.absorb_incoming_hit(info) if melee_combat != null else info
	if hostage_system != null:
		eff_info = hostage_system.intercept_incoming_shot(eff_info)
	var raw_dmg: float = float(eff_info.get("damage", 0.0))
	if raw_dmg <= 0.001:
		return
	var src: String = String(info.get("source", ""))
	var armor: float = GameState.wardrobe.melee_armor() if (src in ["fists", "machete", "shovel", "bottle", "pipe", "melee", "faction"] and GameState.wardrobe != null) else 0.0
	var pain_mult: float = GameState.body_status.damage_taken_multiplier() if GameState.body_status != null else 1.0
	var sa_mult: float = special_ability.incoming_damage_multiplier() if special_ability != null else 1.0
	var damage: float = raw_dmg * (1.0 - armor) * pain_mult * sa_mult
	PlayerCombatHelper.apply_player_hit_zone(info, armor, global_position.y)
	health -= damage
	if _spieler_modell != null and _spieler_modell.face != null:
		_spieler_modell.face.trigger_pain(0.65, info.get("direction", Vector3.BACK))
	if health <= 0.0:
		health = 0.0
		GameState.player_died.emit()
		died.emit()
		if GameState.inventory != null:
			GameState.inventory.confiscate_street_risk(0.30)
		if GameState.loot_inventory != null:
			GameState.loot_inventory.confiscate_street_items(0.35)
		if GameState.body_status != null:
			GameState.body_status.rest_in_safehouse()
		if GameState.heat != null:
			GameState.heat.reset()
		GameState.set_wanted(0)
		health = max_health
		velocity = Vector3.ZERO
		_buzz_phase = 0.0
		if camera != null:
			camera.rotation.z = 0.0
		var respawn_pos: Vector3 = WorldBuilder.player_spawn()
		if GameState.safehouses != null and not GameState.safehouses.active_id.is_empty() \
				and GameState.safehouses.active_id != "sh_alex_unterschlupf":
			respawn_pos = GameState.safehouses.door_world_pos(GameState.safehouses.active_id)
		global_position = respawn_pos
		GameState.rpg_state_changed.emit()


func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)


func trigger_swear(style_id: String = "") -> Dictionary:
	if swear_system == null:
		return {"ok": false}
	var res: Dictionary = swear_system.perform_swear(style_id)
	if bool(res.get("ok", false)) and _hud != null and _hud.has_method("show_toast"):
		var loot: int = int(res.get("loot_eur", 0))
		if loot > 0:
			_hud.call("show_toast", "Passant eingeschüchtert: +%d EUR!" % loot, 2.2)
		elif int(res.get("police_wanted", 0)) > 0:
			_hud.call("show_toast", "Beamtenbeleidigung! Fahndung ausgelöst!", 2.2)
		elif int(res.get("police_warned", 0)) > 0:
			_hud.call("show_toast", "Polizei verwarnt dich — noch einmal gibt's Fahndung!", 2.2)
	return res


func _handle_swear_and_wheels(delta: float) -> void:
	if InputMap.has_action(&"swear_taunt"):
		if Input.is_action_pressed(&"swear_taunt"):
			_swear_hold_t += delta
			if _swear_hold_t >= 0.22 and not _swear_wheel_opened and _hud != null and _hud.has_method("open_swear_wheel"):
				_swear_wheel_opened = true
				_hud.call("open_swear_wheel")
		elif Input.is_action_just_released(&"swear_taunt"):
			if _swear_wheel_opened and _hud != null and _hud.has_method("close_swear_wheel"):
				_hud.call("close_swear_wheel", true)
			elif _swear_hold_t > 0.0:
				trigger_swear()
			_swear_hold_t = 0.0
			_swear_wheel_opened = false
	if InputMap.has_action(&"weapon_wheel") and _hud != null:
		if Input.is_action_just_pressed(&"weapon_wheel") and _hud.has_method("open_weapon_wheel"):
			_hud.call("open_weapon_wheel")
		elif Input.is_action_just_released(&"weapon_wheel") and _hud.has_method("close_weapon_wheel"):
			_hud.call("close_weapon_wheel", true)

