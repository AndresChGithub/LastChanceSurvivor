
extends Node2D

@export var allow_guest_testing: bool = false

# IDs used by the in-game menu.
enum MenuItem { ACCOUNT, SAVE, SAVE_AND_EXIT, ADD_TEST_WOOD }

@onready var mobile_controls = $CanvasLayer/HUD/MobileControls
@onready var player: CharacterBody2D = $Player
@onready var enemy_spawner = $EnemySpawner
@onready var survival_hud = $CanvasLayer/HUD/SurvivalHUD
@onready var status_label: Label = $CanvasLayer/HUD/StatusLabel
@onready var status_timer: Timer = $CanvasLayer/HUD/StatusTimer
@onready var menu_button: MenuButton = $CanvasLayer/HUD/MenuButton
@onready var death_screen: Control = $CanvasLayer/HUD/DeathScreen
@onready var death_message: Label = $CanvasLayer/HUD/DeathScreen/Center/Panel/Content/Message
@onready var new_run_button: Button = $CanvasLayer/HUD/DeathScreen/Center/Panel/Content/NewRun
@onready var death_menu_button: Button = $CanvasLayer/HUD/DeathScreen/Center/Panel/Content/MainMenu

var run_over: bool = false
var guest_deaths: int = 0

@onready var crafting_toggle: Button = $CanvasLayer/HUD/CraftingToggle
@onready var crafting_panel: PanelContainer = $CanvasLayer/HUD/CraftingPanel
@onready var crafting_buttons: VBoxContainer = $CanvasLayer/HUD/CraftingPanel/Recipes

var crafting := preload("res://Scripts/Inventory/crafting.gd").new()
var guest_resources: Dictionary[String, int] = {
	"wood": 0,
	"stone": 0,
	"fiber": 0,
	"knife": 0,
	"axe": 0,
	"string": 0,
	"bow": 0,
	"pickaxe": 0,
	"hoe": 0,
	"meat": 0
}


func _ready() -> void:
	# The chunk cache survives scene changes, but the terrain nodes do not.
	# Clear it so the new scene can generate its terrain again.
	Game_Data.rendered_chunks.clear()

	player.resource_collected.connect(_on_resource_collected)
	player.enemy_damaged.connect(_on_enemy_damaged)
	status_timer.timeout.connect(status_label.hide)

	var account = DatabaseManager.current_account

	# Only enter gameplay with a selected world, unless testing as a guest.
	if account == null and not allow_guest_testing:
		get_tree().call_deferred(
			"change_scene_to_file",
			"res://Scenes/Menus/login.tscn"
		)
		return

	if account != null and DatabaseManager.current_world_id.is_empty():
		get_tree().call_deferred("change_scene_to_file", "res://Scenes/Menus/WorldSelect.tscn")
		return

	# Use the saved survival state directly so the HUD and account stay in sync.
	if account != null:
		player.survival = account.survival
	survival_hud.bind_stats(player.survival)
	player.survival.changed.connect(_on_survival_changed)
	player.survival.damage_taken.connect(_on_damage_taken)
	enemy_spawner.player = player
	if account != null:
		enemy_spawner.run_seconds = account.run_seconds
	# Enable collision layer 4 here without changing the entrance player scene.
	player.collision_mask |= 8
	survival_hud.hotbar.selection_changed.connect(_on_hotbar_selection_changed)
	survival_hud.hotbar.inventory_toggled.connect(_on_inventory_toggled)
	# Restore the saved layout before listening for changes to it.
	if account != null:
		survival_hud.hotbar.restore_layout(account.inventory_layout)
	survival_hud.hotbar.layout_changed.connect(_on_inventory_layout_changed)

	_build_menu(account)
	crafting_toggle.pressed.connect(_toggle_crafting)
	for item in crafting.recipe_book:
		var button := crafting_buttons.get_node(item.name.capitalize()) as Button
		button.pressed.connect(_on_craft_pressed.bind(item.name))

	if account != null and account.position != Vector2i.ZERO:
		player.position = Vector2(account.position)

	_update_inventory()
	mobile_controls.interact_requested.connect(player.mobile_interact)
	mobile_controls.eat_requested.connect(_eat_selected_meat)
	new_run_button.pressed.connect(_on_new_run_pressed)
	death_menu_button.pressed.connect(_on_death_menu_pressed)
	if (account != null and account.run_ended) or player.survival.health == 0:
		_end_run()


# Survival time and hunger advance only while the player is alive.
func _process(delta: float) -> void:
	if not run_over and player.is_alive():
		var account = DatabaseManager.current_account
		if account != null:
			account.record_survival_time(delta)
		player.survival.advance_time(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if run_over or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	if event.physical_keycode == KEY_E or event.keycode == KEY_E:
		_eat_selected_meat()
		get_viewport().set_input_as_handled()


# Both the keyboard shortcut and the mobile Eat button use this function.
func _eat_selected_meat() -> void:
	if run_over or not player.is_alive():
		return
	if survival_hud.hotbar.get_selected_item() != "meat":
		_show_status("Select meat in the hotbar to eat")
		return
	var inventory: Dictionary = guest_resources
	if DatabaseManager.current_account != null:
		inventory = DatabaseManager.current_account.item_dict
	if player.survival.eat_meat(inventory):
		AudioManager.play("eat")
		if DatabaseManager.current_account != null:
			DatabaseManager.current_account.food_eaten += 1
		_show_status("Ate meat (+20 hunger)")
		_update_inventory()
	else:
		_show_status("Hunger is already full" if player.survival.hunger == 100 else "No meat to eat")


func _build_menu(account: Game_Data.User_Account) -> void:
	var popup: PopupMenu = menu_button.get_popup()
	popup.clear()
	popup.add_theme_font_size_override("font_size", 12)
	popup.id_pressed.connect(_on_menu_item_pressed)

	# The first row identifies the session and is not selectable.
	if account != null:
		popup.add_item("Signed in as " + account.username, MenuItem.ACCOUNT)
	else:
		popup.add_item("Admin mode (not saved)", MenuItem.ACCOUNT)
	popup.set_item_disabled(popup.get_item_index(MenuItem.ACCOUNT), true)
	popup.add_separator()

	if account != null:
		popup.add_item("Save", MenuItem.SAVE)
		popup.add_item("Save and Exit to Menu", MenuItem.SAVE_AND_EXIT)
	else:
		popup.add_item("+10 Wood (test)", MenuItem.ADD_TEST_WOOD)
		popup.add_item("Exit to Menu", MenuItem.SAVE_AND_EXIT)


func _on_menu_item_pressed(id: int) -> void:
	match id:
		MenuItem.SAVE:
			_on_save_pressed()
		MenuItem.SAVE_AND_EXIT:
			_on_save_and_exit_pressed()
		MenuItem.ADD_TEST_WOOD:
			_on_add_wood_pressed()


# Shows a short message above the inventory, then hides it.
func _show_status(message: String) -> void:
	status_label.text = message
	status_label.show()
	status_timer.start()


func _on_add_wood_pressed() -> void:
	if run_over:
		return
	if DatabaseManager.current_account == null:
		guest_resources["wood"] += 10
	else:
		DatabaseManager.current_account.item_dict["wood"] += 10

	_update_inventory()


func _on_resource_collected(resource_type: String, amount: int) -> void:
	if run_over:
		return
	if resource_type not in ["wood", "stone", "fiber", "meat"]:
		push_error("Unknown harvested resource: " + resource_type)
		return

	# Guest inventory is temporary; signed-in players also record lifetime totals.
	if DatabaseManager.current_account == null:
		guest_resources[resource_type] += amount
	else:
		DatabaseManager.current_account.item_dict[resource_type] += amount
		DatabaseManager.current_account.items_gathered += amount
	if amount > 0 and resource_type != "meat":
		AudioManager.play(resource_type)
	if resource_type == "meat":
		if mobile_controls.mobile_enabled:
			_show_status("+%d meat (select and tap Eat)" % amount)
		else:
			_show_status("+%d meat (select and press E to eat)" % amount)

	_update_inventory()


func _toggle_crafting() -> void:
	crafting_panel.visible = not crafting_panel.visible
	# Disable touch movement while the recipe list covers the controls.
	mobile_controls.set_controls_enabled(not crafting_panel.visible and not run_over)
	crafting_toggle.text = "Close crafting" if crafting_panel.visible else "Crafting"
	if crafting_panel.visible:
		_update_inventory()


func _on_craft_pressed(item_name: String) -> void:
	if run_over:
		return
	var inventory: Dictionary = guest_resources
	if DatabaseManager.current_account != null:
		inventory = DatabaseManager.current_account.item_dict

	# Count a crafted item only after its recipe succeeds.
	if not crafting.craft(item_name, inventory):
		AudioManager.play("error")
		_show_status("Not enough resources to craft " + item_name)
		return

	if DatabaseManager.current_account != null:
		DatabaseManager.current_account.items_crafted += 1
	AudioManager.play("craft")
	_show_status("Crafted 1 " + item_name)
	_update_inventory()


# Copy the live player position into the account before writing the save.
func _on_save_pressed() -> void:
	if run_over:
		return
	var account = DatabaseManager.current_account

	if account == null:
		_show_status("Admin progress is not saved")
		return

	account.position = Vector2i(
		roundi(player.position.x),
		roundi(player.position.y)
	)

	if DatabaseManager.save_current_account():
		_show_status("Progress saved")
	else:
		_show_status(DatabaseManager.last_error)


# Save before leaving the world, keeping the current account signed in.
func _on_save_and_exit_pressed() -> void:
	if run_over:
		return
	var account = DatabaseManager.current_account

	if account == null:
		# Guest testing has no signed-in account; return to the entrance.
		get_tree().change_scene_to_file("res://Scenes/World/enter_screen.tscn")
		return

	account.position = Vector2i(
		roundi(player.position.x),
		roundi(player.position.y)
	)

	if not DatabaseManager.save_current_account():
		_show_status(DatabaseManager.last_error)
		return

	get_tree().change_scene_to_file("res://Scenes/Menus/MainMenu.tscn")


# Refresh the hotbar and recipe labels from the same inventory.
func _update_inventory() -> void:
	var resources := guest_resources

	if DatabaseManager.current_account != null:
		resources = DatabaseManager.current_account.item_dict

	survival_hud.hotbar.update_inventory(resources)

	for item in crafting.recipe_book:
		var button := crafting_buttons.get_node(item.name.capitalize()) as Button
		var costs: PackedStringArray = []
		for ingredient in item.recipe:
			costs.append("%d %s" % [item.recipe[ingredient], ingredient])
		button.text = "%s (%d owned)\n%s" % [item.name.capitalize(), resources.get(item.name, 0), ", ".join(costs)]


# Move the status message above the expanded inventory.
func _on_inventory_toggled(expanded: bool) -> void:
	status_label.offset_top = -126.0 if expanded else -54.0
	status_label.offset_bottom = -114.0 if expanded else -42.0


func _on_hotbar_selection_changed(_index: int) -> void:
	player.equipped_item = survival_hud.hotbar.get_selected_item()


func _on_damage_taken(amount: int) -> void:
	if not run_over and amount > 0:
		AudioManager.play("hurt")
		if DatabaseManager.current_account != null:
			DatabaseManager.current_account.damage_taken += amount


func _on_enemy_damaged(amount: int, killed: bool) -> void:
	if run_over or amount <= 0:
		return
	AudioManager.play("kill" if killed else "hit")
	if DatabaseManager.current_account == null:
		return
	DatabaseManager.current_account.damage_dealt += amount
	if killed:
		DatabaseManager.current_account.enemies_killed += 1


func _on_survival_changed() -> void:
	if player.survival.health == 0 and not run_over:
		_end_run()


# Moving a stack can change the equipped item without changing the selected slot.
func _on_inventory_layout_changed() -> void:
	_on_hotbar_selection_changed(survival_hud.hotbar.selected_slot)
	if DatabaseManager.current_account != null:
		DatabaseManager.current_account.inventory_layout = survival_hud.hotbar.get_layout()


# Stop gameplay and record the death before allowing another run.
func _end_run() -> void:
	if run_over:
		return
	run_over = true
	mobile_controls.set_controls_enabled(false)
	player.velocity = Vector2.ZERO
	player.set_physics_process(false)
	player.set_process(false)
	player.set_process_unhandled_input(false)
	player.survival.health = 0
	menu_button.get_popup().hide()
	menu_button.disabled = true
	crafting_panel.hide()
	crafting_toggle.disabled = true
	survival_hud.hotbar.set_process_unhandled_key_input(false)
	status_label.hide()

	var account = DatabaseManager.current_account
	# Do not replay the death sound when loading an ended run.
	if account == null or not account.run_ended:
		AudioManager.play("death")
	if account != null:
		account.end_run()
	else:
		guest_deaths += 1
		for item in guest_resources:
			guest_resources[item] = 0
	_update_inventory()
	if account != null:
		account.inventory_layout.clear()
	death_screen.show()
	_save_ended_run()


# Keep the death screen open if the database write fails.
func _save_ended_run() -> bool:
	var account = DatabaseManager.current_account
	if account != null:
		if not DatabaseManager.save_current_account():
			death_message.text = "Could not save the death. Try either button to retry."
			return false
		death_message.text = "Your items are lost. Deaths: %d\nYour world and account are retained." % account.death_count
	else:
		death_message.text = "Your items are lost. Start a new testing run."
	return true


# Start a fresh run in the same world, retaining its lifetime statistics.
func _on_new_run_pressed() -> void:
	if not run_over or not _save_ended_run():
		return
	var account = DatabaseManager.current_account
	if account != null:
		var previous_hunger: int = account.survival.hunger
		account.start_run()
		if not DatabaseManager.save_current_account():
			# Keep the death screen active if saving the new run fails.
			account.run_ended = true
			account.survival.health = 0
			account.survival.hunger = previous_hunger
			death_message.text = "Could not save the new run. Please retry."
			return
	new_run_button.disabled = true
	death_menu_button.disabled = true
	menu_button.disabled = true
	get_tree().reload_current_scene()


func _on_death_menu_pressed() -> void:
	if not run_over or not _save_ended_run():
		return
	if DatabaseManager.current_account != null:
		get_tree().change_scene_to_file("res://Scenes/Menus/MainMenu.tscn")
	else:
		get_tree().change_scene_to_file("res://Scenes/World/enter_screen.tscn")
