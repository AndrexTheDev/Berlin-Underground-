extends GutTest
## Abnahme: Kamera sitzt dort, wo sie soll — und Schuss/Greifen treffen das,
## was im Zielkreuz steht.
##
## Befund: der SpringArm schloss den Spieler nicht aus und zog die Kamera
## deshalb in die eigene Kapsel (0 m statt 3,4 m). Zusaetzlich zeigte die
## Laengsachse in die falsche Richtung: bei positiver `spring_length` setzt
## Godot die Kamera entlang -Z hinter den Pivot, die Kamera blickt aber in +Z.
## Ergebnis: der Spieler stand in seiner eigenen Kamera, und jeder Ray startete
## HINTER ihm — er traf auf dem Weg nach vorn zuerst den eigenen Koerper.
## Schiessen traf den Spieler, Greifen traf NIE einen Prop.

const CAMERA_BEHIND_TOLERANCE: float = 0.6

var _world: Node3D
var _player: PlayerController


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	_world.add_child(floor_body)
	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0, 0.05, 0)
	GameState.select_weapon(3)
	await get_tree().physics_frame
	await get_tree().physics_frame


func after_each() -> void:
	GameState.reset_session()
	for p in get_tree().get_nodes_in_group(&"physics_props"):
		if is_instance_valid(p):
			p.queue_free()


func _camera() -> Camera3D:
	return _player.get("camera") as Camera3D


func _forward() -> Vector3:
	return -_camera().global_transform.basis.z


func _make_prop(pos: Vector3) -> PhysicsProp3D:
	var prop := PhysicsProp3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	mi.mesh = box
	prop.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.5, 0.5, 0.5)
	cs.shape = shape
	prop.add_child(cs)
	prop.mass = 12.0
	_world.add_child(prop)
	prop.global_position = pos
	return prop


func test_camera_sits_in_front_of_the_player_not_inside_it() -> void:
	var cam: Camera3D = _camera()
	var offset: Vector3 = cam.global_position - _player.global_position
	assert_gt(offset.length(), 2.0,
		"Kamera steht nicht im Spieler (Abstand %.2f m)" % offset.length())
	assert_gt(offset.dot(_forward()), 0.0,
		"Kamera liegt in BLICKrichtung vor dem Pivot, nicht dahinter")


func test_shot_matches_forward_axis() -> void:
	# Wand 12 m voraus (in Blickrichtung).
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 8, 1)
	cs.shape = box
	wall.add_child(cs)
	_world.add_child(wall)
	wall.global_position = _player.global_position + _forward() * 12.0 + Vector3(0, 2, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_player.call("_fire")
	var ray: RayCast3D = _player.get("_shoot_ray") as RayCast3D
	assert_true(ray.is_colliding(), "Schuss trifft die Wand")
	assert_eq(ray.get_collider(), wall, "Schuss trifft die Wand in Blickrichtung")
	assert_ne(ray.get_collider(), _player, "Schuss trifft nicht den Schuetzen")


func test_camera_forward_matches_ray_direction() -> void:
	# Die Blickachse der Kamera und die Schussrichtung muessen uebereinstimmen,
	# sonst zeigt das Zielkreuz woanders hin als die Kugel fliegt.
	var ray: RayCast3D = _player.get("_shoot_ray") as RayCast3D
	var ray_dir: Vector3 = -ray.global_transform.basis.z
	assert_almost_eq(ray_dir.dot(_forward()), 1.0, 0.02,
		"Schussrichtung entspricht der Blickrichtung")


func test_grab_reaches_a_prop_in_front() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3.ZERO)
	prop.global_position = _player.global_position + _forward() * 3.0
	await get_tree().physics_frame
	# Leicht nach unten schauen, damit der Strahl den Prop auf dem Boden trifft.
	(_player.get("camera_pivot") as Node3D).rotation.x = -0.45
	await get_tree().physics_frame
	await get_tree().physics_frame
	var carry = _player.get("carry")
	assert_true(carry.call("try_grab"), "Prop vor dem Spieler wird gegriffen")
	assert_true(carry.call("is_holding"), "Prop wird gehalten")


func test_thrown_prop_flies_towards_the_crosshair() -> void:
	var prop: PhysicsProp3D = _make_prop(Vector3.ZERO)
	prop.global_position = _player.global_position + _forward() * 3.0
	await get_tree().physics_frame
	(_player.get("camera_pivot") as Node3D).rotation.x = -0.45
	await get_tree().physics_frame
	var carry = _player.get("carry")
	assert_true(carry.call("try_grab"), "Prop gegriffen")
	# Nach dem Ausrichten liegt der Prop vor der Kamera auf Brusthoehe — ein
	# nach unten geneigter Blick zeigt dann unter ihn. Fuer die Wurfrichtung
	# geradeaus schauen, sonst wird der Wurf nach unten gemessen.
	(_player.get("camera_pivot") as Node3D).rotation.x = 0.0
	for i in 10:
		await get_tree().physics_frame
	carry.call("release", true)
	await get_tree().physics_frame
	assert_gt(prop.linear_velocity.length(), 4.0, "Prop wird geworfen")
	assert_gt(prop.linear_velocity.normalized().dot(_forward()), 0.8,
		"Wurfrichtung entspricht der Blickrichtung")


# ------------------------------------------------- optionale Ego-Ansicht (1.1)
## Abnahme der Ego-Ansicht: derselbe Schuss und derselbe Griff muessen in BEIDEN
## Modi funktionieren. Der Umschalter aendert nur das Rig, nicht `_forward()` —
## deshalb laufen hier dieselben Pruefungen mit `set_first_person(true)`.

func test_first_person_switch_moves_camera_into_the_head() -> void:
	var cam: Camera3D = _camera()
	var head: Node3D = _player.get("camera_pivot") as Node3D
	var third: float = cam.global_position.distance_to(head.global_position)
	_player.call("set_first_person", true)
	await get_tree().physics_frame
	var ego: float = cam.global_position.distance_to(head.global_position)
	_player.call("set_first_person", false)
	await get_tree().physics_frame
	var back: float = cam.global_position.distance_to(head.global_position)
	assert_almost_eq(third, 3.4, 0.1, "Dritte Person: Kamera 3,4 m vor dem Kopf")
	assert_lt(ego, 0.1, "Ego-Ansicht: Kamera sitzt im Kopf (%.2f m)" % ego)
	assert_almost_eq(back, third, 0.05, "Zurueckschalten stellt den Abstand wieder her")


func test_first_person_keeps_the_forward_axis() -> void:
	var before: Vector3 = _forward()
	_player.call("set_first_person", true)
	await get_tree().physics_frame
	var after: Vector3 = -_camera().global_transform.basis.z
	assert_almost_eq(before.dot(after), 1.0, 0.01,
		"Die Blickachse bleibt identisch — alle vier Aufrufstellen haengen daran")
	var ray: RayCast3D = _player.get("_shoot_ray") as RayCast3D
	assert_almost_eq((-ray.global_transform.basis.z).dot(after), 1.0, 0.01,
		"Schussrichtung entspricht auch in der Ego-Ansicht der Blickrichtung")


func test_first_person_hides_only_the_body_but_keeps_the_capsule() -> void:
	# Zwei moegliche Anzeigeknoten: das Kapsel-Mesh (Thin-Repo) oder das
	# echter Charaktermodell. Geprueft wird, was gerade da ist — wichtig ist
	# die Eigenschaft, nicht der Knotenname.
	var body: MeshInstance3D = _player.get("_body_mesh") as MeshInstance3D
	var figur: Node3D = _player.get("_modell_root") as Node3D
	var sichtbar: Node3D = null
	if figur != null:
		sichtbar = figur
	elif body != null:
		sichtbar = body
	assert_not_null(sichtbar, "Die Figur hat einen sichtbaren Knoten")
	if sichtbar == null:
		return
	assert_true(sichtbar.visible, "Dritte Person: eigener Koerper sichtbar")
	_player.call("set_first_person", true)
	assert_false(sichtbar.visible, "Ego-Ansicht: eigener Koerper unsichtbar")
	assert_eq(_player.collision_layer, 1 << 2, "Kapsel bleibt auf Layer 3")
	assert_ne(_player.collision_mask, 0, "Kapsel kollidiert weiter (kein Durch-die-Wand)")
	_player.call("set_first_person", false)
	assert_true(sichtbar.visible, "Zurueck: Koerper wieder sichtbar")


func test_shot_hits_the_same_wall_in_both_views() -> void:
	for first_person: bool in [false, true]:
		_player.call("set_first_person", first_person)
		await get_tree().physics_frame
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(8, 8, 1)
		cs.shape = box
		wall.add_child(cs)
		_world.add_child(wall)
		wall.global_position = _player.global_position + _forward() * 12.0 + Vector3(0, 2, 0)
		await get_tree().physics_frame
		await get_tree().physics_frame
		_player.call("_fire")
		var ray: RayCast3D = _player.get("_shoot_ray") as RayCast3D
		assert_true(ray.is_colliding(), "Schuss trifft (first_person=%s)" % str(first_person))
		assert_eq(ray.get_collider(), wall,
			"Schuss trifft dieselbe Wand (first_person=%s)" % str(first_person))
		wall.queue_free()
		await get_tree().physics_frame


func test_grab_works_in_first_person() -> void:
	_player.call("set_first_person", true)
	var prop: PhysicsProp3D = _make_prop(Vector3.ZERO)
	# 3 m, nicht 2 m: in der Ego-Ansicht sitzt die Kamera 1,55 m hoeher als in
	# der dritten Person, der nach unten geneigte Strahl trifft den Boden
	# deshalb erst jenseits von 3 m. Bei 2 m flog er (gemessen) ueber den Prop.
	prop.global_position = _player.global_position + _forward() * 3.0
	await get_tree().physics_frame
	(_player.get("camera_pivot") as Node3D).rotation.x = -0.45
	await get_tree().physics_frame
	await get_tree().physics_frame
	var carry = _player.get("carry")
	assert_true(carry.call("try_grab"), "Greifen funktioniert auch in der Ego-Ansicht")
	assert_true(carry.call("is_holding"), "Prop wird gehalten")


func test_first_person_pulls_the_carried_prop_closer() -> void:
	_player.call("set_first_person", false)
	await get_tree().physics_frame
	var third: float = float(_player.get("carry").get("carry_distance"))
	_player.call("set_first_person", true)
	await get_tree().physics_frame
	var ego: float = float(_player.get("carry").get("carry_distance"))
	assert_lt(ego, third,
		"Getragenes Objekt rueckt naeher (%.2f m statt %.2f m), sonst schwebt es im Blickfeld" % [ego, third])
