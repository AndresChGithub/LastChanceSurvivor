extends CharacterBody2D

# Game.gd receives these signals to update inventory and lifetime stats.
signal resource_collected(resource_type: String, amount: int)
signal enemy_damaged(amount: int, killed: bool)

const SPEED: float = 360.0
const MobileMode = preload("res://Scripts/Mobile/mobile_mode.gd")
const EnemyScript = preload("res://Scripts/Gameplay/enemy.gd")
# Melee distance and mouse targeting use separate ranges.
const ATTACK_RANGE: float = 68.0
const AIM_RADIUS: float = 28.0
const ATTACK_INTERVAL: float = 0.35

var mobile_mode: bool = MobileMode.is_enabled()
var mobile_move_vector: Vector2 = Vector2.ZERO
var mobile_facing: Vector2 = Vector2.LEFT

var equipped_item: String = ""
var attack_cooldown: float = 0.0

# Keep health and hunger in a separate object shared with the HUD.
var survival := preload("res://Scripts/Gameplay/survival_stats.gd").new()

@onready var sprite: Sprite2D = $player_sprite
@onready var interaction_range: Area2D = $InteractionRange
@onready var camera: Camera2D = $"../Camera2D"

func _physics_process(delta: float) -> void:
	if not is_alive():
		velocity = Vector2.ZERO
		return
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	var direction = Input.get_vector(
		"move_left", "move_right",
		"move_up", "move_down"
	)

	# The joystick overrides keyboard movement only when it is active.
	if mobile_mode and mobile_move_vector != Vector2.ZERO:
		direction = mobile_move_vector

	velocity = direction * SPEED
	move_and_slide()
	camera.position = position


func is_alive() -> bool:
	return survival.health > 0


func take_damage(amount: int) -> void:
	survival.take_damage(amount)


func heal(amount: int) -> void:
	survival.heal(amount)


func reduce_hunger(amount: int) -> void:
	survival.reduce_hunger(amount)


func restore_hunger(amount: int) -> void:
	survival.restore_hunger(amount)


# Load the current chunk and its eight neighbors as the player explores.
func render_chunks() -> void:
	var current_chunk = Vector2i(
		floori(position.x / 1024.0) * 1024,
		floori(position.y / 1024.0) * 1024
	)
	var chunks_to_render = [
		current_chunk,
		current_chunk + Vector2i(1024, 0),
		current_chunk + Vector2i(-1024, 0),
		current_chunk + Vector2i(0, 1024),
		current_chunk + Vector2i(0, -1024),
		current_chunk + Vector2i(1024, 1024),
		current_chunk + Vector2i(-1024, -1024),
		current_chunk + Vector2i(1024, -1024),
		current_chunk + Vector2i(-1024, 1024)
	]
	for chunk_pos in chunks_to_render:
		# Do not instantiate terrain a second time for a rendered chunk.
		if Game_Data.rendered_chunks.has(chunk_pos):
			pass
		else:
			if Game_Data.loaded_chunks.has(chunk_pos):
				render_chunk(Game_Data.loaded_chunks[chunk_pos])
				Game_Data.rendered_chunks[chunk_pos] = Game_Data.loaded_chunks[chunk_pos]
			else:
				# Use the saved world seed so terrain is repeatable.
				Game_Data.loaded_chunks[chunk_pos] = Game_Data.Chunk.new(chunk_pos, DatabaseManager.get_current_world_seed())
				render_chunk(Game_Data.loaded_chunks[chunk_pos])
				Game_Data.rendered_chunks[chunk_pos] = Game_Data.loaded_chunks[chunk_pos]


func _process(delta: float) -> void:
	if get_tree().current_scene.name == "Game":
		render_chunks()

	# Face the cursor on PC and the last movement direction on mobile.
	var mouse_direction = get_global_mouse_position() - sprite.global_position
	if mobile_mode:
		if mobile_move_vector != Vector2.ZERO:
			mobile_facing = mobile_move_vector
		mouse_direction = mobile_facing

	if mouse_direction.length_squared() < 1.0:
		return

	var target_angle = mouse_direction.angle() + PI

	sprite.global_rotation = lerp_angle(
		sprite.global_rotation,
		target_angle,
		12.0 * delta
	)

	if get_tree().current_scene.name == "Game":
		render_chunks()


const tree_scene = preload("res://Scenes/Entities/Tree.tscn")
const boulder_scene = preload("res://Scenes/Entities/Boulder.tscn")
const plant_scene = preload("res://Scenes/Entities/Plant.tscn")


# Turn generated terrain records into interactive scene objects.
func render_chunk(chunk: Game_Data.Chunk):
	for terrain in chunk.terrain:
		var pos = terrain.position + chunk.position
		# Leave an open area around the world origin for spawning.
		if abs(pos.x) < 250 and abs(pos.y) < 250:
			continue

		if terrain.type == "Tree":
			var tree = tree_scene.instantiate()
			tree.position = terrain.position + chunk.position
			tree.resources_collected.connect(resource_collected.emit)
			get_parent().add_child(tree)
		if terrain.type == "Boulder":
			var boulder = boulder_scene.instantiate()
			boulder.position = terrain.position + chunk.position
			boulder.resources_collected.connect(resource_collected.emit)
			get_parent().add_child(boulder)
		if terrain.type == "Plant":
			var plant = plant_scene.instantiate()
			plant.position = terrain.position + chunk.position
			plant.resources_collected.connect(resource_collected.emit)
			get_parent().add_child(plant)


func _unhandled_input(event: InputEvent) -> void:
	# Mobile uses the explicit Interact button so menu/joystick taps never harvest.
	if mobile_mode or not is_alive():
		return
	if event.is_action_pressed("harvest"):
		if not try_attack_enemy():
			try_harvest()


# A phone has no mouse aim: attack the closest in-range enemy, or gather
# the closest resource using the same rules as desktop.
func mobile_interact() -> void:
	if not is_alive():
		return
	var closest_enemy: EnemyScript = null
	var closest_distance: float = ATTACK_RANGE
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as EnemyScript
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		var distance := global_position.distance_to(enemy.global_position)
		if distance <= closest_distance:
			closest_distance = distance
			closest_enemy = enemy
	if closest_enemy != null:
		mobile_facing = closest_enemy.global_position - global_position
		if attack_cooldown <= 0.0:
			_hit_enemy(closest_enemy)
			attack_cooldown = ATTACK_INTERVAL
		return
	try_harvest()


# Items without a melee bonus use fist damage.
static func attack_damage_for(item: String) -> int:
	match item:
		"knife":
			return 15
		"axe":
			return 20
		"pickaxe":
			return 10
		_:
			return 5


# Click an enemy within melee range; otherwise keep normal harvesting.
func try_attack_enemy() -> bool:
	var closest_enemy: EnemyScript = null
	var closest_distance := AIM_RADIUS
	var mouse_position := get_global_mouse_position()

	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as EnemyScript
		if enemy == null or enemy.is_queued_for_deletion():
			continue
		if global_position.distance_to(enemy.global_position) > ATTACK_RANGE:
			continue
		var distance := mouse_position.distance_to(enemy.global_position)
		if distance <= closest_distance:
			closest_distance = distance
			closest_enemy = enemy

	if closest_enemy == null:
		return false
	# A targeted enemy consumes the interaction even during cooldown.
	if not is_alive() or attack_cooldown > 0.0:
		return true

	_hit_enemy(closest_enemy)
	attack_cooldown = ATTACK_INTERVAL
	return true


func _hit_enemy(enemy: EnemyScript) -> void:
	if not is_alive():
		return
	# Count actual HP lost, not damage beyond the enemy's remaining health.
	var before := enemy.health
	var killed := enemy.take_damage(attack_damage_for(equipped_item))
	var dealt := before - enemy.health
	if dealt > 0:
		enemy_damaged.emit(dealt, killed)
	# Award one meat for a confirmed kill.
	if killed:
		resource_collected.emit("meat", 1)


func try_harvest() -> void:
	if not is_alive():
		return
	var closest_resource: Node2D = null
	var closest_distance: float = INF

	# Only consider harvestable bodies within the interaction area.
	for body in interaction_range.get_overlapping_bodies():
		if not body.is_in_group("harvestable"):
			continue

		if not body.has_method("harvest"):
			continue

		var distance = global_position.distance_to(body.global_position)

		if distance < closest_distance:
			closest_distance = distance
			closest_resource = body

	if closest_resource != null:
		if mobile_mode:
			mobile_facing = closest_resource.global_position - global_position
		closest_resource.harvest(harvest_hits_for(equipped_item))


# A pickaxe can collect up to three hits of resources at once.
static func harvest_hits_for(item: String) -> int:
	return 3 if item == "pickaxe" else 1
