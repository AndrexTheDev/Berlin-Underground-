class_name TransitNetworkSignBuilder
extends RefCounted
## Baut Zugangsschilder und verwaltet ihren begrenzten Label3D-Pool.


const TransitNetworkSignTextHelper := preload(
	"res://scripts/world/transit_network_sign_text_helper.gd")


## Initialisiert den Schild-Container und den begrenzten Label-Pool eines Netzes.
static func build_for_network(network: TransitNetwork) -> void:
	if not network.build_visuals or network.shaft_positions.is_empty():
		return
	network._signs_root = Node3D.new()
	network._signs_root.name = "Signs"
	network._root.add_child(network._signs_root)
	network._sign_labels = build_signs(
		network._signs_root, network.shaft_positions, network.platforms, network.signs,
		TransitNetwork.SIGN_POOL, TransitNetwork.SIGN_RANGE,
		TransitNetwork.ACCESS_MAX_DISTANCE)


## Verarbeitet den Node-Callback und schaltet einen leeren Schilder-Pool ab.
static func process_signs(network: TransitNetwork) -> void:
	if network._sign_labels.is_empty():
		network.set_process(false)
		return
	network._update_signs()


## Aktualisiert die Labels eines Netzes anhand von Spieler oder Kamera.
static func update_network(network: TransitNetwork) -> void:
	update_signs(network._sign_labels, network.signs, network._viewer_position(),
		TransitNetwork.SIGN_RANGE, TransitNetwork.SHAFT_HALF_WIDTH)


static func build_signs(signs_root: Node3D,
		shaft_positions: Array[Dictionary], platforms: Array[Dictionary],
		signs: Array[Dictionary], pool_size: int, sign_range: float,
		access_max_distance: float) -> Array[Label3D]:
	for entry: Dictionary in shaft_positions:
		var pos: Vector2 = entry["position"]
		var kind: String = String(entry["kind"])
		var line: String = String(entry["line"])
		var text: String = TransitNetworkSignTextHelper.sign_text(
			entry, platforms, access_max_distance)
		signs.append({"position": pos, "text": text, "kind": kind, "line": line})

	var labels: Array[Label3D] = []
	var pool: int = mini(pool_size, signs.size())
	for _i in pool:
		var label := Label3D.new()
		label.pixel_size = 0.004
		label.font_size = 96
		label.outline_size = 18
		label.modulate = Color(0.98, 0.86, 0.20)
		label.outline_modulate = Color(0.05, 0.05, 0.06)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.visibility_range_end = sign_range
		label.visible = false
		signs_root.add_child(label)
		labels.append(label)
	return labels


## Formatiert Linie, Fahrtrichtung und optionale Koordinaten fuer den Bahnsteig.
static func platform_label(target: Dictionary) -> String:
	return TransitNetworkSignTextHelper.platform_label(target)


## Liefert Spielerposition, ersatzweise Kameraposition, fuer die Schilderauswahl.
static func viewer_position(owner: Node3D) -> Vector3:
	if not owner.is_inside_tree():
		return Vector3.INF
	var tree := owner.get_tree()
	if tree == null:
		return Vector3.INF
	var players := tree.get_nodes_in_group("player")
	if not players.is_empty():
		var p: Node3D = players[0] as Node3D
		# `is_inside_tree()` mitpruefen: waehrend eines Szenenabbaus steht der
		# Spieler kurz ausserhalb des Baums, `global_position` warnt dann
		# ("Condition !is_inside_tree()") und liefert (0,0,0) — das Schild
		# wuerde auf den Alexanderplatz statt an den eigenen Schacht zeigen.
		if p != null and is_instance_valid(p) and p.is_inside_tree():
			return p.global_position
	var cam := owner.get_viewport().get_camera_3d() if owner.get_viewport() != null else null
	if cam != null:
		return cam.global_position
	return Vector3.INF


static func update_signs(labels: Array[Label3D], signs: Array[Dictionary],
		viewer: Vector3, sign_range: float, shaft_half_width: float) -> void:
	if viewer == Vector3.INF:
		return
	# Ein Distanzdurchlauf ueber die Zugaenge ist billiger als eine Sortierung
	# ueber Szenenknoten oder ein eigenes Nachbarschaftsgitter.
	var near: Array = []
	for i in signs.size():
		var pos: Vector2 = signs[i]["position"]
		var distance: float = Vector2(pos.x - viewer.x, pos.y - viewer.z).length()
		if distance < sign_range:
			near.append([distance, i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in labels.size():
		var label: Label3D = labels[k]
		if k >= near.size():
			label.visible = false
			continue
		var entry: Dictionary = signs[int(near[k][1])]
		var pos: Vector2 = entry["position"]
		label.text = String(entry["text"])
		label.position = Vector3(pos.x + shaft_half_width + 0.6, 2.4, pos.y)
		label.visible = true


static func nearest_line(pos: Vector2, platforms: Array[Dictionary],
		max_distance: float) -> String:
	return TransitNetworkSignTextHelper.nearest_line(pos, platforms, max_distance)


static func kind_label(kind: String) -> String:
	return TransitNetworkSignTextHelper.kind_label(kind)
