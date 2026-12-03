class_name HealingEffect
extends AnimatedSprite2D
## A one-shot healing effect drawn over a unit, with its sound. Frees itself once
## both have finished. The full sheet of eight effects is kept at
## assets/healing_effects_all.png; this uses one row of it, 32 px frames.

const SHEET: Texture2D = preload("res://assets/healing_effects.png")
const FRAME_SIZE := Vector2i(32, 32)
const FRAME_COUNT := 7
const FPS := 12.0
const ANIMATION := &"heal"
## Not preloaded: a missing file would stop the script from compiling. Until a
## sound is here, the effect plays silently.
const SFX_PATH := "res://assets/audio/SFX/heal_sfx.wav"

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
	var sound := _play_sound()
	play(ANIMATION)
	await animation_finished
	# The sound may outlast the animation; freeing now would cut it off.
	if sound != null and sound.playing:
		await sound.finished
	queue_free()


## Starts the heal sound on a player of this effect's own, or returns null when
## there's no sound file yet.
func _play_sound() -> AudioStreamPlayer:
	if not ResourceLoader.exists(SFX_PATH):
		return null
	var player := AudioStreamPlayer.new()
	player.stream = load(SFX_PATH)
	add_child(player)
	player.play()
	return player
