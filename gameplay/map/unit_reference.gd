class_name UnitReference
extends RefCounted
## A unit placed on a map, as authored: where it starts, which side it's on, and
## who it is. Either a named character ("character": "lyn", defined in
## resources/characters/lyn.json), or a generic unit defined right here: a class,
## a level, items, and optional per-stat overrides of the class's base stats.
## Runtime changes (position, HP, items) live in LevelUnitState and its Unit.
##
## A placement that can't be built (a typo'd character id, an unknown class) is
## kept exactly as written so saving never loses it; it's only skipped in play.

enum Faction { PLAYER, ENEMY, ALLY }

const FACTION_NAMES := {
	Faction.PLAYER: "player",
	Faction.ENEMY: "enemy",
	Faction.ALLY: "ally",
}
## Faction -> the colour filled into a sprite template's {color}.
const FACTION_COLORS := {
	Faction.PLAYER: "Blue",
	Faction.ENEMY: "Red",
	Faction.ALLY: "Green",
}
## Keys this class reads; anything else in the JSON is carried through untouched.
const KNOWN_KEYS := ["character", "class", "name", "level", "items", "stats", "faction",
	"sprite_sheet", "start_cell", "facing", "commander", "strategy", "team", "event", "quotes", "death_quote", "drops"]
## Enemy AI strategies, as written in level files (EnemyAI.Strategy in play).
const STRATEGY_AGGRESSIVE := "aggressive"
const STRATEGY_STATIONARY := "stationary"
const STRATEGY_DEFENSIVE := "defensive"
const STRATEGIES: Array[String] = [STRATEGY_AGGRESSIVE, STRATEGY_STATIONARY, STRATEGY_DEFENSIVE]


static func are_hostile(ref_a: UnitReference, ref_b: UnitReference) -> bool:
	var a_is_enemy: bool = ref_a.faction == UnitReference.Faction.ENEMY
	var b_is_enemy: bool = ref_b.faction == UnitReference.Faction.ENEMY
	return a_is_enemy != b_is_enemy


## Key in MapData.units.
var id: String
var faction: Faction = Faction.PLAYER
var start_cell := Vector2i.ZERO
var facing := Vector2i.DOWN
## Full res:// path to the sprite sheet. Empty uses the character's or class's
## default sprite in this faction's colour (see resolved_sprite).
var sprite_sheet: String

## The enemy commander (Objective's "Defeat the enemy commander"). At most one
## per level, and only an enemy; the map editor enforces both.
var commander := false
## How the enemy AI moves this unit (one of STRATEGIES). Enemies only; written
## to JSON only when not aggressive.
var strategy := STRATEGY_AGGRESSIVE
## Defensive enemies sharing a team wake up together; a blank team is a team of
## one. Written only when set.
var team := ""
## The id of the level event that brings this unit onto the map (a reinforcement),
## or "" when it's there from the start. Enemies only; written only when set.
var event := ""
## Battle quotes: dialogue played before this unit's first fight with someone.
## Each is {"dialogue": id} for anyone, or {"dialogue": id, "with": character id}
## for that character. Enemies only; written only when set. See Quotes.
var quotes: Array[Dictionary] = []
## A dialogue played when this unit falls, before it fades out. Player and enemy
## units; written only when set.
var death_quote := ""
## Items this unit may leave its killer: [{"item": "vulnerary", "chance": 25}],
## chance a percent from 0 to 100. Each entry is rolled on its own.
var drops: Array[Dictionary] = []

## A named character's id (resources/characters/<id>.json), or "" for a generic unit.
var character_id: String

# Generic units only; ignored for characters.
var class_id: String
## Display name; empty uses the class's name.
var name: String
var level: int = 1
## Item ids, in inventory order.
var items: Array[String] = []
## Stats.FIELDS name -> value, replacing the class's base stat. Usually partial.
var stat_overrides: Dictionary = {}

## Keys from the JSON this class doesn't read, written back unchanged.
var _extra: Dictionary = {}


func is_character() -> bool:
	return not character_id.is_empty()


## The unit's name as shown in play, for either kind of placement.
func display_name() -> String:
	var data := build_unit_data()
	if data != null:
		return data.display_name
	return name if not name.is_empty() else id


## Why this placement can't be built into a unit, or "" when it can.
func build_problem() -> String:
	if is_character():
		if GameData.get_character(StringName(character_id)) == null:
			return "unit '%s': no character '%s'." % [id, character_id]
		return ""
	if class_id.is_empty():
		return "unit '%s': needs a \"character\" or a \"class\"." % id
	var klass := GameData.get_class_data(StringName(class_id))
	if klass == null:
		return "unit '%s': no class '%s'." % [id, class_id]
	# Same rule as UnitData.validate(): 0 HP would spawn the unit already dead.
	for field in ["hp", "constitution"]:
		var value: int = stat_overrides.get(field, klass.base_stats.get(field))
		if value <= 0:
			return "unit '%s': %s must be above 0." % [id, field]
	return ""


## The definition a Unit is built from, or null when build_problem() isn't empty.
## Characters share their GameData definition; a generic unit gets its own, with
## the class's stats at its level (ClassData.stats_at_level) plus any overrides. Unknown item ids are skipped with a
## warning.
func build_unit_data() -> UnitData:
	if not build_problem().is_empty():
		return null
	if is_character():
		return GameData.get_character(StringName(character_id))
	var klass := GameData.get_class_data(StringName(class_id))
	var data := UnitData.new()
	data.id = StringName(id)
	data.display_name = name if not name.is_empty() else klass.display_name
	data.class_data = klass
	data.level = clampi(level, UnitData.MIN_LEVEL, UnitData.MAX_LEVEL)
	# Overrides are final values, set on top of the auto-levelled stats.
	var base := klass.stats_at_level(data.level)
	for field in stat_overrides:
		base.set(field, stat_overrides[field])
	data.starting_stats = base
	var starting: Array[ItemData] = []
	for item_id in items:
		var item := GameData.get_item(StringName(item_id))
		if item == null:
			push_warning("Level: unit '%s': no item '%s'; skipping it." % [id, item_id])
		else:
			starting.append(item)
	data.starting_items = starting
	return data


## The sprite sheet to draw: sprite_sheet if set, otherwise the character's or
## class's sprite template in this faction's colour. Never scans folders, so it
## works in exported builds.
func resolved_sprite() -> String:
	if not sprite_sheet.is_empty():
		return sprite_sheet
	return sprite_for(default_sprite_template(), faction)


## The character's sprite template if it has one, otherwise its class's; "" when
## the placement can't be built.
func default_sprite_template() -> String:
	var data := build_unit_data()
	if data == null:
		return ""
	if not data.sprite.is_empty():
		return data.sprite
	return data.class_data.sprite


## Fills a sprite template's {color} for `p_faction`. Shared by the game and the
## map editor so both always pick the same sheet.
static func sprite_for(template: String, p_faction: Faction) -> String:
	return template.replace("{color}", FACTION_COLORS[p_faction])


static func faction_from_string(s: String) -> Faction:
	for f in FACTION_NAMES:
		if FACTION_NAMES[f] == s:
			return f
	push_warning("Unknown faction '%s', defaulting to player" % s)
	return Faction.PLAYER


static func fromJson(p_id: String, d: Dictionary) -> UnitReference:
	var ref := UnitReference.new()
	ref.id = p_id
	ref.character_id = str(d.get("character", ""))
	ref.class_id = str(d.get("class", ""))
	ref.name = str(d.get("name", ""))
	ref.level = JsonUtil.to_int(d.get("level"), 1)
	var raw_items: Variant = d.get("items", [])
	if raw_items is Array:
		for item in raw_items:
			ref.items.append(str(item))
	var raw_stats: Variant = d.get("stats", {})
	if raw_stats is Dictionary:
		for key in raw_stats:
			if StringName(key) in Stats.FIELDS:
				ref.stat_overrides[String(key)] = JsonUtil.to_int(raw_stats[key])
			else:
				push_warning("Level: unit '%s': unknown stat '%s'; ignoring it." % [p_id, key])
	ref.faction = faction_from_string(str(d.get("faction", "player")))
	ref.sprite_sheet = str(d.get("sprite_sheet", ""))
	ref.start_cell = JsonUtil.vec2i_from_json(d.get("start_cell"))
	ref.facing = JsonUtil.vec2i_from_json(d.get("facing"), Vector2i.DOWN)
	ref.commander = d.get("commander", false) == true
	ref.strategy = str(d.get("strategy", STRATEGY_AGGRESSIVE))
	if not ref.strategy in STRATEGIES:
		push_warning("Level: unit '%s': unknown strategy '%s'; using aggressive." % [p_id, ref.strategy])
		ref.strategy = STRATEGY_AGGRESSIVE
	ref.team = str(d.get("team", ""))
	ref.event = str(d.get("event", ""))
	ref.quotes = _quotes_from_json(p_id, d.get("quotes", []))
	ref.death_quote = str(d.get("death_quote", ""))
	ref.drops = _drops_from_json(p_id, d.get("drops", []))
	for key in d:
		if not key in KNOWN_KEYS:
			ref._extra[key] = d[key]
	return ref


func toJson() -> Dictionary:
	var d := {}
	if is_character():
		d["character"] = character_id
	else:
		d["class"] = class_id
		if not name.is_empty():
			d["name"] = name
		d["level"] = level
		d["items"] = items.duplicate()
		if not stat_overrides.is_empty():
			d["stats"] = stat_overrides.duplicate()
	d["faction"] = FACTION_NAMES[faction]
	if not sprite_sheet.is_empty():
		d["sprite_sheet"] = sprite_sheet
	d["start_cell"] = JsonUtil.vec2i_to_json(start_cell)
	d["facing"] = JsonUtil.vec2i_to_json(facing)
	if commander:
		d["commander"] = true
	if strategy != STRATEGY_AGGRESSIVE:
		d["strategy"] = strategy
	if not team.is_empty():
		d["team"] = team
	if not event.is_empty():
		d["event"] = event
	if not quotes.is_empty():
		d["quotes"] = quotes.duplicate(true)
	if not death_quote.is_empty():
		d["death_quote"] = death_quote
	if not drops.is_empty():
		d["drops"] = drops.duplicate(true)
	d.merge(_extra.duplicate(true))
	return d


## Unknown item ids in drops, as warnings for the level loader.
func drop_problems() -> PackedStringArray:
	var problems := PackedStringArray()
	for drop in drops:
		if GameData.get_item(StringName(drop["item"])) == null:
			problems.append("unit '%s' drops unknown item '%s'" % [id, drop["item"]])
	return problems


## Reads "drops": each needs an "item" id and a "chance", clamped to 0-100. Bad
## entries are skipped with a warning.
static func _drops_from_json(p_id: String, raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		push_warning("Level: unit '%s': drops must be a list; ignoring them." % p_id)
		return out
	for drop: Variant in raw:
		if not drop is Dictionary or str((drop as Dictionary).get("item", "")).is_empty() \
				or not (drop as Dictionary).has("chance"):
			push_warning("Level: unit '%s': a drop needs an \"item\" and a \"chance\"; skipping %s." % [p_id, drop])
			continue
		out.append({"item": str(drop["item"]), "chance": clampi(JsonUtil.to_int(drop["chance"]), 0, 100)})
	return out


## Reads "quotes": each needs a "dialogue" id; "with" is optional. Bad entries are
## skipped with a warning.
static func _quotes_from_json(p_id: String, raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		push_warning("Level: unit '%s': quotes must be a list; ignoring them." % p_id)
		return out
	for q: Variant in raw:
		if not q is Dictionary or str((q as Dictionary).get("dialogue", "")).is_empty():
			push_warning("Level: unit '%s': a quote needs a \"dialogue\"; skipping %s." % [p_id, q])
			continue
		var quote := {"dialogue": str(q["dialogue"])}
		if not str((q as Dictionary).get("with", "")).is_empty():
			quote["with"] = str(q["with"])
		out.append(quote)
	return out
