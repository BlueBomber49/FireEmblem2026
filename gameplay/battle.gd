class_name Battle
extends Node2D
## The playable map: a Level plus the cursor, menus, forecast and terrain
## panel, and the rules for what confirm, cancel, the unit key and the arrows
## do in each state. Level only draws; this node decides.
##
## Keyboard: arrows move the cursor, confirm (Z / Enter / Space) selects and
## commits, cancel (X / Esc) backs out, unit (A) acts without moving, status
## (R / pad Y) opens the status screen of the unit under the cursor, and
## danger_zone (D / right shoulder) shows or hides every enemy's threat.
## Mouse: hovering moves the cursor (or picks the target in the forecast), left
## click confirms (anywhere, in the forecast), right click cancels, or opens the
## status screen of a unit when nothing is selected.
##
## Ranges: hovering a unit shows where it can move (blue) and attack (red), with
## any weapon it carries; your units that have acted show nothing. Confirm on an
## enemy marks it, so its threat stays drawn in a deeper red. The danger zone
## follows a unit's projected move once its unit menu opens, and hides during
## the enemy phase.

## The level is over; GameFlow decides what plays next.
signal ended(won: bool)
## The player chose Quit in the map menu: GameFlow goes back to the title.
signal quit_requested
## A player unit gained EXP after a fight: [param level_ups] holds one entry per
## level gained (stat -> amount), from Experience.gain. A hook for UI.
signal experience_gained(unit_id: String, amount: int, level_ups: Array[Dictionary])
## A player unit took an item a fallen enemy dropped. A hook for UI and tests.
signal item_dropped(unit_id: String, item_id: StringName)
## A dialogue (an event step or a quote) went up over the map.
signal dialogue_shown(dialogue_id: StringName)
## A battle or death quote's turn came (emitted even with banners off, for tests).
signal quote_played(dialogue_id: String)

enum State { FREE, UNIT_SELECTED, MOVING, UNIT_MENU, ITEM_MENU, TARGETING, COMBAT, MAP_MENU, STATUS,
		TRADE_PICK, TRADING, SCENE, STAFF_TARGETING, CHAPTER_STATUS, RETRY_CONFIRM, STAT_GUIDE, QUIT_CONFIRM }

const CURSOR_DIRECTIONS := {
	&"ui_left": Vector2i.LEFT,
	&"ui_right": Vector2i.RIGHT,
	&"ui_up": Vector2i.UP,
	&"ui_down": Vector2i.DOWN,
}
## While targeting: up goes to the previous target, down to the next.
const TARGET_STEPS := {
	&"ui_up": -1,
	&"ui_down": 1,
}
## While targeting: left / right compare the weapons that reach the target.
const WEAPON_STEPS := {
	&"ui_left": -1,
	&"ui_right": 1,
}

const PLAYER_MUSIC: AudioStream = preload("res://assets/audio/Music/player_phase.ogg")
const ENEMY_MUSIC: AudioStream = preload("res://assets/audio/Music/enemy_phase.ogg")
const VICTORY_MUSIC: AudioStream = preload("res://assets/audio/Music/Victory.mp3")
const MELEE_SFX_1: AudioStream = preload("res://assets/audio/SFX/Sword Attack/Sword Attack 1.wav")
const MELEE_SFX_2: AudioStream = preload("res://assets/audio/SFX/Sword Attack/Sword Attack 5.wav")
const MELEE_SFX_3: AudioStream = preload("res://assets/audio/SFX/Sword Attack/Sword Attack 6.wav")
const MELEE_SFX_4: AudioStream = preload("res://assets/audio/SFX/Sword Attack/Sword Attack Short 1.wav")
const RANGED_SFX: AudioStream = preload("res://assets/audio/SFX/shoot-arrow.mp3")
const MAGIC_SFX: AudioStream = preload("res://assets/audio/SFX/fireball_sfx.mp3")
const MISS_SFX: AudioStream = preload("res://assets/audio/SFX/whoosh-miss.mp3")
const CRIT_SFX: AudioStream = preload("res://assets/audio/SFX/crit_hit.mp3")
const BUTTON_PRESS: AudioStream = preload("res://assets/audio/SFX/button-press.wav")
const HEAL_SFX: AudioStream = preload("res://assets/audio/SFX/heal_sfx.mp3")
const CHEST_SFX: AudioStream = preload("res://assets/audio/SFX/chest_open.ogg")
const DOOR_SFX: AudioStream = preload("res://assets/audio/SFX/door_open.ogg")
## The "+N" that rises over any healed unit: colour, rise and timing.
const HEAL_NUMBER_COLOR := Color(0.45, 1.0, 0.5)
const HEAL_NUMBER_RISE := 12.0
const HEAL_NUMBER_SECONDS := 0.8
## How far the music drops under the level-up screen, and how long the fade takes.
const MUSIC_DUCK_DB := -12.0
const MUSIC_DUCK_SECONDS := 0.25
const CutsceneScene: PackedScene = preload("res://gameplay/cutscene/cutscene.tscn")

@onready var level: Level = $Level
@onready var range_overlay: RangeOverlay = $Range
@onready var arrow: PathArrow = $Arrow
@onready var cursor: MapCursor = $Cursor
@onready var map_menu: ActionMenu = %MapMenu
@onready var retry_menu: ActionMenu = %RetryMenu
@onready var unit_menu: ActionMenu = %UnitMenu
@onready var item_menu: ItemMenu = %ItemMenu
@onready var trade_menu: TradeMenu = %TradeMenu
@onready var forecast: CombatForecast = %Forecast
@onready var heal_forecast: HealForecast = %HealForecast
@onready var terrain_panel: TerrainPanel = %TerrainPanel
@onready var unit_panel: UnitPanel = %UnitPanel
@onready var status_screen: StatusScreen = %StatusScreen
@onready var chapter_status: ChapterStatus = %ChapterStatus
@onready var stat_guide: StatGuide = %StatGuide
@onready var phase_banner: PhaseBanner = %PhaseBanner
@onready var end_screen: EndScreen = %EndScreen
@onready var exp_popup: ExpPopup = %ExpPopup
@onready var level_up_screen: LevelUpScreen = %LevelUpScreen
@onready var combat_hp: CombatHpWindow = %CombatHp
@onready var objective_panel: ObjectivePanel = %ObjectivePanel
@onready var item_popup: ItemPopup = %ItemPopup
@onready var turn_loop: TurnLoop = $TurnLoop
@onready var music: AudioStreamPlayer = $Music
@onready var sound_effects: AudioStreamPlayer = $SoundEffects
@onready var hint: Label = $UI/Hint

## The controls line at the bottom, for each state the player acts in. A state
## missing here (walking, a run-in) hides the line; see hint_text.
const HINTS := {
	State.FREE: "Arrows/mouse: move    Z/click: select    A: act in place    R/right-click: status    D: danger zone",
	State.UNIT_SELECTED: "Z/click: move    X/right-click: cancel",
	State.UNIT_MENU: "Up/down: choose    Z/click: pick    X/right-click: undo the move",
	State.ITEM_MENU: "Up/down: choose    Z/click: pick    X/right-click: back",
	State.MAP_MENU: "Up/down: choose    Z/click: pick    X/right-click: close",
	State.RETRY_CONFIRM: "Restart the chapter from its start?    Z/click: pick    X/right-click: back",
	State.QUIT_CONFIRM: "Quit to the title? This chapter's progress is lost.    Z/click: pick    X/right-click: back",
	State.TARGETING: "Up/down: target    Left/right: weapon    Z/click: attack    X/right-click: back",
	State.STAFF_TARGETING: "Up/down: target    Left/right: staff    Z/click: heal    X/right-click: back",
	State.TRADE_PICK: "Up/down or click: partner    Z: trade    X/right-click: back",
	State.TRADING: "Z/click: pick an item, then where it goes    X/right-click: back",
	State.CHAPTER_STATUS: "Z/X/click: close",
	State.STAT_GUIDE: "Z/X/click: close",
	State.COMBAT: "Hold Z: speed up",
}
## Added to the UNIT_SELECTED line when the selected unit has a weapon / a staff
## it can use.
const ATTACK_CLICK_HINT := "Click an enemy: attack"
const HEAL_CLICK_HINT := "Click a hurt ally: heal"
## While dialogue plays over the map (events and quotes), whatever the state.
const DIALOGUE_HINT := "Z/click: next line    X: skip"
## While an item popup waits (a chest, a drop).
const POPUP_HINT := "Z/click: continue"

## Play the "Player Phase" / "Enemy Phase" banners. Tests turn this off before
## adding the scene, so phases change instantly.
@export var show_banners := true
## Show the HP window during fights. Tests that don't care turn it off so
## fights resolve without waiting for the HP to count down.
@export var show_combat_hp := true
## Where event and quote dialogue files are read from (tests point it at fixtures).
var dialogue_dir := DialogueData.DEFAULT_DIR

var state := State.FREE
## cell -> true; where the selected unit may move. Empty when nothing is selected.
var reachable: Dictionary = {}
## cell -> true; the selected unit's attack range while picking a target.
var attack_cells: Dictionary = {}
## cell -> true; the compared weapon's on-hit heal area (Lifedrinker) while picking a target.
var on_hit_heal_cells: Dictionary = {}
## cell -> true; the compared staff's reach while picking whom to heal.
var staff_cells: Dictionary = {}
## cell -> true; what the selected unit could attack after moving (its red fringe
## while choosing a destination). Separate from attack_cells, the targeting cells.
var selected_fringe: Dictionary = {}
## The green fringe beyond the red: what the selected unit's staves reach after
## moving, shown while choosing where to move (UnitRanges.staff_cells).
var selected_staff_fringe: Dictionary = {}
## Which enemy threat is shown: the global toggle and the marked enemies.
var danger_zone := DangerZone.new()
## Where the selected unit stood before moving, so cancel can put it back.
var move_origin := Vector2i.ZERO
var origin_has_moved := false
## The forecast was opened by clicking an enemy while choosing a destination, so
## cancelling it goes back to choosing one, with the unit on its start cell.
var direct_attack := false
## Like direct_attack, for the heal forecast opened by clicking a hurt ally.
var direct_heal := false
## True while play_dialogue has a dialogue up, for the controls line.
var _dialogue_up := false
## The music's volume before _duck_music lowered it; restored when it comes back up.
var _music_db := 0.0
var _music_tween: Tween
## Player units next to the selected one while choosing whom to trade with.
var partners: Array[LevelUnitState] = []
var partner_index := 0
## The selected unit has traded: its move can no longer be undone (FE7).
var has_traded := false
## The cell the cursor was on before its latest move: hovering an enemy points
## the arrow at the attack cell closest to it.
var previous_cursor_cell := Vector2i(-1, -1)
var _cursor_cell := Vector2i(-1, -1)
## Hostile units next to the selected unit while picking an attack target.
var targets: Array[LevelUnitState] = []
var target_index := 0
## Units the selected unit can heal while picking a staff target.
var heal_targets: Array[LevelUnitState] = []
var heal_target_index := 0
## Heal visuals still playing (animations and "+N" numbers); heal_effects_finished()
## waits for them. Each frees itself when done, which takes it off the list.
var _heal_effects: Array[Node] = []
## Inventory index of the staff the heal forecast shows; -1 when not healing.
var staff_preview := -1
## The state to go back to when the status screen closes.
var status_return_state := State.FREE
## The unit the status screen shows.
var status_unit: LevelUnit
## The last unit the free cursor was on; the unit panel keeps showing it.
var last_hovered: LevelUnit
## 0-99 for Combat.resolve; replace it to script a fight.
var roll: Callable = _random_roll
var rng := RandomNumberGenerator.new()
## The unit on the HP window's left (the one that started the current fight).
var _combat_left: LevelUnitState


## Keeps the controls line in step with the state. Cheap: it only touches the
## label when the text changes.
func _process(_delta: float) -> void:
	var text := hint_text()
	if hint.text != text:
		hint.text = text
	hint.visible = not text.is_empty()


## What the controls line should say right now: dialogue and popups first, then
## the state's line, and nothing outside the player phase (the status screen
## shows its own keys).
func hint_text() -> String:
	if _dialogue_up:
		return DIALOGUE_HINT
	if item_popup.visible:
		return POPUP_HINT
	if turn_loop != null and not turn_loop.is_player_turn() and state != State.COMBAT:
		return ""
	if state == State.UNIT_SELECTED and level.selected != null:
		return _unit_selected_hint(level.selected.state.unit)
	return HINTS.get(state, "")


## "Z/click: move", then the clicks this unit can use: attack only with a
## weapon its class wields, heal only with a staff it can use.
func _unit_selected_hint(unit: Unit) -> String:
	var parts := PackedStringArray(["Z/click: move"])
	if not unit.usable_weapon_indices().is_empty():
		parts.append(ATTACK_CLICK_HINT)
	if not unit.usable_staff_indices().is_empty():
		parts.append(HEAL_CLICK_HINT)
	parts.append("X/right-click: cancel")
	return "    ".join(parts)


func _ready() -> void:
	map_menu.option_selected.connect(_on_map_menu_option)
	map_menu.cancelled.connect(_on_map_menu_cancelled)
	retry_menu.option_selected.connect(_on_retry_menu_option)
	retry_menu.cancelled.connect(_open_map_menu)
	unit_menu.option_selected.connect(_on_unit_menu_option)
	unit_menu.cancelled.connect(_on_unit_menu_cancelled)
	item_menu.action_chosen.connect(_on_item_action)
	item_menu.cancelled.connect(_on_item_menu_cancelled)
	trade_menu.closed.connect(_on_trade_closed)
	forecast.confirmed.connect(_on_forecast_confirmed)
	forecast.cancelled.connect(_on_forecast_cancelled)
	forecast.weapon_step.connect(cycle_weapon)
	heal_forecast.confirmed.connect(_on_heal_confirmed)
	heal_forecast.cancelled.connect(_on_heal_cancelled)
	status_screen.cycle_requested.connect(_on_status_cycle)
	status_screen.closed.connect(_on_status_closed)
	chapter_status.closed.connect(_enter_free_state)
	stat_guide.closed.connect(_enter_free_state)
	cursor.moved.connect(_on_cursor_moved)
	turn_loop.phase_changed.connect(_on_phase_changed)
	# Before setup: a level can be over at once (no enemies), ending inside it.
	turn_loop.finished.connect(_on_battle_finished)
	end_screen.continue_requested.connect(_on_end_screen_continue)
	turn_loop.objective_changed.connect(func(_o: Objective) -> void: _refresh_seize_cells(turn_loop.phase))
	turn_loop.units_arrived.connect(_on_units_arrived)
	# Arrivals stay hidden until present() runs them in.
	level.arrivals_hidden = true
	if level.level_state != null:
		start()
		turn_loop.setup(self, level, level.level_state.objective)


## Resets the cursor and UI for the level currently built in `level`.
func start() -> void:
	var bounds := level.level_state.map_data.bounds()
	cursor.bounds = bounds
	cursor.tile_size = level.tile_size
	# Same z as the units, but earlier in the tree, so they show under the units.
	range_overlay.z_index = level.units_root.z_index
	range_overlay.tile_size = level.tile_size
	arrow.z_index = level.units_root.z_index
	arrow.tile_size = level.tile_size
	for unit_state: LevelUnitState in level.level_state.level_units.values():
		_watch_heals(unit_state)
	_deselect()
	state = State.FREE
	var first := _first_player_unit()
	cursor.set_cell(first.state.cell if first != null else bounds.get_center())
	cursor.queue_redraw()
	_refresh_danger_zone()
	_enter_free_state()


# --- Input -------------------------------------------------------------------
# Menus and the forecast are descendants, so they see confirm and cancel first
# while open. Everything here is also guarded by `state`.


func _unhandled_input(event: InputEvent) -> void:
	if phase_banner.is_playing():
		return
	if turn_loop != null and not turn_loop.is_player_turn():
		return
	if state == State.MOVING or state == State.COMBAT or state == State.STATUS or state == State.SCENE:
		return

	if event is InputEventMouseMotion:
		if _cursor_is_free():
			cursor.set_cell(level.cell_at(get_global_mouse_position()))
		elif state == State.TARGETING:
			point_at_target(level.cell_at(get_global_mouse_position()))
		elif state == State.STAFF_TARGETING:
			point_at_heal_target(level.cell_at(get_global_mouse_position()))
		elif state == State.TRADE_PICK:
			_point_at_partner(level.cell_at(get_global_mouse_position()))
		return

	var click := event as InputEventMouseButton
	if click != null:
		if not click.pressed:
			return
		if click.button_index == MOUSE_BUTTON_LEFT and _cursor_is_free():
			get_viewport().set_input_as_handled()
			cursor.set_cell(level.cell_at(get_global_mouse_position()))
			confirm()
		elif click.button_index == MOUSE_BUTTON_LEFT and state == State.TARGETING:
			# Anywhere on screen attacks the target the forecast shows.
			get_viewport().set_input_as_handled()
			forecast.close()
			_on_forecast_confirmed()
		elif click.button_index == MOUSE_BUTTON_LEFT and state == State.STAFF_TARGETING:
			get_viewport().set_input_as_handled()
			heal_forecast.close()
			_on_heal_confirmed()
		elif click.button_index == MOUSE_BUTTON_LEFT and state == State.TRADE_PICK:
			get_viewport().set_input_as_handled()
			_point_at_partner(level.cell_at(get_global_mouse_position()))
			if partners[partner_index].cell == level.cell_at(get_global_mouse_position()):
				open_trade(partners[partner_index])
		elif click.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			right_click(level.cell_at(get_global_mouse_position()))
		return

	if state == State.TRADE_PICK:
		for action: StringName in TARGET_STEPS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				_cycle_partner(TARGET_STEPS[action])
				return
		if event.is_action_pressed(&"confirm"):
			get_viewport().set_input_as_handled()
			open_trade(partners[partner_index])
		elif event.is_action_pressed(&"cancel"):
			get_viewport().set_input_as_handled()
			cancel()
		return

	if state == State.TARGETING:
		for action: StringName in TARGET_STEPS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				_cycle_target(TARGET_STEPS[action])
				return
		for action: StringName in WEAPON_STEPS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				cycle_weapon(WEAPON_STEPS[action])
				return
		return

	if state == State.STAFF_TARGETING:
		for action: StringName in TARGET_STEPS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				_cycle_heal_target(TARGET_STEPS[action])
				return
		for action: StringName in WEAPON_STEPS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				cycle_staff(WEAPON_STEPS[action])
				return
		return

	if not _cursor_is_free():
		return
	if event.is_action_pressed(&"confirm"):
		get_viewport().set_input_as_handled()
		confirm()
	elif event.is_action_pressed(&"cancel"):
		get_viewport().set_input_as_handled()
		cancel()
	elif event.is_action_pressed(&"unit"):
		get_viewport().set_input_as_handled()
		act_in_place()
	elif event.is_action_pressed(&"status"):
		get_viewport().set_input_as_handled()
		var unit := level.unit_at(cursor.cell)
		if unit != null:
			open_status(unit, true)
	elif event.is_action_pressed(&"danger_zone"):
		get_viewport().set_input_as_handled()
		toggle_danger_zone()
	else:
		for action: StringName in CURSOR_DIRECTIONS:
			# allow_echo so holding an arrow keeps the cursor moving.
			if event.is_action_pressed(action, true):
				get_viewport().set_input_as_handled()
				move_cursor(CURSOR_DIRECTIONS[action])
				return


func _cursor_is_free() -> bool:
	return state == State.FREE or state == State.UNIT_SELECTED


# --- Commands ----------------------------------------------------------------


func move_cursor(direction: Vector2i) -> void:
	if _cursor_is_free() and (turn_loop == null or turn_loop.is_player_turn()):
		cursor.move(direction)


## Confirm on the cursor's cell: select a unit, mark an enemy's danger zone, pick
## a destination, or open the map menu.
func confirm() -> void:
	if turn_loop != null and not turn_loop.is_player_turn():
		return
	match state:
		State.FREE:
			var unit := level.unit_at(cursor.cell)
			if _is_commandable(unit):
				_select(unit)
			elif unit != null and unit.reference.faction == UnitReference.Faction.ENEMY:
				danger_zone.toggle_mark(unit.reference.id)
				_refresh_danger_zone()
			else:
				_open_map_menu()
		State.UNIT_SELECTED:
			var enemy := attackable_enemy_at(cursor.cell)
			if enemy != null:
				_attack_directly(enemy)
				return
			var ally := healable_ally_at(cursor.cell)
			if ally != null:
				_heal_directly(ally)
				return
			if not reachable.has(cursor.cell):
				return
			if cursor.cell == level.selected.state.cell:
				_open_unit_menu()
				return
			# Walk the route the player traced, or the shortest one if the arrow isn't on this cell.
			var path := arrow.path
			if path.is_empty() or path[-1] != cursor.cell:
				path = level.pathfinding.find_path(level.selected.state, cursor.cell)
			if not path.is_empty():
				_move_along(path)


## Backs out one step: deselect, undo a move, leave the item menu or the forecast,
## or close the map menu or the status screen. Each plays the cancel sound.
func cancel() -> void:
	if state in [State.UNIT_SELECTED, State.UNIT_MENU, State.TARGETING, State.STAFF_TARGETING,
			State.TRADE_PICK, State.MAP_MENU, State.RETRY_CONFIRM, State.QUIT_CONFIRM, State.STATUS, State.CHAPTER_STATUS,
			State.STAT_GUIDE]:
		UiSound.play_cancel(self)  # the item and trade menus' back() plays their own
	match state:
		State.UNIT_SELECTED:
			_deselect()
			_enter_free_state()
		State.UNIT_MENU:
			unit_menu.close()
			_on_unit_menu_cancelled()
		State.ITEM_MENU:
			item_menu.back()
		State.TARGETING:
			forecast.close()
			_on_forecast_cancelled()
		State.STAFF_TARGETING:
			heal_forecast.close()
			_on_heal_cancelled()
		State.TRADE_PICK:
			_open_unit_menu()
		State.TRADING:
			trade_menu.back()
		State.MAP_MENU:
			map_menu.close()
			_on_map_menu_cancelled()
		State.RETRY_CONFIRM, State.QUIT_CONFIRM:
			retry_menu.close()
			_open_map_menu()
		State.STATUS:
			status_screen.close()
			_on_status_closed()
		State.CHAPTER_STATUS:
			chapter_status.close()
			_enter_free_state()
		State.STAT_GUIDE:
			stat_guide.close()
			_enter_free_state()


## Right click on `cell`: the status screen of a unit there while nothing is
## selected (cancel does nothing then anyway), otherwise cancel.
func right_click(cell: Vector2i) -> void:
	var unit := level.unit_at(cell)
	if state == State.FREE and unit != null:
		open_status(unit, true)
	else:
		cancel()


## The unit key: open the unit menu for the unit under the cursor without moving it.
func act_in_place() -> void:
	if state != State.FREE or (turn_loop != null and not turn_loop.is_player_turn()):
		return
	var unit := level.unit_at(cursor.cell)
	if _is_commandable(unit):
		_select(unit)
		_open_unit_menu()


# --- Selection and movement --------------------------------------------------


func _is_commandable(unit: LevelUnit) -> bool:
	return unit != null \
			and unit.reference.faction == UnitReference.Faction.PLAYER \
			and not unit.state.has_acted


func _select(unit: LevelUnit) -> void:
	sound_effects.stream = BUTTON_PRESS
	sound_effects.play()
	level.select(unit)
	direct_attack = false
	direct_heal = false
	has_traded = false
	move_origin = unit.state.cell
	origin_has_moved = unit.state.has_moved
	var ranges := _ranges_for(unit.state)
	reachable = ranges.move_cells
	selected_fringe = ranges.attack_cells
	selected_staff_fringe = ranges.staff_cells
	state = State.UNIT_SELECTED
	_redraw_selection()
	_update_arrow()
	_update_panels()


func _deselect() -> void:
	level.select(null)
	reachable = {}
	attack_cells = {}
	staff_cells = {}
	selected_fringe = {}
	selected_staff_fringe = {}
	targets = []
	heal_targets = []
	_redraw_selection()
	arrow.set_path([])


func _move_along(path: Array[Vector2i]) -> void:
	state = State.MOVING
	reachable = {}
	selected_fringe = {}
	selected_staff_fringe = {}
	_redraw_selection()
	arrow.set_path([])
	_update_panels()
	await level.walk(level.selected, path)
	_open_unit_menu()


## The selected unit is done: it keeps its cell and can't be commanded again this turn.
func _finish_action() -> void:
	level.selected.state.has_moved = true
	level.selected.state.has_acted = true
	_deselect()
	_refresh_danger_zone()
	_enter_free_state()
	turn_loop.on_player_action_completed()


# --- Unit menu ---------------------------------------------------------------


func _open_unit_menu() -> void:
	state = State.UNIT_MENU
	targets = Combat.hostiles_in_range(level.selected.state, level.level_state)
	var options: Array[StringName] = [&"status", &"wait"]
	if not trade_partners().is_empty():
		options.push_front(&"trade")
	if level.selected.state.unit.inventory.size() > 0:
		options.push_front(&"item")
	if not adjacent_closed_doors().is_empty():
		options.push_front(&"open")
	if can_open_chest(level.selected.state):
		options.push_front(&"chest")
	heal_targets = Healing.heal_targets(level.selected.state, level.level_state)
	if not heal_targets.is_empty():
		options.push_front(&"staff")
	if not targets.is_empty():
		options.push_front(&"attack")
	# Seize and Escape come first, as in FE: on that cell it's what the player came for.
	if level.level_state.objective.seize_cells().has(level.selected.state.cell):
		options.push_front(&"seize")
	if level.level_state.objective.escape_cells().has(level.selected.state.cell):
		options.push_front(&"escape")
	cursor.set_cell(level.selected.state.cell)
	attack_cells = {}
	_redraw_selection()
	arrow.set_path([])
	# The preview: enemy threat as if the unit stays where it now stands.
	_refresh_danger_zone()
	unit_menu.open(options)
	_update_panels()


func _on_unit_menu_option(option_id: StringName) -> void:
	match option_id:
		&"attack":
			state = State.TARGETING
			target_index = 0
			_show_forecast()  # also draws the red cells for the weapon shown
		&"staff":
			state = State.STAFF_TARGETING
			heal_target_index = 0
			_show_heal_forecast()
		&"item":
			state = State.ITEM_MENU
			item_menu.open(selected_unit_items())
			_update_panels()
		&"trade":
			# Always choose the partner, even when there's only one, like a target.
			partners = trade_partners()
			partner_index = 0
			state = State.TRADE_PICK
			_redraw_selection()
			cursor.set_cell(partners[0].cell)
		&"status":
			open_status(level.selected, false)
		&"wait":
			_finish_action()
		&"chest":
			open_chest()
		&"open":
			for cell in adjacent_closed_doors():
				level.open_door(cell)
			sound_effects.stream = DOOR_SFX
			sound_effects.play()
			_finish_action()
		&"escape":
			# Ends like Seize: the completion check then sees the escape and wins.
			turn_loop.mark_escaped()
			_finish_action()
		&"seize":
			# Ends like any action: the completion check then sees the seize and wins.
			turn_loop.mark_seized()
			_finish_action()


## Cancel in the unit menu undoes the move and goes back to choosing a destination;
## after a trade the move stands, as in FE7, so the menu stays.
func _on_unit_menu_cancelled() -> void:
	if has_traded:
		_open_unit_menu()
		return
	var unit := level.selected
	if unit.state.cell != move_origin:
		level.place_unit(unit, move_origin)
	unit.state.has_moved = origin_has_moved
	var ranges := _ranges_for(unit.state)
	reachable = ranges.move_cells
	selected_fringe = ranges.attack_cells
	selected_staff_fringe = ranges.staff_cells
	state = State.UNIT_SELECTED
	_redraw_selection()
	cursor.set_cell(move_origin)
	# Back where it started: the preview goes away.
	_refresh_danger_zone()
	_update_panels()


# --- Chests --------------------------------------------------------------------


## Whether `unit` can open a chest next to it, so the unit menu offers Chest.
func can_open_chest(unit: LevelUnitState) -> bool:
	return not unit.unit.inventory.is_full() and not adjacent_chests(unit).is_empty()


## The closed chests next to `unit`, in up, right, down, left order. Chests
## block movement, so they're opened from a neighbouring cell.
func adjacent_chests(unit: LevelUnitState) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for offset in Pathfinding.NEIGHBOURS:
		if not level.level_state.map_data.chest_item_at(unit.cell + offset).is_empty():
			found.append(unit.cell + offset)
	return found


## The selected unit takes the item from the first chest next to it, the chest
## shows open (and still blocks), and the unit's action ends, like Wait.
func open_chest() -> void:
	var me := level.selected.state
	var chest: Vector2i = adjacent_chests(me)[0]
	var item := GameData.get_item(StringName(level.level_state.map_data.chest_item_at(chest)))
	me.unit.inventory.add(item)
	level.level_state.map_data.opened_chests.append(chest)
	sound_effects.stream = CHEST_SFX
	sound_effects.play()
	level.repaint_walls()
	if show_banners:
		state = State.SCENE  # the popup takes confirm; the map waits
		await item_popup.play(item.display_name)
	_finish_action()


# --- Item menu -----------------------------------------------------------------
# The unit menu's Item command opens item_menu with selected_unit_items(); its
# Equip and Use call equip_item / use_item with a slot index. They act on the
# unit whose unit or item menu is open, like Attack and Wait.


func _on_item_action(action_id: StringName, index: int) -> void:
	var done := false
	match action_id:
		&"equip":
			done = equip_item(index)
		&"use":
			done = use_item(index)
	if not done:
		item_menu.refresh(selected_unit_items(), index)


## Cancel in the item menu goes back to the unit menu, with targets for
## whatever weapon is now equipped. The move isn't undone.
func _on_item_menu_cancelled() -> void:
	_open_unit_menu()


func _can_command_items() -> bool:
	return (state == State.UNIT_MENU or state == State.ITEM_MENU) \
			and level.selected != null \
			and (turn_loop == null or turn_loop.is_player_turn())


## What's in the selected unit's inventory, or null when no unit is selected.
func selected_unit_items() -> UnitInfo:
	if level.selected == null:
		return null
	return UnitInfo.from_unit(level.selected.state.unit)


## Uses the consumable in `index` (e.g. a Vulnerary). Like FE, this ends the
## unit's action. Returns false, changing nothing, for a weapon, an empty slot,
## a healing item at full HP, or when no unit or item menu is open.
func use_item(index: int) -> bool:
	if not _can_command_items():
		return false
	if not level.selected.state.unit.use_item(index):
		return false
	unit_menu.close()
	item_menu.close()
	state = State.COMBAT
	_finish_action_after_heal()
	return true


## The rest of use_item, once the heal has shown. Not awaited: use_item answers
## at once, and State.COMBAT holds input until this finishes.
func _finish_action_after_heal() -> void:
	await heal_effects_finished()
	_finish_action()


## Equips the weapon in `index` (moves it to the front). Doesn't end the action.
## From the item menu, the list redraws with the weapon on top; from the unit
## menu, it reopens with targets for the new weapon's range. Returns false,
## changing nothing, for a consumable, a weapon the class can't use, or when no
## unit or item menu is open.
func equip_item(index: int) -> bool:
	if not _can_command_items():
		return false
	if not level.selected.state.unit.equip(index):
		return false
	if state == State.ITEM_MENU:
		item_menu.refresh(selected_unit_items())
	else:
		_open_unit_menu()
	return true


# --- Trade -------------------------------------------------------------------------
# FE7's Trade: with a player unit next to the selected one. It doesn't use up the
# action (the unit can still attack or wait), but the move can't be undone after.


## Player units next to the selected unit (acted or not; not allies), in the
## order up, right, down, left.
func trade_partners() -> Array[LevelUnitState]:
	var found: Array[LevelUnitState] = []
	var me := level.selected.state
	for step: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var other := level.unit_at(me.cell + step)
		if other != null and other.reference.faction == UnitReference.Faction.PLAYER:
			found.append(other.state)
	return found


## Closed doors next to the selected unit (not diagonally). Open opens them all.
func adjacent_closed_doors() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var me := level.selected.state
	for step: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if level.level_state.map_data.is_closed_door(me.cell + step):
			found.append(me.cell + step)
	return found


## Opens the trade screen between the selected unit and `partner`.
func open_trade(partner: LevelUnitState) -> void:
	state = State.TRADING
	_redraw_selection()
	unit_menu.close()
	var me := level.selected.state
	trade_menu.open(me.unit, me.unit_ref.display_name(), UnitInfo.portrait_for(me.unit_ref.character_id),
			partner.unit, partner.unit_ref.display_name(), UnitInfo.portrait_for(partner.unit_ref.character_id))
	_update_panels()


func _cycle_partner(step: int) -> void:
	partner_index = wrapi(partner_index + step, 0, partners.size())
	cursor.set_cell(partners[partner_index].cell)


## Mouse hover while choosing whom to trade with: point at the partner on `cell`.
func _point_at_partner(cell: Vector2i) -> void:
	for i in partners.size():
		if partners[i].cell == cell:
			partner_index = i
			cursor.set_cell(cell)
			return


func _on_trade_closed(traded: bool) -> void:
	if traded:
		has_traded = true
		level.selected.state.has_moved = true
	_open_unit_menu()


# --- Attack forecast ---------------------------------------------------------


## Inventory indices of the selected unit's weapons that reach the current target.
func weapon_choices() -> Array[int]:
	var unit := level.selected.state
	return Combat.weapons_reaching(unit.unit, Combat.distance(unit, targets[target_index]))


## Shows the forecast with the next (`step` 1) or previous (-1) weapon that reaches
## the target. Nothing is equipped until the attack is confirmed.
func cycle_weapon(step: int) -> void:
	if state != State.TARGETING:
		return
	var choices := weapon_choices()
	if choices.size() < 2:
		return
	var unit := level.selected.state.unit
	var at := maxi(choices.find(unit.weapon_preview), 0)
	unit.weapon_preview = choices[wrapi(at + step, 0, choices.size())]
	_show_forecast()


func _show_forecast() -> void:
	var target := targets[target_index]
	cursor.set_cell(target.cell)
	# Keep the compared weapon if it reaches this target too; otherwise the first
	# that does (the equipped one when it reaches, since it's first in the inventory).
	var choices := weapon_choices()
	var unit := level.selected.state.unit
	if not choices.has(unit.weapon_preview):
		unit.weapon_preview = choices[0]
	# The red cells show the compared weapon's reach.
	attack_cells = _cells_in_attack_range(level.selected.state)
	on_hit_heal_cells = _cells_in_on_hit_heal_range(level.selected.state)
	_redraw_selection()
	forecast.weapon_arrows = choices.size() > 1
	var sides := Combat.forecast(level.selected.state, target, level.level_state)
	# Stays in its default top-left corner; set_side with _is_left_half(target.cell)
	# would flip it away from the target instead.
	forecast.open(sides[0], sides[1])
	_update_panels()


func _cycle_target(step: int) -> void:
	target_index = wrapi(target_index + step, 0, targets.size())
	_show_forecast()


## Mouse hover while picking a target: switch to the enemy on `cell`, if it's one
## of the targets in range.
func point_at_target(cell: Vector2i) -> void:
	if state != State.TARGETING:
		return
	for i in targets.size():
		if targets[i].cell == cell and i != target_index:
			target_index = i
			_show_forecast()
			return


## Attacking with the compared weapon equips it (FE moves it to the top).
func _on_forecast_confirmed() -> void:
	direct_attack = false
	var unit := level.selected.state.unit
	var chosen := unit.weapon_preview
	unit.weapon_preview = -1
	if chosen >= 0:
		unit.equip(chosen)
	_fight(targets[target_index])


## Plays out the fight strike by strike, then spends the attacker's action.
func _fight(target: LevelUnitState) -> void:
	state = State.COMBAT
	attack_cells = {}
	on_hit_heal_cells = {}
	selected_fringe = {}
	selected_staff_fringe = {}
	_redraw_selection()
	_update_panels()
	# Keep the state, not the node: a fallen attacker's node is gone by the end.
	var attacker := level.selected.state
	await _play_fight(attacker, target)
	_deselect()
	_refresh_danger_zone()
	_enter_free_state()
	turn_loop.on_player_action_completed()


## Runs an enemy's already planned attack using the same combat and animation
## code as a player fight. The turn loop owns when this is called.
func execute_enemy_attack(attacker: LevelUnitState, target: LevelUnitState) -> void:
	state = State.COMBAT
	_update_panels()
	await _play_fight(attacker, target)
	_enter_free_state()


## The part of a fight both phases share: quote, strikes (each heal-on-hit
## strike heals as it lands), EXP, then the attacker's action is spent.
func _play_fight(attacker: LevelUnitState, target: LevelUnitState) -> void:
	await play_quote(Quotes.battle_quote(attacker.unit_ref, target.unit_ref, level.level_state.played_quotes))
	var strikes := await _run_fight(attacker, target)
	await award_experience(attacker, target, strikes)
	await award_drops(strikes)
	if attacker.is_alive():
		attacker.has_moved = true
		attacker.has_acted = true

## Every heal, whatever caused it, shows here: each unit on the map is watched
## from the moment it's there (start, or arriving as a reinforcement).
func _watch_heals(state: LevelUnitState) -> void:
	var on_healed := _on_unit_healed.bind(state)
	if not state.unit.healed.is_connected(on_healed):
		state.unit.healed.connect(on_healed)


func _on_unit_healed(amount: int, state: LevelUnitState) -> void:
	sound_effects.stream = HEAL_SFX
	sound_effects.play()
	var node := level.unit_nodes.get(state.unit_ref.id) as LevelUnit
	if node == null:
		return
	for visual: Node in [node.play_heal_effect(), _rise_heal_number(state.cell, amount)]:
		_heal_effects.append(visual)
		visual.tree_exited.connect(func() -> void: _heal_effects.erase(visual))


## A green "+amount" that rises from `cell`, fades out and frees itself.
## Returned unawaited so it can play alongside the heal animation.
func _rise_heal_number(cell: Vector2i, amount: int) -> Label:
	var label := Label.new()
	label.text = "+%d" % amount
	label.theme = preload("res://resources/ui_theme.tres")
	label.add_theme_color_override(&"font_color", HEAL_NUMBER_COLOR)
	label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.2, 0.05))
	label.add_theme_constant_override(&"outline_size", 4)
	label.add_theme_font_size_override(&"font_size", 16)
	label.z_index = 200
	add_child(label)
	label.reset_size()
	label.position = level.cell_center(cell) - Vector2(label.size.x / 2.0, label.size.y + 4.0)
	var tween := create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - HEAL_NUMBER_RISE, HEAL_NUMBER_SECONDS)
	tween.tween_property(label, "modulate:a", 0.0, HEAL_NUMBER_SECONDS * 0.4).set_delay(HEAL_NUMBER_SECONDS * 0.6)
	tween.finished.connect(label.queue_free)
	return label


## Returns once every heal effect on screen, and the heal sound, has finished.
func heal_effects_finished() -> void:
	while not _heal_effects.is_empty():
		await get_tree().process_frame
	if sound_effects.playing and sound_effects.stream == HEAL_SFX:
		await sound_effects.finished

## Resolves the fight and plays it strike by strike, with the HP window up
## when show_combat_hp is on. Shared by player and enemy attacks.
func _run_fight(attacker: LevelUnitState, target: LevelUnitState) -> Array[Combat.Strike]:
	var strikes := Combat.resolve(attacker, target, level.level_state, roll)
	if show_combat_hp:
		# Built before any strike: a fallen unit's node is freed mid-fight.
		_combat_left = attacker
		combat_hp.open(UnitInfo.from_level_unit(level.unit_nodes[attacker.unit_ref.id]),
				UnitInfo.from_level_unit(level.unit_nodes[target.unit_ref.id]))
	for strike in strikes:
		await _play_strike(strike)
	if show_combat_hp:
		await combat_hp.close()
		_combat_left = null
	return strikes


func _play_strike(strike: Combat.Strike) -> void:
	var striker: LevelUnit = level.unit_nodes[strike.attacker.unit_ref.id]
	var target: LevelUnit = level.unit_nodes[strike.defender.unit_ref.id]
	play_strike_sound_effect(strike)
	await striker.play_once("attack", strike_direction(strike.defender.cell - strike.attacker.cell))
	if show_combat_hp:
		var side := CombatHpWindow.LEFT if strike.defender == _combat_left else CombatHpWindow.RIGHT
		await combat_hp.play_strike(side, strike.damage, strike.hp_after)
	strike.defender.current_hp = strike.hp_after
	if not strike.defender.is_alive():
		# Last words come before the fade, while the unit is still on the map.
		await play_quote(Quotes.death_quote(strike.defender.unit_ref, level.level_state.played_quotes))
		await level.fade_out_unit(target)
	await _play_strike_heals(strike)


## A heal-on-hit strike's heals, straight after it lands: exactly the amounts
## Combat.resolve counted (so later hp_after values stay right). Each heal shows
## its animation and "+N" through _on_unit_healed; a fighter's half of the HP
## window counts up alongside them.
func _play_strike_heals(strike: Combat.Strike) -> void:
	if strike.heals.is_empty():
		return
	for heal: Dictionary in strike.heals:
		var unit: LevelUnitState = heal["unit"]
		unit.unit.heal(heal["amount"])
	if show_combat_hp:
		for heal: Dictionary in strike.heals:
			var unit: LevelUnitState = heal["unit"]
			if unit == strike.attacker or unit == strike.defender:
				var side := CombatHpWindow.LEFT if unit == _combat_left else CombatHpWindow.RIGHT
				await combat_hp.play_heal(side, heal["amount"], unit.current_hp)
	await heal_effects_finished()


func play_strike_sound_effect(strike: Combat.Strike) -> void:
	if strike.hit:
		if strike.crit:
			sound_effects.stream = CRIT_SFX
		else:
			match strike.attacker.unit.equipped_weapon().weapon_type:
				Enums.WeaponType.BOW:
					sound_effects.stream = RANGED_SFX
				Enums.WeaponType.ANIMA:
					sound_effects.stream = MAGIC_SFX
				_:
					sound_effects.stream = [MELEE_SFX_1, MELEE_SFX_2, MELEE_SFX_3, MELEE_SFX_4].pick_random()
	else:
		sound_effects.stream = MISS_SFX
	sound_effects.play()


## The straight direction to face for a strike along `offset`. A ranged strike can
## be diagonal (a bow at (-1, 1)), but sprites only face the four directions, so the
## horizontal side wins, as the side view is what shows an attack best.
static func strike_direction(offset: Vector2i) -> Vector2i:
	if offset.x != 0:
		return Vector2i(signi(offset.x), 0)
	return Vector2i(0, signi(offset.y))


# --- Experience --------------------------------------------------------------


## After a fight: the player unit in it gains EXP (attacking or defending), if it
## survived and isn't at level 20. Shows the EXP popup when show_banners is on,
## then the level-up screen once per level gained, and returns once they're gone. Allies and enemies never gain EXP.
func award_experience(a: LevelUnitState, b: LevelUnitState, strikes: Array[Combat.Strike]) -> void:
	for pair: Array[LevelUnitState] in [[a, b], [b, a]] as Array[Array]:
		var me := pair[0]
		var them := pair[1]
		if me.unit_ref.faction != UnitReference.Faction.PLAYER or not me.is_alive() \
				or me.unit.level >= UnitData.MAX_LEVEL:
			continue
		var dealt := false
		for strike in strikes:
			if strike.attacker == me and strike.hit and strike.damage > 0:
				dealt = true
		var amount := Experience.for_fight(me.unit, them.unit, dealt, not them.is_alive(),
				them.unit_ref.commander, Experience.is_thief(them.unit.class_data()))
		var start := me.unit.experience
		var level_ups := Experience.gain(me.unit, amount, roll)
		experience_gained.emit(me.unit_ref.id, amount, level_ups)
		if show_banners:
			await _show_exp_gain(me, start, amount, level_ups)


## The EXP popup, then the level-up screen once per level gained. Shared by
## fights and staff heals.
func _show_exp_gain(unit: LevelUnitState, start: int, amount: int,
		level_ups: Array[Dictionary]) -> void:
	await exp_popup.play(unit.unit_ref.display_name(), start, amount, level_ups.size(),
			unit.unit.experience)
	if not level_ups.is_empty():
		var info := UnitInfo.from_level_unit(level.unit_nodes[unit.unit_ref.id])
		# Once around every level gained, so back-to-back screens don't pump the volume.
		_duck_music(true)
		for stage in LevelUpInfo.stages(info, level_ups):
			await level_up_screen.play(stage)
		_duck_music(false)


## Fades the music down by MUSIC_DUCK_DB (down = true) or back to where it was.
## Not awaited: the fade runs alongside whatever comes next.
func _duck_music(down: bool) -> void:
	var fading := _music_tween != null and _music_tween.is_valid()
	# Remember the volume only when no fade is mid-way, or we'd save a half-ducked one.
	if down and not fading:
		_music_db = music.volume_db
	if fading:
		_music_tween.kill()
	var target := _music_db + MUSIC_DUCK_DB if down else _music_db
	_music_tween = create_tween()
	_music_tween.tween_property(music, ^"volume_db", target, MUSIC_DUCK_SECONDS)


# --- Staff heals -------------------------------------------------------------


## Shows the heal forecast for the current heal target with the compared staff:
## the one already compared if it reaches, otherwise the first that does.
func _show_heal_forecast() -> void:
	var healer := level.selected.state
	var target := heal_targets[heal_target_index]
	cursor.set_cell(target.cell)
	var choices := Healing.staves_reaching(healer.unit, Combat.distance(healer, target))
	if not choices.has(staff_preview):
		staff_preview = choices[0]
	var staff := healer.unit.inventory.get_item(staff_preview).data as StaffData
	staff_cells = _cells_in_staff_range(healer, staff)
	_redraw_selection()
	var amount := Healing.heal_amount(healer.unit, staff, target.unit)
	heal_forecast.open(healer.unit_ref.display_name(), staff.display_name,
			target.unit_ref.display_name(), target.current_hp, target.current_hp + amount,
			target.unit.max_hp(), choices.size() > 1)
	_update_panels()


func _cycle_heal_target(step: int) -> void:
	heal_target_index = wrapi(heal_target_index + step, 0, heal_targets.size())
	_show_heal_forecast()


## Switches the forecast to the next (`step` 1) or previous (-1) staff that
## reaches the current heal target.
func cycle_staff(step: int) -> void:
	if state != State.STAFF_TARGETING:
		return
	var healer := level.selected.state
	var choices := Healing.staves_reaching(healer.unit,
			Combat.distance(healer, heal_targets[heal_target_index]))
	if choices.size() < 2:
		return
	var at := maxi(choices.find(staff_preview), 0)
	staff_preview = choices[wrapi(at + step, 0, choices.size())]
	_show_heal_forecast()


## Mouse hover while picking whom to heal: switch to the unit on `cell`, if it's
## one of the heal targets.
func point_at_heal_target(cell: Vector2i) -> void:
	if state != State.STAFF_TARGETING:
		return
	for i in heal_targets.size():
		if heal_targets[i].cell == cell and i != heal_target_index:
			heal_target_index = i
			_show_heal_forecast()
			return


## Heals the target with the compared staff (staves always hit), awards the
## staff's EXP, then spends the healer's action.
func _on_heal_confirmed() -> void:
	direct_heal = false
	state = State.COMBAT
	staff_cells = {}
	_redraw_selection()
	_update_panels()
	var healer := level.selected.state
	var target := heal_targets[heal_target_index]
	var staff := healer.unit.inventory.get_item(staff_preview).data as StaffData
	staff_preview = -1
	target.unit.heal(Healing.heal_amount(healer.unit, staff, target.unit))
	await award_staff_experience(healer, staff)
	await heal_effects_finished()
	_finish_action()


## Back to the unit menu, or after a clicked heal, back to choosing a
## destination with the unit on its start cell (like _on_forecast_cancelled).
func _on_heal_cancelled() -> void:
	staff_preview = -1
	staff_cells = {}
	if direct_heal:
		direct_heal = false
		_on_unit_menu_cancelled()
		return
	_open_unit_menu()


## After a heal: the healer gains the staff's fixed EXP, like award_experience
## for a fight. Only player units heal, but the faction check keeps that explicit.
func award_staff_experience(healer: LevelUnitState, staff: StaffData) -> void:
	if healer.unit_ref.faction != UnitReference.Faction.PLAYER \
			or healer.unit.level >= UnitData.MAX_LEVEL:
		return
	var amount := Experience.for_staff(staff)
	var start := healer.unit.experience
	var level_ups := Experience.gain(healer.unit, amount, roll)
	experience_gained.emit(healer.unit_ref.id, amount, level_ups)
	if show_banners:
		await _show_exp_gain(healer, start, amount, level_ups)


## Cells `staff` reaches from where `unit` stands (its min-max range).
func _cells_in_staff_range(unit: LevelUnitState, staff: StaffData) -> Dictionary:
	var cells := {}
	var bounds := level.level_state.map_data.bounds()
	for dx in range(-staff.max_range, staff.max_range + 1):
		for dy in range(-staff.max_range, staff.max_range + 1):
			var cell := unit.cell + Vector2i(dx, dy)
			if staff.in_range(absi(dx) + absi(dy)) and bounds.has_point(cell):
				cells[cell] = true
	return cells


# --- Drops -------------------------------------------------------------------


## After a fight: when the last strike killed its target and the striker is a
## player unit, the striker gets each of the fallen unit's drops that rolls in.
## A drop is lost when the inventory is full. The killer isn't always the
## attacker: on enemy phase it's the defender's counter.
func award_drops(strikes: Array[Combat.Strike]) -> void:
	if strikes.is_empty():
		return
	var last: Combat.Strike = strikes.back()
	var killer := last.attacker
	if last.defender.is_alive() or killer.unit_ref.faction != UnitReference.Faction.PLAYER:
		return
	for item in rolled_drops(last.defender.unit_ref, roll):
		if not killer.unit.inventory.add(item):
			continue  # full: the drop is lost
		item_dropped.emit(killer.unit_ref.id, item.id)
		if show_banners:
			await item_popup.play(item.display_name)


## The items `ref`'s drops give on this kill. `roll` returns 0-99, like
## Combat.resolve's. Unknown item ids are skipped (the level loader warns).
static func rolled_drops(ref: UnitReference, roll: Callable) -> Array[ItemData]:
	var out: Array[ItemData] = []
	for drop in ref.drops:
		var item := GameData.get_item(StringName(drop["item"]))
		if item == null:
			continue
		if roll.call() < drop.get("chance"):
			out.append(item)
	return out


func _random_roll() -> int:
	return rng.randi_range(0, 99)


## Back to the unit menu; or, for a forecast opened by clicking an enemy, back to
## choosing a destination with the unit on its start cell. The compared weapon is
## dropped first either way, so the equipped one is what counters next phase.
func _on_forecast_cancelled() -> void:
	level.selected.state.unit.weapon_preview = -1
	if direct_attack:
		direct_attack = false
		_on_unit_menu_cancelled()
		return
	_open_unit_menu()


# --- Clicking an enemy to attack -------------------------------------------------
# While choosing a destination, an enemy in the red range can be attacked straight
# away: hovering it points the arrow at a cell the unit can hit it from, and
# clicking (or confirming) walks there and opens the forecast on it.


## The enemy on `cell` the selected unit could attack after moving, or null.
func attackable_enemy_at(cell: Vector2i) -> LevelUnitState:
	if state != State.UNIT_SELECTED or level.selected == null:
		return null
	var unit := level.unit_at(cell)
	if unit == null or not UnitReference.are_hostile(level.selected.reference, unit.reference):
		return null
	return unit.state if not attack_cells_for(unit.state).is_empty() else null


## Cells the selected unit can stop on and hit `enemy` from with any weapon it
## can use. Built from `reachable`, so cells other units stand on are never in it.
func attack_cells_for(enemy: LevelUnitState) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var me := level.selected.state
	for cell: Vector2i in reachable:
		if not Combat.weapons_reaching(me.unit, _gap(cell, enemy.cell)).is_empty():
			cells.append(cell)
	return cells


## Hovering an enemy: the arrow stays if it ends where the unit can hit it from.
## Otherwise it goes to the attack cell closest to where the cursor just was;
## ties go to the shorter walk, then to the first cell in map order.
func _arrow_for_enemy(enemy: LevelUnitState) -> void:
	_arrow_to_one_of(attack_cells_for(enemy))


## The arrow stays if it already ends on one of `cells` (where the unit can act
## from); otherwise it goes to the best of them (_attack_cell_key).
func _arrow_to_one_of(cells: Array[Vector2i]) -> void:
	var me := level.selected.state
	var end: Vector2i = arrow.path[-1] if not arrow.path.is_empty() else me.cell
	if cells.has(end):
		return
	var best := cells[0]
	var best_key := _attack_cell_key(best)
	for cell in cells:
		var key := _attack_cell_key(cell)
		if key < best_key:
			best = cell
			best_key = key
	arrow.set_path([] as Array[Vector2i] if best == me.cell else level.pathfinding.find_path(me, best))


## How good `cell` is to attack from: closer to the previous cursor cell first,
## then a cheaper walk, then map order (row, then column).
func _attack_cell_key(cell: Vector2i) -> Array:
	var me := level.selected.state
	var walk := 0
	if cell != me.cell:
		walk = level.pathfinding.path_cost(me, level.pathfinding.find_path(me, cell))
	return [_gap(cell, previous_cursor_cell), walk, cell.y, cell.x]


static func _gap(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Walks along the arrow (if it goes anywhere), then opens the forecast on `enemy`.
func _attack_directly(enemy: LevelUnitState) -> void:
	var me := level.selected
	var path := arrow.path
	if not path.is_empty() and path[-1] != me.state.cell:
		state = State.MOVING
		reachable = {}
		selected_fringe = {}
		selected_staff_fringe = {}
		_redraw_selection()
		arrow.set_path([])
		_update_panels()
		await level.walk(me, path)
	direct_attack = true
	targets = Combat.hostiles_in_range(me.state, level.level_state)
	target_index = maxi(targets.find(enemy), 0)
	state = State.TARGETING
	_show_forecast()


## A hurt unit on `cell` the selected unit could heal after moving: not hostile,
## not itself, below max HP, and in some usable staff's reach from a cell it can
## stop on. Units at full HP never count, so clicking them does nothing.
func healable_ally_at(cell: Vector2i) -> LevelUnitState:
	if state != State.UNIT_SELECTED or level.selected == null:
		return null
	var unit := level.unit_at(cell)
	if unit == null or unit == level.selected 			or UnitReference.are_hostile(level.selected.reference, unit.reference) 			or unit.state.current_hp >= unit.state.unit.max_hp():
		return null
	return unit.state if not heal_cells_for(unit.state).is_empty() else null


## Cells the selected unit can stop on and heal `ally` from with a usable staff.
func heal_cells_for(ally: LevelUnitState) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var me := level.selected.state
	for cell: Vector2i in reachable:
		if not Healing.staves_reaching(me.unit, _gap(cell, ally.cell)).is_empty():
			cells.append(cell)
	return cells


## Walks along the arrow (if it goes anywhere), then opens the heal forecast on
## `ally`, as _attack_directly does for an enemy.
func _heal_directly(ally: LevelUnitState) -> void:
	var me := level.selected
	var path := arrow.path
	if not path.is_empty() and path[-1] != me.state.cell:
		state = State.MOVING
		reachable = {}
		selected_fringe = {}
		selected_staff_fringe = {}
		_redraw_selection()
		arrow.set_path([])
		_update_panels()
		await level.walk(me, path)
	direct_heal = true
	heal_targets = Healing.heal_targets(me.state, level.level_state)
	heal_target_index = maxi(heal_targets.find(ally), 0)
	staff_preview = -1
	state = State.STAFF_TARGETING
	_show_heal_forecast()


# --- Status screen -------------------------------------------------------------
# Opened on any unit from the free cursor (cycling through its faction), or on the
# acting unit from the unit menu (no cycling; closing goes back to that menu).


func open_status(unit: LevelUnit, can_cycle: bool) -> void:
	status_return_state = state
	status_unit = unit
	state = State.STATUS
	status_screen.open(UnitInfo.from_level_unit(unit), can_cycle)
	_update_panels()


## Steps to the previous (-1) or next (1) unit on the shown unit's side, wrapping.
func _on_status_cycle(step: int) -> void:
	var units := _faction_units(status_unit.reference.faction)
	var index := units.find(status_unit)
	status_unit = units[posmod(index + step, units.size())]
	status_screen.show_unit(UnitInfo.from_level_unit(status_unit))


func _on_status_closed() -> void:
	state = status_return_state
	if state == State.UNIT_MENU:
		_open_unit_menu()
		return
	# Leave the cursor on the last unit looked at, as Fire Emblem does.
	cursor.set_cell(status_unit.state.cell)
	_update_arrow()
	_update_panels()
	_update_hover()


## Units of `faction` still on the map, in map order.
func _faction_units(faction: UnitReference.Faction) -> Array[LevelUnit]:
	var units: Array[LevelUnit] = []
	for unit: LevelUnit in level.unit_nodes.values():
		if unit.reference.faction == faction:
			units.append(unit)
	return units


# --- Map menu ----------------------------------------------------------------


func _open_map_menu() -> void:
	state = State.MAP_MENU
	range_overlay.set_cells({}, {})  # the hover goes away behind the menu
	map_menu.open()
	_update_panels()


## Status shows the chapter status page, Stat Guide what each stat does, Danger Zone toggles the enemy threat,
## Retry and Quit ask first, and End ends the turn.
func _on_map_menu_option(option_id: StringName) -> void:
	match option_id:
		&"status":
			state = State.CHAPTER_STATUS
			chapter_status.open(ChapterStatus.Info.from_level(level.level_state))
			_update_panels()
			return
		&"stat_guide":
			state = State.STAT_GUIDE
			stat_guide.open()
			_update_panels()
			return
		&"danger_zone":
			toggle_danger_zone()
		&"retry":
			_open_retry_menu()
			return
		&"quit":
			_open_quit_menu()
			return
		&"end":
			turn_loop.end_player_turn()
	_enter_free_state()


func _on_map_menu_cancelled() -> void:
	_enter_free_state()


## "Are you sure?" before Retry throws the chapter's progress away. Back is
## first so a double-tapped Z can't restart by accident.
func _open_retry_menu() -> void:
	state = State.RETRY_CONFIRM
	retry_menu.open([&"back", &"retry"], {&"back": "Keep playing", &"retry": "Restart chapter"})
	_update_panels()


## The same "Are you sure?" menu as Retry, Back first, for going to the title.
func _open_quit_menu() -> void:
	state = State.QUIT_CONFIRM
	retry_menu.open([&"back", &"quit"], {&"back": "Keep playing", &"quit": "Quit to title"})
	_update_panels()


func _on_retry_menu_option(option_id: StringName) -> void:
	match option_id:
		&"retry":
			retry()
		&"quit":
			quit_to_title()
		_:
			_open_map_menu()


## Leaves the chapter for the title. Like Retry, nothing from this attempt is
## kept: the roster only changes on a win, and saves are made between chapters.
## Run on its own (F6) nothing listens, so the game closes instead.
func quit_to_title() -> void:
	if quit_requested.get_connections().is_empty():
		get_tree().quit()
		return
	quit_requested.emit()


## Restarts the chapter. GameFlow treats this like a loss: the roster only
## changes on a win, so the level reloads as it was when the chapter began.
## Run on its own (F6) nothing listens, so the scene reloads instead.
func retry() -> void:
	if ended.get_connections().is_empty():
		get_tree().reload_current_scene()
		return
	ended.emit(false)


# --- Panels and drawing ------------------------------------------------------


## What the terrain panel shows for `cell`: the terrain rules the game uses there
## (MapData.rules_terrain_at), with the move cost for the selected unit, or for a
## foot unit when nothing is selected.
func terrain_info_at(cell: Vector2i) -> TerrainInfo:
	var info := TerrainInfo.new()
	var terrain := level.pathfinding.terrain_at(cell)
	if terrain == null:
		info.terrain_name = "None"
		info.move_cost = TerrainInfo.IMPASSABLE
		return info
	info.terrain_name = terrain.display_name
	info.defense = terrain.defense
	info.avoid = terrain.avoid
	info.heal_percent = terrain.heal_percent
	var movement_type := Enums.MovementType.FOOT
	if level.selected != null:
		movement_type = level.selected.state.unit.class_data().movement_type
	info.move_cost = terrain.move_cost(movement_type)
	return info


func _on_cursor_moved(cell: Vector2i) -> void:
	previous_cursor_cell = _cursor_cell
	_cursor_cell = cell
	level.follow_cell(cell)
	var enemy := attackable_enemy_at(cell)
	var ally := healable_ally_at(cell) if enemy == null else null
	if enemy != null:
		_arrow_for_enemy(enemy)
	elif ally != null:
		_arrow_to_one_of(heal_cells_for(ally))
	else:
		_update_arrow()
	_update_panels()
	_update_hover()


## While choosing a destination the arrow traces the cursor, Fire Emblem style,
## so the player picks the exact route. Stepping to a cell next to the arrow's
## end extends it (if the unit can enter it and the route's terrain cost stays
## within its movement), stepping back onto the arrow cuts it
## there, a jump elsewhere in range rebuilds the shortest route, and leaving
## the range leaves the arrow as it was.
func _update_arrow() -> void:
	var unit := level.selected
	if state != State.UNIT_SELECTED or unit == null:
		arrow.set_path([])
		return
	var cell := cursor.cell
	if cell == unit.state.cell:
		arrow.set_path([])
		return

	var path := arrow.path
	var index := path.find(cell)
	if index >= 0:
		arrow.set_path(path.slice(0, index + 1))
		return

	var tail: Vector2i = path[-1] if not path.is_empty() else unit.state.cell
	var adjacent := (cell - tail).abs() == Vector2i(1, 0) or (cell - tail).abs() == Vector2i(0, 1)
	var extended: Array[Vector2i] = path.duplicate()
	if extended.is_empty():
		extended.append(unit.state.cell)
	extended.append(cell)
	# The traced route must stay on terrain the unit can enter, within its movement.
	if adjacent and level.pathfinding.is_passable(unit.state, cell) \
			and level.pathfinding.path_cost(unit.state, extended) <= unit.state.unit.stats.movement:
		arrow.set_path(extended)
	elif reachable.has(cell):
		arrow.set_path(level.pathfinding.find_path(unit.state, cell))
	# Otherwise the cursor is outside the range: keep the arrow where it was.


## The terrain and unit panels are only for free-cursor play. The terrain panel
## stays in its default bottom-left corner; to flip it away from the cursor
## instead, call terrain_panel.set_side(RIGHT if _is_left_half(cursor.cell) else LEFT).
## The unit panel keeps showing the last unit the cursor was on, in the top
## corner away from the cursor, and hides during the enemy phase. The objective
## panel takes the other top corner.
func _update_panels() -> void:
	if _banner_up():
		terrain_panel.hide()
		unit_panel.hide()
		objective_panel.hide()
		return
	var unit_side := (UnitPanel.ScreenSide.RIGHT if _is_left_half(cursor.cell)
			else UnitPanel.ScreenSide.LEFT)
	unit_panel.set_side(unit_side)
	terrain_panel.visible = _cursor_is_free()
	if terrain_panel.visible:
		terrain_panel.set_terrain(terrain_info_at(cursor.cell))
	# Rebuilt on every update, so kills, new turns and set_objective show at once.
	objective_panel.visible = terrain_panel.visible
	if objective_panel.visible:
		objective_panel.set_objective(ObjectiveInfo.from_objective(level.level_state.objective,
				level.level_state))
	if _cursor_is_free():
		var hovered := level.unit_at(cursor.cell)
		if hovered != null:
			last_hovered = hovered
	# A unit that fell is freed, so drop it rather than show a dead reference.
	if not is_instance_valid(last_hovered):
		last_hovered = null
	var player_turn := turn_loop == null or turn_loop.is_player_turn()
	unit_panel.visible = _cursor_is_free() and player_turn and last_hovered != null
	if unit_panel.visible:
		unit_panel.set_unit(UnitInfo.from_level_unit(last_hovered))
	# The objective gives up the top-right only while the unit panel is there.
	objective_panel.set_side(ObjectivePanel.ScreenSide.LEFT
			if unit_panel.visible and unit_side == UnitPanel.ScreenSide.RIGHT
			else ObjectivePanel.ScreenSide.RIGHT)


## Whether `cell` is in the map's left half. The camera stays centered on the
## map, so that's also the screen's left half.
func _is_left_half(cell: Vector2i) -> bool:
	var bounds := level.level_state.map_data.bounds()
	return cell.x < bounds.position.x + bounds.size.x / 2.0


## Cells on the map that `unit`'s equipped weapon heals when it attacks from
## where it stands. Empty for a weapon that doesn't heal, or without a weapon.
func _cells_in_on_hit_heal_range(unit: LevelUnitState) -> Dictionary:
	var cells := {}
	var weapon := unit.unit.equipped_weapon()
	if weapon == null or weapon.heal_amount <= 0:
		return cells
	var bounds := level.level_state.map_data.bounds()
	var reach := weapon.heal_radius
	for dx in range(-reach, reach + 1):
		for dy in range(-reach, reach + 1):
			var cell := unit.cell + Vector2i(dx, dy)
			# Same rule as Combat.area_heal: grid distance, the wielder's own cell included.
			if absi(dx) + absi(dy) <= reach and bounds.has_point(cell):
				cells[cell] = true
	return cells


## Cells on the map that `unit`'s equipped weapon reaches from where it stands
## (its min-max range, so a bow skips the cells next to it). Empty without a weapon.
func _cells_in_attack_range(unit: LevelUnitState) -> Dictionary:
	var cells := {}
	var weapon := unit.unit.equipped_weapon()
	if weapon == null:
		return cells
	var bounds := level.level_state.map_data.bounds()
	var reach := weapon.max_range
	for dx in range(-reach, reach + 1):
		for dy in range(-reach, reach + 1):
			var cell := unit.cell + Vector2i(dx, dy)
			if weapon.in_range(absi(dx) + absi(dy)) and bounds.has_point(cell):
				cells[cell] = true
	return cells


func _first_player_unit() -> LevelUnit:
	for unit: LevelUnit in level.unit_nodes.values():
		if unit.reference.faction == UnitReference.Faction.PLAYER:
			return unit
	return null
	
	
# --- Hover ranges and the danger zone ------------------------------------------


## Returns to free-cursor play, redrawing the panels and the hover even though
## the cursor may not have moved. Every way back to State.FREE goes through here.
func _enter_free_state() -> void:
	state = State.FREE
	_update_panels()
	_update_hover()


## Shows or hides every enemy's threat. Marked enemies show either way.
func toggle_danger_zone() -> void:
	danger_zone.toggle()
	_refresh_danger_zone()


## The move and attack ranges of `unit` on the current board. An enemy the AI
## never moves only attacks from where it stands.
func _ranges_for(unit: LevelUnitState) -> UnitRanges:
	var stays_put := unit.unit_ref.faction == UnitReference.Faction.ENEMY \
			and _enemy_stays_put(unit.unit_ref.id)
	return UnitRanges.compute(level.pathfinding, unit, level.level_state.map_data.bounds(), stays_put)


## True for an enemy the AI never moves (Stationary), so its danger zone is only
## its weapon range from where it stands.
func _enemy_stays_put(unit_id: String) -> bool:
	var controller := turn_loop.enemy_controller
	return controller != null and controller.strategy_for(unit_id) == EnemyAI.Strategy.STATIONARY


## The selected unit's ranges, drawn by state: its blue and red fringe while
## choosing a destination, the targeting cells while picking a target, nothing
## while trading (only the cursor on the partner), and just the blue otherwise.
## In State.FREE the layer belongs to the hover, so this leaves it alone.
func _redraw_selection() -> void:
	match state:
		State.FREE:
			return
		State.UNIT_SELECTED:
			range_overlay.set_cells(reachable, selected_fringe, selected_staff_fringe)
		State.TARGETING:
			range_overlay.set_cells(reachable, attack_cells, on_hit_heal_cells)
		State.STAFF_TARGETING:
			range_overlay.set_cells(reachable, {}, staff_cells)
		State.TRADE_PICK, State.TRADING:
			range_overlay.set_cells({}, {})
		_:
			range_overlay.set_cells(reachable, {})


func _update_hover() -> void:
	_update_hover_for(turn_loop.phase)


## In free-cursor play, shows the range of the unit under the cursor: any enemy or
## ally, or one of your units that hasn't acted. Clears it on anything else, and
## outside the player phase. Other states own the layer, so it's left alone.
func _update_hover_for(phase: TurnLoop.Phase) -> void:
	if state != State.FREE:
		return
	if _banner_up():
		range_overlay.set_cells({}, {})
		return
	var unit := level.unit_at(cursor.cell)
	if phase != TurnLoop.Phase.PLAYER or unit == null \
			or (unit.reference.faction == UnitReference.Faction.PLAYER and unit.state.has_acted):
		range_overlay.set_cells({}, {})
		return
	var ranges := _ranges_for(unit.state)
	var staff_fringe := ranges.staff_cells \
			if unit.reference.faction == UnitReference.Faction.PLAYER else {}
	range_overlay.set_cells(ranges.move_cells, ranges.attack_cells, staff_fringe)


func _refresh_danger_zone() -> void:
	_refresh_danger_zone_for(turn_loop.phase)


## Recomputes and draws the enemy threat from where everyone stands now. Hidden
## outside the player phase; the toggle and marks are kept for the next one.
func _refresh_danger_zone_for(phase: TurnLoop.Phase) -> void:
	if phase != TurnLoop.Phase.PLAYER:
		danger_zone.drop_dead_marks(level.level_state)
		range_overlay.set_threat({}, {})
		return
	danger_zone.recompute(level.level_state, level.pathfinding, _enemy_stays_put)
	range_overlay.set_threat(danger_zone.normal_cells, danger_zone.marked_cells)


## The seize cells are highlighted during the player phase, like the danger zone.
## Seize and escape cells stay marked in every phase, like the series' map art:
## where the goal is matters while the enemy moves too.
func _refresh_seize_cells(_phase: TurnLoop.Phase) -> void:
	range_overlay.set_seize_cells(level.level_state.objective.seize_cells())
	range_overlay.set_escape_cells(level.level_state.objective.escape_cells())


## Reinforcements changed the board: tints, the danger zone and hover follow.
func _on_units_arrived(ids: Array[String]) -> void:
	for id in ids:
		_watch_heals(level.level_state.level_units[id])
	level.update_tints()
	_refresh_danger_zone_for(turn_loop.phase)
	_update_hover_for(turn_loop.phase)


# --- Event scenes ------------------------------------------------------------
# What an event shows once its phase's banner is gone: dialogue over the map and
# arrivals running in, in the event's order. TurnLoop awaits present().


## Plays `steps` (TurnLoop.pending_steps) in order; input waits until they're
## done. With `instant` (the level just ended), or with banners off (tests), the
## dialogue is skipped and arrivals simply appear.
func present(steps: Array[Dictionary], instant := false) -> void:
	if instant or not show_banners:
		for step in steps:
			if step["type"] == "spawn":
				for id: String in step["ids"]:
					if level.unit_nodes.has(id):
						level.unit_nodes[id].visible = true
		return
	var before := state
	state = State.SCENE
	range_overlay.set_cells({}, {})
	terrain_panel.hide()
	unit_panel.hide()
	for step in steps:
		match step["type"]:
			"dialogue":
				await play_dialogue(StringName(step["dialogue"]))
			"spawn":
				await level.run_in(step["ids"])
	state = before
	_refresh_danger_zone()
	_update_panels()
	_update_hover()


## A battle or death quote (from Quotes): plays it over the map, or does nothing
## for "". With banners off (tests) it's only reported through quote_played.
func play_quote(dialogue_id: String) -> void:
	if dialogue_id.is_empty():
		return
	quote_played.emit(dialogue_id)
	if show_banners:
		await play_dialogue(StringName(dialogue_id))


## Plays a dialogue file over the map, returning when it's done. The map always
## shows through: the cutscene's dark background and any background image the
## file names are hidden in battle. A file that's missing, or whose every line
## failed to load, is skipped with a warning, since an empty cutscene would end
## before anything could wait for it.
func play_dialogue(dialogue_id: StringName) -> void:
	var path := dialogue_dir.path_join("%s.json" % dialogue_id)
	if not FileAccess.file_exists(path):
		push_warning("Battle: no dialogue '%s' at %s; skipped." % [dialogue_id, path])
		return
	var data := DialogueData.read(path)
	if data.lines.is_empty():
		push_warning("Battle: dialogue '%s' has no lines that load; skipped." % dialogue_id)
		return
	var scene: Cutscene = CutsceneScene.instantiate()
	_dialogue_up = true
	scene.get_node("Background").visible = false
	scene.get_node("%Backdrop").visible = false
	var done := [false]
	scene.finished.connect(func() -> void: done[0] = true)
	scene.play(data)
	$UI.add_child(scene)
	dialogue_shown.emit(dialogue_id)
	while not done[0]:
		await scene.finished
	_dialogue_up = false
	$UI.remove_child(scene)
	scene.queue_free()


# --- Music -----------------------------------------------------------------
func _on_phase_changed(phase: TurnLoop.Phase) -> void:
	# COMPLETE is left to _on_battle_finished, which knows who won.
	match phase:
		TurnLoop.Phase.PLAYER:
			music.stream = PLAYER_MUSIC
			music.play()
		TurnLoop.Phase.ENEMY:
			music.stream = ENEMY_MUSIC
			music.play()
	# Go by the phase given, not turn_loop.phase: they agree in play, and this
	# way the ranges can't depend on when the turn loop updates its own value.
	_refresh_danger_zone_for(phase)
	_refresh_seize_cells(phase)
	_update_hover_for(phase)
	_update_panels()


# --- Phase banner and end screen ---------------------------------------------


## Plays the banner for a new phase; TurnLoop awaits this before anyone acts.
## The panels and hover ranges stay hidden until the banner has gone.
func announce_phase(phase: TurnLoop.Phase) -> void:
	if not show_banners:
		return
	range_overlay.set_cells({}, {})
	terrain_panel.hide()
	unit_panel.hide()
	await phase_banner.play(phase)
	_update_panels()
	_update_hover()


func _banner_up() -> bool:
	return phase_banner.is_playing() or end_screen.visible


## Victory music on a win, silence on a defeat; the end screen waits for the
## player, then hands the result on through [signal ended].
func _on_battle_finished(won: bool) -> void:
	if won:
		music.stream = VICTORY_MUSIC
		music.play()
	else:
		music.stop()
	range_overlay.set_cells({}, {})
	end_screen.show_result(won)
	_update_panels()


## GameFlow listens to [signal ended] (outro on a win, a retry on a loss). Run on
## its own (F6) nothing listens, so the scene reloads instead.
func _on_end_screen_continue() -> void:
	if ended.get_connections().is_empty():
		get_tree().reload_current_scene()
		return
	ended.emit(end_screen.won)
