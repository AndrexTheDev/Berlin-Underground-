class_name TransitNetworkShaftGeometryBuilder
extends RefCounted
## Baut Schachtgraben-Visuals und die zugehoerige Jolt-Kollision.


## Erzeugt den Schachtgraben, seine visuellen Batches und den Jolt-Koerper.
static func build_shaft_geometry(network: TransitNetwork,
		x: float, z: float, depth: float, kind: String,
		line: String, target: Dictionary = {}) -> Vector2:
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var steps: int = int(ceil(depth / TransitNetwork.STEP_HEIGHT))
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var end_x: float = entrance_x + run + landing_len
	# --- Aussparung in der Strassenkollision ---------------------------------
	# Sie beginnt EXAKT an der Oberkante der Rampe: sonst liegt zwischen
	# Buergersteig und Rampenanfang ein Loch ohne Boden.
	if network.carve_ground:
		network.carve_rects.append(Rect2(
			Vector2(x + entrance_x, z - TransitNetwork.SHAFT_HALF_WIDTH),
			Vector2(end_x - entrance_x + 0.4, TransitNetwork.SHAFT_HALF_WIDTH * 2.0)))
	# --- Sichtbare Geometrie -------------------------------------------------
	if network.build_visuals:
		var step_len: float = run / float(maxi(steps, 1))
		for i in steps:
			var step_xf := Transform3D(Basis.IDENTITY,
				Vector3(x + entrance_x + step_len * (float(i) + 0.5),
					-depth * (float(i) + 0.5) / float(maxi(steps, 1)), z))
			if kind == "escalator":
				network._escalator_xforms.append(step_xf)
			else:
				network._step_xforms.append(step_xf)
		# Grabenwaende links und rechts.
		for side: float in [-1.0, 1.0]:
			network._wall_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + (end_x + TransitNetwork.SHAFT_HALF_WIDTH) * 0.5, -depth * 0.5,
					z + side * (TransitNetwork.SHAFT_HALF_WIDTH + 0.15))))
		# Markierung auf der Strasse: sonst findet man den Zugang nicht.
		network._cap_xforms.append(Transform3D(Basis.IDENTITY,
			Vector3(x + entrance_x - 1.2, 0.05, z)))
		if kind == "lift":
			network._lift_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + entrance_x - 1.2, 0.55, z)))
			network._built_visuals += 1
		network._built_visuals += steps + 3
	if not network.build_collision:
		return Vector2.INF
	# --- Kollision: EIN StaticBody pro Schacht -------------------------------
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
	# c2) Zwei Waenden links und rechts (mit leichtem Ueberlapp nach oben, damit
	#     man nicht ueber die Kante in den Graben faellt).
	# Die Wand auf der Gangseite bekommt eine Oeffnung (sonst laeuft man gegen
	# sie: gemessen blieb der Koerper bei -6,95 stehen, Wandoberkante -6,20).
	for side: float in [-1.0, 1.0]:
		# Der Gang verlaesst das Podest in Richtung seines ERSTEN Schenkels.
		# Geht er nach +-z, muss die Wand auf dieser Seite einen Durchlass haben
		# (sonst laeuft man gegen sie: gemessen blieb der Koerper bei -6,95
		# stehen). Geht er nach +x (durch die Stirnwand, Schlitz s. u.), bleiben
		# BEIDE Seitenwaende zu — sonst faellt der Spieler seitlich in den
		# Graben, wo gar kein Gang ist.
		#
		# Frueher stand hier eine Pruefung gegen das GangENDE. Seit der Gang
		# einen Knick haben darf, entscheidet der erste Schenkel.
		var opened: bool = false
		if reached != Vector2.INF and not network._last_route.is_empty():
			var erster: Vector2 = network._last_route[1] - network._last_route[0] if network._last_route.size() >= 2 \
				else Vector2.ZERO
			if absf(erster.x) < absf(erster.y):
				opened = signf(erster.y) == side
		var wall := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		if opened:
			# Vor der Muendung: Wand bleibt. Ab der Muendung: kein Wandstueck
			# mehr, damit der Gang nach +-Z offen ist.
			# Schnitt erst HINTER dem Rampenende: sonst fehlt die Wand
			# mitten im Abstieg und man faellt seitlich in den Graben.
			# Wandhoehe = Graben+Tiefe, Oberkante GENAU auf Strassenniveau.
			#
			# Vorher war die Wand `depth + 1.2` hoch und sass bei
			# `-depth * 0.5 + 0.6` — ihre Oberkante lag damit **1,2 m ueber**
			# der Strasse. Der Spieler lief oben auf der 0,3 m breiten
			# Wandkrone ueber den Graben, statt die Rampe hinunterzugehen
			# (gemessen: y = 1,08 ueber die ganze Grabenbreite, "Rampe fuehrt
			# unter die Strasse" 0,00 statt -2,5).
			var cut: float = entrance_x + run + 0.2
			wall_box.size = Vector3(cut, depth, 0.3)
			wall.position = Vector3(cut * 0.5, -depth * 0.5,
				side * (TransitNetwork.SHAFT_HALF_WIDTH + 0.15))
		else:
			wall_box.size = Vector3(end_x + TransitNetwork.SHAFT_HALF_WIDTH + 8.0, depth, 0.3)
			wall.position = Vector3((end_x + TransitNetwork.SHAFT_HALF_WIDTH) * 0.5,
				-depth * 0.5, side * (TransitNetwork.SHAFT_HALF_WIDTH + 0.15))
		wall.shape = wall_box
		body.add_child(wall)
	# e) Stirnwand am Ende des Podests. Sie bleibt AUCH mit Gang: der Gang geht
	#    seitlich ab, die Wand faengt den Weg nach +X ab. Ohne sie lief der
	#    Spieler ueber das Podestende hinaus und fiel neben dem Gang in die
	#    Tiefe (gemessen: y = -11,2 sechzehn Frames nach dem Rampenfuss).
	# Die Stirnwand bekommt einen SCHLITZ auf Gangniveau, wenn der Gang genau
	# hier abgeht. Sie steht bei `end_x + 0.4` und reicht 6,2 m hoch — ohne
	# Schlitz verschliesst sie die Muendung vollstaendig: gemessen
	# (2026-12-01) blieb der Koerper bei y = -4,10 am Rampenfuss stehen,
	# obwohl Podest und Gang beide auf -5,2 lagen. Der Gang liegt hinter der
	# Wand, nicht daneben.
	#
	# Der Schlitz ist so breit wie der Gang und laesst 0,6 m Wand oben stehen
	# (sonst faellt der Spieler ueber die Kante nach draussen).
	# Der Schlitz ist immer noetig, wenn ein Gang existiert: die Strecke beginnt
	# am Podestende `foot = end_x`, die Stirnwand steht bei `end_x + 0.4` und
	# reicht 6,2 m hoch. Ohne Schlitz verschliesst sie die Muendung komplett —
	# gemessen (2026-12-01) blieb der Koerper bei y = -4,10 am Rampenfuss
	# stehen, obwohl Podest und Gang beide auf -5,2 lagen.
	#
	# Frueher stand hier eine Winkelpruefung gegen `reached` (dem GangENDE).
	# Seit der Gang einen Knick haben darf, sagt das Ende nichts mehr ueber die
	# Muendung aus — der erste Schenkel beginnt immer am Podestende.
	var slit: bool = reached != Vector2.INF
	if slit:
		# Unterer Teil: die Wand unter dem Gangboden bleibt dicht.
		var below := CollisionShape3D.new()
		var below_box := BoxShape3D.new()
		below_box.size = Vector3(0.4, 1.2, TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0 + 0.6)
		below.shape = below_box
		below.position = Vector3(end_x + 0.4, -depth - 0.6, 0.0)
		body.add_child(below)
		# Oberer Teil: ueber der Durchgangshoehe.
		var above := CollisionShape3D.new()
		var above_box := BoxShape3D.new()
		above_box.size = Vector3(0.4, depth + 1.2 - TransitNetwork.GANG_HEIGHT - 0.4,
			TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0 + 0.6)
		above.shape = above_box
		above.position = Vector3(end_x + 0.4,
			-depth * 0.5 + 0.6 + (depth + 1.2 - TransitNetwork.GANG_HEIGHT - 0.4) * 0.5, 0.0)
		body.add_child(above)
	else:
		var end_wall := CollisionShape3D.new()
		var end_box := BoxShape3D.new()
		end_box.size = Vector3(0.4, depth + 1.2, TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0 + 0.6)
		end_wall.shape = end_box
		end_wall.position = Vector3(end_x + 0.4, -depth * 0.5 + 0.6, 0.0)
		body.add_child(end_wall)
	network._root.add_child(body)
	network.built_nodes += 1
	return reached
