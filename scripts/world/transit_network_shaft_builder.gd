class_name TransitNetworkShaftBuilder
extends RefCounted
## Baut Zugangsschaechte, Rampen und Verbindungsgang-Kollision.

const TransitNetworkGangRouteHelper := preload(
	"res://scripts/world/transit_network_gang_route_helper.gd")


## Baut die Schaechte im gewaehlten Radius und verbindet erreichbare Bahnsteige.
static func build_shafts(network: TransitNetwork, stops: Array,
		center: Vector2 = Vector2.INF, only_new: bool = false) -> int:
	var built: int = 0
	# Erst ALLE Zugaenge im Radius sammeln, dann bauen. Die Gangpruefung
	# braucht die vollstaendige Liste, sonst sieht sie nur die schon
	# gebauten Schaechte (s. `network._all_shafts`).
	if not only_new:
		network._all_shafts.clear()
		for entry in stops:
			if not entry is Dictionary:
				continue
			var stop: Dictionary = entry
			if not TransitNetwork.SHAFT_KINDS.has(String(stop.get("kind", ""))):
				continue
			if int(stop.get("level", 0)) < 0:
				continue
			var px: float = float(stop.get("x", 0.0))
			var pz: float = float(stop.get("z", 0.0))
			if center != Vector2.INF and Vector2(px, pz).distance_to(center) > TransitNetwork.BUILD_RADIUS:
				continue
			network._all_shafts.append(Vector2(px, pz))
	for entry in stops:
		if not entry is Dictionary:
			continue
		var stop: Dictionary = entry
		var kind: String = String(stop.get("kind", ""))
		if not TransitNetwork.SHAFT_KINDS.has(kind):
			continue
		if int(stop.get("level", 0)) < 0:
			continue  # schon unter der Erde
		var x: float = float(stop.get("x", 0.0))
		var z: float = float(stop.get("z", 0.0))
		# Nur im Bauradius um den Spieler — sonst 8 024 Schaechte auf einmal.
		if center != Vector2.INF and Vector2(x, z).distance_to(center) > TransitNetwork.BUILD_RADIUS:
			continue
		# Schon gebaut? Der Schluessel ist die Position, nicht die ID: der
		# Datensatz enthaelt denselben Zugang teils mehrfach (79 Duplikate).
		var key := Vector2i(roundi(x), roundi(z))
		if only_new and network._built_keys.has(key):
			continue
		network._built_keys[key] = true
		# Tiefe des naechsten Bahnsteigs dieser Linie (sonst Standardtiefe).
		var depth: float = TransitNetwork.TUNNEL_DEPTH
		var line: String = String(stop.get("line", ""))
		# Der Bahnsteig, zu dem dieser Zugang gehoert: seine Achse braucht der
		# Verbindungsgang. Ohne Achse bleibt `target` leer und der Zugang endet
		# wie bisher auf einem Podest ohne Anschluss.
		#
		# Gewaehlt wird der NAECHSTE ERREICHBARE Bahnsteig, nicht der naechste.
		# Der Unterschied ist gross: die Achse ist 120 m lang und liegt mittig
		# zur Gleismitte, der naechste Punkt darauf also oft seitlich hinter dem
		# Zugang — dort ist kein Gang baubar, waehrend ein 30 m weiterer
		# Bahnsteig derselben Linie eine gerade Verbindung erlaubt. Gemessen im
		# Modell (2026-12-01): 23 -> 30 Gaenge allein durch diese Wahl.
		var target: Dictionary = {}
		var candidates: Array[Dictionary] = []
		# Zugaenge ohne Linienangabe (`kind` access/stairs) gibt es haeufig —
		# 111 der 329 Punkte. Sie wurden vorher GAR nicht verbunden, weil die
		# Schleife sie mit `line != ""` ausschloss (gemessen: 0 Gaenge bei 171
		# Schaechten). Ohne Linie zaehlt nur die Naehe.
		for record: Dictionary in network.platforms:
			if line != "" and String(record["line"]) != line:
				continue
			var target_center: Vector2 = record["center"]
			if target_center.distance_to(Vector2(x, z)) < TransitNetwork.ACCESS_MAX_DISTANCE:
				candidates.append(record)
		candidates.sort_custom(func(p1: Dictionary, p2: Dictionary) -> bool:
			return (p1["center"] as Vector2).distance_to(Vector2(x, z)) \
				< (p2["center"] as Vector2).distance_to(Vector2(x, z)))
		# Die Tiefe kommt vom gewaehlten Bahnsteig: ein 5 m tiefer Zugang
		# braucht eine 14,7-m-Rampe, ein 9 m tiefer eine 26,5-m. Mit der festen
		# Standardtiefe 9,0 sass die Rampe bei flachen Stationen zu lang und der
		# Rampenfuss zu weit vom Bahnsteig weg (gemessen im Modell: Variante
		# "echte Tiefe" aendert die Zahl der baubaren Gaenge nicht, macht die
		# Gaenge aber kuerzer und die Geometrie ehrlich).
		# Der Reihe nach probieren, bis einer baubar ist. Gebaut wird nur EINMAL:
		# `network._build_shaft_geometry` legt den Koerper an, eine Fehlprobe darf das
		# nicht. Deshalb wird die Route vorher geprueft und der Koerper erst mit
		# dem Bahnsteig gebaut, der tatsaechlich passt.
		var reached: Vector2 = Vector2.INF
		network._last_route = []
		# GENAU EINMAL bauen. `network._build_shaft_geometry` legt den Koerper an, bevor
		# der Gang geprueft wird — ein zweiter Aufruf im Fallback haengt einen
		# zweiten Koerper an denselben Zugang. Gemessen (2026-12-01): 519 statt
		# 510 Bodies und 219 statt 208 Aussparungen, weil 11 Zugaenge doppelt
		# gebaut wurden, deren Bahnsteig im Vorfilter passte, im Bau aber nicht.
		var gebaut: bool = false
		for cand: Dictionary in candidates:
			var cand_depth: float = float(cand["depth"])
			var cand_run: float = maxf(cand_depth / TransitNetwork.RAMP_SLOPE, 4.0)
			var cand_foot := Vector2(x + TransitNetwork.SHAFT_HALF_WIDTH + 0.6 + cand_run + 2.4, z)
			if network._shortest_gang_route(cand_foot, cand["a"], cand["b"], x, z,
					TransitNetwork.SHAFT_HALF_WIDTH + 0.6 + cand_run + 2.4).size() < 2:
				continue
			target = cand
			depth = cand_depth
			reached = network._build_shaft_geometry(x, z, depth, kind, line, target)
			gebaut = true
			break
		if not gebaut:
			# Kein Bahnsteig in Reichweite ODER keiner davon erreichbar: der
			# Zugang wird trotzdem gebaut, sonst fehlt der Abstieg ganz. Er en-
			# det dann auf einem Podest ohne Gang.
			reached = network._build_shaft_geometry(x, z, depth, kind, line, {})
		network.gang_targets.append(reached)
		network.gang_legs.append(network._last_route.duplicate())
		network.shafts += 1
		built += 1
		network.shaft_positions.append({
			"position": Vector2(x, z), "kind": kind, "line": line, "depth": depth,
			"platform": network._platform_label(target),
		})
	return built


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
		reached = TransitNetworkShaftBuilder.connect_shaft_to_platform(network, body, x, z, depth, run, entrance_x,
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


## Kompatibilitaetsfassade fuer die Zugangshindernispruefung.
static func point_blocked(network: TransitNetwork, p: Vector2, self_pos: Vector2) -> bool:
	return TransitNetworkGangRouteHelper.point_blocked(network, p, self_pos)


## Kompatibilitaetsfassade fuer die kuerzeste zulaessige Gangroute.
static func shortest_gang_route(network: TransitNetwork,
		foot: Vector2, a: Vector2, b: Vector2, x: float,
		z: float, end_x: float) -> Array[Vector2]:
	return TransitNetworkGangRouteHelper.shortest_gang_route(
		network, foot, a, b, x, z, end_x)


## Kompatibilitaetsfassade fuer die Streckenpruefung.
static func route_free(network: TransitNetwork, from: Vector2,
		to: Vector2, self_pos: Vector2) -> bool:
	return TransitNetworkGangRouteHelper.route_free(network, from, to, self_pos)


## Verbindet das Podest mit der naechsten erreichbaren Bahnsteigachse.
static func connect_shaft_to_platform(network: TransitNetwork,
		body: StaticBody3D, x: float, z: float, depth: float, run: float,
		entrance_x: float, landing_len: float, target: Dictionary) -> Vector2:
	var a: Vector2 = target["a"]
	var b: Vector2 = target["b"]
	# Muendung am HINTEREN Rand des Podests. Lag sie auf der Rampe oder am
	# Rampenfuss, hing das Gangdach (Unterkante -depth + 2,4) ueber dem
	# Abstieg und der Spieler blieb mit dem Kopf haengen (gemessen: y = -7,25
	# auf der Rampe, Kopf bei -6,35, Dachunterkante -6,60).
	var foot := Vector2(x + entrance_x + run + landing_len, z)
	# Der Gang darf nur NACH VORN zeigen. `foot` liegt am hinteren Podestrand;
	# liegt der Bahnsteig westlich davon, laeuft der Gang ueber den Schacht
	# zurueck. Gemessen (2026-12-01): 28 von 95 Gaengen taten das, und der
	# Koerper kam 1,0 m weit — Wand `x -4,0..30,4` lag direkt auf dem Boden.
	#
	# Deshalb: erst pruefen, ob es ueberhaupt einen erreichbaren Punkt gibt,
	# dann die KURZESTE zulaessige Verbindung nehmen. Ein Knick hinter der
	# Stirnwand ist erlaubt (der Gang umrundet dann den eigenen Graben) —
	# ohne ihn blieben von 208 Zugaengen nur 23 mit Anschluss, mit ihm sind
	# es rund doppelt so viele (gemessen im Modell: 23 -> 51).
	var route: Array[Vector2] = network._shortest_gang_route(foot, a, b, x, z,
		entrance_x + run + landing_len)
	if route.size() < 2:
		network.shaft_without_gang += 1
		return Vector2.INF
	var mid_dir: Vector2 = route[1] - route[0]
	# Kein Gang ohne Bahnsteigkante in Reichweite (Aufrufer begrenzt zusaetzlich).
	if mid_dir.length() < 1.0 or mid_dir.length() > TransitNetwork.GANG_MAX_LENGTH:
		network.shaft_without_gang += 1
		return Vector2.INF
	# Der Gang wird als Kette von Schenkeln gebaut: gerade = ein Schenkel,
	# mit Knick = zwei. Die Muendung (GANG_MOUTH) gilt nur fuer den ERSTEN
	# Schenkel — an einem Knick steht kein Podest, das Dach darf dort nicht
	# zurueckweichen, sonst klafft eine Luecke nach oben.
	network._last_route = route
	for i in route.size() - 1:
		TransitNetworkShaftBuilder.gang_leg(network, body, route[i], route[i + 1], x, z, depth,
			TransitNetwork.GANG_MOUTH if i == 0 else 0.0)
	network.gang_count += 1
	network._built_visuals += 1
	return route[route.size() - 1]


## Baut Boden, Seitenwaende und Decke eines geraden Gangabschnitts.
static func gang_leg(network: TransitNetwork, body: StaticBody3D,
		from: Vector2, to: Vector2, x: float, z: float,
		depth: float, mouth: float) -> void:
	var seg: Vector2 = to - from
	var walk_len: float = seg.length()
	if walk_len < 0.1:
		return
	var angle: float = atan2(seg.y, seg.x)
	var center: Vector2 = from + seg * 0.5
	# WICHTIG: Der Schachtkoerper steht auf (x, 0, z). Die Gangmitte ist eine
	# WELTkoordinate — ohne Abzug lag der Gang 337 m daneben (gemessen: 49 m
	# lange Box bei Weltposition 363, während der Zugang bei 336 liegt).
	# Aufbau im LOKALEN System des Schachts: laengs = Gangrichtung (x),
	# quer = z. Der Boden liegt bündig auf dem Bahnsteigniveau, darueber
	# 2,4 m Luft, dann die Decke.
	var width: float = TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0
	var basis := Basis(Vector3.UP, -angle)
	var mid := Vector3(center.x - x, 0.0, center.y - z)
	# Boden um GANG_MOUTH laenger als der Gang: er muss bis unter das Podest
	# reichen, sonst faellt der Spieler direkt hinter dem Rampenfuss durch
	# (gemessen: 16 Frames nach dem Fuss auf y = -11,2 abgestuerzt).
	var floor_len: float = walk_len + mouth
	# a) Boden: 0,4 m dick, Oberkante genau auf -depth.
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(floor_len, 0.4, width)
	floor_shape.shape = floor_box
	floor_shape.transform = Transform3D(basis, mid + basis * Vector3(0.0, -depth - 0.2, 0.0))
	body.add_child(floor_shape)
	# b) Zwei Seitenwaende und die Decke — sie beginnen erst GANG_MOUTH Meter
	#    hinter der Muendung. Sonst ragen ihre Endkappen in den Abstieg und
	#    blockieren den Spieler beim Wenden (gemessen: y = -8,00, Kollision
	#    mit einer 2,4 m hohen Seitenwand direkt im Weg).
	#    An einem Knick (`mouth` = 0) laufen sie bis zur Ecke durch.
	var wlen: float = maxf(walk_len - mouth, 0.3)
	var wshift: float = mouth * 0.5
	for side: float in [-1.0, 1.0]:
		var wall_shape := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(wlen, TransitNetwork.GANG_HEIGHT, 0.3)
		wall_shape.shape = wall_box
		wall_shape.transform = Transform3D(basis,
			mid + basis * Vector3(wshift, -depth + TransitNetwork.GANG_HEIGHT * 0.5,
				side * (width * 0.5 + 0.15)))
		body.add_child(wall_shape)
	var roof_shape := CollisionShape3D.new()
	var roof_box := BoxShape3D.new()
	roof_box.size = Vector3(wlen, 0.3, width)
	roof_shape.shape = roof_box
	roof_shape.transform = Transform3D(basis,
		mid + basis * Vector3(wshift, -depth + TransitNetwork.GANG_HEIGHT + 0.15, 0.0))
	body.add_child(roof_shape)
	# Sichtbarer Gang (Boden als Einheitsgroesse, gleiche Transform).
	network._gang_xforms.append(Transform3D(basis, Vector3(center.x, -depth - 0.2, center.y)))
	network._gang_sizes.append(Vector3(floor_len, 0.4, width))
