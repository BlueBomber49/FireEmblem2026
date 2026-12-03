extends GutTest
## ChapterStatus: the map menu's Status page shows the goal, the losses, the turn
## and each side's units, and any confirm, cancel or click closes it.

const Scene: PackedScene = preload("res://gameplay/ui/chapter_status.tscn")

var page: ChapterStatus


func before_each() -> void:
	page = Scene.instantiate()
	add_child_autofree(page)


func _info() -> ChapterStatus.Info:
	var info := ChapterStatus.Info.new()
	info.goal_lines = PackedStringArray(["Seize the gate"])
	info.lose_lines = PackedStringArray(["Your army is defeated", "Lyn falls"])
	info.turn = 4
	info.players = 3
	info.enemies = 7
	return info


func _text(node_name: String) -> String:
	return (page.get_node("%" + node_name) as Label).text


func test_starts_hidden() -> void:
	assert_false(page.visible)


func test_shows_the_goal_losses_turn_and_units() -> void:
	page.open(_info())
	assert_true(page.visible)
	assert_eq(_text("Goal"), "Seize the gate")
	assert_eq(_text("Defeat"), "Your army is defeated\nLyn falls")
	assert_eq(_text("Turn"), "Turn 4")
	assert_eq(_text("Units"), "Your units: 3    Enemies: 7", "no allies line without allies")


func test_allies_are_counted_when_there_are_any() -> void:
	var info := _info()
	info.allies = 2
	page.open(info)
	assert_string_contains(_text("Units"), "Allies: 2")


func test_cancel_closes() -> void:
	page.open(_info())
	watch_signals(page)
	var event := InputEventAction.new()
	event.action = &"cancel"
	event.pressed = true
	page._unhandled_input(event)
	assert_false(page.visible)
	assert_signal_emitted(page, "closed")


func test_info_from_a_level() -> void:
	var state := LevelState.load_file("res://resources/levels/test_level.json")
	var info := ChapterStatus.Info.from_level(state)
	assert_eq(info.goal_lines, state.objective.win_lines(state))
	assert_eq(info.turn, state.turn)
	assert_eq(info.lose_lines[0], Objective.ARMY_DEFEATED_TEXT)
