class_name ObjectiveInfo
extends RefCounted
## What the objective panel shows: the level's goal lines and one line of live
## progress. Built from the mechanics' Objective (from_objective); the UI only
## reads it, like UnitInfo and TerrainInfo.

## One line per win condition, e.g. "Seize the gate".
var goal_lines := PackedStringArray()
## How it's going, from the first win condition: "Enemies left: 5" for a rout,
## "Turn 3/5" for survive, otherwise "Turn 3".
var progress := ""


static func from_objective(objective: Objective, state: LevelState) -> ObjectiveInfo:
	var info := ObjectiveInfo.new()
	info.goal_lines = objective.win_lines(state)
	var first: Objective.Condition = objective.win[0] if not objective.win.is_empty() else null
	if first is Objective.FactionDefeated:
		var faction := (first as Objective.FactionDefeated).faction
		var label := "Enemies left" if faction == UnitReference.Faction.ENEMY else "Left"
		info.progress = "%s: %d" % [label, living(state, faction)]
	elif first is Objective.Survive:
		var turns := (first as Objective.Survive).turns
		info.progress = "Turn %d/%d" % [mini(state.turn, turns), turns]
	else:
		info.progress = "Turn %d" % state.turn
	return info


## How many units of `faction` are still alive.
static func living(state: LevelState, faction: UnitReference.Faction) -> int:
	var count := 0
	for value: Variant in state.level_units.values():
		var unit := value as LevelUnitState
		if unit != null and unit.unit_ref.faction == faction and unit.is_alive():
			count += 1
	return count
