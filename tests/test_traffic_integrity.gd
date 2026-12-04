extends GutTest
## Verkehr: fahren die Fahrzeuge wirklich auf der Strasse — und kommen die
## Skins (POLIZEI/TAXI) tatsaechlich im Verkehr vor?
##
## Der Anlass war der Graffiti-Fund (Objekte an falscher Stelle). Fuer den
## Verkehr kam heraus: die Routen stimmen (alle Punkte auf der Fahrbahnmitte,
## konstante Hoehe), und alle drei Skins werden benutzt.

func _manager() -> TrafficManager:
	var tm := TrafficManager.new()
	add_child_autofree(tm)
	var player := Node3D.new()
	add_child_autofree(player)
	player.global_position = Vector3(12.0, 1.0, 26.0)
	tm.setup(player)
	return tm


func test_routen_liegen_auf_der_fahrbahn() -> void:
	var tm: TrafficManager = _manager()
	assert_gt(tm._route_cache.size(), 0, "Routen gebaut")
	var punkte: int = 0
	var daneben: int = 0
	for route: PackedVector3Array in tm._route_cache:
		for p: Vector3 in route:
			punkte += 1
			if not WorldBuilder.is_street(p.x, p.z):
				daneben += 1
	assert_gt(punkte, 50, "es gibt Routenpunkte (%d)" % punkte)
	assert_eq(daneben, 0, "%d von %d Routenpunkten liegen neben der Fahrbahn"
		% [daneben, punkte])


func test_routenhoehe_ist_konstant() -> void:
	# Alle Fahrzeuge fahren auf derselben Hoehe. Ein Ausreisser waere ein
	# Fahrzeug, das schwebt oder im Boden steckt.
	var tm: TrafficManager = _manager()
	for route: PackedVector3Array in tm._route_cache:
		for p: Vector3 in route:
			assert_almost_eq(p.y, 0.4, 0.001, "Routenpunkt auf 0,40 m (%.2f)" % p.y)


func test_alle_skins_kommen_vor() -> void:
	# POLIZEI, TAXI und zivile Fahrzeuge sind alle eingebaut; wenn der Zufall
	# einen Skin nie zieht, sieht man seine Dekore nie.
	var tm: TrafficManager = _manager()
	var gesehen: Dictionary = {}
	for i in 60:
		gesehen[String(tm._pick_skin())] = true
	assert_gte(gesehen.size(), 3, "mindestens drei Fahrzeug-Skins (gesehen: %s)" % [gesehen.keys()])


func test_polizei_und_taxi_haben_dekore() -> void:
	# Die Beschriftung ist prozedural (`ProceduralTextures.police_banner()` /
	# `taxi_banner()`) und haengt als eigenes Kind am Fahrzeug.
	for skin: StringName in [&"police", &"taxi"]:
		var v := VehicleController.new()
		v.skin = skin
		# Vor dem Baum setzen: `_ready()` baut Chassis und Dekore mit dem Skin.
		add_child_autofree(v)
		var dekore: int = 0
		for kind: Node in v.get_children():
			if String(kind.name).begins_with("Decal"):
				dekore += 1
		assert_gt(dekore, 0, "Skin '%s' hat Beschriftung (%d Dekore)" % [skin, dekore])
