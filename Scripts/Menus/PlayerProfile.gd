extends Control

const MAIN_MENU_SCENE = "res://Scenes/Menus/MainMenu.tscn"

@onready var username_label: Label = $Center/Panel/Margin/Content/Username
@onready var stats_grid: GridContainer = $Center/Panel/Margin/Content/Stats
@onready var status_label: Label = $Center/Panel/Margin/Content/Status


func _ready() -> void:
	if not DatabaseManager.is_signed_in():
		get_tree().call_deferred("change_scene_to_file", "res://Scenes/World/enter_screen.tscn")
		return
	# The database combines lifetime stats across the account's worlds.
	var profile := DatabaseManager.get_current_profile()
	if profile.is_empty():
		status_label.text = DatabaseManager.last_error
		return
	username_label.text = "%s  |  Account #%s" % [profile["username"], profile["account_id"]]
	_add_stat("Deaths", str(profile["deaths"]))
	_add_stat("Enemies killed", str(profile["enemies_killed"]))
	_add_stat("Items gathered", str(profile["items_gathered"]))
	_add_stat("Items crafted", str(profile["items_crafted"]))
	_add_stat("Damage taken", str(profile["damage_taken"]))
	_add_stat("Damage dealt", str(profile["damage_dealt"]))
	_add_stat("Food eaten", str(profile["food_eaten"]))
	_add_stat("Worlds created", str(profile["worlds_created"]))
	_add_stat("Total survival time", format_duration(float(profile["survival_seconds"])))
	_add_stat("Longest run", format_duration(float(profile["longest_run_seconds"])))


# Build each stat card using the same layout.
func _add_stat(stat_name: String, value: String) -> void:
	var cell := PanelContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.custom_minimum_size = Vector2(0, 30)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("263842")
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	cell.add_theme_stylebox_override("panel", style)
	stats_grid.add_child(cell)

	var row := HBoxContainer.new()
	cell.add_child(row)
	var name_label := Label.new()
	name_label.text = stat_name
	name_label.add_theme_font_size_override("font_size", 12)
	name_label.add_theme_color_override("font_color", Color("c8d9db"))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var value_label := Label.new()
	value_label.text = value
	value_label.add_theme_font_size_override("font_size", 14)
	value_label.add_theme_color_override("font_color", Color("f7c87c"))
	row.add_child(value_label)


static func format_duration(seconds: float) -> String:
	var total := maxi(0, floori(seconds))
	var hours := floori(total / 3600.0)
	var minutes := floori((total % 3600) / 60.0)
	return "%dh %02dm %02ds" % [hours, minutes, total % 60]


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
