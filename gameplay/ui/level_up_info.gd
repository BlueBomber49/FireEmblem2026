class_name LevelUpInfo
extends RefCounted
## What the level-up screen shows for one level gained: who, the level before and
## after, every stat before the level-up, and which ones rose. Built from the
## unit after the fight plus Experience.gain's results (stages); the UI only
## reads it, like UnitInfo.

## [label, Stats.FIELDS name], in display order: the left column, then the right.
const ROWS := [
	["HP", &"hp"], ["Str", &"strength"], ["Mag", &"magic"], ["Skl", &"skill"], ["Spd", &"speed"],
	["Lck", &"luck"], ["Def", &"defense"], ["Res", &"resistance"], ["Con", &"constitution"],
	["Mov", &"movement"],
]
const ROWS_PER_COLUMN := 5

var unit_name := ""
var class_name_text := ""
var portrait: Texture2D = null
var faction := UnitReference.Faction.PLAYER
var old_level := 1
var new_level := 2
## Stats.FIELDS name -> value before this level-up. "hp" is max HP.
var before: Dictionary = {}
## Stats.FIELDS name -> amount it rose (one Experience.gain entry).
var gains: Dictionary = {}


## The value of `field` once this level-up's gain is added.
func after(field: StringName) -> int:
	return int(before.get(field, 0)) + int(gains.get(field, 0))


## One stage per entry of `level_ups` (from Experience.gain), in order. `info` is
## the unit after them all, so this works backwards: each stage's `before` is the
## final stats minus its own gains and every later one's.
static func stages(info: UnitInfo, level_ups: Array[Dictionary]) -> Array[LevelUpInfo]:
	var result: Array[LevelUpInfo] = []
	var current := {}
	for row: Array in ROWS:
		current[row[1]] = int(info.stats.get(row[1], 0))
	current[&"hp"] = info.max_hp
	var level := info.level
	for i in range(level_ups.size() - 1, -1, -1):
		var stage := LevelUpInfo.new()
		stage.unit_name = info.unit_name
		stage.class_name_text = info.class_name_text
		stage.portrait = info.portrait
		stage.faction = info.faction
		stage.new_level = level
		stage.old_level = level - 1
		stage.gains = level_ups[i].duplicate()
		for field: StringName in current:
			current[field] -= int(stage.gains.get(field, 0))
		stage.before = current.duplicate()
		level -= 1
		result.push_front(stage)
	return result
