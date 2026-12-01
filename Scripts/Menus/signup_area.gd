extends Area2D


func _on_body_entered(_body: Node2D) -> void:
	# Defer the scene change until the physics callback finishes.
	get_tree().call_deferred("change_scene_to_file", "res://Scenes/Menus/signup.tscn")
