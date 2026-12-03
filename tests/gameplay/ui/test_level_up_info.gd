extends GutTest
## LevelUpInfo.stages: working back from the unit after the fight.


func _info() -> UnitInfo:
	var info := UnitInfo.new()
	info.unit_name = "Lyn"
	info.class_name_text = "Lord"
	info.level = 3
	info.max_hp = 18
	info.stats = {&"hp": 18, &"strength": 5, &"magic": 1, &"skill": 9, &"speed": 10,
		&"luck": 6, &"defense": 3, &"resistance": 1, &"constitution": 5, &"movement": 5}
	return info


func test_one_level_up_takes_the_gain_off_for_before() -> void:
	var stages := LevelUpInfo.stages(_info(), [{&"hp": 1, &"skill": 1}] as Array[Dictionary])
	assert_eq(stages.size(), 1)
	var stage := stages[0]
	assert_eq(stage.old_level, 2)
	assert_eq(stage.new_level, 3)
	assert_eq(stage.before[&"hp"], 17)
	assert_eq(stage.before[&"skill"], 8)
	assert_eq(stage.before[&"strength"], 5, "unchanged stats stay")
	assert_eq(stage.after(&"skill"), 9)
	assert_eq(stage.unit_name, "Lyn")
	assert_eq(stage.class_name_text, "Lord")


func test_two_level_ups_take_both_gains_off_the_first() -> void:
	var ups: Array[Dictionary] = [{&"speed": 1}, {&"speed": 1, &"luck": 1}]
	var stages := LevelUpInfo.stages(_info(), ups)
	assert_eq(stages.size(), 2)
	assert_eq([stages[0].old_level, stages[0].new_level], [1, 2])
	assert_eq([stages[1].old_level, stages[1].new_level], [2, 3])
	assert_eq(stages[0].before[&"speed"], 8)
	assert_eq(stages[0].after(&"speed"), 9)
	assert_eq(stages[1].before[&"speed"], 9)
	assert_eq(stages[1].after(&"speed"), 10)
	assert_eq(stages[0].before[&"luck"], 5)


func test_hp_uses_max_hp() -> void:
	var info := _info()
	info.stats[&"hp"] = 99  # stats.hp is max HP; the stage reads max_hp to be sure
	var stage := LevelUpInfo.stages(info, [{&"hp": 1}] as Array[Dictionary])[0]
	assert_eq(stage.before[&"hp"], 17)


func test_no_level_ups_gives_no_stages() -> void:
	assert_true(LevelUpInfo.stages(_info(), [] as Array[Dictionary]).is_empty())
