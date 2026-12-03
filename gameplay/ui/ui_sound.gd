class_name UiSound
extends RefCounted
## One-shot interface sounds that anything can play without its own player.
## Cancel is shared by every menu and screen, so backing out sounds the same
## everywhere; one press that several handlers see (a right click that closes a
## menu, which then reports its cancel) still plays it once.

const CANCEL: AudioStream = preload("res://assets/audio/SFX/cancel.ogg")

static var _last_cancel_frame := -1


## Plays `stream` once on a player of its own, freed when it ends.
static func play(from: Node, stream: AudioStream) -> void:
	if from == null or not from.is_inside_tree() or stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	from.get_tree().root.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


## The back-out sound: at most once per frame.
static func play_cancel(from: Node) -> void:
	var frame := Engine.get_process_frames()
	if frame == _last_cancel_frame:
		return
	_last_cancel_frame = frame
	play(from, CANCEL)
