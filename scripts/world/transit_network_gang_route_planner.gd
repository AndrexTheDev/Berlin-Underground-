class_name TransitNetworkGangRoutePlanner
extends RefCounted
## Plant die kuerzeste begehbare Verbindung vom Schacht zur Bahnsteigachse.


## Rueckgabe: [foot, ...knick..., ziel] oder [] wenn keine Route existiert.
##
## Erlaubt sind zwei Formen:
##  * gerade (bisher): foot -> naechster Punkt auf der Achse, nach +x
##  * mit EINEM Knick: foot -> Knick -> Achse. Der Knick liegt hinter der
##    eigenen Stirnwand (`end_x + versatz`) und wird im Ring um 24 Winkel x
##    3 Abstaende gesucht. Damit laesst sich der eigene Graben umrunden, wenn
##    der Bahnsteig seitlich oder hinter dem Zugang liegt.
##
## Gesucht wird die kuerzeste Variante, die `TransitNetwork.GANG_MAX_LENGTH` nicht
## ueberschreitet und keinen fremden Zugang schneidet.
static func shortest_gang_route(network: TransitNetwork,
		foot: Vector2, a: Vector2, b: Vector2, x: float,
		z: float, end_x: float) -> Array[Vector2]:
	var self_pos := Vector2(x, z)
	var best: Array[Vector2] = []
	var best_len: float = INF
	# --- gerade -------------------------------------------------------------
	var straight: Vector2 = Geometry2D.get_closest_point_to_segment(foot, a, b)
	if straight.x >= foot.x - 0.01:
		var len_s: float = foot.distance_to(straight)
		if len_s >= 1.0 and len_s <= TransitNetwork.GANG_MAX_LENGTH \
				and network._route_free(foot, straight, self_pos):
			best = [foot, straight]
			best_len = len_s
	# --- mit einem Knick ----------------------------------------------------
	# Der Knick muss hinter der Stirnwand liegen, sonst schneidet der zweite
	# Schenkel den eigenen Graben.
	for i in 24:
		var ang: float = TAU * float(i) / 24.0
		var dir := Vector2(cos(ang), sin(ang))
		for extra: float in [1.5, 5.0, 10.0]:
			var knee: Vector2 = Vector2(x + end_x + extra, z) + dir * extra
			var len_1: float = foot.distance_to(knee)
			if len_1 < 0.5 or len_1 >= best_len:
				continue
			var hit: Vector2 = Geometry2D.get_closest_point_to_segment(knee, a, b)
			var total: float = len_1 + knee.distance_to(hit)
			if total >= best_len or total > TransitNetwork.GANG_MAX_LENGTH:
				continue
			if not network._route_free(foot, knee, self_pos):
				continue
			if not network._route_free(knee, hit, self_pos):
				continue
			best = [foot, knee, hit]
			best_len = total
	return best
