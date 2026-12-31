class_name TransitNetworkShaftGeometryBuilder
extends RefCounted
## Baut Schachtgraben-Visuals und die zugehoerige Jolt-Kollision.


const TransitNetworkShaftCollisionBuilder := preload(
	"res://scripts/world/transit_network_shaft_collision_builder.gd")


## Erzeugt den Schachtgraben, seine visuellen Batches und den Jolt-Koerper.
static func build_shaft_geometry(network: TransitNetwork,
		x: float, z: float, depth: float, kind: String,
		line: String, target: Dictionary = {}) -> Vector2:
	var run: float = maxf(depth / TransitNetwork.RAMP_SLOPE, 4.0)
	var steps: int = int(ceil(depth / TransitNetwork.STEP_HEIGHT))
	var entrance_x: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6
	var landing_len: float = 2.4
	var end_x: float = entrance_x + run + landing_len
	# --- Aussparung in der Strassenkollision ---------------------------------
	# Sie beginnt EXAKT an der Oberkante der Rampe: sonst liegt zwischen
	# Buergersteig und Rampenanfang ein Loch ohne Boden.
	if network.carve_ground:
		network.carve_rects.append(Rect2(
			Vector2(x + entrance_x, z - TransitNetwork.SHAFT_HALF_WIDTH),
			Vector2(end_x - entrance_x + 0.4, TransitNetwork.SHAFT_HALF_WIDTH * 2.0)))
	# --- Sichtbare Geometrie -------------------------------------------------
	if network.build_visuals:
		var step_len: float = run / float(maxi(steps, 1))
		for i in steps:
			var step_xf := Transform3D(Basis.IDENTITY,
				Vector3(x + entrance_x + step_len * (float(i) + 0.5),
					-depth * (float(i) + 0.5) / float(maxi(steps, 1)), z))
			if kind == "escalator":
				network._escalator_xforms.append(step_xf)
			else:
				network._step_xforms.append(step_xf)
		# Grabenwaende links und rechts.
		for side: float in [-1.0, 1.0]:
			network._wall_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + (end_x + TransitNetwork.SHAFT_HALF_WIDTH) * 0.5, -depth * 0.5,
					z + side * (TransitNetwork.SHAFT_HALF_WIDTH + 0.15))))
		# Markierung auf der Strasse: sonst findet man den Zugang nicht.
		network._cap_xforms.append(Transform3D(Basis.IDENTITY,
			Vector3(x + entrance_x - 1.2, 0.05, z)))
		if kind == "lift":
			network._lift_xforms.append(Transform3D(Basis.IDENTITY,
				Vector3(x + entrance_x - 1.2, 0.55, z)))
			network._built_visuals += 1
		network._built_visuals += steps + 3
	if not network.build_collision:
		return Vector2.INF
	return TransitNetworkShaftCollisionBuilder.build_shaft_collision(
		network, x, z, depth, run, entrance_x, landing_len, end_x, target)
