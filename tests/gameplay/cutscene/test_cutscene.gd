extends GutTest
## Cutscene: what confirm and cancel do while a line types, after it's shown,
## and on the last line.

const CutsceneScene: PackedScene = preload("res://gameplay/cutscene/cutscene.tscn")

var _cutscene: Cutscene


func before_each() -> void:
	var data := DialogueData.new()
	for speaker: StringName in [&"adelard", &"rowland", &""]:
		var line := DialogueData.Line.new()
		line.speaker = speaker
		line.side = &"right" if speaker == &"rowland" else &"left"
		line.text = "A line long enough to still be typing when the test checks."
		data.lines.append(line)
	_cutscene = CutsceneScene.instantiate()
	_cutscene.play(data)
	add_child_autofree(_cutscene)
	watch_signals(_cutscene)


func test_starts_typing_the_first_line() -> void:
	assert_eq(_cutscene.line_index, 0)
	assert_true(_cutscene.is_typing())


func test_advance_while_typing_shows_the_whole_line() -> void:
	_cutscene.advance()
	assert_eq(_cutscene.line_index, 0)
	assert_false(_cutscene.is_typing())
	assert_eq(_cutscene.get_node("%Text").visible_ratio, 1.0)


func test_advance_after_typing_goes_to_the_next_line() -> void:
	_cutscene.advance()
	_cutscene.advance()
	assert_eq(_cutscene.line_index, 1)
	assert_true(_cutscene.is_typing())


func test_advance_past_the_last_line_finishes_once() -> void:
	for i in 6:
		_cutscene.advance()
	assert_signal_emit_count(_cutscene, "finished", 1)
	_cutscene.advance()
	assert_signal_emit_count(_cutscene, "finished", 1)


func test_skip_finishes_from_anywhere() -> void:
	_cutscene.skip()
	assert_signal_emitted(_cutscene, "finished")


func test_speaker_is_lit_and_the_other_side_dimmed() -> void:
	var left: TextureRect = _cutscene.get_node("%LeftPortrait")
	var right: TextureRect = _cutscene.get_node("%RightPortrait")
	assert_eq(left.modulate, Color.WHITE)
	assert_eq(right.modulate, Cutscene.DIM_TINT)
	_cutscene.advance()
	_cutscene.advance()
	assert_eq(left.modulate, Cutscene.DIM_TINT)
	assert_eq(right.modulate, Color.WHITE)


func test_narration_hides_the_name_and_keeps_portraits() -> void:
	for i in 4:
		_cutscene.advance()
	assert_eq(_cutscene.line_index, 2)
	assert_false(_cutscene.get_node("%NameLabel").visible)
	assert_not_null((_cutscene.get_node("%LeftPortrait") as TextureRect).texture)


func test_a_line_background_changes_it_until_another_line_does() -> void:
	var data := DialogueData.new()
	for background: String in ["", "cutscene_background_1", "", DialogueData.NO_BACKGROUND]:
		var line := DialogueData.Line.new()
		line.text = "Short."
		line.background = background
		data.lines.append(line)
	var cutscene: Cutscene = CutsceneScene.instantiate()
	cutscene.play(data)
	add_child_autofree(cutscene)
	var backdrop: TextureRect = cutscene.get_node("%Backdrop")
	assert_null(backdrop.texture, "no background yet")
	cutscene.advance()
	cutscene.advance()
	assert_not_null(backdrop.texture, "the line's background")
	cutscene.advance()
	cutscene.advance()
	assert_not_null(backdrop.texture, "a line without one keeps it")
	cutscene.advance()
	cutscene.advance()
	assert_null(backdrop.texture, "none clears it")


func test_a_line_with_its_own_portrait_and_name_shows_them() -> void:
	var data := DialogueData.read("res://tests/fixtures/dialogue/inline_speaker.json")
	var cutscene: Cutscene = CutsceneScene.instantiate()
	cutscene.play(data)
	add_child_autofree(cutscene)
	assert_eq((cutscene.get_node("%NameLabel") as Label).text, "Bandit")
	assert_true(cutscene.get_node("%NameLabel").visible)
	var right: TextureRect = cutscene.get_node("%RightPortrait")
	assert_eq(right.texture.resource_path, DialogueData.portrait_path("bandit"))
	assert_eq(right.modulate, Color.WHITE, "the speaker is lit")
	cutscene.advance()
	cutscene.advance()
	assert_eq(right.texture.resource_path, DialogueData.portrait_path("bandit"), "stays while Adelard answers")
	assert_eq(right.modulate, Cutscene.DIM_TINT)


func test_the_click_plays_only_when_the_dialogue_moves_on() -> void:
	assert_true(_cutscene.is_typing())
	_cutscene.advance()
	assert_eq(_cutscene.clicks, 0, "finishing the typing isn't moving on")
	_cutscene.advance()
	assert_eq(_cutscene.clicks, 1, "the next line")
	_cutscene.skip()
	assert_eq(_cutscene.clicks, 1, "skipping isn't a click")
