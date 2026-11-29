## Grid.gd
## ============================================================
## Level-grid utility stub
##
## Provides helpers for snapping world positions to a tile grid,
## useful for placing structures and calculating launch trajectories.
##
## Owner: GDScript Developer & Integration Lead
## ============================================================
extends RefCounted
class_name Grid

# ------------------------------------------------------------------
# Configuration
# ------------------------------------------------------------------
## Width and height of one grid cell in world pixels.
const CELL_SIZE: Vector2 = Vector2(64, 64)

# ------------------------------------------------------------------
# Public helpers
# ------------------------------------------------------------------

## Convert a world-space position to the nearest grid cell coordinate.
static func world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / CELL_SIZE.x)),
		int(floor(world_pos.y / CELL_SIZE.y))
	)

## Convert a grid cell coordinate back to its top-left world position.
static func cell_to_world(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * CELL_SIZE.x, cell.y * CELL_SIZE.y)

## Return the centre of a grid cell in world space.
static func cell_center(cell: Vector2i) -> Vector2:
	return cell_to_world(cell) + CELL_SIZE * 0.5

## Check whether a world position falls inside the given rect (in cell coords).
static func is_in_bounds(world_pos: Vector2, bounds: Rect2i) -> bool:
	var cell := world_to_cell(world_pos)
	return bounds.has_point(cell)
