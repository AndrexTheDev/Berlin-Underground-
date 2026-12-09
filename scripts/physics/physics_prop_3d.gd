class_name PhysicsProp3D
extends RigidBody3D
## Half-Life-2-artiges Straßenobjekt.
##
## Features:
##  * Vollwertiger RigidBody3D mit Jolt (Layer 2: PhysicsProps_HL2).
##  * Impulsabhängige Aufprall-Sounds über einen gemeinsamen Sample-Pool
##    (kein AudioStreamPlayer pro Objekt -> kein Node-Overhead bei 300+ Props).
##  * Automatische Physik-"Einschläferung" bei Ruhe (Sleep) — wichtig fuer iGPU/8GB.
##  * Trägt Metadaten (Masse-Klasse, Material-Hint) für Propan-Kettenreaktionen.

signal thrown_by_player(prop: PhysicsProp3D)

@export var prop_id: StringName = &"crate"
@export var material_hint: StringName = &"wood"          # wood | metal | concrete | plastic | glass
@export var mass_class: StringName = &"medium"            # light | medium | heavy
@export var impact_sound_threshold: float = 1.6           # m/s rel. Aufprallgeschwindigkeit
@export var explosive: bool = false
@export var explosive_radius: float = 4.5
@export var explosive_damage: float = 120.0

## Wird vom GravityCarryComponent gesetzt, während das Objekt getragen wird.
var carried: bool = false
var last_impulse_speed: float = 0.0

var _impact_lock: float = 0.0
## Struktur-HP. Bewusst grob: Props sind keine Kaempfer, sie sollen nur auf
## Feuer und Explosionen reagieren. Schwere Props halten mehr aus.
var _max_hp: float = 0.0
var _hp: float = 0.0
var _hit_flash_left: float = 0.0
var _original_layers: int = 1


func _ready() -> void:
	add_to_group(&"physics_props")
	# HP mal Material und Masse: ein Stuhl (6 kg, Kunststoff) ist nach ~1 s im
	# Feuer weg, ein Metallfass (34 kg) braucht laenger.
	_max_hp = 40.0 + mass * 3.0
	if material_hint == &"metal":
		_max_hp *= 2.0
	_hp = _max_hp
	# HL2-Props kollidieren nie mit Ragdoll-Knochen (Layer 4) oder Charakterkapseln (3)?
	# -> Doch, sie sollen Charaktere treffen, aber Ragdolls nicht durch extreme Impulse zerlegen.
	collision_layer = 1 << 1  # Layer 2
	collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4)  # Static, Props, Characters, Vehicles
	_original_layers = collision_layer
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = true
	if body_entered.is_connected(_on_body_entered) == false:
		body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _impact_lock > 0.0:
		_impact_lock -= delta


func get_impact_force() -> float:
	return last_impulse_speed


## Interaktion (E) auf diesem Prop. Props koennen ein Callable im Meta
## `on_interact` tragen (z. B. der Benzinkanister, der den Vorrat auffuellt).
func on_interact(who: Node3D) -> void:
	var handler: Variant = get_meta(&"on_interact", null)
	if handler is Callable and (handler as Callable).is_valid():
		(handler as Callable).call(who)


## Schaden ueber die GEMEINSAME Schnittstelle, die auch NPCs und der Spieler
## benutzen (`apply_hit` mit Dictionary). Props hatten sie bisher nicht: sie
## hatten keine HP, waren also gegen Feuer immun. Ein Holzstuhl auf einer
## Benzinspur muss aber verschmoren.
##
## Bewusst minimal: kein neues Schadenssystem, keine Trefferzonen. Ein Prop
## „stirbt", indem er zerfaellt (kleine Gibs ueber den vorhandenen GorePool) —
## dieselbe Optik wie ein getroffener Holzgegenstand in HL2.
func apply_hit(info: Dictionary) -> void:
	if _hp <= 0.0:
		return
	var damage: float = float(info.get("damage", 0.0))
	if damage <= 0.0:
		return
	_hp -= damage
	_hit_flash_left = 0.12
	if _hp > 0.0:
		return
	# Zerfallen: Masse, Material und Position reichen dem GorePool.
	AudioDirector.play_impact(material_hint, global_position, 0.7)
	for i in 3:
		var offset := Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.3), randf_range(-0.2, 0.2))
		GorePool.spawn_decal(global_position + offset, Vector3.UP, randf_range(0.25, 0.45),
			Color(0.18, 0.16, 0.14, 0.7))
	queue_free()


## Strukturzustand: 1.0 = heil, 0.0 = zerfallen. Fuer Tests und Feuer.
func health_fraction() -> float:
	return clampf(_hp / maxf(_max_hp, 1.0), 0.0, 1.0)


## Vom Spieler geworfen/getreten: markiert Prop als Projektil fuer Schadensberechnung.
func launch(impulse: Vector3) -> void:
	apply_central_impulse(impulse)
	last_impulse_speed = impulse.length() / maxf(mass, 0.1)
	if last_impulse_speed > 8.0:
		thrown_by_player.emit(self)


func _on_body_entered(other: Node) -> void:
	if _impact_lock > 0.0:
		return
	var speed: float = linear_velocity.length()
	if speed < impact_sound_threshold:
		return
	_impact_lock = 0.08
	last_impulse_speed = speed * mass
	var energy: float = speed * speed * mass
	AudioDirector.play_impact(material_hint, global_position, clampf(energy / 220.0, 0.15, 1.0))
	if explosive and energy > 900.0:
		_explode()
		return
	# Schneller, vom Spieler geworfener Prop verletzt Charaktere (HL2/GTA6 Wurfobjekt).
	if speed > 6.2 and other is CharacterBody3D and other.has_method("apply_hit"):
		var target: CharacterBody3D = other
		var thrower: Node = get_meta(&"thrown_by", null) as Node
		if thrower != null and target == thrower:
			return
		var dmg_scale: float = 4.2 if speed > 10.0 else 2.8
		target.call("apply_hit", {
			"damage": speed * dmg_scale * clampf(mass / 10.0, 0.45, 3.2),
			"position": global_position,
			"direction": linear_velocity.normalized(),
			"source": &"prop_impact",
			"dismember": false,
			"attacker": thrower,
		})
		if speed > 9.5 and target.has_method("stun"):
			target.call("stun", 1.8, linear_velocity.normalized())


func _explode() -> void:
	if not explosive:
		return
	explosive = false  # nur einmal
	AudioDirector.play_impact(&"explosion", global_position, 1.0)
	var space := get_world_3d().direct_space_state
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = explosive_radius
	params.shape = sphere
	params.transform = global_transform
	params.collide_with_bodies = true
	params.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 3) | (1 << 4)
	var hits: Array[Dictionary] = space.intersect_shape(params, 24)
	for hit: Dictionary in hits:
		var node: Object = hit.get("collider")
		if node == null or node == self:
			continue
		var to_target: Vector3 = (node as Node3D).global_position - global_position
		var falloff: float = clampf(1.0 - to_target.length() / explosive_radius, 0.15, 1.0)
		if node.has_method("apply_hit"):
			node.call("apply_hit", {
				"damage": explosive_damage * falloff,
				"position": global_position,
				"direction": to_target.normalized(),
				"source": &"explosion",
				"dismember": falloff > 0.5,
			})
		elif node is RigidBody3D:
			(node as RigidBody3D).apply_central_impulse(to_target.normalized() * 55.0 * falloff)
	queue_free()


## Setzt die Kollisionsebenen zurueck (z. B. nach Tragen).
func restore_layers() -> void:
	collision_layer = _original_layers
