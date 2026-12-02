extends GutTest
## Staff rules on test_level: lyn (player, Myrmidon) on (6, 5), wil (ally,
## Archer) on (6, 7), the bandit (enemy) on (10, 5). A player Mage carrying Heal
## (heal 10, range 1) is added on (7, 5), next to lyn.

const LEVEL_PATH := "res://resources/levels/test_level.json"

var state: LevelState
var lyn: LevelUnitState
var wil: LevelUnitState
var bandit: LevelUnitState
var healer: LevelUnitState


func before_each() -> void:
	state = LevelState.load_file(LEVEL_PATH)
	lyn = state.level_units["lyn"]
	wil = state.level_units["wil"]
	bandit = state.level_units["bandit"]
	healer = _add_unit("healer", "mage", ["heal"], "player", Vector2i(7, 5))


func _add_unit(id: String, class_id: String, items: Array, faction: String,
		cell: Vector2i) -> LevelUnitState:
	var ref := UnitReference.fromJson(id, {"class": class_id, "items": items, "faction": faction,
		"start_cell": [cell.x, cell.y]})
	state.map_data.units[id] = ref
	var unit_state := LevelUnitState.from_reference(ref)
	state.level_units[id] = unit_state
	return unit_state


func _heal() -> StaffData:
	return GameData.get_item(&"heal") as StaffData


# --- A staff isn't a weapon ------------------------------------------------------


func test_a_staff_is_never_equipped_or_used_to_attack() -> void:
	bandit.cell = healer.cell + Vector2i.RIGHT
	assert_null(healer.unit.equipped_weapon(), "a staff isn't a weapon")
	assert_true(Combat.hostiles_in_range(healer, state).is_empty(), "nothing to attack with")
	assert_true(UnitRanges.attack_distances(healer.unit).is_empty(), "no threat")


func test_only_classes_with_staff_can_use_one() -> void:
	assert_eq(healer.unit.usable_staff_indices(), [0] as Array[int])
	var fighter := _add_unit("f", "fighter", ["heal"], "player", Vector2i(8, 8))
	assert_true(fighter.unit.usable_staff_indices().is_empty())


# --- Amounts ---------------------------------------------------------------------


func test_heal_is_base_plus_magic_capped_at_missing_hp() -> void:
	var magic := healer.unit.stats.magic
	lyn.current_hp = 1
	assert_eq(Healing.heal_amount(healer.unit, _heal(), lyn.unit), 10 + magic)
	lyn.current_hp = lyn.unit.max_hp() - 2
	assert_eq(Healing.heal_amount(healer.unit, _heal(), lyn.unit), 2, "never past max HP")


func test_staff_exp_is_the_staffs_fixed_value() -> void:
	assert_eq(Experience.for_staff(_heal()), 11)


func test_staves_reaching_respects_range() -> void:
	assert_eq(Healing.staves_reaching(healer.unit, 1), [0] as Array[int])
	assert_true(Healing.staves_reaching(healer.unit, 2).is_empty())


# --- Targets ---------------------------------------------------------------------


func test_a_hurt_ally_in_range_can_be_healed() -> void:
	lyn.current_hp -= 5
	assert_eq(Healing.heal_targets(healer, state), [lyn] as Array[LevelUnitState])


func test_a_full_hp_ally_cant_be_healed() -> void:
	assert_true(Healing.heal_targets(healer, state).is_empty())


func test_an_enemy_cant_be_healed() -> void:
	bandit.cell = healer.cell + Vector2i.DOWN
	bandit.current_hp -= 5
	assert_false(Healing.heal_targets(healer, state).has(bandit))


func test_an_npc_ally_can_be_healed() -> void:
	wil.cell = healer.cell + Vector2i.DOWN
	wil.current_hp -= 5
	assert_true(Healing.heal_targets(healer, state).has(wil), "allies aren't hostile")


func test_out_of_range_or_fallen_units_cant_be_healed() -> void:
	lyn.cell = healer.cell + Vector2i(2, 0)
	lyn.current_hp -= 5
	assert_true(Healing.heal_targets(healer, state).is_empty(), "two tiles away")
	lyn.cell = healer.cell + Vector2i.LEFT
	lyn.current_hp = 0
	assert_true(Healing.heal_targets(healer, state).is_empty(), "fallen")


func test_the_healer_never_targets_itself() -> void:
	healer.current_hp -= 5
	assert_false(Healing.heal_targets(healer, state).has(healer))


func test_no_usable_staff_means_no_targets() -> void:
	lyn.current_hp -= 5
	var fighter := _add_unit("f", "fighter", ["heal"], "player", lyn.cell + Vector2i.UP)
	assert_true(Healing.heal_targets(fighter, state).is_empty())
