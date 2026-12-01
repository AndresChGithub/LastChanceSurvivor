class_name Game_Data
extends RefCounted

# Terrain objects available during world generation.
const TERRAIN_TYPES = ["Tree", "Boulder", "Plant"]
# Generated chunk data and chunks already rendered in the current scene.
static var loaded_chunks: Dictionary[Vector2i, Game_Data.Chunk]
static var rendered_chunks: Dictionary[Vector2i, Game_Data.Chunk]

# Default item quantities for a Game_Data instance.
var item_dict: Dictionary[String, int] = {"wood": 0, "stone": 0, "fiber": 0, "knife": 0, "axe": 0, "string": 0, "bow": 0, "pickaxe": 0, "hoe": 0, "meat": 0}

# Default world seed; individual worlds supply their own seed.
const seed: int = 1234

# Account data and progress for the currently selected world.
class User_Account:
	var username: String
	var password_hash: String
	var score: int
	var survival := preload("res://Scripts/Gameplay/survival_stats.gd").new()
	# Item names are the keys; values are the quantities owned in this world.
	var item_dict: Dictionary[String, int] = {"wood": 0, "stone": 0, "fiber": 0, "knife": 0, "axe": 0, "string": 0, "bow": 0, "pickaxe": 0, "hoe": 0, "meat": 0}
	# Slot order is stored separately from item quantities.
	var inventory_layout: Array[String] = []
	# Lifetime counters for this world, not cleared by death.
	var items_gathered: int = 0
	var items_crafted: int = 0
	var enemies_killed: int = 0
	var damage_taken: int = 0
	var damage_dealt: int = 0
	var food_eaten: int = 0
	var survival_seconds: float = 0.0
	# Current run time resets on death; the longest run does not.
	var run_seconds: float = 0.0
	var longest_run_seconds: float = 0.0

	var death_count: int = 0
	var run_ended: bool = false
	var position: Vector2i
	# World positions of harvested objects, saved in the broken_terrain table.
	# The dictionary is used as a set; only the position keys matter.
	var broken_terrain: Dictionary[Vector2i, bool] = {}

	func _init(user: String, hash: String) -> void:
		username = user
		password_hash = hash
		position = Vector2i(0, 0)
		score = 0

	# Only count time while the player is alive in an active run.
	func record_survival_time(delta: float) -> void:
		if run_ended or survival.health <= 0 or delta <= 0.0:
			return
		survival_seconds += delta
		run_seconds += delta
		longest_run_seconds = maxf(longest_run_seconds, run_seconds)

	# Clear current run progress but keep lifetime stats and harvested terrain.
	func end_run() -> void:
		if run_ended:
			return
		run_ended = true
		death_count += 1
		run_seconds = 0.0
		for item in item_dict:
			item_dict[item] = 0
		inventory_layout.clear()
		position = Vector2i.ZERO
		score = 0
		survival.health = 0

	# Restart in the same world after a death.
	func start_run() -> void:
		if not run_ended:
			return
		run_ended = false
		survival.reset()

# Data for a single generated terrain object.
class Terrain_Item:
	var type: String

	var position: Vector2i
	var durability: int

	func _init(t: String, pos: Vector2i):
		type = t
		position = pos
		durability = 100

class Chunk:
	# Each chunk covers a 1024 by 1024 area from its origin.
	# Terrain positions are local to the chunk.
	var position: Vector2i
	var rng: RandomNumberGenerator

	var terrain: Array[Terrain_Item] = []

	func _init(pos: Vector2i, world_seed: int):
		position = pos

		# The same seed and chunk position produce the same terrain.
		rng = RandomNumberGenerator.new()
		rng.seed = hash([world_seed, pos])

		# Vary the number of objects around an average of 100 per chunk.
		var mean: float = 100.0
		var std: float = 20.0
		var terrain_count: int = maxi(0, floori(rng.randfn(mean, std)))

		# Pick a terrain type and local position for each object.
		for i in range(terrain_count):
			var terrain_type: String = TERRAIN_TYPES[
				rng.randi_range(0, TERRAIN_TYPES.size() - 1)
			]

			var x_pos: int = rng.randi_range(0, 1023)
			var y_pos: int = rng.randi_range(0, 1023)

			var terrain_pos = Vector2i(x_pos, y_pos)
			var terrain_item = Terrain_Item.new(terrain_type, terrain_pos)

			terrain.append(terrain_item)
