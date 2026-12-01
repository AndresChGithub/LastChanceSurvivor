extends CharacterBody2D

enum State { IDLE, CHASE, ATTACK, DEAD }

@export var max_health: int = 30
@export var move_speed: float = 180.0
@export var detection_range: float = 250.0
@export var attack_range: float = 36.0
@export var attack_damage: int = 10
@export var attack_interval: float = 1.5

var health: int = 30
# The spawner assigns the player as the target.
var target: Node2D
var state: State = State.IDLE
var attack_cooldown: float = 0.0
var hit_flash: float = 0.0


func _ready() -> void:
	health = max_health
	queue_redraw()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
		queue_redraw()

	update_behavior(delta)
	move_and_slide()


# Choose a state based on the distance to the player.
func update_behavior(delta: float) -> void:
	velocity = Vector2.ZERO
	if state == State.DEAD:
		return

	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if not is_instance_valid(target) or not target.call("is_alive"):
		state = State.IDLE
		return

	var distance := global_position.distance_to(target.global_position)
	if distance <= attack_range:
		state = State.ATTACK
		try_attack()
	elif distance <= detection_range:
		state = State.CHASE
		velocity = global_position.direction_to(target.global_position) * move_speed
	else:
		state = State.IDLE


func try_attack() -> bool:
	if state == State.DEAD or attack_cooldown > 0.0:
		return false
	if not is_instance_valid(target) or not target.call("is_alive"):
		return false
	if global_position.distance_to(target.global_position) > attack_range:
		return false

	target.call("take_damage", attack_damage)
	attack_cooldown = attack_interval
	return true


# Return true only on a killing hit so the caller can award loot once.
func take_damage(amount: int) -> bool:
	if state == State.DEAD or amount <= 0:
		return false
	health = maxi(0, health - amount)
	if health == 0:
		state = State.DEAD
		velocity = Vector2.ZERO
		queue_free()
		return true
	else:
		hit_flash = 0.12
		queue_redraw()
	return false


# Draw the slime and its health bar without needing a sprite asset.
func _draw() -> void:
	var outline := Color("#342039")
	var body := Color("#a74a76") if hit_flash <= 0.0 else Color("#f4bdc8")
	draw_rect(Rect2(-12, -8, 24, 18), outline)
	draw_rect(Rect2(-8, -12, 16, 24), outline)
	draw_rect(Rect2(-10, -6, 20, 14), body)
	draw_rect(Rect2(-6, -10, 12, 20), body)
	draw_rect(Rect2(-6, -8, 10, 3), Color("#d982a2"))
	draw_rect(Rect2(-6, -3, 3, 4), outline)
	draw_rect(Rect2(3, -3, 3, 4), outline)
	# Scale the health bar to the remaining HP.
	draw_rect(Rect2(-15, -21, 30, 5), Color("#242424"))
	draw_rect(Rect2(-14, -20, 28 * float(health) / maxf(1.0, max_health), 3), Color("#dc5555"))
