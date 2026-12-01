extends "res://tests/test_case.gd"

const CraftingScript = preload("res://Scripts/crafting.gd")


func test_all_recipes_consume_ingredients_and_add_output() -> void:
	var crafting := CraftingScript.new()
	check_eq(crafting.recipe_book.size(), 6, "six recipes")
	for item in crafting.recipe_book:
		var inventory: Dictionary = item.recipe.duplicate()
		check(crafting.can_craft(item.name, inventory), "can craft " + item.name)
		check(crafting.craft(item.name, inventory), "craft " + item.name)
		for ingredient in item.recipe:
			check_eq(inventory[ingredient], 0, "spent " + ingredient)
		check_eq(inventory[item.name], 1, "received " + item.name)


func test_failed_craft_does_not_change_inventory() -> void:
	var crafting := CraftingScript.new()
	var inventory = {"wood": 20, "stone": 0, "fiber": 20}
	var before: Dictionary = inventory.duplicate()
	check(not crafting.craft("knife", inventory), "missing stone")
	check_eq(inventory, before, "no items spent on failure")
	check(not crafting.craft("unknown", inventory), "unknown recipe rejected")
	check_eq(inventory, before, "unknown recipe leaves inventory alone")


func test_crafting_bow_uses_crafted_string() -> void:
	var crafting := CraftingScript.new()
	var inventory = {"wood": 5, "fiber": 6}
	check(not crafting.can_craft("bow", inventory), "bow requires string")
	check(crafting.craft("string", inventory), "first string")
	check(crafting.craft("string", inventory), "second string")
	check(crafting.craft("bow", inventory), "bow crafted")
	check_eq(inventory["string"], 0, "string spent")
	check_eq(inventory["wood"], 0, "wood spent")
	check_eq(inventory["fiber"], 0, "fiber spent")
	check_eq(inventory["bow"], 1, "received bow")
