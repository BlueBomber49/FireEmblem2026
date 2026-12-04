class_name StatGuide
extends Control
## The map menu's Stat Guide page: one line on what each stat does, in a window
## over the dimmed map. Any of confirm, cancel, the status key or a click closes
## it; Battle decides what happens then.

signal closed

## [abbreviation as the status screen shows it, what the stat does], in
## Stats.FIELDS order. The numbers follow Combat's formulas; keep them in step.
const ROWS := [
	["HP", "Damage the unit can take before it falls."],
	["Str", "Increases damage with physical weapons."],
	["Mag", "Increases damage with magic, and healing with staves."],
	["Skl", "Increases hit and crit chance"],
	["Spd", "Increases avoid chance, and allows you to attack twice against slower opponents."],
	["Lck", "Increases avoid and crit chance, and lowers foes' crit chance."],
	["Def", "Reduces damage from physical attacks."],
	["Res", "Reduces damage from magic."],
	["Con", "Lowers speed if lower than weapon weight"],
	["Mov", "How far the unit can move in a turn."],
]

@onready var _grid: GridContainer = %Grid


func _ready() -> void:
	hide()
	for row: Array in ROWS:
		var name_label := Label.new()
		name_label.text = row[0]
		name_label.add_theme_color_override(&"font_color", Color(0.6, 0.85, 1))
		_grid.add_child(name_label)
		var text := Label.new()
		text.text = row[1]
		_grid.add_child(text)


func open() -> void:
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
