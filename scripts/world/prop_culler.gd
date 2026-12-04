class_name PropCuller
extends Node
## Distanz-Culling fuer Strassen-Props.
##
## Befund (gemessen im 3x3-Grid): 101 Props, davon lagen 83 weiter als 120 m
## vom Spieler entfernt, 7 zwischen 60 und 120 m und nur 11 innerhalb von 60 m.
## Alle 101 hingen dauerhaft als MeshInstance3D im Baum und als RigidBody3D im
## Physikraum, obwohl Fog (Dichte 0,0028) und Blickwinkel sie ohnehin
## verschlucken. Auf einer iGPU ist das reine Verschwendung: 101 Draw Calls fuer
## Objekte, die niemand sieht.
##
## Culling heisst hier BEIDES:
##   * Mesh unsichtbar (kein Draw Call),
##   * Koerper eingefroren (kein Solver-Aufwand, keine Broadphase-Eintraege).
##
## Naehe wird mit Hysterese wiederhergestellt (CULL_DISTANCE vs. RESTORE_DISTANCE),
## damit ein Prop an der Grenze nicht jeden Tick umschaltet. Getragene und noch
## fliegende Props bleiben unangetastet — sonst friert der Spieler sein eigenes
## Wurfgeschoss in der Luft ein.

## Ab hier wird ausgeblendet (Meter, horizontal gemessen).
const CULL_DISTANCE: float = 110.0
## Ab hier wieder eingeblendet — bewusst kleiner als CULL_DISTANCE.
const RESTORE_DISTANCE: float = 95.0
## Hoehenunterschied zaehlt nicht: auf einer Bruecke 40 m ueber der Strasse
## sollen die Props darunter nicht als "weit weg" gelten.
const HEIGHT_RELEVANCE_MAX: float = 60.0
## Nur wenige Pruefungen pro Frame: 101 Props im 2-Hz-Takt, gestaffelt.
const BATCH_SIZE: int = 25
const TICK_INTERVAL: float = 0.25
## Ein fliegender Prop wird nicht eingefroren, bevor er ruhig ist.
const FREEZE_MAX_SPEED: float = 1.0

## Der Batcher zeichnet ruhende Props als MultiMesh. Ein gebatchter Prop DARF
## vom Culler nicht direkt aus-/eingeblendet werden: seine eigene MeshInstance3D
## ist aus, sichtbar ist die Kopie in der MultiMesh. Der Culler nimmt ihn
## deshalb zuerst aus dem Batch, dann gilt wieder "Mesh an/aus".
## Reihenfolge im Spiel: Culler laeuft, Batcher zieht nach. Ein Prop, den der
## Batcher gerade nicht mehr zeichnet, ist fuer den Culler ein normaler Prop.
signal prop_culled(prop: Node3D)
signal prop_restored(prop: Node3D)

var player: Node3D = null
var enabled: bool = true
## Optional: bei gesetztem Batcher werden Props vor dem Umschalten
## ausgebatcht (sonst zeichnen MultiMesh und Einzel-Mesh doppelt).
var batcher: PropBatcher = null
var culled_count: int = 0
var restored_count: int = 0

var _timer: float = 0.0
var _cursor: int = 0
## Prop-Instanz-ID -> MeshInstance3D-Kinder. `find_children()` pro Prop und Tick
## war der eigentliche Kostenpunkt: 101 Props in einem Durchlauf = 1,8 ms.
## Mit Cache faellt die Suche weg (die Kinder eines Props aendern sich nicht).
var _meshes: Dictionary = {}
## Prop-Instanz-ID -> vom Culler ausgeblendet. Ohne diese Liste wuerde der
## Batcher einen ausgeblendeten Prop wieder "sichtbar batchen" (er sieht nur ein
## ausgeschaltetes Mesh), der Culler blendet ihn darauf erneut aus: ein
## Endlos-Ping-Pong mit Draw-Call-Flackern. Der Culler ist die Autoritaet fuer
## "sichtbar ja/nein", der Batcher nur fuer "wie gezeichnet".
var _culled: Dictionary = {}
## Ab dieser Groesse wird der Cache ausgeduennt. Props sterben mit ihrem Chunk;
## ohne Pruning waechst das Dictionary ueber einen langen Spielabend monoton
## (jeder besuchte Chunk hinterlaesst 10-16 Eintraege).
const MESH_CACHE_LIMIT: int = 400


func setup(p: Node3D) -> void:
	player = p


func attach_batcher(b: PropBatcher) -> void:
	batcher = b


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = TICK_INTERVAL
	step_batched()


## Ein Culling-Durchlauf ueber alle Props (Tests rufen das direkt auf).
## Gibt die Zahl der in diesem Durchlauf ausgeblendeten Props zurueck.
func step() -> int:
	if not enabled or player == null or not is_instance_valid(player):
		return 0
	var origin: Vector3 = player.global_position
	var culled_now: int = 0
	for p in get_tree().get_nodes_in_group(&"physics_props"):
		if _consider(p as Node3D, origin):
			culled_now += 1
	return culled_now


## Gestaffelter Durchlauf fuer den Spielbetrieb: nur ein Fenster von BATCH_SIZE
## Props pro Tick, damit 101 Props nicht in einem Frame alle auf einmal geprueft
## werden. Bei 500 Props in einem spaeteren Stadtviertel waere der einzelne
## Frame sonst sichtbar.
func step_batched() -> int:
	if not enabled or player == null or not is_instance_valid(player):
		return 0
	var props: Array[Node] = get_tree().get_nodes_in_group(&"physics_props")
	var total: int = props.size()
	if total == 0:
		return 0
	_prune_cache()
	_cursor = _cursor % total
	var origin: Vector3 = player.global_position
	var culled_now: int = 0
	var window: int = mini(BATCH_SIZE, total)
	for i in window:
		if _consider(props[(_cursor + i) % total] as Node3D, origin):
			culled_now += 1
	_cursor = (_cursor + window) % total
	return culled_now


## Prueft einen einzelnen Prop; gibt true zurueck, wenn er gerade ausgeblendet
## wurde.
func _consider(prop: Node3D, origin: Vector3) -> bool:
	if prop == null or not is_instance_valid(prop) or prop.is_queued_for_deletion():
		return false
	# Props eines gerade nachladenden Chunks haengen kurzzeitig NICHT im Baum.
	# `global_position` warnt dann ("Condition !is_inside_tree()") und liefert
	# (0,0,0) — der Prop wuerde als "weit weg" ausgeblendet und bliebe es.
	# Gemessen beim Laden eines Spielstands in einen entfernten Bereich.
	if not prop.is_inside_tree():
		return false
	# Der Batcher zeichnet nur, was der Culler sichtbar laesst.
	if not _culled.has(prop.get_instance_id()):
		if batcher != null:
			batcher.consider(prop)
	var dist: float = _planar_distance(prop.global_position, origin)
	if _is_hidden(prop):
		if dist < RESTORE_DISTANCE:
			_show(prop)
		return false
	if dist > CULL_DISTANCE and _may_cull(prop):
		_hide(prop)
		return true
	return false


static func _planar_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Darf dieser Prop ausgeblendet werden?
## Ruhende Koerper (freeze ODER sleeping ODER kaum Bewegung) sind unkritisch;
## ein geworfener Prop darf nicht mitten im Flug einfrieren.
func _may_cull(prop: Node3D) -> bool:
	if prop.get("carried") == true:
		return false
	var rb := prop as RigidBody3D
	if rb == null:
		return true
	if rb.freeze or rb.sleeping:
		return true
	return rb.linear_velocity.length() <= FREEZE_MAX_SPEED


## "Versteckt" heisst: alle Mesh-Knoten sind unsichtbar. Der RigidBody selbst
## bleibt sichtbar geschaltet (Node3D.visible), damit beim Wiederherstellen
## nicht der gesamte Teilbaum versehentlich aus bleibt.
func _is_hidden(prop: Node3D) -> bool:
	# Gebatcht = sichtbar (die MultiMesh zeichnet ihn), egal was die eigene
	# MeshInstance3D sagt — die ist per Definition aus, solange er im Batch ist.
	if batcher != null and batcher.is_batched(prop):
		return false
	var meshes: Array[Node] = _mesh_nodes(prop)
	if meshes.is_empty():
		return false
	for mi: Node in meshes:
		if (mi as GeometryInstance3D).visible:
			return false
	return true


func _mesh_nodes(prop: Node3D) -> Array[Node]:
	var key: int = prop.get_instance_id()
	var cached: Variant = _meshes.get(key)
	if cached != null:
		# Freigegebene Props koennen ihre ID nicht wiederverwenden, aber der
		# Cache soll nicht unbegrenzt wachsen (Chunks entladen ihre Props).
		var nodes: Array[Node] = cached as Array[Node]
		var alive: bool = true
		for n: Node in nodes:
			if not is_instance_valid(n):
				alive = false
				break
		if alive:
			return nodes
	var out: Array[Node] = []
	for child: Node in prop.find_children("*", "MeshInstance3D", true, false):
		out.append(child)
	_meshes[key] = out
	return out


func _hide(prop: Node3D) -> void:
	if batcher != null:
		batcher.unbatch(prop)
	for mi: Node in _mesh_nodes(prop):
		(mi as GeometryInstance3D).visible = false
	var rb := prop as RigidBody3D
	if rb != null and not rb.freeze:
		rb.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		rb.freeze = true
	_culled[prop.get_instance_id()] = true
	culled_count += 1
	prop_culled.emit(prop)


func _show(prop: Node3D) -> void:
	if batcher != null:
		batcher.unbatch(prop)
	for mi: Node in _mesh_nodes(prop):
		(mi as GeometryInstance3D).visible = true
	var rb := prop as RigidBody3D
	if rb != null and rb.freeze:
		rb.freeze = false
	_culled.erase(prop.get_instance_id())
	restored_count += 1
	prop_restored.emit(prop)


## Hat der Culler diesen Prop ausgeblendet? (Der Batcher fragt das, bevor er
## einen Prop aufnimmt.)
func is_culled(prop: Node3D) -> bool:
	if prop == null or not is_instance_valid(prop):
		return false
	return _culled.has(prop.get_instance_id())


## Wie viele Props sind aktuell ausgeblendet?
func hidden_count() -> int:
	var n: int = 0
	for p in get_tree().get_nodes_in_group(&"physics_props"):
		var prop := p as Node3D
		if prop != null and is_instance_valid(prop) and _is_hidden(prop):
			n += 1
	return n


## Entfernt Cache-Eintraege, deren Prop nicht mehr existiert.
func _prune_cache() -> void:
	if _meshes.size() <= MESH_CACHE_LIMIT:
		return
	var dead: Array[int] = []
	for key: int in _meshes.keys():
		if not is_instance_id_valid(key):
			dead.append(key)
	for key in dead:
		_meshes.erase(key)


func reset() -> void:
	for p in get_tree().get_nodes_in_group(&"physics_props"):
		var prop := p as Node3D
		if prop != null and is_instance_valid(prop):
			_show(prop)
	_meshes.clear()
	_culled.clear()
	culled_count = 0
	restored_count = 0
	_cursor = 0
	_timer = 0.0
