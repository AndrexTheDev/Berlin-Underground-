class_name TransitNetworkShaftBuildCoordinator
extends RefCounted
## Koordiniert Auswahl, Zielwahl und Bau der Zugangsschaechte.

const TransitNetworkShaftStopHelper := preload(
	"res://scripts/world/transit_network_shaft_stop_helper.gd")
const TransitNetworkShaftTargetHelper := preload(
	"res://scripts/world/transit_network_shaft_target_helper.gd")


## Baut die passenden Schaechte und aktualisiert alle zugehoerigen Netz-Zustaende.
static func build_shafts(network: TransitNetwork, stops: Array,
		center: Vector2 = Vector2.INF, only_new: bool = false) -> int:
	var built: int = 0
	# Alle passenden Zugangspositionen vor dem Bau einsammeln. Die Gangpruefung
	# braucht die vollstaendige Liste statt nur der bereits gebauten Schaechte.
	var candidates: Array[Dictionary] = TransitNetworkShaftStopHelper.eligible_stops(
		stops, center)
	if not only_new:
		network._all_shafts.clear()
		for stop: Dictionary in candidates:
			network._all_shafts.append(
				TransitNetworkShaftStopHelper.shaft_position(stop))
	for stop: Dictionary in candidates:
		var kind: String = String(stop.get("kind", ""))
		var position: Vector2 = TransitNetworkShaftStopHelper.shaft_position(stop)
		var x: float = position.x
		var z: float = position.y
		# Schon gebaut? Der Schluessel ist die Position, nicht die ID: der
		# Datensatz enthaelt denselben Zugang teils mehrfach (79 Duplikate).
		var key := Vector2i(roundi(x), roundi(z))
		if only_new and network._built_keys.has(key):
			continue
		network._built_keys[key] = true
		# Tiefe des naechsten Bahnsteigs dieser Linie (sonst Standardtiefe).
		var depth: float = TransitNetwork.TUNNEL_DEPTH
		var line: String = String(stop.get("line", ""))
		# Die Zielwahl prueft Bahnsteigachsen und Gangreichweite, ohne Geometrie
		# zu bauen. Nur der ausgewaehlte Kandidat erzeugt einen Schachtkoerper.
		network._last_route = []
		var target: Dictionary = TransitNetworkShaftTargetHelper.select_target(
			network, x, z, line)
		var reached: Vector2 = Vector2.INF
		if target.is_empty():
			# Kein Bahnsteig in Reichweite ODER keiner davon erreichbar: der
			# Zugang wird trotzdem gebaut und endet ohne Gang auf einem Podest.
			reached = network._build_shaft_geometry(x, z, depth, kind, line, {})
		else:
			depth = float(target["depth"])
			reached = network._build_shaft_geometry(x, z, depth, kind, line, target)
		network.gang_targets.append(reached)
		network.gang_legs.append(network._last_route.duplicate())
		network.shafts += 1
		built += 1
		network.shaft_positions.append({
			"position": Vector2(x, z), "kind": kind, "line": line, "depth": depth,
			"platform": network._platform_label(target),
		})
	return built
