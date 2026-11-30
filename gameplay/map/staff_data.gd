class_name StaffData
extends ItemData
## A healing staff. Deliberately not a WeaponData: a staff never attacks,
## counters or counts as equipped, and every `as WeaponData` check skips it.
## Staves always hit and have no limited uses.

## Base HP restored; the heal is this plus the user's Magic (FE7: Heal 10, Mend 20).
@export var heal := 0
## Closest distance (in tiles) the staff reaches.
@export var min_range := 1
## Farthest distance (in tiles) the staff reaches.
@export var max_range := 1
## Fixed EXP the user earns per heal (FE7: Heal 11, Mend 12).
@export var experience := 0


func in_range(distance: int) -> bool:
	return distance >= min_range and distance <= max_range


## HP this staff restores in `user`'s hands, before capping at the target's missing HP.
func heal_amount_for(user: Unit) -> int:
	return heal + user.stats.magic


func validate() -> PackedStringArray:
	var errors := super()
	if min_range < 1:
		errors.append("%s: min_range must be at least 1." % id)
	if min_range > max_range:
		errors.append("%s: min_range is greater than max_range." % id)
	if heal < 0:
		errors.append("%s: heal can't be negative." % id)
	if experience < 0:
		errors.append("%s: experience can't be negative." % id)
	return errors
