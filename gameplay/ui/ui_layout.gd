class_name UiLayout
extends RefCounted
## Shared layout numbers and helpers for the battle UI.
##
## Sizes are in viewport pixels. The viewport is a fixed 640x360 that the
## window integer-scales (project.godot [display]), so these numbers never
## change with the window size, only if that base resolution does.

## Gap between a pinned panel and the screen edge.
const MARGIN := 8
## Strip along the bottom edge kept clear for the controls hint, so panels
## pinned to a bottom corner or edge sit above it instead of covering it.
const HINT_HEIGHT := 20


## Sizes [param control] to its content, then pins it to [param preset]'s
## corner or edge, [constant MARGIN] in from the screen edges. Bottom presets
## also leave [constant HINT_HEIGHT] clear.
##
## Size first, then pin by that size: PRESET_MODE_MINSIZE would place it by its
## content alone and ignore a fixed custom_minimum_size, and reset_size() also
## shrinks it back if a long name stretched it earlier.
static func pin(control: Control, preset: Control.LayoutPreset) -> void:
	control.reset_size()
	control.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_KEEP_SIZE, MARGIN)
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT,
			Control.PRESET_CENTER_BOTTOM, Control.PRESET_BOTTOM_WIDE]:
		control.offset_top -= HINT_HEIGHT
		control.offset_bottom -= HINT_HEIGHT


## Lets mouse hovers and clicks pass through [param control] and everything in
## it. Panels and containers stop or catch the mouse by default, and the
## cursor must keep following the mouse over panels that sit on the map.
static func ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			ignore_mouse(child)
