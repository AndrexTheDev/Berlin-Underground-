class_name TransitNetworkPlatformLayoutHelper
extends RefCounted
## Koordiniert Bahnsteiggruppen und die Erzeugung der Layoutdatensaetze.


const TransitNetworkPlatformGroupBuilder := preload(
	"res://scripts/world/transit_network_platform_group_builder.gd")
const TransitNetworkPlatformRecordBuilder := preload(
	"res://scripts/world/transit_network_platform_record_builder.gd")


## Liefert die Bahnsteigdatensaetze in stabiler Eingabereihenfolge.
static func build_platform_records(network: TransitNetwork, stops: Array) -> Array[Dictionary]:
	var groups: Array = TransitNetworkPlatformGroupBuilder.group_platform_stops(
		network, stops)
	return TransitNetworkPlatformRecordBuilder.build_records(network, groups)


## Mittelwert mit Null-Fallback fuer eine leere Punktliste.
static func average(points: Array) -> Vector2:
	var sum := Vector2.ZERO
	for p: Vector2 in points:
		sum += p
	return sum / maxf(float(points.size()), 1.0)
