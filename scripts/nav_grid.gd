extends RefCounted

## Grid A* over the flat arena.
##
## Static level obstacles are marked once with `block_rect`. Corpses mark extra
## cells with `block_circle` and can release them again with `unblock_circle`.
## Base walls and overlapping corpses are preserved via separate flags/counts.

const CELL := 1.0

var _astar: AStarGrid2D
var _origin: Vector2
var _cols: int
var _rows: int
var _base_solid: PackedByteArray
var _dynamic_count: PackedInt32Array
var _reachable: PackedByteArray


func _init(origin: Vector2, cols: int, rows: int) -> void:
	_origin = origin
	_cols = cols
	_rows = rows
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, cols, rows)
	_astar.cell_size = Vector2(CELL, CELL)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	_base_solid.resize(cols * rows)
	_dynamic_count.resize(cols * rows)


func world_to_cell(pos: Vector3) -> Vector2i:
	return Vector2i(
		clampi(int(floor((pos.x - _origin.x) / CELL)), 0, _cols - 1),
		clampi(int(floor((pos.z - _origin.y) / CELL)), 0, _rows - 1)
	)


func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(
		_origin.x + (cell.x + 0.5) * CELL,
		0.0,
		_origin.y + (cell.y + 0.5) * CELL
	)


func is_solid(cell: Vector2i) -> bool:
	if not _in_bounds(cell):
		return true
	return _astar.is_point_solid(cell)


func block_rect(center: Vector3, half_xz: Vector2, padding: float) -> void:
	var x0 := center.x - half_xz.x - padding
	var x1 := center.x + half_xz.x + padding
	var z0 := center.z - half_xz.y - padding
	var z1 := center.z + half_xz.y + padding
	var cx0 := int(floor((x0 - _origin.x) / CELL))
	var cx1 := int(floor((x1 - _origin.x) / CELL))
	var cz0 := int(floor((z0 - _origin.y) / CELL))
	var cz1 := int(floor((z1 - _origin.y) / CELL))
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			_mark_base(Vector2i(cx, cz))


func block_circle(center: Vector3, radius: float) -> void:
	for cell in _circle_cells(center, radius):
		_mark_dynamic(cell)


func unblock_circle(center: Vector3, radius: float) -> void:
	for cell in _circle_cells(center, radius):
		_unmark_dynamic(cell)


## Flood-fills the open cells connected to `from`. The spawner uses this so it
## never places enemies in a sealed-off pocket (or behind a closed door).
func compute_reachability(from: Vector3) -> void:
	_reachable.resize(_cols * _rows)
	_reachable.fill(0)
	var start := world_to_cell(from)
	if is_solid(start):
		start = _nearest_open(start)
	if start.x < 0:
		return

	var queue: Array[Vector2i] = [start]
	_reachable[_index(start)] = 1
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cell + dir
			if not _in_bounds(n):
				continue
			if _reachable[_index(n)] == 1:
				continue
			if is_solid(n):
				continue
			_reachable[_index(n)] = 1
			queue.append(n)


func is_reachable_cell(cell: Vector2i) -> bool:
	if not _in_bounds(cell):
		return false
	if _reachable.size() != _cols * _rows:
		return false
	return _reachable[_index(cell)] == 1


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var start := world_to_cell(from)
	var goal := world_to_cell(to)
	if is_solid(goal):
		goal = _nearest_open(goal)
	if is_solid(start):
		start = _nearest_open(start)
	if start.x < 0 or goal.x < 0 or start == goal:
		return PackedVector3Array()

	var ids := _astar.get_id_path(start, goal, true)
	if ids.is_empty():
		return PackedVector3Array()

	# Greedy string-pulling: jump to the furthest later cell that still has a
	# clear straight line, so enemies take clean routes instead of hugging walls.
	var smoothed: Array[Vector2i] = []
	var anchor := 0
	smoothed.append(ids[0])
	while anchor < ids.size() - 1:
		var next := anchor + 1
		for candidate in range(ids.size() - 1, anchor, -1):
			if _line_clear_cells(ids[anchor], ids[candidate]):
				next = candidate
				break
		smoothed.append(ids[next])
		anchor = next

	var points := PackedVector3Array()
	for id in smoothed:
		points.append(cell_to_world(id))
	return points


func _circle_cells(center: Vector3, radius: float) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var r := int(ceil(radius / CELL))
	var c := world_to_cell(center)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var cell := Vector2i(c.x + dx, c.y + dz)
			var w := cell_to_world(cell)
			if Vector2(w.x - center.x, w.z - center.z).length() <= radius + CELL * 0.5:
				cells.append(cell)
	return cells


func _line_clear_cells(a: Vector2i, b: Vector2i) -> bool:
	var steps := int(maxf(absf(float(b.x - a.x)), absf(float(b.y - a.y))) * 4.0) + 1
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var cx := int(round(lerpf(float(a.x), float(b.x), t)))
		var cy := int(round(lerpf(float(a.y), float(b.y), t)))
		if is_solid(Vector2i(cx, cy)):
			return false
	return true


func _index(cell: Vector2i) -> int:
	return cell.y * _cols + cell.x


func _in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _cols and cell.y < _rows


func _mark_base(cell: Vector2i) -> void:
	if not _in_bounds(cell):
		return
	_base_solid[_index(cell)] = 1
	_astar.set_point_solid(cell, true)


func _mark_dynamic(cell: Vector2i) -> void:
	if not _in_bounds(cell):
		return
	var i := _index(cell)
	if _base_solid[i] == 1:
		return
	_dynamic_count[i] += 1
	_astar.set_point_solid(cell, true)


func _unmark_dynamic(cell: Vector2i) -> void:
	if not _in_bounds(cell):
		return
	var i := _index(cell)
	if _base_solid[i] == 1:
		return
	if _dynamic_count[i] <= 0:
		return
	_dynamic_count[i] -= 1
	if _dynamic_count[i] == 0:
		_astar.set_point_solid(cell, false)


func _nearest_open(cell: Vector2i) -> Vector2i:
	if not is_solid(cell):
		return cell
	for radius in range(1, 8):
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var c := Vector2i(cell.x + dx, cell.y + dz)
				if not is_solid(c):
					return c
	return Vector2i(-1, -1)
