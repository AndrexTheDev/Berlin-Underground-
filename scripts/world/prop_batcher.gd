class_name PropBatcher
extends Node3D
## Zeichnet die ruhenden Strassen-Props als MultiMesh statt als je eigenes
## MeshInstance3D.
##
## Befund: das Distanz-Culling (PropCuller) blendet 85 von 101 Props aus, aber
## die 16 nahen Props kosteten weiterhin je einen eigenen Draw Call (Benchmark:
## 130 Draw Calls, davon 101 im Prop-Anteil). Godots automatisches Batching
## greift bei 16 verschiedenen BoxMesh-Transforms nicht, und gemeinsame
## Materialien/Meshes haben die Zahl der Draw Calls gemessen NICHT gesenkt
## (siehe Kommentar an `main.gd::_prop_material`).
##
## Deshalb die harte Variante: alle ruhenden Props einer Art stecken in EINEM
## `MultiMeshInstance3D` mit einer Einheits-Box, die Groesse steckt im
## Instanz-Transform. Aus N Draw Calls wird 1 pro Art.
##
## Der Handel, den man dabei eingeht:
##  * Die sichtbare Box ist eine KOPIE. Die Physik laeuft weiter auf dem echten
##    `PhysicsProp3D` (RigidBody3D) — das ist die einzige Wahrheit.
##  * Sobald ein Prop sich bewegt, getragen wird oder verlaesst, wird er aus dem
##    Batch genommen und seine eigene MeshInstance3D wieder eingeschaltet. Nur
##    *ruhende* Props sind gebatcht.
##  * Der PropCuller bleibt Herr ueber sichtbar/unsichtbar: er nimmt einen Prop
##    VOR dem Aus-/Einblenden aus dem Batch. Ein gebatchter Prop wird vom Culler
##    nie direkt angefasst, sonst gaebe es zwei Draw Calls fuer ein Objekt.

## Aufnehmen nur bei praktisch stehendem Prop.
## WICHTIG: STATIC_SPEED muss KLEINER sein als WAKE_SPEED. Mit den vertauschten
## Werten (1,0 / 0,75) lag ein Prop, der mit 0,8 m/s nachrutscht, genau in einem
## Fenster, in dem er jeden Frame aufgenommen und sofort wieder verworfen wurde
## (gemessen: 2 von 17 sichtbaren Props blieben dauerhaft Einzel-Mesh).
const STATIC_SPEED: float = 0.35
## Ein bereits gebatchter Prop fliegt erst raus, wenn er DEUTLICH schneller
## ist. Zwischen 0,35 und 0,75 m/s bleibt er also, wie er gerade ist.
const WAKE_SPEED: float = 0.75
## Ab hier wird die Slot-Tabelle kompaktiert (Anteil leerer Slots).
const COMPACT_THRESHOLD: float = 0.5
const COMPACT_MIN_SLOTS: int = 16
## Ein MultiMesh rendert nur, wenn `visible_instance_count > 0`; die
## Puffergroesse waechst in Stufen statt bei jedem neuen Prop um 1.
const CAPACITY_STEP: int = 32
const SCAN_INTERVAL: float = 0.3
const SCAN_BATCH: int = 40

signal prop_batched(prop: Node3D)
signal prop_unbatched(prop: Node3D)

## prop_id -> Batcher-Eintrag
var _batches: Dictionary = {}
## Prop-Instanz-ID -> prop_id (Rueckwaerts-Suche fuer `unbatch()`).
var _owner_of: Dictionary = {}
var enabled: bool = true
## Der Culler ist die Autoritaet fuer "sichtbar ja/nein". Ohne diese Referenz
## wuerde der Batcher einen ausgeblendeten Prop wieder aufnehmen (er sieht nur
## ein ausgeschaltetes Mesh) und der Culler ihn erneut ausblenden.
var culler: PropCuller = null
var batched_count: int = 0
var unbatched_count: int = 0
var _scan_timer: float = 0.0
var _scan_cursor: int = 0
var _name_counter: int = 0
## Props, die im laufenden Frame wachgeworden sind. Waehrend der Iteration ueber
## `_batches` darf kein Batch zerstoert werden, deshalb erst sammeln.
var _waking: Array[Node] = []
## Prop-Instanz-ID -> zuletzt geschriebene Instanz-Transform.
var _written: Dictionary = {}


func _process(delta: float) -> void:
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = SCAN_INTERVAL
		scan()
	_sync_batches()


func attach_culler(c: PropCuller) -> void:
	culler = c


## Ein einzelner Prop, vom Culler angeboten (der Culler ist der Taktgeber).
## Gibt true zurueck, wenn der Prop neu gebatcht wurde.
func consider(prop: Node3D) -> bool:
	return _try_batch(prop as PhysicsProp3D)


## Prueft ein Fenster von Props und batcht die ruhenden. Getrennt von der
## Transform-Synchronisation, weil die Zustandspruefung (freeze/velocity)
## teurer ist als das Schreiben der Transform.
func scan() -> int:
	if not enabled or not is_inside_tree():
		return 0
	var props: Array[Node] = get_tree().get_nodes_in_group(&"physics_props")
	var total: int = props.size()
	if total == 0:
		return 0
	_scan_cursor = _scan_cursor % total
	var window: int = mini(SCAN_BATCH, total)
	var newly: int = 0
	for i in window:
		if _try_batch(props[(_scan_cursor + i) % total] as PhysicsProp3D):
			newly += 1
	_scan_cursor = (_scan_cursor + window) % total
	return newly


## Oeffentlicher Einstieg fuer Tests: ein Synchronisationsschritt (Transforms
## nachziehen, wachgewordene Props ausbuchen).
func sync_now() -> void:
	_sync_batches()


## Nur die Transforms nachziehen (der guenstige Teil, laeuft jeden Frame) und
## dabei pruefen, ob ein gebatchter Prop wachgeworden ist.
func _sync_batches() -> void:
	if not enabled:
		return
	_waking.clear()
	var dead: Array = []
	for key: StringName in _batches.keys():
		var batch: Dictionary = _batches[key] as Dictionary
		var multimesh: MultiMesh = batch["multimesh"]
		var props: Array = batch["props"]
		var visible: int = int(multimesh.visible_instance_count)
		for slot in mini(props.size(), visible):
			# Props sterben mit ihrem Chunk. Erst `is_instance_valid`, DANN
			# casten: `props[slot] as PhysicsProp3D` auf eine freigegebene Node
			# wirft "Trying to cast a freed object" und bricht den Durchlauf ab.
			var value: Variant = props[slot]
			# ACHTUNG: ein freigegebenes Objekt vergleicht sich in GDScript mit
			# `null` als wahr. Nur `typeof()` unterscheidet echte Leerstellen von
			# Leichen; vorher wurde jeder tote Prop als "leerer Slot" uebersprungen
			# und blieb mit toter Referenz im Puffer.
			if typeof(value) == TYPE_NIL:
				continue
			if not is_instance_valid(value):
				dead.append({"key": key, "slot": slot})
				continue
			var prop := value as PhysicsProp3D
			if prop == null:
				continue
			# Props in einem gerade nachladenden Chunk haengen kurzzeitig NICHT im
			# Baum. `global_transform` warnt dann ("Condition !is_inside_tree()")
			# und liefert `Transform3D()` — der Prop landet als Null-Transform im
			# Batch. Gemessen beim Laden eines Spielstands in einen entfernten
			# Bereich: 74 Warnungen, und GUT zaehlt jede als Testfehler.
			#
			# NICHT nur ueberspringen: ein Prop, der den Baum verlaesst, wuerde
			# sonst dauerhaft als eingefrorene Kopie an der alten Stelle stehen
			# bleiben. Erst austragen, dann nachziehen.
			if not prop.is_inside_tree():
				_waking.append(prop)
				continue
			var xf: Transform3D = prop.global_transform
			_write(multimesh, slot,
				prop, Transform3D(xf.basis.orthonormalized() * Basis.from_scale(_size_of(prop, batch)), xf.origin))
			if _is_awake(prop):
				_waking.append(prop)
	for prop in _waking:
		unbatch(prop)
	_waking.clear()
	for entry: Dictionary in dead:
		_forget_slot(entry["key"] as StringName, int(entry["slot"]))


## Ein Slot, dessen Prop nicht mehr existiert: Leerstelle setzen, Buchhaltung
## nachziehen. Ohne das bleibt eine Skalierung-0-Instanz mit toter Referenz im
## Puffer stehen und der Batch waechst monoton.
func _forget_slot(key: StringName, slot: int) -> void:
	var batch: Dictionary = _batches.get(key, {})
	if batch.is_empty():
		return
	var props: Array = batch["props"]
	if slot < 0 or slot >= props.size():
		return
	var ids: Array = batch["ids"]
	var dead_id: int = int(ids[slot]) if slot < ids.size() else 0
	props[slot] = null
	if slot < ids.size():
		ids[slot] = 0
	(batch["sizes"] as Dictionary).erase(dead_id)
	(batch["multimesh"] as MultiMesh).set_instance_transform(slot,
		Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	batch["live"] = maxi(int(batch["live"]) - 1, 0)
	if int(batch["live"]) <= 0:
		(batch["multimesh"] as MultiMesh).visible_instance_count = 0
		(batch["node"] as Node).visible = false
		return
	_trim_tail(key)


## Leerstellen am ENDE des Puffers abschneiden. Sie zeichnen nichts (Skalierung
## 0), kosten aber Instanz-Speicher, und `visible_instance_count` ist die Zahl,
## die der Benchmark als "im Batch" ausweist.
func _trim_tail(key: StringName) -> void:
	var batch: Dictionary = _batches.get(key, {})
	if batch.is_empty():
		return
	var props: Array = batch["props"]
	var ids: Array = batch["ids"]
	var multimesh: MultiMesh = batch["multimesh"]
	var trimmed: int = 0
	while not props.is_empty() and props[props.size() - 1] == null:
		props.pop_back()
		if not ids.is_empty():
			ids.pop_back()
		trimmed += 1
	if trimmed == 0:
		return
	multimesh.visible_instance_count = mini(props.size(), int(multimesh.visible_instance_count))


## Schreibt die Transform einer Instanz. Der Puffer liegt im RenderingServer und
## ist im Headless-Betrieb nicht zuruecklesbar (`get_instance_transform` liefert
## dort die Identitaet), deshalb wird zusaetzlich mitgeschrieben, was gesetzt
## wurde. Nur so ist die Zuordnung "Prop -> Instanz-Transform" testbar.
func _write(multimesh: MultiMesh, slot: int, prop: Node3D, xf: Transform3D) -> void:
	multimesh.set_instance_transform(slot, xf)
	_written[prop.get_instance_id()] = xf


## Zuletzt geschriebene Transform dieses Props (Tests; nicht aus dem
## RenderingServer gelesen).
func written_transform(prop: Node3D) -> Transform3D:
	if prop == null or not is_instance_valid(prop):
		return Transform3D()
	var cached: Variant = _written.get(prop.get_instance_id())
	if cached == null:
		return Transform3D()
	return cached as Transform3D


func _is_awake(prop: PhysicsProp3D) -> bool:
	if prop.carried or not prop.is_inside_tree():
		return true
	if prop.freeze or prop.sleeping:
		return false
	return prop.linear_velocity.length() > WAKE_SPEED


func _try_batch(prop: PhysicsProp3D) -> bool:
	if prop == null or not is_instance_valid(prop) or prop.is_queued_for_deletion() or prop.has_meta(&"no_batch"):
		return false
	if _owner_of.has(prop.get_instance_id()):
		return false
	if prop.carried:
		return false
	if culler != null and culler.is_culled(prop):
		return false
	# Nur ruhende Props. Ein fallender Prop bleibt Einzel-Mesh, bis er liegt.
	if not prop.freeze and not prop.sleeping and prop.linear_velocity.length() > STATIC_SPEED:
		return false
	return batch(prop)


## Nimmt einen Prop in den Batch seiner Art auf. Die eigene MeshInstance3D wird
## abgeschaltet — ab jetzt zeichnet die MultiMesh-Kopie.
func batch(prop: PhysicsProp3D) -> bool:
	if prop == null or not is_instance_valid(prop):
		return false
	if _owner_of.has(prop.get_instance_id()):
		return false
	var meshes: Array[Node] = _prop_meshes(prop)
	if meshes.is_empty():
		return false
	var source := meshes[0] as MeshInstance3D
	if source.mesh == null:
		return false
	var key: StringName = _key_of(prop)
	var batch: Dictionary = _batches.get(key, {})
	if batch.is_empty():
		batch = _create_batch(key, source)
		_batches[key] = batch
		if batch.is_empty():
			return false
	var props: Array = batch["props"]
	var ids: Array = batch["ids"]
	var multimesh: MultiMesh = batch["multimesh"]
	# Erster freier Slot (Leerstellen werden wiederverwendet).
	var slot: int = props.find(null)
	if slot < 0:
		slot = props.size()
		props.append(null)
		ids.append(0)
	if slot >= multimesh.instance_count:
		_grow(multimesh, slot + 1)
	props[slot] = prop
	ids[slot] = prop.get_instance_id()
	batch["live"] = int(batch["live"]) + 1
	# Wiederbelebter Batch: Knoten wieder einblenden (siehe Kommentar in `unbatch`).
	(batch["node"] as Node).visible = true
	batch["sizes"][prop.get_instance_id()] = _mesh_size(source, prop)
	var xf: Transform3D = prop.global_transform
	_write(multimesh, slot, prop,
		Transform3D(xf.basis.orthonormalized() * Basis.from_scale(batch["sizes"][prop.get_instance_id()]), xf.origin))
	multimesh.visible_instance_count = maxi(int(multimesh.visible_instance_count), slot + 1)
	for mi: Node in meshes:
		(mi as GeometryInstance3D).visible = false
	_owner_of[prop.get_instance_id()] = key
	batched_count += 1
	prop_batched.emit(prop)
	return true


## Nimmt einen Prop wieder aus dem Batch (Physik wird aktiv, Tragen, Feuer,
## Culler will ihn ausblenden). Gibt true zurueck, wenn er gebatcht war.
func unbatch(prop: Node3D) -> bool:
	if prop == null or not is_instance_valid(prop):
		return false
	var key: Variant = _owner_of.get(prop.get_instance_id())
	if key == null:
		return false
	var batch: Dictionary = _batches.get(key, {})
	if batch.is_empty():
		_owner_of.erase(prop.get_instance_id())
		return false
	var props: Array = batch["props"]
	var ids: Array = batch["ids"]
	var slot: int = props.find(prop)
	if slot >= 0:
		props[slot] = null
		ids[slot] = 0
		# Leerstelle: Skalierung 0 statt Index-Verschiebung (sonst muessten alle
		# Slots dahinter neu geschrieben werden).
		(batch["multimesh"] as MultiMesh).set_instance_transform(slot,
			Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		batch["live"] = maxi(int(batch["live"]) - 1, 0)
	(batch["sizes"] as Dictionary).erase(prop.get_instance_id())
	for mi: Node in _prop_meshes(prop):
		(mi as GeometryInstance3D).visible = true
	_owner_of.erase(prop.get_instance_id())
	unbatched_count += 1
	prop_unbatched.emit(prop)
	# Leere Batches NICHT zerstoeren: der Culler blendet Props im Sekundentakt
	# ein und aus, jeder Zyklus wuerde einen neuen Knoten erzeugen (gemessen:
	# 24 statt 6 Batches, 16 davon leere Leichen in der Deferred-Queue). Ein
	# MultiMesh mit `visible_instance_count = 0` erzeugt KEINEN Draw Call — er
	# darf also ruhig stehen bleiben. Maximal ein Knoten pro Prop-Art.
	if int(batch["live"]) <= 0:
		(batch["multimesh"] as MultiMesh).visible_instance_count = 0
		(batch["node"] as Node).visible = false
	elif props.size() >= COMPACT_MIN_SLOTS and _dead_ratio(batch) >= COMPACT_THRESHOLD:
		_compact(StringName(key))
	return true


static var _unit_box_mesh: BoxMesh = null


static func _unit_box() -> BoxMesh:
	# Alle Batches teilen sich EIN Mesh (1-m-Wuerfel). Vorher hatte jeder Prop
	# sein eigenes BoxMesh; fuer MultiMesh muss die Geometrie identisch sein,
	# die Groesse kommt aus dem Instanz-Transform.
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE
	return _unit_box_mesh


func _create_batch(key: StringName, source: MeshInstance3D) -> Dictionary:
	if not is_inside_tree():
		return {}
	var multimesh := MultiMesh.new()
	multimesh.mesh = _unit_box() if source.mesh is BoxMesh else source.mesh
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.instance_count = CAPACITY_STEP
	multimesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	# Name immer explizit: ein leerer StringName fuehrt zu einem automatischen
	# Namen "@MultiMeshInstance3D@28314" — nicht lesbar und im Benchmark nicht
	# zuzuordnen (gemessen: zwei solcher Knoten im PropBatcher).
	# Eindeutig: Godot vergibt bei doppelten Namen "@MultiMeshInstance3D@N" und
	# im Benchmark sind diese Knoten dann nicht zuzuordnen (gemessen: 16 Stueck).
	node.name = "Batch_%s_%d" % [String(key), _name_counter]
	_name_counter += 1
	node.multimesh = multimesh
	# Material der Art: die MultiMesh zeichnet alle Instanzen mit einem
	# Material, genau wie vorher alle Props einer Art dasselbe Material teilten.
	node.material_override = source.material_override
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.visibility_range_end = 120.0
	node.visibility_range_end_margin = 10.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(node)
	return {
		"node": node,
		"multimesh": multimesh,
		"props": [] as Array,
		"ids": [] as Array,
		"live": 0,
		"sizes": {},
	}


## MultiMesh.instance_count vergroessern. Godot kopiert den alten Puffer beim
## Vergroessern nicht zuverlaessig, deshalb die belegten Transforms selbst
## mitnehmen.
func _grow(multimesh: MultiMesh, needed: int) -> void:
	var old: int = multimesh.instance_count
	if needed <= old:
		return
	var saved: Array[Transform3D] = []
	for i in old:
		saved.append(multimesh.get_instance_transform(i))
	var target: int = old
	while target < needed:
		target += CAPACITY_STEP
	multimesh.instance_count = target
	for i in saved.size():
		multimesh.set_instance_transform(i, saved[i])


func _size_of(prop: Node3D, batch: Dictionary) -> Vector3:
	var sizes: Dictionary = batch["sizes"]
	var cached: Variant = sizes.get(prop.get_instance_id())
	if cached != null:
		return cached as Vector3
	var out := Vector3.ONE
	for mi: Node in _prop_meshes(prop):
		if (mi as MeshInstance3D).mesh is BoxMesh:
			out = ((mi as MeshInstance3D).mesh as BoxMesh).size
			break
	sizes[prop.get_instance_id()] = out
	return out


func _mesh_size(source: MeshInstance3D, _prop: Node3D) -> Vector3:
	if source.mesh is BoxMesh:
		return (source.mesh as BoxMesh).size
	return Vector3.ONE


func _dead_ratio(batch: Dictionary) -> float:
	var props: Array = batch["props"]
	if props.is_empty():
		return 1.0
	return 1.0 - float(batch["live"]) / float(props.size())


## Schiebt alle belegten Slots nach vorn und kuerzt `visible_instance_count`.
func _compact(key: StringName) -> void:
	var batch: Dictionary = _batches.get(key, {})
	if batch.is_empty():
		return
	var multimesh: MultiMesh = batch["multimesh"]
	var props: Array = batch["props"]
	var survivors: Array = []
	for prop: Variant in props:
		if prop != null and is_instance_valid(prop):
			survivors.append(prop)
	for i in survivors.size():
		var prop := survivors[i] as Node3D
		# Wie in `_sync_batches`: ein Prop kann gueltig, aber gerade nicht im
		# Baum sein (Chunk im Nachladen). `global_transform` warnt dann und
		# liefert `Transform3D()`; der Prop bekommt eine Null-Matrix.
		if not prop.is_inside_tree():
			continue
		var xf: Transform3D = prop.global_transform
		_write(multimesh, i, prop,
			Transform3D(xf.basis.orthonormalized() * Basis.from_scale(_size_of(prop, batch)), xf.origin))
	var survivor_ids: Array = []
	for prop: Variant in survivors:
		survivor_ids.append((prop as Node).get_instance_id())
	batch["props"] = survivors
	batch["ids"] = survivor_ids
	batch["live"] = survivors.size()
	multimesh.visible_instance_count = survivors.size()


func _destroy_batch(key: StringName) -> void:
	var batch: Dictionary = _batches.get(key, {})
	if batch.is_empty():
		return
	var node: Variant = batch.get("node")
	if node != null and is_instance_valid(node):
		(node as Node).queue_free()
	_batches.erase(key)


func _prop_meshes(prop: Node3D) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in prop.find_children("*", "MeshInstance3D", true, false):
		out.append(child)
	return out


func _key_of(prop: PhysicsProp3D) -> StringName:
	var id: StringName = prop.prop_id
	if id == &"":
		return &"unknown"
	return id


func is_batched(prop: Node3D) -> bool:
	if prop == null or not is_instance_valid(prop):
		return false
	return _owner_of.has(prop.get_instance_id())


func batched_group_count() -> int:
	return _batches.size()


## Alle Multimesh-Knoten (fuer den Benchmark: jeder ist ein Draw Call).
func batch_nodes() -> Array[Node]:
	var out: Array[Node] = []
	for key: StringName in _batches.keys():
		var node: Variant = (_batches[key] as Dictionary).get("node")
		if node != null and is_instance_valid(node):
			out.append(node as Node)
	return out


## Zahl der tatsaechlich belegten Slots (ohne Leerstellen). Der Benchmark weist
## beides aus: belegte Slots und die Puffergroesse.
func live_instance_total() -> int:
	var n: int = 0
	for key: StringName in _batches.keys():
		n += int((_batches[key] as Dictionary)["live"])
	return n


func instance_count_total() -> int:
	var n: int = 0
	for key: StringName in _batches.keys():
		n += int(((_batches[key] as Dictionary)["multimesh"] as MultiMesh).visible_instance_count)
	return n


func reset() -> void:
	for key: StringName in _batches.keys():
		var batch: Dictionary = _batches[key] as Dictionary
		for prop: Variant in batch["props"]:
			if prop != null and is_instance_valid(prop):
				for mi: Node in _prop_meshes(prop as Node3D):
					(mi as GeometryInstance3D).visible = true
		var node: Variant = batch.get("node")
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	_batches.clear()
	_owner_of.clear()
	_waking.clear()
	_written.clear()
	batched_count = 0
	unbatched_count = 0
	_scan_cursor = 0
	_scan_timer = 0.0
