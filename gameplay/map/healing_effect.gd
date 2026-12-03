class_name HealingEffect
extends AnimatedSprite2D
## One of the eight one-shot healing effects in the 8-by-8, 32 px atlas.

const SHEET: Texture2D = preload("res://assets/healing_effects.png")
const FRAME_SIZE := Vector2i(32, 32)
const FPS := 12.0
const BETWEEN_ANIMATIONS_DELAY := 0.2
const FRAME_COUNTS := [7, 8, 7, 8, 7, 7, 7, 6]

static var _frames: SpriteFrames


static func frames() -> SpriteFrames:
	if _frames != null:
		return _frames
	_frames = SpriteFrames.new()
	_frames.remove_animation(&"default")
	for row in FRAME_COUNTS.size():
		var animation := StringName("heal_%d" % (row + 1))
		_frames.add_animation(animation)
		_frames.set_animation_loop(animation, false)
		_frames.set_animation_speed(animation, FPS)
		for column in FRAME_COUNTS[row]:
			var frame := AtlasTexture.new()
			frame.atlas = SHEET
			frame.region = Rect2(column * FRAME_SIZE.x, row * FRAME_SIZE.y,
					FRAME_SIZE.x, FRAME_SIZE.y)
			_frames.add_frame(animation, frame)
	return _frames


func _ready() -> void:
	sprite_frames = frames()
	z_index = 2
	play_all_animations()


func play_all_animations() -> void:
	for row in FRAME_COUNTS.size():
		play(StringName("heal_%d" % (row + 1)))
		await animation_finished
		if row < FRAME_COUNTS.size() - 1:
			await get_tree().create_timer(BETWEEN_ANIMATIONS_DELAY).timeout
	queue_free()
