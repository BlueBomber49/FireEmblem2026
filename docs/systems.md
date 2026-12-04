# Systems overview

A short tour of how each part of the game works and where its code, data and tests live. For the fields in each JSON file, see [data-format.md](data-format.md). For the FE7 numbers behind the rules, see [fe7-reference.md](fe7-reference.md).

## How the pieces fit

```
boot.tscn ─► GameFlow (autoload)
               ├─ TitleScreen
               ├─ Cutscene     (intro / outro dialogue)
               ├─ SaveMenu     (between chapters, or Load from the title)
               ├─ Credits      (after the last chapter, or from the title)
               └─ Battle ─► Level (draws the map, units and camera)
                         ├─ TurnLoop ─► EnemyController / EnemyAI
                         ├─ Combat, Healing, Experience, Quotes (rules)
                         └─ UI (menus, forecasts, panels, overlays)
```

Scenes report back only through signals: `Cutscene.finished`, `Battle.ended(won)`, `SaveMenu.finished`, and so on. `GameFlow` decides which scene comes next. Inside a battle, `Battle` decides what input means, `Level` only draws, and the UI widgets only show what `Battle` hands them.

---

## Game flow and campaign

`boot.tscn` is the main scene. Its only job is to call `GameFlow.show_title()`. `GameFlow` is an autoload with no `class_name`, because a `class_name` would clash with the autoload name. It works through the chapters in `resources/campaign.json` as a small state machine (`INTRO → BATTLE → OUTRO → DONE`), and swaps scenes with `_swap_to()`, which frees the old scene first.

`Campaign.read()` parses the campaign file strictly and drops any chapter whose dialogue or level file is missing. Empty intros and outros are skipped. If you lose a battle, or choose Retry from the map menu, that battle replays from the chapter's start: the roster only changes on a win. Choosing Quit from the map menu goes back to the title, and likewise keeps nothing from the attempt; saves are untouched. After the last outro, `GameFlow` rolls the credits and then returns to the title.

The title screen shows "Press Start", then an `ActionMenu` with New Game, Credits and Quit. Load is added at the top only when a save exists. The title music keeps playing into the credits instead of starting over.

**Credits:** `Credits` reads `resources/credits.json` (`title`, `people` with `name` and `role`, and `closing`), so the team can change the text without touching code. It rolls the logo, title and names up the screen. Holding confirm speeds it up, cancel ends it, and the closing line waits in the middle until the player confirms.

**Files:**
- Scripts and scenes: `gameplay/flow/boot.gd`, `gameplay/flow/boot.tscn`, `gameplay/flow/game_flow.gd`, `gameplay/flow/campaign.gd`, `gameplay/flow/title_screen.gd`, `gameplay/flow/title_screen.tscn`, `gameplay/flow/credits.gd`, `gameplay/flow/credits.tscn`
- Data: `resources/campaign.json`, `resources/credits.json`
- Tests: `tests/gameplay/flow/test_game_flow.gd`, `tests/gameplay/flow/test_campaign.gd`, `tests/gameplay/flow/test_title_screen.gd`, `tests/gameplay/flow/test_credits.gd`. `tests/gameplay/test_campaign_levels.gd` checks that every chapter can actually be played (see Dev levels and testing).

## Cutscenes and dialogue

`DialogueData.read()` parses a `resources/dialogue/<id>.json` file into a list of lines. Each line has a `speaker`, a `side`, `text`, `face_outside` and `background`:
- `speaker` is a character id. An empty speaker means narration.
- `side` is one of `left`, `back_left`, `right` or `back_right`.
- `background` set to `"none"` clears the background image. An empty `background` keeps the current one.

Bad lines are dropped and reported.

`Cutscene` has four portrait slots and a text box:
- **Text:** types out at 40 characters per second.
- **Portraits:** the speaker is lit and the others are dimmed. Portraits face inward unless the line sets `face_outside`.
- **Input:** confirm finishes the line or moves to the next one. Cancel skips the rest of the scene. It emits `finished` when the scene ends.
- **Images:** portraits come from `assets/portraits/<speaker>.png` and backgrounds from `assets/cutscenes/<id>.png`. A missing portrait leaves its slot empty.

The same dialogue files also play over the map during a battle, for level events and for battle and death quotes (see Battle quotes, death quotes and drops). `Battle` is in its `SCENE` state while one plays.

**Files:**
- Scripts and scenes: `gameplay/cutscene/cutscene.gd`, `gameplay/cutscene/cutscene.tscn`, `gameplay/cutscene/dialogue_data.gd`
- Data: `resources/dialogue/`, `assets/portraits/`, `assets/cutscenes/`
- Tests: `tests/gameplay/cutscene/test_cutscene.gd`, `tests/gameplay/cutscene/test_dialogue_data.gd`. Fixtures are in `tests/fixtures/dialogue/`.

---

## Battle controller (input)

`Battle` is the input state machine for a level. Its states are `FREE`, `UNIT_SELECTED`, `MOVING`, `UNIT_MENU`, `ITEM_MENU`, `TARGETING`, `STAFF_TARGETING`, `TRADE_PICK`, `TRADING`, `COMBAT`, `SCENE`, `MAP_MENU`, `RETRY_CONFIRM`, `QUIT_CONFIRM`, `STATUS`, `CHAPTER_STATUS` and `STAT_GUIDE`. Input is ignored while the phase banner plays, outside the player phase, and while a unit moves, a fight plays out or dialogue is on screen. A controls hint along the bottom of the screen changes with the state.

- **Free:** confirm on one of your units that hasn't acted selects it. Confirm on an enemy marks its danger zone. Confirm anywhere else opens the map menu.
- **Selected:** confirm on a cell in range walks the unit along the traced arrow, or along the shortest path if the arrow doesn't end there. The unit menu then opens. Confirming on an enemy in reach (or a hurt ally, with a staff) walks there and opens the forecast straight away.
- **Unit menu:** built in this order: Escape, Seize, Attack, Staff, Chest, Open (a door), Item, Trade, Status, Wait. Each option appears only when it applies.
- **Targeting:** shows the `CombatForecast`. Up and down cycle targets. Left and right preview the other weapons that reach (`weapon_preview`). Confirming equips the previewed weapon, runs `Combat.resolve`, plays any battle quote, plays the strikes in the `CombatHpWindow`, awards drops and EXP, and marks the unit as having acted.
- **Map menu:** Status (the chapter status page), Stat Guide (what each stat does), Danger Zone, Retry, Quit and End. Retry and Quit share one confirmation menu, with "Keep playing" as the first option so a double-tapped confirm can't restart or quit by accident.
  - **Retry** makes `Battle` emit `ended(false)`. Run on its own (F6), it reloads the scene instead.
  - **Quit** makes `Battle` emit `quit_requested`, and `GameFlow` shows the title. Run on its own (F6), it closes the game instead.
- **Cancel:** backs out one step at a time. Cancelling out of the unit menu undoes the move.
- **Keys and mouse:** the unit key (A) acts without moving, the status key (R) opens the status screen of the unit under the cursor, and D toggles the danger zone. The mouse moves the cursor, left click confirms and right click cancels, or opens a unit's status screen when nothing is selected.

Every finished action calls `turn_loop.on_player_action_completed()`. Fights use a swappable `roll` Callable (0–99), so tests can script the outcome.

**Sound and music:** each strike plays a sound picked by what happened: a crit sound on a crit, an arrow for bows, a fireball for anima magic, a random sword sound otherwise, and a whoosh on a miss. Heals, chests and menu presses have their own sounds. The level music dips under the level-up screen. `UiSound` plays the shared cancel sound, at most once per frame.

**Files:**
- Scripts and scenes: `gameplay/battle.gd`, `gameplay/battle.tscn`, `gameplay/ui/ui_sound.gd`, `resources/ui_theme.tres`
- Sounds: `assets/audio/`
- Tests: `tests/gameplay/test_battle.gd`, `tests/gameplay/test_battle_events.gd`, `tests/gameplay/test_battle_combat_hp.gd`, `tests/gameplay/ui/test_ui_sound.gd`

## Turn loop and phases

`TurnLoop` runs the phases (`PLAYER`, `ENEMY` and `COMPLETE`) and emits `phase_changed`, `turn_changed`, `units_arrived`, `objective_changed` and `finished(won)`.

1. **Player phase:** resets the player units, heals player units standing on healing terrain (a fort gives back 20% of max HP), fires any events for this turn and phase, then waits for the phase banner. It ends when every living player unit has acted, or when the player chooses End.
2. **Enemy phase:** enemies on healing terrain heal first, then enemies act one at a time. Each enemy's action is planned against the board as it stands at that moment, then run as HEAL, MOVE, ATTACK or WAIT. Before an attack lands, the loop checks that the target is still alive and in range.
3. **End of the round:** the turn counter goes up, the objective is checked (this is when Survive and Turns Pass trigger), and the next player phase starts.

**Events** are listed in the level file. Each one has a `turn_start` trigger (a turn and a phase) and a list of actions:
- `spawn`: the units placed with this event's id arrive (reinforcements, through `Level.arrive`).
- `dialogue`: a dialogue file plays over the map.
- `objective`: the level's win conditions are replaced; the lose conditions stay.

The objective is checked after every action. `PhaseBanner` slides in, holds, and slides out, and it is awaited, so nothing acts while it is on screen.

**Files:**
- Scripts and scenes: `gameplay/turn_loop.gd`, `gameplay/ui/phase_banner.gd`, `gameplay/ui/phase_banner.tscn`
- Art: `assets/banners/`
- Tests: `tests/gameplay/test_turn_loop.gd`, `tests/gameplay/ui/test_phase_banner.gd`, `tests/gameplay/test_battle_events.gd`

## Combat

`Combat` is a set of static FE7 formulas. It never changes a unit; `Battle` applies the results.

**Formulas:**
- **Attack speed** = Spd − max(0, weapon weight − Con)
- **Attack** = Str (or Mag for magic) + (Might + triangle bonus) × 2 if the weapon is effective against the target
- **Defense** = Def (or Res against magic) + terrain defense
- **Hit** = weapon Hit + 2·Skl + Lck/2 + 15 × triangle
- **Avoid** = 2 × attack speed + Lck + terrain avoid
- **Crit** = weapon Crit + Skl/2 + class crit bonus, minus the target's Lck

A crit does 3× damage.

**Heal on hit:** a weapon with `heal_amount` and `heal_radius` (Darkfire, for example) heals the attacker and every ally within `heal_radius` tiles by `heal_amount` each time it hits. The HP window shows the heal as "+N".

**Rules:**
- **Weapon triangle:** sword beats axe, axe beats lance, lance beats sword. Anima beats light, light beats dark, dark beats anima. Knives lose to sword, lance and axe but beat magic. Bows and staves are outside the triangle.
- **Terrain:** fliers get no terrain bonuses.
- **Doubling:** a unit strikes twice when its attack speed is at least 4 higher than its opponent's.
- **Strike order:** attacker, then the defender's counter if its weapon reaches, then the second strike of whichever side doubles. The fight stops at 0 HP.
- **True hit:** an attack lands when the average of two 0–99 rolls is below the displayed Hit. Crit uses a single roll.

`forecast()` returns two `ForecastSide`s, which both the forecast panel and the enemy AI use.

**Files:**
- Scripts and scenes: `gameplay/combat.gd`, `gameplay/ui/forecast_side.gd`, `gameplay/ui/combat_forecast.gd`, `gameplay/ui/combat_forecast.tscn`
- Tests: `tests/gameplay/test_combat.gd`, `tests/gameplay/ui/test_combat_forecast.gd`, `tests/gameplay/ui/test_forecast_side.gd`

## Experience and level ups

After a fight, each player unit that took part, survived and is below level 20 gains EXP using the FE7 formulas:
- **No damage dealt:** 1 EXP.
- **Damage dealt:** EXP based on the level gap and the class's `class_power`.
- **Kill:** a kill bonus on top, plus extra for a commander or a thief.

Healing with a staff gives a fixed amount of EXP set on the staff (FE7: Heal 11, Mend 12).

A single fight gives at most 100 EXP. Every 100 EXP is a level. At each level up, every stat except Mov and Con rolls against its growth rate, up to the class cap. If every roll fails, one stat that is still below its cap rises anyway, picked at random, so no level up is empty.

**On screen:** `ExpPopup` fills the EXP bar (rolling over in a new colour on a level up) and closes itself. `LevelUpScreen` then shows a "LEVEL UP!" banner, ticks the level up, and pops in each stat that rose, once per level gained. `LevelUpInfo` holds what it shows.

**Files:**
- Scripts and scenes: `gameplay/experience.gd`, `gameplay/ui/exp_popup.gd`, `gameplay/ui/exp_popup.tscn`, `gameplay/ui/level_up_screen.gd`, `gameplay/ui/level_up_screen.tscn`, `gameplay/ui/level_up_info.gd`
- Tests: `tests/gameplay/test_experience.gd`, `tests/gameplay/ui/test_exp_popup.gd`, `tests/gameplay/ui/test_level_up_screen.gd`, `tests/gameplay/ui/test_level_up_info.gd`

## Enemy AI

The AI only chooses actions; `TurnLoop` carries them out.

**EnemyController** keeps one `EnemyAI` per enemy. Strategies come from the level file (`strategy` and `team` on the unit) and default to aggressive. At the start of the enemy phase it calls `begin_enemy_turn`. It then re-plans each enemy just before that enemy acts, passing in the allies that haven't acted yet.

**`EnemyAI.take_turn`** works like this:
1. **Heal:** at or below 40% HP with a healing item, the enemy heals.
2. **Stationary:** attacks from its own cell or waits.
3. **Defensive:** waits. At the start of each enemy phase, if any member of its team could reach and attack a player, the whole team turns aggressive for the rest of the level.
4. **Aggressive:** attacks if it can, otherwise moves toward the nearest player.

**Choosing a target:** `EnemyAIHelpers` tries every reachable cell against every player and ranks the options in this order:
1. A likely kill (damage × strikes ≥ HP and Hit ≥ 50).
2. Expected damage dealt.
3. Expected counter damage, lower first.
4. Not blocking an ally's only attack cell.
5. Random among the rest.

**Choosing where to move:** the cell closest to the nearest player wins. Ties go to not blocking allies, then to the best terrain defense + avoid, then to random.

`EnemyAIContext` connects the AI to the real board. It uses `Pathfinding` for movement, `Combat.forecast` for the numbers, and handles who is standing where.

**Files:**
- Scripts: `gameplay/ai/enemy_ai.gd`, `gameplay/ai/enemy_controller.gd`, `gameplay/ai/enemy_ai_context.gd`, `gameplay/ai/enemy_ai_helpers.gd`, `gameplay/ai/enemy_ai_action.gd`, `gameplay/ai/enemy_ai_combat_result.gd`
- Docs: `docs/enemy-ai-guide.md` (out of date; see Known gaps)
- Test level: `resources/levels/dev/ai.json`
- Tests: `tests/gameplay/ai/test_enemy_ai.gd`, `tests/gameplay/ai/test_enemy_controller.gd`, `tests/gameplay/ai/test_enemy_ai_context.gd`

## Objectives and win/loss

`Objective` holds a list of win conditions and a list of lose conditions. `outcome()` checks them in this order:
1. **All player units defeated:** always a loss.
2. **Any lose condition met:** a loss. Losses are checked before wins, so if a lord dies in the same fight as the last enemy, it is still a defeat.
3. **Any win condition met:** a win.

**Win conditions:**
- `faction_defeated`: defeat every enemy (rout). This is the default. Reinforcements that haven't arrived yet don't count.
- `defeat_commander`: defeat the enemy marked as commander.
- `seize`: use the Seize command on a green cell.
- `escape`: use the Escape command on a gold cell.
- `survive`: last N turns.

**Lose conditions:**
- `units_fall`: any of the listed units is defeated.
- `turns_pass`: N turns go by.

Turn-based conditions are met once the turn counter passes N. Reinforcements are level `events` (`spawn` actions run at the start of a given turn and phase), not objectives. An `objective` event action can change the win conditions partway through a level.

`ObjectivePanel` sits in a top corner and shows the goal ("Seize the gate") and how it's going ("Enemies left: 5", "Turn 3/5"). `ObjectiveInfo` builds those lines from the `Objective`. The map menu's Status page (`ChapterStatus`) shows the goal, what loses it, the turn, and how many units each side has left.

At the end, `EndScreen` shows "Stage Clear" or "Defeat", and confirming makes `Battle` emit `ended(won)`.

**Files:**
- Scripts and scenes: `gameplay/map/objective.gd`, `gameplay/map/level_state.gd`, `gameplay/ui/end_screen.gd`, `gameplay/ui/end_screen.tscn`, `gameplay/ui/objective_panel.gd`, `gameplay/ui/objective_panel.tscn`, `gameplay/ui/objective_info.gd`, `gameplay/ui/chapter_status.gd`, `gameplay/ui/chapter_status.tscn`
- Tests: `tests/gameplay/map/test_objective.gd`, `tests/gameplay/ui/test_end_screen.gd`, `tests/gameplay/ui/test_objective_panel.gd`, `tests/gameplay/ui/test_objective_info.gd`, `tests/gameplay/ui/test_chapter_status.gd`

## Battle quotes, death quotes and drops

`Quotes` decides which dialogue plays when, like FE's boss quotes. `Battle` plays what it returns over the map.
- **Battle quotes** belong to enemies (`quotes` on the unit in the level file). When an enemy fights a player unit, whoever started it, the enemy's quote for that character plays, or else its quote for anyone. Each quote plays at most once per attempt at the level (`LevelState.played_quotes`). If the quote that fits has already played, nothing plays; it doesn't fall back to the anyone quote.
- **Death quotes** play when their unit falls, whoever killed it. The unit's own `death_quote` in the level file wins; otherwise its character file's `death_quote` is used. Player units can have them too.

Boss quote files are named `level_<n>_boss_attack.json` and `level_<n>_boss_death.json`.

**Drops:** an enemy's `drops` list (`[{"item": "vulnerary", "chance": 25}]`) is rolled entry by entry when a player unit kills it, whether on attack or on a counter. Each item that rolls in goes to the killer, and `ItemPopup` shows "Got <item>". A drop is lost when the killer's inventory is full.

**Files:**
- Scripts and scenes: `gameplay/quotes.gd`, `gameplay/battle.gd`, `gameplay/map/unit_reference.gd`, `gameplay/ui/item_popup.gd`, `gameplay/ui/item_popup.tscn`
- Data: `resources/dialogue/`
- Tests: `tests/gameplay/test_quotes.gd`, `tests/gameplay/test_battle.gd`

---

## Map and rendering

**Layers:** a map is made of named `MapLayer`s. Each layer has a terrain id, a `z` order, and a list of painted corner **vertices**, not cells.

**Drawing terrain:** `Level.rebuild()` draws one `TileMapLayer` per map layer, lowest `z` first. For each cell:
1. `CornerMask` turns the layer's vertices into a 4-bit corner mask.
2. `TerrainType` (a `.tres` file) maps each of the 15 non-empty masks to a tile in a 5×3 atlas block.

**Walls, doors, forts and chests** are separate: they are stored per cell and drawn above the terrain. `WallTiles` picks each wall tile from its neighbours (a flat top or a brick face). `ChestTiles` draws a chest closed or open.

**Doors and chests in play:** a unit next to a closed door can Open it. A unit next to a closed chest, with room in its inventory, can take the chest's item (`ItemPopup` shows "Got <item>"). Opened doors and chests are saved in the level state.

**Camera:** on a map taller than the screen the camera stays centred. When the cursor comes within 2 rows of the top, the camera nudges down just enough to show the top row whole. It goes back once the cursor is 6 or more rows from the top, so working near the top doesn't make it bounce (`Level.follow_cell`).

**Units:** each unit is a `LevelUnit` (an `AnimatedSprite2D`) drawn over a `LevelUnitState`. `SpriteFramesBuilder` slices the 32×32 battle-pack sheets into idle, walk and attack animations.

`Level` also handles:
- walking tweens
- tints for selected units and units that have acted
- fading out defeated units
- healing effects over healed units (`HealingEffect`)
- placing arriving reinforcements on the nearest free cell
- carrying the roster between chapters

**Files:**
- Scripts: `gameplay/map/level.gd`, `gameplay/map/map_data.gd`, `gameplay/map/map_layer.gd`, `gameplay/map/level_tile_set.gd`, `gameplay/map/corner_mask.gd`, `gameplay/map/wall_tiles.gd`, `gameplay/map/chest_tiles.gd`, `gameplay/map/terrain_type.gd`, `gameplay/map/sprite_frames_builder.gd`, `gameplay/map/level_unit.gd`, `gameplay/map/healing_effect.gd`
- Data and art: `resources/terrain/`, `resources/levels/`, `assets/tilesets/`, `assets/battle_pack/`
- Tests: `tests/gameplay/map/test_level.gd`, `tests/gameplay/map/test_map_data.gd`, `tests/gameplay/map/test_corner_mask.gd`, `tests/gameplay/map/test_wall_tiles.gd`, `tests/gameplay/map/test_terrain_type.gd`

## Terrain rules

The art and the rules are separate:
- **`TerrainType`** (`resources/terrain/*.tres`) is the art only.
- **`TerrainData`** (`resources/terrain_data/*.json`) is the rules: defense, avoid, `heal_percent`, and the movement cost for each movement group (`-1` means impassable).

Each rules file lists the tile ids it covers. For example, `plains` covers grass and dirt. A tile that no rules file claims counts as plains.

`MapData.rules_terrain_at()` decides which terrain a cell counts as, using a majority rule:
1. The highest layer that covers 3–4 of the cell's corners wins.
2. Forest also wins with a straight half edge, through `half_edge_counts`.
3. A cell with fewer than 3 painted corners is impassable.
4. Walls and doors always override the painted terrain.

**Files:**
- Scripts: `gameplay/map/terrain_data.gd`, `gameplay/map/terrain_type.gd`, `gameplay/map/map_data.gd`
- Panel: `gameplay/ui/terrain_panel.gd`, `gameplay/ui/terrain_info.gd`
- Data: `resources/terrain_data/`, `resources/terrain/`
- Tests: `tests/gameplay/map/test_terrain_data.gd`, `tests/gameplay/ui/test_terrain_panel.gd`

## Pathfinding, ranges and danger zone

**Pathfinding:** `Pathfinding` runs Dijkstra over the tile grid using terrain cost by the class's movement type. Neighbours are tried in a fixed order, so ties always break the same way. Hostile units block movement. Allies can be passed through but not stopped on. Its main queries are `reachable_cells()` and `find_path()`.

**Ranges:** `UnitRanges.compute()` returns four sets of cells:
- `move_cells`: where the unit can end its move.
- `threat_cells`: every cell it can hit from any move cell, using every weapon it carries and can use.
- `attack_cells`: `threat_cells` minus `move_cells` (the red fringe).
- `staff_cells`: what its staves reach beyond the blue and red (the green fringe). Staff reach is never part of the threat.

Hover ranges, the danger zone and the AI all use these.

**Danger zone:** `DangerZone` keeps two things:
- a global on/off switch (the D key, or Danger Zone in the map menu)
- a set of marked enemies, shown in a deeper red

It is recomputed after every action and whenever the unit menu opens, so it previews the threat at the unit's new cell. Stationary enemies only threaten from where they stand.

**Overlays:** `RangeOverlay` draws the blue, red and green range tiles, the danger zone, and the seize and escape cells. `PathArrow` draws the movement arrow.

**Files:**
- Scripts: `gameplay/map/pathfinding.gd`, `gameplay/map/unit_ranges.gd`, `gameplay/danger_zone.gd`, `gameplay/ui/range_overlay.gd`, `gameplay/ui/path_arrow.gd`
- Tests: `tests/gameplay/map/test_pathfinding.gd`, `tests/gameplay/map/test_unit_ranges.gd`, `tests/gameplay/test_danger_zone.gd`, `tests/gameplay/ui/test_range_overlay.gd`, `tests/gameplay/ui/test_path_arrow.gd`

## Units and stats

A unit is built in three layers:
1. **Placement:** `UnitReference` is a unit's entry in the level file. It is either a named character, or a generic unit with a class, level, items and optional stat overrides. It also holds the unit's faction, cell and facing, plus the enemy-only fields `commander`, `strategy` and `team`.
2. **Definitions:** `UnitData` (a character) and `ClassData` (movement type, base stats, growths, caps, usable weapon types, crit bonus, class power, tags and sprite template).
3. **Runtime:** `Unit` holds level, EXP, its own `Stats`, current HP and an `Inventory`. Movement always comes from the class.

Two more classes sit on top:
- **`LevelUnitState`** places a `Unit` on the board: its cell, facing, and whether it has moved or acted.
- **`LevelState`** is the whole level: map data, units, held-back reinforcements, events, the objective, the turn, and the seized and escaped flags.

**Files:**
- Scripts: `gameplay/map/unit.gd`, `gameplay/map/unit_data.gd`, `gameplay/map/class_data.gd`, `gameplay/map/stats.gd`, `gameplay/map/unit_reference.gd`, `gameplay/map/level_unit_state.gd`, `gameplay/map/level_state.gd`, `gameplay/enums.gd`
- Data: `resources/classes/`, `resources/characters/`
- Tests: `tests/gameplay/map/test_unit.gd`, `tests/gameplay/map/test_unit_data.gd`, `tests/gameplay/map/test_class_data.gd`, `tests/gameplay/map/test_stats.gd`, `tests/gameplay/map/test_unit_reference.gd`, `tests/gameplay/map/test_level_unit_state.gd`, `tests/gameplay/map/test_level_state.gd`, `tests/gameplay/test_enums.gd`

## Items and inventory

An `Inventory` holds up to 5 `InventoryItem`s. Each one wraps a shared `ItemData`, which is either a `WeaponData` or a `ConsumableData`.

- **Equipped weapon:** the first weapon in the list that the class can use. `Unit.equip(i)` moves a weapon to the front.
- **Weapons:** have might, hit, crit, weight, range and `effective_against` tags. They have no uses.
- **Consumables:** track their own `uses_left`. Vulnerary heals 10 and Elixir heals fully, each with 3 uses. `Unit.use_item(i)` heals the unit, uses up one charge, and removes the item when it runs out.

`ItemMenu` lists the unit's items and offers Equip or Use. Using an item ends the unit's action; equipping doesn't.

**Trading:** Trade appears in the unit menu when another player unit is next to the selected one. `TradeMenu` shows both inventories side by side. Pick an item on one side, then an item or an empty slot on the other, and they swap or the item moves across. Trading doesn't end the unit's action: the unit menu comes back, but the move can no longer be undone.

**Files:**
- Scripts and scenes: `gameplay/map/inventory.gd`, `gameplay/map/inventory_item.gd`, `gameplay/map/item_data.gd`, `gameplay/map/weapon_data.gd`, `gameplay/map/consumable_data.gd`, `gameplay/ui/item_menu.gd`, `gameplay/ui/item_menu.tscn`, `gameplay/ui/trade_menu.gd`, `gameplay/ui/trade_menu.tscn`
- Data: `resources/weapons/`, `resources/consumables/`
- Tests: `tests/gameplay/map/test_inventory.gd`, `tests/gameplay/map/test_item_validation.gd`, `tests/gameplay/map/test_weapon_data.gd`, `tests/gameplay/ui/test_item_menu.gd`, `tests/gameplay/ui/test_trade_menu.gd`

## Staves and healing

A `StaffData` is an `ItemData` but deliberately not a `WeaponData`: a staff never attacks, counters or counts as equipped. Staves always hit and have no limited uses. Each has a base `heal` (restored HP is that plus the user's Magic, but never more than the target is missing), a `min_range` and `max_range`, and a fixed EXP reward.

`Healing` holds the rules, and like `Combat` it never changes a unit:
- `staves_reaching()`: which of a unit's usable staves reach a given distance.
- `heal_targets()`: the hurt allies a healer can reach from where it stands, nearest first.
- `heal_amount()`: what a heal actually restores.

Staff appears in the unit menu when there is a target. `HealForecast` shows who heals, with which staff, and the target's HP before and after; left and right switch staves. `Battle` applies the heal and plays a `HealingEffect`.

**Files:**
- Scripts and scenes: `gameplay/healing.gd`, `gameplay/map/staff_data.gd`, `gameplay/ui/heal_forecast.gd`, `gameplay/ui/heal_forecast.tscn`, `gameplay/map/healing_effect.gd`
- Art: `assets/healing_effects.png` (the full sheet of eight effects is `assets/healing_effects_all.png`)
- Tests: `tests/gameplay/test_healing.gd`

---

## Data and persistence

Both halves are JSON, but they do different jobs:
- **Game data** is authored content in `resources/`. The game only reads it, and loading is **strict**: a bad file is rejected.
- **Saves** are player progress written to `user://saves/`. Loading is **forgiving**: a bad value falls back to a default.

A save refers to game data only by id (character ids, item ids).

### Game data

`GameData` is a static registry, loaded lazily the first time it is used.
1. **Load order:** classes, weapons, consumables and terrain come first. Characters come last, because they refer to classes and items.
2. **Strict checks:** each file goes through a strict `_Reader` that catches unknown keys (typos), wrong types, bad names, missing fields and an `id` that doesn't match the file name. Each data class also runs its own `validate()`.
3. **On failure:** a bad file is skipped and its errors go into `load_errors()`.

`JsonUtil` converts JSON floats to ints and `Vector2i`s.

**Files:**
- Scripts: `gameplay/game_data.gd`, `gameplay/json_util.gd`
- Docs: `docs/data-format.md`
- Tests: `tests/gameplay/test_game_data.gd`, which fails if any real data file has an error. Fixtures are in `tests/fixtures/game_data/`.

### Saves and roster carry-over

There are 3 save slots, stored as `user://saves/slot_<n>.json`. Each file holds `version`, `chapter_id`, `chapter_index`, `saved_at` and `roster`. The roster maps each character id to `Unit.save_state()`: level, EXP, stats, HP and inventory. The unit's identity comes from the level's placement, not the save.

**Carry-over between chapters:**
1. `GameFlow.roster` is handed to `Level.roster`.
2. `Level.apply_roster()` restores each player character and heals them to full.
3. Winning merges `Level.collect_roster()` back into `GameFlow.roster`. Fallen units are included, because this is casual mode.
4. Losing keeps nothing.

**Save menu:** between chapters, `GameFlow` shows `SaveMenu` (Save or Continue → choose a slot → confirm overwrite). Load on the title screen resumes from the saved chapter.

**Loading a save:** `Unit.apply_saved_state()` reads through `SaveUtil`, which falls back to defaults and warns on bad values. Level and EXP are clamped, and stats are capped by the class.

**Files:**
- Scripts and scenes: `gameplay/save_util.gd`, `gameplay/flow/save_slots.gd`, `gameplay/flow/save_menu.gd`, `gameplay/flow/save_menu.tscn`
- Related code: `gameplay/map/unit.gd`, `gameplay/map/level.gd`, `gameplay/flow/game_flow.gd`
- Tests: `tests/gameplay/flow/test_save_slots.gd`, `tests/gameplay/flow/test_save_menu.gd`, `tests/gameplay/test_save_util.gd`, `tests/gameplay/map/test_unit_save.gd`. Shared helpers are in `tests/save_data_test.gd`.

---

## UI panels and menus

Everything in `gameplay/ui/` is display-only and reports back through signals. `Battle` drives all of these unless the table says otherwise.

| Widget | What it does |
|---|---|
| `ActionMenu` (`action_menu.gd`, `.tscn`) | Generic command list. Used as the unit menu, the Retry and Quit confirmation, and also by TitleScreen and SaveMenu |
| `map_menu.tscn` | An `ActionMenu` with Status, Stat Guide, Danger Zone, Retry, Quit and End |
| `ChapterStatus` | The map menu's Status page: goal, what loses it, turn, and units left on each side |
| `StatGuide` | The map menu's Stat Guide page: one line on what each stat does. Keep its text in step with `Combat`'s formulas |
| `ItemMenu` | Inventory list with an Equip or Use submenu |
| `TradeMenu` | Two inventories side by side for trading |
| `ItemPopup` | "Got <item>" after a chest or a drop |
| `CombatForecast` + `ForecastSide` | Attack preview: HP, damage, hit, crit, number of strikes, triangle colour, and `<` `>` to switch weapons |
| `HealForecast` | Staff preview: healer, staff, and the target's HP before and after |
| `CombatHpWindow` | Both fighters' HP bars during a fight, counting down each strike's damage. Holding confirm speeds it up |
| `TerrainPanel` + `TerrainInfo` | Terrain under the cursor: name, defense, avoid, move cost and heal % |
| `UnitPanel` + `UnitInfo` | Hovered unit: portrait, name, class, level and HP. `UnitInfo` is shared by the item menu and status screen |
| `ObjectivePanel` + `ObjectiveInfo` | The goal and how it's going |
| `StatusScreen` | Full unit sheet, with growth rates for player units. Up and down cycle through units |
| `MapCursor` | Animated cursor kept inside the map. Emits `moved(cell)` |
| `RangeOverlay`, `PathArrow` | Range tiles and the movement arrow (see Pathfinding, ranges and danger zone) |
| `PhaseBanner`, `ExpPopup`, `LevelUpScreen`, `EndScreen` | Phase banner, EXP bar, level-up screen, Stage Clear / Defeat |

`UiLayout` holds the shared layout numbers (margins, the strip kept clear for the controls hint) and the helper that pins a panel to a corner.

**Tests:** `tests/gameplay/ui/` has one `test_<widget>.gd` per widget. `TerrainInfo`, `HealForecast`, `ItemPopup`, `StatGuide` and `map_menu.tscn` have no tests of their own.

## Window scaling

The game draws at 640×360 and scales up by whole multiples (`stretch/scale_mode="integer"`), with black bars filling any leftover space. At startup, `WindowControls` (an autoload) sizes the window to the largest multiple that fits 85% of the screen, retina displays included. F11 or Alt+Enter toggles fullscreen, and F3 shows a scale readout. It doesn't resize the window in headless runs or when the game runs embedded in the editor.

**Files:** `gameplay/window_controls.gd`, `project.godot` (`[display]`), `tests/gameplay/test_window_controls.gd`

## Map editor

Run `editor/map_editor.tscn` directly. It wraps a `Level` and has five modes:
- **Terrain:** paint and erase vertices with an N×N brush, and add or remove layers.
- **Walls:** paint walls and doors per cell.
- **Units:** place, move and delete units, and edit them in an inspector. A named character can be placed only once. Enemies also get commander, strategy and team.
- **Objective:** edit the win and lose conditions, and pick seize and escape cells on the map.
- **Events:** set up reinforcements by turn and phase.

**Undo:** every change snapshots `LevelState.toJson(false)`, up to 200 steps.

**Saving:** writes `{version, map_data, events, objective}`. You can't save while the objective or events have problems.

**Files:** `editor/map_editor.gd`, `editor/map_editor.tscn`, `tests/editor/test_map_editor.gd`

## Dev levels and testing

**Dev levels:** `resources/levels/dev/` holds small copies of the prologue for trying one mechanic at a time. Open one and run it with F6:

| Level | What it tests |
|---|---|
| `seize` | Seize objective |
| `commander` | Defeat-the-commander objective |
| `survive` | Survive objective |
| `turns_pass` | Turns Pass lose condition |
| `escape` | Escape objective |
| `reinforcements` | Reinforcement events |
| `ai` | Enemy AI strategies |
| `weapons` | Comparing weapons in the forecast |

Each scene uses `dev_level.gd`, which loads `battle.tscn` with the chosen level and can make listed enemies stationary. The real campaign never loads these.

**Tests:** tests use GUT (`addons/gut/`, configured in `.gutconfig.json`). `tests/` mirrors `gameplay/`, with `tests/editor/` for the map editor and `tests/fixtures/` for test data. Run them from the command line with:

```
godot --headless --path . -s addons/gut/gut_cmdln.gd
```

Run `godot --headless --path . --import` first on a fresh clone or after adding a `class_name`. Check the "Scripts" count in GUT's summary: a test file that fails to compile is skipped without any error.

`tests/gameplay/test_campaign_levels.gd` guards the real campaign: every chapter's level loads and every unit on it can be built, every event is valid, every dialogue it uses loads, every seize point can be stood on, and each boss keeps its death quote. Re-placing a unit in the map editor starts it fresh, which has dropped death quotes before, so update that test's boss list when a boss changes on purpose.

**Files:** `resources/levels/dev/README.md`, `resources/levels/dev/dev_level.gd`, `.gutconfig.json`, `tests/`

---

## Known gaps and stale spots

- **Five terrains can't be painted.** Fort, village, mountain, river and cliff have rules files but no tile art (`resources/terrain/*.tres`), so they can't be placed on a map.
- **Weapons aren't limited.** There are no weapon uses (durability) and no weapon ranks.
- **`docs/enemy-ai-guide.md` is out of date.** It still points to `core/ai/` and lists as future work things that now exist: `Pathfinding`, `Combat`, `EnemyController` and `TurnLoop`.
- **README is partly out of date.** Some of the folder guide predates the turn loop, AI, objectives and saves.
