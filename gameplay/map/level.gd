class_name Level
extends Node2D
## A playable map. Shows a LevelState (an authored level or a save) as stacked
## TileMapLayers, a walls layer (walls, doors and chests) above them, and LevelUnits on top, built by
## rebuild(). Units stand on tile cells; the vertex data in MapData only decides
## which tiles get drawn.

## Seconds a unit takes to cross one tile.
const STEP_TIME := 0.15
## Seconds a defeated unit takes to fade off the map.
const FADE_TIME := 0.3
## Seconds an arriving unit takes to run in from the next cell.
const RUN_IN_TIME := 0.3
## On a map taller than the screen the camera stays centred, except that once
## the cursor comes within CAMERA_TOP_ROWS rows of the top it nudges down just
## enough to show the top row whole, plus CAMERA_MARGIN pixels. It goes back
## only when the cursor is CAMERA_RETURN_ROWS rows or more from the top, so
## working near the top doesn't make it bounce.
const CAMERA_TOP_ROWS := 2
const CAMERA_RETURN_ROWS := 6
const CAMERA_MARGIN := 4.0
const CAMERA_SCROLL_TIME := 0.12
const SELECTED_TINT := Color(1.0, 1.0, 0.5)
const ACTED_TINT := Color(0.55, 0.55, 0.55)
## Grass, sand and dirt fills: percent of cells that try for a decorated tile
## (a bush, flowers, a crab...). 0 = plain tiles only.
const DECORATION_PERCENT := 20
## A decorated cell keeps this many cells (in every direction, diagonals too)
## free of other decorations, so they never clump.
const DECORATION_SPACING := 2

## Loaded and built in _ready when set.
@export_file("*.json") var level_path := ""
@export var tile_size := Vector2i(16, 16)
@export var camera_zoom := 1.0
## Off in the map editor, which brings its own camera.
@export var create_camera := true

## The map and unit states this level shows; null until one is loaded or assigned.
var level_state: LevelState

var pathfinding: Pathfinding
var tiles: LevelTileSet
var layers_root: Node2D
var walls_layer: TileMapLayer
var units_root: Node2D
var camera: Camera2D
## id -> LevelUnit; the views for `level_state.level_units`.
var unit_nodes: Dictionary = {}
var selected: LevelUnit = null
## The side whose phase it is. Only its units are grayed once they've acted, so
## enemies look normal again on your turn (and yours while enemies act), as in FE.
var acting_faction := UnitReference.Faction.PLAYER
var moving := false
var _camera_tween: Tween
## The camera is nudged down to show the top row (see follow_cell).
var _camera_nudged := false


## Character id -> Unit.save_state(): the army's progress from earlier chapters
## (GameFlow's roster). Set before the Level enters the tree; applied on load.
var roster: Dictionary = {}
## True in a battle: reinforcements wait off the map until their event. False in
## the editor, which shows every placement where it arrives.
@export var holds_reinforcements := false
## Arrivals start hidden, for Battle to show with run_in() once their event's
## turn in the presentation comes. Off (the default), they appear at once.
var arrivals_hidden := false


func _ready() -> void:
	if level_state == null:
		if level_path.is_empty():
			return
		level_state = LevelState.load_file(level_path)
		if level_state == null:
			return
	apply_roster()
	if holds_reinforcements:
		level_state.hold_back_reinforcements()
	rebuild()


## Gives each player character its roster entry (level, EXP, stats, items), healed
## to full for the new chapter.
func apply_roster() -> void:
	for state: LevelUnitState in level_state.level_units.values():
		var id := state.unit_ref.character_id
		if state.unit_ref.faction != UnitReference.Faction.PLAYER or id.is_empty() or not roster.has(id):
			continue
		state.unit.apply_saved_state(roster[id])
		state.unit.current_hp = state.unit.max_hp()


## Every player character's state, by character id, for the roster. Fallen ones
## too: casual mode, so they return next chapter with what they'd earned.
func collect_roster() -> Dictionary:
	var out := {}
	for state: LevelUnitState in level_state.level_units.values():
		var id := state.unit_ref.character_id
		if state.unit_ref.faction == UnitReference.Faction.PLAYER and not id.is_empty():
			out[id] = state.unit.save_state()
	return out


# --- Scene construction ----------------------------------------------------


## Rebuilds the layer, unit and camera nodes from `level_state`.
func rebuild() -> void:
	clear_scene()
	var max_z := _build_layers()
	_build_walls(max_z + 1)
	_spawn_units(max_z + 2)
	pathfinding = Pathfinding.new(level_state)
	if create_camera:
		_setup_camera()


func clear_scene() -> void:
	for node in [layers_root, walls_layer, units_root, camera]:
		if node != null:
			remove_child(node)
			node.free()
	layers_root = null
	walls_layer = null
	units_root = null
	camera = null
	unit_nodes.clear()
	selected = null
	moving = false


## Returns the highest layer z so units can be drawn above it.
func _build_layers() -> int:
	tiles = LevelTileSet.new(tile_size)
	layers_root = Node2D.new()
	layers_root.name = "Layers"
	add_child(layers_root)

	var max_z := 0
	for layer in level_state.map_data.sorted_layers():
		var terrain := TerrainType.load_by_id(layer.terrain)
		if terrain == null:
			push_error("Layer '%s': unknown terrain '%s'" % [layer.name, layer.terrain])
			continue
		tiles.add_terrain(terrain)

		var tile_layer := TileMapLayer.new()
		tile_layer.name = layer.name
		tile_layer.tile_set = tiles.tile_set
		tile_layer.z_index = layer.z
		layers_root.add_child(tile_layer)
		_paint_layer(tile_layer, layer, terrain)
		max_z = maxi(max_z, layer.z)
	return max_z


## Redraws one layer's tiles after its verts changed (used by the map editor).
func repaint_layer(layer_name: String) -> void:
	var layer: MapLayer = level_state.map_data.layers.get(layer_name)
	var tile_layer := layers_root.get_node_or_null(NodePath(layer_name)) as TileMapLayer
	if layer == null or tile_layer == null:
		return
	var terrain := TerrainType.load_by_id(layer.terrain)
	tiles.add_terrain(terrain)
	tile_layer.clear()
	_paint_layer(tile_layer, layer, terrain)
	# A brush stroke changed which corners this layer covers.
	level_state.map_data.invalidate_terrain_cache()


func _paint_layer(tile_layer: TileMapLayer, layer: MapLayer, terrain: TerrainType) -> void:
	var source_id := tiles.source_id_for(terrain)
	var masks := layer.cell_masks()
	# Cells in a fixed order, so which decoration wins a crowded spot is the
	# same on every load.
	var cells: Array = masks.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	var decorated: Array[Vector2i] = []
	for cell: Vector2i in cells:
		var mask: int = masks[cell]
		var atlas_coords := terrain.atlas_coords(mask)
		if mask == CornerMask.FILL and terrain.id in TerrainType.VARIED_FILL_TERRAINS:
			# Seed each cell independently so repainting stays stable without the
			# diagonal bands produced by a simple coordinate modulo.
			var cell_rng := RandomNumberGenerator.new()
			cell_rng.seed = hash("%s:%s:%d:%d" % [layer.name, terrain.id, cell.x, cell.y])
			var roll := cell_rng.randi_range(0, 99)
			if roll < DECORATION_PERCENT and not _near_decoration(cell, decorated):
				decorated.append(cell)
				var decorations := TerrainType.DECORATED_FILLS
				atlas_coords = decorations[roll % decorations.size()]
			else:
				# The plain variants, in equal shares.
				var plains := TerrainType.PLAIN_FILLS
				atlas_coords = plains[int(roll * plains.size() / 100.0)]
		tile_layer.set_cell(cell, source_id, atlas_coords)


func _near_decoration(cell: Vector2i, decorated: Array[Vector2i]) -> bool:
	for other in decorated:
		if absi(other.x - cell.x) <= DECORATION_SPACING and absi(other.y - cell.y) <= DECORATION_SPACING:
			return true
	return false


func _build_walls(z: int) -> void:
	walls_layer = TileMapLayer.new()
	walls_layer.name = "Walls"
	walls_layer.tile_set = tiles.tile_set
	walls_layer.z_index = z
	add_child(walls_layer)
	_paint_walls()


## Redraws the walls, doors, forts and chests after they changed (the map editor,
## or a door or chest opened in play).
func repaint_walls() -> void:
	walls_layer.clear()
	_paint_walls()
	# Which cells are walls, doors or forts (or which doors are open) changed.
	level_state.map_data.invalidate_terrain_cache()


func _paint_walls() -> void:
	var map_data := level_state.map_data
	_paint_sheet(WallTiles.cell_tiles(map_data.walls, map_data.doors),
			WallTiles.TEXTURE_PATH, WallTiles.all_atlas_coords())
	_paint_sheet(WallTiles.door_tiles(map_data.walls, map_data.doors, map_data.opened_doors),
			WallTiles.DOOR_TEXTURE_PATH, WallTiles.all_door_atlas_coords())
	var fort_tiles := {}
	for cell: Vector2i in map_data.forts:
		fort_tiles[cell] = WallTiles.fort_coords(map_data.forts[cell])
	_paint_sheet(fort_tiles, WallTiles.FORT_TEXTURE_PATH, WallTiles.all_fort_atlas_coords())
	# Chests share the walls layer: a cell holds one piece, and they draw at the same height.
	_paint_sheet(ChestTiles.cell_tiles(map_data.chests, map_data.opened_chests),
			ChestTiles.TEXTURE_PATH, ChestTiles.all_atlas_coords())


## Draws `cell_tiles` (cell -> atlas coords) from one sheet onto the walls layer.
## A sheet nothing uses isn't loaded.
func _paint_sheet(cell_tiles: Dictionary, texture_path: String, coords: Array[Vector2i]) -> void:
	if cell_tiles.is_empty():
		return
	var source_id := tiles.add_tiles(texture_path, WallTiles.TILE_SIZE, coords)
	for cell: Vector2i in cell_tiles:
		walls_layer.set_cell(cell, source_id, cell_tiles[cell])


## Opens the closed door at `cell`: from now on it plays as the terrain under it.
## False when there's no closed door there.
func open_door(cell: Vector2i) -> bool:
	if not level_state.map_data.is_closed_door(cell):
		return false
	level_state.map_data.opened_doors.append(cell)
	repaint_walls()
	return true


## Rebuilds just the unit nodes from `level_state` (used by the map editor).
func respawn_units() -> void:
	var z := units_root.z_index
	remove_child(units_root)
	units_root.free()
	unit_nodes.clear()
	selected = null
	_spawn_units(z)


func _spawn_units(z: int) -> void:
	units_root = Node2D.new()
	units_root.name = "Units"
	units_root.z_index = z
	add_child(units_root)

	for id in level_state.level_units:
		var state: LevelUnitState = level_state.level_units[id]
		if not state.is_alive():
			continue
		var unit := LevelUnit.create(state.unit_ref, state)
		units_root.add_child(unit)
		unit.global_position = cell_center(state.cell)
		unit_nodes[id] = unit


func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.name = "Camera"
	camera.zoom = Vector2(camera_zoom, camera_zoom)
	var bounds := level_state.map_data.bounds()
	camera.position = (Vector2(bounds.position) + Vector2(bounds.size) / 2.0) * Vector2(tile_size)
	add_child(camera)
	camera.make_current()


## On a map taller than the screen, nudges the camera down once `cell` is in
## the top CAMERA_TOP_ROWS rows, so the top row shows whole, and back to the
## centre once it's CAMERA_RETURN_ROWS rows or more down. Nothing else scrolls:
## the bottom row and the sides stay as the centred camera shows them.
## `screen` is the visible area in pixels; zero means the viewport's (tests
## pass their own, so the window doesn't matter).
func follow_cell(cell: Vector2i, screen := Vector2.ZERO) -> void:
	if camera == null or level_state == null:
		return
	var view := (screen if screen != Vector2.ZERO else get_viewport_rect().size) / camera.zoom
	var bounds := level_state.map_data.bounds()
	var top := float(bounds.position.y * tile_size.y)
	var bottom := float(bounds.end.y * tile_size.y)
	var row := cell.y - bounds.position.y
	if bottom - top <= view.y:
		_camera_nudged = false
	elif row < CAMERA_TOP_ROWS:
		_camera_nudged = true
	elif row >= CAMERA_RETURN_ROWS:
		_camera_nudged = false
	var target := Vector2(bounds.position + bounds.end) * Vector2(tile_size) / 2.0
	if _camera_nudged:
		target.y = top - CAMERA_MARGIN + view.y / 2.0
	if target.is_equal_approx(camera.position):
		return
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween()
	_camera_tween.tween_property(camera, "position", target, CAMERA_SCROLL_TIME)


# --- Movement and selection ------------------------------------------------
# Input lives in Battle (play) and MapEditor (editing); this node only shows.


func walk(unit: LevelUnit, path: Array[Vector2i]) -> void:
	moving = true
	var tween := create_tween()
	# path[0] is the cell the unit is already standing on.
	for i in range(1, path.size()):
		tween.tween_callback(unit.play_animation.bind("walk", path[i] - path[i - 1]))
		tween.tween_property(unit, "global_position", cell_center(path[i]), STEP_TIME)
	await tween.finished
	unit.state.cell = path[-1]
	unit.state.has_moved = true
	unit.play_animation("idle")
	moving = false


func select(unit: LevelUnit) -> void:
	selected = unit
	update_tints()


## Selected units are tinted yellow and units that have acted grey.
func update_tints() -> void:
	for unit: LevelUnit in unit_nodes.values():
		if unit == selected:
			unit.modulate = SELECTED_TINT
		elif unit.state.has_acted and unit.reference.faction == acting_faction:
			unit.modulate = ACTED_TINT
		else:
			unit.modulate = Color.WHITE


## Brings a pending reinforcement onto the map: on its start cell, or the nearest
## free cell it can stand on when that one's taken (its state.cell after). Returns
## false when there's none; then it keeps waiting.
func arrive(id: String) -> bool:
	var state: LevelUnitState = level_state.pending_units.get(id)
	if state == null:
		return false
	var found: Variant = _nearest_free_cell(state, state.cell)
	if found == null:
		push_warning("Level: no free cell for reinforcement '%s'; it waits." % id)
		return false
	var cell: Vector2i = found
	level_state.pending_units.erase(id)
	level_state.level_units[id] = state
	state.cell = cell
	var unit := LevelUnit.create(state.unit_ref, state)
	units_root.add_child(unit)
	unit.global_position = cell_center(cell)
	unit.visible = not arrivals_hidden
	unit_nodes[id] = unit
	return true


## Where an arrival on `state.cell` runs in from: the next cell toward the
## nearest map edge, else toward the other edges, nearest first. A cell beyond
## the drawn map (outside the bounds, or with no terrain at all, like the rim of
## partly drawn edge cells) is fine: it comes in from off the map. A cell on the
## map must be free and one it could stand on. Its own cell when every side is
## blocked: it fades in instead.
func run_in_start(state: LevelUnitState) -> Vector2i:
	var bounds := level_state.map_data.bounds()
	var c := state.cell
	# [distance to that edge, tie order, direction]: equal distances keep this order.
	var sides := [
		[c.x - bounds.position.x, 0, Vector2i.LEFT],
		[bounds.end.x - 1 - c.x, 1, Vector2i.RIGHT],
		[c.y - bounds.position.y, 2, Vector2i.UP],
		[bounds.end.y - 1 - c.y, 3, Vector2i.DOWN],
	]
	sides.sort()
	for side: Array in sides:
		var cell: Vector2i = c + side[2]
		if not bounds.has_point(cell) or not pathfinding.is_walkable(cell):
			return cell
		if unit_at(cell) == null and pathfinding.move_cost(state, cell) != TerrainData.IMPASSABLE:
			return cell
	return c


## Shows the arrivals `ids` all at once: each walks in from run_in_start, or fades
## in where there's no room. Only the picture moves: cells and turn flags are
## already set (by arrive), so this never counts as a move.
func run_in(ids: Array) -> void:
	var tween := create_tween().set_parallel(true)
	var walkers := {}
	var any := false
	for id: String in ids:
		var unit := unit_nodes.get(id) as LevelUnit
		if unit == null:
			continue
		any = true
		unit.visible = true
		var start := run_in_start(unit.state)
		if start == unit.state.cell:
			unit.modulate.a = 0.0
			tween.tween_property(unit, "modulate:a", 1.0, FADE_TIME)
			continue
		walkers[unit] = unit.state.facing
		unit.global_position = cell_center(start)
		unit.play_animation("walk", unit.state.cell - start)
		tween.tween_property(unit, "global_position", cell_center(unit.state.cell), RUN_IN_TIME)
	if not any:
		tween.kill()
		return
	await tween.finished
	for unit: LevelUnit in walkers:
		unit.state.facing = walkers[unit]
		unit.play_animation("idle")


## Breadth-first from `start`: the first in-bounds cell `state` can stand on with
## no living unit on it, or null when there's none. (Not a sentinel cell: maps can
## use negative coordinates, so any Vector2i might be a real cell.)
func _nearest_free_cell(state: LevelUnitState, start: Vector2i) -> Variant:
	var taken := {}
	for other: LevelUnitState in level_state.level_units.values():
		if other.is_alive():
			taken[other.cell] = true
	var bounds := level_state.map_data.bounds()
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if not taken.has(cell) and pathfinding.move_cost(state, cell) != TerrainData.IMPASSABLE:
			return cell
		for step: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next := cell + step
			if bounds.has_point(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return null


## Puts `unit` on `cell` at once, with no walk (used to undo a move).
func place_unit(unit: LevelUnit, cell: Vector2i) -> void:
	unit.state.cell = cell
	unit.global_position = cell_center(cell)


## Fades `unit` out, then removes its node. Its state stays in level_state at 0 HP.
func fade_out_unit(unit: LevelUnit) -> void:
	var tween := create_tween()
	tween.tween_property(unit, "modulate:a", 0.0, FADE_TIME)
	await tween.finished
	remove_unit(unit)


## Takes `unit`'s node off the map at once.
func remove_unit(unit: LevelUnit) -> void:
	unit_nodes.erase(unit.reference.id)
	if selected == unit:
		selected = null
	units_root.remove_child(unit)
	unit.free()


## Lets every unit move and act again.
func reset_turn() -> void:
	for state: LevelUnitState in level_state.level_units.values():
		state.reset_turn()
	update_tints()


func unit_at(cell: Vector2i) -> LevelUnit:
	for unit in unit_nodes.values():
		if unit.state.cell == cell:
			return unit
	return null


func cell_at(global_pos: Vector2) -> Vector2i:
	return Vector2i((to_local(global_pos) / Vector2(tile_size)).floor())


func cell_center(cell: Vector2i) -> Vector2:
	return to_global((Vector2(cell) + Vector2(0.5, 0.5)) * Vector2(tile_size))
