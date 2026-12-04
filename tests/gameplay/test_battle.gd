extends GutTest
## Drives Battle's player controls on test_level. Wil is made a player unit in
## this fixture so one completed Lyn action doesn't immediately start a phase.

const BattleScene: PackedScene = preload("res://gameplay/battle.tscn")
const LEVEL_PATH := "res://resources/levels/test_level.json"
const LYN_CELL := Vector2i(6, 5)

var battle: Battle
var lyn: LevelUnitState
var bandit: LevelUnitState


func before_each() -> void:
	battle = BattleScene.instantiate()
	(battle.get_node("Level") as Level).level_path = LEVEL_PATH
	battle.show_banners = false
	battle.show_combat_hp = false
	add_child_autofree(battle)
	lyn = battle.level.level_state.level_units["lyn"]
	bandit = battle.level.level_state.level_units["bandit"]
	battle.level.level_state.level_units["wil"].unit_ref.faction = UnitReference.Faction.PLAYER
	battle.turn_loop.enemy_controller.set_strategy(&"bandit", EnemyAI.Strategy.STATIONARY)


# Menus queue_free their old buttons, which only happens at the end of a frame.
# Let one pass so GUT doesn't report them as orphans.
func after_each() -> void:
	await get_tree().process_frame


func _select_lyn() -> void:
	battle.cursor.set_cell(LYN_CELL)
	battle.confirm()


# --- Free cursor -----------------------------------------------------------


func test_starts_free_on_the_first_player_unit() -> void:
	assert_eq(battle.state, Battle.State.FREE)
	assert_eq(battle.cursor.cell, LYN_CELL)
	assert_true(battle.terrain_panel.visible)
	assert_false(battle.map_menu.visible)


func test_cursor_moves_and_stays_inside_the_map() -> void:
	battle.move_cursor(Vector2i.RIGHT)
	assert_eq(battle.cursor.cell, LYN_CELL + Vector2i.RIGHT)
	for i in 50:
		battle.move_cursor(Vector2i.LEFT)
	assert_eq(battle.cursor.cell.x, battle.level.level_state.map_data.bounds().position.x)


func test_terrain_info_shows_the_rules_terrain() -> void:
	var plains := battle.terrain_info_at(LYN_CELL)
	assert_eq(plains.terrain_name, "Plains", "grass tiles follow the plains rules")
	assert_eq(plains.move_cost, 1)
	assert_eq(plains.defense, 0)
	assert_eq(plains.avoid, 0)
	var sea := battle.terrain_info_at(Vector2i(3, 5))
	assert_eq(sea.terrain_name, "Sea")
	assert_eq(sea.avoid, 10)
	assert_eq(sea.move_cost, TerrainInfo.IMPASSABLE, "foot units can't enter")
	var outside := battle.terrain_info_at(Vector2i(30, 30))
	assert_eq(outside.terrain_name, "None")
	assert_eq(outside.move_cost, TerrainInfo.IMPASSABLE)


func test_terrain_info_move_cost_is_for_the_selected_unit() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	wil.unit_ref.faction = UnitReference.Faction.PLAYER
	# Turn Wil into a flier for this check: fliers can cross the sea.
	wil.unit.data = UnitReference.fromJson("p", {"class": "pegasus_knight", "items": ["iron_lance"]}).build_unit_data()
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	assert_eq(battle.terrain_info_at(Vector2i(3, 5)).move_cost, 1)


func test_confirm_on_empty_ground_opens_the_map_menu() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	assert_eq(battle.state, Battle.State.MAP_MENU)
	assert_true(battle.map_menu.visible)
	assert_false(battle.terrain_panel.visible, "panel hides behind menus")
	battle.cancel()
	assert_eq(battle.state, Battle.State.FREE)
	assert_true(battle.terrain_panel.visible)


func test_confirm_on_an_enemy_marks_its_danger_zone() -> void:
	battle.cursor.set_cell(bandit.cell)
	battle.confirm()
	assert_eq(battle.state, Battle.State.FREE, "no map menu on an enemy")
	assert_false(battle.map_menu.visible)
	assert_null(battle.level.selected)
	assert_true(battle.danger_zone.is_marked("bandit"))
	assert_false(battle.range_overlay.marked_threat_cells.is_empty())
	battle.confirm()
	assert_false(battle.danger_zone.is_marked("bandit"), "confirm again unmarks it")
	assert_true(battle.range_overlay.marked_threat_cells.is_empty())


# --- Selecting and moving --------------------------------------------------


func test_confirm_on_a_player_unit_selects_it_and_shows_its_range() -> void:
	_select_lyn()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED)
	assert_eq(battle.level.selected.reference.id, "lyn")
	assert_true(battle.reachable.has(Vector2i(9, 5)), "three steps, mov is 5")
	assert_false(battle.reachable.has(bandit.cell), "can't stop on the enemy")
	assert_false(battle.reachable.has(Vector2i(1, 1)), "too far")


func test_arrow_follows_the_route_to_the_cursor() -> void:
	_select_lyn()
	assert_true(battle.arrow.path.is_empty(), "no arrow on the unit's own cell")
	battle.cursor.set_cell(Vector2i(8, 5))
	assert_eq(battle.arrow.path, battle.level.pathfinding.find_path(lyn, Vector2i(8, 5)),
			"a jump in range takes the shortest route")
	assert_eq(battle.arrow.path.size(), 3)
	battle.cursor.set_cell(LYN_CELL)
	assert_true(battle.arrow.path.is_empty(), "back on the unit")


func test_arrow_freezes_outside_the_range() -> void:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 5))
	battle.cursor.set_cell(Vector2i(1, 1))
	assert_eq(battle.arrow.path.size(), 3, "kept while the cursor is outside")
	battle.cursor.set_cell(Vector2i(8, 5))
	assert_eq(battle.arrow.path.size(), 3, "back on the arrow's end continues it")


func _trace(cells: Array) -> void:
	for cell in cells:
		battle.cursor.set_cell(cell)


func test_arrow_traces_the_cursor_step_by_step() -> void:
	_select_lyn()
	_trace([Vector2i(6, 4), Vector2i(7, 4), Vector2i(8, 4), Vector2i(8, 5)])
	assert_eq(battle.arrow.path, [LYN_CELL, Vector2i(6, 4), Vector2i(7, 4), Vector2i(8, 4), Vector2i(8, 5)] as Array[Vector2i],
			"the detour, not the three-cell shortest route")


func test_arrow_never_steps_onto_water() -> void:
	_select_lyn()
	_trace([Vector2i(5, 5), Vector2i(4, 5), Vector2i(3, 5)])
	assert_eq(battle.arrow.path, [LYN_CELL, Vector2i(5, 5), Vector2i(4, 5)] as Array[Vector2i],
			"the sea cell isn't added")
	assert_false(battle.reachable.has(Vector2i(3, 5)))
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED, "confirming on the water does nothing")


func test_stepping_back_onto_the_arrow_cuts_it() -> void:
	_select_lyn()
	_trace([Vector2i(6, 4), Vector2i(7, 4), Vector2i(8, 4)])
	battle.cursor.set_cell(Vector2i(6, 4))
	assert_eq(battle.arrow.path, [LYN_CELL, Vector2i(6, 4)] as Array[Vector2i])


func test_trace_over_the_budget_falls_back_to_the_shortest_route() -> void:
	_select_lyn()
	_trace([Vector2i(6, 4), Vector2i(7, 4), Vector2i(8, 4), Vector2i(8, 5), Vector2i(8, 6)])
	assert_eq(battle.arrow.path.size(), 6, "five steps, the whole budget")
	battle.cursor.set_cell(Vector2i(7, 6))
	assert_eq(battle.arrow.path, battle.level.pathfinding.find_path(lyn, Vector2i(7, 6)),
			"a sixth step won't fit, so the arrow is rebuilt")


func test_trace_may_pass_an_ally_but_not_stop_on_it() -> void:
	var wil_cell := Vector2i(6, 7)
	_select_lyn()
	_trace([Vector2i(6, 6), wil_cell])
	assert_eq(battle.arrow.path.size(), 3, "allies can be walked through")
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED, "but not stopped on")
	battle.cursor.set_cell(Vector2i(6, 8))
	assert_eq(battle.arrow.path.size(), 4)


func test_trace_cannot_enter_an_enemy_cell() -> void:
	bandit.cell = Vector2i(7, 5)
	_select_lyn()
	battle.cursor.set_cell(Vector2i(7, 5))
	assert_true(battle.arrow.path.is_empty(), "no route ends on an enemy")


func test_confirm_walks_the_traced_route() -> void:
	_select_lyn()
	_trace([Vector2i(6, 4), Vector2i(7, 4), Vector2i(8, 4), Vector2i(8, 5)])
	battle.confirm()
	assert_eq(battle.state, Battle.State.MOVING)
	await wait_seconds(Level.STEP_TIME * 4 + 0.3)
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_eq(lyn.cell, Vector2i(8, 5))
	assert_eq(lyn.facing, Vector2i.DOWN, "the last step of the detour came down from (8, 4)")


func test_arrow_clears_on_cancel_and_on_move() -> void:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 5))
	battle.cancel()
	assert_true(battle.arrow.path.is_empty(), "cancel")
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 5))
	assert_eq(battle.arrow.path.size(), 3)
	battle.confirm()
	assert_true(battle.arrow.path.is_empty(), "gone as soon as the move starts")
	await wait_seconds(Level.STEP_TIME * 2 + 0.2)
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_true(battle.arrow.path.is_empty(), "still gone in the unit menu")


func test_cancel_deselects() -> void:
	_select_lyn()
	battle.cancel()
	assert_eq(battle.state, Battle.State.FREE)
	assert_null(battle.level.selected)
	assert_true(battle.reachable.is_empty())


func test_confirm_outside_the_range_does_nothing() -> void:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(1, 1))
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED)
	assert_eq(lyn.cell, LYN_CELL)


func test_confirm_in_range_walks_then_opens_the_unit_menu() -> void:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 5))
	battle.confirm()
	assert_eq(battle.state, Battle.State.MOVING)
	await wait_seconds(Level.STEP_TIME * 2 + 0.2)
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_true(battle.unit_menu.visible)
	assert_eq(battle.unit_menu.options, [&"item", &"status", &"wait"] as Array[StringName], "no enemy next to (8, 5)")
	assert_eq(lyn.cell, Vector2i(8, 5))
	assert_true(lyn.has_moved)
	assert_eq(battle.cursor.cell, Vector2i(8, 5))


func test_cancel_in_the_unit_menu_undoes_the_move() -> void:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 5))
	battle.confirm()
	await wait_seconds(Level.STEP_TIME * 2 + 0.2)
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED)
	assert_eq(lyn.cell, LYN_CELL)
	assert_false(lyn.has_moved)
	assert_almost_eq(battle.level.unit_nodes["lyn"].global_position,
			battle.level.cell_center(LYN_CELL), Vector2(0.01, 0.01))
	assert_eq(battle.cursor.cell, LYN_CELL)
	assert_true(battle.reachable.has(Vector2i(9, 5)), "range is back")


func test_confirm_on_own_cell_opens_the_unit_menu_without_moving() -> void:
	_select_lyn()
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_eq(lyn.cell, LYN_CELL)


func test_unit_key_opens_the_unit_menu_in_place() -> void:
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_eq(battle.level.selected.reference.id, "lyn")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED, "cancel backs out one step")
	battle.cancel()
	battle.cursor.set_cell(bandit.cell)
	battle.act_in_place()
	assert_eq(battle.state, Battle.State.FREE, "the unit key ignores enemies")


# --- Acting ----------------------------------------------------------------


func test_wait_spends_the_unit() -> void:
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"wait")
	assert_eq(battle.state, Battle.State.FREE)
	assert_true(lyn.has_acted)
	assert_eq(battle.level.unit_nodes["lyn"].modulate, Level.ACTED_TINT)
	_select_lyn()
	assert_eq(battle.state, Battle.State.MAP_MENU, "an acted unit can't be selected again")


func test_attack_is_offered_only_next_to_an_enemy() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	_select_lyn()
	battle.confirm()
	assert_eq(battle.unit_menu.options, [&"attack", &"item", &"status", &"wait"] as Array[StringName])


func test_attack_shows_the_forecast_on_the_target() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.state, Battle.State.TARGETING)
	assert_true(battle.forecast.visible)
	assert_eq(battle.cursor.cell, bandit.cell)
	assert_false(battle.terrain_panel.visible)


## Attack animations are 4 frames at 10 fps per strike, plus a fade on a kill.
const FIGHT_TIME := 2.5


func _always(value: int) -> Callable:
	return func() -> int: return value


func test_confirming_the_forecast_plays_the_fight_and_spends_the_unit() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	# A roll of 10 hits both sides: lyn's Iron Sword (7 damage, doubles) and the
	# bandit's Iron Axe (12 damage); see test_combat.gd for the numbers.
	battle.roll = _always(10)
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	# The panel closes itself before emitting; do the same here.
	battle.forecast.close()
	battle.forecast.confirmed.emit()
	assert_eq(battle.state, Battle.State.COMBAT)
	assert_true(battle.attack_cells.is_empty(), "red squares go away once the fight starts")
	await wait_seconds(FIGHT_TIME)
	assert_eq(battle.state, Battle.State.FREE)
	assert_true(lyn.has_acted)
	assert_eq(lyn.current_hp, 4, "bandit's counter landed: 16 - 12")
	assert_eq(bandit.current_hp, 10, "lyn hit twice: 24 - 7 - 7")
	assert_eq(battle.level.unit_nodes["lyn"].animation, &"idle_side")


func test_a_unit_at_zero_hp_leaves_the_map() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	bandit.current_hp = 5
	battle.roll = _always(50)
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.forecast.confirmed.emit()
	await wait_seconds(FIGHT_TIME)
	assert_false(bandit.is_alive())
	assert_false(battle.level.unit_nodes.has("bandit"))
	assert_null(battle.level.unit_at(bandit.cell))
	assert_eq(lyn.current_hp, 16, "the bandit fell before it could counter")
	assert_true(lyn.has_acted)


func test_the_attacker_can_fall_too() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	lyn.current_hp = 5
	battle.roll = _always(10)
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.forecast.confirmed.emit()
	await wait_seconds(FIGHT_TIME)
	assert_false(lyn.is_alive())
	assert_false(battle.level.unit_nodes.has("lyn"))
	assert_null(battle.level.selected)
	assert_eq(battle.state, Battle.State.FREE)
	assert_eq(bandit.current_hp, 17, "24 - 7 before the counter")


func test_diagonal_ranged_attack_faces_a_straight_direction() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	wil.unit_ref.faction = UnitReference.Faction.PLAYER
	bandit.cell = wil.cell + Vector2i(-1, 1)  # down-left, 2 tiles away
	battle.roll = _always(10)
	battle.cursor.set_cell(wil.cell)
	battle.act_in_place()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.forecast.close()
	battle.forecast.confirmed.emit()
	await wait_seconds(FIGHT_TIME)
	assert_eq(wil.facing, Vector2i.LEFT, "faces the target's side, not a diagonal")
	assert_true(battle.level.unit_nodes["wil"].flip_h, "the side view is mirrored to face left")


func test_strike_direction_prefers_the_horizontal() -> void:
	assert_eq(Battle.strike_direction(Vector2i(-1, 1)), Vector2i.LEFT)
	assert_eq(Battle.strike_direction(Vector2i(2, -1)), Vector2i.RIGHT)
	assert_eq(Battle.strike_direction(Vector2i(0, -2)), Vector2i.UP)
	assert_eq(Battle.strike_direction(Vector2i(0, 1)), Vector2i.DOWN)


func test_an_archer_attacks_from_two_tiles() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	wil.unit_ref.faction = UnitReference.Faction.PLAYER
	bandit.cell = wil.cell + Vector2i(2, 0)
	battle.cursor.set_cell(wil.cell)
	battle.act_in_place()
	assert_eq(battle.unit_menu.options, [&"attack", &"item", &"status", &"wait"] as Array[StringName])
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.cursor.cell, bandit.cell)
	assert_true(battle.attack_cells.has(wil.cell + Vector2i(2, 0)))
	assert_false(battle.attack_cells.has(wil.cell + Vector2i(1, 0)), "a bow can't reach the next cell")


func test_no_attack_option_when_the_weapon_cant_reach() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	wil.unit_ref.faction = UnitReference.Faction.PLAYER
	bandit.cell = wil.cell + Vector2i(1, 0)
	battle.cursor.set_cell(wil.cell)
	battle.act_in_place()
	assert_eq(battle.unit_menu.options, [&"item", &"status", &"wait"] as Array[StringName], "too close for the bow")


# --- Item hooks (for the Item menu Spencer will build) --------------------------
# Lyn carries an Iron Sword (slot 0) and a Vulnerary (slot 1).


func _lyn_in_unit_menu() -> void:
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_eq(battle.state, Battle.State.UNIT_MENU)


func test_selected_unit_items_describes_the_selected_unit() -> void:
	assert_null(battle.selected_unit_items(), "nothing selected")
	_lyn_in_unit_menu()
	var info := battle.selected_unit_items()
	assert_eq(info.unit_name, "Lyn")
	assert_eq(info.items.size(), 2)


func test_using_a_vulnerary_heals_and_ends_the_action() -> void:
	lyn.current_hp = 5
	_lyn_in_unit_menu()
	assert_true(battle.use_item(1))
	assert_eq(lyn.current_hp, 15)
	assert_eq(lyn.unit.inventory.get_item(1).uses_left, 2)
	assert_eq(battle.state, Battle.State.COMBAT, "input waits while the heal shows")
	await battle.heal_effects_finished()
	assert_true(lyn.has_acted, "using an item ends the unit's action, as in FE")
	assert_eq(battle.state, Battle.State.FREE)


func test_using_an_item_at_full_hp_is_refused() -> void:
	_lyn_in_unit_menu()
	assert_false(battle.use_item(1))
	assert_false(lyn.has_acted)
	assert_eq(battle.state, Battle.State.UNIT_MENU)


func test_using_a_weapon_is_refused() -> void:
	lyn.current_hp = 5
	_lyn_in_unit_menu()
	assert_false(battle.use_item(0))
	assert_false(lyn.has_acted)


func test_equipping_keeps_the_action_and_refreshes_targets() -> void:
	lyn.unit.inventory.add(GameData.get_item(&"steel_sword"))
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	_lyn_in_unit_menu()
	assert_true(battle.equip_item(2))
	assert_eq(lyn.unit.equipped_weapon(), GameData.get_item(&"steel_sword"))
	assert_false(lyn.has_acted, "equipping doesn't end the action")
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_eq(battle.unit_menu.options, [&"attack", &"item", &"status", &"wait"] as Array[StringName])


func test_equipping_a_consumable_is_refused() -> void:
	_lyn_in_unit_menu()
	assert_false(battle.equip_item(1))


func test_item_hooks_need_a_unit_in_the_unit_menu() -> void:
	lyn.current_hp = 5
	assert_false(battle.use_item(1), "nothing selected")
	assert_false(battle.equip_item(0))
	assert_eq(lyn.current_hp, 5)


# --- Item menu -----------------------------------------------------------------


func _lyn_in_item_menu() -> void:
	_lyn_in_unit_menu()
	_press_item()
	assert_eq(battle.state, Battle.State.ITEM_MENU)


## Presses the unit menu's Item button, which closes the unit menu as a real press does.
func _press_item() -> void:
	(battle.unit_menu.get_node("%Options/Item") as Button).pressed.emit()


func test_no_item_option_with_an_empty_inventory() -> void:
	lyn.unit.inventory.remove_at(1)
	lyn.unit.inventory.remove_at(0)
	_lyn_in_unit_menu()
	assert_eq(battle.unit_menu.options, [&"status", &"wait"] as Array[StringName])


func test_item_opens_the_item_menu() -> void:
	_lyn_in_item_menu()
	assert_true(battle.item_menu.visible)
	assert_false(battle.unit_menu.visible)
	assert_false(battle.terrain_panel.visible, "panel hides behind menus")


func test_cancel_in_the_item_menu_goes_back_to_the_unit_menu_without_undoing_the_move() -> void:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 5))
	battle.confirm()
	await wait_seconds(Level.STEP_TIME * 2 + 0.2)
	_press_item()
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_false(battle.item_menu.visible)
	assert_true(battle.unit_menu.visible)
	assert_eq(lyn.cell, Vector2i(8, 5), "still where it moved")


func test_equip_from_the_item_menu_stays_in_the_item_menu() -> void:
	lyn.unit.inventory.add(GameData.get_item(&"steel_sword"))
	_lyn_in_item_menu()
	battle.item_menu.action_chosen.emit(&"equip", 2)
	assert_eq(battle.state, Battle.State.ITEM_MENU)
	assert_true(battle.item_menu.visible)
	assert_eq(lyn.unit.equipped_weapon(), GameData.get_item(&"steel_sword"))
	var first_row := battle.item_menu.get_node("%Rows").get_child(0)
	assert_eq((first_row.get_node("Columns/ItemName") as Label).text, "Steel Sword", "new weapon on top")
	assert_false(lyn.has_acted)


func test_use_from_the_item_menu_ends_the_action() -> void:
	lyn.current_hp = 5
	_lyn_in_item_menu()
	battle.item_menu.action_chosen.emit(&"use", 1)
	assert_eq(lyn.current_hp, 15)
	await battle.heal_effects_finished()
	assert_true(lyn.has_acted)
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(battle.item_menu.visible)
	assert_false(battle.unit_menu.visible)


func test_a_refused_use_keeps_the_item_menu_open() -> void:
	_lyn_in_item_menu()
	battle.item_menu.action_chosen.emit(&"use", 1)
	assert_eq(battle.state, Battle.State.ITEM_MENU, "full HP: nothing happens")
	assert_true(battle.item_menu.visible)
	assert_false(lyn.has_acted)


func test_attack_marks_the_cells_in_range_red() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	_select_lyn()
	battle.confirm()
	assert_true(battle.attack_cells.is_empty(), "nothing marked until Attack is picked")
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.attack_cells.size(), 4, "the four neighbours")
	for offset in Pathfinding.NEIGHBOURS:
		assert_true(battle.attack_cells.has(LYN_CELL + offset))
	assert_false(battle.attack_cells.has(LYN_CELL))
	battle.cancel()
	assert_true(battle.attack_cells.is_empty(), "cleared on the way back to the unit menu")


func test_attack_range_stops_at_the_map_edge() -> void:
	var bounds := battle.level.level_state.map_data.bounds()
	lyn.cell = bounds.position
	battle.level.place_unit(battle.level.unit_nodes["lyn"], bounds.position)
	bandit.cell = bounds.position + Vector2i.RIGHT
	battle.cursor.set_cell(bounds.position)
	battle.confirm()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.attack_cells.size(), 2, "only right and down are on the map")


func test_cancelling_the_forecast_returns_to_the_unit_menu() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_true(battle.unit_menu.visible)
	assert_eq(battle.cursor.cell, LYN_CELL)


func test_arrows_cycle_between_targets() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	var brigand := LevelUnitState.from_reference(bandit.unit_ref)
	brigand.cell = LYN_CELL + Vector2i.DOWN
	battle.level.level_state.level_units["brigand"] = brigand
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.cursor.cell, bandit.cell, "clockwise from above: right comes first")
	battle._cycle_target(1)
	assert_eq(battle.cursor.cell, brigand.cell)
	battle._cycle_target(1)
	assert_eq(battle.cursor.cell, bandit.cell, "wraps around")


func test_hovering_another_target_switches_the_forecast() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	var brigand := LevelUnitState.from_reference(bandit.unit_ref)
	brigand.cell = LYN_CELL + Vector2i.DOWN
	battle.level.level_state.level_units["brigand"] = brigand
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.point_at_target(brigand.cell)
	assert_eq(battle.cursor.cell, brigand.cell)
	assert_eq(battle.targets[battle.target_index], brigand)
	battle.point_at_target(LYN_CELL + Vector2i.UP)
	assert_eq(battle.cursor.cell, brigand.cell, "not a target: nothing changes")


func test_left_click_anywhere_confirms_the_forecast() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	battle.roll = _always(10)
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	battle._unhandled_input(click)
	assert_eq(battle.state, Battle.State.COMBAT)
	assert_false(battle.forecast.visible)
	await wait_seconds(FIGHT_TIME)
	assert_true(lyn.has_acted)


func test_the_forecast_stays_top_left() -> void:
	# The bandit is on the left half, which used to flip the panel right.
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.forecast.anchor_left, 0.0)
	assert_eq(battle.forecast.anchor_right, 0.0)


func test_the_terrain_panel_stays_bottom_left() -> void:
	battle.cursor.set_cell(Vector2i(1, 1))
	assert_eq(battle.terrain_panel.anchor_left, 0.0, "cursor on the left half")
	assert_eq(battle.terrain_panel.anchor_top, 1.0)


# --- Unit panel and status screen ---------------------------------------------
# Wil (6, 7) is a player unit in this fixture, so the player side is Lyn and Wil.


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	battle._unhandled_input(event)


func test_the_unit_panel_shows_the_unit_under_the_cursor() -> void:
	battle.cursor.set_cell(LYN_CELL)
	assert_true(battle.unit_panel.visible)
	assert_eq((battle.unit_panel.get_node("%UnitName") as Label).text, "Lyn")
	assert_eq(battle.unit_panel.theme_type_variation, &"UnitPanelPlayer")
	battle.cursor.set_cell(bandit.cell)
	assert_eq(battle.unit_panel.theme_type_variation, &"UnitPanelEnemy", "enemies show too")
	battle.cursor.set_cell(LYN_CELL + Vector2i.UP)
	assert_true(battle.unit_panel.visible, "nobody there: keeps the last unit")
	assert_eq((battle.unit_panel.get_node("%UnitName") as Label).text, "Bandit")


func test_the_unit_panel_sits_in_the_top_corner_away_from_the_cursor() -> void:
	var bounds := battle.level.level_state.map_data.bounds()
	var left := Vector2i(bounds.position.x, LYN_CELL.y)
	var right := Vector2i(bounds.end.x - 1, LYN_CELL.y)
	battle.cursor.set_cell(LYN_CELL)
	battle.cursor.set_cell(left)
	assert_eq(battle.unit_panel.anchor_left, 1.0, "cursor on the left: panel top-right")
	assert_eq(battle.objective_panel.anchor_left, 0.0, "objective moves to the top-left")
	battle.cursor.set_cell(right)
	assert_eq(battle.unit_panel.anchor_left, 0.0, "cursor on the right: panel top-left")
	assert_eq(battle.objective_panel.anchor_left, 1.0, "objective back top-right")
	assert_eq(battle.unit_panel.anchor_top, 0.0)


func test_the_unit_panel_hides_during_the_enemy_phase() -> void:
	battle.cursor.set_cell(LYN_CELL)
	battle.turn_loop.phase = TurnLoop.Phase.ENEMY
	battle.turn_loop.phase_changed.emit(TurnLoop.Phase.ENEMY)
	assert_false(battle.unit_panel.visible)
	battle.turn_loop.phase = TurnLoop.Phase.PLAYER
	battle.turn_loop.phase_changed.emit(TurnLoop.Phase.PLAYER)
	assert_true(battle.unit_panel.visible, "back for the player phase")


func test_the_unit_panel_forgets_a_unit_that_fell() -> void:
	battle.cursor.set_cell(bandit.cell)
	battle.level.remove_unit(battle.level.unit_nodes["bandit"])
	battle.cursor.set_cell(LYN_CELL + Vector2i.UP)
	assert_false(battle.unit_panel.visible)


func test_the_unit_panel_hides_behind_menus() -> void:
	_lyn_in_unit_menu()
	assert_false(battle.unit_panel.visible)


func test_the_unit_panel_shows_while_choosing_a_destination() -> void:
	_select_lyn()
	battle.cursor.set_cell(bandit.cell)
	assert_true(battle.unit_panel.visible)
	assert_eq((battle.unit_panel.get_node("%UnitName") as Label).text, "Bandit")


func test_the_status_key_opens_the_status_screen() -> void:
	battle.cursor.set_cell(bandit.cell)
	_press(&"status")
	assert_eq(battle.state, Battle.State.STATUS)
	assert_true(battle.status_screen.visible)
	assert_true(battle.status_screen.can_cycle)
	assert_false(battle.unit_panel.visible)
	assert_false(battle.terrain_panel.visible)


func test_the_status_key_on_empty_ground_does_nothing() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.UP)
	_press(&"status")
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(battle.status_screen.visible)


func test_status_cycles_within_the_faction_and_closing_moves_the_cursor() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	battle.cursor.set_cell(LYN_CELL)
	battle.open_status(battle.level.unit_nodes["lyn"], true)
	battle.status_screen.cycle_requested.emit(1)
	assert_eq(battle.status_unit.state, wil)
	battle.status_screen.cycle_requested.emit(1)
	assert_eq(battle.status_unit.state, lyn, "wraps around, skipping the bandit")
	battle.status_screen.cycle_requested.emit(-1)
	battle.cancel()
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(battle.status_screen.visible)
	assert_eq(battle.cursor.cell, wil.cell)
	assert_true(battle.unit_panel.visible)


func test_right_click_on_a_unit_opens_status_when_nothing_is_selected() -> void:
	battle.cursor.set_cell(LYN_CELL)
	battle.right_click(bandit.cell)
	assert_eq(battle.state, Battle.State.STATUS)
	assert_eq(battle.status_unit.state, bandit)


func test_right_click_still_cancels_a_selection() -> void:
	_select_lyn()
	battle.right_click(LYN_CELL)
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(battle.status_screen.visible)


func test_status_from_the_unit_menu_returns_to_it() -> void:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 5))
	battle.confirm()
	await wait_seconds(Level.STEP_TIME * 2 + 0.2)
	battle.unit_menu.option_selected.emit(&"status")
	assert_eq(battle.state, Battle.State.STATUS)
	assert_false(battle.status_screen.can_cycle)
	battle.status_screen.closed.emit()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_true(battle.unit_menu.visible)
	assert_eq(lyn.cell, Vector2i(8, 5), "the move is kept")


# --- Map menu --------------------------------------------------------------


func test_the_map_menu_is_top_left() -> void:
	assert_eq(battle.map_menu.anchor_left, 0.0)
	assert_eq(battle.map_menu.anchor_right, 0.0)
	assert_eq(battle.map_menu.position, battle.unit_menu.position, "same spot as the unit menu")


func test_end_turn_refreshes_every_unit() -> void:
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"wait")
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"end")
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(lyn.has_acted)
	assert_false(lyn.has_moved)
	assert_eq(battle.level.unit_nodes["lyn"].modulate, Color.WHITE)


func test_the_map_menu_offers_only_what_works() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	assert_eq(battle.map_menu.options, [&"status", &"stat_guide", &"danger_zone", &"retry", &"quit", &"end"] as Array[StringName])


func test_map_menu_stat_guide_opens_and_closes_back_to_the_map() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"stat_guide")
	assert_eq(battle.state, Battle.State.STAT_GUIDE)
	assert_true(battle.stat_guide.visible)
	assert_false(battle.terrain_panel.visible, "the panels step aside")
	battle.cancel()
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(battle.stat_guide.visible)


func test_the_stat_guide_covers_every_stat() -> void:
	assert_eq(StatGuide.ROWS.size(), Stats.FIELDS.size())


func test_retry_asks_first_and_backing_out_returns_to_the_map_menu() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"retry")
	assert_eq(battle.state, Battle.State.RETRY_CONFIRM)
	assert_true(battle.retry_menu.visible)
	assert_eq(battle.retry_menu.options[0], &"back", "the safe choice is under the cursor")
	battle.cancel()
	assert_eq(battle.state, Battle.State.MAP_MENU)
	assert_false(battle.retry_menu.visible)
	assert_true(battle.map_menu.visible)


func test_confirming_retry_ends_the_battle_as_not_won() -> void:
	var results: Array[bool] = []
	# A listener, as GameFlow would be; without one retry() reloads the scene.
	battle.ended.connect(func(won: bool) -> void: results.append(won))
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"retry")
	battle.retry_menu.option_selected.emit(&"retry")
	assert_eq(results, [false] as Array[bool])


func test_quit_asks_first_and_backing_out_returns_to_the_map_menu() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"quit")
	assert_eq(battle.state, Battle.State.QUIT_CONFIRM)
	assert_true(battle.retry_menu.visible)
	assert_eq(battle.retry_menu.options, [&"back", &"quit"] as Array[StringName],
			"the safe choice is under the cursor")
	battle.cancel()
	assert_eq(battle.state, Battle.State.MAP_MENU)
	assert_false(battle.retry_menu.visible)


func test_confirming_quit_asks_to_go_to_the_title() -> void:
	watch_signals(battle)
	var results: Array[bool] = []
	battle.ended.connect(func(won: bool) -> void: results.append(won))
	# A listener, as GameFlow would be; without one the game closes.
	battle.quit_requested.connect(func() -> void: pass)
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"quit")
	battle.retry_menu.option_selected.emit(&"quit")
	assert_signal_emit_count(battle, "quit_requested", 1)
	assert_eq(results, [] as Array[bool], "quitting isn't a win or a loss")


func test_retry_after_backing_out_of_quit_still_offers_retry() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"quit")
	battle.cancel()
	battle.map_menu.option_selected.emit(&"retry")
	assert_eq(battle.retry_menu.options, [&"back", &"retry"] as Array[StringName])


func test_map_menu_status_shows_the_chapter_and_closes_back_to_the_map() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.confirm()
	battle.map_menu.option_selected.emit(&"status")
	assert_eq(battle.state, Battle.State.CHAPTER_STATUS)
	assert_true(battle.chapter_status.visible)
	assert_false(battle.terrain_panel.visible, "the panels step aside")
	battle.cancel()
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(battle.chapter_status.visible)
	assert_false(lyn.has_acted)


# --- Hover ranges ------------------------------------------------------------
# The fixture makes the bandit Stationary; tests that need it to move set it
# back to Aggressive.


func _overlay() -> RangeOverlay:
	return battle.range_overlay


func _ranges(unit: LevelUnitState, stays_put := false) -> UnitRanges:
	return UnitRanges.compute(battle.level.pathfinding, unit,
			battle.level.level_state.map_data.bounds(), stays_put)


func _make_bandit_aggressive() -> void:
	battle.turn_loop.enemy_controller.set_strategy(&"bandit", EnemyAI.Strategy.AGGRESSIVE)


func _ally_wil() -> LevelUnitState:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	wil.unit_ref.faction = UnitReference.Faction.ALLY  # the fixture made it a player unit
	return wil


func test_hovering_an_aggressive_enemy_shows_its_move_and_attack_range() -> void:
	_make_bandit_aggressive()
	battle.cursor.set_cell(bandit.cell)
	var expected := _ranges(bandit)
	assert_true(_overlay().move_cells.size() > 1)
	assert_eq(_overlay().move_cells, expected.move_cells)
	assert_eq(_overlay().attack_cells, expected.attack_cells)


func test_hovering_a_stationary_enemy_shows_only_where_it_stands() -> void:
	battle.cursor.set_cell(bandit.cell)
	assert_eq(_overlay().move_cells, {bandit.cell: true}, "it never moves")
	assert_eq(_overlay().attack_cells.size(), 4, "just its Iron Axe's reach")


func test_the_cursor_starts_on_lyn_showing_her_range() -> void:
	assert_eq(_overlay().move_cells, _ranges(lyn).move_cells, "no cursor move needed")
	assert_eq(_overlay().attack_cells, _ranges(lyn).attack_cells)


func test_hovering_a_player_unit_that_can_act_shows_its_range() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.RIGHT)
	battle.cursor.set_cell(LYN_CELL)
	assert_eq(_overlay().move_cells, _ranges(lyn).move_cells)
	assert_eq(_overlay().attack_cells, _ranges(lyn).attack_cells)


func test_hovering_a_player_unit_that_has_acted_shows_nothing() -> void:
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"wait")
	assert_eq(battle.cursor.cell, LYN_CELL)
	assert_true(_overlay().move_cells.is_empty())
	assert_true(_overlay().attack_cells.is_empty())


func test_hovering_an_ally_shows_its_range() -> void:
	var wil := _ally_wil()
	battle.cursor.set_cell(wil.cell)
	assert_eq(_overlay().move_cells, _ranges(wil).move_cells)
	assert_false(_overlay().attack_cells.is_empty())


func test_hovering_empty_ground_clears_the_range() -> void:
	battle.cursor.set_cell(bandit.cell)
	battle.cursor.set_cell(LYN_CELL + Vector2i.DOWN)
	assert_true(_overlay().move_cells.is_empty())
	assert_true(_overlay().attack_cells.is_empty())


func test_redrawing_the_selection_in_free_leaves_the_hover_alone() -> void:
	battle.cursor.set_cell(bandit.cell)
	battle._redraw_selection()
	assert_eq(_overlay().move_cells, {bandit.cell: true})


# --- Hover redraws and the selected unit's own range --------------------------


func test_moving_the_cursor_while_selected_keeps_the_selected_range() -> void:
	_select_lyn()
	battle.cursor.set_cell(bandit.cell)
	assert_eq(_overlay().move_cells, battle.reachable, "the bandit's hover doesn't replace lyn's blue")


func test_selecting_a_unit_shows_its_red_fringe() -> void:
	_select_lyn()
	assert_false(battle.selected_fringe.is_empty())
	assert_eq(battle.selected_fringe, _ranges(lyn).attack_cells)
	assert_eq(_overlay().attack_cells, battle.selected_fringe)
	assert_true(battle.attack_cells.is_empty(), "targeting cells only come with Attack")


func test_targeting_draws_the_attack_cells_after_the_cursor_moves() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.cursor.cell, bandit.cell, "the forecast moved the cursor")
	assert_eq(_overlay().attack_cells, battle.attack_cells)


func test_after_a_move_the_unit_menu_shows_no_fringe() -> void:
	bandit.cell = Vector2i(9, 4)
	_select_lyn()
	battle.cursor.set_cell(Vector2i(8, 4))
	battle.confirm()
	await wait_seconds(Level.STEP_TIME * 3 + 0.3)
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_true(battle.selected_fringe.is_empty())
	assert_true(_overlay().attack_cells.is_empty(), "no red around the cell lyn left")
	battle.unit_menu.option_selected.emit(&"attack")
	assert_false(_overlay().attack_cells.is_empty())
	battle.forecast.close()
	battle.forecast.cancelled.emit()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_true(_overlay().attack_cells.is_empty(), "back from the forecast: still no red")


func test_cancelling_a_selection_shows_the_hover_again() -> void:
	_select_lyn()
	battle.cancel()
	assert_eq(battle.state, Battle.State.FREE)
	assert_eq(battle.cursor.cell, LYN_CELL)
	assert_eq(_overlay().move_cells, _ranges(lyn).move_cells, "without moving the cursor")
	assert_eq(_overlay().attack_cells, _ranges(lyn).attack_cells)


func test_opening_the_map_menu_clears_the_hover() -> void:
	var wil := _ally_wil()
	battle.cursor.set_cell(wil.cell)
	assert_false(_overlay().move_cells.is_empty())
	battle.confirm()
	assert_eq(battle.state, Battle.State.MAP_MENU)
	assert_true(_overlay().move_cells.is_empty())
	assert_true(_overlay().attack_cells.is_empty())


func test_ending_the_turn_on_an_ally_shows_no_range_in_the_enemy_phase() -> void:
	var wil := _ally_wil()
	battle.cursor.set_cell(wil.cell)
	var seen := {"enemy_phase_cells": -1}
	battle.turn_loop.phase_changed.connect(func(phase: TurnLoop.Phase) -> void:
		if phase == TurnLoop.Phase.ENEMY:
			seen["enemy_phase_cells"] = _overlay().move_cells.size() + _overlay().attack_cells.size())
	battle.confirm()
	battle.map_menu.option_selected.emit(&"end")
	assert_eq(seen["enemy_phase_cells"], 0, "the ally's range is gone while enemies act")


# --- Danger zone ---------------------------------------------------------------


func test_the_danger_zone_starts_off() -> void:
	assert_false(battle.danger_zone.enabled)
	assert_true(_overlay().threat_cells.is_empty())


func test_the_danger_zone_key_toggles_every_enemys_threat() -> void:
	_press(&"danger_zone")
	assert_true(battle.danger_zone.enabled)
	assert_eq(_overlay().threat_cells, _ranges(bandit, true).threat_cells, "the Stationary bandit's reach")
	_press(&"danger_zone")
	assert_false(battle.danger_zone.enabled)
	assert_true(_overlay().threat_cells.is_empty())


func test_the_map_menu_toggles_the_danger_zone() -> void:
	battle.cursor.set_cell(LYN_CELL + Vector2i.DOWN)
	battle.confirm()
	assert_true(battle.map_menu.options.has(&"danger_zone"))
	battle.map_menu.option_selected.emit(&"danger_zone")
	assert_eq(battle.state, Battle.State.FREE)
	assert_true(battle.danger_zone.enabled)
	assert_false(_overlay().threat_cells.is_empty())


func test_the_preview_follows_a_projected_move_and_cancel_reverts_it() -> void:
	_make_bandit_aggressive()
	bandit.unit.stats.movement = 1
	_press(&"danger_zone")
	assert_true(_overlay().threat_cells.has(Vector2i(8, 5)), "via (9, 5)")
	_select_lyn()
	battle.cursor.set_cell(Vector2i(9, 5))
	battle.confirm()
	await wait_seconds(Level.STEP_TIME * 3 + 0.3)
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_false(_overlay().threat_cells.has(Vector2i(8, 5)), "lyn on (9, 5) blocks the bandit")
	battle.cancel()
	assert_eq(lyn.cell, LYN_CELL)
	assert_true(_overlay().threat_cells.has(Vector2i(8, 5)), "cancel puts the zone back")


func test_waiting_makes_the_preview_final() -> void:
	_make_bandit_aggressive()
	bandit.unit.stats.movement = 1
	_press(&"danger_zone")
	_select_lyn()
	battle.cursor.set_cell(Vector2i(9, 5))
	battle.confirm()
	await wait_seconds(Level.STEP_TIME * 3 + 0.3)
	battle.unit_menu.option_selected.emit(&"wait")
	assert_eq(battle.state, Battle.State.FREE)
	assert_false(_overlay().threat_cells.has(Vector2i(8, 5)))


func test_the_danger_zone_hides_in_the_enemy_phase_and_comes_back() -> void:
	_press(&"danger_zone")
	battle.cursor.set_cell(bandit.cell)
	battle.confirm()  # marks the bandit
	assert_false(_overlay().marked_threat_cells.is_empty())
	# turn_loop.phase is left alone: the refresh must go by the phase it's given.
	battle.turn_loop.phase_changed.emit(TurnLoop.Phase.ENEMY)
	assert_true(_overlay().threat_cells.is_empty())
	assert_true(_overlay().marked_threat_cells.is_empty())
	assert_true(_overlay().move_cells.is_empty(), "no hover either")
	battle.turn_loop.phase_changed.emit(TurnLoop.Phase.PLAYER)
	assert_true(battle.danger_zone.enabled)
	assert_true(battle.danger_zone.is_marked("bandit"), "marks survive the enemy phase")
	assert_false(_overlay().marked_threat_cells.is_empty())


func test_a_killed_marked_enemy_loses_its_zone() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	bandit.current_hp = 1
	battle.roll = _always(10)
	battle.cursor.set_cell(bandit.cell)
	battle.confirm()  # marks the bandit
	assert_true(battle.danger_zone.is_marked("bandit"))
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.forecast.close()
	battle.forecast.confirmed.emit()
	await wait_seconds(FIGHT_TIME)
	assert_false(bandit.is_alive())
	assert_false(battle.danger_zone.is_marked("bandit"))
	assert_true(_overlay().marked_threat_cells.is_empty())


# --- Doors ----------------------------------------------------------------------


func _door_at(cell: Vector2i) -> void:
	battle.level.level_state.map_data.doors.append(cell)
	battle.level.repaint_walls()


func test_open_is_offered_next_to_a_closed_door() -> void:
	_door_at(LYN_CELL + Vector2i.UP)
	_lyn_in_unit_menu()
	assert_true(battle.unit_menu.options.has(&"open"))


func test_open_is_not_offered_diagonally_or_for_an_open_door() -> void:
	_door_at(LYN_CELL + Vector2i(1, 1))
	_door_at(LYN_CELL + Vector2i.UP)
	battle.level.open_door(LYN_CELL + Vector2i.UP)
	_lyn_in_unit_menu()
	assert_false(battle.unit_menu.options.has(&"open"))


func test_choosing_open_opens_the_door_and_ends_the_action() -> void:
	var door := LYN_CELL + Vector2i.UP
	_door_at(door)
	_lyn_in_unit_menu()
	battle.unit_menu.option_selected.emit(&"open")
	assert_false(battle.level.level_state.map_data.is_closed_door(door))
	assert_ne(battle.level.pathfinding.terrain_at(door), GameData.get_terrain(&"door"))
	assert_true(lyn.has_acted)
	assert_eq(battle.state, Battle.State.FREE)
	assert_eq(battle.sound_effects.stream, Battle.DOOR_SFX, "with the click")


# --- Chests -----------------------------------------------------------------------


const CHEST_CELL := LYN_CELL + Vector2i.UP


## A chest on the cell above Lyn.
func _chest_by_lyn(item_id := "vulnerary") -> void:
	battle.level.level_state.map_data.chests[CHEST_CELL] = item_id
	battle.level.pathfinding.rebuild()
	battle.level.repaint_walls()


func test_chest_is_offered_next_to_a_closed_chest() -> void:
	_chest_by_lyn()
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_true(battle.unit_menu.options.has(&"chest"))


func test_a_chest_blocks_movement() -> void:
	_chest_by_lyn()
	assert_false(battle.level.pathfinding.is_passable(lyn, CHEST_CELL))
	_select_lyn()
	assert_false(battle.reachable.has(CHEST_CELL))


func test_chest_is_not_offered_away_from_a_chest() -> void:
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_false(battle.unit_menu.options.has(&"chest"))


func test_chest_is_not_offered_with_a_full_inventory() -> void:
	_chest_by_lyn()
	while not lyn.unit.inventory.is_full():
		lyn.unit.inventory.add(GameData.get_item(&"vulnerary"))
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_false(battle.unit_menu.options.has(&"chest"))


func test_opening_a_chest_gives_the_item_and_ends_the_action() -> void:
	_chest_by_lyn("elixir")
	var before := lyn.unit.inventory.size()
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	battle.unit_menu.option_selected.emit(&"chest")
	assert_eq(lyn.unit.inventory.size(), before + 1)
	assert_eq(lyn.unit.inventory.get_item(before).data.id, &"elixir")
	assert_true(lyn.has_acted)
	assert_eq(battle.state, Battle.State.FREE)
	assert_eq(battle.level.walls_layer.get_cell_atlas_coords(CHEST_CELL), ChestTiles.OPEN_COORDS)
	assert_false(battle.can_open_chest(lyn), "an open chest is empty")
	assert_false(battle.level.pathfinding.is_passable(lyn, CHEST_CELL), "and still in the way")
	assert_eq(battle.sound_effects.stream, Battle.CHEST_SFX, "with the latch sound")


# --- Seize and the end of the level ----------------------------------------------


func _seize_at(cell: Vector2i) -> void:
	battle.turn_loop.set_objective(Objective.fromJson({"win": [{"type": "seize", "cells": [[cell.x, cell.y]]}]}))


func test_seize_is_offered_first_on_a_seize_cell() -> void:
	_seize_at(LYN_CELL)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_eq(battle.unit_menu.options[0], &"seize")


func test_seize_is_not_offered_off_the_seize_cell() -> void:
	_seize_at(LYN_CELL + Vector2i.RIGHT)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_false(battle.unit_menu.options.has(&"seize"))


func test_choosing_seize_wins_through_the_normal_action_end() -> void:
	_seize_at(LYN_CELL)
	watch_signals(battle.turn_loop)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	battle.unit_menu.option_selected.emit(&"seize")
	assert_true(lyn.has_acted, "the action ended normally")
	assert_eq(battle.state, Battle.State.FREE)
	assert_null(battle.level.selected)
	assert_eq(battle.turn_loop.phase, TurnLoop.Phase.COMPLETE)
	assert_signal_emitted_with_parameters(battle.turn_loop, "finished", [true])
	assert_true(battle.end_screen.visible, "Stage Clear waits for the player")


func test_seize_cells_stay_highlighted_in_every_phase() -> void:
	_seize_at(LYN_CELL + Vector2i.RIGHT)
	assert_eq(battle.range_overlay.seize_cells, {LYN_CELL + Vector2i.RIGHT: true}, "objective_changed redraws it")
	battle.turn_loop.phase_changed.emit(TurnLoop.Phase.ENEMY)
	assert_eq(battle.range_overlay.seize_cells, {LYN_CELL + Vector2i.RIGHT: true}, "still marked while enemies move")


func test_a_level_without_seize_highlights_nothing() -> void:
	assert_true(battle.range_overlay.seize_cells.is_empty())


func test_a_win_plays_the_victory_music() -> void:
	_seize_at(LYN_CELL)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	battle.unit_menu.option_selected.emit(&"seize")
	assert_eq(battle.music.stream, Battle.VICTORY_MUSIC)
	assert_true(battle.music.playing)


func test_a_loss_stops_the_music_instead() -> void:
	lyn.current_hp = 0
	battle.turn_loop.set_objective(Objective.fromJson({"lose": [{"type": "units_fall", "units": ["lyn"]}]}))
	assert_eq(battle.turn_loop.phase, TurnLoop.Phase.COMPLETE)
	assert_false(battle.music.playing, "no victory music after a defeat")
	assert_ne(battle.music.stream, Battle.VICTORY_MUSIC)


# --- Weapon switching in the forecast -------------------------------------------
# Lyn swapped for a Cavalier carrying an Iron Lance (equipped), an Iron Sword and a
# Javelin (1-2 range), next to or 2 cells from the bandit.


func _cavalier_attacks_from(gap: Vector2i) -> LevelUnitState:
	lyn.unit_ref.class_id = "cavalier"
	lyn.unit_ref.character_id = ""
	lyn.unit_ref.items = ["iron_lance", "iron_sword", "javelin"] as Array[String]
	var cavalier := LevelUnitState.from_reference(lyn.unit_ref)
	cavalier.cell = LYN_CELL
	battle.level.level_state.level_units["lyn"] = cavalier
	battle.level.unit_nodes["lyn"].state = cavalier
	bandit.cell = LYN_CELL + gap
	_lyn_in_unit_menu()
	battle.unit_menu.option_selected.emit(&"attack")
	assert_eq(battle.state, Battle.State.TARGETING)
	return cavalier


func _shown_weapon() -> String:
	return (battle.forecast.get_node("%PlayerWeapon") as Label).text


func test_left_and_right_cycle_the_weapons_that_reach() -> void:
	var cavalier := _cavalier_attacks_from(Vector2i.RIGHT)
	assert_eq(battle.weapon_choices().size(), 3)
	assert_eq(_shown_weapon(), "Iron Lance", "starts on the equipped weapon")
	_press(&"ui_right")
	assert_eq(_shown_weapon(), "Iron Sword")
	_press(&"ui_right")
	assert_eq(_shown_weapon(), "Javelin")
	_press(&"ui_right")
	assert_eq(_shown_weapon(), "Iron Lance", "wraps around")
	_press(&"ui_left")
	assert_eq(_shown_weapon(), "Javelin")
	assert_eq(cavalier.unit.inventory.get_item(0).data.id, &"iron_lance", "cycling doesn't equip")


func test_the_forecast_numbers_follow_the_compared_weapon() -> void:
	_cavalier_attacks_from(Vector2i.RIGHT)
	var lance_hit := (battle.forecast.get_node("%PlayerHit") as Label).text
	_press(&"ui_right")  # Iron Sword: beats the bandit's axe
	assert_ne((battle.forecast.get_node("%PlayerHit") as Label).text, lance_hit)


func test_two_cells_away_only_the_javelin_is_offered() -> void:
	_cavalier_attacks_from(Vector2i(2, 0))
	assert_eq(battle.weapon_choices().size(), 1)
	assert_eq(_shown_weapon(), "Javelin")
	assert_eq((battle.forecast.get_node("%EnemyDamage") as Label).text, "--", "the axe can't counter at 2")
	assert_false(battle.forecast.arrow(1).visible, "no arrows with one choice")


func test_attacking_with_another_weapon_equips_it() -> void:
	var cavalier := _cavalier_attacks_from(Vector2i.RIGHT)
	battle.roll = _always(99)
	_press(&"ui_right")
	battle._on_forecast_confirmed()
	assert_eq(cavalier.unit.equipped_weapon(), GameData.get_item(&"iron_sword"))
	assert_eq(cavalier.unit.weapon_preview, -1)


func test_cancelling_keeps_the_equipped_weapon() -> void:
	var cavalier := _cavalier_attacks_from(Vector2i.RIGHT)
	_press(&"ui_right")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_eq(cavalier.unit.weapon_preview, -1)
	assert_eq(cavalier.unit.equipped_weapon(), GameData.get_item(&"iron_lance"))


func test_the_arrow_buttons_cycle_weapons() -> void:
	_cavalier_attacks_from(Vector2i.RIGHT)
	assert_true(battle.forecast.arrow(1).visible)
	assert_true(battle.forecast.arrow(-1).visible)
	battle.forecast.arrow(1).pressed.emit()
	assert_eq(_shown_weapon(), "Iron Sword")
	battle.forecast.arrow(-1).pressed.emit()
	assert_eq(_shown_weapon(), "Iron Lance")
	assert_eq(battle.state, Battle.State.TARGETING, "an arrow doesn't attack")


func test_up_and_down_still_cycle_targets() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	var brigand := LevelUnitState.from_reference(bandit.unit_ref)
	brigand.cell = LYN_CELL + Vector2i.DOWN
	battle.level.level_state.level_units["brigand"] = brigand
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	_press(&"ui_down")
	assert_eq(battle.cursor.cell, brigand.cell)
	_press(&"ui_up")
	assert_eq(battle.cursor.cell, bandit.cell)
	_press(&"ui_right")
	assert_eq(battle.cursor.cell, bandit.cell, "left/right are weapons now")


func test_a_new_target_keeps_the_compared_weapon_when_it_reaches() -> void:
	var cavalier := _cavalier_attacks_from(Vector2i.RIGHT)
	var brigand := LevelUnitState.from_reference(bandit.unit_ref)
	brigand.cell = LYN_CELL + Vector2i(0, 2)  # 2 away: only the javelin reaches
	battle.level.level_state.level_units["brigand"] = brigand
	battle.targets = Combat.hostiles_in_range(cavalier, battle.level.level_state)
	_press(&"ui_right")
	assert_eq(_shown_weapon(), "Iron Sword")
	_press(&"ui_down")
	assert_eq(_shown_weapon(), "Javelin", "the sword doesn't reach: first that does")
	_press(&"ui_up")
	assert_eq(_shown_weapon(), "Javelin", "the javelin reaches here too, so it stays")


func test_the_red_cells_follow_the_compared_weapon() -> void:
	_cavalier_attacks_from(Vector2i.RIGHT)
	assert_false(battle.attack_cells.has(LYN_CELL + Vector2i(2, 0)), "the lance reaches 1")
	_press(&"ui_left")  # Javelin
	assert_true(battle.attack_cells.has(LYN_CELL + Vector2i(2, 0)), "the javelin reaches 2")


# --- Escape ------------------------------------------------------------------------


func _escape_at(cell: Vector2i) -> void:
	battle.turn_loop.set_objective(Objective.fromJson({"win": [{"type": "escape", "cells": [[cell.x, cell.y]]}]}))


func test_escape_is_offered_first_on_an_escape_cell() -> void:
	_escape_at(LYN_CELL)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_eq(battle.unit_menu.options[0], &"escape")
	assert_false(battle.unit_menu.options.has(&"seize"))


func test_escape_is_not_offered_off_the_escape_cell() -> void:
	_escape_at(LYN_CELL + Vector2i.RIGHT)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_false(battle.unit_menu.options.has(&"escape"))


func test_choosing_escape_wins() -> void:
	_escape_at(LYN_CELL)
	watch_signals(battle.turn_loop)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	battle.unit_menu.option_selected.emit(&"escape")
	assert_true(lyn.has_acted, "the action ended normally")
	assert_eq(battle.turn_loop.phase, TurnLoop.Phase.COMPLETE)
	assert_signal_emitted_with_parameters(battle.turn_loop, "finished", [true])


func test_escape_cells_stay_highlighted_in_every_phase() -> void:
	_escape_at(LYN_CELL + Vector2i.RIGHT)
	assert_eq(battle.range_overlay.escape_cells, {LYN_CELL + Vector2i.RIGHT: true})
	assert_true(battle.range_overlay.seize_cells.is_empty())
	battle.turn_loop.phase_changed.emit(TurnLoop.Phase.ENEMY)
	assert_eq(battle.range_overlay.escape_cells, {LYN_CELL + Vector2i.RIGHT: true})


# --- Experience ---------------------------------------------------------------------
# Numbers from test_experience.gd: lyn (L1) vs the bandit (L2).


func test_a_kill_awards_exp_after_the_fight() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	bandit.current_hp = 1
	battle.roll = _always(10)
	watch_signals(battle)
	_lyn_in_unit_menu()
	battle.unit_menu.option_selected.emit(&"attack")
	await battle._fight(bandit)
	assert_eq(lyn.unit.experience, 33)
	assert_signal_emitted_with_parameters(battle, "experience_gained", ["lyn", 33, [] as Array[Dictionary]])


func test_defending_in_the_enemy_phase_awards_exp() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	battle.roll = _always(99)  # the bandit misses; lyn's 100 hit lands
	await battle.execute_enemy_attack(bandit, lyn)
	assert_eq(lyn.unit.experience, 10, "lyn did damage on the counter")


func test_allies_and_enemies_gain_no_exp() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	wil.unit_ref.faction = UnitReference.Faction.ALLY  # before_each makes him a player unit
	bandit.cell = wil.cell + Vector2i.RIGHT
	battle.roll = _always(99)
	watch_signals(battle)
	await battle.execute_enemy_attack(bandit, wil)
	assert_eq(wil.unit.experience, 0, "green units don't level")
	assert_eq(bandit.unit.experience, 0)
	assert_signal_not_emitted(battle, "experience_gained")


func test_a_unit_that_falls_gains_nothing() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	lyn.current_hp = 1
	battle.roll = _always(0)  # the bandit hits first and kills
	await battle.execute_enemy_attack(bandit, lyn)
	assert_false(lyn.is_alive())
	assert_eq(lyn.unit.experience, 0)


func test_level_twenty_units_skip_exp() -> void:
	lyn.unit.level = 20
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	battle.roll = _always(99)
	watch_signals(battle)
	await battle.execute_enemy_attack(bandit, lyn)
	assert_signal_not_emitted(battle, "experience_gained")


func test_the_popup_ends_on_the_units_real_exp_at_level_twenty() -> void:
	lyn.unit.level = 19
	lyn.unit.experience = 99  # the kill gives 4 here (a level-2 bandit): 103 reaches level 20
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	bandit.current_hp = 1
	battle.roll = _always(10)
	battle.show_banners = true
	_speed_up_exp_screens()
	_lyn_in_unit_menu()
	battle.unit_menu.option_selected.emit(&"attack")
	await battle._fight(bandit)
	assert_eq(lyn.unit.level, 20)
	assert_eq(battle.exp_popup.get_node("%Bar").value, 0.0, "level 20: no leftover EXP")


func _speed_up_exp_screens() -> void:
	battle.exp_popup.fill_time = 0.01
	battle.exp_popup.hold_time = 0.0
	battle.level_up_screen.step_time = 0.01
	battle.level_up_screen.wait_for_player = false
	battle.level_up_screen.hold_time = 0.0


func test_a_level_up_plays_the_level_up_screen_with_the_new_stats() -> void:
	lyn.unit.experience = 99
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	bandit.current_hp = 1
	battle.roll = _always(0)  # kills, and every growth roll succeeds
	battle.show_banners = true
	_speed_up_exp_screens()
	var level_before := lyn.unit.level
	_lyn_in_unit_menu()
	battle.unit_menu.option_selected.emit(&"attack")
	battle._fight(bandit)  # not awaited
	await wait_until(func() -> bool: return battle.level_up_screen.visible, 3.0)
	assert_true(battle.level_up_screen.visible, "the level-up screen opens")
	assert_false(battle.exp_popup.visible, "after the EXP popup has closed")
	await wait_until(func() -> bool: return battle.state == Battle.State.FREE, 5.0)
	assert_eq(lyn.unit.level, level_before + 1)
	assert_eq(battle.level_up_screen.get_node("%Level").text, str(level_before + 1))
	assert_eq(battle.level_up_screen.value_text(&"strength"), str(lyn.unit.stats.strength))
	assert_eq(battle.level_up_screen.value_text(&"hp"), str(lyn.unit.max_hp()))

# --- Objective panel -----------------------------------------------------------


func test_the_objective_panel_shows_the_goal_while_the_cursor_is_free() -> void:
	assert_true(battle.objective_panel.visible)
	assert_eq(battle.objective_panel.get_node("%Goal").text, "Rout the enemy")
	assert_eq(battle.objective_panel.get_node("%Progress").text, "Enemies left: 1")


func test_the_objective_panel_hides_in_the_unit_menu() -> void:
	_select_lyn()
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_false(battle.objective_panel.visible)


func test_the_objective_panel_hides_during_a_fight() -> void:
	bandit.cell = LYN_CELL + Vector2i.RIGHT
	battle.roll = _always(99)
	_select_lyn()
	battle.confirm()
	battle.unit_menu.option_selected.emit(&"attack")
	battle.forecast.close()
	battle.forecast.confirmed.emit()
	assert_false(battle.objective_panel.visible)
	await wait_until(func() -> bool: return battle.state == Battle.State.FREE, FIGHT_TIME)
	assert_true(battle.objective_panel.visible, "back once the fight is over")

# --- Clicking an enemy to attack ------------------------------------------------
# Lyn (move 5, sword) at (6, 5); the stationary bandit at (10, 5).


func _click_bandit() -> void:
	battle.cursor.set_cell(bandit.cell)
	battle.confirm()
	await wait_until(func() -> bool: return battle.state == Battle.State.TARGETING, 3.0)


func test_hovering_an_enemy_keeps_a_drawn_path_that_can_attack_it() -> void:
	_select_lyn()
	_trace([Vector2i(7, 5), Vector2i(7, 4), Vector2i(8, 4), Vector2i(9, 4), Vector2i(10, 4)])
	var drawn := battle.arrow.path.duplicate()
	battle.cursor.set_cell(bandit.cell)
	assert_eq(battle.arrow.path, drawn, "it ends above the bandit, so it stays")


func test_hovering_an_enemy_picks_the_attack_cell_closest_to_the_cursor() -> void:
	_select_lyn()
	_trace([Vector2i(7, 5), Vector2i(7, 6), Vector2i(8, 6)])  # (8, 6) can't hit the bandit
	battle.cursor.set_cell(bandit.cell)
	# (9, 5) and (10, 6) are both 2 from (8, 6); (9, 5) is the shorter walk.
	assert_eq(battle.arrow.path[-1], Vector2i(9, 5))


func test_an_arrow_ending_on_a_friend_is_never_kept() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	battle.level.place_unit(battle.level.unit_nodes["wil"], Vector2i(9, 5))
	_select_lyn()
	_trace([Vector2i(7, 5), Vector2i(8, 5), Vector2i(9, 5)])  # walking through Wil is allowed
	assert_eq(battle.arrow.path[-1], wil.cell, "the hand-drawn arrow can end on him")
	await _click_bandit()
	assert_ne(lyn.cell, wil.cell, "but Lyn never stops on his cell")
	assert_eq(Combat.distance(lyn, bandit), 1)


func test_clicking_an_enemy_walks_there_and_opens_the_forecast_on_it() -> void:
	_select_lyn()
	_trace([Vector2i(7, 5), Vector2i(8, 5)])
	await _click_bandit()
	assert_eq(lyn.cell, Vector2i(9, 5))
	assert_eq(battle.targets[battle.target_index], bandit)
	assert_true(battle.forecast.visible)


func test_confirming_the_forecast_attacks() -> void:
	battle.roll = func() -> int: return 0
	_select_lyn()
	await _click_bandit()
	var hp := bandit.current_hp
	battle._on_forecast_confirmed()
	await wait_until(func() -> bool: return battle.state == Battle.State.FREE, 5.0)
	assert_lt(bandit.current_hp, hp)
	assert_true(lyn.has_acted)


func test_cancelling_goes_back_to_the_start_still_selected() -> void:
	_select_lyn()
	await _click_bandit()
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED)
	assert_eq(lyn.cell, LYN_CELL)
	assert_false(lyn.has_moved)
	assert_eq(battle.level.selected.state, lyn)
	assert_false(battle.forecast.visible)


func test_cancelling_drops_the_compared_weapon() -> void:
	# Lyn as a Cavalier with a lance (equipped) and a sword, to compare weapons.
	lyn.unit_ref.character_id = ""
	lyn.unit_ref.class_id = "cavalier"
	var cavalier := LevelUnitState.from_reference(lyn.unit_ref)
	cavalier.unit.inventory = Inventory.new()
	for id: StringName in [&"iron_lance", &"iron_sword"]:
		cavalier.unit.inventory.add(GameData.get_item(id))
	cavalier.cell = LYN_CELL
	battle.level.level_state.level_units["lyn"] = cavalier
	battle.level.unit_nodes["lyn"].state = cavalier
	lyn = cavalier
	_select_lyn()
	await _click_bandit()
	_press(&"ui_right")
	assert_eq(lyn.unit.weapon_preview, 1, "comparing the sword")
	battle.cancel()
	assert_eq(lyn.unit.weapon_preview, -1)
	assert_eq(lyn.unit.equipped_weapon().id, &"iron_lance", "the lance is still what counters")


func test_a_normal_attack_after_a_cancelled_one_cancels_to_the_menu() -> void:
	_select_lyn()
	await _click_bandit()
	battle.cancel()
	battle.cursor.set_cell(Vector2i(9, 5))
	battle.confirm()
	await wait_until(func() -> bool: return battle.state == Battle.State.UNIT_MENU, 3.0)
	battle.unit_menu.option_selected.emit(&"attack")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_eq(lyn.cell, Vector2i(9, 5), "the move stays")


func test_an_enemy_outside_the_red_range_does_nothing() -> void:
	bandit.cell = Vector2i(14, 5)
	battle.level.place_unit(battle.level.unit_nodes["bandit"], bandit.cell)
	_select_lyn()
	assert_null(battle.attackable_enemy_at(bandit.cell))
	battle.cursor.set_cell(bandit.cell)
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED)
	assert_eq(lyn.cell, LYN_CELL)


func test_a_bow_picks_a_cell_two_away() -> void:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	battle.cursor.set_cell(bandit.cell)
	var end: Vector2i = battle.arrow.path[-1] if not battle.arrow.path.is_empty() else wil.cell
	assert_eq(absi(end.x - bandit.cell.x) + absi(end.y - bandit.cell.y), 2)

# --- Trade -------------------------------------------------------------------------
# Wil is a player unit at (6, 7) in this fixture; Lyn moves to (6, 6), next to him.


func _lyn_next_to_wil() -> LevelUnitState:
	_select_lyn()
	battle.cursor.set_cell(Vector2i(6, 6))
	battle.confirm()
	await wait_until(func() -> bool: return battle.state == Battle.State.UNIT_MENU, 3.0)
	return battle.level.level_state.level_units["wil"]


func _inventory_ids(u: LevelUnitState) -> Array[StringName]:
	var ids: Array[StringName] = []
	for i in u.unit.inventory.size():
		ids.append(u.unit.inventory.get_item(i).data.id)
	return ids


func test_trade_is_offered_next_to_a_player_unit_after_item() -> void:
	await _lyn_next_to_wil()
	assert_eq(battle.unit_menu.options, [&"item", &"trade", &"status", &"wait"] as Array[StringName])


func test_no_trade_next_to_an_ally_or_alone() -> void:
	var wil: LevelUnitState = await _lyn_next_to_wil()
	assert_has(battle.unit_menu.options, &"trade")
	battle.cancel()
	wil.unit_ref.faction = UnitReference.Faction.ALLY
	battle.cursor.set_cell(Vector2i(6, 6))
	battle.confirm()
	await wait_until(func() -> bool: return battle.state == Battle.State.UNIT_MENU, 3.0)
	assert_does_not_have(battle.unit_menu.options, &"trade")


func test_even_one_partner_is_chosen_first() -> void:
	var wil: LevelUnitState = await _lyn_next_to_wil()
	battle.unit_menu.option_selected.emit(&"trade")
	assert_eq(battle.state, Battle.State.TRADE_PICK, "chosen like a target, for consistency")
	assert_eq(battle.cursor.cell, wil.cell)
	assert_false(battle.trade_menu.visible)
	_press(&"confirm")
	assert_eq(battle.state, Battle.State.TRADING)
	assert_true(battle.trade_menu.visible)
	assert_false(battle.unit_menu.visible)
	assert_eq((battle.trade_menu.get_node("%Right/Name") as Label).text, "Wil")


func test_choosing_a_partner_shows_no_movement_range() -> void:
	# Wil right below Lyn; her menu opened where she stands, so her range is still up.
	battle.level.place_unit(battle.level.unit_nodes["wil"], LYN_CELL + Vector2i.DOWN)
	battle.cursor.set_cell(LYN_CELL)
	battle.act_in_place()
	assert_false(battle.range_overlay.move_cells.is_empty(), "the menu still shows where she could go")
	battle.unit_menu.option_selected.emit(&"trade")
	assert_true(battle.range_overlay.move_cells.is_empty(), "just the partners now")
	assert_true(battle.range_overlay.attack_cells.is_empty())
	_press(&"confirm")
	assert_true(battle.range_overlay.move_cells.is_empty(), "nor behind the trade screen")


func test_several_partners_are_chosen_like_targets() -> void:
	bandit.unit_ref.faction = UnitReference.Faction.PLAYER
	bandit.cell = Vector2i(7, 6)
	battle.level.place_unit(battle.level.unit_nodes["bandit"], bandit.cell)
	var wil: LevelUnitState = await _lyn_next_to_wil()
	battle.unit_menu.option_selected.emit(&"trade")
	assert_eq(battle.state, Battle.State.TRADE_PICK)
	assert_eq(battle.partners, [bandit, wil] as Array[LevelUnitState], "right, then down")
	assert_eq(battle.cursor.cell, bandit.cell)
	_press(&"ui_down")
	assert_eq(battle.cursor.cell, wil.cell)
	_press(&"confirm")
	assert_eq(battle.state, Battle.State.TRADING)
	assert_eq((battle.trade_menu.get_node("%Right/Name") as Label).text, "Wil")


func test_cancel_while_choosing_a_partner_goes_back_to_the_menu() -> void:
	bandit.unit_ref.faction = UnitReference.Faction.PLAYER
	bandit.cell = Vector2i(7, 6)
	battle.level.place_unit(battle.level.unit_nodes["bandit"], bandit.cell)
	await _lyn_next_to_wil()
	battle.unit_menu.option_selected.emit(&"trade")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_true(battle.unit_menu.visible)


func test_after_a_trade_the_move_stays_and_the_unit_can_still_act() -> void:
	var wil: LevelUnitState = await _lyn_next_to_wil()
	battle.unit_menu.option_selected.emit(&"trade")
	_press(&"confirm")
	battle.trade_menu.choose(TradeMenu.LEFT, 1)  # Lyn's Vulnerary
	battle.trade_menu.choose(TradeMenu.RIGHT, 4)  # to an empty slot
	battle.trade_menu.back()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_has(_inventory_ids(wil), &"vulnerary")
	assert_false(lyn.has_acted, "trading doesn't use up the action")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU, "the move can't be undone after a trade")
	assert_eq(lyn.cell, Vector2i(6, 6))
	battle.unit_menu.option_selected.emit(&"wait")
	assert_true(lyn.has_acted)


func test_closing_without_trading_still_lets_the_move_be_undone() -> void:
	await _lyn_next_to_wil()
	battle.unit_menu.option_selected.emit(&"trade")
	_press(&"confirm")
	battle.trade_menu.back()
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED)
	assert_eq(lyn.cell, LYN_CELL)


func test_giving_away_the_equipped_weapon_equips_the_next_one() -> void:
	var wil: LevelUnitState = await _lyn_next_to_wil()
	lyn.unit.inventory.add(GameData.get_item(&"slim_sword"))
	battle.unit_menu.option_selected.emit(&"trade")
	_press(&"confirm")
	battle.trade_menu.choose(TradeMenu.LEFT, 0)  # the equipped Iron Sword
	battle.trade_menu.choose(TradeMenu.RIGHT, 4)
	assert_eq(lyn.unit.equipped_weapon().id, &"slim_sword")
	assert_has(_inventory_ids(wil), &"iron_sword")

# --- Event scenes: dialogue over the map ------------------------------------------------


func _overlay_cutscene() -> Cutscene:
	for child in battle.get_node("UI").get_children():
		if child is Cutscene:
			return child
	return null


func test_play_dialogue_shows_the_map_through_and_cleans_up() -> void:
	battle.show_banners = true
	var done := [false]
	var play := func() -> void:
		await battle.play_dialogue(&"level_1_intro")  # names a background image
		done[0] = true
	play.call()
	var scene := _overlay_cutscene()
	assert_not_null(scene, "added over the map")
	assert_false(scene.get_node("Background").visible)
	assert_false(scene.get_node("%Backdrop").visible, "the file's background stays hidden in battle")
	scene.skip()
	await wait_until(func() -> bool: return done[0], 1.0)
	assert_true(done[0])
	assert_null(_overlay_cutscene(), "removed once finished")


func test_a_missing_dialogue_is_skipped_without_waiting() -> void:
	battle.show_banners = true
	await battle.play_dialogue(&"no_such_dialogue")
	assert_push_warning("no_such_dialogue")
	assert_null(_overlay_cutscene())


func test_a_dialogue_whose_lines_all_fail_is_skipped_without_waiting() -> void:
	battle.show_banners = true
	battle.dialogue_dir = "res://tests/fixtures/dialogue"
	await battle.play_dialogue(&"unknown_speaker")
	assert_push_warning("unknown_speaker")
	assert_null(_overlay_cutscene())


func test_input_waits_while_an_event_scene_plays() -> void:
	battle.show_banners = true
	var done := [false]
	var steps: Array[Dictionary] = [{"type": "dialogue", "dialogue": "prologue_intro"}]
	var play := func() -> void:
		await battle.present(steps)
		done[0] = true
	play.call()
	assert_eq(battle.state, Battle.State.SCENE)
	battle.move_cursor(Vector2i.RIGHT)
	_press(&"ui_right")
	assert_eq(battle.cursor.cell, LYN_CELL, "the cursor stays put")
	_overlay_cutscene().skip()
	await wait_until(func() -> bool: return done[0], 1.0)
	assert_eq(battle.state, Battle.State.FREE, "back to play")

# --- Quotes ---------------------------------------------------------------------------


func _bandit_quotes(death := "") -> void:
	bandit.unit_ref.quotes = [{"dialogue": "bandit_vs_lyn", "with": "lyn"}, {"dialogue": "bandit_any"}] \
			as Array[Dictionary]
	bandit.unit_ref.death_quote = death


## Lyn attacks the bandit from (9, 5); returns once the fight is over.
func _lyn_fights_bandit() -> void:
	battle.roll = func() -> int: return 0
	_select_lyn()
	await _click_bandit()
	battle._on_forecast_confirmed()
	await wait_until(func() -> bool: return battle.state == Battle.State.FREE, 5.0)


func test_a_battle_quote_comes_before_the_strikes() -> void:
	_bandit_quotes()
	var hp_at_quote := []
	battle.quote_played.connect(func(_id: String) -> void: hp_at_quote.append(bandit.current_hp))
	var full := bandit.current_hp
	await _lyn_fights_bandit()
	assert_eq(hp_at_quote, [full], "one quote, before any damage")
	assert_eq(battle.level.level_state.played_quotes.keys(), ["bandit/bandit_vs_lyn"])


func test_the_death_quote_comes_before_the_fade() -> void:
	_bandit_quotes("bandit_falls")
	bandit.current_hp = 1
	var on_map_at_quote := []
	battle.quote_played.connect(func(id: String) -> void:
		if id == "bandit_falls":
			on_map_at_quote.append(battle.level.unit_nodes.has("bandit")))
	await _lyn_fights_bandit()
	assert_eq(on_map_at_quote, [true], "still on the map when it speaks")
	assert_false(battle.level.unit_nodes.has("bandit"), "then it fades out")


func test_an_attacker_killed_by_the_counter_gets_its_death_quote() -> void:
	lyn.unit_ref.death_quote = "lyn_falls"
	lyn.current_hp = 1
	bandit.current_hp = bandit.unit.max_hp()
	var quotes := []
	battle.quote_played.connect(func(id: String) -> void: quotes.append(id))
	await _lyn_fights_bandit()
	assert_false(lyn.is_alive(), "every strike hits: the bandit survives Lyn's and counters")
	assert_eq(quotes, ["lyn_falls"])


func test_a_retry_starts_with_no_quotes_played() -> void:
	_bandit_quotes()
	await _lyn_fights_bandit()
	assert_false(battle.level.level_state.played_quotes.is_empty())
	var retry: Battle = BattleScene.instantiate()
	(retry.get_node("Level") as Level).level_path = LEVEL_PATH
	retry.show_banners = false
	add_child_autofree(retry)
	assert_true(retry.level.level_state.played_quotes.is_empty())


func test_a_quote_whose_file_is_missing_doesnt_stop_the_fight() -> void:
	battle.show_banners = true
	_speed_up_exp_screens()
	bandit.unit_ref.quotes = [{"dialogue": "no_such_quote"}] as Array[Dictionary]
	var hp := bandit.current_hp
	await _lyn_fights_bandit()
	assert_push_warning("no_such_quote")
	assert_lt(bandit.current_hp, hp, "the fight went on")


# --- Staves ------------------------------------------------------------------


## Wil as a player Mage holding only Heal, standing next to Lyn.
func _make_wil_a_healer() -> LevelUnitState:
	var wil: LevelUnitState = battle.level.level_state.level_units["wil"]
	wil.unit.data = UnitReference.fromJson("w", {"class": "mage", "items": []}).build_unit_data()
	wil.unit.inventory = Inventory.new()
	wil.unit.inventory.add(GameData.get_item(&"heal"))
	wil.cell = LYN_CELL + Vector2i.DOWN
	return wil


func test_staff_is_offered_only_with_a_hurt_ally_in_reach() -> void:
	var wil := _make_wil_a_healer()
	battle.cursor.set_cell(wil.cell)
	battle.act_in_place()
	assert_false(battle.unit_menu.options.has(&"staff"), "Lyn is at full HP")
	battle.cancel()
	battle.cancel()
	lyn.current_hp -= 5
	battle.cursor.set_cell(wil.cell)
	battle.act_in_place()
	assert_true(battle.unit_menu.options.has(&"staff"))
	assert_false(battle.unit_menu.options.has(&"attack"), "a staff can't attack")


func test_healing_restores_hp_gives_exp_and_spends_the_healer() -> void:
	var wil := _make_wil_a_healer()
	lyn.current_hp = 1
	var expected := mini(1 + 10 + wil.unit.stats.magic, lyn.unit.max_hp())
	var exp_before := wil.unit.experience
	battle.cursor.set_cell(wil.cell)
	battle.act_in_place()
	battle.unit_menu.option_selected.emit(&"staff")
	assert_eq(battle.state, Battle.State.STAFF_TARGETING)
	assert_true(battle.heal_forecast.visible)
	assert_eq(battle.cursor.cell, LYN_CELL, "the cursor is on the target")
	assert_true(battle.staff_cells.has(LYN_CELL), "green reach")
	await battle._on_heal_confirmed()
	assert_eq(lyn.current_hp, expected)
	assert_eq(wil.unit.experience, exp_before + 11)
	assert_true(wil.has_acted)
	assert_eq(battle.state, Battle.State.FREE)


func test_cancelling_the_heal_forecast_goes_back_to_the_unit_menu() -> void:
	var wil := _make_wil_a_healer()
	lyn.current_hp -= 5
	battle.cursor.set_cell(wil.cell)
	battle.act_in_place()
	battle.unit_menu.option_selected.emit(&"staff")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_false(battle.heal_forecast.visible)
	assert_eq(lyn.current_hp, lyn.unit.max_hp() - 5, "nothing healed")


# Click to heal: Wil (Heal only) three cells left of Lyn.


func _wil_three_cells_away() -> LevelUnitState:
	var wil := _make_wil_a_healer()
	battle.level.place_unit(battle.level.unit_nodes["wil"], LYN_CELL + Vector2i(-3, 0))
	return wil


func _click_lyn_with_wil(wil: LevelUnitState) -> void:
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	battle.cursor.set_cell(LYN_CELL)
	battle.confirm()
	await wait_until(func() -> bool: return battle.state == Battle.State.STAFF_TARGETING, 3.0)


func test_the_staff_reach_shows_while_choosing_a_move() -> void:
	var wil := _wil_three_cells_away()
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	assert_false(battle.selected_staff_fringe.is_empty())
	assert_eq(battle.range_overlay.heal_cells, battle.selected_staff_fringe)
	battle.cancel()
	assert_true(battle.selected_staff_fringe.is_empty(), "cleared with the selection")


func test_hovering_a_hurt_ally_points_the_arrow_where_it_can_be_healed_from() -> void:
	var wil := _wil_three_cells_away()
	lyn.current_hp -= 5
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	battle.cursor.set_cell(LYN_CELL)
	assert_false(battle.arrow.path.is_empty())
	assert_eq(Battle._gap(battle.arrow.path[-1], LYN_CELL), 1, "Heal reaches 1 tile")


func test_clicking_a_hurt_ally_walks_there_and_opens_the_heal_forecast() -> void:
	var wil := _wil_three_cells_away()
	lyn.current_hp -= 5
	await _click_lyn_with_wil(wil)
	assert_eq(Combat.distance(wil, lyn), 1)
	assert_true(battle.heal_forecast.visible)
	assert_eq(battle.heal_targets[battle.heal_target_index], lyn)
	await battle._on_heal_confirmed()
	assert_eq(lyn.current_hp, lyn.unit.max_hp())
	assert_true(wil.has_acted)


func test_cancelling_a_clicked_heal_goes_back_to_the_start_still_selected() -> void:
	var wil := _wil_three_cells_away()
	var start := wil.cell
	lyn.current_hp -= 5
	await _click_lyn_with_wil(wil)
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED)
	assert_eq(wil.cell, start)
	assert_false(wil.has_moved)
	assert_eq(lyn.current_hp, lyn.unit.max_hp() - 5, "nothing healed")
	battle.cursor.set_cell(wil.cell)
	battle.confirm()  # on its own cell: the unit menu
	battle.unit_menu.option_selected.emit(&"wait")
	assert_true(wil.has_acted)


func test_a_clicked_heal_then_a_menu_heal_cancels_back_to_the_menu() -> void:
	var wil := _wil_three_cells_away()
	lyn.current_hp -= 5
	await _click_lyn_with_wil(wil)
	battle.cancel()
	battle.cursor.set_cell(LYN_CELL + Vector2i.LEFT)
	battle.confirm()
	await wait_until(func() -> bool: return battle.state == Battle.State.UNIT_MENU, 3.0)
	battle.unit_menu.option_selected.emit(&"staff")
	battle.cancel()
	assert_eq(battle.state, Battle.State.UNIT_MENU, "a normal heal still cancels to the menu")
	assert_eq(wil.cell, LYN_CELL + Vector2i.LEFT, "the move is kept")


func test_an_ally_at_full_hp_cant_be_clicked_to_heal() -> void:
	var wil := _wil_three_cells_away()
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	assert_null(battle.healable_ally_at(LYN_CELL))
	battle.cursor.set_cell(LYN_CELL)
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_SELECTED, "nothing happens")
	assert_eq(wil.cell, LYN_CELL + Vector2i(-3, 0))


func test_an_enemy_is_never_a_heal_target() -> void:
	var wil := _wil_three_cells_away()
	bandit.current_hp -= 5
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	assert_null(battle.healable_ally_at(bandit.cell))



# --- Controls line ----------------------------------------------------------------


func test_the_controls_line_follows_the_state() -> void:
	assert_eq(battle.hint_text(), Battle.HINTS[Battle.State.FREE])
	_select_lyn()
	assert_string_contains(battle.hint_text(), Battle.ATTACK_CLICK_HINT)
	assert_false(battle.hint_text().contains(Battle.HEAL_CLICK_HINT), "Lyn has no staff")
	battle.cursor.set_cell(LYN_CELL)
	battle.confirm()
	assert_eq(battle.state, Battle.State.UNIT_MENU)
	assert_string_contains(battle.hint_text(), "undo the move")
	battle.cancel()
	battle.state = Battle.State.TARGETING
	assert_string_contains(battle.hint_text(), "Left/right: weapon")
	battle.state = Battle.State.FREE


func test_only_a_staff_user_is_told_it_can_click_to_heal() -> void:
	var wil := _make_wil_a_healer()
	battle.cursor.set_cell(wil.cell)
	battle.confirm()
	assert_string_contains(battle.hint_text(), Battle.HEAL_CLICK_HINT)
	assert_false(battle.hint_text().contains(Battle.ATTACK_CLICK_HINT), "Heal alone can't attack")


func test_the_controls_line_is_hidden_while_walking() -> void:
	battle.state = Battle.State.MOVING
	assert_eq(battle.hint_text(), "")
	battle._process(0.0)
	assert_false(battle.hint.visible)


func test_the_controls_line_shows_dialogue_keys_during_dialogue() -> void:
	battle._dialogue_up = true
	battle.state = Battle.State.COMBAT
	assert_eq(battle.hint_text(), Battle.DIALOGUE_HINT)
	battle._dialogue_up = false


func test_every_controls_line_fits_the_screen() -> void:
	var font := battle.hint.get_theme_font(&"font")
	var size := battle.hint.get_theme_font_size(&"font_size")
	var both := "    ".join(["Z/click: move", Battle.ATTACK_CLICK_HINT, Battle.HEAL_CLICK_HINT, "X/right-click: cancel"])
	for text: String in Battle.HINTS.values() + [Battle.DIALOGUE_HINT, Battle.POPUP_HINT, both]:
		assert_lt(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x, 640.0, text)


# --- Music under the level-up screen ----------------------------------------------


func test_music_ducks_for_level_ups_then_comes_back() -> void:
	battle.music.volume_db = -3.0
	battle._duck_music(true)
	await wait_seconds(Battle.MUSIC_DUCK_SECONDS + 0.1)
	assert_almost_eq(battle.music.volume_db, -3.0 + Battle.MUSIC_DUCK_DB, 0.01)
	battle._duck_music(false)
	await wait_seconds(Battle.MUSIC_DUCK_SECONDS + 0.1)
	assert_almost_eq(battle.music.volume_db, -3.0, 0.01, "back to where it was, not to 0")


func test_ducking_again_mid_fade_keeps_the_original_volume() -> void:
	battle._duck_music(true)
	battle._duck_music(false)
	battle._duck_music(true)
	battle._duck_music(false)
	await wait_seconds(Battle.MUSIC_DUCK_SECONDS + 0.1)
	assert_almost_eq(battle.music.volume_db, 0.0, 0.01)
