extends GutTest

const PanelScene: PackedScene = preload("res://gameplay/ui/objective_panel.tscn")

var panel: ObjectivePanel


func before_each() -> void:
	panel = PanelScene.instantiate()
	add_child_autofree(panel)


func _info(goals: Array, progress: String) -> ObjectiveInfo:
	var info := ObjectiveInfo.new()
	info.goal_lines = PackedStringArray(goals)
	info.progress = progress
	return info


func test_starts_hidden() -> void:
	assert_false(panel.visible)


func test_set_objective_fills_both_lines() -> void:
	panel.set_objective(_info(["Seize the gate"], "Turn 3"))
	assert_eq(panel.get_node("%Goal").text, "Seize the gate")
	assert_eq(panel.get_node("%Progress").text, "Turn 3")


func test_several_goals_go_one_per_line() -> void:
	panel.set_objective(_info(["Seize the gate", "Rout the enemy"], "Turn 1"))
	assert_eq(panel.get_node("%Goal").text, "Seize the gate\nRout the enemy")


func test_it_is_pinned_top_right() -> void:
	panel.set_objective(_info(["Rout the enemy"], "Enemies left: 5"))
	var screen := panel.get_viewport_rect().size
	assert_eq(panel.anchor_left, 1.0)
	assert_eq(panel.anchor_top, 0.0)
	assert_almost_eq(panel.get_global_rect().end.x, screen.x - ObjectivePanel.MARGIN, 0.5)
	assert_almost_eq(panel.get_global_rect().position.y, float(ObjectivePanel.MARGIN), 0.5)


func test_it_lets_the_mouse_through() -> void:
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE)
