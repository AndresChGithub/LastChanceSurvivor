extends Control

@onready var username_input: LineEdit = $Center/Panel/Margin/VBoxContainer/Username
@onready var password_input: LineEdit = $Center/Panel/Margin/VBoxContainer/Password
@onready var status_label: Label = $Center/Panel/Margin/VBoxContainer/StatusLabel


func _on_login_pressed() -> void:
	# Trim the username, but keep the password exactly as entered.
	var username: String = username_input.text.strip_edges()
	var password: String = password_input.text

	if DatabaseManager.login_account(username, password):
		get_tree().change_scene_to_file("res://Scenes/Menus/MainMenu.tscn")
	else:
		status_label.text = DatabaseManager.last_error
		password_input.clear()


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/World/enter_screen.tscn")
