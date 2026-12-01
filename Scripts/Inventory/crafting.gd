class_name Crafting
extends RefCounted

class CraftableItem:
	var name: String
	var recipe: Dictionary[String, int]

	func _init(name_: String, recipe_: Dictionary[String, int]):
		name = name_
		recipe = recipe_


# Keep recipe costs here so the crafting UI and validation use the same values.
var recipe_book: Array[CraftableItem] = [
	CraftableItem.new("knife", {
		"wood": 5,
		"stone": 8,
		"fiber": 3
	}),
	CraftableItem.new("axe", {
		"wood": 10,
		"stone": 12,
		"fiber": 5
	}),
	CraftableItem.new("string", {
		"fiber": 6
	}),
	CraftableItem.new("bow", {
		"string": 4,
		"wood": 12
	}),
	CraftableItem.new("pickaxe", {
		"wood": 10,
		"stone": 12,
		"fiber": 4
	}),
	CraftableItem.new("hoe", {
		"wood": 12,
		"stone": 10,
		"fiber": 5
	})
]


func get_recipe(item_name: String) -> CraftableItem:
	for item in recipe_book:
		if item.name == item_name:
			return item
	return null


# Check every ingredient before changing the inventory.
func can_craft(item_name: String, inventory: Dictionary) -> bool:
	var item := get_recipe(item_name)
	if item == null:
		return false

	for ingredient in item.recipe:
		if int(inventory.get(ingredient, 0)) < item.recipe[ingredient]:
			return false
	return true


# Consume the ingredients and add one crafted item only if the recipe is affordable.
func craft(item_name: String, inventory: Dictionary) -> bool:
	var item := get_recipe(item_name)
	if item == null or not can_craft(item_name, inventory):
		return false

	for ingredient in item.recipe:
		inventory[ingredient] = int(inventory.get(ingredient, 0)) - item.recipe[ingredient]
	inventory[item.name] = int(inventory.get(item.name, 0)) + 1
	return true


func craftable(inventory: Dictionary) -> Array[String]:
	var craftable_items: Array[String] = []
	for item in recipe_book:
		if can_craft(item.name, inventory):
			craftable_items.append(item.name)
	return craftable_items
