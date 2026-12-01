extends Control

const MAIN_MENU = "res://Scenes/Menus/MainMenu.tscn"

@onready var account_list: ItemList = %Accounts
@onready var account_info: Label = %AccountInfo
@onready var stats: Label = %Stats
@onready var username_edit: LineEdit = %Username
@onready var rename_button: Button = %Rename
@onready var world_select: OptionButton = %Worlds
@onready var world_info: Label = %WorldInfo
@onready var wood: SpinBox = %Wood
@onready var stone: SpinBox = %Stone
@onready var fiber: SpinBox = %Fiber
@onready var meat: SpinBox = %Meat
@onready var save_button: Button = %SaveResources
@onready var status: Label = %Status

var accounts: Array[Dictionary] = []
var worlds: Array[Dictionary] = []
var selected_uid: String = ""


func _ready() -> void:
	# Guard the scene itself, not just the main menu button.
	if not DatabaseManager.is_admin():
		var destination: String = MAIN_MENU if DatabaseManager.is_signed_in() else "res://Scenes/World/enter_screen.tscn"
		get_tree().call_deferred("change_scene_to_file", destination)
		return
	_refresh_accounts()


func _refresh_accounts() -> void:
	# Keep the selected account after refreshing the list.
	var previous_uid := selected_uid
	accounts = DatabaseManager.admin_list_accounts()
	account_list.clear()
	var selected := -1
	for i in range(accounts.size()):
		var account := accounts[i]
		account_list.add_item("%s [%s]" % [account["username"], account["role"]])
		if str(account["player_uid"]) == previous_uid:
			selected = i
	if accounts.is_empty():
		selected_uid = ""
		account_info.text = "No accounts available"
		stats.text = ""
		username_edit.text = ""
		rename_button.disabled = true
		worlds.clear()
		world_select.clear()
		world_info.text = "No world selected"
		_set_resources_editable(false)
		status.text = DatabaseManager.last_error
		return
	if selected == -1:
		selected = 0
	account_list.select(selected)
	_on_account_selected(selected)


func _on_account_selected(index: int) -> void:
	if index < 0 or index >= accounts.size():
		return
	# Use the permanent account ID rather than the editable username.
	selected_uid = str(accounts[index]["player_uid"])
	var profile := DatabaseManager.admin_get_profile(selected_uid)
	if profile.is_empty():
		status.text = DatabaseManager.last_error
		rename_button.disabled = true
		worlds.clear()
		world_select.clear()
		_set_resources_editable(false)
		return
	account_info.text = "%s | #%s | %s" % [profile["username"], profile["account_id"], profile["role"]]
	username_edit.text = str(profile["username"])
	rename_button.disabled = false
	stats.text = "Deaths: %s    Kills: %s    Worlds: %s\nGathered: %s    Crafted: %s    Food: %s\nDamage dealt: %s    Taken: %s\nSurvived: %s    Best: %s" % [profile["deaths"], profile["enemies_killed"], profile["worlds_created"], profile["items_gathered"], profile["items_crafted"], profile["food_eaten"], profile["damage_dealt"], profile["damage_taken"], _duration(float(profile["survival_seconds"])), _duration(float(profile["longest_run_seconds"]))]
	worlds = DatabaseManager.admin_list_worlds(selected_uid)
	world_select.clear()
	for world in worlds:
		var world_name: String = str(world["world_name"])
		if int(world["is_development"]) == 1:
			world_name += " (test)"
		world_select.add_item(world_name)
	if worlds.is_empty():
		world_info.text = "No worlds available"
		_set_resources_editable(false)
	else:
		world_select.select(0)
		_on_world_selected(0)
	status.text = DatabaseManager.last_error


func _on_world_selected(index: int) -> void:
	if index < 0 or index >= worlds.size():
		_set_resources_editable(false)
		return
	var world := worlds[index]
	var has_save := int(world["has_save"]) == 1
	# Do not allow edits to unplayed worlds or ended runs.
	var living := has_save and int(world.get("run_ended", 1)) == 0 and int(world.get("health", 0)) > 0
	wood.value = int(world["wood"]) if has_save else 0
	stone.value = int(world["stone"]) if has_save else 0
	fiber.value = int(world["fiber"]) if has_save else 0
	meat.value = int(world["meat"]) if has_save else 0
	if not has_save:
		world_info.text = "Seed %s | Not played yet" % world["seed"]
	else:
		world_info.text = "Seed %s | Deaths: %s | %s" % [world["seed"], world["death_count"], "Alive" if living else "Dead run"]
	_set_resources_editable(living)


func _set_resources_editable(enabled: bool) -> void:
	for input in [wood, stone, fiber, meat]:
		input.editable = enabled
	save_button.disabled = not enabled


func _on_rename_pressed() -> void:
	if not DatabaseManager.admin_rename_account(selected_uid, username_edit.text):
		status.text = DatabaseManager.last_error
		return
	_refresh_accounts()
	status.text = "Username saved."


func _on_save_pressed() -> void:
	var index := world_select.selected
	if index < 0 or index >= worlds.size():
		return
	var world_id: String = str(worlds[index]["world_id"])
	# The database checks permissions and ownership before saving.
	if not DatabaseManager.admin_set_resources(selected_uid, world_id, int(wood.value), int(stone.value), int(fiber.value), int(meat.value)):
		status.text = DatabaseManager.last_error
		return
	# Refresh the saved data without changing which world is selected.
	worlds = DatabaseManager.admin_list_worlds(selected_uid)
	for i in range(worlds.size()):
		if str(worlds[i]["world_id"]) == world_id:
			world_select.select(i)
			_on_world_selected(i)
			break
	status.text = "Resources saved."


func _duration(seconds: float) -> String:
	var total := maxi(0, floori(seconds))
	return "%dh %02dm %02ds" % [floori(total / 3600.0), floori((total % 3600) / 60.0), total % 60]


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)
