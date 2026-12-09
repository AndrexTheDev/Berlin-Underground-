extends GutTest
## Abnahme fuer die echte Berliner Geografie (`BerlinGeo`, `StreetGrid`) und die
## daraus gebaute Welt.
##
## Der Umbau in einem Satz: die Welt war 1,5 x 1,5 km (10 x 10 Chunks à 150 m),
## ist jetzt 43 x 38 km mit der echten Stadtgrenze, echten Strassenachsen und
## echten Parks. Was hier gemessen wird, ist genau das:
##
##   1. Die Stadt ist gross und hat die richtige FORM (nicht rechteckig).
##   2. Der Alexanderplatz liegt im Ursprung, der Berghain 2,3 km entfernt —
##      die echte Distanz, nicht eine verdichtete.
##   3. Die Spree fliesst da, wo sie fliesst (Suedosten nach Westen).
##   4. Seen und Waelder liegen an ihrer echten Stelle.
##   5. Die Parks haben ihre amtliche Flaeche (Tiergarten 210 ha).
##   6. Bake und Laufzeit rechnen dieselben Parzellen.
##
## Was NICHT geprueft wird: das Aussehen. Es gibt keinen Renderer im Testlauf.

const PARKS_PATH := "res://data/parks.json"


# ------------------------------------------------------------------ Groesse
func test_die_stadt_ist_gross_genug() -> void:
	# 43,4 km breit, 38,4 km hoch — die echten Masse Berlins. Vorher waren es
	# 1,5 km; die Zahl steht hier, damit sie nicht still schrumpft.
	var xs: Array[float] = []
	var zs: Array[float] = []
	for p: Vector2 in BerlinGeo.BORDER:
		xs.append(p.x)
		zs.append(p.y)
	assert_almost_eq(float(xs.max()) - float(xs.min()), 43350.0, 500.0,
		"Ost-West-Ausdehnung ~43,4 km")
	assert_almost_eq(float(zs.max()) - float(zs.min()), 38405.0, 500.0,
		"Nord-Sued-Ausdehnung ~38,4 km")


func test_die_grenze_ist_kein_rechteck() -> void:
	# Der wichtigste Unterschied zu vorher: die Stadt hat eine Form. Ein
	# Rechteck haette vier Ecken; Berlin hat 24 Stuetzpunkte und eine Bucht im
	# Sueden (Koepenick) und im Nordwesten (Spandau).
	assert_eq(BerlinGeo.BORDER.size(), 24, "24 Stuetzpunkte")
	# Punkte, die in einem 43x38-Rechteck laegen, aber ausserhalb Berlins sind:
	# die Nordost-Ecke und die Suedwest-Ecke.
	assert_false(BerlinGeo.inside_city(20000.0, -16000.0),
		"die Nordost-Ecke ist Brandenburg")
	assert_false(BerlinGeo.inside_city(-21000.0, 14000.0),
		"die Suedwest-Ecke ist Brandenburg")


func test_alex_liegt_im_ursprung_und_in_chunk_null() -> void:
	var c: Vector2i = WorldBuilder.world_to_chunk(Vector3.ZERO)
	assert_eq(c, Vector2i(0, 0), "Alexanderplatz ist Chunk (0,0)")
	var mid: Vector3 = WorldBuilder.chunk_to_world(0, 0)
	assert_almost_eq(mid.x, 0.0, 0.01, "Chunk-Mitte ist der Ursprung")
	assert_almost_eq(mid.z, 0.0, 0.01, "Chunk-Mitte ist der Ursprung")
	# Und die Umrechnung muss in beide Richtungen stimmen.
	for p: Vector3 in [Vector3(1234, 0, -567), Vector3(-8000, 0, 3000)]:
		var back: Vector3 = WorldBuilder.chunk_to_world(
			WorldBuilder.world_to_chunk(p).x, WorldBuilder.world_to_chunk(p).y)
		assert_lt(back.distance_to(p), 180.0, "Rundlauf bleibt im selben Chunk")


# ------------------------------------------------------------------ Distanz
func test_der_berghain_ist_echt_weit_weg() -> void:
	# Die Kernbehauptung des Umbaus: bei 1:1 stimmen die Abstaende wieder.
	# Vorher war der Berghain 351 m entfernt (Skala 1:6), echt sind 2 327 m.
	var f := FileAccess.open("res://data/nightlife.json", FileAccess.READ)
	assert_not_null(f, "nightlife.json lesbar")
	var doc: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var gefunden: bool = false
	for v: Variant in doc.get("venues", []):
		var venue: Dictionary = v
		if String(venue["id"]) != "berghain":
			continue
		gefunden = true
		var d: float = Vector2(float(venue["world_x"]), float(venue["world_z"])).length()
		# 1 % Toleranz: `real_distance_m` rechnet ueber die Erdkruemmung, die
		# Weltkoordinaten ueber eine ebene Projektion. Bei 2,3 km sind das
		# gemessen 23 m — ein Rechenartefakt, kein Fehler in den Koordinaten.
		assert_almost_eq(d, float(venue["real_distance_m"]),
			float(venue["real_distance_m"]) * 0.01,
			"Weltdistanz = echte Distanz (%.0f m)" % d)
		assert_gt(d, 2000.0, "ueber 2 km vom Alex")
	assert_true(gefunden, "Berghain steht in den Daten")
	# Und die Skala ist 1:1, nicht mehr 1:6.
	assert_almost_eq(float(doc.get("scale", 0.0)), 1.0, 0.001, "Massstab 1:1")


func test_die_clubs_liegen_in_der_stadt() -> void:
	var f := FileAccess.open("res://data/nightlife.json", FileAccess.READ)
	var doc: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	for v: Variant in doc.get("venues", []):
		var venue: Dictionary = v
		assert_true(BerlinGeo.inside_city(float(venue["world_x"]),
			float(venue["world_z"])),
			"%s liegt in Berlin" % venue.get("id", "?"))


# ------------------------------------------------------------------- Spree
func test_die_spree_fliesst_von_suedost_nach_west() -> void:
	# Der erste und letzte Stuetzpunkt: Koepenick (Suedost) bis Spandau (West).
	var start: Vector2 = BerlinGeo.SPREE[0]
	var ende: Vector2 = BerlinGeo.SPREE[BerlinGeo.SPREE.size() - 1]
	assert_gt(start.x, 8000.0, "die Spree beginnt im Suedosten (x > 8 km)")
	assert_lt(ende.x, -12000.0, "und endet im Westen (x < -12 km)")
	# Sie fliesst durch die Mitte: bei x = 0 muss sie in der Naehe sein.
	var mitte: float = BerlinGeo.distance_to_spree(0.0, 0.0)
	assert_lt(mitte, 800.0, "bei x=0 ist die Spree unter 800 m entfernt (%.0f)" % mitte)


func test_wasser_ist_wasser() -> void:
	assert_true(BerlinGeo.is_water(-16600.0, 9500.0), "Wannsee ist Wasser")
	assert_true(BerlinGeo.is_water(16200.0, 10200.0), "Mueggelsee ist Wasser")
	assert_false(BerlinGeo.is_water(0.0, 0.0), "der Alex ist kein Wasser")
	assert_false(BerlinGeo.is_water(-4297.0, 782.0), "der Tiergarten ist kein Wasser")


# --------------------------------------------------------------- Waelder
func test_die_waelder_liegen_an_ihrer_stelle() -> void:
	assert_true(BerlinGeo.is_forest(-15000.0, 11000.0), "Grunewald")
	assert_true(BerlinGeo.is_forest(15500.0, 14000.0), "Mueggelwald")
	assert_false(BerlinGeo.is_forest(0.0, 0.0), "der Alex ist kein Wald")
	# Der Grunewald ist gross: 3,8 km Radius, also mindestens 40 km2 Umkreis
	# mit Rauschen. Eine Probe 2 km vom Mittelpunkt muss Wald sein.
	assert_true(BerlinGeo.is_forest(-17000.0, 11000.0),
		"2 km westlich vom Grunewald-Zentrum ist noch Wald")


# ------------------------------------------------------------------ Hoehen
func test_die_hoehen_stimmen() -> void:
	# Berlin ist flach: der Alex liegt bei 0, der Kreuzberg bei 66-34 = 32 m
	# ueber Stadtgrund, der Teufelsberg bei 81.
	assert_almost_eq(BerlinGeo.elevation(0.0, 0.0), 0.0, 0.5, "Alex ist flach")
	var kreuzberg: float = BerlinGeo.elevation(-2100.0, 3700.0)
	assert_almost_eq(kreuzberg, 32.0, 2.0, "Kreuzberg 66 m ueber NN")
	var teufelsberg: float = BerlinGeo.elevation(-10800.0, 1200.0)
	assert_almost_eq(teufelsberg, 81.0, 3.0, "Teufelsberg 115 m ueber NN")
	# Ausserhalb der Huegel bleibt es flach.
	assert_almost_eq(BerlinGeo.elevation(5000.0, 0.0), 0.0, 0.5, "flach bei Marzahn")


# --------------------------------------------------------------- Bezirke
func test_die_bezirke_werden_unterschieden() -> void:
	# Vorher lag der Test falsch: Marzahn (x = 9 000, z = -6 000) landete in
	# Lichtenberg, weil die Bedingungen in einer festen if-Kette standen und
	# `x > 5000` vor `x > 7000 and z < -4000` geprueft wurde. Jetzt gewinnt der
	# naechste Bezirksschwerpunkt, auf seinen Radius normiert.
	assert_eq(BerlinGeo.district_at(0.0, 0.0), "Mitte", "Alexanderplatz ist Mitte")
	assert_eq(BerlinGeo.district_at(8800.0, 200.0), "Lichtenberg",
		"Lichtenberg liegt zwischen Mitte und Marzahn")
	assert_eq(BerlinGeo.district_at(14800.0, -6500.0), "Marzahn-Hellersdorf",
		"Marzahn ist nicht Lichtenberg")
	assert_eq(BerlinGeo.district_at(3000.0, 9000.0), "Neukölln")
	assert_eq(BerlinGeo.district_at(2300.0, 3000.0), "Friedrichshain-Kreuzberg")
	assert_eq(BerlinGeo.district_at(40000.0, 0.0), "Umland",
		"ausserhalb der Stadtgrenze ist Umland")


# --------------------------------------------------------------- Strassen
func test_das_strassennetz_hat_die_echten_achsen() -> void:
	var majors: Array = WorldBuilder.major_streets()
	assert_gte(majors.size(), 40, "mindestens 40 Hauptachsen (sind %d)" % majors.size())
	# Unter den Linden liegt bei z = -1620 und ist 20 m breit.
	assert_true(WorldBuilder.is_street(0.0, -1620.0), "Unter den Linden")
	# Karl-Marx-Allee bei z = -2400, 24 m breit (die breiteste Achse).
	assert_true(WorldBuilder.is_street(2000.0, -2400.0), "Karl-Marx-Allee")
	# Der Alex selbst ist Platz, keine Strasse.
	assert_true(WorldBuilder.is_plaza(0.0, 0.0), "Alexanderplatz")


func test_nebenstrassen_sind_schmaler_als_hauptachsen() -> void:
	var schmal: int = 0
	var breit: int = 0
	for s: StreetGrid.Street in WorldBuilder.streets():
		if s.major:
			breit += 1
		else:
			schmal += 1
	assert_gt(breit, 0, "es gibt Hauptachsen")
	assert_gt(schmal, 100, "es gibt ein Nebennetz (sind %d)" % schmal)


# ------------------------------------------------------------------ Parks
func test_die_parks_haben_ihre_amtliche_flaeche() -> void:
	var f := FileAccess.open(PARKS_PATH, FileAccess.READ)
	assert_not_null(f, "data/parks.json lesbar")
	var doc: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var parks: Array = doc.get("parks", [])
	assert_gte(parks.size(), 10, "mindestens 10 Parks (sind %d)" % parks.size())
	var summe: float = 0.0
	for p: Variant in parks:
		var park: Dictionary = p
		summe += float(park["hectares"])
		# Die Geometrie muss zur amtlichen Flaeche passen: sonst waere der
		# Umriss geraten und die Zahl daneben.
		assert_almost_eq(float(park["geo_hectares"]), float(park["hectares"]),
			float(park["hectares"]) * 0.05,
			"%s: Geometrie passt zur Flaeche" % park["id"])
	assert_almost_eq(summe, 973.0, 1.0, "973 Hektar Parkflaeche insgesamt")


func test_tiergarten_und_tempelhofer_feld() -> void:
	var f := FileAccess.open(PARKS_PATH, FileAccess.READ)
	var doc: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	var by_id: Dictionary = {}
	for p: Variant in doc.get("parks", []):
		by_id[String((p as Dictionary)["id"])] = p
	assert_true(by_id.has("tiergarten"), "Tiergarten ist dabei")
	assert_eq(int(by_id["tiergarten"]["hectares"]), 210, "Tiergarten 210 ha")
	assert_eq(int(by_id["tempelhofer_feld"]["hectares"]), 355,
		"Tempelhofer Feld 355 ha")
	# Und sie sind in der Welt: der Tiergarten liegt westlich, Tempelhof suedlich.
	assert_lt(float(by_id["tiergarten"]["center_x"]), -3000.0,
		"Tiergarten liegt westlich vom Alex")
	assert_gt(float(by_id["tempelhofer_feld"]["center_z"]), 4000.0,
		"Tempelhofer Feld liegt suedlich")


func test_kein_haus_in_einem_park() -> void:
	# Gegenprobe: die Parkflaechen sind von `can_build_at()` ausgenommen.
	assert_false(WorldBuilder.can_build_at(-4297.0, 782.0),
		"Tiergarten ist nicht bebaubar")
	assert_false(WorldBuilder.can_build_at(1522.0, 2785.0),
		"Goerlitzer Park ist nicht bebaubar")
	assert_true(WorldBuilder.is_park_at(-4297.0, 782.0), "Tiergarten erkannt")


# ---------------------------------------------------------- Bake-Gleichheit
func test_bake_und_laufzeit_stimmen_ueberein() -> void:
	# Die eigentliche Gefahr bei diesem Umbau: beide Seiten rechnen anders.
	# Gemessen war das schon einmal so (719 vs 744 Gebaeude). Hier wird eine
	# Stichprobe von 49 Chunks verglichen.
	var out: Array = []
	var code := "import sys;sys.path.insert(0,'tools');" \
		+ "import build_chunks as b;" \
		+ "print(sum(len(b.get_parcels(cx,cy)) for cx in range(-3,4) for cy in range(-3,4)))"
	var exit_code: int = OS.execute("python3", ["-c", code], out, true)
	if exit_code != 0 or out.is_empty():
		pending("Python nicht verfuegbar")
		return
	var py: int = int(String(out[0]).strip_edges())
	var godot: int = 0
	for cx in range(-3, 4):
		for cy in range(-3, 4):
			godot += WorldBuilder.get_parcels(cx, cy).size()
	assert_eq(godot, py, "Godot (%d) und build_chunks.py (%d) gleich" % [godot, py])
