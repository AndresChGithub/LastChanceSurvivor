extends "res://tests/test_case.gd"

const MobileControls = preload("res://Scripts/Mobile/mobile_controls.gd")


func test_joystick_dead_zone() -> void:
	check_eq(MobileControls.movement_for_offset(Vector2(2, 0)), Vector2.ZERO, "small touch movement ignored")


func test_joystick_half_strength() -> void:
	check_eq(MobileControls.movement_for_offset(Vector2(20, 0)), Vector2(0.5, 0), "half speed horizontal movement")


func test_joystick_clamps_diagonal() -> void:
	var result := MobileControls.movement_for_offset(Vector2(100, 100))
	check(is_equal_approx(result.length(), 1.0), "diagonal movement cannot exceed normal speed")
	check(is_equal_approx(result.x, result.y), "diagonal direction is retained")
