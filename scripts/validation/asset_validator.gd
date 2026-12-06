class_name AssetValidator
extends RefCounted
## Prueft instanziierte 3D-Assets auf Masstab, Achsen und Pivot.
##
## Der Kern ist die kombinierte Welt-AABB: sie ist das einzige Masstab-Merkmal,
## das ohne Blick auf den Viewport belastbar ist. Ein Modell, das in Blender
## 120 Einheiten hoch exportiert wurde, sieht in Godot "richtig" aus, bis es
## neben einem Gebaeude steht — die AABB zeigt es sofort.
##
## Alle Pruefungen nehmen einen Knoten und eine Kategorie. Die Kategorie
## bestimmt den Sollbereich aus `ValidationConfig.PROFILES`.

var report: ValidationReport
var config: ValidationConfig


func _init(p_report: ValidationReport) -> void:
	report = p_report
	config = ValidationConfig.new()


# --------------------------------------------------------------- AABB
## Kombinierte WELT-AABB aller sichtbaren MeshInstance3D unter `root`.
##
## Warum Welt-AABB und nicht lokal: die Groesse eines Assets ist nur in
## Relation zur Welt sinnvoll. Ein Parent, der 0.01 skaliert, macht aus einem
## korrekten Modell ein Spielzeug — im lokalen AABB ist davon nichts zu sehen.
##
## `skip` erlaubt, Teile auszunehmen (z. B. eine LOD-Huelle oder einen
## Debug-Marker, der bewusst groesser ist).
static func combined_world_aabb(root: Node, skip: Array[Node] = []) -> AABB:
	var result := AABB()
	var first: bool = true
	for node: Node in _visuals(root, skip):
		var bounds := _node_aabb(node)
		if bounds.size == Vector3.ZERO:
			continue
		if first:
			result = bounds
			first = false
		else:
			result = result.merge(bounds)
	return result


## Wie viele sichtbare Meshes tragen zur AABB bei? Ein Asset ohne Mesh ist
## entweder ein reiner Marker oder ein kaputter Import — die Zahl macht den
## Unterschied sichtbar.
static func visual_count(root: Node, skip: Array[Node] = []) -> int:
	return _visuals(root, skip).size()


static func _visuals(root: Node, skip: Array[Node]) -> Array[Node]:
	var out: Array[Node] = []
	if root == null:
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == null or node in skip:
			continue
		if node is VisualInstance3D and not (node is Node3D and not (node as Node3D).is_visible_in_tree()):
			if node is MeshInstance3D or node is MultiMeshInstance3D:
				if _mesh_of(node) != null:
					out.append(node)
		for child: Node in node.get_children():
			stack.append(child)
	out.sort_custom(func(a: Node, b: Node) -> bool:
		return String(a.get_path()) < String(b.get_path()))
	return out


static func _mesh_of(node: Node) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	if node is MultiMeshInstance3D:
		var mm: MultiMesh = (node as MultiMeshInstance3D).multimesh
		return mm.mesh if mm != null else null
	return null


## Welt-AABB eines einzelnen Visuals. Bei MultiMesh wird ueber alle Instanzen
## vereinigt — sonst waere ein Chunk mit 40 Gebaeuden so gross wie ein Gebaeude.
static func _node_aabb(node: Node) -> AABB:
	var visual := node as VisualInstance3D
	if visual == null:
		return AABB()
	if node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		var mm: MultiMesh = mmi.multimesh
		if mm == null or mm.mesh == null or mm.instance_count == 0:
			return AABB()
		var result := AABB()
		var first: bool = true
		for i: int in mm.instance_count:
			var xf: Transform3D = mmi.global_transform * mm.get_instance_transform(i)
			var box: AABB = _transform_aabb(mm.mesh, xf)
			if first:
				result = box
				first = false
			else:
				result = result.merge(box)
		return result
	return _transform_aabb(_mesh_of(node), visual.global_transform)


## AABB eines Meshes nach Anwendung einer Transform.
##
## `Mesh.get_aabb()` ist eine OBERGRENZE (Godot liefert die Huelle, nicht die
## tatsaechlichen Eckpunkte). Fuer eine Masstabpruefung ist das die richtige
## Wahl: eine Huelle, die schon zu klein ist, ist ein sicherer Befund.
static func _transform_aabb(mesh: Mesh, xf: Transform3D) -> AABB:
	if mesh == null:
		return AABB()
	return xf * mesh.get_aabb()


# --------------------------------------------------------------- Pruefungen
## Vollpruefung eines Assets gegen eine Kategorie. Gibt die gemessene AABB
## zurueck, damit der Aufrufer weiterrechnen kann.
##
## `expect_pivot_on_ground` abschaltbar: ein Baum, der als Kind eines
## Containers mit y-Offset haengt, hat seine Sohle nicht bei 0 — das ist kein
## Fehler des Assets.
func validate_asset(root: Node, category: String, node_path: String = "",
		expect_pivot_on_ground: bool = true,
		skip: Array[Node] = []) -> AABB:
	if root == null:
		report.error("asset", node_path, Vector3.INF,
			"Asset-Knoten existiert nicht", {"category": category})
		return AABB()

	var path: String = node_path
	if path == "":
		path = String(root.get_path()) if root.is_inside_tree() else String(root.name)

	var bounds := combined_world_aabb(root, skip)
	var mesh_count := visual_count(root, skip)
	var pos: Vector3 = (root as Node3D).global_position if root is Node3D else Vector3.INF

	if mesh_count == 0:
		report.warn("asset", path, pos,
			"kein sichtbares Mesh — AABB nicht messbar",
			{"category": category})
		return bounds

	_check_scale_profile(bounds.size, category, path, pos)
	_check_basis(root, path, pos)
	_check_pivot(bounds, expect_pivot_on_ground, path, pos, category)
	return bounds


## Sollmasse gegen die Kategorie-AABB pruefen.
##
## Gemeldet wird der Faktor, nicht nur "zu gross": "Faktor 6.2" sagt sofort,
## ob eine Einheit verwechselt wurde (Faktor 10) oder das Modell wirklich
## falsch ist.
func _check_scale_profile(size: Vector3, category: String, path: String,
		pos: Vector3) -> void:
	var prof: Variant = config.profile(category)
	if prof == null:
		report.warn("asset", path, pos,
			"unbekannte Kategorie \"%s\" — kein Sollmass" % category,
			{"category": category, "size": size,
				"known": ",".join(config.categories())})
		return
	var profile: Dictionary = prof
	var nominal: Vector3 = profile["nominal"]
	var lo: Vector3 = profile["min"]
	var hi: Vector3 = profile["max"]

	# Gesamtfaktor gegen den Richtwert: das groesste Achsenverhaeltnis
	# entscheidet. Eine Achse reicht, um zu sagen "das Modell ist falsch".
	var worst_axis: String = "x"
	var worst_factor: float = 1.0
	for axis: String in ["x", "y", "z"]:
		var actual: float = size[axis]
		var expect: float = nominal[axis]
		if expect <= 0.0001:
			continue
		var factor: float = actual / expect
		var deviation: float = maxf(factor, 1.0 / maxf(factor, 0.0001))
		if deviation > maxf(worst_factor, 1.0 / maxf(worst_factor, 0.0001)):
			worst_axis = axis
			worst_factor = factor

	var outside: Array[String] = []
	for axis: String in ["x", "y", "z"]:
		if size[axis] < lo[axis] or size[axis] > hi[axis]:
			outside.append("%s=%.2f (soll %.2f..%.2f)" % [axis, size[axis],
				lo[axis], hi[axis]])

	if outside.is_empty():
		report.info("asset", path, pos,
			"%s: Masse im Sollbereich" % category,
			{"size": size, "nominal": nominal})
		return

	var metrics: Dictionary = {
		"category": category,
		"size": size,
		"nominal": nominal,
		"outside": ",".join(outside),
		"worst_axis": worst_axis,
		"worst_factor": snappedf(worst_factor, 0.01),
	}

	# Der Faktor entscheidet ueber die Schwere: eine Abmessung knapp ausserhalb
	# der Spanne ist ein Hinweis, Faktor < 0.25 oder > 4.0 ist ein Fehler.
	if worst_factor < config.SCALE_FACTOR_MIN or worst_factor > config.SCALE_FACTOR_MAX:
		report.error("asset", path, pos,
			"%s falsch skaliert: %s — Faktor %.2f auf Achse %s"
			% [category, ", ".join(outside), worst_factor, worst_axis], metrics)
	else:
		report.warn("asset", path, pos,
			"%s ausserhalb der Spanne: %s" % [category, ", ".join(outside)],
			metrics)


## Negative Skalierung (gespiegelte Achsen) und entartete Einzelachsen.
##
## `basis.determinant() <= 0` heisst: mindestens eine Achse ist gespiegelt.
## Das ist nicht immer ein Fehler (ein Linkslenker-Modell aus einem
## Rechtslenker-Asset ist Absicht), aber in Kombination mit Backface-Culling
## sieht man plötzlich Innenwaende. Deshalb WARN und nicht ERROR — ausser der
## Faktor ist entartet.
func _check_basis(root: Node, path: String, pos: Vector3) -> void:
	var det: float = 1.0
	if root is Node3D:
		det = (root as Node3D).global_transform.basis.determinant()
	if det <= 0.0:
		report.warn("asset", path, pos,
			"negativer Basis-Determinant (%.4f): Achse gespiegelt" % det,
			{"determinant": snappedf(det, 0.0001)})

	# Einzelachsen durch den GANZEN Teilbaum, nicht nur die Wurzel: der Fehler
	# sitzt oft in einem Kind, das jemand auf 0 skaliert hat.
	for node: Node in _all_node3d(root):
		if node == root:
			continue
		var s: Vector3 = (node as Node3D).scale
		for axis: String in ["x", "y", "z"]:
			var v: float = s[axis]
			if absf(v) <= config.AXIS_SCALE_MIN or absf(v) >= config.AXIS_SCALE_MAX:
				var child_path: String = String(node.get_path()) \
					if node.is_inside_tree() else path + "/" + String(node.name)
				report.error("asset", child_path, pos,
					"unplausible Skalierung %s=%.4f" % [axis, v],
					{"axis": axis, "scale": v,
						"min": config.AXIS_SCALE_MIN,
						"max": config.AXIS_SCALE_MAX})


## Pivot: liegt die Sohle des Assets auf y = 0?
##
## `aabb.position.y` ist die Unterkante in WELTkoordinaten. Ein Gebaeude, das
## mit y = 2.0 anfaengt, schwebt zwei Meter in der Luft; eines mit y = -1.5
## steckt im Boden. Beides faellt im Viewport kaum auf, in der Kollision
## sofort.
func _check_pivot(bounds: AABB, expected: bool, path: String, pos: Vector3,
		category: String) -> void:
	if not expected:
		return
	var offset: float = bounds.position.y
	var distance: float = absf(offset)
	if distance <= config.MAX_PIVOT_OFFSET:
		report.info("asset", path, pos,
			"%s: Pivot auf dem Boden (%.3f m)" % [category, offset],
			{"pivot_y": snappedf(offset, 0.001)})
		return
	var metrics: Dictionary = {
		"pivot_y": snappedf(offset, 0.001),
		"tolerance": config.MAX_PIVOT_OFFSET,
		"category": category,
	}
	if distance > config.PIVOT_OFFSET_ERROR:
		report.error("asset", path, pos,
			"%s %s: Unterkante bei y = %.2f m (Toleranz %.2f)"
			% [category, "schwebt" if offset > 0.0 else "steckt im Boden",
				offset, config.MAX_PIVOT_OFFSET], metrics)
	else:
		report.warn("asset", path, pos,
			"%s: Unterkante bei y = %.2f m (Toleranz %.2f)"
			% [category, offset, config.MAX_PIVOT_OFFSET], metrics)


static func _all_node3d(root: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Node3D:
			out.append(node as Node3D)
		for child: Node in node.get_children():
			stack.append(child)
	return out


# --------------------------------------------------------------- Batch
## Prueft alle Kinder von `root`, die als Asset gelten, gegen `category`.
##
## Fuer Chunks: `ChunkGenerator` baut Gebaeude als MultiMesh, nicht als eigene
## Nodes. Der Aufrufer uebergibt deshalb die Parzellen-Liste direkt an
## `validate_boxes()` — siehe `tests/validate_world.gd`.
func validate_children(root: Node, category: String,
		expect_pivot_on_ground: bool = true) -> int:
	if root == null:
		return 0
	var checked: int = 0
	for child: Node in root.get_children():
		if child is Node3D:
			validate_asset(child, category, "", expect_pivot_on_ground)
			checked += 1
	report.info("asset", String(root.get_path()) if root.is_inside_tree() else "",
		Vector3.INF, "%d Assets als \"%s\" geprueft" % [checked, category],
		{"count": checked, "category": category})
	return checked


## Prueft reine Box-Beschreibungen (Parzellen) gegen ein Profil.
##
## Getrennt von `validate_asset()`, weil die Karte ihre Gebaeude als Daten
## haelt (Center/Size/Height in `WorldBuilder.get_parcels()`) und nicht als
## Nodes. Beide Wege muessen dieselben Regeln anwenden — sonst driftet die
## Pruefung von der Realitaet weg.
func validate_boxes(boxes: Array[Dictionary], category: String,
		label: String) -> int:
	var prof: Variant = config.profile(category)
	if prof == null:
		report.warn("asset", label, Vector3.INF,
			"unbekannte Kategorie \"%s\"" % category, {"category": category})
		return 0
	var profile: Dictionary = prof
	var nominal: Vector3 = profile["nominal"]
	var lo: Vector3 = profile["min"]
	var hi: Vector3 = profile["max"]
	var bad: int = 0
	for box: Dictionary in boxes:
		var size: Vector3 = box.get("size", Vector3.ZERO)
		var center: Vector3 = box.get("center", Vector3.ZERO)
		var outside: PackedStringArray = []
		for axis: String in ["x", "y", "z"]:
			if size[axis] < lo[axis] or size[axis] > hi[axis]:
				outside.append("%s=%.2f" % [axis, size[axis]])
		if outside.is_empty():
			continue
		var worst: float = 1.0
		for axis: String in ["x", "y", "z"]:
			var expect: float = nominal[axis]
			if expect <= 0.0001:
				continue
			var f: float = size[axis] / expect
			if f < 1.0:
				f = 1.0 / maxf(f, 0.0001)
			worst = maxf(worst, f)
		bad += 1
		var metrics: Dictionary = {"category": category, "size": size,
			"nominal": nominal, "factor": snappedf(worst, 0.01)}
		if worst < config.SCALE_FACTOR_MIN or worst > config.SCALE_FACTOR_MAX:
			report.error("asset", label, center,
				"%s falsch dimensioniert: %s" % [category, ", ".join(outside)],
				metrics)
		else:
			report.warn("asset", label, center,
				"%s ausserhalb der Spanne: %s" % [category, ", ".join(outside)],
				metrics)
	report.info("asset", label, Vector3.INF,
		"%d %s-Boxen geprueft, %d ausserhalb der Spanne"
		% [boxes.size(), category, bad],
		{"count": boxes.size(), "outside": bad})
	return bad
