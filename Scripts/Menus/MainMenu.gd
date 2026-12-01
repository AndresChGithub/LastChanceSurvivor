extends Control

# Main menu for signed-in accounts. Multiplayer is not implemented.
const WELCOME_SCENE: String = "res://Scenes/World/enter_screen.tscn"
const WORLD_SELECT_SCENE: String = "res://Scenes/Menus/WorldSelect.tscn"

@onready var account_label: Label = $Center/Panel/Margin/Menu/AccountLabel
@onready var admin_button: Button = $Center/Panel/Margin/Menu/AdminButton
@onready var status_label: Label = $Center/Panel/Margin/Menu/StatusLabel


func _ready() -> void:
	if not DatabaseManager.is_signed_in():
		# Return to the entrance if the session is missing.
		get_tree().call_deferred("change_scene_to_file", WELCOME_SCENE)
		return

	account_label.text = "Signed in as " + str(DatabaseManager.current_player.get("username", "Unknown"))
	status_label.text = ""
	# Only show the admin menu to administrator accounts.
	admin_button.visible = DatabaseManager.is_admin()


func _on_play_pressed() -> void:
	get_tree().change_scene_to_file(WORLD_SELECT_SCENE)


func _on_join_multiplayer_pressed() -> void:
	status_label.text = "Join Multiplayer is coming later."


func _on_profile_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/Menus/PlayerProfile.tscn")


func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/Menus/AudioSettings.tscn")


func _on_log_out_pressed() -> void:
	# Save only if the player has entered a world.
	if not DatabaseManager.current_world_id.is_empty() and not DatabaseManager.save_current_account():
		status_label.text = "Could not save: " + DatabaseManager.last_error
		return

	DatabaseManager.sign_out()
	get_tree().change_scene_to_file(WELCOME_SCENE)


func _on_quit_pressed() -> void:
	if DatabaseManager.is_signed_in():
		if not DatabaseManager.current_world_id.is_empty() and not DatabaseManager.save_current_account():
			status_label.text = "Could not save: " + DatabaseManager.last_error
			return
	get_tree().quit()


func _on_admin_pressed() -> void:
	# Check permission again and save any active world before opening the panel.
	if not DatabaseManager.is_admin():
		status_label.text = "Administrator access required."
		return
	if not DatabaseManager.current_world_id.is_empty() and not DatabaseManager.save_current_account():
		status_label.text = "Could not save: " + DatabaseManager.last_error
		return
	get_tree().change_scene_to_file("res://Scenes/Menus/AdminPanel.tscn")
