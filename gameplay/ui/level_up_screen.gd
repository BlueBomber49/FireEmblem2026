class_name LevelUpScreen
extends Control
## The level-up screen over the dimmed map: a "LEVEL UP!" banner, the class and
## level, every stat in two columns, and the portrait. The level ticks up, then
## each stat that rose pops in turn (its value rises, "+1" and an arrow appear,
## the row flashes).
##
## Battle awaits [method play] once per level gained. Confirm or a click during
## the reveal finishes it at once; the next one closes the screen.

const BANNER_ART: Texture2D = preload("res://assets/banners/level_up.png")
const ARROW_ART: Texture2D = preload("res://assets/ui/stat_up.png")
const FADE_TIME := 0.25
const FLASH_TIME := 0.3
const FLASH_COLOR := Color(1, 1, 0.75, 0.6)
## The level label's colour as it ticks up, fading back to white.
const LEVEL_FLASH := Color(1, 0.85, 0.3)

## Seconds between the level tick and each stat that rises.
@export var step_time := 0.35
## Wait for confirm or a click once every stat has popped. Off (tests), hold for
## hold_time instead.
@export var wait_for_player := true
@export var hold_time := 0.8
## Played as the level ticks up, and as each stat rises. Both are set to the
## placeholder stat-up sound in the scene; swap them there without touching code.
@export var fanfare_stream: AudioStream
@export var ding_stream: AudioStream

## Stats.FIELDS name -> its row (a MarginContainer: Flash behind, Line on top).
var _rows: Dictionary = {}
## True while stats are still being revealed; a press then finishes the reveal.
var _revealing := false
var _skip := false
var _pressed := false

@onready var _banner: TextureRect = %Banner
@onready var _class_name: Label = %ClassName
@onready var _level: Label = %Level
@onready var _portrait: TextureRect = %Portrait
@onready var _columns: Array[VBoxContainer] = [%LeftColumn, %RightColumn]
@onready var _fanfare: AudioStreamPlayer = $Fanfare
@onready var _ding: AudioStreamPlayer = $Ding


func _ready() -> void:
	hide()
	_banner.texture = BANNER_ART
	for i in LevelUpInfo.ROWS.size():
		var row_def: Array = LevelUpInfo.ROWS[i]
		var row := _build_row(row_def[0], row_def[1])
		_columns[0 if i < LevelUpInfo.ROWS_PER_COLUMN else 1].add_child(row)
		_rows[row_def[1]] = row


## Shows one level gained and returns once the player has moved on.
func play(stage: LevelUpInfo) -> void:
	_show_before(stage)
	_skip = false
	_pressed = false
	_revealing = true
	modulate.a = 0.0
	show()
	create_tween().tween_property(self, ^"modulate:a", 1.0, FADE_TIME)
	_pop_banner()
	await _wait(step_time)
	_level.text = str(stage.new_level)
	_flash_level()
	_play_sound(_fanfare, fanfare_stream)
	for row_def: Array in LevelUpInfo.ROWS:
		var field: StringName = row_def[1]
		if int(stage.gains.get(field, 0)) == 0:
			continue
		await _wait(step_time)
		_show_gain(field, stage)
	_revealing = false
	await _wait_for_next()
	var fade := create_tween()
	fade.tween_property(self, ^"modulate:a", 0.0, FADE_TIME)
	await fade.finished
	hide()


## The value a row shows right now (for tests).
func value_text(field: StringName) -> String:
	return (_rows[field].get_node("Line/Value") as Label).text


## Whether a row shows its "+N" and arrow (for tests).
func shows_gain(field: StringName) -> bool:
	return (_rows[field].get_node("Line/Gain") as Label).self_modulate.a > 0.0


func is_revealing() -> bool:
	return _revealing


func _show_before(stage: LevelUpInfo) -> void:
	_class_name.text = stage.class_name_text
	_level.text = str(stage.old_level)
	_level.self_modulate = Color.WHITE
	_portrait.texture = stage.portrait
	_portrait.visible = stage.portrait != null
	for field: StringName in _rows:
		var row: Control = _rows[field]
		(row.get_node("Line/Value") as Label).text = str(stage.before.get(field, 0))
		# Faded out rather than hidden, so the rows keep their width when they appear.
		(row.get_node("Line/Gain") as Label).self_modulate = Color.TRANSPARENT
		(row.get_node("Line/Arrow") as TextureRect).self_modulate = Color.TRANSPARENT
		(row.get_node("Flash") as ColorRect).color = Color.TRANSPARENT


func _show_gain(field: StringName, stage: LevelUpInfo) -> void:
	var row: Control = _rows[field]
	(row.get_node("Line/Value") as Label).text = str(stage.after(field))
	var gain := row.get_node("Line/Gain") as Label
	gain.text = "+%d" % int(stage.gains[field])
	gain.self_modulate = Color.WHITE
	(row.get_node("Line/Arrow") as TextureRect).self_modulate = Color.WHITE
	var flash := row.get_node("Flash") as ColorRect
	flash.color = FLASH_COLOR
	create_tween().tween_property(flash, ^"color", Color(FLASH_COLOR, 0.0), FLASH_TIME)
	_play_sound(_ding, ding_stream)


func _pop_banner() -> void:
	_banner.pivot_offset = _banner.custom_minimum_size / 2.0
	_banner.scale = Vector2(0.6, 0.6)
	var pop := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_banner, ^"scale", Vector2.ONE, FADE_TIME)


func _flash_level() -> void:
	_level.self_modulate = LEVEL_FLASH
	_level.pivot_offset = _level.size / 2.0
	_level.scale = Vector2(1.4, 1.4)
	var tween := create_tween().set_parallel()
	tween.tween_property(_level, ^"scale", Vector2.ONE, FLASH_TIME)
	tween.tween_property(_level, ^"self_modulate", Color.WHITE, FLASH_TIME * 2.0)


func _play_sound(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if stream == null or _skip:
		return
	player.stream = stream
	player.play()


## Waits `seconds`, or not at all once the reveal is being skipped.
func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not _skip:
		await get_tree().process_frame
		left -= get_process_delta_time()


## Waits for a press, or hold_time when wait_for_player is off.
func _wait_for_next() -> void:
	_pressed = false
	var left := hold_time
	while not _pressed and (wait_for_player or left > 0.0):
		await get_tree().process_frame
		left -= get_process_delta_time()


func _press() -> void:
	if _revealing:
		_skip = true
	else:
		_pressed = true


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"confirm"):
		get_viewport().set_input_as_handled()
		_press()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_press()


## One stat row: a Flash rect behind a line of name, value, "+N" and arrow.
func _build_row(label_text: String, field: StringName) -> MarginContainer:
	var row := MarginContainer.new()
	row.name = String(field).to_pascal_case()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var flash := ColorRect.new()
	flash.name = "Flash"
	flash.color = Color.TRANSPARENT
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(flash)
	var line := HBoxContainer.new()
	line.name = "Line"
	line.add_theme_constant_override(&"separation", 3)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var stat_name := Label.new()
	stat_name.name = "StatName"
	stat_name.text = label_text
	stat_name.custom_minimum_size.x = 24
	line.add_child(stat_name)
	var value := Label.new()
	value.name = "Value"
	value.custom_minimum_size.x = 20  # wide enough for two digits, so every "+N" lines up
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value)
	var gain := Label.new()
	gain.name = "Gain"
	gain.theme_type_variation = &"LevelUpGain"
	gain.custom_minimum_size.x = 20
	gain.text = "+1"
	line.add_child(gain)
	var arrow := TextureRect.new()
	arrow.name = "Arrow"
	arrow.texture = ARROW_ART
	arrow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	arrow.custom_minimum_size = Vector2(8, 8)
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(arrow)
	return row
