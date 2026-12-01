extends Node2D

const EnemyScript = preload("res://Scripts/Gameplay/enemy.gd")
const ENEMY_SCENE = preload("res://Scenes/Entities/Enemy.tscn")

@export var max_enemies: int = 5
@export var spawn_interval: float = 15.0
@export var difficulty_step_seconds: float = 60.0
@export var interval_reduction: float = 3.0
@export var minimum_spawn_interval: float = 3.0
@export var extra_enemies_per_step: int = 2
@export var maximum_population: int = 15
@export var initial_delay: float = 3.0
@export var min_spawn_distance: float = 180.0
@export var max_spawn_distance: float = 230.0
@export var despawn_distance: float = 650.0

var player: Node2D
var enemies: Array[Node2D] = []
var time_until_spawn: float = 0.0
var run_seconds: float = 0.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	time_until_spawn = initial_delay


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player):
		return

	# Remove defeated enemies and enemies left far behind by the player.
	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			enemies.remove_at(i)
		elif enemy.global_position.distance_to(player.global_position) > despawn_distance:
			enemy.queue_free()
			enemies.remove_at(i)

	if not player.call("is_alive"):
		return

	# Shorten the spawn delay as the current run gets harder.
	run_seconds += delta
	time_until_spawn = minf(time_until_spawn, current_spawn_interval()) - delta
	if time_until_spawn <= 0.0:
		if enemies.size() < current_population_limit():
			time_until_spawn = current_spawn_interval() if spawn_enemy() else 1.0
		else:
			time_until_spawn = 1.0


# Each completed difficulty interval increases the spawn rate and population cap.
func difficulty_stage() -> int:
	return floori(run_seconds / maxf(difficulty_step_seconds, 1.0))


func current_spawn_interval() -> float:
	return maxf(minimum_spawn_interval, spawn_interval - difficulty_stage() * interval_reduction)


func current_population_limit() -> int:
	return mini(maximum_population, max_enemies + difficulty_stage() * extra_enemies_per_step)


func spawn_enemy() -> bool:
	if not is_instance_valid(player) or not player.call("is_alive"):
		return false
	if enemies.size() >= current_population_limit():
		return false

	# Try a few positions so enemies do not spawn inside solid terrain.
	var shape := CircleShape2D.new()
	shape.radius = 18.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	# Check physics layers 1 and 4 before placing an enemy.
	query.collision_mask = 9
	query.collide_with_areas = false
	for attempt in range(12):
		var direction := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU))
		var distance := rng.randf_range(min_spawn_distance, max_spawn_distance)
		var spawn_position := player.global_position + direction * distance
		query.transform = Transform2D(0.0, spawn_position)
		if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			continue

		var enemy := ENEMY_SCENE.instantiate() as EnemyScript
		enemy.target = player
		enemy.position = to_local(spawn_position)
		add_child(enemy)
		enemies.append(enemy)
		return true

	return false
