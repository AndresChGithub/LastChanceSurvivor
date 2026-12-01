extends Control

const Stats = preload("res://Scripts/Gameplay/survival_stats.gd")

@onready var health_bar: ProgressBar = $Vitals/HealthBar
@onready var hunger_bar: ProgressBar = $Vitals/HungerBar
@onready var health_label: Label = $Vitals/HealthLabel
@onready var hunger_label: Label = $Vitals/HungerLabel
@onready var hotbar = $Hotbar

var stats: Stats


# Bind to the player\'s stats instead of maintaining separate HUD values.
func bind_stats(player_stats: Stats) -> void:
	# Disconnect the old signal before rebinding to another stats object.
	if stats != null and stats.changed.is_connected(_refresh_stats):
		stats.changed.disconnect(_refresh_stats)
	stats = player_stats
	stats.changed.connect(_refresh_stats)
	health_bar.max_value = Stats.MAX_HEALTH
	hunger_bar.max_value = Stats.MAX_HUNGER
	_refresh_stats()


# Refresh both bars and labels whenever a survival value changes.
func _refresh_stats() -> void:
	health_bar.value = stats.health
	hunger_bar.value = stats.hunger
	health_label.text = "Health: %d / %d" % [stats.health, Stats.MAX_HEALTH]
	hunger_label.text = "Hunger: %d / %d" % [stats.hunger, Stats.MAX_HUNGER]
