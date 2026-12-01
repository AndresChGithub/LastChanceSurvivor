
extends StaticBody2D

signal resources_collected(resource_type: String, amount: int)

@export var hits_to_break: int = 3
@export var resource_type: String = "wood"
@export var resource_amount: int = 1

var hits_remaining: int


func _ready() -> void:
	hits_remaining = hits_to_break

	# This player already broke this one on an earlier visit - don't show it.
	if DatabaseManager.is_terrain_broken(_world_key()):
		queue_free()


# Each world is generated from its own fixed seed, so an object's position
# identifies it across sessions.
func _world_key() -> Vector2i:
	return Vector2i(global_position.round())


func harvest(hit_count: int = 1) -> void:
	if hits_remaining <= 0 or hit_count <= 0:
		return

	var collected_hits := mini(hit_count, hits_remaining)
	hits_remaining -= collected_hits
	resources_collected.emit(resource_type, resource_amount * collected_hits)

	if hits_remaining == 0:
		DatabaseManager.mark_terrain_broken(_world_key())
		queue_free()
