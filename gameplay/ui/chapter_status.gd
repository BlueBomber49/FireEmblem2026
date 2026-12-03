class_name ChapterStatus
extends Control
## The map menu's Status page: the chapter's goal, what loses it, the turn, and
## how many units each side has left, in a window over the dimmed map.
##
## It only shows the ChapterStatus.Info it's given. Any of confirm, cancel, the
## status key or a click closes it; Battle decides what happens then.

signal closed


## What the page shows. Built from the level's objective and units (from_level).
class Info:
	extends RefCounted
	## One line per win condition, e.g. "Seize the gate".
	var goal_lines := PackedStringArray()
	## One line per lose condition, starting with "Your army is defeated".
	var lose_lines := PackedStringArray()
	var turn := 1
	var players := 0
	var enemies := 0
	## Green units; the line is left out when there are none.
	var allies := 0

	static func from_level(state: LevelState) -> Info:
		var info := Info.new()
		info.goal_lines = state.objective.win_lines(state)
		info.lose_lines = state.objective.lose_lines(state)
		info.turn = state.turn
		info.players = ObjectiveInfo.living(state, UnitReference.Faction.PLAYER)
		info.enemies = ObjectiveInfo.living(state, UnitReference.Faction.ENEMY)
		info.allies = ObjectiveInfo.living(state, UnitReference.Faction.ALLY)
		return info


@onready var _goal: Label = %Goal
@onready var _defeat: Label = %Defeat
@onready var _turn: Label = %Turn
@onready var _units: Label = %Units


func _ready() -> void:
	hide()


func open(info: Info) -> void:
	_goal.text = "\n".join(info.goal_lines) if not info.goal_lines.is_empty() else "None"
	_defeat.text = "\n".join(info.lose_lines)
	_turn.text = "Turn %d" % info.turn
	var counts := "Your units: %d    Enemies: %d" % [info.players, info.enemies]
	if info.allies > 0:
		counts += "    Allies: %d" % info.allies
	_units.text = counts
	show()


func close() -> void:
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var click := event as InputEventMouseButton
	if event.is_action_pressed(&"confirm") or event.is_action_pressed(&"cancel") \
			or event.is_action_pressed(&"status") or (click != null and click.pressed \
			and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]):
		get_viewport().set_input_as_handled()
		UiSound.play_cancel(self)
		close()
		closed.emit()
