# Data format

The game's classes, weapons, items, characters and terrain rules are JSON files under `resources/`. Edit them in any text editor. Each file holds one thing, and its `id` must match the file name (`resources/classes/knight.json` has `"id": "knight"`). Other files refer to it by that id.

Files are checked when the game loads them. A misspelled field, a wrong type, a bad name or an unknown id is reported with the file name, and that file is skipped. The data tests (`tests/gameplay/test_game_data.gd`) fail if any real file has a problem, so run the tests after editing.

Numbers are whole numbers. Names of weapon types and movement groups are lowercase.

Starting values come from FE7; see [fe7-reference.md](fe7-reference.md) for sources and our intended differences.

## Stat blocks

Used by classes and characters. All stats, in this order:

```json
{ "hp": 17, "strength": 5, "magic": 0, "skill": 2, "speed": 0,
  "luck": 0, "defense": 9, "resistance": 0, "constitution": 13, "movement": 4 }
```

Strength and Magic are separate: physical units use `strength`, magic users use `magic`.

## Classes: `resources/classes/<id>.json`

| Field | Meaning |
|---|---|
| `id`, `name` | Id (matches the file name) and display name |
| `movement_type` | `foot`, `armored`, `mounted`, `flier` or `mage`. Decides terrain movement costs |
| `weapon_types` | Weapon types the class can use: `sword`, `lance`, `axe`, `bow`, `anima`, `light`, `dark`, `staff` |
| `base_stats` | Full stat block: generic units of this class start with these |
| `growths` | Level-up chance per stat, in percent (`constitution` and `movement` may be left out) |
| `caps` | Full stat block: the most each stat can reach |
| `crit_bonus` | Optional, default 0. Added to critical rate |
| `class_power` | Optional, default 3. Used by EXP formulas later |
| `promoted` | Optional, default `false` |
| `tags` | Optional. Traits weapons can be effective against: `flier`, `mounted`, `armored` |
| `sprite` | Sprite sheet path with `{color}` where the faction colour goes (`Blue`, `Red`, `Green`), e.g. `"res://assets/battle_pack/Sprite Sheets/LanceKnight/LanceKnight_{color}.png"` |

## Weapons: `resources/weapons/<id>.json`

| Field | Meaning |
|---|---|
| `id`, `name` | |
| `type` | `sword`, `lance`, `axe`, `bow`, `anima`, `light`, `dark` or `staff` |
| `might`, `hit`, `crit`, `weight` | FE7 weapon stats |
| `min_range`, `max_range` | Distance in tiles it can attack at: 1–1 melee, 2–2 bows, 1–2 javelins and tomes |
| `effective_against` | Optional. Class tags it deals ×2 might against, e.g. `["flier"]` for bows |

### Staves

Staves live in `resources/weapons/` too (weapons and items share one id space), with `"type": "staff"`. They are a separate kind of item (`StaffData`): they never attack, counter or count as equipped, always hit, and never run out. A class can use them when `staff` is in its `weapon_types`. Only player units use them.

| Field | Meaning |
|---|---|
| `id`, `name` | |
| `type` | Always `staff` |
| `heal` | Base HP restored; the heal is `heal` + the user's Magic, capped at the target's missing HP (FE7: Heal 10, Mend 20) |
| `min_range`, `max_range` | Distance in tiles it reaches |
| `experience` | Fixed EXP per use (FE7: Heal 11, Mend 12) |

## Consumables: `resources/consumables/<id>.json`

| Field | Meaning |
|---|---|
| `id`, `name` | |
| `max_uses` | Uses when new |
| `heal` | Optional. HP restored per use, or `"full"` |
| `stat_boosts` | Optional. Permanent stat increases per use, e.g. `{"strength": 2}`; clamped to class caps |

Each use applies every effect. A consumable needs `heal`, `stat_boosts`, or both. It can be used only when one of its effects would do something: the unit is hurt, or a boosted stat is below its cap.

## Characters: `resources/characters/<id>.json`

Named units that can appear in more than one map. Maps place them by id.

| Field | Meaning |
|---|---|
| `id`, `name` | |
| `class` | A class id |
| `level` | Optional, default 1 |
| `stats` | The character's **total** starting stats (what a character page lists). `movement` is ignored: it comes from the class |
| `growths` | Optional. Personal growth rates; without them the class's are used |
| `items` | Optional. Item ids in inventory order; the first weapon the class can use is equipped |
| `sprite` | Optional. A sprite template (with `{color}`) overriding the class's |
| `death_quote` | Optional. A dialogue id played when the character falls, in every level, unless its placement sets its own `death_quote` |

## Terrain rules: `resources/terrain_data/<id>.json`

| Field | Meaning |
|---|---|
| `id`, `name` | The name is what the terrain panel shows |
| `defense`, `avoid` | Combat bonuses for the unit standing there (fliers don't get them) |
| `heal_percent` | Optional. HP restored per turn (stored for later; no turn phases yet) |
| `move_costs` | Movement points per group: `foot`, `armored`, `mounted`, `flier`, `mage`. `-1` means that group can't enter |
| `tiles` | The drawn tile ids (`resources/terrain/<tile>.tres`) that follow these rules, e.g. `["trees"]` for forest |
| `half_edge_counts` | Optional, default `false`. Whether a map cell counts as this terrain when half of it is drawn as this terrain along one straight edge (see below). `true` for forest |

**Which terrain a map cell is.** Maps are painted by the corners between tiles, so a tile at a terrain's edge can be partly one terrain and partly another. A tile counts as the highest layer that covers 3 or 4 of its corners, or that covers one straight half of it (2 corners side by side) if that terrain has `half_edge_counts`. Otherwise it's whichever layer covers the most corners. A tile with fewer than 3 corners painted at all counts as nothing (impassable). So a half-tree edge tile plays as forest, a tile with just a small tree corner plays as plains, and a mostly-water shore tile blocks movement.

## Units in a level: `resources/levels/<level>.json`

Under `map_data.units`, each unit is keyed by its id in the level. Either a **named character**:

```json
"lyn": { "character": "lyn", "faction": "player", "start_cell": [6, 5], "facing": [1, 0] }
```

or a **generic unit** defined right there:

```json
"bandit": {
	"class": "fighter", "name": "Bandit", "level": 2, "items": ["iron_axe"],
	"stats": { "hp": 24, "strength": 7, "defense": 4 },
	"faction": "enemy", "start_cell": [10, 5]
}
```

- `faction` is `player`, `enemy` or `ally` (green, on the player's side).
- `"commander": true` (optional) marks the enemy commander that `defeat_commander` targets. One per level, enemies only. It's drawn with a crown in play and in the editor.
- `"strategy"` (optional, enemies only) is how the enemy AI moves it: `aggressive` (the default, not written), `stationary` (never moves; attacks what it can reach from its cell, and its danger zone shows only that) or `defensive` (waits until a player unit is within its reach, then turns aggressive for good). `"team"` (optional) groups defensive enemies: when one of a team could reach a player unit, the whole team wakes. A defensive enemy with no team wakes on its own. An unknown strategy is warned about and read as aggressive.
- `"event"` (optional, enemies only) is the id of the event that brings it onto the map (a reinforcement; see **Events**). Without it, the unit is there from the start.
- `"quotes"` (optional, enemies only) are battle quotes: `[{ "dialogue": "boss_vs_adelard", "with": "adelard" }, { "dialogue": "boss_taunt" }]`. Before this enemy's first fight with a player unit (whoever attacks), its quote `"with"` that character plays, else its quote with no `"with"` (anyone). Each unit plays a given dialogue at most once per attempt (a retry resets them), and if the quote that fits has already played, nothing plays: it doesn't fall back to the anyone quote. The dialogue file can have both sides speaking. Allies never trigger quotes.
- `"death_quote"` (optional, player and enemy units) is a dialogue id played when the unit falls, whoever the killer, before it fades out. Left out on a character's placement, the character file's `death_quote` plays (the editor's dropdown shows it as "Default (id)").
- `"drops"` (optional) lists items the unit may leave the player unit that kills it: `[{"item": "vulnerary", "chance": 25}]`, `chance` a percent (0–100). Each entry is rolled on its own, so one kill can give several. A drop is lost when the killer's inventory is full. Unknown item ids are warned about ("Drops:") when the level loads. Not editable in the map editor yet, but kept when the editor saves.
- A generic unit is **auto-levelled**: it starts with its class's base stats plus the average gain from `level - 1` level-ups at the class's growth rates (movement and constitution never grow; caps still apply). The same placement always builds the same stats.
- A generic unit's `stats` are optional **overrides**, used as written (not levelled further): any stat left out uses the auto-levelled value.
- `sprite_sheet` (optional) is a full sprite path. Without it the unit uses its character's or class's sprite in its faction's colour. The map editor fills it in.
- A unit whose character or class id doesn't exist is kept in the file but skipped in play; the map editor lists it in its status line.

### Walls, doors and forts

Under `map_data`, `walls` and `doors` are lists of cells and `forts` is a list of `{cell, variant}`. All are optional.

```json
"walls": [[3, 2], [5, 2]],
"doors": [[4, 2]],
"forts": [{ "cell": [8, 6], "variant": 0 }]
```

- A wall cell always plays as the Wall terrain rules, a closed door as Door, and a fort as Fort, whatever terrain is painted under them. They work on cells with no terrain too. Their tile ids in the terrain rules' `tiles` lists are `wall`, `door` and `fort`.
- A closed door blocks everyone but fliers. A player unit next to one (not diagonally) gets **Open** in its unit menu, which opens every closed door next to it and ends its action. An open door plays as whatever terrain is painted under it, so paint floor under doors: with nothing under it, an open door is impassable. Opened doors are saved with play state (`opened_doors` at the top level of a save), never in an authored level.
- A fort heals each unit standing on it by its `heal_percent` (20%) of max HP at the start of that unit's side's phase, and gives its defense and avoid in combat. After the phase banner the cursor visits each unit that gained HP, in turn, while a green "+N" rises over it with the heal sound.
- Wall tiles are picked automatically from `assets/tilesets/wall_tileset.png` by the neighbouring cells: a wall with wall below it draws its flat top, otherwise its brick front face, and the walls to its left and right pick the end or middle piece. Doors count as wall for their neighbours, open or closed.
- Door tiles come from `assets/tilesets/door_tilesest.png`. A door with wall (or door) above or below it and none beside it is vertical; anything else is horizontal. An open horizontal door draws its open tile; an open vertical door draws nothing.
- Fort tiles come from `assets/tilesets/fort_tileset.png`; `variant` picks the look (0 or 1).
- A cell holds one of a wall, a door, a fort or a chest (chests are below). If a hand-edited file lists a cell in more than one of wall, door, fort and chest, it plays as the chest, else the fort, else the door.

### Chests

Under `map_data`, `chests` is an optional list of chests, each a cell and the id of the weapon or consumable inside:

```json
"chests": [{"cell": [6, 3], "item": "vulnerary"}]
```

- A chest blocks movement like a wall (the `chest` terrain in `resources/terrain_data/chest.json`: fliers pass over it, as over walls), whether it's open or not. Keep at least one side of it reachable.
- Any player unit next to a closed chest (up, down, left or right) can choose **Chest** in its unit menu, as long as its inventory isn't full. The item goes into its inventory with full uses, the chest shows open (`assets/tilesets/chest_tileset.png`: closed, then open), and the unit's action ends. With two closed chests next to it, it opens the first going up, right, down, left.
- An unknown item id is reported as a warning when the level loads.
- In the map editor's Walls mode, pick **Chest** and its **Contents**, then left-click to place (painting over a chest changes what it holds) and right-click to erase. Hover a chest to see its contents in the status line. A cell holds one wall, door, chest or fort.

### Objective

Optional `objective` at the top level of the level file: how the level is won or lost.

```json
"objective": {
	"win":  [{ "type": "seize", "cells": [[12, 4]], "name": "the gate" }],
	"lose": [{ "type": "units_fall", "units": ["adelard"] },
			 { "type": "turns_pass", "turns": 10 }]
}
```

- The level is won when **any** `win` condition holds and lost when **any** `lose` condition holds. Losing is checked first, so a lord falling in the same fight as the last enemy is a defeat.
- **Losing every player unit always loses**, whatever `lose` says. It's built in, so `lose` only lists a level's extra conditions (an old file that lists `faction_defeated` for `player` still loads; that entry is dropped as redundant).
- `win` left out is a rout. `lose` left out (or empty) adds nothing beyond the built-in wipe.

| Type | List | Settings | Met when | Shown as |
|---|---|---|---|---|
| `faction_defeated` | win | `faction`: `enemy` | every enemy is defeated | Rout the enemy |
| `defeat_commander` | win | none | the unit marked `"commander": true` is defeated | Defeat the enemy commander |
| `seize` | win | `cells`: list of `[x, y]`; optional `name` | a unit uses the **Seize** command on one of the cells | Seize the gate (or "Seize the marked cell") |
| `escape` | win | `cells`: list of `[x, y]` | a unit uses the **Escape** command on one of the cells | Escape |
| `survive` | win | `turns` (1+) | that many enemy phases are over | Survive 3 turns |
| `units_fall` | lose | `units`: list of unit ids | any of them is defeated | Adelard falls / Adelard or Rowland falls |
| `turns_pass` | lose | `turns` (1+) | that many enemy phases are over without a win | 10 turns pass |
| *(built in)* | lose | none | every player unit is defeated | Your army is defeated |

- Turns count from 1 (the first player phase) and go up after each enemy phase, so "survive 3" and "3 turns pass" both resolve right after the third enemy phase.
- The older `{"type": "unit_defeated", "unit": "adelard"}` still reads, as `units_fall`.
- An unknown type, a condition in the wrong list (e.g. `seize` under `lose`), or missing settings are warned about ("Objective:") and dropped. Problems that need the level's units (no commander marked for `defeat_commander`, a `seize` with no cells, a `units_fall` id that isn't in the level, more than one commander, a commander that isn't an enemy) are warned about when the level loads, and **the map editor won't save** until they're fixed. A missing commander or unit never counts as defeated.
- **Adding a condition type** (code): a `Condition` subclass in `gameplay/map/objective.gd` plus one `CONDITION_TYPES` entry (its class, editor title, allowed lists and settings). The map editor builds its fields from the settings.

The map editor edits all of it in **Objective** mode: add or remove conditions in each list, set turns, pick units, name a seize point, and choose seize or escape cells on the map (click any number, then Confirm) (seize cells show in green and escape cells in gold, as in play). Mark the enemy commander with the **Enemy commander** checkbox in Units mode, and set an enemy's **AI** (strategy and team) there too. In Units mode, pick a character (or None plus a class, level, items and optionally "Override class stats") and click a cell. In Walls mode, pick Wall, Door, Chest (and its contents) or a Fort look, then left-drag to paint and right-drag to erase.

### Events

Optional `events` at the top level of the level file, by id: things that happen at the start of a turn. Each brings in its reinforcements, plays dialogue over the map and/or changes the goal:

```json
"events": {
	"wave_1": {
		"name": "Bandit wave",
		"trigger": { "type": "turn_start", "turn": 3, "phase": "enemy" },
		"actions": [
			{ "type": "dialogue", "dialogue": "bandits_spotted" },
			{ "type": "spawn" },
			{ "type": "dialogue", "dialogue": "hurry_up" }
		]
	}
}
```

- `trigger`: `turn_start` with `turn` (1+) and `phase` (`enemy` or `player`). `name` is optional; the editor shows "Turn 3 reinforcements" (or "Turn 3 event" with no units) without it. An event fires once.
- `actions` run **in order**, after that phase's banner:
  - `spawn` brings in every enemy placed with `"event": "wave_1"`, at its `start_cell`, or the nearest free cell it can stand on when that one's taken. They run in together from the next cell toward the map's nearest edge (or fade in where there's no room). An event with units but no `spawn` brings them in after its other actions.
  - `dialogue` plays `resources/dialogue/<dialogue>.json` over the map: portraits and the text box, with the map showing through (a `background` in the file is ignored in battle). A file that's missing or has no lines that load is skipped with a warning.
  - `objective` changes the goal: `{ "type": "objective", "win": [{ "type": "defeat_commander" }] }` replaces the level's win conditions with `win` (written like the objective's `win` list); the lose conditions stay. It applies as the event fires, so the objective panel and the end checks use it straight away. Turn counts (`survive`) still count from the level's first turn. Chapter 3 uses it: Rout until the Bandit Lord arrives, then Defeat Commander.
- The board changes as the event fires: arrivals count for the objective and act in that enemy phase straight away; the dialogue and run-in only show it.
- An enemy-phase arrival acts that same phase; a player-phase one waits for the enemy phase. Arrivals on turn 1's player phase are there from the start.
- Until they arrive, reinforcements don't count for the objective: **Rout is won when every enemy on the map is defeated**, even with a wave still to come.
- An event with an unknown or broken trigger, an unknown action type, a dialogue action with no file or a goal action without valid win conditions, or a unit pointing at a missing event, or a non-enemy with an event, is warned about and its units start on the map. The editor won't save an event that's broken, names a dialogue file that doesn't exist, changes the goal to one that can't work (Defeat Commander with no commander marked), or does nothing at all, or a Rout level whose every enemy arrives later.

The map editor's **Events** mode lists the events: "WHEN turn N's enemy/player phase starts, THEN, in order:" its steps. The **Enemies arrive** step (always there) lists its units: add them by choosing them on the map, or **Place new units** to place enemies straight into the event. **+ Add dialogue** adds a dialogue step (a dropdown of every file in `resources/dialogue`); **+ Change goal** adds a "Goal becomes:" step (Rout, Defeat Commander, or Survive N turns; at most one per event; Seize and Escape aren't offered since their cells are picked in Objective mode); ^ and v reorder the steps and X removes one. Units mode's **Arrives** dropdown sets an enemy's event too, and its **Quotes** rows and **Death quote** dropdown set quotes. Reinforcements are drawn faded with their turn ("T3") in the editor.

## Campaign: `resources/campaign.json`

The order the game plays in. `GameFlow` (an autoload) plays each chapter's intro, its level, then its outro; losing the battle replays it. Scenes don't know what comes after them, so reordering or adding chapters only changes this file.

```json
{ "chapters": [
	{ "id": "prologue", "intro": "prologue_intro", "level": "prologue", "outro": "prologue_outro" }
] }
```

| Field | Meaning |
|---|---|
| `id` | Unique among chapters |
| `intro`, `outro` | Optional. Dialogue ids (`resources/dialogue/<id>.json`); empty or left out means no cutscene |
| `level` | A level id (`resources/levels/<id>.json`) |

A chapter naming a missing dialogue or level file is reported and skipped; `test_campaign.gd` fails on it. `test_campaign_levels.gd` also fails when a chapter's level has a unit that can't be built (say, its class file is missing), a broken event, or a dialogue (cutscene, event step or quote) that doesn't load.

## Dialogue: `resources/dialogue/<id>.json`

One cutscene's conversation.

| Field | Meaning |
|---|---|
| `id` | Must match the file name |
| `background` | Optional. An image id: `assets/cutscenes/<id>.png`. Empty is a plain dark background |
| `lines` | The lines in order (below) |

Each line:

| Field | Meaning |
|---|---|
| `speaker` | A character id, or empty for narration (no name, both portraits dimmed). The portrait is `assets/portraits/<speaker>.png`; without one, the speaker just has no portrait |
| `portrait`, `name` | Optional. For a speaker without a character file (a generic bandit): `"portrait": "bandit", "name": "Bandit"` shows `assets/portraits/bandit.png` and that name. Either one alone also makes a speaker. With a `speaker`, they replace that character's portrait or name |
| `side` | Optional. `left` (default) or `right`. A portrait stays on its side until another speaker takes it |
| `text` | What they say |
| `background` | Optional. An image id to switch to from this line on, or `none` to clear it to the plain dark background. Without it, the background stays as it was. (So no image can be called `none.png`) |

A line with an unknown key, unknown speaker, missing portrait image or bad side is reported and dropped; the rest still play.

The same files play over the map during a battle (event dialogue and quotes); there, backgrounds are ignored so the map stays visible.

## Credits: `resources/credits.json`

What the credits show, after the last chapter and from the title screen's **Credits**: the title, each person with their role, then a closing line, rolling up over the title music.

```json
{ "title": "Flame Insignia",
  "people": [{ "name": "Ethan Cox", "role": "Mechanics Engineer" }],
  "closing": "Thanks for playing!" }
```

## Saves

### Campaign saves: `user://saves/slot_N.json`

Eight files, written between chapters (the "Save your progress?" prompt) and listed by **Load** on the title screen:

```json
{ "version": 1, "chapter_id": "chapter_2", "chapter_index": 1, "saved_at": "2026-11-07 15:07:48",
  "roster": { "adelard": { "level": 3, "experience": 40, "stats": { ... }, "current_hp": 22, "inventory": [ ... ] } } }
```

- `chapter_id` / `chapter_index`: the chapter to continue from. Loading finds it by id, so adding chapters doesn't break old saves; the index is the fallback.
- `roster`: each player character's `Unit.save_state()`, applied when a level loads (healed to full). Fallen characters are kept (casual mode: they return next chapter).
- A missing, corrupt or incomplete file reads as empty.

### Level saves

A level save is the level file plus `level_units`: each unit's position, whether it has moved or acted, and its `unit` state (level, EXP, stats, current HP, and items by id with uses left). Loading tolerates hand-edited or damaged saves: missing or wrong values fall back with a "Save data:" warning.

## Exporting the game

Godot 4 imports `.json` files as JSON resources, so they should be included in exported builds without extra setup. This hasn't been checked yet, since the project has no export preset. On the first export, check that units, classes and levels load in the exported game. If any data is missing, add `*.json` to the preset's "Filters to export non-resource files/folders".
