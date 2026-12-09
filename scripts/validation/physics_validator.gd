class_name PhysicsValidator
extends RefCounted
## Prueft die fertige Welt gegen den echten `PhysicsServer3D`.
##
## Die anderen Validatoren arbeiten auf Daten (Parzellen, Strassen). Hier wird
## das Ergebnis geprueft: was der Spieler tatsaechlich anfasst. Ein Gebaeude
## ohne Collider ist in den Daten perfekt und im Spiel eine Wand, durch die
## man laeuft.
##
## Alle Abfragen laufen ueber `PhysicsDirectSpaceState3D` und brauchen deshalb
## einen bereits eingefuegten Baum mit aktualisierter Physik. Der Aufrufer
## wartet `await physics_frame`, bevor er hier hereingeht.

var report: ValidationReport
var config: ValidationConfig
var space: PhysicsDirectSpaceState3D


func _init(p_report: ValidationReport) -> void:
	report = p_report
	config = ValidationConfig.new()


## Welt holen. Getrennt von `_init`, weil der Baum zu diesem Zeitpunkt noch
## nicht stehen muss.
func attach(world: World3D) -> bool:
	if world == null:
		report.error("physics", "", Vector3.INF,
			"keine World3D — Physik nicht pruefbar", {})
		return false
	space = world.direct_space_state
	if space == null:
		report.error("physics", "", Vector3.INF,
			"PhysicsDirectSpaceState3D nicht verfuegbar", {})
		return false
	return true


# ---------------------------------------------------------- Collider
## Objekte, die eine Kollision BRAUCHEN, aber keine haben.
##
## Gesucht werden `MeshInstance3D`, die weder selbst noch in einem Vorfahren
## einen `CollisionObject3D` haben. Das ist die Sicht des Spielers: ein
## sichtbares Hindernis ohne Kollisionskoerper ist eine Wand zum Durchlaufen.
##
## `ignore` nimmt Knoten aus, die bewusst keine Kollision brauchen (Himmel,
## Decals, Partikel, Vegetation ohne Blockade).
func check_missing_colliders(root: Node, ignore: Array[Node] = [],
		node_name_filter: PackedStringArray = PackedStringArray()) -> int:
	if root == null:
		return 0
	var missing: Array[Node] = []
	var checked: int = 0
	for node: Node in _meshes(root):
		if _is_ignored(node, ignore):
			continue
		if not node_name_filter.is_empty() and not _matches_filter(node, node_name_filter):
			continue
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		checked += 1
		if _has_collision_ancestor(mi):
			continue
		missing.append(mi)
	for node: Node in missing:
		var mi := node as MeshInstance3D
		report.warn("physics", _path_of(mi), _world_pos(mi),
			"sichtbares Mesh ohne CollisionShape3D",
			{"mesh": mi.mesh.get_class(),
				"aabb": mi.mesh.get_aabb().size})
	report.info("physics", _path_of(root), Vector3.INF,
		"%d Meshes geprueft, %d ohne Collider" % [checked, missing.size()],
		{"checked": checked, "missing": missing.size()})
	return missing.size()


static func _meshes(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			out.append(node)
		for child: Node in node.get_children():
			stack.append(child)
	return out


## Hat der Knoten eine Kollision — direkt am Vorfahren ODER als
## Geschwister-Koerper am selben Parent?
##
## Der zweite Fall ist im Projekt der Regelfall: `ChunkGenerator` legt eine
## sichtbare `Ground`-Plane an, die Kollision dazu baut aber
## `ChunkCollision._add_ground()` als eigene `GroundBody`-Knoten unter demselben
## Parent. Ohne diese Pruefung meldete der Validator die Bodenplatte als
## "Mesh ohne Collider" — ein Fehlalarm auf der wichtigsten Flaeche der Welt.
static func _has_collision_ancestor(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur is CollisionObject3D:
			# Ein CollisionObject3D ohne Shape blockiert nichts.
			for child: Node in cur.get_children():
				if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
					return true
		# Geschwister-Koerper am selben Parent: deckt die getrennte
		# Kollisionserzeugung ab.
		var parent: Node = cur.get_parent()
		if parent != null:
			for sibling: Node in parent.get_children():
				if sibling is StaticBody3D or sibling is CharacterBody3D \
						or sibling is RigidBody3D:
					for child: Node in sibling.get_children():
						if child is CollisionShape3D \
								and (child as CollisionShape3D).shape != null:
							return true
		cur = cur.get_parent()
	return false


static func _is_ignored(node: Node, ignore: Array[Node]) -> bool:
	var cur: Node = node
	while cur != null:
		if cur in ignore:
			return true
		cur = cur.get_parent()
	return false


static func _matches_filter(node: Node, filters: PackedStringArray) -> bool:
	var name: String = String(node.name)
	for f: String in filters:
		if name.contains(f):
			return true
	return false


# -------------------------------------------------- Collider gegen Mesh
## Plausibilitaet: passt die Collider-Groesse zum Mesh?
##
## Ein BoxShape3D mit 0.05 m Kantenlaenge an einer 12-m-Fassade blockiert
## nichts; eine Box mit 500 m sperrt die halbe Stadt. Beides ist im Code
## unsichtbar und im Spiel sofort zu merken.
func check_collider_size(root: Node, ignore: Array[Node] = []) -> int:
	if root == null:
		return 0
	var hits: int = 0
	var checked: int = 0
	for body: Node in _collision_bodies(root):
		if _is_ignored(body, ignore):
			continue
		var mesh_bounds := AssetValidator.combined_world_aabb(body, ignore)
		if mesh_bounds.size == Vector3.ZERO:
			continue
		var shape_bounds := _collision_world_aabb(body)
		if shape_bounds.size == Vector3.ZERO:
			continue
		checked += 1
		var ratio: float = _size_ratio(mesh_bounds, shape_bounds)
		if ratio >= config.COLLIDER_RATIO_MIN and ratio <= config.COLLIDER_RATIO_MAX:
			continue
		hits += 1
		var node3d := body as Node3D
		var metrics: Dictionary = {
			"mesh_size": mesh_bounds.size,
			"shape_size": shape_bounds.size,
			"ratio": snappedf(ratio, 0.01),
			"min": config.COLLIDER_RATIO_MIN,
			"max": config.COLLIDER_RATIO_MAX,
		}
		if ratio < config.COLLIDER_RATIO_MIN:
			report.warn("physics", _path_of(body),
				_node_pos(node3d),
				"Collider viel zu klein: %.2f× der Mesh-Groesse" % ratio, metrics)
		else:
			report.warn("physics", _path_of(body), _node_pos(node3d),
				"Collider viel zu gross: %.2f× der Mesh-Groesse" % ratio, metrics)
	report.info("physics", _path_of(root), Vector3.INF,
		"%d Collider gegen Mesh geprueft, %d unplausibel" % [checked, hits],
		{"checked": checked, "hits": hits})
	return hits


## Verhaeltnis der kleinsten gemeinsamen Achse. Die kleinste Achse ist die
## aussagekraeftige: ein Collider, der in x passt und in y nur 5 % hat, laesst
## den Spieler durch die Decke fallen.
static func _size_ratio(mesh: AABB, shape: AABB) -> float:
	var ratios: Array[float] = []
	for axis: String in ["x", "y", "z"]:
		var m: float = mesh.size[axis]
		var s: float = shape.size[axis]
		if m <= 0.0001:
			continue
		ratios.append(s / m)
	if ratios.is_empty():
		return 1.0
	var best: float = ratios[0]
	for r: float in ratios:
		if absf(log(r)) > absf(log(best)):
			best = r
	return best


static func _collision_bodies(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is CollisionObject3D:
			out.append(node)
		for child: Node in node.get_children():
			stack.append(child)
	return out


static func _collision_world_aabb(body: Node) -> AABB:
	var result := AABB()
	var first: bool = true
	for child: Node in body.get_children():
		if not (child is CollisionShape3D):
			continue
		var cs := child as CollisionShape3D
		if cs.shape == null:
			continue
		var box: AABB = cs.global_transform * cs.shape.get_debug_mesh().get_aabb() \
			if cs.shape.get_debug_mesh() != null else AABB()
		if box.size == Vector3.ZERO:
			continue
		if first:
			result = box
			first = false
		else:
			result = result.merge(box)
	return result


# ------------------------------------------------------- Spawn-Freiraum
## Ist der Platz an einem Punkt frei?
##
## `collide_shape()` statt `intersect_shape()`: es liefert die Kollisionspunkte
## und damit auch, WIE tief das Hindernis hineinragt. Ein Spawn, bei dem ein
## Poller 5 cm in die Kapsel ragt, ist spielbar; einer, bei dem eine Wand
## 1 m drinsteht, ist es nicht.
func check_spawn_clearance(points: Array[Dictionary], label: String = "world") -> int:
	if space == null:
		report.error("physics", label, Vector3.INF,
			"check_spawn_clearance ohne PhysicsSpace aufgerufen", {})
		return 0
	var hits: int = 0
	for entry: Dictionary in points:
		var pos: Vector3 = entry.get("position", Vector3.ZERO)
		var name: String = String(entry.get("name", "?"))
		var radius: float = float(entry.get("clearance", config.SPAWN_CLEARANCE))
		# Kapsel in Spielerproportionen: so hoch wie ein Mensch.
		var shape := CapsuleShape3D.new()
		shape.radius = maxf(radius, 0.2)
		shape.height = 2.0
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 1.0)
		query.collision_mask = int(entry.get("collision_mask", 0x7FFFFFFF))
		query.collide_with_bodies = true
		query.collide_with_areas = false
		# `collide_shape()` liefert die KONTAKTPUNKTE als Array[Vector3] —
		# nicht Dictionaries wie `intersect_ray()`. Die Punkte liegen auf der
		# Oberflaeche des Hindernisses; der Abstand zum Mittelpunkt ist damit
		# direkt die Eindringtiefe.
		var result: Array[Vector3] = space.collide_shape(query, 8)
		if result.is_empty():
			continue
		hits += 1
		var center: Vector3 = pos + Vector3.UP * 1.0
		var first: Vector3 = result[0]
		var depth: float = maxf(0.0, radius - center.distance_to(first))
		report.error("physics", label, pos,
			"Spawn \"%s\" ist blockiert (%d Kontakte, %.2f m tief)"
			% [name, result.size(), depth],
			{"clearance": radius, "contacts": result.size(),
				"depth": snappedf(depth, 0.01), "first_contact": first})
	report.info("physics", label, Vector3.INF,
		"%d Spawn-Punkte geprueft, %d blockiert" % [points.size(), hits],
		{"points": points.size(), "blocked": hits})
	return hits


## Steht an jedem Punkt Boden?
##
## Von oberhalb des Punktes nach unten casten. Ein Spawn ohne Boden heisst:
## der Spieler faellt ins Nichts. Ein Boden weiter als `GROUND_TOLERANCE`
## entfernt heisst: er schwebt oder steckt drin.
func check_ground(points: Array[Dictionary], label: String = "world") -> int:
	if space == null:
		report.error("physics", label, Vector3.INF,
			"check_ground ohne PhysicsSpace aufgerufen", {})
		return 0
	var hits: int = 0
	for entry: Dictionary in points:
		var pos: Vector3 = entry.get("position", Vector3.ZERO)
		var name: String = String(entry.get("name", "?"))
		var expected: float = float(entry.get("ground_y", pos.y))
		# `pos - Vector3.DOWN * d` waere `pos + UP * d` — der Strahl lief nach
		# OBEN und traf nie Boden. Deshalb explizit nach unten:
		var from: Vector3 = pos + Vector3.UP * config.GROUND_PROBE_UP
		var to: Vector3 = pos - Vector3.UP * config.GROUND_PROBE_DOWN
		var query := PhysicsRayQueryParameters3D.create(from, to)
		query.collision_mask = int(entry.get("collision_mask", 0x7FFFFFFF))
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			hits += 1
			report.error("physics", label, pos,
				"kein Boden unter Spawn \"%s\"" % name,
				{"probe_from": from, "probe_to": to})
			continue
		var hit_y: float = (hit["position"] as Vector3).y
		var diff: float = absf(hit_y - expected)
		if diff <= config.GROUND_TOLERANCE:
			continue
		hits += 1
		var metrics: Dictionary = {"expected_y": expected, "ground_y": hit_y,
			"diff": snappedf(diff, 0.001), "tolerance": config.GROUND_TOLERANCE}
		if diff > config.GROUND_TOLERANCE * 4.0:
			report.error("physics", label, pos,
				"Spawn \"%s\" %s: Boden bei y = %.2f, erwartet %.2f"
				% [name, "schwebt" if hit_y < expected else "steckt im Boden",
					hit_y, expected], metrics)
		else:
			report.warn("physics", label, pos,
				"Spawn \"%s\": Boden %.2f m neben der Erwartung" % [name, diff],
				metrics)
	report.info("physics", label, Vector3.INF,
		"%d Spawn-Punkte auf Boden geprueft, %d auffaellig"
		% [points.size(), hits], {"points": points.size(), "hits": hits})
	return hits


## Ein Objekt verschwindet, wenn man es anfasst? Gegenprobe zu
## `check_missing_colliders`: hier wird ein Strahl von der Seite gegen ein
## Objekt geschossen, und es muss etwas treffen.
func check_ray_hits_object(from: Vector3, to: Vector3, expect_path: String,
		label: String = "world") -> bool:
	if space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		report.error("physics", label, from,
			"Strahl trifft nichts, erwartet wurde %s" % expect_path,
			{"from": from, "to": to})
		return false
	report.info("physics", label, from,
		"Strahl trifft %s" % _path_of(hit.get("collider", null) as Node), {})
	return true


# --------------------------------------------------------------- Helfer
static func _path_of(node: Node) -> String:
	if node == null:
		return ""
	return String(node.get_path()) if node.is_inside_tree() else String(node.name)


static func _node_pos(node: Node3D) -> Vector3:
	if node == null:
		return Vector3.INF
	return node.global_position if node.is_inside_tree() else node.position


static func _world_pos(node: Node3D) -> Vector3:
	return _node_pos(node)
