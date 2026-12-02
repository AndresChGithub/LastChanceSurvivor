extends HBoxContainer

signal selection_changed(index: int)
signal inventory_toggled(expanded: bool)
signal layout_changed

const MobileMode = preload("res://Scripts/Mobile/mobile_mode.gd")
const SLOT_COUNT: int = 6
const INVENTORY_SLOT_COUNT: int = 18
# Known item types; this order is only used when adding multiple new stacks.
const ITEM_ORDER = ["wood", "stone", "fiber", "knife", "axe", "string", "bow", "pickaxe", "hoe", "meat"]
const ITEM_ICONS = {
	"wood": preload("res://Assets/Sprites/tree_.png"),
	"stone": preload("res://Assets/Sprites/boulder.png"),
	"fiber": preload("res://Assets/Sprites/plant.png"),
	"knife": preload("res://Assets/Sprites/knife.png"),
	"axe": preload("res://Assets/Sprites/axe.png"),
	"string": preload("res://Assets/Sprites/string.png"),
	"bow": preload("res://Assets/Sprites/bow.png"),
	"pickaxe": preload("res://Assets/Sprites/pickaxe.png"),
	"hoe": preload("res://Assets/Sprites/hoe.png"),
	"meat": preload("res://Assets/Sprites/meat.png")
}

# The first six slots are selectable; the other twelve are storage.
# Slot positions and item quantities are kept separately.
var slots: Array[String] = ["", "", "", "", "", ""]
var selected_slot: int = 0
var buttons: Array[Button] = []
var inventory_buttons: Array[Button] = []
var item_counts: Dictionary = {}
var inventory_slots: Array[String] = []
@onready var inventory_rows: VBoxContainer = $"../InventoryRows"
@onready var inventory_toggle: Button = $"../InventoryToggle"


func _ready() -> void:
	# Slot indices run from the hotbar to the bottom and then top storage row.
	for i in range(SLOT_COUNT):
		var button := get_child(i) as Button
		buttons.append(button)
		button.pressed.connect(select_hotbar_slot.bind(i))
		_connect_drag(button, i)
	for i in range(SLOT_COUNT, INVENTORY_SLOT_COUNT):
		var row_name := "BottomRow" if i < 12 else "TopRow"
		var button := inventory_rows.get_node("%s/Slot%d" % [row_name, i + 1]) as Button
		inventory_buttons.append(button)
		inventory_slots.append("")
		_connect_drag(button, i)
	inventory_toggle.pressed.connect(toggle_inventory)
	_refresh_slots()


func update_inventory(items: Dictionary) -> void:
	item_counts = items.duplicate()
	# Keep existing stacks where the player placed them. Remove spent stacks.
	for i in range(INVENTORY_SLOT_COUNT):
		var item := get_slot_item(i)
		if item_counts.get(item, 0) <= 0:
			_write_slot(i, "")

	# New stacks go into the first empty slot, regardless of item type.
	for item in ITEM_ORDER:
		if item_counts.get(item, 0) <= 0 or get_layout().has(item):
			continue
		for j in range(INVENTORY_SLOT_COUNT):
			if get_slot_item(j).is_empty():
				_write_slot(j, item)
				break
	_refresh_slots()
	layout_changed.emit()


func get_slot_item(index: int) -> String:
	if index < 0 or index >= INVENTORY_SLOT_COUNT:
		return ""
	if index < SLOT_COUNT:
		return slots[index]
	return inventory_slots[index - SLOT_COUNT]


func _write_slot(index: int, item: String) -> void:
	if index < SLOT_COUNT:
		slots[index] = item
	else:
		inventory_slots[index - SLOT_COUNT] = item


func get_layout() -> Array[String]:
	var layout: Array[String] = []
	layout.append_array(slots)
	layout.append_array(inventory_slots)
	return layout


func restore_layout(layout: Array) -> void:
	# Ignore invalid or duplicated entries from older or damaged saves.
	var seen: Array[String] = []
	for i in range(INVENTORY_SLOT_COUNT):
		var item := str(layout[i]) if i < layout.size() else ""
		if not item in ITEM_ORDER or item in seen:
			item = ""
		else:
			seen.append(item)
		_write_slot(i, item)
	# update_inventory() reconciles these positions with actual quantities.


# Swap whole stacks without changing their quantities.
func move_item(from_index: int, to_index: int) -> bool:
	if from_index < 0 or from_index >= INVENTORY_SLOT_COUNT:
		return false
	if to_index < 0 or to_index >= INVENTORY_SLOT_COUNT:
		return false
	var item := get_slot_item(from_index)
	if item.is_empty() or item_counts.get(item, 0) <= 0:
		return false
	if from_index == to_index:
		return true
	var other := get_slot_item(to_index)
	_write_slot(from_index, other)
	_write_slot(to_index, item)
	_refresh_slots()
	layout_changed.emit()
	return true


func _connect_drag(button: Button, index: int) -> void:
	# Bind the slot index so every button can use the same drag handlers.
	button.set_drag_forwarding(
		_start_drag.bind(index),
		_can_drop.bind(index),
		_drop_item.bind(index)
	)


func _start_drag(_at_position: Vector2, index: int) -> Variant:
	var item := get_slot_item(index)
	if item.is_empty() or item_counts.get(item, 0) <= 0:
		return null

	# Godot displays this temporary panel while the item is being dragged.
	var preview := Panel.new()
	preview.custom_minimum_size = Vector2(32, 32)
	preview.size = Vector2(32, 32)
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = ITEM_ICONS.get(item)
	icon.position = Vector2(5, 5)
	icon.size = Vector2(22, 22)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(icon)
	if icon.texture == null:
		var label := Label.new()
		label.text = "Pick" if item == "pickaxe" else item.capitalize()
		label.add_theme_font_size_override("font_size", 8)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.position = Vector2(3, 9)
		preview.add_child(label)
	var source := buttons[index] if index < SLOT_COUNT else inventory_buttons[index - SLOT_COUNT]
	source.set_drag_preview(preview)
	return {"hotbar": self, "slot": index, "item": item}


func _can_drop(_at_position: Vector2, data: Variant, index: int) -> bool:
	# Only accept items from this inventory that still exist in their source slot.
	if not data is Dictionary or data.get("hotbar") != self:
		return false
	if not data.get("slot") is int:
		return false
	var source: int = data["slot"]
	if source < 0 or source >= INVENTORY_SLOT_COUNT:
		return false
	if index < 0 or index >= INVENTORY_SLOT_COUNT:
		return false
	var item := get_slot_item(source)
	return not item.is_empty() and item == data.get("item") and item_counts.get(item, 0) > 0


func _drop_item(at_position: Vector2, data: Variant, index: int) -> void:
	if _can_drop(at_position, data, index):
		move_item(data["slot"], index)


func toggle_inventory() -> void:
	inventory_rows.visible = not inventory_rows.visible
	inventory_toggle.text = "Bag -" if inventory_rows.visible else "Bag +"
	inventory_toggle.tooltip_text = "Close inventory (7)" if inventory_rows.visible else "Open inventory (7)"
	inventory_toggled.emit(inventory_rows.visible)


func select_hotbar_slot(index: int) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	var previous := selected_slot
	selected_slot = index
	_refresh_slots()
	if previous != selected_slot:
		selection_changed.emit(selected_slot)


func set_slot_item(index: int, item_name: String) -> void:
	# Move an owned stack into a hotbar slot instead of creating a new item.
	if index < 0 or index >= SLOT_COUNT or item_name.is_empty():
		return
	var source := get_layout().find(item_name)
	move_item(source, index)


func get_selected_item() -> String:
	return slots[selected_slot]


func _refresh_slots() -> void:
	for i in range(buttons.size()):
		buttons[i].set_pressed_no_signal(i == selected_slot)
		_draw_slot(buttons[i], slots[i], i)
	for i in range(inventory_buttons.size()):
		_draw_slot(inventory_buttons[i], inventory_slots[i], -1)


func _draw_slot(button: Button, item_name: String, index: int) -> void:
	# Create display controls once and reuse them when the inventory changes.
	# Ignore mouse input on the controls so the slot button receives it.
	if not button.has_node("ItemIcon"):
		var icon := TextureRect.new()
		icon.name = "ItemIcon"
		icon.position = Vector2(5, 5)
		icon.size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
		_make_label(button, "ItemName", Vector2(1, 9), Vector2(30, 13), 8, HORIZONTAL_ALIGNMENT_CENTER)
		_make_label(button, "SlotNumber", Vector2(2, 0), Vector2(12, 12), 8, HORIZONTAL_ALIGNMENT_LEFT)
		_make_label(button, "Quantity", Vector2(1, 19), Vector2(28, 12), 9, HORIZONTAL_ALIGNMENT_RIGHT)
	button.text = ""
	var icon := button.get_node("ItemIcon") as TextureRect
	var name_label := button.get_node("ItemName") as Label
	var number_label := button.get_node("SlotNumber") as Label
	var quantity_label := button.get_node("Quantity") as Label
	var count: int = item_counts.get(item_name, 0)
	icon.texture = ITEM_ICONS.get(item_name)
	name_label.text = item_name.capitalize() if icon.texture == null else ""
	number_label.text = str(index + 1) if index >= 0 else ""
	quantity_label.text = str(count) if count > 0 else ""
	button.tooltip_text = "Empty" if item_name == "" else "%s: %d" % [item_name.capitalize(), count]
	if item_name == "meat":
		button.tooltip_text += " (select and tap Eat)" if MobileMode.is_enabled() else " (select and press E to eat)"


func _make_label(button: Button, node_name: String, pos: Vector2, label_size: Vector2, font_size: int, alignment: HorizontalAlignment) -> void:
	var label := Label.new()
	label.name = node_name
	label.position = pos
	label.size = label_size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_child(label)


# Handle shortcuts that were not consumed by another UI control.
func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	var key: int = event.physical_keycode
	if key == 0:
		key = event.keycode
	if key == KEY_7 or key == KEY_KP_7:
		toggle_inventory()
		get_viewport().set_input_as_handled()
	elif key >= KEY_1 and key <= KEY_6:
		select_hotbar_slot(key - KEY_1)
		get_viewport().set_input_as_handled()
	elif key >= KEY_KP_1 and key <= KEY_KP_6:
		select_hotbar_slot(key - KEY_KP_1)
		get_viewport().set_input_as_handled()
