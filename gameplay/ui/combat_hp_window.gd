class_name CombatHpWindow
extends HBoxContainer
## The HP window pinned bottom-centre (above the hint) during a fight: the attacker's name and HP
## bar on the left, the defender's on the right. Each strike shows its damage
## ("-7", or "0" on a miss) and counts the defender's HP down; a heal-on-hit
## strike then shows "+N" and counts the healed fighter's HP back up.
##
## It only shows what it's handed. Battle opens it, awaits [method play_strike]
## once per strike, then awaits [method close]. Holding confirm speeds it up but
## never skips a strike, so the HP shown is always right.

const LEFT := 0
const RIGHT := 1
## How much faster everything runs while confirm is held.
const FAST_SPEED := 4.0

## Seconds per HP point as the number counts down.
@export var tick_time := 0.02
## Seconds to hold after a strike before its damage tag hides.
@export var pause_time := 0.3
## Seconds to hold after the last strike before the window hides.
@export var end_pause := 0.4

## Per side: the HP shown right now, and the unit's max HP.
var _hp: Array[int] = [0, 0]
var _max_hp: Array[int] = [0, 0]
## Per side: the bar colour last applied, so the fill stylebox is only redone
## when the colour actually changes.
var _bar_color: Array[Color] = [Color.TRANSPARENT, Color.TRANSPARENT]

@onready var _halves: Array[PanelContainer] = [%Left, %Right]
@onready var _names: Array[Label] = [%LeftName, %RightName]
@onready var _hp_labels: Array[Label] = [%LeftHp, %RightHp]
@onready var _tags: Array[Label] = [%LeftTag, %RightTag]
@onready var _bars: Array[ProgressBar] = [%LeftBar, %RightBar]


func _ready() -> void:
	hide()
	# It sits over map tiles, so the cursor must keep following the mouse under it.
	UiLayout.ignore_mouse(self)


## Fills both halves (left: the unit that started the fight) and shows the window.
func open(left: UnitInfo, right: UnitInfo) -> void:
	for side in [LEFT, RIGHT]:
		var info: UnitInfo = left if side == LEFT else right
		_halves[side].theme_type_variation = UnitPanel.FACTION_VARIATIONS[info.faction]
		_names[side].text = info.unit_name
		_max_hp[side] = info.max_hp
		_bar_color[side] = Color.TRANSPARENT
		_tags[side].text = ""
		_set_hp(side, info.hp)
	show()
	UiLayout.pin(self, PRESET_CENTER_BOTTOM)


## Shows [param damage] on [param side] (the unit being hit), counts its HP down
## to [param hp_after], holds, then hides the tag. A miss (0) just holds.
func play_strike(side: int, damage: int, hp_after: int) -> void:
	_tags[side].text = "-%d" % damage if damage > 0 else "0"
	await _count_to(side, hp_after)
	await _hold(pause_time)
	_tags[side].text = ""


## Shows "+[param amount]" on [param side] and counts its HP up to
## [param hp_after], for a heal-on-hit weapon healing mid-fight.
func play_heal(side: int, amount: int, hp_after: int) -> void:
	_tags[side].text = "+%d" % amount
	await _count_to(side, hp_after)
	await _hold(pause_time)
	_tags[side].text = ""


## Counts [param side]'s HP toward [param target], up or down.
func _count_to(side: int, target: int) -> void:
	var shown := float(_hp[side])
	while _hp[side] != target:
		await get_tree().process_frame
		shown = move_toward(shown, target, get_process_delta_time() * speed() / tick_time)
		# Round toward the start so the last point only changes once it's fully moved.
		_set_hp(side, ceili(shown) if target < _hp[side] else floori(shown))


## Holds briefly after the last strike, then hides.
func close() -> void:
	await _hold(end_pause)
	hide()


## FAST_SPEED while confirm is held, else 1.
func speed() -> float:
	return FAST_SPEED if Input.is_action_pressed(&"confirm") else 1.0


## The HP a side shows right now.
func shown_hp(side: int) -> int:
	return _hp[side]


func _set_hp(side: int, value: int) -> void:
	_hp[side] = value
	_hp_labels[side].text = "HP %d" % value
	var bar := _bars[side]
	var color := UnitInfo.hp_color(value, _max_hp[side])
	if color != _bar_color[side]:
		_bar_color[side] = color
		UnitPanel.show_hp(bar, value, _max_hp[side])
	else:
		bar.value = value


## Waits [param seconds], faster while confirm is held.
func _hold(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time() * speed()
