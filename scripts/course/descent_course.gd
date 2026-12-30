class_name DescentCourse
extends Course
## "The descent": a point-to-point race from a summit to the sea. One run, no laps, so it
## tests reading the road ahead rather than memory. A standalone experiment, built from
## the list below. It does not use the track builder.
##
## TO CHANGE THE TRACK, edit SECTIONS. The road is drawn from top to bottom, one row at
## a time. Lengths are metres along the ground, angles are degrees.
##   name    for you, and for the test report
##   len     length of the section
##   grade   how steeply it falls (+ = down)
##   turn    total turn over the section (+ = right)
##   wide    road width. It eases from one section to the next
##   open    which side falls away behind a low barrier: "left", "right", "both", "none"
##   rollers [spacing, height]             waves across the whole road
##   moguls  [spacing, height, across]     staggered bumps, `across` metres apart sideways
## A row with "gap" is a hole in the road instead:
##   gap     how far to the far edge
##   drop    how much lower the far edge is
##   kick    angle of the ramp at the lip (0 = level, + = up)
##   ramp    length of road the ramp is blended over

const SECTIONS: Array[Dictionary] = [
	{"name": "Summit", "len": 250, "grade": 0, "wide": 46, "open": "both"},
	{"name": "THE CLIFF", "gap": 44, "drop": 190, "kick": 0, "ramp": 20},
	{"name": "Cliff landing", "len": 760, "grade": 20, "wide": 90, "open": "both"},
	{"name": "Easing out", "len": 260, "grade": 9, "wide": 50, "open": "right"},
	{"name": "High sweeper", "len": 640, "grade": 7, "turn": 80, "wide": 42, "open": "left"},
	{"name": "Rollers", "len": 480, "grade": 8, "wide": 44, "open": "both", "rollers": [80, 3.6]},
	{"name": "Left around the shoulder", "len": 540, "grade": 7, "turn": -95, "wide": 40, "open": "right"},
	{"name": "Run to the first gap", "len": 330, "grade": 6, "wide": 40, "open": "right"},
	{"name": "FIRST GAP", "gap": 70, "drop": 16, "kick": 8, "ramp": 60},
	{"name": "First landing", "len": 520, "grade": 12, "wide": 56, "open": "left"},
	{"name": "Esses, right", "len": 240, "grade": 8, "turn": 45, "wide": 38, "open": "left"},
	{"name": "Esses, left", "len": 300, "grade": 8, "turn": -65, "wide": 38, "open": "right"},
	{"name": "Esses, right again", "len": 260, "grade": 8, "turn": 50, "wide": 38, "open": "left"},
	{"name": "Into the moguls", "len": 160, "grade": 11, "wide": 80, "open": "both"},
	{"name": "Mogul field", "len": 616, "grade": 12, "turn": -20, "wide": 80, "open": "both", "moguls": [44, 1.9, 20]},
	{"name": "Out of the moguls", "len": 340, "grade": 5, "wide": 76, "open": "left"},
	{"name": "The hook", "len": 460, "grade": 4, "turn": 125, "wide": 46, "open": "left"},
	{"name": "Terrace 1", "len": 300, "grade": 5, "wide": 50, "open": "both"},
	{"name": "Ledge 1", "gap": 8, "drop": 10, "kick": 0, "ramp": 20},
	{"name": "Terrace 2", "len": 260, "grade": 7, "wide": 54, "open": "both"},
	{"name": "Ledge 2", "gap": 10, "drop": 16, "kick": 0, "ramp": 20},
	{"name": "Terrace 3", "len": 300, "grade": 9, "wide": 58, "open": "both"},
	{"name": "Ledge 3", "gap": 12, "drop": 24, "kick": 0, "ramp": 20},
	{"name": "Off the terraces", "len": 420, "grade": 12, "wide": 60, "open": "both"},
	{"name": "Blind crest, left", "len": 640, "grade": 7, "turn": -90, "wide": 44, "open": "right", "rollers": [320, 11]},
	{"name": "Run to the ravine", "len": 420, "grade": 5, "wide": 46, "open": "both"},
	{"name": "THE RAVINE", "gap": 120, "drop": 46, "kick": 7, "ramp": 70},
	{"name": "Ravine landing", "len": 560, "grade": 13, "wide": 74, "open": "both"},
	{"name": "Right into the trees", "len": 420, "grade": 7, "turn": 70, "wide": 42, "open": "left"},
	{"name": "Washboard", "len": 400, "grade": 7, "turn": -20, "wide": 44, "open": "left", "rollers": [50, 1.5]},
	{"name": "Long left", "len": 520, "grade": 6, "turn": -85, "wide": 42, "open": "right"},
	{"name": "Run to the sea cliff", "len": 380, "grade": 3, "wide": 48, "open": "both"},
	{"name": "THE SEA CLIFF", "gap": 40, "drop": 95, "kick": 0, "ramp": 20},
	{"name": "Sea cliff landing", "len": 680, "grade": 16, "wide": 84, "open": "both"},
	{"name": "Last right", "len": 440, "grade": 5, "turn": 60, "wide": 46, "open": "left"},
	{"name": "Shore straight", "len": 420, "grade": 1, "wide": 46, "open": "both"},
	{"name": "Run-out", "len": 420, "grade": 0, "wide": 60, "open": "both"},
]

const GRID_S := 34.0            # the start line
const FINISH_FROM_END := 420.0  # the finish line, this far before the road ends
const S_STEP := 2.0
const SEA_Y := 0.0
const SHORE_Y := 9.0            # height of the road at the end
const HIGH_WALL := 12.0
const LOW_WALL := 2.0
const EASE := 40.0              # distance over which slopes blend (m)
const CELL := 24.0              # mountain mesh resolution
const REACH := 300.0            # how far the mountain follows the road before it wanders

var gaps: Array[Dictionary] = []      # {name, s0, s1, drop}
var spans: Array[Dictionary] = []     # {name, s0, s1, data}
var piece := PackedInt32Array()       # which unbroken stretch of road each sample is on; -1 = gap
var open_l := PackedByteArray()
var open_r := PackedByteArray()
var section_of := PackedInt32Array()
var total_drop := 0.0
var _noise := FastNoiseLite.new()


# --- the road --------------------------------------------------------------------
func _sample() -> void:
	_noise.seed = 21
	_noise.frequency = 0.004
	_noise.fractal_octaves = 4
	var grade := PackedFloat32Array()     # wanted slope (rise per metre)
	var turn := PackedFloat32Array()      # radians per sample
	var extra := PackedFloat32Array()     # rollers
	var raw_w := PackedFloat32Array()
	var s := 0.0
	var part := 0
	for k in SECTIONS.size():
		var d := SECTIONS[k]
		var is_gap := d.has("gap")
		var count := roundi(float(d.gap if is_gap else d.len) / S_STEP)
		var s1 := s + count * S_STEP
		if is_gap:
			gaps.append({"name": d.name, "s0": s, "s1": s1, "drop": float(d.drop), "kick": float(d.kick), "ramp": float(d.ramp)})
			part += 1
		else:
			spans.append({"name": d.name, "s0": s, "s1": s1, "data": d})
		for i in count:
			var t := (i + 0.5) / count
			s_of.append(s + i * S_STEP)
			section_of.append(k)
			piece.append(-1 if is_gap else part)
			grade.append(0.0 if is_gap else -tan(deg_to_rad(float(d.grade))))
			# Turns ease in and out, so the steering builds instead of snapping.
			turn.append(0.0 if is_gap else deg_to_rad(float(d.get("turn", 0.0))) * _ease_rate(t) / count)
			raw_w.append(-1.0 if is_gap else float(d.wide))
			var wave := 0.0
			if d.has("rollers"):
				var spacing: float = s1 - s
				spacing /= maxf(1.0, roundf((s1 - s) / float(d.rollers[0])))   # whole waves only
				wave = float(d.rollers[1]) * 0.5 * (1.0 - cos(TAU * i * S_STEP / spacing))
			extra.append(wave)
			var o: String = d.get("open", "both")
			open_l.append(1 if o in ["left", "both"] else 0)
			open_r.append(1 if o in ["right", "both"] else 0)
		s = s1
	n = s_of.size()
	length = (n - 1) * S_STEP
	_fill_gap_widths(raw_w)
	width = _blend(raw_w, 60.0, false)
	grade = _blend(grade, EASE, true)
	_add_kicks(grade)
	_integrate(grade, turn, extra)
	_build_frames()


## Turn rate over a section: ramps up over the first quarter and down over the last.
func _ease_rate(t: float) -> float:
	return clampf(minf(t, 1.0 - t) / 0.25, 0.0, 1.0) / 0.75


func _fill_gap_widths(w: PackedFloat32Array) -> void:
	for i in range(1, n):
		if w[i] < 0.0:
			w[i] = w[i - 1]


## Running average. `within` keeps it from reaching across a gap, so lips stay sharp.
func _blend(v: PackedFloat32Array, reach: float, within: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var r := int(reach * 0.5 / S_STEP)
	for i in n:
		var sum := 0.0
		var count := 0
		for j in range(maxi(0, i - r), mini(n, i + r + 1)):
			if not within or piece[j] == piece[i]:
				sum += v[j]
				count += 1
		out[i] = sum / count
	return out


func _add_kicks(grade: PackedFloat32Array) -> void:
	for g in gaps:
		var last := roundi(g.s0 / S_STEP) - 1
		var m := roundi(g.ramp / S_STEP)
		for q in m:
			var i := last - q
			grade[i] = lerpf(tan(deg_to_rad(g.kick)), grade[i], smoothstep(0.0, 1.0, float(q) / m))


func _integrate(grade: PackedFloat32Array, turn: PackedFloat32Array, extra: PackedFloat32Array) -> void:
	var at := Vector3.ZERO
	var yaw := 0.0
	for i in n:
		if i > 0:
			yaw += turn[i]
			at += Vector3(sin(yaw), 0.0, -cos(yaw)) * S_STEP
			if piece[i] == -1 and piece[i - 1] != -1:
				# Over a hole, the "road" is the far edge's level: that is what counts
				# as ground for the camera, for progress and for having fallen in.
				at.y -= float(_gap_at(s_of[i]).drop)
			elif piece[i] != -1:
				at.y += grade[i] * S_STEP
		pos.append(at + Vector3.UP * extra[i])
	total_drop = -at.y
	var lift := SHORE_Y - at.y
	for i in n:
		pos[i].y += lift


func _gap_at(s: float) -> Dictionary:
	for g in gaps:
		if s >= g.s0 - 0.01 and s < g.s1:
			return g
	return {}


## A gap is a surveyed discontinuity, not convex road curvature. The
## ground-route predictor uses this to avoid braking at the artificial
## vertical drop between the last lip and first gap sample.
func crosses_gap(from: float, to: float) -> bool:
	for g in gaps:
		if from<float(g.s1) and to>=float(g.s0): return true
	return false


func ignores_height() -> bool:
	return true


func _build_frames() -> void:
	tangents.resize(n)
	right.resize(n)
	upv.resize(n)
	top_l.resize(n)
	top_r.resize(n)
	var bank := PackedFloat32Array()
	bank.resize(n)
	for i in n:
		var a := maxi(0, i - 1)
		var b := mini(n - 1, i + 1)
		# Never measure a slope across a lip.
		if piece[a] != piece[i]:
			a = i
		if piece[b] != piece[i]:
			b = i
		tangents[i] = (pos[b] - pos[a]).normalized() if a != b else tangents[maxi(0, i - 1)]
	for i in n:
		var a := tangents[maxi(0, i - 8)]
		var b := tangents[mini(n - 1, i + 8)]
		var curve := Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) / (16.0 * S_STEP)
		bank[i] = clampf(curve * 45.0, -0.2, 0.2)
	bank = _blend(bank, 60.0, false)
	for i in n:
		var r := tangents[i].cross(Vector3.UP).normalized()
		var u := r.cross(tangents[i]).normalized()
		right[i] = r.rotated(tangents[i], bank[i])
		upv[i] = u.rotated(tangents[i], bank[i])
		top_l[i] = LOW_WALL if open_l[i] == 1 else HIGH_WALL
		top_r[i] = LOW_WALL if open_r[i] == 1 else HIGH_WALL


func _features() -> void:
	start_s = GRID_S
	finish_s = length - FINISH_FROM_END
	# Checkpoints are also where you restart from a standstill, so none sits in a landing
	# zone or too close to a gap for the slowest frame to clear it.
	var s := start_s + 200.0
	while s < finish_s - 150.0:
		if _safe_restart(s):
			checkpoints.append(s)
			s += 250.0
		else:
			s += 10.0


func _safe_restart(s: float) -> bool:
	for g in gaps:
		var run_up := 60.0 if g.kick <= 0.0 else 290.0
		if s > g.s0 - run_up and s < g.s1 + 60.0:
			return false
	var i := idx(s)
	return not SECTIONS[section_of[i]].has("moguls")


func in_gap(s: float) -> bool:
	return piece[idx(s)] == -1


## Height of a mogul at sample i, `lat` metres right of centre.
func _bump(i: int, lat: float) -> float:
	var d := SECTIONS[section_of[i]]
	if not d.has("moguls"):
		return 0.0
	var m: Array = d.moguls
	var x := s_of[i] - _span_start(i)
	var span: float = d.len
	var along := PI * x / float(m[0])
	var across := PI * lat / float(m[2])
	var h := pow(sin(along) * cos(across), 2) + pow(cos(along) * sin(across), 2)
	# Rise out of the smooth road and settle back into it.
	return float(m[1]) * h * smoothstep(0.0, 40.0, minf(x, span - x))


func _span_start(i: int) -> float:
	for sp in spans:
		if s_of[i] >= sp.s0 and s_of[i] < sp.s1:
			return sp.s0
	return s_of[i]


func surface(i: int, lat: float) -> Vector3:
	return pos[i] + right[i] * lat + upv[i] * _bump(i, lat)


# --- geometry --------------------------------------------------------------------
func _overpass() -> void:
	pass


func _build_road() -> void:
	var c := 0
	while c < n - 1:
		var last := mini(c + 48, n - 1)
		var bumpy := false
		for i in range(c, last + 1):
			bumpy = bumpy or SECTIONS[section_of[i]].has("moguls")
		_chunk_body([[_road_mesh(c, last, 32 if bumpy else 4), mat_road, true]], "Road%d" % c)
		_edges(c, last)
		c = last


func _road_mesh(from: int, to: int, columns: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tris := PackedInt32Array()
	var row := columns + 1
	for i in range(from, to + 1):
		var half := width[i] * 0.5
		for k in row:
			var lat := lerpf(-half, half, float(k) / columns)
			verts.append(surface(i, lat))
			var normal := upv[i]
			if columns > 4:
				var a := surface(maxi(i - 1, 0), lat)
				var b := surface(mini(i + 1, n - 1), lat)
				normal = (surface(i, lat + 0.5) - surface(i, lat - 0.5)).cross(b - a).normalized()
			norms.append(normal)
	for i in range(from, to):
		if piece[i] == -1 or piece[i] != piece[i + 1]:
			continue
		var a := (i - from) * row
		for k in columns:
			var p := a + k
			tris.append_array([p, p + row, p + row + 1, p, p + row + 1, p + 1])
	if tris.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = tris
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Walls, barriers, the rock under the road, and the lit edge lines.
func _edges(from: int, to: int) -> void:
	var rock := KitMesh.new()
	var steel := KitMesh.new()
	var lines := KitMesh.new()
	for i in range(from, to):
		var j := i + 1
		if piece[i] == -1 or piece[i] != piece[j]:
			continue
		for sd: float in [-1.0, 1.0]:
			var is_open := (open_l[i] if sd < 0.0 else open_r[i]) == 1
			var hi := top_l[i] if sd < 0.0 else top_r[i]
			var hj := top_l[j] if sd < 0.0 else top_r[j]
			var a := _edge(i, sd)
			var b := _edge(j, sd)
			var middle := (pos[i] + pos[j]) * 0.5
			var out := right[i] * sd
			var foot := Vector3.UP * 26.0
			# The road's rocky flank, seen from below and beside.
			rock.quad(a - foot, b - foot, b, a, middle - Vector3.UP * 13.0)
			if is_open:
				# A low barrier you can see over, and be thrown over.
				var thick := out * 0.7
				var up_i := Vector3.UP * hi
				var up_j := Vector3.UP * hj
				steel.quad(a, b, b + up_j, a + up_i, middle + out * 200.0)
				steel.quad(a + thick, b + thick, b + thick + up_j, a + thick + up_i, middle)
				steel.quad(a + up_i, b + up_j, b + thick + up_j, a + thick + up_i, middle)
			else:
				var lean_i := out * (2.0 + _noise.get_noise_1d(s_of[i] * 9.0) * 3.0)
				var lean_j := out * (2.0 + _noise.get_noise_1d(s_of[j] * 9.0) * 3.0)
				rock.quad(a, b, b + Vector3.UP * hj + lean_j, a + Vector3.UP * hi + lean_i, middle + out * 400.0)
			var in_a := _edge(i, sd, 1.4) + upv[i] * 0.07
			var in_b := _edge(j, sd, 1.4) + upv[j] * 0.07
			if not SECTIONS[section_of[i]].has("moguls"):
				lines.quad(in_a, in_b, in_b - right[j] * sd * 0.7, in_a - right[i] * sd * 0.7, middle - upv[i] * 5.0)
		# The face under each lip and landing edge.
		if piece[maxi(i - 1, 0)] == -1:
			_face(rock, i, 1.0)
		if j + 1 < n and piece[j + 1] == -1:
			_face(rock, j, -1.0)
	_chunk_body([[rock.commit(), mat_rock, true], [steel.commit(), mat_steel, true], [lines.commit(), mat_strip, false]], "Edges%d" % from)


func _face(m: KitMesh, i: int, facing: float) -> void:
	var deep := Vector3.UP * 60.0
	m.quad(_edge(i, -1.0), _edge(i, 1.0), _edge(i, 1.0) - deep, _edge(i, -1.0) - deep, pos[i] + tangents[i] * facing * 20.0 - deep * 0.5)


func _build_walls() -> void:
	pass


func _build_extras() -> void:
	_build_mountain()
	_build_signs()
	_build_sea()
	_end_wall()


## Everything you need to read the road at speed. Gaps: three, two, then one lit bar on
## each side, then a lit lip between tall pylons. Corners: arrows on the outside.
## Rollers and moguls: a dark band on every crest, or pale bumps on pale road vanish.
func _build_signs() -> void:
	var lit := KitMesh.new()
	var posts := KitMesh.new()
	var dark := KitMesh.new()
	var band := StandardMaterial3D.new()     # unshaded, so it reads the same in any light
	band.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	band.albedo_color = Color(0.13, 0.16, 0.27)
	for g in gaps:
		var lip := roundi(g.s0 / S_STEP) - 1
		for k in range(1, 4):
			var i := lip - roundi(k * 80.0 / S_STEP)
			if i < 5:
				continue
			for sd: float in [-1.0, 1.0]:
				var foot := _edge(i, sd, -1.5)
				posts.box(foot + Vector3.UP * 5.0, Vector3(0.6, 10.0, 0.6), _facing(i))
				for bar in k:
					lit.box(foot + Vector3.UP * (9.4 - bar * 2.0), Vector3(5.0, 1.1, 0.5), _facing(i))
		for sd: float in [-1.0, 1.0]:
			var foot := _edge(lip, sd, -1.5)
			posts.box(foot + Vector3.UP * 11.0, Vector3(1.4, 22.0, 1.4), _facing(lip))
			lit.box(foot + Vector3.UP * 22.6, Vector3(2.6, 1.6, 2.6), _facing(lip))
		for i in range(lip - 3, lip):
			var h := upv[i] * 0.1
			lit.quad(_edge(i, -1.0, 2.5) + h, _edge(i + 1, -1.0, 2.5) + h, _edge(i + 1, 1.0, 2.5) + h, _edge(i, 1.0, 2.5) + h, pos[i] - upv[i] * 9.0)
	for sp in spans:
		_mark_bumps(dark, sp)
		var turn := float(sp.data.get("turn", 0.0))
		if absf(turn) < 40.0:
			continue
		var side := -signf(turn)     # the outside of the corner
		var s: float = sp.s0 - 30.0
		while s < sp.s1 - 60.0:
			var i := idx(s)
			if piece[i] != -1:
				_arrow(lit, posts, i, side)
			s += 55.0
	_chunk_body([[lit.commit(), mat_strip, false], [posts.commit(), mat_steel, false], [dark.commit(), band, false]], "Signs")
	_arch(finish_s)


func _mark_bumps(dark: KitMesh, sp: Dictionary) -> void:
	var span: float = sp.s1 - sp.s0
	if sp.data.has("rollers"):
		var waves := maxf(1.0, roundf(span / float(sp.data.rollers[0])))
		for k in int(waves):
			var i := idx(sp.s0 + (k + 0.5) * span / waves)
			_patch(dark, i, 0.0, width[i] * 0.5 - 2.5)
	if sp.data.has("moguls"):
		var along: float = sp.data.moguls[0]
		var across: float = sp.data.moguls[2]
		var row := 1
		while row * along * 0.5 < span - 20.0:
			var i := idx(sp.s0 + row * along * 0.5)
			var lat := 0.0 if row % 2 == 1 else across * 0.5
			while lat < width[i] * 0.5 - 4.0:
				_patch(dark, i, lat, 3.5)
				if lat > 0.0:
					_patch(dark, i, -lat, 3.5)
				lat += across
			row += 1


## A band 4 m deep that follows the surface, `reach` metres either side of lat.
func _patch(m: KitMesh, i: int, lat: float, reach: float) -> void:
	var steps := maxi(2, ceili(reach / 3.0))
	var h := upv[i] * 0.1
	for q in steps:
		var a := lat + lerpf(-reach, reach, float(q) / steps)
		var b := lat + lerpf(-reach, reach, float(q + 1) / steps)
		for j in [i - 1, i]:
			m.quad(surface(j, a) + h, surface(j + 1, a) + h, surface(j + 1, b) + h, surface(j, b) + h, pos[j] - upv[j] * 9.0)


func _facing(i: int) -> Basis:
	return Basis.looking_at(Vector3(tangents[i].x, 0.0, tangents[i].z).normalized(), Vector3.UP)


## A chevron: two leaning bars that meet at the point.
func _arrow(lit: KitMesh, posts: KitMesh, i: int, side: float) -> void:
	var wall := top_l[i] if side < 0.0 else top_r[i]
	var at := _edge(i, side, -2.0) + Vector3.UP * (minf(wall, 5.0) + 3.5)
	var flat := Vector3(right[i].x, 0.0, right[i].z).normalized()
	var point := at - flat * side * 2.4        # points into the turn
	for v: float in [-1.0, 1.0]:
		lit.beam(at + flat * side * 0.6 + Vector3.UP * v * 2.6, point, 1.0)
	posts.box(_edge(i, side, -2.6) + Vector3.UP * 3.0, Vector3(0.6, 9.0, 0.6), _facing(i))


func _arch(s: float) -> void:
	var k := KitMesh.new()
	var lit := KitMesh.new()
	var i := idx(s)
	var b := _facing(i)
	for sd: float in [-1.0, 1.0]:
		k.cbox(_edge(i, sd, -2.0) + Vector3.UP * 14.0, Vector3(3.0, 34.0, 3.0), 0.5, b)
	k.cbox(pos[i] + Vector3.UP * 32.0, Vector3(width[i] + 8.0, 3.0, 3.0), 0.5, b)
	lit.box(pos[i] + Vector3.UP * 30.0, Vector3(width[i], 0.6, 3.4), b)
	for row in 2:
		for t in 12:
			if (t + row) % 2 == 0:
				var lat := ((t + 0.5) / 12.0 - 0.5) * (width[i] - 4.0)
				lit.box(pos[i] + right[i] * lat + tangents[i] * row * 2.5 + upv[i] * 0.07, Vector3(width[i] / 12.0, 0.05, 2.5), b)
	_chunk_body([[k.commit(), mat_steel, false], [lit.commit(), mat_strip, false]], "Finish")


func _end_wall() -> void:
	var k := KitMesh.new()
	k.box(pos[n - 1] + Vector3.UP * 6.0, Vector3(width[n - 1] + 6.0, 16.0, 4.0), _facing(n - 1))
	_chunk_body([[k.commit(), mat_steel, true]], "End")


func _build_sea() -> void:
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(16000, 16000)
	sea.mesh = plane
	sea.material_override = Game.standard_mat(Color(0.1, 0.32, 0.38), 0.1, 0.25)
	add_child(sea)
	sea.position = Vector3(pos[n - 1].x, SEA_Y, pos[n - 1].z)


## The mountain: a grid of heights that takes its level from the nearest bit of road,
## rises on a walled side, falls on an open one, and is always clear below the road.
func _build_mountain() -> void:
	var low := Vector2(INF, INF)
	var high := -low
	for p in pos:
		low = low.min(Vector2(p.x, p.z))
		high = high.max(Vector2(p.x, p.z))
	low -= Vector2.ONE * 700.0
	high += Vector2.ONE * 700.0
	var w := int((high.x - low.x) / CELL) + 1
	var h := int((high.y - low.y) / CELL) + 1
	var near := PackedFloat32Array()     # squared distance to the nearest road sample
	var owner_i := PackedInt32Array()
	near.resize(w * h)
	near.fill(INF)
	owner_i.resize(w * h)
	owner_i.fill(-1)
	var r := int(REACH / CELL)
	for i in range(0, n, 4):
		var p := pos[i]
		var cx := roundi((p.x - low.x) / CELL)
		var cz := roundi((p.z - low.y) / CELL)
		for z in range(maxi(0, cz - r), mini(h, cz + r + 1)):
			var dz := low.y + z * CELL - p.z
			for x in range(maxi(0, cx - r), mini(w, cx + r + 1)):
				var dx := low.x + x * CELL - p.x
				var d := dx * dx + dz * dz
				var q := z * w + x
				if d < near[q]:
					near[q] = d
					owner_i[q] = i
	var height := PackedFloat32Array()
	height.resize(w * h)
	var queue := PackedInt32Array()
	for q in w * h:
		var i := owner_i[q]
		if i < 0:
			continue
		queue.append(q)
		var x := low.x + (q % w) * CELL
		var z := low.y + floori(float(q) / w) * CELL
		var offset := Vector3(x - pos[i].x, 0.0, z - pos[i].z)
		var side := offset.dot(right[i])
		var d := sqrt(near[q])
		var past := maxf(0.0, d - width[i] * 0.5 - 14.0)
		var rough := _noise.get_noise_2d(x, z)
		var y := pos[i].y - 13.0 - width[i] * 0.06
		if piece[i] == -1:
			y -= 55.0
		var falls := (open_l[i] if side < 0.0 else open_r[i]) == 1
		if falls:
			y -= minf(past * 0.55, 90.0) + absf(rough) * minf(past, 120.0) * 0.5
		else:
			y += minf(past * 1.3, 24.0) + maxf(0.0, past - 18.0) * 0.45 + rough * minf(past, 160.0) * 0.6
		height[q] = y
	# Beyond the road's reach the land drifts on from its neighbours.
	var head := 0
	while head < queue.size():
		var q := queue[head]
		head += 1
		var x := q % w
		var z := floori(float(q) / w)
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := x + step.x
			var nz := z + step.y
			if nx < 0 or nz < 0 or nx >= w or nz >= h:
				continue
			var k := nz * w + nx
			if owner_i[k] != -1:
				continue
			owner_i[k] = -2
			height[k] = height[q] + _noise.get_noise_2d((low.x + nx * CELL) * 1.7, (low.y + nz * CELL) * 1.7) * 16.0 - 3.0
			queue.append(k)
	_mountain_chunks(low, w, h, height, near)


func _mountain_chunks(low: Vector2, w: int, h: int, height: PackedFloat32Array, near: PackedFloat32Array) -> void:
	const SIZE := 24
	for cz in range(0, h - 1, SIZE):
		for cx in range(0, w - 1, SIZE):
			var x1 := mini(cx + SIZE, w - 1)
			var z1 := mini(cz + SIZE, h - 1)
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var tris := PackedInt32Array()
			var row := x1 - cx + 1
			var solid := false
			for z in range(cz, z1 + 1):
				for x in range(cx, x1 + 1):
					var q := z * w + x
					verts.append(Vector3(low.x + x * CELL, height[q], low.y + z * CELL))
					var l := height[z * w + maxi(x - 1, 0)]
					var rr := height[z * w + mini(x + 1, w - 1)]
					var u := height[maxi(z - 1, 0) * w + x]
					var dn := height[mini(z + 1, h - 1) * w + x]
					norms.append(Vector3(l - rr, CELL * 2.0, u - dn).normalized())
					solid = solid or near[q] < 150.0 * 150.0
			for z in z1 - cz:
				for x in x1 - cx:
					var p := z * row + x
					tris.append_array([p, p + 1, p + row + 1, p, p + row + 1, p + row])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_INDEX] = tris
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			_chunk_body([[mesh, mat_rock, solid]], "Mountain%d_%d" % [cx, cz])


# --- queries: a line, not a loop ---------------------------------------------------
func idx(s: float) -> int:
	return clampi(roundi(s / S_STEP), 0, n - 1)


## Position along the road as seen from above. Height is ignored on purpose: 200 m up in
## the air, you are still over the part of the course you are about to land on.
func nearest_s(p: Vector3, hint_s := -1.0) -> float:
	var from := 0
	var to := n - 1
	if hint_s >= 0.0:
		from = maxi(0, idx(hint_s) - 70)
		to = mini(n - 1, idx(hint_s) + 70)
	var best := from
	var bd := INF
	for q in range(from, to + 1):
		var dx := pos[q].x - p.x
		var dz := pos[q].z - p.z
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d
			best = q
	return s_of[best]


## How far below the road counts as gone.
func kill_y(s: float) -> float:
	return pos[idx(s)].y - 15.0


func delta_s(a: float, b: float) -> float:
	return b - a


## Standing on the mountain beside the road is not racing.
func off_course(p: Vector3, s: float) -> bool:
	var i := idx(s)
	return absf((p - pos[i]).dot(right[i])) > width[i] * 0.5 + 6.0
