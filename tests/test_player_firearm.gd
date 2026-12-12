extends GutTest
## Regression fuer den ausgelagerten Hitscan-Pfad von `PlayerController`.

var _world: Node3D
var _player: PlayerController


func before_each() -> void:
	GameState.reset_session()
	_world = Node3D.new()
	add_child_autofree(_world)
	_add_ground()
	GorePool.bind_world(_world)
	_player = PlayerController.new()
	_world.add_child(_player)
	_player.global_position = Vector3(0.0, 0.05, 0.0)
	var pistol_idx: int = GameState.weapon_index_of("pistol")
	GameState.select_weapon(pistol_idx)
	await get_tree().physics_frame


func after_each() -> void:
	GameState.reset_session()


func _add_ground() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(300.0, 1.0, 300.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(collision)
	_world.add_child(floor_body)


func test_player_firearm_facade_damages_actor_on_hitscan_ray() -> void:
	var target := HumanoidActor.new()
	_world.add_child(target)
	target.set_physics_process(false)
	var ray: RayCast3D = _player.get("_shoot_ray") as RayCast3D
	var shot_direction: Vector3 = -ray.global_transform.basis.z.normalized()
	target.global_position = ray.global_position + shot_direction * 7.0 - Vector3.UP * 0.88
	await get_tree().physics_frame
	var health_before: float = target.health

	_player.call("_fire")

	assert_true(ray.is_colliding(), "Hitscan-Ray trifft ein Ziel")
	assert_ne(ray.get_collider(), _player, "Schuss trifft nicht den Schuetzen")
	assert_lt(target.health, health_before, "Extrahierter Schusspfad leitet Treffer an HumanoidActor weiter")
