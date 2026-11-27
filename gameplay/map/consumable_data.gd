class_name ConsumableData
extends ItemData
## A usable item with limited uses, such as a Vulnerary or a stat booster.
## Each use applies every effect the item has.

## Use for `heal_amount` to restore all HP.
const FULL_HEAL := -1

@export var max_uses := 1
## HP restored per use, FULL_HEAL, or 0 for an item that doesn't heal.
@export var heal_amount := 0
## Permanent stat increases per use, or null for an item that doesn't boost.
@export var stat_boosts: Stats


func heals() -> bool:
	return heal_amount > 0 or heal_amount == FULL_HEAL


func boosts_stats() -> bool:
	if stat_boosts == null:
		return false
	for field in Stats.FIELDS:
		if int(stat_boosts.get(field)) != 0:
			return true
	return false


func validate() -> PackedStringArray:
	var errors := super()
	if max_uses <= 0:
		errors.append("%s: max_uses must be at least 1." % id)
	if heal_amount < 0 and heal_amount != FULL_HEAL:
		errors.append("%s: heal_amount must be positive, 0 or FULL_HEAL." % id)
	if stat_boosts != null:
		for field in Stats.FIELDS:
			if int(stat_boosts.get(field)) < 0:
				errors.append("%s: stat_boosts.%s can't be negative." % [id, field])
	if not heals() and not boosts_stats():
		errors.append("%s: a consumable must heal or boost a stat." % id)
	return errors
