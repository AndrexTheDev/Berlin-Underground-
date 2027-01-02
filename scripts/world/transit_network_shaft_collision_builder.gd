class_name TransitNetworkShaftCollisionBuilder
extends RefCounted
## Baut einen Schachtkoerper und seine Rampen-, Gang- und Wandkollision.


const TransitNetworkShaftWallCollisionBuilder := preload(
	"res://scripts/world/transit_network_shaft_wall_collision_builder.gd")
const TransitNetworkShaftApproachCollisionBuilder := preload(
	"res://scripts/world/transit_network_shaft_approach_collision_builder.gd")

## Erzeugt den Jolt-Body fuer einen Schacht und gibt das erreichte Gangziel zurueck.
static func build_shaft_collision(network: TransitNetwork,
		x: float, z: float, depth: float, run: float,
		entrance_x: float, landing_len: float, end_x: float,
		target: Dictionary = {}) -> Vector2:
	var body := StaticBody3D.new()
	network._serial += 1
	# Dreistellig: `find_children` sortiert NACH NAMEN, "ShaftBody_10" kaeme
	# sonst vor "ShaftBody_2" und jeder Index-Check landet am falschen
	# Schacht (gemessen: Gang-Kollision beim falschen Body gesucht).
	body.name = "ShaftBody_%03d" % network._serial
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(x, 0.0, z)
	# a-b) Rampe und Podest werden vor Gang- und Wandkollision hinzugefuegt.
	TransitNetworkShaftApproachCollisionBuilder.build_approach_collisions(
		body, entrance_x, run, depth, landing_len)
	# c) Verbindungsgang ZUERST: die Wand auf dieser Seite braucht eine
	#    Oeffnung, und die Richtung ergibt sich aus dem Gangziel.
	var reached := Vector2.INF
	if not target.is_empty():
		reached = network._connect_shaft_to_platform(body, x, z, depth, run, entrance_x,
			landing_len, target)
	TransitNetworkShaftWallCollisionBuilder.build_wall_collisions(
		body, entrance_x, run, depth, end_x, reached, network._last_route)
	network._root.add_child(body)
	network.built_nodes += 1
	return reached
