extends GutTest
## Every chapter in resources/campaign.json can actually be played: its level
## loads, every unit on it can be built (a missing class file would leave a unit
## off the map, and could win a Rout at once), its events are valid, and every
## dialogue it uses (intro, outro, event steps, quotes) loads cleanly.


func _dialogue_problems(dialogue_id: String, where: String) -> PackedStringArray:
	var path := DialogueData.path_for(StringName(dialogue_id))
	if not FileAccess.file_exists(path):
		return PackedStringArray(["%s: dialogue '%s' doesn't exist." % [where, dialogue_id]])
	var data := DialogueData.read(path)
	var problems := PackedStringArray()
	for error in data.errors:
		problems.append("%s: %s" % [where, error])
	if data.lines.is_empty():
		problems.append("%s: dialogue '%s' has no lines." % [where, dialogue_id])
	return problems


func _chapter_problems(chapter: Campaign.Chapter) -> PackedStringArray:
	var problems := PackedStringArray()
	for dialogue_id in [chapter.intro, chapter.outro]:
		if not String(dialogue_id).is_empty():
			problems.append_array(_dialogue_problems(dialogue_id, "chapter '%s'" % chapter.id))
	var state := LevelState.load_file(chapter.level_path())
	if state == null:
		problems.append("chapter '%s': level %s doesn't load." % [chapter.id, chapter.level_path()])
		return problems
	for ref: UnitReference in state.map_data.units.values():
		var problem := ref.build_problem()
		if not problem.is_empty():
			problems.append("level '%s': %s" % [chapter.level, problem])
		for quote in ref.quotes:
			problems.append_array(_dialogue_problems(quote["dialogue"], "level '%s' unit '%s'" % [chapter.level, ref.id]))
		if not ref.death_quote.is_empty():
			problems.append_array(_dialogue_problems(ref.death_quote, "level '%s' unit '%s'" % [chapter.level, ref.id]))
	for event_id: String in state.events:
		var event: Variant = state.events[event_id]
		var problem := LevelState.event_problem(event)
		if not problem.is_empty():
			problems.append("level '%s' event '%s': %s" % [chapter.level, event_id, problem])
			continue
		for action: Dictionary in (event as Dictionary).get("actions", []):
			if action["type"] == "dialogue":
				problems.append_array(_dialogue_problems(action["dialogue"],
						"level '%s' event '%s'" % [chapter.level, event_id]))
	return problems


## Level -> boss unit id -> its death quote. Re-placing a unit in the map editor
## starts it fresh, which has dropped these before; update this list when a
## boss changes on purpose.
const BOSS_DEATH_QUOTES := {
	"level_2": {"bandit_lord": "level_2_dialogue_3"},
	"level_3": {"scarred_bandit_lord": "level_3_boss_death"},
	"level_4": {"arvess": "level_4_boss_death"},
	"level_5": {"darth_bandit_lord": "level_5_boss_death"},
}


func test_every_boss_keeps_its_death_quote() -> void:
	for level: String in BOSS_DEATH_QUOTES:
		var state := LevelState.load_file("res://resources/levels/%s.json" % level)
		for unit_id: String in BOSS_DEATH_QUOTES[level]:
			assert_true(state.map_data.units.has(unit_id), "%s still has %s" % [level, unit_id])
			if state.map_data.units.has(unit_id):
				var ref: UnitReference = state.map_data.units[unit_id]
				assert_eq(ref.death_quote, BOSS_DEATH_QUOTES[level][unit_id], "%s's %s death quote" % [level, unit_id])


## A seize point nobody can stand on makes its chapter unwinnable (Chapter 2's
## door had no floor under it, so it stayed impassable once opened).
func test_every_seize_point_can_be_stood_on() -> void:
	for chapter in Campaign.read().chapters:
		var level := Level.new()
		level.create_camera = false
		level.level_path = chapter.level_path()
		add_child_autofree(level)
		var walker: LevelUnitState = null
		for state: LevelUnitState in level.level_state.level_units.values():
			if state.unit_ref.faction == UnitReference.Faction.PLAYER:
				walker = state
				break
		for cell in level.level_state.objective.seize_cells():
			if cell in level.level_state.map_data.doors:
				level.open_door(cell)
			assert_true(level.pathfinding.is_passable(walker, cell),
					"chapter '%s': seize point %s can be stood on" % [chapter.id, cell])


func test_the_campaign_reads_cleanly() -> void:
	var campaign := Campaign.read()
	assert_eq(campaign.errors, PackedStringArray())
	assert_gt(campaign.chapters.size(), 0)


func test_every_chapter_can_be_played() -> void:
	for chapter in Campaign.read().chapters:
		assert_eq(_chapter_problems(chapter), PackedStringArray(), "chapter '%s'" % chapter.id)
