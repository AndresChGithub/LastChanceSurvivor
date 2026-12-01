class_name Game_Data
extends RefCounted

const TERRAIN_TYPES = ["Tree", "Boulder", "Plant"]
static var loaded_chunks: Dictionary[Vector2i, Game_Data.Chunk]
static var rendered_chunks: Dictionary[Vector2i, Game_Data.Chunk]

# each player will have an item dictionary to keep track of progress.  Keys are the game's resources,
# values are how many the player has.  
var item_dict: Dictionary[String, int] = {"wood": 0, "stone": 0, "fiber": 0, "knife": 0, "axe": 0, "string": 0, "bow": 0, "pickaxe": 0, "hoe": 0, "meat": 0}

# This file contains data structures to keep track of the game state, which will be stored in SQL

# set seed and for random terrain generation
const seed: int = 1234

class User_Account:
	var username: String
	var password_hash: String
	# number of seconds the player has survived
	var score: int
	var survival := preload("res://Scripts/survival_stats.gd").new()
	# each player will have an item dictionary to keep track of progress.  Keys are the game's resources,
	# values are how many the player has.  
	var item_dict: Dictionary[String, int] = {"wood": 0, "stone": 0, "fiber": 0, "knife": 0, "axe": 0, "string": 0, "bow": 0, "pickaxe": 0, "hoe": 0, "meat": 0}
	var inventory_layout: Array[String] = []
	# Lifetime counters for this world, not cleared by death.
	var items_gathered: int = 0
	var items_crafted: int = 0
	var enemies_killed: int = 0
	var damage_taken: int = 0
	var damage_dealt: int = 0
	var food_eaten: int = 0
	var survival_seconds: float = 0.0
	var run_seconds: float = 0.0
	var longest_run_seconds: float = 0.0
	var death_count: int = 0
	var run_ended: bool = false
	var position: Vector2i
	# world positions of trees/boulders/plants this player has broken.
	# Used as a set (the bool value is unused). Saved in the broken_terrain table.
	var broken_terrain: Dictionary[Vector2i, bool] = {}

	func _init(user: String, hash: String) -> void:
		username = user
		password_hash = hash
		position = Vector2i(0, 0)
		score = 0
		
	func record_survival_time(delta: float) -> void:
		if run_ended or survival.health <= 0 or delta <= 0.0:
			return
		survival_seconds += delta
		run_seconds += delta
		longest_run_seconds = maxf(longest_run_seconds, run_seconds)

	# Keep the account and world, but remove the progress belonging to this run.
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

	func start_run() -> void:
		if not run_ended:
			return
		run_ended = false
		survival.reset()

class Terrain_Item:
	# can be "Tree", "Boulder" or "Plant", etc when we add more
	var type: String
	
	var position: Vector2i
	var durability: int
	
	func _init(t: String, pos: Vector2i):
		type = t
		position = pos
		durability = 100
		
class Chunk:
	# the origin of a chunk is defined as its bottom left corner.
	# the chunk accounts for the square [origin_x, origin_x + 1023] X [origin_y, origin_ + 1023]
	var position: Vector2i
	var rng: RandomNumberGenerator

	var terrain: Array[Terrain_Item] = []
	
	
	func _init(pos: Vector2i, world_seed: int):
		position = pos

		# Create an independent RNG for this chunk
		rng = RandomNumberGenerator.new()
		rng.seed = hash([world_seed, pos])

		# Generate terrain count using a Gaussian distribution
		var mean: float = 100.0
		var std: float = 20.0
		var terrain_count: int = maxi(0, floori(rng.randfn(mean, std)))

		# Generate terrain items
		for i in range(terrain_count):
			var terrain_type: String = TERRAIN_TYPES[
				rng.randi_range(0, TERRAIN_TYPES.size() - 1)
			]

			var x_pos: int = rng.randi_range(0, 1023)
			var y_pos: int = rng.randi_range(0, 1023)

			var terrain_pos = Vector2i(x_pos, y_pos)
			var terrain_item = Terrain_Item.new(terrain_type, terrain_pos)

			terrain.append(terrain_item)
