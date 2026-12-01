extends RefCounted

signal changed
signal damage_taken(amount: int)

const MAX_HEALTH: int = 100
const MAX_HUNGER: int = 100
const HUNGER_INTERVAL: float = 5.0
const STARVATION_INTERVAL: float = 3.0
const HEAL_INTERVAL: float = 5.0
const MEAT_HUNGER: int = 20

var hunger_elapsed: float = 0.0
var starvation_elapsed: float = 0.0
var heal_elapsed: float = 0.0

# Clamp both stats and notify the HUD when either value changes.
var health: int = MAX_HEALTH:
	set(value):
		var next_value := clampi(value, 0, MAX_HEALTH)
		if health != next_value:
			health = next_value
			changed.emit()

var hunger: int = MAX_HUNGER:
	set(value):
		var next_value := clampi(value, 0, MAX_HUNGER)
		if hunger != next_value:
			hunger = next_value
			changed.emit()


func take_damage(amount: int) -> void:
	var actual_damage := mini(health, maxi(amount, 0))
	if actual_damage == 0:
		return
	# Record damage before health changes, since a lethal hit saves the run.
	damage_taken.emit(actual_damage)
	health -= actual_damage


func heal(amount: int) -> void:
	health += maxi(amount, 0)


func reduce_hunger(amount: int) -> void:
	hunger -= maxi(amount, 0)


func restore_hunger(amount: int) -> void:
	hunger += maxi(amount, 0)


# Called only while the game is active. A dead player cannot regenerate.
func advance_time(delta: float) -> void:
	if health <= 0 or delta <= 0.0:
		return
	# Process elapsed time in small steps, even if a frame takes a while.
	while delta > 0.0 and health > 0:
		var step := minf(delta, 1.0)
		delta -= step
		# Starvation and regeneration have separate timers from hunger decay.
		if hunger == 0:
			starvation_elapsed += step
			if starvation_elapsed >= STARVATION_INTERVAL:
				starvation_elapsed -= STARVATION_INTERVAL
				take_damage(5)
		else:
			starvation_elapsed = 0.0
		if health <= 0:
			return
		if hunger > 80 and health < MAX_HEALTH:
			heal_elapsed += step
			if heal_elapsed >= HEAL_INTERVAL:
				heal_elapsed -= HEAL_INTERVAL
				heal(2)
		else:
			heal_elapsed = 0.0
		hunger_elapsed += step
		if hunger_elapsed >= HUNGER_INTERVAL:
			hunger_elapsed -= HUNGER_INTERVAL
			reduce_hunger(1)


# Do not consume food if the player is dead or already full.
func eat_meat(inventory: Dictionary) -> bool:
	if health <= 0 or hunger >= MAX_HUNGER or inventory.get("meat", 0) <= 0:
		return false
	inventory["meat"] -= 1
	restore_hunger(MEAT_HUNGER)
	starvation_elapsed = 0.0
	return true


func reset_timers() -> void:
	hunger_elapsed = 0.0
	starvation_elapsed = 0.0
	heal_elapsed = 0.0


func reset() -> void:
	reset_timers()
	health = MAX_HEALTH
	hunger = MAX_HUNGER
