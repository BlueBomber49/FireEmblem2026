class_name ObjectivePanel
extends PanelContainer
## The small window in the top-right corner showing the level's goal ("Seize the
## gate") and how it's going ("Enemies left: 5", "Turn 3/5").
##
## It only displays what it's given through [method set_objective]. Battle
## decides when to show or hide it (the same times as the terrain panel).

const MARGIN := 16

@onready var _goal: Label = %Goal
@onready var _progress: Label = %Progress


func _ready() -> void:
	hide()
	# It sits over map tiles, so the cursor must keep following the mouse under it.
	TerrainPanel.ignore_mouse(self)


func set_objective(info: ObjectiveInfo) -> void:
	_goal.text = "\n".join(info.goal_lines)
	_goal.visible = not info.goal_lines.is_empty()
	_progress.text = info.progress
	# Size first, then pin by that size, as in UnitPanel.set_unit.
	reset_size()
	set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_KEEP_SIZE, MARGIN)
