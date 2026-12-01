extends Control

signal interact_requested
signal eat_requested

const MobileMode = preload("res://Scripts/Mobile/mobile_mode.gd")
const STICK_RADIUS: float = 40.0
const DEAD_ZONE: float = 0.16
# Touch indexes are nonnegative; reserve negative IDs for mouse and idle states.
const NO_POINTER: int = -2
const MOUSE_POINTER: int = -1

@export var player_path: NodePath
@export var keyboard_hint_path: NodePath
@export var show_actions: bool = true

@onready var player = get_node(player_path)
@onready var joystick_zone: Control = $JoystickZone
@onready var interact_zone: Control = $InteractZone
@onready var eat_zone: Control = $EatZone

var mobile_enabled: bool = false
var controls_enabled: bool = true
var pointer_id: int = NO_POINTER
var stick_offset: Vector2 = Vector2.ZERO
var using_mouse_preview: bool = false


func _ready() -> void:
	mobile_enabled = MobileMode.is_enabled()
	using_mouse_preview = mobile_enabled and not OS.has_feature("android")
	visible = mobile_enabled
	set_process_input(mobile_enabled)
	interact_zone.visible = show_actions
	eat_zone.visible = show_actions
	if mobile_enabled and not keyboard_hint_path.is_empty():
		var hint := get_node_or_null(keyboard_hint_path) as CanvasItem
		if hint != null:
			hint.hide()
	resized.connect(queue_redraw)
	queue_redraw()


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	visible = mobile_enabled and enabled
	if not enabled:
		_release_stick()


# Track the joystick finger separately so another finger can interact or eat.
# Other UI elements can still receive emulated mouse input.
func _input(event: InputEvent) -> void:
	if not mobile_enabled or not controls_enabled:
		return
	if event is InputEventScreenTouch:
		var point: Vector2 = _local_point(event.position)
		if event.pressed and not event.canceled:
			if _press_at(point, event.index):
				get_viewport().set_input_as_handled()
		elif event.index == pointer_id:
			_release_stick()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == pointer_id:
		_update_stick(_local_point(event.position))
		get_viewport().set_input_as_handled()
	# Mouse input is only for testing the mobile layout on desktop.
	elif using_mouse_preview and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _press_at(_local_point(event.position), MOUSE_POINTER):
				get_viewport().set_input_as_handled()
		elif pointer_id == MOUSE_POINTER:
			_release_stick()
			get_viewport().set_input_as_handled()
	elif using_mouse_preview and event is InputEventMouseMotion and pointer_id == MOUSE_POINTER:
		_update_stick(_local_point(event.position))
		get_viewport().set_input_as_handled()


# Convert screen input to the same coordinates used to draw the controls.
func _local_point(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * point


func _press_at(point: Vector2, id: int) -> bool:
	if joystick_zone.get_rect().has_point(point):
		if pointer_id == NO_POINTER:
			pointer_id = id
			_update_stick(point)
		return true
	if show_actions and interact_zone.get_rect().has_point(point):
		interact_requested.emit()
		return true
	if show_actions and eat_zone.get_rect().has_point(point):
		eat_requested.emit()
		return true
	return false


func _update_stick(point: Vector2) -> void:
	stick_offset = (point - joystick_zone.get_rect().get_center()).limit_length(STICK_RADIUS)
	player.mobile_move_vector = movement_for_offset(stick_offset)
	queue_redraw()


# Ignore small joystick movements and keep the movement strength at most 1.
static func movement_for_offset(offset: Vector2) -> Vector2:
	var direction := (offset / STICK_RADIUS).limit_length()
	if direction.length() < DEAD_ZONE:
		return Vector2.ZERO
	return direction


func _release_stick() -> void:
	pointer_id = NO_POINTER
	stick_offset = Vector2.ZERO
	if is_instance_valid(player):
		player.mobile_move_vector = Vector2.ZERO
	queue_redraw()


# Stop moving if the app loses focus before receiving a release event.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_release_stick()


func _draw() -> void:
	if not mobile_enabled or not controls_enabled:
		return
	var center := joystick_zone.get_rect().get_center()
	draw_circle(center, 49.0, Color(0.08, 0.12, 0.15, 0.65))
	draw_arc(center, 49.0, 0.0, TAU, 48, Color(0.75, 0.82, 0.83, 0.8), 1.5, true)
	draw_circle(center + stick_offset, 19.0, Color(0.91, 0.74, 0.44, 0.85))
	if show_actions:
		_draw_action(interact_zone.get_rect(), "INTERACT")
		_draw_action(eat_zone.get_rect(), "EAT")


func _draw_action(rect: Rect2, caption: String) -> void:
	draw_rect(rect, Color(0.15, 0.23, 0.28, 0.92))
	draw_rect(rect, Color(0.88, 0.73, 0.45, 0.9), false, 1.5)
	var font := ThemeDB.fallback_font
	var font_size: int = 12
	var text_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := rect.get_center() + Vector2(-text_width / 2.0, (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0)
	draw_string(font, baseline, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
