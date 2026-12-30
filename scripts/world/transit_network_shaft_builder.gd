class_name TransitNetworkShaftBuilder
extends RefCounted
## Baut Zugangsschaechte, Rampen und Verbindungsgang-Kollision.

const TransitNetworkGangRouteHelper := preload(
	"res://scripts/world/transit_network_gang_route_helper.gd")
const TransitNetworkShaftGeometryBuilder := preload(
	"res://scripts/world/transit_network_shaft_geometry_builder.gd")
const TransitNetworkGangBuilder := preload(
	"res://scripts/world/transit_network_gang_builder.gd")
const TransitNetworkShaftBuildCoordinator := preload(
	"res://scripts/world/transit_network_shaft_build_coordinator.gd")


## Baut die Schaechte im gewaehlten Radius und verbindet erreichbare Bahnsteige.
static func build_shafts(network: TransitNetwork, stops: Array,
		center: Vector2 = Vector2.INF, only_new: bool = false) -> int:
	return TransitNetworkShaftBuildCoordinator.build_shafts(
		network, stops, center, only_new)


## Kompatibilitaetsfassade fuer Schachtgraben-Visuals und Kollision.
static func build_shaft_geometry(network: TransitNetwork,
		x: float, z: float, depth: float, kind: String,
		line: String, target: Dictionary = {}) -> Vector2:
	return TransitNetworkShaftGeometryBuilder.build_shaft_geometry(
		network, x, z, depth, kind, line, target)


## Kompatibilitaetsfassade fuer die Zugangshindernispruefung.
static func point_blocked(network: TransitNetwork, p: Vector2, self_pos: Vector2) -> bool:
	return TransitNetworkGangRouteHelper.point_blocked(network, p, self_pos)


## Kompatibilitaetsfassade fuer die kuerzeste zulaessige Gangroute.
static func shortest_gang_route(network: TransitNetwork,
		foot: Vector2, a: Vector2, b: Vector2, x: float,
		z: float, end_x: float) -> Array[Vector2]:
	return TransitNetworkGangRouteHelper.shortest_gang_route(
		network, foot, a, b, x, z, end_x)


## Kompatibilitaetsfassade fuer die Streckenpruefung.
static func route_free(network: TransitNetwork, from: Vector2,
		to: Vector2, self_pos: Vector2) -> bool:
	return TransitNetworkGangRouteHelper.route_free(network, from, to, self_pos)


## Kompatibilitaetsfassade fuer die Verbindung zum Bahnsteig.
static func connect_shaft_to_platform(network: TransitNetwork,
		body: StaticBody3D, x: float, z: float, depth: float, run: float,
		entrance_x: float, landing_len: float, target: Dictionary) -> Vector2:
	return TransitNetworkGangBuilder.connect_shaft_to_platform(
		network, body, x, z, depth, run, entrance_x, landing_len, target)


## Kompatibilitaetsfassade fuer den Bau eines Gangabschnitts.
static func gang_leg(network: TransitNetwork, body: StaticBody3D,
		from: Vector2, to: Vector2, x: float, z: float,
		depth: float, mouth: float) -> void:
	TransitNetworkGangBuilder.gang_leg(network, body, from, to, x, z, depth, mouth)
