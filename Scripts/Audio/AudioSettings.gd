extends Control

@onready var volume_slider: HSlider = $Center/Panel/Margin/Content/Volume
@onready var volume_label: Label = $Center/Panel/Margin/Content/VolumeLabel
@onready var mute_button: CheckButton = $Center/Panel/Margin/Content/Mute


# Load saved settings without triggering the change callbacks.
func _ready() -> void:
	volume_slider.set_value_no_signal(AudioManager.volume * 100.0)
	mute_button.set_pressed_no_signal(AudioManager.muted)
	_update_label(volume_slider.value)


func _on_volume_changed(value: float) -> void:
	# Convert the displayed percentage to a value between 0 and 1.
	AudioManager.set_volume(value / 100.0)
	_update_label(value)


func _update_label(value: float) -> void:
	volume_label.text = "Sound effects: %d%%" % roundi(value)


func _on_mute_toggled(value: bool) -> void:
	AudioManager.set_muted(value)


func _on_preview_pressed() -> void:
	AudioManager.play("craft")


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/Menus/MainMenu.tscn")
