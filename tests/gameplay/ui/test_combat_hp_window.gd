extends GutTest

const WindowScene: PackedScene = preload("res://gameplay/ui/combat_hp_window.tscn")

var window: CombatHpWindow


func before_each() -> void:
	window = WindowScene.instantiate()
	add_child_autofree(window)
	window.tick_time = 0.001
	window.pause_time = 0.0
	window.end_pause = 0.0


func after_each() -> void:
	Input.action_release(&"confirm")
	await get_tree().process_frame


func _info(unit_name: String, hp: int, max_hp: int,
		faction := UnitReference.Faction.PLAYER) -> UnitInfo:
	var info := UnitInfo.new()
	info.unit_name = unit_name
	info.hp = hp
	info.max_hp = max_hp
	info.faction = faction
	return info


func _open() -> void:
	window.open(_info("Lyn", 16, 16), _info("Bandit", 24, 24, UnitReference.Faction.ENEMY))


func test_starts_hidden() -> void:
	assert_false(window.visible)


func test_open_shows_both_names_and_hp() -> void:
	_open()
	assert_true(window.visible)
	assert_eq(window.get_node("%LeftName").text, "Lyn")
	assert_eq(window.get_node("%RightName").text, "Bandit")
	assert_eq(window.get_node("%LeftHp").text, "HP 16")
	assert_eq(window.get_node("%RightHp").text, "HP 24")
	assert_eq(window.get_node("%RightBar").value, 24.0)
	assert_eq(window.get_node("%Right").theme_type_variation, &"UnitPanelEnemy")


func test_a_strike_counts_the_hp_down_to_hp_after() -> void:
	_open()
	await window.play_strike(CombatHpWindow.RIGHT, 7, 17)
	assert_eq(window.shown_hp(CombatHpWindow.RIGHT), 17)
	assert_eq(window.get_node("%RightHp").text, "HP 17")
	assert_eq(window.get_node("%RightBar").value, 17.0)
	assert_eq(window.shown_hp(CombatHpWindow.LEFT), 16, "the other side is untouched")


func test_the_tag_shows_the_damage_then_hides() -> void:
	_open()
	window.play_strike(CombatHpWindow.RIGHT, 7, 17)
	assert_eq(window.get_node("%RightTag").text, "-7")
	await wait_until(func() -> bool: return window.get_node("%RightTag").text == "", 1.0)
	assert_eq(window.get_node("%RightTag").text, "")


func test_a_miss_shows_zero_and_leaves_the_hp() -> void:
	_open()
	window.pause_time = 0.05  # with no countdown, a miss is only the hold
	window.play_strike(CombatHpWindow.LEFT, 0, 16)
	assert_eq(window.get_node("%LeftTag").text, "0")
	await wait_until(func() -> bool: return window.get_node("%LeftTag").text == "", 1.0)
	assert_eq(window.shown_hp(CombatHpWindow.LEFT), 16)


func test_a_lethal_hit_drains_to_zero_and_turns_the_bar_red() -> void:
	_open()
	await window.play_strike(CombatHpWindow.LEFT, 20, 0)
	assert_eq(window.shown_hp(CombatHpWindow.LEFT), 0)
	var fill := (window.get_node("%LeftBar") as ProgressBar).get_theme_stylebox(&"fill") as StyleBoxFlat
	assert_eq(fill.bg_color, UnitInfo.HP_RED)


func test_close_hides_it() -> void:
	_open()
	await window.close()
	assert_false(window.visible)


func test_holding_confirm_speeds_it_up() -> void:
	assert_eq(window.speed(), 1.0)
	Input.action_press(&"confirm")
	assert_eq(window.speed(), CombatHpWindow.FAST_SPEED)
