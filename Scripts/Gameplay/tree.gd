
extends StaticBody2D

signal resources_collected(resource_type: String, amount: int)

@export var hits_to_break: int = 3
@export var resource_type: String = "wood"
@export var resource_amount: int = 1

var hits_remaining: int


func _ready() -> void:
	hits_remaining = hits_to_break

	# Skip resources that were already destroyed in this world.
	if DatabaseManager.is_terrain_broken(_world_key()):
		queue_free()


# The world seed keeps resource positions consistent between sessions.
func _world_key() -> Vector2i:
	return Vector2i(global_position.round())


func harvest(hit_count: int = 1) -> void:
	if hits_remaining <= 0 or hit_count <= 0:
		return

	# Tools can harvest several hits at once, but only award what is left.
	var collected_hits := mini(hit_count, hits_remaining)
	hits_remaining -= collected_hits
	resources_collected.emit(resource_type, resource_amount * collected_hits)

	# Record depleted resources so they stay gone when the world is reloaded.
	if hits_remaining == 0:
		DatabaseManager.mark_terrain_broken(_world_key())
		queue_free()
