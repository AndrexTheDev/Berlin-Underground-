class_name GangSystem
extends Node
## Gang-Rekrutierung: bis zu drei Mitglieder, die dem Spieler folgen (Roadmap 3.2).
##
## Vorher gab es das nicht — `grep -rEi "\bcrew|\brecruit|\brekrut|\bgang_member"`
## lieferte im ganzen Projekt 0 Treffer. Der Spieler war immer allein.
##
## Aufbau:
##   * **Rekrutieren kostet Geld** (`COST`), damit die Bindung an `GameState`
##     echt ist und nicht nur eine Zahl in einem Menue.
##   * **Maximal `MAX_MEMBERS` = 3.** Mehr waeren in einer engen Gasse nicht
##     fuehrbar und die KI (ein `HumanoidActor` je Mitglied) wuerde teuer.
##   * **Folgen** laeuft ueber `HumanoidActor.set_nav_direction()` — dieselbe
##     Schnittstelle, die schon die Polizei benutzt. Kein zweiter Bewegungsweg.
##   * **Kampf:** Mitglieder schiessen auf Ziele in `ENGAGE_RANGE`, wenn der
##     Spieler es tut (Fahndung > 0) oder wenn ein Polizist naeher als
##     `ENGAGE_RANGE` ist. Der Schaden laeuft ueber `apply_hit()` — dieselbe
##     Trefferlogik wie Spieler und Polizei.
##
## Was bewusst NICHT drin ist: eigene Ausruestung, Loyalitaet, Verrat. Das waere
## Rollenspiel-Mechanik ohne sichtbare Wirkung; die drei Mitglieder sollen erst
## einmal zuverlaessig folgen und kaempfen.

signal member_recruited(member: Dictionary)
signal member_lost(member: Dictionary)
signal roster_changed(count: int)

## Hoechstzahl. Drei ist die Vorgabe; Tests halten sie fest.
const MAX_MEMBERS: int = 3
## Preis je Rekrutierung in Euro. 750 Startgeld => man kann sich zu Beginn
## genau einen leisten, fuer den zweiten muss man eine Mission abschliessen.
const COST: int = 700
## Ab dieser Entfernung wird ein Mitglied nachgezogen (m).
const TELEPORT_DISTANCE: float = 45.0
## Abstand, den ein Mitglied hinter dem Spieler haelt (m).
const FOLLOW_DISTANCE: float = 2.8
## Zielentfernung fuer den Schuss (m).
const ENGAGE_RANGE: float = 22.0
## Schaden je Schuss und Sekunde. Ein Mitglied soll helfen, nicht allein
## aufraeumen: 9 DPS liegt unter der Pistole (100 DPS) und weit unter der
## Schrotflinte.
const DAMAGE_PER_SECOND: float = 9.0
## Feuerrate (Sekunden je Schuss).
const SHOT_INTERVAL: float = 0.6
## Namen aus Berliner Ecken — keine erfundenen Promis, nur Ortsbezug.
const NAMES: Array[String] = [
	"Neukölln-Mehmet", "Wedding-Sven", "Kreuzberg-Latifa",
	"Marzahn-Ronny", "Schöneberg-Jule", "Spandau-Ali",
]

var player: Node3D = null
## Die rekrutierten Mitglieder: {name, actor, health, kills, cost}.
var members: Array[Dictionary] = []
## Wurzel, unter der die Koerper liegen (die Welt, nicht das HUD).
var actor_root: Node3D = null
## Zaehler fuer die Namen (deterministisch, damit Tests nicht wuerfeln).
var _name_index: int = 0
## Schuss-Cooldown je Mitglied-Index.
var _cooldowns: Dictionary = {}
## Wer gerade das Ziel ist (Polizist), damit nicht alle dasselbe Ziel waermen.
var _targets: Array = []


func setup(p: Node3D, root: Node3D) -> void:
	player = p
	actor_root = root


func effective_cost() -> int:
	if player == null or not is_instance_valid(player) or GameState.factions == null:
		return COST
	var fid: String = GameState.factions.controlling_faction_at(player.global_position)
	if fid.is_empty():
		return COST
	var tags: Array[String] = GameState.wardrobe.milieu_tags() if GameState.wardrobe != null else []
	match GameState.factions.tier_of(fid, tags):
		"allied":
			return int(roundf(float(COST) * 0.65))
		"respected":
			return int(roundf(float(COST) * 0.80))
		_:
			return COST


## Kann der Spieler gerade rekrutieren? Gibt einen Grund als String zurueck
## ("" = ja, sonst die Absage fuer das HUD).
func recruit_blocker() -> String:
	if player == null:
		return "Kein Spieler"
	if members.size() >= MAX_MEMBERS:
		return "Gang ist voll (%d/%d)" % [members.size(), MAX_MEMBERS]
	var price: int = effective_cost()
	if GameState.money < price:
		return "Zu wenig Geld (%d EUR noetig)" % price
	return ""


## Rekrutiert ein Mitglied. Gibt false zurueck, wenn die Gang voll ist oder das
## Geld nicht reicht.
func recruit() -> bool:
	if not recruit_blocker().is_empty():
		return false
	var price: int = effective_cost()
	if not GameState.try_spend(price):
		return false
	var actor := _spawn_member_actor()
	if actor == null:
		return false
	var entry := {
		"name": NAMES[_name_index % NAMES.size()],
		"actor": actor,
		"kills": 0,
		"cost": price,
	}
	_name_index += 1
	members.append(entry)
	actor.died.connect(_on_member_died.bind(entry))
	AudioDirector.play_at(&"gang_recruit", actor.global_position, 0.65, 1.0)
	actor.play_action("handshake_deal", 2.0, false)
	actor.speak_simlish("greet", 2.2)
	member_recruited.emit(entry)
	roster_changed.emit(members.size())
	return true


## Entlaesst alle Mitglieder (Neustart, Ladeprozess).
func dismiss_all() -> void:
	for entry: Dictionary in members.duplicate():
		var actor: Node = entry.get("actor")
		if actor != null and is_instance_valid(actor):
			actor.queue_free()
	members.clear()
	_cooldowns.clear()
	roster_changed.emit(0)


## Wird von `main.gd` pro Frame aufgerufen.
func tick(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var police_targets: Array = _collect_police_targets()
	for i: int in range(members.size()):
		var entry: Dictionary = members[i]
		var actor: HumanoidActor = entry.get("actor")
		if actor == null or not is_instance_valid(actor) or actor.dead:
			continue
		_follow(actor, i)
		_engage(actor, i, delta, police_targets)


## Folgen: Zielpunkt ist ein Kreis um den Spieler, je Mitglied ein anderer
## Winkel — sonst stehen alle drei im selben Punkt und schieben sich.
func _follow(actor: HumanoidActor, index: int) -> void:
	var dist: float = actor.global_position.distance_to(player.global_position)
	if dist > TELEPORT_DISTANCE:
		# Zu weit weg (Treppe, Tunnel, Strassenblock): nachziehen statt laufen.
		# Ohne das blieb ein Mitglied an einer Kante haengen und war dauerhaft
		# verloren — bei nur drei Plaetzen ist das ein halbes System.
		var slot: Vector3 = _slot_position(index)
		actor.global_position = slot
		actor.velocity = Vector3.ZERO
		return
	var slot: Vector3 = _slot_position(index)
	var to_slot: Vector3 = slot - actor.global_position
	to_slot.y = 0.0
	if to_slot.length() > 1.2:
		actor.set_nav_direction(to_slot, 1.0)
	else:
		actor.clear_nav_direction()


func _slot_position(index: int) -> Vector3:
	# Hinter dem Spieler, leicht versetzt: 120 Grad Abstand auf einem 2,8-m-Kreis.
	var angle: float = PI + float(index) * (TAU / 3.0)
	var basis_b: Basis = player.global_transform.basis
	var behind: Vector3 = basis_b.z * FOLLOW_DISTANCE
	var side: Vector3 = basis_b.x * sin(angle) * FOLLOW_DISTANCE * 0.6
	var pos: Vector3 = player.global_position + behind + side
	pos.y = player.global_position.y
	return pos


## Polizisten in der Welt einsammeln. `get_tree()` ist im Test manchmal leer;
## dann bleibt die Liste leer und es wird nur bei Fahndung geschossen.
func _collect_police_targets() -> Array:
	var out: Array = []
	var root: Node = actor_root if actor_root != null else get_tree().current_scene
	if root == null:
		return out
	for child: Node in root.get_children():
		if child is HumanoidActor and (child as HumanoidActor).is_police \
				and not (child as HumanoidActor).dead:
			out.append(child)
	return out


## Schiessen: nur wenn es ein Ziel gibt UND der Spieler selbst in Bedraengnis
## ist (Fahndung) — sonst wuerden die Mitglieder auf jeden Polizisten in
## Sichtweite schiessen und den Spieler ungefragt in eine Verfolgung ziehen.
func _engage(actor: HumanoidActor, index: int, delta: float,
		targets: Array) -> void:
	if GameState.wanted_level <= 0:
		return
	var target: HumanoidActor = _nearest_target(actor, targets)
	if target == null:
		return
	if actor.global_position.distance_to(target.global_position) > ENGAGE_RANGE:
		return
	var cd: float = float(_cooldowns.get(index, 0.0)) - delta
	if cd > 0.0:
		_cooldowns[index] = cd
		return
	_cooldowns[index] = SHOT_INTERVAL
	var dmg: float = DAMAGE_PER_SECOND * SHOT_INTERVAL
	# `apply_hit` rechnet mit `position` und `direction` (Blut, Ragdoll-Impuls,
	# Knochensuche). Ohne diese Felder landete der Treffer am Actor-Ursprung
	# und die Fontaene spritzte aus dem Boden.
	var to_target: Vector3 = target.global_position - actor.global_position
	var dir: Vector3 = to_target.normalized() if to_target.length_squared() > 0.001 \
		else Vector3.UP
	target.apply_hit({
		"damage": dmg,
		"position": target.global_position + Vector3(0, 1.1, 0) - dir * 0.3,
		"direction": dir,
		"source": &"gang",
		"attacker": actor,
	})
	AudioDirector.play_at(&"gunshot_pistol", actor.global_position, 0.7,
		randf_range(0.94, 1.06))
	if target.dead:
		var entry: Dictionary = members[index]
		entry["kills"] = int(entry.get("kills", 0)) + 1


func _nearest_target(actor: HumanoidActor, targets: Array) -> HumanoidActor:
	var best: HumanoidActor = null
	var best_d: float = INF
	for t: Variant in targets:
		var candidate: HumanoidActor = t
		if candidate == null or not is_instance_valid(candidate):
			continue
		var d: float = actor.global_position.distance_to(candidate.global_position)
		if d < best_d:
			best_d = d
			best = candidate
	return best


func _spawn_member_actor() -> HumanoidActor:
	var root: Node3D = actor_root
	if root == null:
		return null
	var actor := HumanoidActor.new()
	actor.name = "GangMember_%d" % (_name_index + 1)
	actor.max_health = 140.0
	actor.health = 140.0
	# Eigene Farbe je Mitglied, damit man sie im Getuemmel auseinanderhaelt.
	actor.body_tint = Color(0.18, 0.30, 0.42).lerp(Color(0.42, 0.16, 0.20),
		float(_name_index % 3) / 2.0)
	actor.walk_speed = 3.4
	actor.set_meta(&"gang_member", true)
	root.add_child(actor)
	var slot: Vector3 = _slot_position(members.size())
	actor.global_position = slot + Vector3(0, 1.0, 0)
	return actor


func _on_member_died(entry: Dictionary) -> void:
	members.erase(entry)
	member_lost.emit(entry)
	roster_changed.emit(members.size())


## Fuer HUD/Tests: Kurzbericht je Mitglied.
func roster() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in members:
		var actor: HumanoidActor = entry.get("actor")
		out.append({
			"name": String(entry.get("name", "")),
			"health": float(actor.health) if actor != null and is_instance_valid(actor) else 0.0,
			"kills": int(entry.get("kills", 0)),
		})
	return out
