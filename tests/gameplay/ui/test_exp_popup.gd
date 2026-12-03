extends GutTest

const PopupScene: PackedScene = preload("res://gameplay/ui/exp_popup.tscn")

var popup: ExpPopup


func before_each() -> void:
	popup = PopupScene.instantiate()
	add_child_autofree(popup)
	popup.fill_time = 0.01
	popup.hold_time = 0.0


func _confirm() -> void:
	var event := InputEventAction.new()
	event.action = &"confirm"
	event.pressed = true
	popup._unhandled_input(event)


func test_starts_hidden() -> void:
	assert_false(popup.visible)


func test_play_shows_the_gain_then_hides() -> void:
	await popup.play("Lyn", 20, 33, 0, 53)
	assert_false(popup.visible)
	assert_eq(popup.get_node("%Bar").value, 53.0)
	assert_string_contains(popup.get_node("%Title").text, "EXP +33")


func test_a_plain_gain_closes_by_itself() -> void:
	popup.hold_time = 0.05
	popup.play("Lyn", 10, 20, 0, 30)  # not awaited
	await get_tree().process_frame
	assert_true(popup.visible)
	await wait_until(func() -> bool: return not popup.visible, 1.0)
	assert_false(popup.visible, "no press needed")


func test_a_plain_gain_keeps_the_theme_colour() -> void:
	var theme_color := popup.bar_color()
	await popup.play("Lyn", 10, 20, 0, 30)
	assert_eq(popup.bar_color(), theme_color)


func test_a_level_up_rolls_over_in_the_new_colour() -> void:
	await popup.play("Lyn", 80, 50, 1, 30)
	assert_eq(popup.get_node("%Bar").value, 30.0, "ends on the leftover")
	assert_eq(popup.bar_color(), ExpPopup.NEW_LEVEL_COLOR)


func test_the_next_play_starts_in_the_theme_colour_again() -> void:
	var theme_color := popup.bar_color()
	await popup.play("Lyn", 80, 50, 1, 30)
	popup.play("Lyn", 30, 10, 0, 40)  # not awaited
	assert_eq(popup.bar_color(), theme_color)
	await wait_until(func() -> bool: return not popup.visible, 1.0)


func test_the_popup_stays_up_through_a_level_up() -> void:
	popup.fill_time = 0.05
	popup.hold_time = 0.2
	popup.play("Lyn", 80, 50, 1, 30)  # not awaited
	var hid_early := false
	while popup.get_node("%Bar").value != 30.0 or popup.bar_color() != ExpPopup.NEW_LEVEL_COLOR:
		await get_tree().process_frame
		if not popup.visible:
			hid_early = true
			break
	assert_false(hid_early, "shown once, from the first fill to the leftover")
	await wait_until(func() -> bool: return not popup.visible, 1.0)


func test_at_level_twenty_the_bar_stays_empty_after_the_rollover() -> void:
	await popup.play("Lyn", 99, 4, 1, 0)
	assert_eq(popup.get_node("%Bar").value, 0.0)


func test_a_press_during_the_fill_finishes_it() -> void:
	popup.fill_time = 5.0
	popup.hold_time = 0.3
	popup.play("Lyn", 10, 20, 0, 30)  # not awaited
	await get_tree().process_frame
	_confirm()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(popup.get_node("%Bar").value, 30.0, "the fill jumps to its end")
	assert_null(popup._tween, "no fill left running")
	assert_true(popup.visible, "and the screen holds")
	await wait_until(func() -> bool: return not popup.visible, 1.0)
	assert_false(popup.visible)
