class_name TransitNetworkSignBuilder
extends RefCounted
## Baut Zugangsschilder und verwaltet ihren begrenzten Label3D-Pool.


const TransitNetworkSignTextHelper := preload(
	"res://scripts/world/transit_network_sign_text_helper.gd")
const TransitNetworkSignPoolHelper := preload(
	"res://scripts/world/transit_network_sign_pool_helper.gd")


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
	return TransitNetworkSignPoolHelper.viewer_position(owner)


static func update_signs(labels: Array[Label3D], signs: Array[Dictionary],
		viewer: Vector3, sign_range: float, shaft_half_width: float) -> void:
	TransitNetworkSignPoolHelper.update_signs(
		labels, signs, viewer, sign_range, shaft_half_width)


static func nearest_line(pos: Vector2, platforms: Array[Dictionary],
		max_distance: float) -> String:
	return TransitNetworkSignTextHelper.nearest_line(pos, platforms, max_distance)


static func kind_label(kind: String) -> String:
	return TransitNetworkSignTextHelper.kind_label(kind)
