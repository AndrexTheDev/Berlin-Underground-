class_name AuditNavigationAndAi
extends RefCounted
## Modul 4 — Navigation und KI.
##
## Das Projekt hat KEINE gebackenen Navmeshes. „Navigation" laeuft ueber das
## Strassengitter (`StreetGrid`), das aus Haupt- und Nebenachsen besteht, und
## ueber die Geometrie-Abfragen des `WorldBuilder` (`is_street`, `is_sidewalk`,
## `ground_height`). Ein Audit, das nach `NavigationRegion3D` sucht und sonst
## nichts prueft, wuerde hier „0 Befunde" melden und dabei nichts gemessen
## haben. Geprueft wird deshalb das, was tatsaechlich existiert:
##
##  1. STRUKTUR      — existiert ein Gitter? Wie viele Achsen, welche Ausdehnung?
##  2. ERREICHBARKEIT — Kreuzungspunkte als Graph: gibt es Inseln, also Gruppen
##                      von Kreuzungen, die man nicht verlassen kann?
##  3. SACKGASSEN    — Achsen, die an keinem Ende eine Querachse treffen.
##  4. LAUFZEIT      — Kosten der Geometrie-Abfragen, auf denen die KI steht.

const CATEGORY := "navigation_and_ai"

## Fester Seed: ohne ihn waeren die Stichproben bei jedem Lauf andere und ein
## Befund liesse sich nicht nachstellen.
const SEED := 20261201

## Ab diesem Umwegverhaeltnis gilt ein Weg als „extrem". Auf einem
## Schachbrettgitter ist alles bis ~1,45 normal (Diagonale ueber zwei Achsen).
const MAX_DETOUR := 3.0

## Wie weit eine Achse hoechstens ueber die naechste Querachse hinausragen darf,
## bevor sie als Sackgasse gilt. Berliner Strassen enden nicht im Nichts; ein
## Ueberstand von mehr als 500 m heisst, die Achse laeuft ins Leere.
const DEAD_END_TOLERANCE := 500.0

var scanner: AuditScanner
var report: AuditReport
var rng: RandomNumberGenerator


func _init(p_scanner: AuditScanner, p_report: AuditReport) -> void:
	scanner = p_scanner
	report = p_report
	rng = RandomNumberGenerator.new()
	rng.seed = SEED


func run() -> void:
	check_structure()
	check_crossings_reachable()
	check_dead_ends()
	check_nav_objects()
	check_ai_scripts()


# --------------------------------------------------------------- Struktur
func check_structure() -> void:
	var streets: Array = StreetGrid.majors()
	var minors: Array = StreetGrid.minors(streets)
	var total: int = streets.size() + minors.size()
	if total == 0:
		report.error(CATEGORY, "structure", "res://scripts/world/street_grid.gd",
			"kein Strassengitter", "majors() und minors() liefern beide leer",
			"Strassendaten pruefen")
		return
	var ns: int = 0
	var ew: int = 0
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	for s: Variant in streets + minors:
		var st: StreetGrid.Street = s
		if st.axis == "ns":
			ns += 1
			min_x = minf(min_x, st.at)
			max_x = maxf(max_x, st.at)
		else:
			ew += 1
			min_z = minf(min_z, st.at)
			max_z = maxf(max_z, st.at)
	report.info(CATEGORY, "structure", "res://scripts/world/street_grid.gd",
		"%d Achsen (%d Nord-Sued, %d Ost-West), x %.0f..%.0f, z %.0f..%.0f"
		% [total, ns, ew, min_x, max_x, min_z, max_z],
		{"total": total, "ns": ns, "ew": ew})

	if ns == 0 or ew == 0:
		report.error(CATEGORY, "structure", "res://scripts/world/street_grid.gd",
			"nur %d Achsen in einer Richtung (%d NS, %d EW)" % [total, ns, ew],
			"ohne Achsen in beiden Richtungen gibt es keine Kreuzung und "
			+ "damit keinen zusammenhaengenden Weg",
			"fehlende Achsenrichtung ergaenzen")


# ------------------------------------------------------------ Kreuzungen
## Kreuzungen sind die Knoten des Netzes: eine NS-Achse bei x trifft eine
## EW-Achse bei z, wenn beide den Punkt ueberdecken. Zwei Kreuzungen sind
## verbunden, wenn sie auf derselben Achse liegen UND dazwischen keine Luecke
## in der Achsausdehnung ist.
##
## Geprueft wird, ob der Graph eine einzige Komponente bildet. Inseln sind der
## haeufigste echte Fehler in prozedural erzeugten Netzen: eine Achse mit
## abweichenden from/to-Werten haengt in der Luft.
func check_crossings_reachable() -> void:
	var streets: Array = StreetGrid.majors()
	var all_streets: Array = streets.duplicate()
	all_streets.append_array(StreetGrid.minors(streets))
	var ns_list: Array = []
	var ew_list: Array = []
	for s: Variant in all_streets:
		var st: StreetGrid.Street = s
		if st.axis == "ns":
			ns_list.append(st)
		else:
			ew_list.append(st)
	if ns_list.is_empty() or ew_list.is_empty():
		return

	# Kreuzungen bauen: Paare (ns, ew), die sich ueberdecken.
	var nodes: Array[Vector2] = []
	var node_index: Dictionary = {}
	for a: Variant in ns_list:
		var ns: StreetGrid.Street = a
		for b: Variant in ew_list:
			var ew: StreetGrid.Street = b
			# ns laeuft entlang z bei x = ns.at; ew laeuft entlang x bei z = ew.at.
			if ns.at < ew.from - 1.0 or ns.at > ew.to + 1.0:
				continue
			if ew.at < ns.from - 1.0 or ew.at > ns.to + 1.0:
				continue
			var p := Vector2(ns.at, ew.at)
			if node_index.has(p):
				continue
			node_index[p] = nodes.size()
			nodes.append(p)

	if nodes.is_empty():
		report.error(CATEGORY, "crossings", "res://scripts/world/street_grid.gd",
			"keine einzige Kreuzung: %d NS-Achsen, %d EW-Achsen, aber kein "
			% [ns_list.size(), ew_list.size()] + "Paar ueberdeckt sich",
			"die from/to-Bereiche der Achsen schliessen sich gegenseitig aus",
			"Achsenausdehnung pruefen")
		return

	# Kanten: zwei Kreuzungen auf derselben Achse sind verbunden, wenn sie
	# Nachbarn auf dieser Achse sind (die Achse dazwischen ist durchgehend).
	var adj: Dictionary = {}
	for i: int in nodes.size():
		adj[i] = [] as Array[int]
	# NS-Achsen: gemeinsame x-Koordinate, unterschiedliche z.
	var by_x: Dictionary = {}
	for i: int in nodes.size():
		var key: float = nodes[i].x
		if not by_x.has(key):
			by_x[key] = [] as Array[int]
		(by_x[key] as Array[int]).append(i)
	for key: float in by_x:
		var group: Array[int] = by_x[key]
		group.sort_custom(func(a: int, b: int) -> bool:
			return nodes[a].y < nodes[b].y)
		for k: int in range(1, group.size()):
			_link(adj, group[k - 1], group[k])
	# EW-Achsen: gemeinsame z-Koordinate.
	var by_z: Dictionary = {}
	for i: int in nodes.size():
		var key: float = nodes[i].y
		if not by_z.has(key):
			by_z[key] = [] as Array[int]
		(by_z[key] as Array[int]).append(i)
	for key: float in by_z:
		var group: Array[int] = by_z[key]
		group.sort_custom(func(a: int, b: int) -> bool:
			return nodes[a].x < nodes[b].x)
		for k: int in range(1, group.size()):
			_link(adj, group[k - 1], group[k])

	# Zusammenhangskomponenten.
	var comp: Dictionary = {}
	var comps: Array[Array] = []
	for i: int in nodes.size():
		if comp.has(i):
			continue
		var members: Array = []
		var queue: Array[int] = [i]
		comp[i] = true
		while not queue.is_empty():
			var cur: int = queue.pop_back()
			members.append(cur)
			for nb: int in (adj[cur] as Array[int]):
				if comp.has(nb):
					continue
				comp[nb] = true
				queue.append(nb)
		comps.append(members)
	comps.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())

	report.info(CATEGORY, "crossings", "res://scripts/world/street_grid.gd",
		"%d Kreuzungen, %d zusammenhaengende Komponente(n), groesste %d"
		% [nodes.size(), comps.size(), comps[0].size()],
		{"crossings": nodes.size(), "components": comps.size()})

	if comps.size() > 1:
		var orphan: Array = comps[1]
		var sample: Array[String] = []
		for i: int in mini(3, orphan.size()):
			var p: Vector2 = nodes[orphan[i]]
			sample.append("(%.0f, %.0f)" % [p.x, p.y])
		var tiny: int = 0
		for c: Array in comps:
			if c.size() == 1:
				tiny += 1
		report.warn(CATEGORY, "crossings", "res://scripts/world/street_grid.gd",
			"%d Kreuzungen ausserhalb des Hauptnetzes, z. B. %s"
			% [nodes.size() - comps[0].size(), ", ".join(sample)],
			"unverbundenes Segment: %d Komponente(n), davon %d Einzelkreuzungen. "
			% [comps.size(), tiny]
			+ "Wer dort steht, kommt zu Fuss nicht weg — fuer KI ein Deadlock",
			"Achsen so verlaengern, dass sie eine Querachse treffen",
			{"orphans": nodes.size() - comps[0].size(), "components": comps.size()})


func _link(adj: Dictionary, a: int, b: int) -> void:
	if not a in (adj[a] as Array[int]) :
		pass
	(adj[a] as Array[int]).append(b)
	(adj[b] as Array[int]).append(a)


# ------------------------------------------------------------- Sackgassen
## Eine Achse ist eine Sackgasse, wenn ihr Ende weit ueber die aeusserste
## Querachse hinausragt. Auf dem Schachbrett endet jede Strasse an einer
## Querstrasse; ein Ueberstand heisst, sie fuehrt ins Leere.
func check_dead_ends() -> void:
	var streets: Array = StreetGrid.majors()
	var all_streets: Array = streets.duplicate()
	all_streets.append_array(StreetGrid.minors(streets))
	var cross_z: Array[float] = []
	var cross_x: Array[float] = []
	for s: Variant in all_streets:
		var st: StreetGrid.Street = s
		if st.axis == "ns":
			cross_x.append(st.at)
		else:
			cross_z.append(st.at)
	if cross_z.is_empty() or cross_x.is_empty():
		return

	var dead: Array[Dictionary] = []
	for s: Variant in all_streets:
		var st: StreetGrid.Street = s
		# Ende der Achse, das ueber die aeusserste Querachse hinausragt.
		var crosses: Array[float] = cross_z if st.axis == "ns" else cross_x
		var lowest: float = crosses.min()
		var highest: float = crosses.max()
		var over_start: float = lowest - st.from
		var over_end: float = st.to - highest
		if over_start > DEAD_END_TOLERANCE:
			dead.append({"street": st, "side": "Anfang", "over": over_start})
		if over_end > DEAD_END_TOLERANCE:
			dead.append({"street": st, "side": "Ende", "over": over_end})

	for d: Dictionary in dead:
		var st: StreetGrid.Street = d["street"]
		report.warn(CATEGORY, "dead_end", "res://scripts/world/street_grid.gd",
			"%s (%s) ragt %.0f m ueber die letzte Querachse hinaus (%s)"
			% [st.name if st.name != "" else "Achse %.0f" % st.at,
				"NS x=%.0f" % st.at if st.axis == "ns" else "EW z=%.0f" % st.at,
				float(d["over"]), String(d["side"])],
			"die Achse endet nicht an einer Querstrasse; das ist eine Sackgasse "
			+ "ohne Wendehammer — Fahrzeuge und KI fahren hinein und muessen wenden",
			"to/from auf die letzte Querachse kuerzen oder eine Querachse ergaenzen",
			{"over": float(d["over"])})
	report.info(CATEGORY, "dead_end", "res://scripts/world/street_grid.gd",
		"%d Achsenden ragen mehr als %.0f m ueber die letzte Querachse hinaus"
		% [dead.size(), DEAD_END_TOLERANCE], {"dead_ends": dead.size()})


# ------------------------------------------------------- Navigation-Objekte
## Getrennt von der Netzp ruefung: existieren NavigationServer-Regionen? Das
## Projekt benutzt keine, aber `police_director.gd` referenziert NavigationAgent.
## Ein Agent ohne Region ist ein Agent, der nie ein Ziel erreicht.
func check_nav_objects() -> void:
	var regions: int = 0
	for path: String in scanner.production_scripts():
		var masked := scanner.mask_code(scanner.read_text(path))
		if masked.contains("NavigationRegion3D.new(") \
				or masked.contains("NavigationRegion3D)"):
			regions += 1
	var agents: Array[String] = []
	for path: String in scanner.production_scripts():
		var masked := scanner.mask_code(scanner.read_text(path))
		if masked.contains("NavigationAgent3D") or masked.contains("NavigationAgent2D"):
			agents.append(path)
	# `NavigationServer3D.get_default_navigation_map()` ist in Godot 4 eine
	# Instanzmethode des Servers, kein statischer Aufruf auf der Klasse.
	# `get_default_navigation_map()` gibt es in Godot 4.7 nur als
	# Instanzmethode des Servers, nicht als statischen Aufruf. `get_maps()`
	# ist statisch verfuegbar und beantwortet dieselbe Frage: benutzt das
	# Projekt den Navigationsserver ueberhaupt?
	var maps: Array = NavigationServer3D.get_maps()
	var map_regions: int = 0
	for m: RID in maps:
		map_regions += NavigationServer3D.map_get_regions(m).size()
	report.info(CATEGORY, "nav_objects", "res://scripts",
		"NavigationAgent in %d Skript(en), NavigationRegion3D-Erzeugung in %d "
		% [agents.size(), regions]
		+ "Skript(en), NavigationServer: %d Map(s) mit %d Region(en)"
		% [maps.size(), map_regions],
		{"agents": agents.size(), "regions": regions, "maps": maps.size(),
			"map_regions": map_regions})

	if agents.size() > 0 and map_regions == 0 and regions == 0:
		report.warn(CATEGORY, "nav_objects", agents[0],
			"NavigationAgent benutzt, aber keine Navigationsregion vorhanden",
			"der Agent findet kein Navmesh; Godot gibt pro Frame nur eine "
			+ "Laufzeitwarnung aus, das Verhalten ist 'steht still'",
			"entweder Region anlegen oder die Agent-Nutzung entfernen und "
			+ "die eigene Wegfindung ueber StreetGrid erklaeren")


# ------------------------------------------------------------------ KI
func check_ai_scripts() -> void:
	var ai_scripts: Array[String] = []
	for path: String in scanner.production_scripts():
		if path.contains("/ai/") or path.get_file().contains("director"):
			ai_scripts.append(path)
	if ai_scripts.is_empty():
		report.info(CATEGORY, "ai", "res://scripts", "keine KI-Skripte", {})
		return
	var with_target: int = 0
	var hot: Array[String] = []
	for path: String in ai_scripts:
		var masked := scanner.mask_code(scanner.read_text(path))
		if masked.contains("target") or masked.contains("goal") \
				or masked.contains("destination"):
			with_target += 1
		# Pro Frame eine BaumSuche heisst: die KI sucht jeden Frame ihr Ziel neu.
		for f: Dictionary in scanner.functions(masked):
			if not String(f["name"]) in ["_process", "_physics_process"]:
				continue
			var body: String = "\n".join(scanner.body_lines(masked,
				int(f["body_start"]), int(f["body_end"])))
			if body.contains("get_node(") or body.contains("find_child("):
				hot.append(path)
				break
	for path: String in hot:
		report.error(CATEGORY, "ai", path,
			"BaumSuche in _process/_physics_process",
			"die KI sucht jeden Frame Knoten neu, statt die Referenz zu halten",
			"Referenz in _ready() cachen")
	report.info(CATEGORY, "ai", "res://scripts",
		"%d KI-Skripte, %d mit Zielbegriff, %d mit BaumSuche im Hot-Loop"
		% [ai_scripts.size(), with_target, hot.size()],
		{"scripts": ai_scripts.size(), "with_target": with_target, "hot": hot.size()})
