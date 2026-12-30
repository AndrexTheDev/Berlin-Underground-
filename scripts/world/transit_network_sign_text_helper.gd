class_name TransitNetworkSignTextHelper
extends RefCounted
## Formatiert Bahnsteigrichtung, Zugangslinie und Zugangsart fuer Schilder.


## Erzeugt den bisherigen Schildtext mit Bahnsteig-, Linien- und U-Bahn-Fallback.
static func sign_text(entry: Dictionary,
		platforms: Array[Dictionary], access_max_distance: float) -> String:
	var pos: Vector2 = entry["position"]
	var kind: String = String(entry["kind"])
	var line: String = String(entry["line"])
	var platform: String = String(entry.get("platform", ""))
	var text: String = ""
	if platform != "":
		text = platform
	elif line != "":
		text = line
	else:
		# Zugang ohne Linienangabe: naechste Linie im Umfeld wie auf einem
		# echten Schild verwenden, statt eine Linie zu erfinden.
		var near_line: String = nearest_line(pos, platforms, access_max_distance)
		text = near_line if near_line != "" else "U-Bahn"
	var label_kind: String = kind_label(kind)
	if label_kind != "":
		text += " [%s]" % label_kind
	return text


## Formatiert Linie, Fahrtrichtung und optionale Koordinaten fuer den Bahnsteig.
static func platform_label(target: Dictionary) -> String:
	if target.is_empty():
		return ""
	var line: String = String(target.get("line", ""))
	var center: Vector2 = target.get("center", Vector2.ZERO)
	var axis: Vector2 = target.get("axis", Vector2.ZERO)
	# Richtung der Bahnsteigachse als Himmelsrichtung, in die man faehrt.
	var dir := "Mitte"
	if axis.length() > 0.1:
		var deg: float = rad_to_deg(atan2(axis.y, axis.x))
		if deg > 135.0 or deg < -135.0:
			dir = "West"
		elif deg > 45.0:
			dir = "Sued"
		elif deg < -45.0:
			dir = "Nord"
		else:
			dir = "Ost"
	var suffix := ""
	if center != Vector2.ZERO:
		suffix = " (%d|%d)" % [int(center.x), int(center.y)]
	return ("%s > %s%s" % [line, dir, suffix]).strip_edges()


## Liefert die naechste Linienbezeichnung zur Zugangslage oder "".
static func nearest_line(pos: Vector2, platforms: Array[Dictionary],
		max_distance: float) -> String:
	var best: float = max_distance
	var line: String = ""
	for record: Dictionary in platforms:
		if String(record["line"]) == "":
			continue
		# Abstand zur Bahnsteigachse statt zur Mitte, damit Zugaenge am Ende
		# eines Bahnsteigs weiterhin ihre eigene Linie finden.
		var a: Vector2 = record["a"]
		var b: Vector2 = record["b"]
		var distance: float = pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, a, b))
		if distance < best:
			best = distance
			line = String(record["line"])
	return line


## Liefert die deutsche Bezeichnung der Zugangsart, falls sie angezeigt wird.
static func kind_label(kind: String) -> String:
	match kind:
		"lift":
			return "Aufzug"
		"escalator":
			return "Rolltreppe"
		"stairs":
			return "Treppe"
		"access":
			return ""
		_:
			return ""
