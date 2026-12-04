extends GutTest

const ScreenScene: PackedScene = preload("res://gameplay/ui/level_up_screen.tscn")

var screen: LevelUpScreen


func before_each() -> void:
	screen = ScreenScene.instantiate()
	add_child_autofree(screen)
	screen.step_time = 0.01
	screen.wait_for_player = false
	screen.hold_time = 0.0


func after_each() -> void:
	await get_tree().process_frame


func _stage(gains: Dictionary) -> LevelUpInfo:
	var stage := LevelUpInfo.new()
	stage.unit_name = "Lyn"
	stage.class_name_text = "Lord"
	stage.old_level = 1
	stage.new_level = 2
	for row: Array in LevelUpInfo.ROWS:
		stage.before[row[1]] = 5
	stage.gains = gains
	return stage


func _confirm() -> void:
	var event := InputEventAction.new()
	event.action = &"confirm"
	event.pressed = true
	screen._unhandled_input(event)


func test_starts_hidden() -> void:
	assert_false(screen.visible)


func test_it_lists_every_stat() -> void:
	for row: Array in LevelUpInfo.ROWS:
		assert_true(screen._rows.has(row[1]), "row for %s" % row[1])


func test_risen_stats_end_up_raised_with_their_gain_showing() -> void:
	await screen.play(_stage({&"hp": 1, &"speed": 1}))
	assert_eq(screen.value_text(&"hp"), "6")
	assert_eq(screen.value_text(&"speed"), "6")
	assert_eq(screen.value_text(&"strength"), "5")
	assert_true(screen.shows_gain(&"hp"))
	assert_true(screen.shows_gain(&"speed"))
	assert_false(screen.shows_gain(&"strength"))
	assert_eq(screen.get_node("%Level").text, "2")
	assert_eq(screen.get_node("%ClassName").text, "Lord")
	assert_false(screen.visible, "hides at the end")


func test_stats_start_at_their_old_values() -> void:
	screen.step_time = 1.0
	screen.play(_stage({&"hp": 1}))  # not awaited
	assert_eq(screen.value_text(&"hp"), "5")
	assert_false(screen.shows_gain(&"hp"))
	assert_eq(screen.get_node("%Level").text, "1")
	screen._skip = true
	screen.wait_for_player = false
	await wait_until(func() -> bool: return not screen.visible, 2.0)


func test_no_gains_still_ticks_the_level() -> void:
	await screen.play(_stage({}))
	assert_eq(screen.get_node("%Level").text, "2")
	for row: Array in LevelUpInfo.ROWS:
		assert_false(screen.shows_gain(row[1]))


func test_a_press_mid_reveal_finishes_it_and_the_next_closes() -> void:
	screen.step_time = 5.0
	screen.wait_for_player = true
	screen.play(_stage({&"hp": 1, &"defense": 2}))  # not awaited
	await get_tree().process_frame
	_confirm()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(screen.is_revealing())
	assert_eq(screen.value_text(&"hp"), "6")
	assert_eq(screen.value_text(&"defense"), "7")
	assert_true(screen.visible, "the skip doesn't close it")
	_confirm()
	await wait_until(func() -> bool: return not screen.visible, 1.0)
	assert_false(screen.visible)


func test_the_popup_and_each_stat_up_have_a_sound() -> void:
	assert_not_null(screen.ding_stream, "each stat")
	assert_not_null(screen.fanfare_stream, "the screen popping up")
