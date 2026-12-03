extends GutTest
## ObjectiveInfo: the goal lines and the progress line for each kind of win.

const UNITS := {
	"lyn": {"character": "lyn", "faction": "player", "start_cell": [0, 0]},
	"bandit": {"class": "fighter", "faction": "enemy", "start_cell": [5, 0]},
	"brigand": {"class": "fighter", "faction": "enemy", "start_cell": [6, 0]},
}


func _level(objective: Variant = null) -> LevelState:
	var d := {"map_data": {"units": UNITS}}
	if objective != null:
		d["objective"] = objective
	return LevelState.fromJson(d)


func _info(state: LevelState) -> ObjectiveInfo:
	return ObjectiveInfo.from_objective(state.objective, state)


func test_a_rout_counts_the_enemies_left() -> void:
	var state := _level()
	assert_eq(_info(state).goal_lines, PackedStringArray(["Rout the enemy"]))
	assert_eq(_info(state).progress, "Enemies left: 2")
	state.level_units["bandit"].current_hp = 0
	assert_eq(_info(state).progress, "Enemies left: 1")


func test_survive_shows_the_turn_out_of_the_total() -> void:
	var state := _level({"win": [{"type": "survive", "turns": 5}]})
	state.turn = 2
	assert_eq(_info(state).goal_lines, PackedStringArray(["Survive 5 turns"]))
	assert_eq(_info(state).progress, "Turn 2/5")


func test_survive_never_shows_past_the_last_turn() -> void:
	var state := _level({"win": [{"type": "survive", "turns": 5}]})
	state.turn = 6
	assert_eq(_info(state).progress, "Turn 5/5")


func test_seize_shows_the_turn() -> void:
	var state := _level({"win": [{"type": "seize", "cells": [[2, 3]], "name": "the gate"}]})
	state.turn = 3
	assert_eq(_info(state).goal_lines, PackedStringArray(["Seize the gate"]))
	assert_eq(_info(state).progress, "Turn 3")


func test_two_win_conditions_give_two_goal_lines() -> void:
	var state := _level({"win": [
		{"type": "seize", "cells": [[2, 3]], "name": "the gate"},
		{"type": "faction_defeated", "faction": "enemy"},
	]})
	assert_eq(_info(state).goal_lines, PackedStringArray(["Seize the gate", "Rout the enemy"]))
	assert_eq(_info(state).progress, "Turn 1", "the first win condition decides")


func test_no_win_conditions_still_shows_the_turn() -> void:
	var state := _level({"win": []})
	assert_true(_info(state).goal_lines.is_empty())
	assert_eq(_info(state).progress, "Turn 1")
