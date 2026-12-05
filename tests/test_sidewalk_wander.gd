extends GutTest
## Passanten auf dem Buergersteig (ROADMAP 0b).
##
## Vorher kamen alle Wege aus `street_point_near()`/`nearest_street_point()` —
## beide liefern die **Strassenmitte**. Damit lief die gesamte Buergerschaft auf
## der Fahrbahn, was in einer Stadt mit Gehwegen sofort auffaellt.
##
## Geprueft wird die neue Quelle (`sidewalk_point_near`) und ihre Verteilung:
## der Punkt muss auf dem Gehweg liegen, auf Gehweghoehe stehen und darf nicht
## im Wasser oder ausserhalb der Stadt landen.

func test_gehwegpunkt_liegt_auf_dem_gehweg() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5EED
	var daneben: int = 0
	for i in 200:
		var start: Vector3 = Vector3(rng.randf_range(-500, 500), 0, rng.randf_range(-500, 500))
		var p: Vector3 = WorldBuilder.sidewalk_point_near(start, 0, rng)
		if not WorldBuilder.is_sidewalk(p.x, p.z):
			# Ausnahme: Bruecke/Fluss — dort gibt es keinen Gehweg, dann faellt
			# die Funktion bewusst auf die Strasse zurueck.
			if not WorldBuilder.is_street(p.x, p.z):
				daneben += 1
	assert_eq(daneben, 0, "%d Punkte lagen weder auf Gehweg noch Strasse" % daneben)


func test_gehwegpunkt_meidet_wasser() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x7712
	var im_wasser: int = 0
	for i in 300:
		var start: Vector3 = Vector3(rng.randf_range(-500, 500), 0, rng.randf_range(-500, 500))
		var p: Vector3 = WorldBuilder.sidewalk_point_near(start, 0, rng)
		# Im Fluss steht man auf Wasser (-1,2 m) — aber nicht auf dem Grund.
		# Geprueft wird beides: kein Wasserpunkt UND keine Hoehe unter Wasser.
		if WorldBuilder.is_river_only(p.x, p.z) or p.y <= WorldBuilder.WATER_Y + 0.001:
			im_wasser += 1
	assert_eq(im_wasser, 0, "kein Passantenweg im Fluss (%d)" % im_wasser)


func test_gehwegpunkt_steht_auf_gehweghoehe() -> void:
	var p: Vector3 = WorldBuilder.sidewalk_point_near(Vector3(12.0, 0, 26.0), 1, null)
	assert_true(WorldBuilder.is_sidewalk(p.x, p.z), "Startpunkt liegt am Gehweg")
	assert_almost_eq(p.y, WorldBuilder.ground_height(p.x, p.z), 0.0001,
		"y entspricht der Bodenhoehe (keine schwebenden Fuesse)")
	assert_almost_eq(p.y, WorldBuilder.SIDEWALK_Y, 0.001,
		"Gehweg liegt 18 cm ueber der Fahrbahn")


func test_beide_seiten_sind_erreichbar() -> void:
	var start := Vector3(12.0, 0, 26.0)
	var links: Vector3 = WorldBuilder.sidewalk_point_near(start, -1, null)
	var rechts: Vector3 = WorldBuilder.sidewalk_point_near(start, 1, null)
	assert_true(WorldBuilder.is_sidewalk(links.x, links.z))
	assert_true(WorldBuilder.is_sidewalk(rechts.x, rechts.z))
	assert_gt(absf(links.x - rechts.x) + absf(links.z - rechts.z), 5.0,
		"die beiden Gehwegkanten liegen auf verschiedenen Seiten")


func test_abstand_zur_fahrbahnmitte() -> void:
	# Die Kante muss halbe FAHRBAHNBREITE + halber Gehweg von der Achse entfernt
	# sein — sonst steht der Buerger halb auf der Strasse. Bei 1:1 haengt die
	# Breite an der Strasse: Hauptachsen 14-18 m, Nebenstrassen 11 m. Ein fester
	# 9-m-Wert (14/2 + 4/2) setzte den Gehweg an Nebenstrassen in den Block.
	var p: Vector3 = WorldBuilder.sidewalk_point_near(Vector3(12.0, 0, 26.0), 1, null)
	var st: StreetGrid.Street = WorldBuilder._nearest_street(12.0, 26.0)
	var erwartet: float = st.width * 0.5 + WorldBuilder.SIDEWALK_WIDTH * 0.5
	var achse: float = st.at
	assert_almost_eq(absf(p.x - achse), erwartet, 0.01,
		"Gehwegkante liegt %.1f m neben der Achse bei x = %.0f" % [erwartet, achse])


func test_anteil_gehweg_bei_gewichtetem_wandern() -> void:
	# Die Gewichtung im Actor ist 0,7. Hier wird die Verteilung der QUELLE
	# nachgemessen: von 200 zufaelligen Zielen muessen die meisten auf dem
	# Gehweg liegen, nicht auf der Fahrbahn.
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xB1E2
	var gehweg: int = 0
	for i in 200:
		var start: Vector3 = Vector3(rng.randf_range(-400, 400), 0, rng.randf_range(-400, 400))
		var p: Vector3 = WorldBuilder.sidewalk_point_near(start, 0, rng)
		if WorldBuilder.is_sidewalk(p.x, p.z):
			gehweg += 1
	assert_gt(gehweg, 170, "mindestens 85 %% der Ziele liegen auf dem Gehweg (%d/200)" % gehweg)
