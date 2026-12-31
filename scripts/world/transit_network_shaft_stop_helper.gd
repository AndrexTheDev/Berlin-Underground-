class_name TransitNetworkShaftStopHelper
extends RefCounted
## Filtert die Eingabedaten auf baubare, oberirdische Zugangsschaechte.


## Gibt passende Zugangsdatensaetze in Originalreihenfolge zurueck.
## Beim Vollbau nutzen Hindernis-Vorpass und Bau exakt dieselbe Auswahl.
static func eligible_stops(stops: Array, center: Vector2) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for entry in stops:
		if not entry is Dictionary:
			continue
		var stop: Dictionary = entry
		if not TransitNetwork.SHAFT_KINDS.has(String(stop.get("kind", ""))):
			continue
		if int(stop.get("level", 0)) < 0:
			continue
		var position: Vector2 = shaft_position(stop)
		if center != Vector2.INF and position.distance_to(center) > TransitNetwork.BUILD_RADIUS:
			continue
		candidates.append(stop)
	return candidates


## Liefert die Weltposition eines Zugangs und behaelt die bisherigen Null-Defaults.
static func shaft_position(stop: Dictionary) -> Vector2:
	return Vector2(float(stop.get("x", 0.0)), float(stop.get("z", 0.0)))
