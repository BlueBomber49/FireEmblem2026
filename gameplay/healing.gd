class_name Healing
extends RefCounted
## Staff rules: who a healer can reach and how much a heal restores. Like Combat,
## nothing here changes a unit; Battle applies the heal.


## Inventory indices of `unit`'s usable staves that reach `gap` tiles.
static func staves_reaching(unit: Unit, gap: int) -> Array[int]:
	var found: Array[int] = []
	for i in unit.usable_staff_indices():
		if (unit.inventory.get_item(i).data as StaffData).in_range(gap):
			found.append(i)
	return found


## Units `healer` could heal from where it stands with any staff it can use,
## nearest first, then clockwise from above (the same order as attack targets).
static func heal_targets(healer: LevelUnitState, level_state: LevelState) -> Array[LevelUnitState]:
	var found: Array[LevelUnitState] = []
	for unit: LevelUnitState in level_state.level_units.values():
		if staves_reaching(healer.unit, Combat.distance(healer, unit)):
				if !UnitReference.are_hostile(healer.unit_ref, unit.unit_ref):
						if unit.unit.current_hp < unit.unit.max_hp() and unit.unit.is_alive():
							found.append(unit)
	found.sort_custom(func(a: LevelUnitState, b: LevelUnitState) -> bool:
		var da := Combat.distance(healer, a)
		var db := Combat.distance(healer, b)
		if da != db:
			return da < db
		return Combat._clockwise_from_above(a.cell - healer.cell) \
				< Combat._clockwise_from_above(b.cell - healer.cell))
	return found


## HP `staff` in `healer`'s hands actually restores to `target`: never more than
## it's missing.
static func heal_amount(healer: Unit, staff: StaffData, target: Unit) -> int:
	return mini(staff.heal_amount_for(healer), target.max_hp() - target.current_hp)
