extends HBoxContainer

signal selection_changed(index: int)

const SLOT_COUNT: int = 6

# Slots are reserved for future equipment and item-use logic.
var slots: Array[String] = ["", "", "", "", "", ""]
var selected_slot: int = 0
var buttons: Array[Button] = []


func _ready() -> void:
	for i in range(SLOT_COUNT):
		var button := get_child(i) as Button
		buttons.append(button)
		button.pressed.connect(select_hotbar_slot.bind(i))
	_refresh_slots()


func select_hotbar_slot(index: int) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	var previous := selected_slot
	selected_slot = index
	_refresh_slots()
	if previous != selected_slot:
		selection_changed.emit(selected_slot)


func set_slot_item(index: int, item_name: String) -> void:
	if index < 0 or index >= SLOT_COUNT:
		return
	slots[index] = item_name
	_refresh_slots()


func get_selected_item() -> String:
	return slots[selected_slot]


func _refresh_slots() -> void:
	for i in range(buttons.size()):
		var button := buttons[i]
		button.set_pressed_no_signal(i == selected_slot)
		button.text = str(i + 1)
		if slots[i] != "":
			button.text += "\n" + slots[i].capitalize()
		button.tooltip_text = "Slot %d: %s" % [i + 1, "Empty" if slots[i] == "" else slots[i].capitalize()]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	if not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	var key: int = event.physical_keycode
	if key == 0:
		key = event.keycode
	if key >= KEY_1 and key <= KEY_6:
		select_hotbar_slot(key - KEY_1)
		get_viewport().set_input_as_handled()
	elif key >= KEY_KP_1 and key <= KEY_KP_6:
		select_hotbar_slot(key - KEY_KP_1)
		get_viewport().set_input_as_handled()
