extends "res://tests/test_case.gd"

const Stats = preload("res://Scripts/survival_stats.gd")
const HUD_SCENE = preload("res://Scenes/SurvivalHUD.tscn")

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
	hotbar.set_slot_item(3, "knife")
	check_eq(hotbar.get_selected_item(), "knife", "future equipment slot API")
	hotbar.set_slot_item(3, "")
	check_eq(hotbar.get_selected_item(), "", "slot cleared")
