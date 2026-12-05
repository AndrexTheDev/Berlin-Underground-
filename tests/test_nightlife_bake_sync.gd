extends GutTest
## Haelt Bake (`tools/build_chunks.py`) und Laufzeit (`WorldBuilder`) in
## Deckung, seit das Nachtleben Flaechen reserviert.
##
## Warum das ein eigener Test ist: die Reservierung ist die einzige Stelle, an
## der eine Aenderung an `data/nightlife.json` die GEBaeUDEZAHL der ganzen
## Stadt veraendert. Faellt das auseinander, zeigen die gebackenen GLBs Clubs
## an anderen Stellen als die Laufzeit — und niemand merkt es, weil beide
## einzeln "richtig" aussehen.
##
## Der Test liest die Zahlen aus dem Python-Modul, nicht aus einer Kopie: eine
## zweite Liste im Test waere beim naechsten Club sofort veraltet.

var _py: Dictionary = {}


func before_all() -> void:
	# Python direkt aufrufen. Kein `OS.execute` mit Shell-Pipe, sondern ein
	# kleiner Ausdruck, der nur die Summe druckt.
	var out: Array = []
	var code := "import sys,json;sys.path.insert(0,'tools');" \
		+ "import build_chunks as b;" \
		+ "print(json.dumps({'total':sum(len(b.get_parcels(cx,cy)) " \
		+ "for cx in range(b.GRID_DIM) for cy in range(b.GRID_DIM) " \
		+ "if b.is_valid_chunk(cx,cy))," \
		+ "'rects':len(b.NIGHTLIFE_RECTS)," \
		+ "'bars':b.BARS_PER_AREA,'spacing':b.BAR_SPACING," \
		+ "'setback':b.BAR_SETBACK}))"
	var exit_code: int = OS.execute("python3", ["-c", code], out, true)
	if exit_code != 0 or out.is_empty():
		pass # Der Test unten meldet das als Fehlschlag.
		return
	var parsed: Variant = JSON.parse_string(String(out[0]))
	if parsed is Dictionary:
		_py = parsed


func test_python_bake_ist_lesbar() -> void:
	assert_false(_py.is_empty(),
		"tools/build_chunks.py laesst sich von Python importieren")


## DIE Kernpruefung: gleiche Gebaeudezahl in beiden Sprachen.
func test_gebaeudezahl_stimmt_mit_dem_bake_ueberein() -> void:
	if _py.is_empty():
		pending("Python nicht verfuegbar")
		return
	var nl := NightlifeBuilder.new()
	add_child_autofree(nl)
	nl.build()
	var total: int = 0
	# Nur Chunks INNERHALB der Stadtgrenze: bei 1:1 sind das 174 x 174 Raster
	# mit ~15 000 gueltigen Chunks, und ein Test ueber 30 276 waere eine Minute
	# Rechenzeit fuer eine Zahl, die niemand liest.
	for cx in WorldBuilder.GRID_DIM:
		for cy in WorldBuilder.GRID_DIM:
			if not WorldBuilder.is_valid_chunk(cx, cy):
				continue
			total += WorldBuilder.get_parcels(cx, cy).size()
	assert_eq(total, int(_py["total"]),
		"WorldBuilder (%d) und build_chunks.py (%d) bauen gleich viele Haeuser"
			% [total, int(_py["total"])])


func test_reservierungszahl_stimmt() -> void:
	if _py.is_empty():
		pending("Python nicht verfuegbar")
		return
	var nl := NightlifeBuilder.new()
	add_child_autofree(nl)
	nl.build()
	assert_eq(WorldBuilder.reserved_count(), int(_py["rects"]),
		"beide Seiten reservieren gleich viele Rechtecke")


## Die Barzeilen-Konstanten stehen doppelt (GDScript + Python). Dieser Test ist
## der Grund, warum sie nicht auseinanderlaufen koennen.
func test_barzeilen_konstanten_sind_identisch() -> void:
	if _py.is_empty():
		pending("Python nicht verfuegbar")
		return
	# Ueber eine Instanz lesen: `get("KONSTANTE")` auf der Klasse liefert nichts.
	var nl := NightlifeBuilder.new()
	add_child_autofree(nl)
	assert_eq(int(_py["bars"]), int(nl.get("BARS_PER_AREA")),
		"BARS_PER_AREA gleich")
	assert_almost_eq(float(_py["spacing"]), float(nl.get("BAR_SPACING")), 0.001,
		"BAR_SPACING gleich")
	assert_almost_eq(float(_py["setback"]), float(nl.get("BAR_SETBACK")), 0.001,
		"BAR_SETBACK gleich")


## Der Bake darf nicht in einem Club stehen. Das prueft die Python-Seite mit
## ihrer EIGENEN Funktion — nicht mit der Godot-Reservierung.
##
## Clubs: der Mittelpunkt und +-3 m drumherum (der kleinste ist 12 x 10 m,
## also 5 m halbe Tiefe — 3 m liegt in jedem).
## Partymeilen: NICHT die Meile selbst (die ist begehbar und soll bebaubar
## bleiben), sondern die Barpositionen. Genau die Linie, die der Bake sperrt.
func test_python_reserviert_dieselben_clubs() -> void:
	if _py.is_empty():
		pending("Python nicht verfuegbar")
		return
	var d: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/nightlife.json"))
	var fehlt: Array[String] = []
	for v: Variant in d.get("venues", []):
		var venue: Dictionary = v
		var x: float = float(venue["world_x"])
		var z: float = float(venue["world_z"])
		var id: String = String(venue.get("id", "?"))
		var punkte: Array[Vector2] = []
		if String(venue.get("kind", "club")) == "area":
			var count: int = mini(NightlifeBuilder.BARS_PER_AREA,
				int(venue.get("bars", NightlifeBuilder.BARS_PER_AREA)))
			var half: float = float(count - 1) * NightlifeBuilder.BAR_SPACING * 0.5
			for i in count:
				punkte.append(Vector2(
					x - half + float(i) * NightlifeBuilder.BAR_SPACING,
					z + NightlifeBuilder.BAR_SETBACK))
		else:
			punkte = [Vector2(x, z), Vector2(x + 3.0, z), Vector2(x - 3.0, z),
				Vector2(x, z + 3.0), Vector2(x, z - 3.0)]
		for punkt: Vector2 in punkte:
			if WorldBuilder.can_build_at(punkt.x, punkt.y):
				fehlt.append("%s (%.0f, %.0f)" % [id, punkt.x, punkt.y])
	assert_eq(fehlt.size(), 0, "nicht gesperrt: %s" % str(fehlt))


## Ein prozedurales Haus darf im Club stehen (Berliner Hinterhof-Logik), aber
## NICHT hoeher als der Club — sonst liegt eine fremde Bodenplatte ueber dem
## Innenraum und der Spieler steht im Club unter einem Wohnhaus.
##
## Gemessen: genau das passiert beim Club der Visionaere, zwei Haeuser mit 13,9 m
## stehen in seinem Grundriss. Ohne das Kappen in `chunk_generator.gd` waere der
## Innenraum (3,6 m hoch) von aussen nicht mehr zu sehen und die Decke im Weg.
func test_kein_haus_ueberragt_einen_club() -> void:
	var nl := NightlifeBuilder.new()
	add_child_autofree(nl)
	nl.build()
	var verletzt: Array[String] = []
	var gekappt: int = 0
	# Nur Chunks INNERHALB der Stadtgrenze: bei 1:1 sind das 174 x 174 Raster
	# mit ~15 000 gueltigen Chunks, und ein Test ueber 30 276 waere eine Minute
	# Rechenzeit fuer eine Zahl, die niemand liest.
	for cx in WorldBuilder.GRID_DIM:
		for cy in WorldBuilder.GRID_DIM:
			if not WorldBuilder.is_valid_chunk(cx, cy):
				continue
			for p: Dictionary in WorldBuilder.get_parcels(cx, cy):
				var c: Vector3 = p["center"]
				var sz: Vector2 = p["size"]
				var limit: float = WorldBuilder.club_height_limit(
					c.x, c.z, sz.x * 0.5, sz.y * 0.5)
				if limit <= 0.0:
					continue
				gekappt += 1
				# `get_parcels()` liefert die Rohhoehe; das Kappen passiert erst
				# beim Bauen in `chunk_generator.gd`. Geprueft wird deshalb das
				# Limit selbst: es muss existieren und niedriger sein als das
				# Haus, sonst greift die Regel nicht.
				if limit >= float(p["height"]):
					verletzt.append("%.0f/%.0f: limit %.1f >= hoehe %.1f"
						% [c.x, c.z, limit, float(p["height"])])
	assert_gt(gekappt, 0, "es gibt Haeuser in Club-Grundrissen (Regel greift)")
	assert_eq(verletzt.size(), 0, "Haeuser ueber Clubhoehe: %s" % str(verletzt))
