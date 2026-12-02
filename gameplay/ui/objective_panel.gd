class_name ObjectivePanel
extends PanelContainer
## The small window in a top corner (right unless the unit panel needs it) showing the level's goal ("Seize the
## gate") and how it's going ("Enemies left: 5", "Turn 3/5").
##
## It only displays what it's given through [method set_objective]. Battle
## decides when to show or hide it (the same times as the terrain panel).

enum ScreenSide { LEFT, RIGHT }

var _side := ScreenSide.RIGHT

@onready var _goal: Label = %Goal
@onready var _progress: Label = %Progress


func _ready() -> void:
	hide()
	# It sits over map tiles, so the cursor must keep following the mouse under it.
	UiLayout.ignore_mouse(self)


func set_objective(info: ObjectiveInfo) -> void:
	_goal.text = "\n".join(info.goal_lines)
	_goal.visible = not info.goal_lines.is_empty()
	_progress.text = info.progress
	set_side(_side)


## Pins the panel to the top-left or top-right corner.
func set_side(side: ScreenSide) -> void:
	_side = side
	UiLayout.pin(self, PRESET_TOP_LEFT if side == ScreenSide.LEFT else PRESET_TOP_RIGHT)
