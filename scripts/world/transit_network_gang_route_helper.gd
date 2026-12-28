class_name TransitNetworkGangRouteHelper
extends RefCounted
## Prueft Zugangshindernisse und sucht begehbare Gangrouten.


## Belegt ein fremder Zugang diesen Punkt? (Rampe + Podest + Stirnwand)
##
## Der Zugang belegt einen durchgehenden Streifen von seiner Rueckwand bis zur
## Stirnwand:
##
##   x: op.x - TransitNetwork.SHAFT_HALF_WIDTH .. op.x + end_x + 0,6
##   z: op.y +- TransitNetwork.SHAFT_HALF_WIDTH
##
## Die Rampe liegt zwar schraeg, aber ihre Seitenwaende stehen senkrecht und
## reichen bis Strassenniveau. Gemessen (2026-12-01) kreuzte der Gang von
## Schacht 162 die Rampe von Schacht 44, und der Koerper blieb bei y = -1,84
## auf der Rampe stehen, obwohl die Rampe selbst in Ordnung war.
##
## `self_pos` ist der eigene Zugang — er zaehlt nicht als Hindernis.
static func point_blocked(network: TransitNetwork, p: Vector2, self_pos: Vector2) -> bool:
	var gang_half: float = (TransitNetwork.GANG_WIDTH + TransitNetwork.GANG_FUNNEL * 2.0) * 0.5
	for op: Vector2 in network._all_shafts:
		if op.distance_to(self_pos) < 0.5:
			continue
		# Der fremde Zugang wird mit der Standardtiefe gerechnet; die eigene
		# Laenge steht nicht in `network._all_shafts` (bewusst: die haengt vom
		# gewaehlten Bahnsteig ab, den es beim Einsammeln noch nicht gibt).
		var other_end: float = TransitNetwork.SHAFT_HALF_WIDTH + 0.6 \
			+ maxf(TransitNetwork.TUNNEL_DEPTH / TransitNetwork.RAMP_SLOPE, 4.0) + 2.4
		if p.x > op.x - TransitNetwork.SHAFT_HALF_WIDTH - gang_half \
				and p.x < op.x + other_end + 0.6 + gang_half \
				and p.y > op.y - TransitNetwork.SHAFT_HALF_WIDTH - gang_half \
				and p.y < op.y + TransitNetwork.SHAFT_HALF_WIDTH + gang_half:
			return true
	return false


## Kuerzeste zulaessige Verbindung vom Rampenfuss (`foot`) zur Bahnsteigachse
## `a..b`. Rueckgabe: [foot, ...knick..., ziel] oder [] wenn keine existiert.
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


## Ist die Strecke `from` -> `to` frei von fremden Zugaengen?
static func route_free(network: TransitNetwork, from: Vector2,
		to: Vector2, self_pos: Vector2) -> bool:
	var n: int = maxi(1, int(ceil(from.distance_to(to)))) + 1
	for k in n + 1:
		if network._point_blocked(from.lerp(to, float(k) / float(n)), self_pos):
			return false
	return true
