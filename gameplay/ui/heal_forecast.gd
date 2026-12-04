class_name HealForecast
extends PanelContainer
## The panel shown before a staff heal: who heals, with which staff, and the
## target's HP before and after. Display only, like CombatForecast: Battle does
## the math and decides what [signal confirmed] and [signal cancelled] do.

signal confirmed
signal cancelled

const MARGIN := 8

@onready var _healer: Label = %Healer
@onready var _staff: Label = %Staff
@onready var _target: Label = %Target
@onready var _hp: Label = %Hp


func _ready() -> void:
	hide()
	# A click anywhere on the map confirms, so the panel lets mouse input through.
	UiLayout.ignore_mouse(self)
	set_anchors_and_offsets_preset(PRESET_TOP_LEFT, PRESET_MODE_MINSIZE, MARGIN)


## Shows the panel. With `staff_arrows`, "<" ">" mark that left/right switch staves.
func open(healer_name: String, staff_name: String, target_name: String,
		hp_before: int, hp_after: int, max_hp: int, staff_arrows := false) -> void:
	_healer.text = healer_name
	_staff.text = ("< %s >" if staff_arrows else "%s") % staff_name
	_target.text = target_name
	_hp.text = "HP %d -> %d / %d" % [hp_before, hp_after, max_hp]
	show()


func close() -> void:
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"confirm"):
		get_viewport().set_input_as_handled()
		close()
		confirmed.emit()
	elif event.is_action_pressed(&"cancel"):
		get_viewport().set_input_as_handled()
		UiSound.play_cancel(self)
		close()
		cancelled.emit()
