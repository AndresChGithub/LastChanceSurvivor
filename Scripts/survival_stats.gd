extends RefCounted

signal changed

const MAX_HEALTH: int = 100
const MAX_HUNGER: int = 100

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
	health -= maxi(amount, 0)


func heal(amount: int) -> void:
	health += maxi(amount, 0)


func reduce_hunger(amount: int) -> void:
	hunger -= maxi(amount, 0)


func restore_hunger(amount: int) -> void:
	hunger += maxi(amount, 0)
