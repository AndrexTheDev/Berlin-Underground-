class_name TransitNetworkPlatformBuilder
extends RefCounted
## Koordiniert Plattformdatensaetze und behaelt die bisherigen Builder-Fassaden.

const TransitNetworkPlatformGeometryBuilder := preload(
	"res://scripts/world/transit_network_platform_geometry_builder.gd")
const TransitNetworkPlatformLayoutHelper := preload(
	"res://scripts/world/transit_network_platform_layout_helper.gd")


## Wandelt das Stationslevel in die begrenzte Bahnsteigtiefe um.
static func depth_of(level: int) -> float:
	var steps: int = clampi(-level, 0, 6)
	if steps == 0:
		return 0.0
	return mini(TransitNetwork.TUNNEL_DEPTH,
		float(steps) * TransitNetwork.DEPTH_PER_LEVEL + 3.0)


## Baut die aus den Datensaetzen abgeleiteten Bahnsteige und deren Geometrie.
static func build_platforms(network: TransitNetwork, stops: Array) -> void:
	for record: Dictionary in TransitNetworkPlatformLayoutHelper.build_platform_records(
			network, stops):
		network.platforms.append(record)
		network._build_platform_geometry(record)


## Kompatibilitaetsfassade fuer Tunnel-, Deck- und Bahnsteigkollision.
static func build_platform_geometry(network: TransitNetwork, record: Dictionary) -> void:
	TransitNetworkPlatformGeometryBuilder.build_platform_geometry(network, record)


static func average(points: Array) -> Vector2:
	return TransitNetworkPlatformLayoutHelper.average(points)
