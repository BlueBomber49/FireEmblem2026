class_name ExpPopup
extends PanelContainer
## Shown after a fight: "Lyn   EXP +33" with the bar filling from the old value.
## On a level-up the bar fills to 100, starts again from 0 in NEW_LEVEL_COLOR,
## and fills to the leftover. It then holds for hold_time and closes by itself;
## Battle shows the LevelUpScreen afterward. Battle awaits [method play]. A press
## during a fill finishes it at once, and one during the hold closes early.

## The bar's colour once it has rolled over into a new level.
const NEW_LEVEL_COLOR := Color(0.4, 0.7, 1.0)

## Seconds for each fill.
@export var fill_time := 0.6
## Seconds to hold on the finished bar before closing.
@export var hold_time := 0.8

## A confirm or click arrived (finishes a fill, or ends the hold).
var _pressed := false
var _tween: Tween

@onready var _title: Label = %Title
@onready var _bar: ProgressBar = %Bar


func _ready() -> void:
	hide()
	_bar.max_value = Experience.PER_LEVEL


## Shows `amount` EXP going onto `start_exp`, rolling over `levels` times, and
## ending on `end_exp`: the unit's EXP afterward (0 once it reaches level 20), so
## the bar never has to work it out. Returns once it's gone.
func play(unit_name: String, start_exp: int, amount: int, levels: int, end_exp: int) -> void:
	_pressed = false
	_title.text = "%s   EXP +%d" % [unit_name, amount]
	_bar.remove_theme_stylebox_override(&"fill")
	_bar.value = start_exp
	show()
	for i in levels:
		await _fill(float(Experience.PER_LEVEL))
		_bar.value = 0
		set_bar_color(NEW_LEVEL_COLOR)
	await _fill(float(end_exp))
	await _hold()
	_stop_tween()
	hide()


## The bar's fill colour right now.
func bar_color() -> Color:
	return (_bar.get_theme_stylebox(&"fill") as StyleBoxFlat).bg_color


func set_bar_color(color: Color) -> void:
	var fill := _bar.get_theme_stylebox(&"fill").duplicate() as StyleBoxFlat
	fill.bg_color = color
	_bar.add_theme_stylebox_override(&"fill", fill)


## Tweens the bar to `value`; a press during it jumps the bar there.
func _fill(value: float) -> void:
	_stop_tween()
	_pressed = false
	if _bar.value == value:
		return
	_tween = create_tween()
	_tween.tween_property(_bar, ^"value", value, fill_time)
	# Frame by frame rather than awaiting finished: a skip kills the tween, and a
	# killed tween never sends finished.
	while _tween != null and _tween.is_running():
		await get_tree().process_frame
	_tween = null
	_bar.value = value


func _stop_tween() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null


## Holds hold_time seconds, or until a press.
func _hold() -> void:
	_pressed = false
	var left := hold_time
	while not _pressed and left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
	_pressed = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var click := event as InputEventMouseButton
	if event.is_action_pressed(&"confirm") or (click != null and click.pressed):
		get_viewport().set_input_as_handled()
		if _tween != null:
			_stop_tween()  # _fill sees it gone and jumps the bar to its end
		else:
			_pressed = true
