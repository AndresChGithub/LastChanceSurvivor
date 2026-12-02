extends "res://tests/test_case.gd"

const Stats = preload("res://Scripts/Gameplay/survival_stats.gd")
const HUD_SCENE = preload("res://Scenes/HUD/SurvivalHUD.tscn")

var tree: SceneTree
var hud: Control


func after_each() -> void:
	if is_instance_valid(hud):
		hud.free()


func test_survival_starts_full_and_is_independent() -> void:
	var first := Stats.new()
	var second := Stats.new()
	check_eq(first.health, 100, "health starts full")
	check_eq(first.hunger, 100, "hunger starts full")
	first.take_damage(25)
	first.reduce_hunger(10)
	check_eq(first.health, 75, "damage reduces health")
	check_eq(first.hunger, 90, "hunger reduction")
	check_eq(second.health, 100, "separate health state")
	check_eq(second.hunger, 100, "separate hunger state")


func test_survival_clamps_values() -> void:
	var stats := Stats.new()
	stats.take_damage(200)
	stats.reduce_hunger(200)
	check_eq(stats.health, 0, "health cannot go below zero")
	check_eq(stats.hunger, 0, "hunger cannot go below zero")
	stats.heal(200)
	stats.restore_hunger(200)
	check_eq(stats.health, 100, "health cannot exceed maximum")
	check_eq(stats.hunger, 100, "hunger cannot exceed maximum")
	stats.take_damage(-10)
	stats.reduce_hunger(-10)
	check_eq(stats.health, 100, "negative damage ignored")
	check_eq(stats.hunger, 100, "negative reduction ignored")
	stats.health = 20
	stats.hunger = 30
	stats.heal(-5)
	stats.restore_hunger(-5)
	check_eq(stats.health, 20, "negative healing ignored")
	check_eq(stats.hunger, 30, "negative restoration ignored")


func test_hud_updates_when_stats_change() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var stats := Stats.new()
	stats.health = 80
	hud.bind_stats(stats)
	check_eq(hud.health_bar.value, 80.0, "HUD uses existing health")
	stats.take_damage(15)
	stats.reduce_hunger(12)
	check_eq(hud.health_bar.value, 65.0, "health bar updates")
	check_eq(hud.hunger_bar.value, 88.0, "hunger bar updates")
	check_eq(hud.health_label.text, "Health: 65 / 100", "health label updates")
	check_eq(hud.hunger_label.text, "Hunger: 88 / 100", "hunger label updates")


func test_hotbar_selection_and_empty_slots() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var hotbar = hud.get_node("Hotbar")
	check_eq(hotbar.slots.size(), 6, "six slots")
	check_eq(hotbar.selected_slot, 0, "slot one selected initially")
	check_eq(hotbar.get_selected_item(), "", "slots start empty")
	hotbar.select_hotbar_slot(3)
	check_eq(hotbar.selected_slot, 3, "select fourth slot")
	check(hotbar.buttons[3].button_pressed, "selected slot highlighted")
	check(not hotbar.buttons[0].button_pressed, "previous slot cleared")
	hotbar.select_hotbar_slot(6)
	hotbar.select_hotbar_slot(-1)
	check_eq(hotbar.selected_slot, 3, "invalid slots ignored")
	hotbar.update_inventory({"knife": 1})
	hotbar.set_slot_item(3, "knife")
	check_eq(hotbar.get_selected_item(), "knife", "future equipment slot API")
	hotbar.update_inventory({"knife": 0})
	check_eq(hotbar.get_selected_item(), "", "slot cleared")


func test_inventory_stacks_and_expansion() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var hotbar = hud.get_node("Hotbar")
	var items = {"wood": 12, "stone": 5, "fiber": 3, "bow": 2}
	hotbar.update_inventory(items)
	check_eq(hotbar.slots[0], "wood", "wood in first slot")
	check_eq(hotbar.slots[1], "stone", "stone in second slot")
	check_eq(hotbar.slots[2], "fiber", "fiber in third slot")
	check_eq(hotbar.slots[3], "bow", "bow in first available slot")
	check_eq(hotbar.buttons[0].get_node("Quantity").text, "12", "wood count shown")
	check_eq(hotbar.inventory_buttons.size(), 12, "twelve extra slots")
	check(not hotbar.inventory_rows.visible, "inventory starts closed")
	hotbar.toggle_inventory()
	check(hotbar.inventory_rows.visible, "inventory opens")
	hotbar.toggle_inventory()
	check(not hotbar.inventory_rows.visible, "inventory closes")
	items["wood"] = 0
	hotbar.update_inventory(items)
	check_eq(hotbar.slots[0], "", "empty resource slot cleared")
	check_eq(hotbar.buttons[0].get_node("Quantity").text, "", "empty count cleared")
	check_eq(items["stone"], 5, "display does not mutate inventory")


func test_inventory_moves_swaps_and_preserves_quantities() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var hotbar = hud.get_node("Hotbar")
	var items = {"wood": 10, "stone": 5, "knife": 1}
	hotbar.update_inventory(items)
	check(hotbar.move_item(0, 17), "move wood into top row")
	check_eq(hotbar.get_slot_item(0), "", "old slot empty")
	check_eq(hotbar.get_slot_item(17), "wood", "new slot holds wood")
	check(hotbar.move_item(17, 1), "swap with stone")
	check_eq(hotbar.get_slot_item(1), "wood", "wood swapped")
	check_eq(hotbar.get_slot_item(17), "stone", "stone swapped")
	check_eq(hotbar.inventory_buttons[11].get_node("Quantity").text, "5", "stack count follows item")
	check(not hotbar.move_item(0, 2), "cannot move empty slot")
	check(not hotbar.move_item(1, 18), "cannot move out of bounds")
	items["wood"] = 12
	items["axe"] = 1
	hotbar.update_inventory(items)
	check_eq(hotbar.get_slot_item(1), "wood", "harvesting preserves placement")
	check_eq(hotbar.get_slot_item(17), "stone", "crafting preserves placement")
	check_eq(hotbar.buttons[1].get_node("Quantity").text, "12", "count refreshed")
	check_eq(items["stone"], 5, "move does not alter inventory")
	items["wood"] = 0
	hotbar.update_inventory(items)
	check_eq(hotbar.get_slot_item(1), "", "spent stack disappears")


func test_drag_payload_and_restore_layout() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var hotbar = hud.get_node("Hotbar")
	hotbar.restore_layout(["knife", "knife", "unknown", "wood"])
	hotbar.update_inventory({"knife": 2, "wood": 4, "fiber": 1})
	check_eq(hotbar.get_slot_item(0), "knife", "restored knife")
	check_eq(hotbar.get_slot_item(1), "fiber", "duplicate ignored; new stack fills gap")
	check_eq(hotbar.get_slot_item(3), "wood", "restored wood")
	var data = {"hotbar": hotbar, "slot": 0, "item": "knife"}
	check(hotbar._can_drop(Vector2.ZERO, data, 6), "valid drag")
	check(not hotbar._can_drop(Vector2.ZERO, {"slot": 0}, 6), "foreign drag rejected")
	hotbar._drop_item(Vector2.ZERO, data, 6)
	check_eq(hotbar.get_slot_item(6), "knife", "drop moved stack")
	check(not hotbar._can_drop(Vector2.ZERO, data, 7), "stale drag rejected")


func test_new_items_do_not_replace_moved_stacks() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var hotbar = hud.get_node("Hotbar")
	hotbar.update_inventory({"wood": 4})
	check(hotbar.move_item(0, 1), "move wood into second slot")
	hotbar.update_inventory({"wood": 4, "stone": 2})
	check_eq(hotbar.get_slot_item(1), "wood", "wood remains in chosen slot")
	check_eq(hotbar.get_slot_item(0), "stone", "new stack uses free slot")


func test_hunger_ticks_and_starvation() -> void:
	var stats := Stats.new()
	stats.advance_time(4.0)
	check_eq(stats.hunger, 100, "no early hunger loss")
	stats.advance_time(1.0)
	check_eq(stats.hunger, 99, "hunger falls every five seconds")
	stats.hunger = 0
	stats.advance_time(2.0)
	check_eq(stats.health, 100, "no early starvation damage")
	stats.advance_time(1.0)
	check_eq(stats.health, 95, "starvation damage")
	stats.advance_time(6.0)
	check_eq(stats.health, 85, "continued starvation")


func test_eating_meat_uses_one_item_and_clamps_hunger() -> void:
	var stats := Stats.new()
	var inventory := {"meat": 2}
	check(not stats.eat_meat(inventory), "full hunger prevents waste")
	stats.hunger = 70
	check(stats.eat_meat(inventory), "eat one meat")
	check_eq(stats.hunger, 90, "restores twenty hunger")
	check_eq(inventory["meat"], 1, "one meat consumed")
	check(stats.eat_meat(inventory), "eat second meat")
	check_eq(stats.hunger, 100, "hunger capped at one hundred")
	check_eq(inventory["meat"], 0, "last meat consumed")
	stats.hunger = 50
	check(not stats.eat_meat(inventory), "cannot eat without meat")
	stats.health = 0
	inventory["meat"] = 1
	check(not stats.eat_meat(inventory), "dead player cannot eat")


func test_regeneration_and_dead_stats() -> void:
	var stats := Stats.new()
	stats.health = 80
	stats.advance_time(5.0)
	check_eq(stats.health, 82, "well-fed regeneration")
	stats.hunger = 80
	stats.advance_time(5.0)
	check_eq(stats.health, 82, "no healing at or below eighty hunger")
	stats.health = 0
	stats.hunger = 100
	stats.advance_time(20.0)
	check_eq(stats.health, 0, "dead player does not regenerate")
	check_eq(stats.hunger, 100, "dead player does not lose hunger")
	stats.reset()
	check_eq(stats.health, 100, "new run health")
	check_eq(stats.hunger, 100, "new run hunger")


func test_meat_stack_can_be_moved_and_consumed() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var hotbar = hud.get_node("Hotbar")
	hotbar.update_inventory({"wood": 3, "meat": 2})
	check_eq(hotbar.get_slot_item(1), "meat", "food prefers free hotbar slot")
	check(hotbar.move_item(1, 17), "food can be dragged to bag")
	hotbar.update_inventory({"wood": 3, "meat": 1})
	check_eq(hotbar.get_slot_item(17), "meat", "food keeps its slot")
	hotbar.update_inventory({"wood": 3, "meat": 0})
	check_eq(hotbar.get_slot_item(17), "", "last meat clears slot")


func test_damage_event_reports_actual_loss_before_death() -> void:
	var stats := Stats.new()
	stats.health = 7
	var events: Array[int] = []
	stats.damage_taken.connect(func(amount: int): events.append(amount))
	var on_changed := func(): events.append(stats.health)
	stats.changed.connect(on_changed)
	stats.take_damage(30)
	check_eq(events, [7, 0], "actual damage emitted before lethal change")
	stats.take_damage(5)
	check_eq(events, [7, 0], "no extra damage at zero health")
	# Break the reference cycle created by the callback capturing stats.
	stats.changed.disconnect(on_changed)


func test_profile_time_ignores_dead_player() -> void:
	var account := Game_Data.User_Account.new("test", "")
	account.record_survival_time(3.5)
	account.end_run()
	account.record_survival_time(10.0)
	check_eq(account.survival_seconds, 3.5, "dead time excluded")
	account.start_run()
	account.record_survival_time(2.5)
	check_eq(account.survival_seconds, 6.0, "lifetime time accumulates")
	check_eq(account.longest_run_seconds, 3.5, "longest run retained")


func test_new_resources_fill_first_available_slot_in_acquisition_order() -> void:
	hud = HUD_SCENE.instantiate()
	tree.root.add_child(hud)
	var hotbar = hud.get_node("Hotbar")
	hotbar.update_inventory({"fiber": 1})
	check_eq(hotbar.get_slot_item(0), "fiber", "first plant uses slot one")
	hotbar.update_inventory({"fiber": 1, "stone": 1})
	check_eq(hotbar.get_slot_item(1), "stone", "second resource uses slot two")
	hotbar.update_inventory({"fiber": 2, "stone": 1, "wood": 1})
	check_eq(hotbar.get_slot_item(2), "wood", "third resource uses slot three")
	check_eq(hotbar.get_slot_item(0), "fiber", "existing stack stays put")
	hotbar.move_item(0, 17)
	hotbar.update_inventory({"fiber": 2, "stone": 1, "wood": 1, "meat": 1})
	check_eq(hotbar.get_slot_item(0), "meat", "new stack fills first gap")
	check_eq(hotbar.get_slot_item(17), "fiber", "moved stack stays put")
