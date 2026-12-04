class_name MissionScene
extends Node
## Haelt die gebaute Szene einer laufenden Mission am Leben.
##
## Aufgaben, die `MissionSceneBuilder` bewusst nicht hat (weil er nur baut):
##  * Szene anlegen, wenn eine Mission startet
##  * Szene abbauen, wenn sie endet — sonst stapeln sich die Figuren jeder
##    gestarteten Mission am selben Ort (18 Buerger + 7 Touristen + 13 Kottis
##    + ... an einem Fleck waeren 60 Koerper = 1 560 Draw Calls)
##  * Zielmarkierung mit dem Fortschritt faerben, damit der Spieler sieht,
##    was er tun soll
##  * Signale der Figuren weiterreichen (ein getroffener Wache-NPC kann eine
##    Mission ausloesen — die Missionslogik zaehlt Ereignisse, nicht Nodes)
##
## Das Node haengt an `main.gd`, nicht an der Szene selbst: die Szene ist ein
## Kind, das ersetzt wird.

signal scene_built(mission_id: String, root: Node3D)
signal scene_cleared(mission_id: String)
## Eine Figur der Szene ist gestorben (Rolle aus den Missionsdaten).
signal actor_died(mission_id: String, role: String)

var _scenes: Dictionary = {}     ## mission_id -> Node3D
var _parent: Node3D = null


func setup(parent: Node3D) -> void:
	_parent = parent


## Baut die Szene einer Mission. Idempotent: zweimal starten baut nicht doppelt.
func build_for(mission: Dictionary) -> Node3D:
	var id: String = String(mission.get("id", ""))
	if id.is_empty():
		return null
	if _scenes.has(id):
		return _scenes[id]
	if mission.get("scene", null) == null:
		# Mission ohne Szene: kein Fehler, sie laeuft wie vorher (Zielzone,
		# Zaehler). Nicht jede Mission braucht Figuren.
		return null
	var root: Node3D = MissionSceneBuilder.build(mission, _parent)
	if root == null:
		return null
	_scenes[id] = root
	_connect_actors(id, root)
	scene_built.emit(id, root)
	return root


func clear(mission_id: String) -> void:
	var root: Variant = _scenes.get(mission_id, null)
	if root == null:
		return
	# Erst abhaengen, dann freigeben: `queue_free()` allein laesst die Figuren
	# bis zum Frameende stehen (im Werkbank-Test gemessen: zwei Modelle in der
	# Hand fuer einen Frame).
	var node: Node3D = root
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()
	_scenes.erase(mission_id)
	scene_cleared.emit(mission_id)


func clear_all() -> void:
	for id: Variant in _scenes.keys():
		clear(String(id))


func has_scene(mission_id: String) -> bool:
	return _scenes.has(mission_id)


func scene_of(mission_id: String) -> Node3D:
	var raw: Variant = _scenes.get(mission_id, null)
	return raw as Node3D if raw is Node3D else null


func _connect_actors(mission_id: String, root: Node3D) -> void:
	var actor_root: Node = root.get_node_or_null(NodePath("Actors"))
	if actor_root == null:
		return
	for child: Node in actor_root.get_children():
		var actor: HumanoidActor = child as HumanoidActor
		if actor == null:
			continue
		actor.died.connect(_on_actor_died.bind(mission_id, actor))


func _on_actor_died(_actor: HumanoidActor, mission_id: String, node: HumanoidActor) -> void:
	var role: String = String(node.get_meta(&"mission_role", "civilian"))
	actor_died.emit(mission_id, role)


## Zielmarkierung auf den Fortschritt faerben (0..1). Rot -> Gelb -> Gruen:
## der Spieler sieht aus der Ferne, wie weit er ist, ohne HUD-Text.
func set_progress(mission_id: String, progress: float) -> bool:
	var root: Node3D = scene_of(mission_id)
	if root == null:
		return false
	var ring: Node = root.get_node_or_null(NodePath("ObjectiveRing"))
	if ring == null:
		return false
	var t: float = clampf(progress, 0.0, 1.0)
	var farbe := Color(0.95, 0.18, 0.12).lerp(Color(0.20, 0.85, 0.30), t)
	for child: Node in ring.get_children():
		var inst: MeshInstance3D = child as MeshInstance3D
		if inst == null:
			continue
		var mat: Material = inst.material_override
		if mat is StandardMaterial3D:
			# Eigene Kopie: das Material wird mit anderen Szenen geteilt, ein
			# direktes Faerben wuerde alle Markierungen umfaerben.
			var kopie: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
			kopie.albedo_color = Color(farbe.r, farbe.g, farbe.b, 0.55)
			inst.material_override = kopie
	return true


## Anzahl Figuren/Requisiten — fuer HUD und Tests.
func stats(mission_id: String) -> Dictionary:
	return MissionSceneBuilder.count_parts(scene_of(mission_id))
