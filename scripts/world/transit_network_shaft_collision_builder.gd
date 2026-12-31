class_name TransitNetworkShaftCollisionBuilder
extends RefCounted
## Baut einen Schachtkoerper und seine Rampen-, Gang- und Wandkollision.


const TransitNetworkShaftWallCollisionBuilder := preload(
	"res://scripts/world/transit_network_shaft_wall_collision_builder.gd")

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
	# a) Rampe: die Oberkante ist eine Gerade von der Strasse (0) bis auf
	#    Bahnsteigniveau (-depth). `RAMP_SLOPE` 0,34 entspricht 18,8 Grad — weit
	#    unter `floor_max_angle` (45 Grad), also rauf UND runter begehbar.
	var sy: float = 0.0
	var ey: float = -depth
	var theta: float = atan2(ey - sy, run)
	# 1,6 m Uebermass: die 0,4 m dicke Platte endet sonst 0,9 m vor dem Podest
	# (gemessen: Sohle -8,90 bei x+28, Podest beginnt erst bei x+28,5 — der
	# Spieler blieb dort mit dem Kopf unter dem Gangdach haengen).
	var chord: float = sqrt(run * run + depth * depth) + 0.6
	var mid := Vector2(entrance_x + run * 0.5, (sy + ey) * 0.5)
	# Schraege Flaeche um 0,2 m entlang der Flaechennormale nach unten schieben,
	# damit die OBERKANTE der Box auf der Geraden liegt.
	var normal := Vector2(-sin(theta), cos(theta))
	# Die Platte um 1,0 m nach UNTEN verlaengern (nicht nach oben — das
	# verschliesst den Strasseneingang), damit sie ohne Luecke auf dem Podest
	# aufliegt. Vorher endete sie 0,9 m davor.
	var down := Vector2(cos(theta), sin(theta)) * 0.5
	var ramp := CollisionShape3D.new()
	var ramp_box := BoxShape3D.new()
	ramp_box.size = Vector3(chord + 1.0, 0.4, TransitNetwork.SHAFT_WIDTH)
	ramp.shape = ramp_box
	ramp.position = Vector3(mid.x - normal.x * 0.2 + down.x,
		mid.y - normal.y * 0.2 + down.y, 0.0)
	ramp.rotation.z = theta
	body.add_child(ramp)
	# b) Podest am Fuss des Laufs, Oberkante exakt auf Bahnsteigniveau.
	var landing_shape := CollisionShape3D.new()
	var landing_box := BoxShape3D.new()
	# Deckel des Schachts: 0,4 m dick, Oberkante auf Bahnsteigniveau. Der
	# Verbindungsgang liegt auf DEMSELBEN Niveau und braucht eine Oeffnung —
	# sonst deckt der Deckel ihn zu (gemessen: Koerper blieb bei y = -2,1
	# stehen, weil der Gangboden unter dem Podestboden lag).
	# Podest in GANZER Gangbreite: hier wird gewendet (Rampe kommt aus +X,
	# der Gang geht nach +-Z).
	landing_box.size = Vector3(landing_len + 0.6, 0.4,
		TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0)
	landing_shape.shape = landing_box
	landing_shape.position = Vector3(entrance_x + run + landing_len * 0.5, -depth - 0.2, 0.0)
	body.add_child(landing_shape)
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
