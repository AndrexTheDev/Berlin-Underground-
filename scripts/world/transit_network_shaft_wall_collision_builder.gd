class_name TransitNetworkShaftWallCollisionBuilder
extends RefCounted
## Baut Seitenwaende und Stirnwand eines Transit-Schachts.


## Koordiniert Seitenwaende und Stirnwand des Schachtkoerpers.
static func build_wall_collisions(body: StaticBody3D, entrance_x: float,
		run: float, depth: float, end_x: float, reached: Vector2,
		route: Array[Vector2]) -> void:
	build_side_wall_collisions(body, entrance_x, run, depth, end_x, reached, route)
	build_end_wall_collision(body, end_x, depth, reached)


## Baut die seitlichen Waende und oeffnet nur die Seite des ersten Gang-Schenkels.
static func build_side_wall_collisions(body: StaticBody3D, entrance_x: float,
		run: float, depth: float, end_x: float, reached: Vector2,
		route: Array[Vector2]) -> void:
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
		if reached != Vector2.INF and not route.is_empty():
			var erster: Vector2 = route[1] - route[0] if route.size() >= 2 \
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


## Baut die Stirnwand oder ihren Durchlass am Ende des Gang-Podests.
static func build_end_wall_collision(body: StaticBody3D, end_x: float,
		depth: float, reached: Vector2) -> void:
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
