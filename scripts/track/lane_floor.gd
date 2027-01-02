@tool
class_name LaneFloor
extends RefCounted
## What is really under an open-ground lane, read from collision with rays: where there is floor, how
## high it is, what stands on it and where there is nothing. The race reads it once before the start,
## for rivals and restarts. Track Lab reads it too, to say what it found. Nothing here moves or builds
## anything. See docs/OPEN_GROUND.md.

## Floor counts from this far above the lane to this far below it. Lower than that is falling.
const ABOVE := 3.0
const BELOW := 15.0
const FOLLOW := 15.0          # how far above the lane a floor already being followed may climb
const SPACING := 2.0          # metres between readings, along and across
const MOST_CELLS := 60000     # a huge lane is read more coarsely instead of stalling the start
const BODY := 2.6             # clear radius looked for round a machine; readings sit up to 1.4 m apart
const HEIGHT := 4.2
const ROOM := 2.0             # a machine's middle keeps this far from a drop
const STEP_UP := 0.5          # tallest lip a machine is expected to float over
const STEEPEST := 0.8         # metres climbed per metre before a slope counts as a wall
const CLIMB := 0.45           # rise per metre between two readings before it is a step, not a ramp
const HOP_SPEED := 60.0       # m/s a rival is trusted to carry over a hole it could steer round
enum { CLEAR, EDGE, SOLID, NOTHING, JUMP }

var geometry: TrackGeometry
## One for each open stretch: {s0, s1, step, rows, cols, y, state, route}. Cells run row by row.
## `route` is the column of the easiest way through at each row.
var stretches: Array[Dictionary] = []
## Holes on the easiest way through: {s0, s1, lip_y, landing_y, slope, speed}. `speed` is
## what a jump needs in m/s, INF if it cannot be made.
var holes: Array[Dictionary] = []


func _init(g: TrackGeometry) -> void:
	geometry = g


func scan(space: PhysicsDirectSpaceState3D, ignore: Array[RID] = []) -> void:
	stretches.clear()
	holes.clear()
	var spacing := SPACING
	var cells := 0.0
	for open in geometry.open_stretches: cells += (open.s1 - open.s0) * _widest(open) / (SPACING * SPACING)
	if cells > MOST_CELLS: spacing *= sqrt(cells / MOST_CELLS)
	for open in geometry.open_stretches: _scan_stretch(open, spacing, space, ignore)


## Only wide world gates can cover alternate routes. Keep the run-up and landing clear.
func open_checkpoints() -> PackedFloat32Array:
	var result := PackedFloat32Array()
	if not geometry.hybrid_checkpoints or not geometry.world_boundaries or geometry.closed or geometry.finish_s < 0.0:
		return result
	var s := geometry.start_s
	while s + geometry.checkpoint_interval < geometry.finish_s - 100.0:
		s += geometry.checkpoint_interval
		if _stretch_at(s).is_empty() or crosses_hole(s-120.0,s+420.0): continue
		var i := geometry.idx(s)
		if geometry.widths[i]<24.0 or absf(geometry.tangents[i].y)>0.22: continue
		if geometry.tangents[geometry.idx(s-60.0)].dot(geometry.tangents[geometry.idx(s+60.0)])<0.985: continue
		if not geometry.clear_spawn(s,10.0): continue
		var clear := true
		for gate in geometry.checkpoints:
			if absf(gate-s)<60.0:
				clear=false
				break
		if not clear: continue
		for offset in [-6.0,0.0,6.0]:
			if state_at(s,offset)!=CLEAR or not blocked(s-6.0,offset,s+32.0,offset).is_empty():
				clear=false
				break
		if clear: result.append(s)
	return result


func _widest(open: Dictionary) -> float:
	var widest := 2.0
	var s: float = open.s0
	while s <= open.s1:
		widest = maxf(widest, geometry.widths[geometry.idx(s)])
		s += 4.0
	return widest


func _scan_stretch(open: Dictionary, spacing: float, space: PhysicsDirectSpaceState3D, ignore: Array[RID]) -> void:
	var span: float = open.s1 - open.s0
	var rows := maxi(2, ceili(span / spacing) + 1)
	var cols := maxi(3, ceili(_widest(open) / spacing) + 1)
	var grid := {"s0": open.s0, "s1": open.s1, "step": span / (rows - 1), "rows": rows, "cols": cols}
	var y := PackedFloat32Array()
	var state := PackedByteArray()
	var bare := PackedByteArray()   # rows with no floor anywhere across the lane
	y.resize(rows * cols)
	state.resize(rows * cols)
	bare.resize(rows)
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = Game.LAYER_WORLD
	ray.exclude = ignore
	var body := CylinderShape3D.new()
	body.radius = BODY
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = body
	room.collision_mask = Game.LAYER_WORLD
	room.exclude = ignore
	for row in rows:
		var i := geometry.idx(_wrap(open.s0 + row * float(grid.step)))
		var found := false
		for col in cols:
			var cell := row * cols + col
			var at := geometry.edge(i, 2.0 * col / (cols - 1) - 1.0)
			ray.from = at + Vector3.UP * ABOVE
			ray.to = at + Vector3.DOWN * BELOW
			var hit := space.intersect_ray(ray)
			if hit.is_empty() and row > 0 and state[cell - cols] != NOTHING:
				# A deck can climb out of the window while the lane stays low. Follow the floor the last
				# row stood on, but never step up onto something new.
				var last := y[cell - cols]
				var reach := STEP_UP + STEEPEST * float(grid.step)
				ray.from = Vector3(at.x, last + reach, at.z)
				ray.to = Vector3(at.x, last - reach, at.z)
				hit = space.intersect_ray(ray)
				if not hit.is_empty() and (hit.position.y < at.y or hit.position.y > at.y + FOLLOW): hit = {}
			if hit.is_empty():
				y[cell] = NAN
				state[cell] = NOTHING
				continue
			found = true
			y[cell] = hit.position.y
			var normal: Vector3 = hit.normal
			var grade := Vector2(normal.x, normal.z).length() / maxf(0.01, normal.y)
			if normal.y <= 0.0 or grade > STEEPEST:
				state[cell] = SOLID
				continue
			# Start above the slope itself, or every ramp would count as something in the way.
			var lift := 0.6 + BODY * grade
			body.height = maxf(0.5, HEIGHT - lift)
			room.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, y[cell] + lift + body.height * 0.5, at.z))
			if not space.intersect_shape(room, 1).is_empty(): state[cell] = SOLID
		bare[row] = 0 if found else 1
	_find_jumps(grid, y, state, bare)
	_mark_edges(grid, state)
	_clear_landings(grid, y, state)
	_fill_heights(grid, y, state)
	grid["y"] = y
	grid["state"] = state
	grid["route"] = _easiest_way(grid, y, state)
	stretches.append(grid)
	_measure_holes(grid)


## Holes a machine flies over instead of steering round, judged along the lane one column at a time,
## because a deck's end rarely sits square to it. Short ones and drops count. So does any hole the
## whole lane has to cross somewhere, whatever it takes.
func _find_jumps(grid: Dictionary, y: PackedFloat32Array, state: PackedByteArray, bare: PackedByteArray) -> void:
	var cols: int = grid.cols
	var rows: int = grid.rows
	for col in cols:
		var row := 0
		while row < rows:
			if state[row * cols + col] != NOTHING:
				row += 1
				continue
			var first := row
			var unavoidable := false
			while row < rows and state[row * cols + col] == NOTHING:
				unavoidable = unavoidable or bare[row] == 1
				row += 1
			var lip := _road_height(grid, col, true) if first == 0 else y[(first - 1) * cols + col]
			var before := y[(first - 3) * cols + col] if first > 2 else NAN
			var slope := 0.0 if is_nan(before) else (lip - before) / (2.0 * float(grid.step))
			var landing := _road_height(grid, col, false) if row == rows else y[row * cols + col]
			var width := (row - first + 1) * float(grid.step)
			var fall := 0.5 * TrackGeometry.JUMP_GRAVITY * pow(width / HOP_SPEED, 2)
			if not unavoidable and fall > lip - landing + slope * width + STEP_UP: continue
			for k in range(first, row):
				state[k * cols + col] = JUMP
				y[k * cols + col] = landing   # as over a jump gap: the level of the far side


## Height of the road just before or just after the stretch, at a column.
func _road_height(grid: Dictionary, col: int, at_start: bool) -> float:
	return geometry.edge(geometry.idx(_wrap(grid.s0 - 1.0 if at_start else grid.s1 + 1.0)), 2.0 * col / (int(grid.cols) - 1) - 1.0).y


## Floor too close to a drop for a machine's middle. A row that would have no lane left at all, such
## as a narrow gangway, keeps its floor: tight is still better than impossible.
func _mark_edges(grid: Dictionary, state: PackedByteArray) -> void:
	var cols: int = grid.cols
	for row in int(grid.rows):
		var across := maxf(0.1, geometry.widths[geometry.idx(_wrap(grid.s0 + row * float(grid.step)))] / (cols - 1))
		var reach := maxi(1, ceili(ROOM / across))
		var edges := PackedInt32Array()
		var open := 0
		for col in cols:
			var cell := row * cols + col
			if state[cell] == JUMP: open += 1
			if state[cell] != CLEAR: continue
			open += 1
			for other in range(maxi(0, col - reach), mini(cols, col + reach + 1)):
				if state[row * cols + other] == NOTHING:
					edges.append(cell)
					break
		if edges.size() < open:
			for cell in edges: state[cell] = EDGE


## The foot of a drop reads as blocked, because the deck above is within reach of the machine's sides.
## Coming off that deck you fly over it, so it is a landing and not a wall.
func _clear_landings(grid: Dictionary, y: PackedFloat32Array, state: PackedByteArray) -> void:
	var cols: int = grid.cols
	var back := ceili(BODY / float(grid.step)) + 1
	var landings := PackedInt32Array()
	for cell in range(cols, y.size()):
		if state[cell] != SOLID: continue
		for k in range(1, back + 1):
			var above := cell - k * cols
			if above < 0: break
			if state[above] == JUMP or (state[above] == CLEAR and y[above] - y[cell] > STEP_UP):
				landings.append(cell)
				break
	for cell in landings: state[cell] = CLEAR


## Every reading gets a height, so nothing downstream meets a missing number: the nearest floor in the
## row. Rows with no floor at all are jumps and already have one.
func _fill_heights(grid: Dictionary, y: PackedFloat32Array, state: PackedByteArray) -> void:
	var cols: int = grid.cols
	for row in int(grid.rows):
		for col in cols:
			if state[row * cols + col] != NOTHING: continue
			y[row * cols + col] = _road_height(grid, col, false)
			for away in range(1, cols):
				var left := col - away
				var right := col + away
				if left >= 0 and state[row * cols + left] != NOTHING:
					y[row * cols + col] = y[row * cols + left]
					break
				if right < cols and state[row * cols + right] != NOTHING:
					y[row * cols + col] = y[row * cols + right]
					break


## The way through with the least nothing under it, as a column for each row.
func _easiest_way(grid: Dictionary, y: PackedFloat32Array, state: PackedByteArray) -> PackedInt32Array:
	var cols: int = grid.cols
	var rows: int = grid.rows
	var price := {CLEAR: 0.0, EDGE: 4.0, SOLID: 1000.0, NOTHING: 30.0, JUMP: 1.0}
	var came := PackedInt32Array()
	came.resize(rows * cols)
	var cost := PackedFloat32Array()
	cost.resize(cols)
	for col in cols: cost[col] = 0.02 * absf(col - (cols - 1) * 0.5)
	for row in rows:
		var next := PackedFloat32Array()
		next.resize(cols)
		for col in cols:
			var cell := row * cols + col
			var best := INF
			for from in range(maxi(0, col - 1), mini(cols, col + 2)):
				var total := cost[from] + 0.1 * absi(col - from)
				if row > 0 and state[cell] != JUMP and state[cell - cols + from - col] != JUMP and y[cell] - y[cell - cols + from - col] > STEP_UP + CLIMB * float(grid.step): total += 1000.0
				if total < best:
					best = total
					came[cell] = from
			next[col] = best + float(price[int(state[cell])]) + 0.01 * absf(col - (cols - 1) * 0.5)
		cost = next
	var at := 0
	for col in cols:
		if cost[col] < cost[at]: at = col
	var route := PackedInt32Array()
	route.resize(rows)
	for row in range(rows - 1, -1, -1):
		route[row] = at
		at = came[row * cols + at]
	return route


func _route_state(grid: Dictionary, row: int) -> int:
	return grid.state[row * int(grid.cols) + int(grid.route[row])]


func _route_height(grid: Dictionary, row: int) -> float:
	if row < 0: return _road_height(grid, grid.route[0], true)
	if row >= int(grid.rows): return _road_height(grid, grid.route[-1], false)
	return grid.y[row * int(grid.cols) + int(grid.route[row])]


func _measure_holes(grid: Dictionary) -> void:
	var rows: int = grid.rows
	var row := 0
	while row < rows:
		if _route_state(grid, row) < NOTHING:
			row += 1
			continue
		var first := row
		while row < rows and _route_state(grid, row) >= NOTHING: row += 1
		var s0: float = grid.s0 + maxf(0.0, first - 0.5) * float(grid.step)
		var s1: float = grid.s0 + minf(rows - 1, row - 0.5) * float(grid.step)
		var lip := _route_height(grid, first - 1)
		var slope := (lip - _route_height(grid, first - 3)) / (2.0 * float(grid.step)) if first > 2 else geometry.tangents[geometry.idx(_wrap(grid.s0 - 1.0))].y
		var landing := _route_height(grid, row)
		holes.append({"s0": s0, "s1": s1, "lip_y": lip, "landing_y": landing, "slope": slope,
			"speed": TrackGeometry.jump_speed(s1 - s0, lip - landing, slope)})


# ------------------------------------------------------------------ asking about a place

func _wrap(s: float) -> float:
	return fposmod(s, geometry.length) if geometry.closed else clampf(s, 0.0, geometry.length)


func _stretch_at(s: float) -> Dictionary:
	for grid in stretches:
		var from: float = geometry.delta(grid.s0, s)
		if from >= 0.0 and from <= float(grid.s1) - float(grid.s0): return grid
	# The middle of a stretch longer than half a lap is nearer its start the other way round.
	if geometry.closed:
		var at := _wrap(s)
		for grid in stretches:
			if at >= grid.s0 and at <= grid.s1: return grid
	return {}


func _row(grid: Dictionary, s: float) -> float:
	return clampf((_wrap(s) - float(grid.s0)) / float(grid.step), 0.0, int(grid.rows) - 1.0)


func _col(grid: Dictionary, s: float, sideways: float) -> float:
	var half := maxf(0.1, geometry.widths[geometry.idx(_wrap(s))] * 0.5)
	return clampf((sideways / half + 1.0) * 0.5, 0.0, 1.0) * (int(grid.cols) - 1)


## Height of the floor at a place, or NAN outside open ground.
func height(s: float, sideways: float) -> float:
	var grid := _stretch_at(s)
	if grid.is_empty(): return NAN
	var row := _row(grid, s)
	var col := _col(grid, s, sideways)
	var cols: int = grid.cols
	var a := mini(int(row), int(grid.rows) - 2)
	var b := mini(int(col), cols - 2)
	var y: PackedFloat32Array = grid.y
	var corners := [y[a * cols + b], y[a * cols + b + 1], y[(a + 1) * cols + b], y[(a + 1) * cols + b + 1]]
	# Blend along a slope, but never turn a step into a ramp that is not there.
	if corners.max() - corners.min() > STEP_UP + CLIMB * float(grid.step):
		return y[roundi(row) * cols + roundi(col)]
	return lerpf(lerpf(corners[0], corners[1], col - b), lerpf(corners[2], corners[3], col - b), row - a)


func is_hole(s: float) -> bool:
	var grid := _stretch_at(s)
	return not grid.is_empty() and _route_state(grid, roundi(_row(grid, s))) >= NOTHING


## True only if an entire sampled cross-section has no driveable floor.
## A hole on the cheapest reference lane is not necessarily unavoidable.
func full_width_hole(from: float,to: float) -> bool:
	for grid in stretches:
		var cols: int=grid.cols
		for row in int(grid.rows):
			var station: float=grid.s0+row*float(grid.step)
			var ahead: float=geometry.delta(from,station)
			if ahead<0.0 or ahead>to-from: continue
			var unsupported := true
			for col in cols:
				if int(grid.state[row*cols+col])<NOTHING:
					unsupported=false
					break
			if unsupported: return true
	return false

func crosses_hole(from: float, to: float) -> bool:
	for gap in holes:
		var start: float = from + geometry.delta(from, gap.s0)
		if from < start + gap.s1 - gap.s0 and to >= start: return true
	return false


func state_at(s: float, sideways: float) -> int:
	var grid := _stretch_at(s)
	if grid.is_empty(): return CLEAR
	return grid.state[roundi(_row(grid, s)) * int(grid.cols) + roundi(_col(grid, s, sideways))]


## Why a machine can't drive from one place to another here, or "". Places are distance along the lane
## and metres to the right of its middle. Holes that can be jumped, or have to be, are not in the way.
func blocked(s0: float, a: float, s1: float, b: float) -> String:
	if stretches.is_empty(): return ""
	var steps := maxi(1, ceili(maxf(absf(s1 - s0), absf(b - a))))
	var last := NAN
	for k in steps + 1:
		var t := float(k) / steps
		var s := lerpf(s0, s1, t)
		var grid := _stretch_at(s)
		if grid.is_empty():
			last = NAN
			continue
		var row := roundi(_row(grid, s))
		var cell := row * int(grid.cols) + roundi(_col(grid, s, lerpf(a, b, t)))
		match int(grid.state[cell]):
			JUMP:
				last = NAN
				continue
			NOTHING: return "no floor"
			EDGE: return "edge of floor"
			SOLID: return "something in the way"
		var y: float = grid.y[cell]
		if not is_nan(last) and y - last > STEP_UP + CLIMB * float(grid.step): return "step up"
		last = y
	return ""


## Nearest clear spot across the lane, or the same spot if the row has none.
func nearest_clear(s: float, sideways: float) -> float:
	var grid := _stretch_at(s)
	if grid.is_empty(): return sideways
	var row := roundi(_row(grid, s))
	var cols: int = grid.cols
	var half := geometry.widths[geometry.idx(_wrap(s))] * 0.5
	var best := sideways
	var nearest := INF
	for col in cols:
		if not int(grid.state[row * cols + col]) in [CLEAR, JUMP]: continue
		var spot := (2.0 * col / (cols - 1) - 1.0) * half
		if absf(spot - sideways) < nearest:
			nearest = absf(spot - sideways)
			best = spot
	# Already standing in a clear cell: keep the exact spot instead of snapping to its middle.
	return sideways if nearest <= half / (cols - 1) else best


## Somewhere to put a machine down at or before `s`: {s, sideways, y}. Empty if nothing is clear.
func restart_near(s: float, sideways: float) -> Dictionary:
	for back in range(0, 62, 2):
		var at := _wrap(s - back)
		var grid := _stretch_at(at)
		if grid.is_empty(): return {}
		var spot := nearest_clear(at, sideways)
		if state_at(at, spot) == CLEAR: return {"s": at, "sideways": spot, "y": height(at, spot)}
	return {}


## What Track Lab says about one stretch: {floor, holes, narrowest, narrowest_s, shut_s}. `floor` is
## metres of the stretch with floor; `shut_s` is where nothing gets past, or -1.
func report(index: int) -> Dictionary:
	var grid := stretches[index]
	var cols: int = grid.cols
	var out := {"floor": 0.0, "holes": [], "narrowest": INF, "narrowest_s": grid.s0, "shut_s": -1.0}
	for row in int(grid.rows):
		if _route_state(grid, row) >= NOTHING: continue
		out.floor += float(grid.step)
		var s: float = grid.s0 + row * float(grid.step)
		var across := geometry.widths[geometry.idx(_wrap(s))] / (cols - 1)
		if _route_state(grid, row) == SOLID:
			if out.shut_s < 0.0: out.shut_s = s
			continue
		# How much room there is either side of the easiest way through.
		var left: int = grid.route[row]
		var right := left
		while left > 0 and grid.state[row * cols + left - 1] in [CLEAR, JUMP]: left -= 1
		while right < cols - 1 and grid.state[row * cols + right + 1] in [CLEAR, JUMP]: right += 1
		if (right - left + 1) * across < out.narrowest:
			out.narrowest = (right - left + 1) * across
			out.narrowest_s = s
	out.floor = minf(out.floor, grid.s1 - grid.s0)
	for gap in holes:
		if gap.s0 >= grid.s0 - 0.1 and gap.s1 <= grid.s1 + 0.1: out.holes.append(gap)
	return out
