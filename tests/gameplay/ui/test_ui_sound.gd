extends GutTest
## UiSound: one-shot players that free themselves, and one cancel per frame.


func _players() -> Array[Node]:
	return get_tree().root.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer)


func test_play_adds_a_player_to_the_root() -> void:
	var before := _players().size()
	UiSound.play(self, UiSound.CANCEL)
	assert_eq(_players().size(), before + 1)
	var player: AudioStreamPlayer = _players()[-1]
	assert_eq(player.stream, UiSound.CANCEL)
	player.queue_free()


## Players added since `before`. Counting only these keeps the test steady while
## sounds left over from earlier tests finish and free themselves.
func _new_players(before: Array[Node]) -> Array[Node]:
	return _players().filter(func(n: Node) -> bool: return not before.has(n))


func test_cancel_plays_once_per_frame() -> void:
	await get_tree().process_frame
	var before := _players()
	UiSound.play_cancel(self)
	UiSound.play_cancel(self)
	assert_eq(_new_players(before).size(), 1, "one press, one sound")
	await get_tree().process_frame
	UiSound.play_cancel(self)
	var added := _new_players(before)
	assert_eq(added.size(), 2, "the next press sounds again")
	for player in added:
		player.queue_free()


func test_nothing_plays_from_outside_the_tree() -> void:
	var loose := Node.new()
	var before := _players().size()
	UiSound.play(loose, UiSound.CANCEL)
	assert_eq(_players().size(), before)
	loose.free()
