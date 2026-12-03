extends GutTest
## The map editor reads and writes the placement format: named characters by id, and
## generic units by class with optional stat overrides. Loads simple_level.

const EditorScene: PackedScene = preload("res://editor/map_editor.tscn")
const FREE_CELL := Vector2i(3, 3)

var editor: MapEditor


func before_each() -> void:
	editor = EditorScene.instantiate()
	editor.level_path = "res://resources/levels/simple_level.json"
	add_child_autofree(editor)


func _map_units() -> Dictionary:
	return editor.level.level_state.map_data.units


func _select_class(class_id: StringName) -> void:
	editor.class_option.selected = editor.unit_classes.find(class_id)


func test_loads_character_and_generic_placements() -> void:
	assert_true(_map_units()["lyn"].is_character())
	assert_eq(_map_units()["bandit"].class_id, "fighter")
	assert_eq(editor.level.unit_nodes.size(), _map_units().size(), "every placement shows")


func test_class_picker_lists_game_classes() -> void:
	assert_eq(editor.unit_classes, GameData.all_class_ids())


func test_placing_a_unit_writes_a_generic_placement() -> void:
	_select_class(&"knight")
	editor.faction_option.selected = UnitReference.Faction.ENEMY
	editor._place_unit(FREE_CELL)
	var ref: UnitReference = _map_units()[editor.selected_unit_id]
	var saved := ref.toJson()
	assert_eq(saved["class"], "knight")
	assert_eq(saved["faction"], "enemy")
	assert_false(saved.has("unit_class"), "no old sprite-name class")
	assert_eq(saved.get("stats", {}), {}, "no overrides until a stat is changed")
	assert_eq(saved["items"], ["iron_lance"], "a usable starting weapon")
	assert_string_contains(ref.resolved_sprite(), "LanceKnight_Red")


func test_editing_a_stat_writes_only_that_override() -> void:
	_select_class(&"fighter")
	editor._place_unit(FREE_CELL)
	editor.override_check.button_pressed = true
	editor.stat_spins[&"hp"].value = 30
	var ref: UnitReference = _map_units()[editor.selected_unit_id]
	assert_eq(ref.stat_overrides, {"hp": 30})


func test_character_placements_round_trip_unchanged() -> void:
	var before: Dictionary = _map_units()["lyn"].toJson()
	editor._select_unit("lyn")
	editor._apply_inspector()
	assert_eq(_map_units()["lyn"].toJson(), before)


func _select_character(character_id: String) -> void:
	editor.character_option.selected = editor.character_ids.find(StringName(character_id)) + 1  # 0 is "None"


func test_character_picker_lists_none_then_every_character() -> void:
	assert_eq(editor.character_option.get_item_text(0), "None")
	assert_eq(editor.character_ids, GameData.all_character_ids())
	assert_eq(editor.character_option.item_count, GameData.all_character_ids().size() + 1)


func test_placing_with_a_character_picked_places_that_character() -> void:
	_remove_from_map("kent")  # a character can be placed only once
	_select_character("kent")
	editor.faction_option.selected = UnitReference.Faction.PLAYER
	editor._place_unit(FREE_CELL)
	var ref: UnitReference = _map_units()[editor.selected_unit_id]
	assert_true(ref.is_character())
	assert_eq(ref.character_id, "kent")
	assert_eq(ref.toJson()["character"], "kent")
	assert_false(ref.toJson().has("stats"))
	assert_string_contains(ref.resolved_sprite(), "LanceCavalier")
	assert_string_contains(ref.resolved_sprite(), "Blue")


func test_character_fields_are_read_only() -> void:
	editor._select_unit("lyn")
	assert_eq(editor.character_option.selected, editor.character_ids.find(&"lyn") + 1)
	assert_false(editor.unit_name_edit.editable)
	assert_false(editor.items_edit.editable)
	assert_true(editor.override_check.disabled)
	assert_eq(editor.unit_name_edit.text, "Lyn")
	assert_eq(editor.items_edit.text, "iron_sword, vulnerary")


func test_switching_a_generic_unit_to_a_character_and_back() -> void:
	_remove_from_map("wil")
	editor._select_unit("bandit")
	_select_character("wil")
	editor._apply_inspector()
	var ref: UnitReference = _map_units()["bandit"]
	assert_eq(ref.character_id, "wil")
	editor.character_option.selected = 0
	editor._apply_inspector()
	assert_false(ref.is_character())
	assert_eq(ref.class_id, "archer", "keeps the class it had as Wil")


func test_items_field_sets_the_items_in_order() -> void:
	_select_class(&"fighter")
	editor._place_unit(FREE_CELL)
	editor.items_edit.text = "hand_axe, vulnerary"
	editor._apply_inspector()
	var ref: UnitReference = _map_units()[editor.selected_unit_id]
	assert_eq(ref.items, ["hand_axe", "vulnerary"] as Array[String])


func test_unknown_item_ids_are_dropped_and_reported() -> void:
	_select_class(&"fighter")
	editor._place_unit(FREE_CELL)
	editor.items_edit.text = "iron_axe, spoon"
	editor._apply_inspector()
	var ref: UnitReference = _map_units()[editor.selected_unit_id]
	assert_eq(ref.items, ["iron_axe"] as Array[String])
	assert_string_contains(editor.status.text, "spoon")


func test_override_checkbox_controls_the_stats() -> void:
	_select_class(&"fighter")
	editor._place_unit(FREE_CELL)
	assert_false(editor.override_check.button_pressed, "a new unit uses class stats")
	assert_false(editor.stat_spins[&"hp"].editable)
	editor.override_check.button_pressed = true
	assert_true(editor.stat_spins[&"hp"].editable)
	assert_false(editor.stat_spins[&"movement"].editable, "movement always comes from the class")
	editor.stat_spins[&"hp"].value = 33
	var ref: UnitReference = _map_units()[editor.selected_unit_id]
	assert_eq(ref.stat_overrides, {"hp": 33})
	editor.override_check.button_pressed = false
	assert_eq(ref.stat_overrides, {}, "unchecking goes back to the class's stats")
	assert_eq(int(editor.stat_spins[&"hp"].value), 20)


func test_a_unit_with_overrides_loads_with_the_box_checked() -> void:
	editor._select_unit("bandit")
	assert_true(editor.override_check.button_pressed)
	assert_eq(int(editor.stat_spins[&"hp"].value), 24)


func test_broken_placements_are_reported() -> void:
	_map_units()["typo"] = UnitReference.fromJson("typo", {"character": "lynn", "start_cell": [3, 4]})
	assert_eq(editor.broken_placements().size(), 1)
	assert_string_contains(editor.broken_placements()[0], "lynn")


# --- Named characters: one per map, class follows the character -------------------
# simple_level already places Lyn, Wil and Kent.


func _remove_from_map(unit_id: String) -> void:
	_map_units().erase(unit_id)
	editor._rebuild_units()
	editor._select_unit("")


func _clear_map_units() -> void:
	_map_units().clear()
	editor._rebuild_units()
	editor._select_unit("")


func test_picking_a_character_grays_out_the_class_before_placing() -> void:
	_remove_from_map("kent")
	_select_character("kent")
	editor._on_character_picked(editor.character_option.selected)
	assert_true(editor.class_option.disabled, "the character's file decides the class")
	assert_eq(editor.unit_classes[editor.class_option.selected], &"cavalier", "shows Kent's class")
	assert_eq(editor.unit_name_edit.text, "Kent")
	editor.character_option.selected = 0
	editor._on_character_picked(0)
	assert_false(editor.class_option.disabled, "None: pick any class")


func test_a_character_already_on_the_map_cant_be_placed_again() -> void:
	var before := _map_units().size()
	_select_character("lyn")
	editor._place_unit(FREE_CELL)
	assert_eq(_map_units().size(), before, "no second Lyn")
	assert_string_contains(editor.status.text, "Lyn")


func test_characters_already_on_the_map_are_grayed_out_in_the_picker() -> void:
	editor._select_unit("")
	var lyn_index := editor.character_ids.find(&"lyn") + 1
	assert_true(editor.character_option.is_item_disabled(lyn_index))
	_remove_from_map("lyn")
	assert_false(editor.character_option.is_item_disabled(lyn_index), "pickable again once removed")
	_map_units()["lyn"] = UnitReference.fromJson("lyn", {"character": "lyn", "start_cell": [1, 1]})
	editor._rebuild_units()
	editor._select_unit("lyn")
	assert_false(editor.character_option.is_item_disabled(lyn_index), "Lyn's own placement keeps her entry")


func test_a_character_can_be_placed_once_the_map_has_none() -> void:
	_clear_map_units()
	_select_character("lyn")
	editor._place_unit(FREE_CELL)
	assert_true(_map_units().has("lyn"))
	_select_character("lyn")
	editor._place_unit(FREE_CELL + Vector2i.RIGHT)
	assert_eq(_map_units().size(), 1, "still only one Lyn")


func test_a_generic_unit_cant_become_a_character_already_on_the_map() -> void:
	editor._select_unit("bandit")
	_select_character("lyn")
	editor._apply_inspector()
	assert_false(_map_units()["bandit"].is_character(), "Lyn is already placed")
	assert_string_contains(editor.status.text, "Lyn")


# --- Deselecting: back to the new-unit template -------------------------------------


func _press_key(keycode: Key) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = keycode
	key.pressed = true
	editor._unhandled_input(key)


func test_the_deselect_button_returns_to_the_template() -> void:
	editor._select_unit("lyn")
	assert_false(editor.deselect_button.disabled)
	editor.deselect_button.pressed.emit()
	assert_eq(editor.selected_unit_id, "")
	assert_eq(editor.unit_header.text, "New unit template")
	assert_true(editor.deselect_button.disabled, "nothing to deselect")


func test_the_game_cancel_keys_deselect() -> void:
	for keycode: Key in [KEY_X, KEY_ESCAPE]:
		editor._select_unit("lyn")
		_press_key(keycode)
		assert_eq(editor.selected_unit_id, "", "%s deselects" % OS.get_keycode_string(keycode))


func test_after_deselecting_a_character_a_generic_unit_can_be_placed() -> void:
	editor._select_unit("lyn")
	_press_key(KEY_ESCAPE)
	_select_class(&"knight")
	var before := _map_units().size()
	editor._place_unit(FREE_CELL)
	assert_eq(_map_units().size(), before + 1)
	assert_eq(_map_units()[editor.selected_unit_id].class_id, "knight")


func test_a_refused_placement_says_how_to_deselect() -> void:
	editor._select_unit("lyn")
	editor._place_unit(FREE_CELL)
	assert_string_contains(editor.status.text, "Deselect")


# --- Broken placements: never changed by accident ---------------------------------


func _add_broken() -> UnitReference:
	var ref := UnitReference.fromJson("brigand_typo", {"class": "brigandd", "faction": "enemy",
		"items": ["hand_axe", "steel_axx"], "stats": {"hp": 30}, "start_cell": [3, 4]})
	_map_units()["brigand_typo"] = ref
	editor._rebuild_units()
	return ref


func test_selecting_and_applying_a_broken_placement_leaves_it_unchanged() -> void:
	var ref := _add_broken()
	var before := ref.toJson()
	editor._select_unit("brigand_typo")
	editor._apply_inspector()  # leaving the id or items field does this
	editor.unit_name_edit.text = "Changed"
	editor._apply_inspector()
	assert_eq(_map_units()["brigand_typo"].toJson(), before)


func test_a_broken_placement_is_read_only_except_its_pickers() -> void:
	_add_broken()
	editor._select_unit("brigand_typo")
	assert_false(editor.unit_name_edit.editable)
	assert_false(editor.level_spin.editable)
	assert_false(editor.items_edit.editable)
	assert_true(editor.override_check.disabled)
	assert_false(editor.class_option.disabled, "picking a real class fixes it")
	assert_string_contains(editor.unit_header.text, "brigandd")


func test_picking_a_class_fixes_a_broken_placement_and_keeps_the_rest() -> void:
	var ref := _add_broken()
	editor._select_unit("brigand_typo")
	_select_class(&"fighter")
	editor._apply_inspector()
	assert_eq(ref.class_id, "fighter")
	assert_eq(ref.items, ["hand_axe", "steel_axx"] as Array[String], "items kept as written")
	assert_eq(ref.stat_overrides, {"hp": 30}, "overrides kept as written")
	assert_eq(ref.build_problem(), "")


func test_unknown_item_ids_survive_unrelated_edits() -> void:
	var bandit: UnitReference = _map_units()["bandit"]
	bandit.items.append("steel_axx")
	editor._select_unit("bandit")
	editor.unit_name_edit.text = "Bandit Chief"
	editor._apply_inspector()
	assert_eq(bandit.name, "Bandit Chief")
	assert_true(bandit.items.has("steel_axx"), "only editing the items field changes the items")


func test_saved_level_reloads() -> void:
	_select_class(&"mage")
	editor._place_unit(FREE_CELL)
	var path := "user://test_map_editor_level.json"
	editor.level_path = path
	editor._save()
	var reloaded := LevelState.load_file(path)
	assert_not_null(reloaded)
	assert_eq(reloaded.level_units.size(), _map_units().size())
	DirAccess.remove_absolute(path)


# --- Level picker ----------------------------------------------------------------


func _pick_level(label: String) -> void:
	var index := editor.level_paths.find(MapEditor.LEVELS_DIR.path_join(label + ".json"))
	assert_gt(index, -1, label + " is listed")
	editor.level_option.select(index)
	editor.level_option.item_selected.emit(index)


func test_the_picker_lists_levels_but_not_dev_ones_and_selects_the_loaded_one() -> void:
	var labels: Array[String] = []
	for i in editor.level_option.item_count:
		labels.append(editor.level_option.get_item_text(i))
	assert_has(labels, "level_1")
	assert_does_not_have(labels, "dev/seize")
	assert_eq(editor.level_option.get_item_text(editor.level_option.selected), "simple_level")


func test_dev_dialogue_isnt_offered() -> void:
	assert_has(editor.dialogue_ids(), "level_1_intro")
	assert_false(editor.dialogue_ids().any(func(id: String) -> bool: return id.begins_with("dev")))


func test_picking_a_level_loads_it() -> void:
	_pick_level("level_1")
	assert_eq(editor.level_path, "res://resources/levels/level_1.json")
	assert_eq(editor.level.level_state.toJson(false), LevelState.load_file(editor.level_path).toJson(false))


func test_picking_a_level_with_unsaved_changes_asks_first() -> void:
	_select_class(&"mage")
	editor._place_unit(FREE_CELL)
	_pick_level("level_1")
	assert_true(editor.discard_dialog.visible, "asks")
	assert_eq(editor.level_path, "res://resources/levels/simple_level.json", "not yet")
	editor.discard_dialog.canceled.emit()
	assert_eq(editor.level_option.get_item_text(editor.level_option.selected), "simple_level", "the picker goes back")
	_pick_level("level_1")
	editor.discard_dialog.confirmed.emit()
	assert_eq(editor.level_path, "res://resources/levels/level_1.json")


func test_a_new_level_is_listed_as_unsaved_until_saved() -> void:
	editor.new_level("dev/test_editor_new")
	assert_eq(editor.level_path, "res://resources/levels/dev/test_editor_new.json")
	assert_eq(editor.level_option.get_item_text(editor.level_option.selected), "dev/test_editor_new (unsaved)")
	assert_false(editor.has_unsaved_changes(), "an untouched new level has nothing to lose")
	assert_false(FileAccess.file_exists(editor.level_path), "written on Save, not before")


func test_a_new_level_cant_take_an_existing_or_bad_name() -> void:
	editor.new_level("level_1")
	assert_eq(editor.level_path, "res://resources/levels/simple_level.json")
	assert_string_contains(editor.status.text, "already exists")
	for bad in ["", "  ", "../escape", "a:b"]:
		editor.new_level(bad)
		assert_eq(editor.level_path, "res://resources/levels/simple_level.json", "'%s' refused" % bad)


func test_saving_clears_unsaved_changes() -> void:
	const PATH := "user://test_map_editor_dirty.json"
	_select_class(&"mage")
	editor._place_unit(FREE_CELL)
	assert_true(editor.has_unsaved_changes())
	editor.level_path = PATH
	editor._save()
	assert_false(editor.has_unsaved_changes())
	DirAccess.remove_absolute(PATH)


# --- Objective mode ---------------------------------------------------------------
# simple_level has no objective in its file: the default rout, plus the built-in
# wipe loss. Units: lyn, wil, kent (players), bandit, brigand (enemies).
# Each condition is a row with its settings inline and its own remove button.


const SAVE_PATH := "user://test_map_editor_objective.json"


func after_each() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)


func _objective() -> Objective:
	return editor.level.level_state.objective


func _objective_mode() -> void:
	editor._set_mode(MapEditor.Mode.OBJECTIVE)


## Adds `type_name` to `side` and returns its index in that list.
func _add(side: StringName, type_name: String) -> int:
	editor._add_condition(side, type_name)
	return editor._conditions(side).size() - 1


func _menu_item(menu: MenuButton, title: String) -> int:
	var popup := menu.get_popup()
	for i in popup.item_count:
		if popup.get_item_text(i) == title:
			return i
	return -1


func test_objective_mode_shows_its_panel() -> void:
	_objective_mode()
	assert_true(editor.objective_box.visible)
	assert_false(editor.units_box.visible)
	assert_false(editor.terrain_box.visible)


func test_each_condition_is_a_row() -> void:
	_objective_mode()
	assert_eq(editor.win_rows.get_child_count(), 1)
	assert_string_contains(editor.row_text(Objective.WIN, 0), "Rout the enemy")
	assert_not_null(editor.row_control(Objective.WIN, 0, &"remove"))


func test_the_built_in_loss_is_a_fixed_row() -> void:
	_objective_mode()
	assert_eq(editor.lose_rows.get_child_count(), 1, "just the built-in row")
	assert_string_contains(editor.fixed_loss_text(), "Your army is defeated")


func test_the_add_menus_offer_each_type_once() -> void:
	_objective_mode()
	var win_popup := editor.win_add_menu.get_popup()
	assert_eq(win_popup.item_count, Objective.types_for(Objective.WIN).size())
	assert_true(win_popup.is_item_disabled(_menu_item(editor.win_add_menu, "Rout the enemy")), "already in the list")
	assert_false(win_popup.is_item_disabled(_menu_item(editor.win_add_menu, "Seize")))
	assert_eq(editor.lose_add_menu.get_popup().item_count, Objective.types_for(Objective.LOSE).size())
	_add(Objective.WIN, "seize")
	assert_true(win_popup.is_item_disabled(_menu_item(editor.win_add_menu, "Seize")), "once per list")


func test_picking_from_the_add_menu_adds_the_row() -> void:
	_objective_mode()
	var popup := editor.win_add_menu.get_popup()
	popup.id_pressed.emit(popup.get_item_id(_menu_item(editor.win_add_menu, "Survive N turns")))
	assert_eq(_objective().win.size(), 2)
	assert_eq(_objective().win[1].type, "survive")
	assert_eq(editor.win_rows.get_child_count(), 2)


func test_a_type_already_in_the_list_isnt_added_twice() -> void:
	_objective_mode()
	_add(Objective.WIN, "seize")
	editor._add_condition(Objective.WIN, "seize")
	assert_eq(_objective().win.size(), 2, "rout + one seize")


func test_the_remove_button_removes_that_row() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "survive")
	(editor.row_control(Objective.WIN, i, &"remove") as Button).pressed.emit()
	assert_eq(_objective().win.size(), 1)
	assert_eq(_objective().win[0].type, "faction_defeated")
	assert_eq(editor.win_rows.get_child_count(), 1)


func test_turns_are_set_inline() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "survive")
	var spin := editor.row_control(Objective.WIN, i, &"turns") as SpinBox
	assert_not_null(spin)
	spin.value = 3
	assert_eq((_objective().win[i] as Objective.Survive).turns, 3)
	assert_same(editor.row_control(Objective.WIN, i, &"turns"), spin, "editing doesn't rebuild the row (keeps focus)")


func test_objective_edits_can_be_undone() -> void:
	_objective_mode()
	_add(Objective.LOSE, "turns_pass")
	assert_eq(editor.lose_rows.get_child_count(), 2)
	editor.undo()
	assert_eq(editor.level.level_state.objective.lose.size(), 0)
	assert_eq(editor.lose_rows.get_child_count(), 1, "the panel follows the undo")


func test_units_fall_ticks_player_and_ally_units_only() -> void:
	_objective_mode()
	var i := _add(Objective.LOSE, "units_fall")
	for id in ["lyn", "wil", "kent"]:
		assert_not_null(editor.unit_checkbox(Objective.LOSE, i, id), "%s can be picked" % id)
	for id in ["bandit", "brigand"]:
		assert_null(editor.unit_checkbox(Objective.LOSE, i, id), "no enemies")
	editor.unit_checkbox(Objective.LOSE, i, "lyn").button_pressed = true
	editor.unit_checkbox(Objective.LOSE, i, "kent").button_pressed = true
	assert_eq((_objective().lose[i] as Objective.UnitsFall).units, ["lyn", "kent"] as Array[String])
	assert_eq(_objective().lose_lines(editor.level.level_state)[1], "Lyn or Kent falls")
	editor.unit_checkbox(Objective.LOSE, i, "lyn").button_pressed = false
	assert_eq((_objective().lose[i] as Objective.UnitsFall).units, ["kent"] as Array[String])


func test_the_loss_section_says_loss() -> void:
	_objective_mode()
	assert_string_contains(editor.lose_header.text, "LOSS")
	assert_eq(editor.lose_add_menu.text, "+ Add loss condition")


func test_clicking_the_map_without_choosing_explains_how() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	editor._objective_click(FREE_CELL)
	assert_true((_objective().win[i] as Objective.Seize).cells.is_empty())
	assert_string_contains(editor.status.text, "Choose cell")


func test_a_seize_cell_is_chosen_clicked_then_confirmed() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	var seize := _objective().win[i] as Objective.Seize
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	assert_true(editor.is_picking())
	editor._objective_click(FREE_CELL)
	assert_true(seize.cells.is_empty(), "not set until confirmed")
	assert_eq(editor.pending_cell(), FREE_CELL)
	(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	assert_eq(seize.cells, [FREE_CELL] as Array[Vector2i])
	assert_false(editor.is_picking(), "done after confirming")
	assert_not_null(editor.cell_chip(Objective.WIN, i, FREE_CELL), "the chosen cell is listed")


func test_a_second_seize_cell_can_be_added() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	for cell in [FREE_CELL, FREE_CELL + Vector2i.RIGHT]:
		(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
		editor._objective_click(cell)
		(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	assert_eq((_objective().win[i] as Objective.Seize).cells.size(), 2)


func test_a_chosen_seize_cell_can_be_removed() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	editor._objective_click(FREE_CELL)
	(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	editor.cell_chip(Objective.WIN, i, FREE_CELL).pressed.emit()
	assert_true((_objective().win[i] as Objective.Seize).cells.is_empty())


func test_cancelling_a_pick_changes_nothing() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	editor._objective_click(FREE_CELL)
	(editor.row_control(Objective.WIN, i, &"cancel") as Button).pressed.emit()
	assert_false(editor.is_picking())
	assert_true((_objective().win[i] as Objective.Seize).cells.is_empty())


func test_escape_cancels_a_pick() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	_press_key(KEY_ESCAPE)
	assert_false(editor.is_picking())


func test_the_seize_name_is_typed_inline() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	var name_edit := editor.row_control(Objective.WIN, i, &"name") as LineEdit
	name_edit.text = "the gate"
	name_edit.text_changed.emit("the gate")
	assert_eq((_objective().win[i] as Objective.Seize).name, "the gate")
	assert_same(editor.row_control(Objective.WIN, i, &"name"), name_edit, "typing doesn't rebuild the row")


func test_the_commander_can_be_chosen_on_the_map() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "defeat_commander")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	editor._objective_click(_map_units()["lyn"].start_cell)
	assert_false(editor.has_pending(), "lyn isn't an enemy")
	assert_string_contains(editor.status.text, "enemy")
	editor._objective_click(_map_units()["bandit"].start_cell)
	assert_true(editor.has_pending())
	assert_false(_map_units()["bandit"].commander, "not until confirmed")
	(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	assert_true(_map_units()["bandit"].commander)
	assert_true(editor.objective_problems().is_empty())


func test_clicking_the_map_releases_a_number_box() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "survive")
	var spin := editor.row_control(Objective.WIN, i, &"turns") as SpinBox
	spin.get_line_edit().grab_focus()
	assert_eq(editor.get_viewport().gui_get_focus_owner(), spin.get_line_edit())
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	editor._unhandled_input(click)
	assert_null(editor.get_viewport().gui_get_focus_owner(), "the box lets go, so its outline goes away")


func test_enter_releases_a_number_box() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "survive")
	var line := (editor.row_control(Objective.WIN, i, &"turns") as SpinBox).get_line_edit()
	line.grab_focus()
	line.text_submitted.emit("4")
	assert_null(editor.get_viewport().gui_get_focus_owner())


func test_the_commander_is_chosen_in_its_row() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "defeat_commander")
	var pick := editor.row_control(Objective.WIN, i, &"commander") as OptionButton
	var ids: Array = []
	for k in pick.item_count:
		ids.append(pick.get_item_metadata(k))
	assert_true(ids.has("bandit") and ids.has("brigand"))
	assert_false(ids.has("lyn"), "only enemies")
	for k in pick.item_count:
		if pick.get_item_metadata(k) == "brigand":
			pick.select(k)
			pick.item_selected.emit(k)
	assert_true(_map_units()["brigand"].commander)
	assert_true(editor.objective_problems().is_empty())
	assert_not_null(editor.level.unit_nodes["brigand"].get_node_or_null(NodePath(LevelUnit.COMMANDER_ICON_NAME)), "badge")
	editor._select_unit("brigand")
	assert_true(editor.commander_check.button_pressed, "same mark as the Units mode checkbox")


# --- Problems ------------------------------------------------------------------------


func test_a_row_with_a_problem_says_so_and_saving_is_refused() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "defeat_commander")
	var problem := editor.row_control(Objective.WIN, i, &"problem") as Label
	assert_true(problem.visible)
	assert_false(problem.text.is_empty())
	assert_false(editor.problems_label.text.is_empty(), "summary at the top")
	editor.level_path = SAVE_PATH
	editor._save()
	assert_false(FileAccess.file_exists(SAVE_PATH), "refused")
	assert_string_contains(editor.status.text, "commander")


func test_a_seize_with_no_cells_cant_be_saved() -> void:
	_objective_mode()
	_add(Objective.WIN, "seize")
	editor.level_path = SAVE_PATH
	editor._save()
	assert_false(FileAccess.file_exists(SAVE_PATH))


func test_fixing_the_problem_lets_it_save() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "defeat_commander")
	editor._select_unit("bandit")
	editor.commander_check.button_pressed = true
	assert_true(editor.objective_problems().is_empty())
	assert_false((editor.row_control(Objective.WIN, i, &"problem") as Label).visible, "the row's warning clears")
	editor.level_path = SAVE_PATH
	editor._save()
	assert_true(FileAccess.file_exists(SAVE_PATH))
	var reloaded := LevelState.load_file(SAVE_PATH)
	assert_eq(reloaded.commander_id(), "bandit")
	assert_true(reloaded.objective.has_type("defeat_commander"))


func test_a_level_with_no_win_condition_gets_a_note_but_still_saves() -> void:
	_objective_mode()
	(editor.row_control(Objective.WIN, 0, &"remove") as Button).pressed.emit()
	assert_eq(_objective().win.size(), 0)
	assert_string_contains(editor.problems_label.text, "No win condition")
	assert_true(editor.objective_problems().is_empty(), "a note, not a problem")
	editor.level_path = SAVE_PATH
	editor._save()
	assert_true(FileAccess.file_exists(SAVE_PATH))


# --- The commander checkbox (Units mode) ------------------------------------------------


func test_only_enemies_can_be_marked_commander() -> void:
	editor._select_unit("lyn")
	assert_true(editor.commander_check.disabled)
	editor._select_unit("bandit")
	assert_false(editor.commander_check.disabled)
	editor._select_unit("")
	assert_true(editor.commander_check.disabled, "nothing selected")


func test_marking_a_commander_clears_the_previous_one() -> void:
	editor._select_unit("bandit")
	editor.commander_check.button_pressed = true
	assert_true(_map_units()["bandit"].commander)
	editor._select_unit("brigand")
	assert_false(editor.commander_check.button_pressed)
	editor.commander_check.button_pressed = true
	assert_true(_map_units()["brigand"].commander)
	assert_false(_map_units()["bandit"].commander, "one commander per level")


func test_the_commander_wears_the_badge_in_the_editor() -> void:
	editor._select_unit("bandit")
	editor.commander_check.button_pressed = true
	var node: LevelUnit = editor.level.unit_nodes["bandit"]
	assert_not_null(node.get_node_or_null(NodePath(LevelUnit.COMMANDER_ICON_NAME)))


func test_a_unit_that_stops_being_an_enemy_loses_the_mark() -> void:
	editor._select_unit("bandit")
	editor.commander_check.button_pressed = true
	editor.faction_option.selected = UnitReference.Faction.PLAYER
	editor._apply_inspector(true)
	assert_false(_map_units()["bandit"].commander)


func test_unmarking_and_undo() -> void:
	editor._select_unit("bandit")
	editor.commander_check.button_pressed = true
	editor.undo()
	assert_false(editor.level.level_state.map_data.units["bandit"].commander)


func test_leaving_objective_mode_stops_a_pick() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	editor._set_mode(MapEditor.Mode.UNITS)
	assert_false(editor.is_picking(), "a pick you can't see is dropped")
	editor._select_unit("bandit")
	_press_key(KEY_ESCAPE)
	assert_eq(editor.selected_unit_id, "", "Esc deselects, as usual in Units mode")


func test_a_seize_cell_must_be_on_the_map() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	var outside := editor.level.level_state.map_data.bounds().end + Vector2i(5, 5)
	editor._objective_click(outside)
	assert_false(editor.has_pending(), "off the map")
	assert_string_contains(editor.status.text, "map")
	editor._objective_click(FREE_CELL)
	assert_true(editor.has_pending(), "a cell on the map is fine")


# --- Enemy AI (Units mode) -----------------------------------------------------------


func _pick_strategy(strategy: String) -> void:
	var i := MapEditor.STRATEGIES.find(strategy)
	editor.strategy_option.select(i)
	editor.strategy_option.item_selected.emit(i)


func test_only_enemies_have_an_ai_setting() -> void:
	editor._select_unit("lyn")
	assert_true(editor.strategy_option.disabled)
	assert_false(editor.team_edit.editable)
	editor._select_unit("bandit")
	assert_false(editor.strategy_option.disabled)
	assert_eq(editor.strategy_option.selected, MapEditor.STRATEGIES.find("aggressive"))


func test_the_team_box_is_only_for_defensive() -> void:
	editor._select_unit("bandit")
	assert_false(editor.team_edit.editable)
	_pick_strategy("defensive")
	assert_eq(_map_units()["bandit"].strategy, "defensive")
	assert_true(editor.team_edit.editable)
	editor.team_edit.text = "camp"
	editor.team_edit.text_submitted.emit("camp")
	assert_eq(_map_units()["bandit"].team, "camp")
	_pick_strategy("stationary")
	assert_eq(_map_units()["bandit"].team, "", "a team only means something for Defensive")
	assert_false(editor.team_edit.editable)


func test_ai_edits_can_be_undone() -> void:
	editor._select_unit("bandit")
	_pick_strategy("stationary")
	editor.undo()
	assert_eq(_map_units()["bandit"].strategy, "aggressive")


func test_a_unit_that_stops_being_an_enemy_loses_its_ai() -> void:
	editor._select_unit("bandit")
	_pick_strategy("defensive")
	editor.team_edit.text = "camp"
	editor.team_edit.text_submitted.emit("camp")
	editor.faction_option.selected = UnitReference.Faction.PLAYER
	editor._apply_inspector(true)
	assert_eq(_map_units()["bandit"].strategy, "aggressive")
	assert_eq(_map_units()["bandit"].team, "")


func test_an_escape_cell_is_chosen_like_a_seize_cell() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "escape")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	editor._objective_click(FREE_CELL)
	(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	var escape := _objective().win[i] as Objective.Escape
	assert_eq(escape.cells, [FREE_CELL] as Array[Vector2i])
	assert_string_contains(editor.row_text(Objective.WIN, i), "Escape")
	assert_true(_objective().seize_cells().is_empty())


# --- Events mode: reinforcements ------------------------------------------------------
# simple_level: lyn, wil, kent (players), bandit, brigand (enemies); no events.

const EVENTS_SAVE := "user://test_map_editor_events.json"


func _events_mode() -> void:
	editor._set_mode(MapEditor.Mode.EVENTS)


func _events() -> Dictionary:
	return editor.level.level_state.events


## Adds an event from its panel button and returns its id.
func _add_event() -> String:
	editor.add_event_button.pressed.emit()
	return _events().keys()[-1]


## Puts `ids` into `event_id` with Choose -> click each -> Confirm.
func _pick_into(event_id: String, ids: Array) -> void:
	(editor.event_control(event_id, &"choose") as Button).pressed.emit()
	for id: String in ids:
		editor._events_click(_map_units()[id].start_cell)
	(editor.event_control(event_id, &"confirm") as Button).pressed.emit()


func test_events_mode_shows_its_panel() -> void:
	_events_mode()
	assert_true(editor.events_box.visible)
	assert_false(editor.units_box.visible)
	assert_false(editor.objective_box.visible)


func test_adding_an_event_gives_a_turn_and_phase_row() -> void:
	_events_mode()
	var id := _add_event()
	var event: Dictionary = _events()[id]
	assert_eq(event["trigger"]["type"], "turn_start")
	assert_eq(int(event["trigger"]["turn"]), 2)
	assert_eq(event["trigger"]["phase"], "enemy")
	var spin := editor.event_control(id, &"turn") as SpinBox
	spin.value = 4
	assert_eq(int(_events()[id]["trigger"]["turn"]), 4)
	assert_same(editor.event_control(id, &"turn"), spin, "editing doesn't rebuild the row")
	var phase := editor.event_control(id, &"phase") as OptionButton
	phase.select(1)
	phase.item_selected.emit(1)
	assert_eq(_events()[id]["trigger"]["phase"], "player")
	assert_eq(editor.event_title(id), "Turn 4 event", "no units yet")
	_pick_into(id, ["bandit"])
	assert_eq(editor.event_title(id), "Turn 4 reinforcements")
	var name_edit := editor.event_control(id, &"name") as LineEdit
	name_edit.text = "Bandit wave"
	name_edit.text_changed.emit("Bandit wave")
	assert_eq(editor.event_title(id), "Bandit wave")


func test_units_are_added_by_choose_click_confirm_and_removed_by_chip() -> void:
	_events_mode()
	var id := _add_event()
	(editor.event_control(id, &"choose") as Button).pressed.emit()
	editor._events_click(_map_units()["bandit"].start_cell)
	assert_eq(_map_units()["bandit"].event, "", "nothing changes until Confirm")
	editor._events_click(_map_units()["lyn"].start_cell)
	assert_string_contains(editor.status.text, "2 chosen", "player units can arrive later too")
	(editor.event_control(id, &"confirm") as Button).pressed.emit()
	assert_eq(_map_units()["bandit"].event, id)
	assert_eq(_map_units()["lyn"].event, id)
	assert_eq(editor.event_units(id), ["lyn", "bandit"])
	var select := editor.event_chip(id, "bandit").get_parent().get_child(0) as Button
	select.pressed.emit()
	assert_eq(editor.selected_unit_id, "bandit", "the name selects it on the map")
	editor.event_chip(id, "bandit").pressed.emit()
	assert_eq(_map_units()["bandit"].event, "")


func test_cancelling_an_event_pick_changes_nothing() -> void:
	_events_mode()
	var id := _add_event()
	(editor.event_control(id, &"choose") as Button).pressed.emit()
	editor._events_click(_map_units()["bandit"].start_cell)
	_press_key(KEY_ESCAPE)
	assert_false(editor.is_picking_event())
	assert_eq(_map_units()["bandit"].event, "")


func test_deleting_an_event_returns_its_units_to_the_start() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["bandit", "brigand"])
	(editor.event_control(id, &"remove") as Button).pressed.emit()
	assert_false(_events().has(id))
	assert_eq(_map_units()["bandit"].event, "")
	assert_eq(_map_units()["brigand"].event, "")
	editor.undo()
	assert_true(_events().has(id), "undo brings it back")
	assert_eq(_map_units()["bandit"].event, id)


func test_the_arrives_dropdown_edits_the_same_data() -> void:
	_events_mode()
	var id := _add_event()
	editor._set_mode(MapEditor.Mode.UNITS)
	editor._select_unit("brigand")
	assert_false(editor.arrives_option.disabled)
	editor.arrives_option.select(1)
	editor.arrives_option.item_selected.emit(1)
	assert_eq(_map_units()["brigand"].event, id)
	assert_eq(editor.event_units(id), ["brigand"], "the Events row sees it")
	editor.arrives_option.select(0)
	editor.arrives_option.item_selected.emit(0)
	assert_eq(_map_units()["brigand"].event, "", "At the start")


func test_any_faction_can_arrive_later() -> void:
	_events_mode()
	var id := _add_event()
	editor._set_mode(MapEditor.Mode.UNITS)
	editor._select_unit("lyn")
	assert_false(editor.arrives_option.disabled)
	editor.arrives_option.item_selected.emit(1)
	assert_eq(_map_units()["lyn"].event, id)
	_pick_into(id, ["bandit"])
	editor._select_unit("bandit")
	editor.faction_option.selected = UnitReference.Faction.PLAYER
	editor._apply_inspector(true)
	assert_eq(_map_units()["bandit"].event, id, "changing faction keeps its arrival")


func test_place_new_units_preselects_the_event() -> void:
	_events_mode()
	var id := _add_event()
	(editor.event_control(id, &"place") as Button).pressed.emit()
	assert_eq(editor.mode, MapEditor.Mode.UNITS)
	assert_eq(editor.preselected_event, id)
	assert_true(editor.preselect_row.visible)
	assert_string_contains(editor.preselect_label.text, editor.event_title(id))
	_select_class(&"fighter")
	editor._place_unit(FREE_CELL)
	var placed: UnitReference = _map_units()[editor.selected_unit_id]
	assert_eq(placed.faction, UnitReference.Faction.ENEMY)
	assert_eq(placed.event, id)
	assert_lt(editor.level.unit_nodes[placed.id].self_modulate.a, 1.0)


func test_the_preselection_clears_on_x_esc_and_leaving_units_mode() -> void:
	_events_mode()
	var id := _add_event()
	(editor.event_control(id, &"place") as Button).pressed.emit()
	editor.preselect_clear_button.pressed.emit()
	assert_eq(editor.preselected_event, "")
	assert_false(editor.preselect_row.visible)
	editor._preselect_event(id)
	editor._select_unit("bandit")
	_press_key(KEY_ESCAPE)
	assert_eq(editor.preselected_event, "", "Esc clears the preselection first")
	assert_eq(editor.selected_unit_id, "bandit", "and doesn't deselect yet")
	_press_key(KEY_ESCAPE)
	assert_eq(editor.selected_unit_id, "", "then Esc deselects as before")
	editor._preselect_event(id)
	editor._set_mode(MapEditor.Mode.TERRAIN)
	assert_eq(editor.preselected_event, "")


func test_reinforcements_are_faded_with_a_turn_badge() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["brigand"])
	var node: LevelUnit = editor.level.unit_nodes["brigand"]
	assert_lt(node.self_modulate.a, 1.0, "the sprite fades; its badges don't")
	var badge := node.get_node_or_null(NodePath(LevelUnit.ARRIVAL_BADGE_NAME)) as LevelUnit.ArrivalBadge
	assert_not_null(badge)
	assert_eq(badge.text, "T2")
	editor._select_unit("brigand")
	assert_lt(editor.level.unit_nodes["brigand"].self_modulate.a, 1.0, "selecting doesn't wipe the fade")
	assert_eq(editor.level.unit_nodes["brigand"].modulate, MapEditor.SELECTED_TINT)
	assert_eq(editor.level.unit_nodes["bandit"].self_modulate.a, 1.0)


func test_event_problems_block_saving() -> void:
	_events_mode()
	var id := _add_event()
	assert_false(editor.event_problems().is_empty(), "an event with no units")
	editor.level_path = EVENTS_SAVE
	editor._save()
	assert_false(FileAccess.file_exists(EVENTS_SAVE))
	_events()["broken"] = {"trigger": {"type": "full_moon"}, "actions": []}
	assert_eq(editor.event_problems().size(), 2, "and an unknown trigger")


func test_the_commander_row_says_when_it_arrives() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["bandit"])
	editor._select_unit("bandit")
	editor.commander_check.button_pressed = true
	_objective_mode()
	var i := _add(Objective.WIN, "defeat_commander")
	assert_string_contains(editor.row_control(Objective.WIN, i, &"arrives").text, "arrives on turn 2")


func test_rout_with_reinforcements_notes_how_many_arrive_later() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["brigand"])
	assert_string_contains(" ".join(editor.objective_notes()), "1 more arrive")


func test_rout_with_only_reinforcement_enemies_blocks_saving() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["bandit", "brigand"])
	assert_string_contains(" ".join(editor.objective_problems()), "No enemy starts on the map")
	# Arriving on turn 1's player phase counts as starting there.
	_events()[id]["trigger"]["turn"] = 1
	_events()[id]["trigger"]["phase"] = "player"
	assert_false(" ".join(editor.objective_problems()).contains("No enemy starts"))


func test_an_empty_new_level_still_saves() -> void:
	editor.new_level("test_editor_empty")
	editor.level_path = EVENTS_SAVE  # not into res://
	editor._save()
	assert_true(FileAccess.file_exists(EVENTS_SAVE))
	DirAccess.remove_absolute(EVENTS_SAVE)


func test_a_saved_reinforcement_waits_then_arrives_in_play() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["brigand"])
	editor.level_path = EVENTS_SAVE
	editor._save()
	assert_true(FileAccess.file_exists(EVENTS_SAVE))
	var battle: Battle = (load("res://gameplay/battle.tscn") as PackedScene).instantiate()
	(battle.get_node("Level") as Level).level_path = EVENTS_SAVE
	battle.show_banners = false
	battle.show_combat_hp = false
	add_child_autofree(battle)
	DirAccess.remove_absolute(EVENTS_SAVE)
	assert_false(battle.level.level_state.level_units.has("brigand"), "waits off the map")
	battle.turn_loop.enemy_controller.set_strategy(&"bandit", EnemyAI.Strategy.STATIONARY)
	await battle.turn_loop.end_player_turn()
	await battle.turn_loop.end_player_turn()  # turn 2's enemy phase
	assert_true(battle.level.level_state.level_units.has("brigand"))


func test_a_unit_pointing_at_a_missing_event_is_cleared_on_load() -> void:
	var state := LevelState.load_file("res://resources/levels/simple_level.json")
	state.map_data.units["bandit"].event = "nowhere"
	state.save_file(EVENTS_SAVE, false)
	editor._open(EVENTS_SAVE)
	DirAccess.remove_absolute(EVENTS_SAVE)
	assert_eq(_map_units()["bandit"].event, "")
	assert_push_warning("nowhere")


func test_changing_an_events_turn_updates_the_other_modes() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["bandit"])
	editor._select_unit("bandit")
	editor.commander_check.button_pressed = true
	_objective_mode()
	var i := _add(Objective.WIN, "defeat_commander")
	_events_mode()
	(editor.event_control(id, &"turn") as SpinBox).value = 5
	assert_string_contains(editor.row_control(Objective.WIN, i, &"arrives").text, "arrives on turn 5")
	assert_eq(editor.arrives_option.get_item_text(1), "Turn 5 reinforcements")


func test_the_event_being_worked_on_is_outlined() -> void:
	_events_mode()
	var first := _add_event()
	var second := _add_event()
	assert_eq(editor.outlined_event(), second, "the one just added")
	(editor.event_control(first, &"choose") as Button).pressed.emit()
	assert_eq(editor.outlined_event(), first, "the one being chosen for")


func test_several_cells_are_chosen_in_one_pick() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "escape")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	for cell in [FREE_CELL, FREE_CELL + Vector2i.RIGHT, FREE_CELL + Vector2i(2, 0)]:
		editor._objective_click(cell)
	editor._objective_click(FREE_CELL + Vector2i.RIGHT)  # clicked again: unselected
	assert_eq(editor.pending_cells(), [FREE_CELL, FREE_CELL + Vector2i(2, 0)] as Array[Vector2i])
	assert_true((_objective().win[i] as Objective.Escape).cells.is_empty(), "nothing set before Confirm")
	(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	assert_eq((_objective().win[i] as Objective.Escape).cells, [FREE_CELL, FREE_CELL + Vector2i(2, 0)] as Array[Vector2i])
	assert_eq(editor.status.text, "Escape: 2 cell(s) set.")
	editor.undo()
	assert_true((_objective().win[i] as Objective.Escape).cells.is_empty(), "one undo step for the whole pick")


func test_a_pick_can_remove_cells_already_set() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "seize")
	var seize := _objective().win[i] as Objective.Seize
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	editor._objective_click(FREE_CELL)
	editor._objective_click(FREE_CELL + Vector2i.RIGHT)
	(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	assert_eq(editor.pending_cells(), seize.cells, "starts from the cells already set")
	editor._objective_click(FREE_CELL)
	(editor.row_control(Objective.WIN, i, &"confirm") as Button).pressed.emit()
	assert_eq(seize.cells, [FREE_CELL + Vector2i.RIGHT] as Array[Vector2i])


func test_cancelling_a_multi_cell_pick_changes_nothing() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "escape")
	(editor.row_control(Objective.WIN, i, &"choose") as Button).pressed.emit()
	editor._objective_click(FREE_CELL)
	editor._objective_click(FREE_CELL + Vector2i.RIGHT)
	(editor.row_control(Objective.WIN, i, &"cancel") as Button).pressed.emit()
	assert_true((_objective().win[i] as Objective.Escape).cells.is_empty())


func test_the_escape_row_has_no_name_box() -> void:
	_objective_mode()
	var i := _add(Objective.WIN, "escape")
	assert_null(editor.row_control(Objective.WIN, i, &"name"))
	assert_eq(editor.row_text(Objective.WIN, i), "Escape")


# --- Walls mode -------------------------------------------------------------


func _map_data() -> MapData:
	return editor.level.level_state.map_data


## Presses a mouse button over `cell` in Walls mode, without releasing it.
func _press_wall(cell: Vector2i, button := MOUSE_BUTTON_LEFT) -> void:
	editor.hover_cell = cell
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.pressed = true
	editor._wall_click(click)


func _release_wall(button := MOUSE_BUTTON_LEFT) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.pressed = false
	editor._wall_click(click)


func test_walls_mode_shows_its_panel() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	assert_true(editor.walls_box.visible)
	assert_false(editor.terrain_box.visible)
	assert_false(editor.units_box.visible)
	assert_eq(editor.mode_option.get_item_text(editor.mode_option.selected), "Walls")


func test_painting_and_erasing_walls() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	_press_wall(FREE_CELL)
	_release_wall()
	assert_true(_map_data().walls.has(FREE_CELL))
	assert_eq(editor.level.walls_layer.get_used_cells(), [FREE_CELL] as Array[Vector2i])
	_press_wall(FREE_CELL, MOUSE_BUTTON_RIGHT)
	_release_wall(MOUSE_BUTTON_RIGHT)
	assert_true(_map_data().walls.is_empty())
	assert_true(editor.level.walls_layer.get_used_cells().is_empty())


func test_a_cell_holds_a_wall_or_a_door() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	_press_wall(FREE_CELL)
	_release_wall()
	editor.wall_piece_option.selected = MapEditor.WallPiece.DOOR
	_press_wall(FREE_CELL)
	_release_wall()
	assert_false(_map_data().walls.has(FREE_CELL), "the door replaced the wall")
	assert_true(_map_data().doors.has(FREE_CELL))
	editor.wall_piece_option.selected = MapEditor.WallPiece.WALL
	_press_wall(FREE_CELL)
	_release_wall()
	assert_true(_map_data().walls.has(FREE_CELL), "the wall replaced the door")
	assert_false(_map_data().doors.has(FREE_CELL))


func test_painting_forts_with_their_look() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	assert_eq(editor.wall_piece_option.item_count, MapEditor.WallPiece.FORT + WallTiles.FORT_VARIANTS, "one entry per fort look")
	editor.wall_piece_option.selected = MapEditor.WallPiece.FORT + 1
	_press_wall(FREE_CELL)
	_release_wall()
	assert_eq(_map_data().forts, {FREE_CELL: 1})
	assert_eq(editor.level.walls_layer.get_used_cells(), [FREE_CELL] as Array[Vector2i])
	editor.wall_piece_option.selected = MapEditor.WallPiece.FORT
	_press_wall(FREE_CELL)
	_release_wall()
	assert_eq(_map_data().forts, {FREE_CELL: 0}, "repainting changes the look")
	_press_wall(FREE_CELL, MOUSE_BUTTON_RIGHT)
	_release_wall(MOUSE_BUTTON_RIGHT)
	assert_true(_map_data().forts.is_empty())


func test_a_fort_replaces_a_door_and_a_wall_replaces_a_fort() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	editor.wall_piece_option.selected = MapEditor.WallPiece.DOOR
	_press_wall(FREE_CELL)
	_release_wall()
	editor.wall_piece_option.selected = MapEditor.WallPiece.FORT
	_press_wall(FREE_CELL)
	_release_wall()
	assert_false(_map_data().doors.has(FREE_CELL))
	assert_true(_map_data().forts.has(FREE_CELL))
	editor.wall_piece_option.selected = MapEditor.WallPiece.WALL
	_press_wall(FREE_CELL)
	_release_wall()
	assert_true(_map_data().forts.is_empty())
	assert_true(_map_data().walls.has(FREE_CELL))


func test_a_wall_stroke_is_one_undo_step() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	var steps := editor.undo_stack.size()
	_press_wall(Vector2i(3, 3))
	editor.hover_cell = Vector2i(4, 3)
	editor._apply_brush(editor.dragging)
	editor.hover_cell = Vector2i(5, 3)
	editor._apply_brush(editor.dragging)
	_release_wall()
	assert_eq(_map_data().walls.size(), 3)
	assert_eq(editor.undo_stack.size(), steps + 1)
	editor.undo()
	assert_true(_map_data().walls.is_empty())
	assert_true(editor.level.walls_layer.get_used_cells().is_empty())
	editor.redo()
	assert_eq(_map_data().walls.size(), 3)
	assert_eq(editor.level.walls_layer.get_used_cells().size(), 3)


func test_walls_and_doors_survive_save_and_load() -> void:
	const PATH := "user://test_map_editor_walls.json"
	editor._set_mode(MapEditor.Mode.WALLS)
	_press_wall(FREE_CELL)
	_release_wall()
	editor.wall_piece_option.selected = MapEditor.WallPiece.DOOR
	_press_wall(FREE_CELL + Vector2i.RIGHT)
	_release_wall()
	editor.level_path = PATH
	editor._save()
	editor.new_level("test_editor_walls")
	assert_true(_map_data().walls.is_empty())
	editor._open(PATH)
	assert_eq(_map_data().walls, [FREE_CELL] as Array[Vector2i])
	assert_eq(_map_data().doors, [FREE_CELL + Vector2i.RIGHT] as Array[Vector2i])
	assert_eq(editor.level.walls_layer.get_used_cells().size(), 2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Picks the Chest piece holding `item_id` in the Contents picker.
func _pick_chest(item_id: String) -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	editor.wall_piece_option.select(MapEditor.WallPiece.CHEST)
	editor.wall_piece_option.item_selected.emit(MapEditor.WallPiece.CHEST)
	for i in editor.chest_item_option.item_count:
		if editor.chest_item_option.get_item_metadata(i) == item_id:
			editor.chest_item_option.select(i)
	assert_eq(editor.picked_chest_item(), item_id)


func test_contents_show_only_for_chests() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	assert_false(editor.chest_item_row.visible)
	_pick_chest("vulnerary")
	assert_true(editor.chest_item_row.visible)


func test_painting_a_chest_holds_the_picked_item() -> void:
	_pick_chest("vulnerary")
	_press_wall(FREE_CELL)
	_release_wall()
	assert_eq(_map_data().chests, {FREE_CELL: "vulnerary"})
	assert_eq(editor.level.walls_layer.get_cell_atlas_coords(FREE_CELL), ChestTiles.CLOSED_COORDS)
	_pick_chest("iron_sword")
	_press_wall(FREE_CELL)
	_release_wall()
	assert_eq(_map_data().chests, {FREE_CELL: "iron_sword"}, "painting over a chest changes what it holds")
	_press_wall(FREE_CELL, MOUSE_BUTTON_RIGHT)
	_release_wall(MOUSE_BUTTON_RIGHT)
	assert_true(_map_data().chests.is_empty())
	assert_true(editor.level.walls_layer.get_used_cells().is_empty())


func test_a_chest_replaces_a_wall_and_back() -> void:
	editor._set_mode(MapEditor.Mode.WALLS)
	_press_wall(FREE_CELL)
	_release_wall()
	_pick_chest("vulnerary")
	_press_wall(FREE_CELL)
	_release_wall()
	assert_false(_map_data().walls.has(FREE_CELL), "the chest replaced the wall")
	assert_true(_map_data().chests.has(FREE_CELL))
	editor.wall_piece_option.select(MapEditor.WallPiece.WALL)
	_press_wall(FREE_CELL)
	_release_wall()
	assert_true(_map_data().walls.has(FREE_CELL), "the wall replaced the chest")
	assert_false(_map_data().chests.has(FREE_CELL))


func test_chests_undo_and_survive_save_and_load() -> void:
	const PATH := "user://test_map_editor_chests.json"
	_pick_chest("vulnerary")
	_press_wall(FREE_CELL)
	_release_wall()
	editor.undo()
	assert_true(_map_data().chests.is_empty())
	editor.redo()
	editor.level_path = PATH
	editor._save()
	editor.new_level("test_editor_chests")
	assert_true(_map_data().chests.is_empty())
	editor._open(PATH)
	assert_eq(_map_data().chests, {FREE_CELL: "vulnerary"})
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


# --- Events mode: steps -------------------------------------------------------------


func _steps(event_id: String) -> Array:
	return editor.event_steps(event_id)


func _step(event_id: String, index: int, key: StringName) -> Control:
	return editor.event_step_control(event_id, index, key)


func test_a_new_event_has_just_its_units_step() -> void:
	_events_mode()
	var id := _add_event()
	assert_eq(_steps(id), [{"type": "spawn"}])
	assert_true((_step(id, 0, &"up") as Button).disabled, "nowhere to move")
	assert_true((_step(id, 0, &"down") as Button).disabled)
	assert_null(_step(id, 0, &"remove"), "the units step can't be removed")


func test_dialogue_steps_are_added_picked_moved_and_removed() -> void:
	_events_mode()
	var id := _add_event()
	(editor.event_control(id, &"add_dialogue") as Button).pressed.emit()
	assert_eq(_steps(id).size(), 2)
	assert_eq(_steps(id)[1]["type"], "dialogue")
	assert_eq(_steps(id)[1]["dialogue"], editor.dialogue_ids()[0], "starts on the first file")
	var option := _step(id, 1, &"option") as OptionButton
	var pick := editor.dialogue_ids().find("prologue_outro")
	option.select(pick)
	option.item_selected.emit(pick)
	assert_eq(_steps(id)[1]["dialogue"], "prologue_outro")
	(_step(id, 1, &"up") as Button).pressed.emit()
	assert_eq(_steps(id), [{"type": "dialogue", "dialogue": "prologue_outro"}, {"type": "spawn"}],
			"the dialogue now plays before the units arrive")
	assert_eq(_events()[id]["actions"], _steps(id), "the order is what's saved")
	(_step(id, 0, &"remove") as Button).pressed.emit()
	assert_eq(_steps(id), [{"type": "spawn"}])


func test_a_dialogue_only_event_saves_but_an_empty_one_doesnt() -> void:
	_events_mode()
	var id := _add_event()
	assert_eq(editor.event_problems().size(), 1, "nothing happens yet")
	assert_string_contains(editor.event_problems()[0], "nothing happens")
	(editor.event_control(id, &"add_dialogue") as Button).pressed.emit()
	assert_eq(editor.event_problems(), PackedStringArray())
	editor.level_path = EVENTS_SAVE
	editor._save()
	assert_true(FileAccess.file_exists(EVENTS_SAVE))
	DirAccess.remove_absolute(EVENTS_SAVE)


func test_a_dialogue_step_whose_file_is_gone_is_a_problem() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["bandit"])
	_events()[id]["actions"] = [{"type": "spawn"}, {"type": "dialogue", "dialogue": "deleted_file"}]
	editor._refresh_events_panel()
	assert_string_contains(" ".join(editor.event_problems()), "deleted_file")
	assert_string_contains((_step(id, 1, &"option") as OptionButton).text, "(missing) deleted_file")


func test_a_goal_step_is_added_picked_and_removed() -> void:
	_events_mode()
	var id := _add_event()
	var add_goal := editor.event_control(id, &"add_goal") as Button
	add_goal.pressed.emit()
	assert_eq(_steps(id)[1], {"type": "objective", "win": [{"type": "faction_defeated", "faction": "enemy"}]},
			"starts as a rout")
	assert_true((editor.event_control(id, &"add_goal") as Button).disabled, "one goal step per event")
	var goal := _step(id, 1, &"goal") as OptionButton
	goal.select(2)
	goal.item_selected.emit(2)
	assert_eq(_steps(id)[1]["win"], [{"type": "survive", "turns": 1}])
	var turns := _step(id, 1, &"turns") as SpinBox
	turns.value = 6
	assert_eq(_steps(id)[1]["win"], [{"type": "survive", "turns": 6}])
	assert_eq(editor.event_problems(), PackedStringArray(), "a goal change is something happening")
	(_step(id, 1, &"remove") as Button).pressed.emit()
	assert_eq(_steps(id), [{"type": "spawn"}])


func test_a_goal_step_to_defeat_a_commander_needs_one() -> void:
	_events_mode()
	var id := _add_event()
	(editor.event_control(id, &"add_goal") as Button).pressed.emit()
	var goal := _step(id, 1, &"goal") as OptionButton
	goal.select(1)
	goal.item_selected.emit(1)
	assert_string_contains(" ".join(editor.event_problems()), "commander")
	editor.level.level_state.map_data.units["bandit"].commander = true
	assert_eq(editor.event_problems(), PackedStringArray())


func test_step_edits_undo() -> void:
	_events_mode()
	var id := _add_event()
	(editor.event_control(id, &"add_dialogue") as Button).pressed.emit()
	(_step(id, 1, &"up") as Button).pressed.emit()
	editor.undo()
	assert_eq(_steps(id)[0]["type"], "spawn")
	editor.undo()
	assert_eq(_steps(id), [{"type": "spawn"}])


func test_a_hand_written_event_without_a_spawn_shows_its_units_last() -> void:
	_events_mode()
	var id := _add_event()
	_events()[id]["actions"] = [{"type": "dialogue", "dialogue": "prologue_outro"}]
	assert_eq(_steps(id), [{"type": "dialogue", "dialogue": "prologue_outro"}, {"type": "spawn"}])


func test_saved_steps_run_in_play() -> void:
	_events_mode()
	var id := _add_event()
	_pick_into(id, ["brigand"])
	(editor.event_control(id, &"add_dialogue") as Button).pressed.emit()
	editor.level_path = EVENTS_SAVE
	editor._save()
	var battle: Battle = (load("res://gameplay/battle.tscn") as PackedScene).instantiate()
	(battle.get_node("Level") as Level).level_path = EVENTS_SAVE
	battle.show_banners = false
	add_child_autofree(battle)
	DirAccess.remove_absolute(EVENTS_SAVE)
	battle.turn_loop.enemy_controller.set_strategy(&"bandit", EnemyAI.Strategy.STATIONARY)
	var seen := []
	battle.turn_loop.units_arrived.connect(func(_ids: Array[String]) -> void:
		seen.append(battle.turn_loop.pending_steps.duplicate(true)))
	await battle.turn_loop.end_player_turn()
	await battle.turn_loop.end_player_turn()
	assert_true(battle.level.level_state.level_units.has("brigand"))
	assert_eq(seen.size(), 1)
	assert_eq(seen[0][0]["type"], "spawn", "the units step comes first, as saved")

# --- Quotes in the Units inspector ------------------------------------------------------


func _pick(option: OptionButton, index: int) -> void:
	option.select(index)
	option.item_selected.emit(index)


func test_an_enemys_quotes_are_added_edited_and_removed() -> void:
	editor._select_unit("bandit")
	editor.add_quote_button.pressed.emit()
	var ref: UnitReference = _map_units()["bandit"]
	assert_eq(ref.quotes, [{"dialogue": editor.dialogue_ids()[0]}] as Array[Dictionary], "for anyone")
	_pick(editor.quote_control(0, &"dialogue") as OptionButton, editor.dialogue_ids().find("prologue_outro"))
	_pick(editor.quote_control(0, &"with") as OptionButton, editor.character_ids.find(&"lyn") + 1)
	assert_eq(ref.quotes, [{"dialogue": "prologue_outro", "with": "lyn"}] as Array[Dictionary])
	_pick(editor.quote_control(0, &"with") as OptionButton, 0)
	assert_eq(ref.quotes, [{"dialogue": "prologue_outro"}] as Array[Dictionary], "back to anyone")
	(editor.quote_control(0, &"remove") as Button).pressed.emit()
	assert_true(ref.quotes.is_empty())


func test_only_enemies_get_quote_rows() -> void:
	editor._select_unit("lyn")
	assert_null(editor.quote_control(0, &"dialogue"))
	assert_eq(editor.quotes_box.get_child_count(), 1, "just the 'enemies only' line, no + Add quote")


func test_a_death_quote_for_a_player_and_an_enemy_but_not_an_ally() -> void:
	for id in ["lyn", "bandit"]:
		editor._select_unit(id)
		assert_false(editor.death_quote_option.disabled, id)
		_pick(editor.death_quote_option, editor.dialogue_ids().find("prologue_outro") + 1)
		assert_eq(_map_units()[id].death_quote, "prologue_outro", id)
		_pick(editor.death_quote_option, 0)
		assert_eq(_map_units()[id].death_quote, "", id)
	_map_units()["wil"].faction = UnitReference.Faction.ALLY
	editor._select_unit("wil")
	assert_true(editor.death_quote_option.disabled)


func test_a_characters_default_death_quote_shows_in_the_dropdown() -> void:
	var lyn := GameData.get_character(&"lyn")
	var saved := lyn.death_quote
	lyn.death_quote = "prologue_outro"
	editor._select_unit("lyn")
	assert_eq(editor.death_quote_option.get_item_text(0), "Default (prologue_outro)")
	assert_eq(_map_units()["lyn"].death_quote, "", "the placement itself stays unset")
	lyn.death_quote = saved
	editor._select_unit("bandit")
	assert_eq(editor.death_quote_option.get_item_text(0), "None", "a generic unit has no default")


func test_changing_faction_clears_quotes_it_cant_have() -> void:
	var ref: UnitReference = _map_units()["bandit"]
	ref.quotes = [{"dialogue": "prologue_outro"}] as Array[Dictionary]
	ref.death_quote = "prologue_outro"
	editor._select_unit("bandit")
	editor.faction_option.selected = UnitReference.Faction.PLAYER
	editor._apply_inspector()
	assert_true(ref.quotes.is_empty(), "players have no battle quotes")
	assert_eq(ref.death_quote, "prologue_outro", "but keep a death quote")
	editor.faction_option.selected = UnitReference.Faction.ALLY
	editor._apply_inspector()
	assert_eq(ref.death_quote, "")


func test_quote_edits_undo() -> void:
	editor._select_unit("bandit")
	editor.add_quote_button.pressed.emit()
	editor.undo()
	assert_true(_map_units()["bandit"].quotes.is_empty())


func test_two_quotes_for_the_same_fighter_or_a_missing_file_block_saving() -> void:
	var ref: UnitReference = _map_units()["bandit"]
	ref.quotes = [{"dialogue": "prologue_outro"}, {"dialogue": "prologue_intro"}] as Array[Dictionary]
	assert_string_contains(" ".join(editor.quote_problems()), "two quotes for anyone")
	ref.quotes = [{"dialogue": "gone_file", "with": "lyn"}] as Array[Dictionary]
	assert_string_contains(" ".join(editor.quote_problems()), "gone_file")
	editor.level_path = SAVE_PATH
	editor._save()
	assert_false(FileAccess.file_exists(SAVE_PATH))
	assert_string_contains(editor.status.text, "quotes")
	ref.quotes = [{"dialogue": "prologue_outro", "with": "lyn"}] as Array[Dictionary]
	assert_eq(editor.quote_problems(), PackedStringArray())
