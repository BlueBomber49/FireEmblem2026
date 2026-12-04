extends GutTest
## Battle fights with the HP window on (and sped up). The other Battle tests turn
## it off so fights resolve without the countdown.

const BattleScene: PackedScene = preload("res://gameplay/battle.tscn")
const LEVEL_PATH := "res://resources/levels/test_level.json"
const LYN_CELL := Vector2i(6, 5)
const FIGHT_TIME := 3.0

var battle: Battle
var window: CombatHpWindow
var lyn: LevelUnitState
var bandit: LevelUnitState


func before_each() -> void:
	battle = BattleScene.instantiate()
	(battle.get_node("Level") as Level).level_path = LEVEL_PATH
	battle.show_banners = false
	window = battle.get_node("%CombatHp") as CombatHpWindow
	window.tick_time = 0.001
	window.pause_time = 0.0
	window.end_pause = 0.0
	add_child_autofree(battle)
	lyn = battle.level.level_state.level_units["lyn"]
	bandit = battle.level.level_state.level_units["bandit"]
	battle.level.level_state.level_units["wil"].unit_ref.faction = UnitReference.Faction.PLAYER
	battle.turn_loop.enemy_controller.set_strategy(&"bandit", EnemyAI.Strategy.STATIONARY)
	bandit.cell = LYN_CELL + Vector2i.RIGHT


func after_each() -> void:
	await get_tree().process_frame


func _always(value: int) -> Callable:
	return func() -> int: return value


func _attack_bandit() -> void:
	battle.cursor.set_cell(LYN_CELL)
	battle.confirm()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.forecast.close()
	battle.forecast.confirmed.emit()


func _wait_for_free() -> void:
	await wait_until(func() -> bool: return battle.state == Battle.State.FREE, FIGHT_TIME)


func test_a_player_fight_shows_the_window_then_closes_it() -> void:
	# A roll of 10 hits both sides: Lyn 7 twice, the bandit's counter 12.
	battle.roll = _always(10)
	_attack_bandit()
	assert_true(window.visible)
	assert_eq(window.get_node("%LeftName").text, "Lyn", "the attacker is on the left")
	assert_eq(window.get_node("%RightHp").text, "HP 24")
	await _wait_for_free()
	assert_false(window.visible)
	assert_eq(window.shown_hp(CombatHpWindow.LEFT), 4)
	assert_eq(window.shown_hp(CombatHpWindow.RIGHT), 10)
	assert_eq(lyn.current_hp, 4)
	assert_eq(bandit.current_hp, 10)


func test_hp_is_set_only_after_the_window_counts_it_down() -> void:
	# Slow enough that the 7-point drop spans several frames: at the sped-up
	# default it can finish within the frame the tag first shows, and the check
	# below would race it.
	window.tick_time = 0.05
	battle.roll = _always(10)
	_attack_bandit()
	await wait_until(func() -> bool: return window.get_node("%RightTag").text == "-7", FIGHT_TIME)
	assert_eq(bandit.current_hp, 24, "not applied until the countdown ends")
	await _wait_for_free()
	assert_eq(bandit.current_hp, 10)


func test_a_lethal_hit_drains_to_zero_before_the_unit_leaves() -> void:
	bandit.current_hp = 5
	battle.roll = _always(50)
	_attack_bandit()
	await _wait_for_free()
	assert_eq(window.shown_hp(CombatHpWindow.RIGHT), 0)
	assert_false(battle.level.unit_nodes.has("bandit"))


func test_an_enemy_attack_puts_the_enemy_on_the_left() -> void:
	battle.roll = _always(10)
	battle.state = Battle.State.COMBAT
	battle.execute_enemy_attack(bandit, lyn)
	assert_true(window.visible)
	assert_eq(window.get_node("%LeftName").text, bandit.unit.data.display_name)
	await _wait_for_free()
	assert_false(window.visible)
	assert_eq(window.shown_hp(CombatHpWindow.RIGHT), lyn.current_hp)
	assert_eq(window.shown_hp(CombatHpWindow.LEFT), bandit.current_hp)


func test_with_the_window_off_the_fight_resolves_as_before() -> void:
	battle.show_combat_hp = false
	battle.roll = _always(10)
	_attack_bandit()
	assert_false(window.visible)
	await _wait_for_free()
	assert_false(window.visible)
	assert_eq(bandit.current_hp, 10)


func test_a_healing_hit_heals_mid_fight_in_hp_and_window() -> void:
	# Lyn hits for 7 and heals 3: 10 -> 13, the counter's 12 -> 1, the double -> 4.
	# Healed only after the fight, the counter would have killed her.
	var sword := (GameData.get_item(&"iron_sword") as WeaponData).duplicate() as WeaponData
	sword.heal_amount = 3
	lyn.unit.inventory = Inventory.new()
	lyn.unit.inventory.add(sword)
	lyn.current_hp = 10
	battle.roll = _always(10)
	_attack_bandit()
	await _wait_for_free()
	assert_true(lyn.is_alive())
	assert_eq(lyn.current_hp, 4)
	assert_eq(window.shown_hp(CombatHpWindow.LEFT), 4, "the window counted the heals up")
