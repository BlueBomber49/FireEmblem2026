class_name HealingEffect
extends AnimatedSprite2D
## A one-shot healing effect drawn over a unit; frees itself when done. The sound
## is Battle's (see Battle._on_unit_healed). The full sheet of eight effects is kept at
## assets/healing_effects_all.png; this uses one row of it, 32 px frames.

const SHEET: Texture2D = preload("res://assets/healing_effects.png")
const FRAME_SIZE := Vector2i(32, 32)
const FRAME_COUNT := 7
const FPS := 12.0
const ANIMATION := &"heal"

static var _frames: SpriteFrames


static func frames() -> SpriteFrames:
	if _frames != null:
		return _frames
	_frames = SpriteFrames.new()
	_frames.rename_animation(&"default", ANIMATION)
	_frames.set_animation_loop(ANIMATION, false)
	_frames.set_animation_speed(ANIMATION, FPS)
	for column in FRAME_COUNT:
		var frame := AtlasTexture.new()
		frame.atlas = SHEET
		frame.region = Rect2(column * FRAME_SIZE.x, 0, FRAME_SIZE.x, FRAME_SIZE.y)
		_frames.add_frame(ANIMATION, frame)
	return _frames


func _ready() -> void:
	sprite_frames = frames()
	z_index = 2
	play(ANIMATION)
	await animation_finished
	queue_free()
