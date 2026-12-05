class_name UrinationSystem
extends Node3D
## Postal-2-Mechanik "Pinkeln" — harmlos, aber die Stadt reagiert.
##
## Was passiert:
##  * Ein ~2,5 s langer Strahl, per Raycast vom Becken nach vorn/unten auf den
##    Boden gezielt. Die Strahl-Laenge ist die tatsaechliche Treffer-Distanz,
##    nicht eine feste Zahl — auf einer Mauer endet der Strahl an der Mauer.
##  * Am Trefferpunkt entsteht eine Pfuetze ueber den vorhandenen Decal-Pool
##    (`GorePool`, Ring-Buffer 50, kein Node-Wachstum) mit eigener Farbe.
##  * Waehrend des Strahls waechst die Pfuetze in Stufen nach, damit sie nicht
##    wie ein einzelner Tropfen aussieht.
##  * Oeffentlich = Fahndung (max. 1 Stern pro Minute). Im Park, im Gebuesch, im
##    Wasser oder im Fahrzeug nicht.
##  * Umstehende NPCs reagieren mit einem Kommentar ueber den vorhandenen
##    AudioDirector — kein neues Dialogsystem.
##
## Bewusst KEINE neuen Assets: der Strahl ist ein Zylinder-Mesh aus
## MeshInstance3D-Zylindern (kein Partikel), die Pfuetze ein QuadMesh ueber den
## schon vorhandenen Splatter-Shader mit gelblichem `tint`.

signal urination_started
signal urination_finished(public_offense: bool)
signal witness_reacted(actor: Node3D)

## Dauer des Strahls in Sekunden (Postal-2-Gefuehl: lange genug fuer eine Pfuetze).
const DURATION: float = 2.5
## Ab hier gilt es als oeffentlich: auf Strasse/Buergersteig/Platz.
## Im Park (eigenes Chunk-Raster) NICHT.
## Sperrzeit zwischen zwei Fahndungssternen — sonst waere die Mechanik ein
## Fahndungs-Cheat (ein Strahl pro Minute reicht).
const WANTED_COOLDOWN: float = 60.0
## Reichweite des Strahls nach vorn/unten.
const RANGE: float = 3.2
## So weit "sieht" ein NPC den Vorgang.
const WITNESS_RADIUS: float = 14.0
## Pfuetzen-Stufen waehrend des Strahls (Decals aus dem 50er-Ring).
const PUDDLE_STEPS: int = 4
## Radius, in dem der Strahl einen Prop/NPC trifft (statt Boden).
const BEAM_RADIUS: float = 0.08

var player: Node3D = null
var active: bool = false
var _time_left: float = 0.0
var _cooldown_left: float = 0.0
var _hit_point: Vector3 = Vector3.ZERO
var _hit_normal: Vector3 = Vector3.UP
var _beam: MeshInstance3D = null
var _puddle_count: int = 0
var _wanted_granted: bool = false
var _steps_done: int = 0
var _public: bool = false

## Fuer Tests und HUD lesbar.
var total_uses: int = 0
var total_wanted_grants: int = 0
var last_witnesses: int = 0


func setup(p: Node3D) -> void:
	player = p
	_build_beam()


func _build_beam() -> void:
	_beam = MeshInstance3D.new()
	_beam.name = "UrineBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.045
	cyl.height = 1.0
	cyl.radial_segments = 6
	_beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.86, 0.42, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam.material_override = mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.visible = false
	add_child(_beam)


func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	if not active:
		return
	_time_left -= delta
	_update_beam()
	# Die Pfuetze waechst in Stufen mit: 4 Zwischenstaende plus Endpfuetze.
	var progress: float = 1.0 - clampf(_time_left / DURATION, 0.0, 1.0)
	var step: int = int(progress * float(PUDDLE_STEPS))
	if step > _steps_done and _hit_point != Vector3.ZERO:
		_steps_done = step
		_spawn_puddle(0.35 + 0.14 * float(step))
	if _time_left <= 0.0:
		_finish()


## Startet den Strahl. Gibt false zurueck, wenn schon einer laeuft oder der
## Spieler kein gueltiges Ziel hat.
func try_start() -> bool:
	if active or player == null or not is_instance_valid(player):
		return false
	if player.get("current_vehicle") != null:
		return false  # im Auto nicht
	active = true
	_time_left = DURATION
	_steps_done = 0
	_puddle_count = 0
	_wanted_granted = false
	_public = false
	total_uses += 1
	last_witnesses = 0
	_update_beam()
	if _hit_point == Vector3.ZERO:
		# Strahl ins Leere (z. B. ueber einer Schlucht): kein Ziel, kein Strahl.
		active = false
		return false
	_beam.visible = true
	_spawn_puddle(0.3)
	urination_started.emit()
	return true


## Vorzeitiges Abbrechen (Tod, Einsteigen, Mission).
func cancel() -> void:
	if not active:
		return
	active = false
	_beam.visible = false
	_time_left = 0.0


func _finish() -> void:
	active = false
	_beam.visible = false
	# Endpfuetze: deutlich groesser als die Zwischenstaende.
	_spawn_puddle(1.0)
	_public = _is_public()
	if _public:
		_react_witnesses()
		_grant_wanted()
	urination_finished.emit(_public)


## Trefferpunkt des Strahls bestimmen. Strahl-Start = Becken (0,95 m), Richtung =
## Blickachse, leicht nach unten geneigt, damit man nicht in den Himmel pinkelt.
func _update_beam() -> void:
	var from: Vector3 = player.global_position + Vector3(0, 0.95, 0)
	var aim: Vector3 = -player.global_transform.basis.z
	# Geneigt nach unten. ACHTUNG, gemessen: mit 0,32 (18 Grad) endete der Strahl
	# bei 3,2 m Reichweite BEWEGT 5 mm ueber dem Boden (Fall 0,975 m bei 0,98 m
	# Hoehe) und traf nichts. 0,55 (~29 Grad) trifft den Boden nach ~2,1 m.
	var dir: Vector3 = (aim + Vector3.DOWN * 0.55).normalized()
	var space := player.get_world_3d().direct_space_state
	var params := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE)
	params.collision_mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 4)
	params.exclude = [(player as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(params)
	if hit.is_empty():
		_hit_point = Vector3.ZERO
		_hit_normal = Vector3.UP
		_beam.visible = false
		return
	_hit_point = hit["position"]
	_hit_normal = hit.get("normal", Vector3.UP)
	# Zylinder-Mesh zwischen Becken und Trefferpunkt aufspannen: der Knoten
	# liegt in der Mitte, die Achse zeigt entlang des Strahls.
	var length: float = from.distance_to(_hit_point)
	var mid: Vector3 = from + dir * (length * 0.5)
	_beam.global_position = mid
	var up: Vector3 = dir.normalized()
	var right: Vector3 = up.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = up.cross(Vector3.RIGHT)
	right = right.normalized()
	var fwd: Vector3 = right.cross(up).normalized()
	# CylinderMesh steht entlang +Y.
	_beam.global_transform.basis = Basis(right, up, fwd) * Basis.from_scale(Vector3(1, maxf(length, 0.05), 1))


func _spawn_puddle(size: float) -> void:
	if _hit_point == Vector3.ZERO:
		return
	# Eigene Farbe, KEINE Blutfarbe. Tint des vorhandenen Splatter-Shaders.
	GorePool.spawn_decal(_hit_point, _hit_normal, size, Color(0.78, 0.72, 0.30, 0.75))
	if size >= 1.0:
		AudioDirector.play_at(&"piss", _hit_point, 0.6, randf_range(0.9, 1.1))
	_puddle_count += 1


## Oeffentlich = auf Strasse, Buergersteig oder Platz — aber nicht im Park,
## nicht im Fluss, nicht auf einer Bruecke.
func _is_public() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var pos: Vector3 = player.global_position
	if WorldBuilder.is_river_only(pos.x, pos.z):
		return false
	if WorldBuilder.is_park_at(pos.x, pos.z):
		return false
	if WorldBuilder.is_on_bridge(pos.x, pos.z):
		return false
	# Beim Erkunden gibt es keine Zeugen: weit draussen vor dem Startsektor ist
	# die Stadt leer, dort waere ein Fahndungsstern reine Willkuer.
	if WorldBuilder.is_outside_city(pos.x, pos.z):
		return false
	return true


func _grant_wanted() -> void:
	if _cooldown_left > 0.0:
		return
	_cooldown_left = WANTED_COOLDOWN
	_wanted_granted = true
	total_wanted_grants += 1
	GameState.escalate_wanted(1)


## Umstehende NPCs reagieren. Es entsteht KEIN Dialogsystem: die Reaktion ist
## ein Kommentar-Sound am NPC plus ein Signal, das HUD/Polizei nutzen koennen.
func _react_witnesses() -> void:
	var n: int = 0
	for actor in get_tree().get_nodes_in_group(&"humanoids"):
		if not is_instance_valid(actor):
			continue
		var a := actor as Node3D
		if a == null:
			continue
		if a.global_position.distance_to(player.global_position) > WITNESS_RADIUS:
			continue
		n += 1
		AudioDirector.play_at(&"voice_comment", a.global_position, 0.5, randf_range(0.9, 1.1))
		witness_reacted.emit(a)
	last_witnesses = n


func is_public_position() -> bool:
	return _is_public()


func puddle_count() -> int:
	return _puddle_count


func cooldown_left() -> float:
	return _cooldown_left
