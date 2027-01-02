class_name Course
extends Node3D
## P1 test course: "the proving ground". A figure-eight trench, built in code from a
## closed spline, so every number is in one place and the bot, the tests and the
## timing all share it. One lap, about 6 km:
##   START straight (low, NE) -> long left SWEEPER -> SLALOM (rock columns across a wide
##   straight) -> left turn -> CLIMB -> the OVERPASS (a narrow bridge with rails, over
##   the start straight) -> DESCENT -> the CHASM (a kicker, then a 95 m gap: jets, or
##   carry speed) -> right HAIRPIN -> the SPLIT (a mesa: jet up its ramp for the clean
##   high line, or take either rocky channel) -> right-hand loop back to the start.
## Trench walls are 110 m: higher than any frame's full tank can lift it, so the walls
## are the edges of the world. No invisible walls; the only "out" is the chasm.
## The bridge is an enclosed TUBE: from the road under it you can't jet up onto it.

const SCALE := 0.75
## Control points (x, y, z), scaled by SCALE in x and z (heights stay in metres).
const PTS := [
	[0, 0, 0], [260, 0, -260], [520, 0, -520], [700, 0, -760], [720, 0, -1050], [560, 0, -1300],
	[250, 0, -1400], [-100, 0, -1360], [-420, 0, -1180], [-560, 0, -900], [-500, 6, -620],
	[-330, 18, -380], [-160, 24, -180], [0, 26, 0], [170, 24, 170], [330, 14, 330], [480, 2, 480],
	[600, 0, 650], [680, 0, 900], [640, 0, 1120], [500, 0, 1230], [360, 0, 1150], [330, 0, 950],
	[200, 0, 820], [-50, 0, 760], [-350, 0, 760], [-560, 0, 700], [-690, 0, 560], [-640, 0, 390],
	[-470, 0, 330], [-220, 0, 220], [-100, 0, 100],
]
## Road width by control segment (segment i runs from point i to i+1). Default 36.
const WIDTHS := {0: 40, 1: 40, 5: 52, 6: 52, 7: 52, 11: 30, 12: 30, 13: 30, 14: 30, 18: 44, 19: 44, 20: 44, 23: 124, 24: 124}
const STEP := 4.0
const WALL_H := 110.0
const DEPTH := 30.0
const CHASM_DEPTH := 120.0
const GAP_LEN := 95.0
const KICK_LEN := 45.0
const KICK_H := 4.0
const MESA_W := 40.0
const MESA_H := 18.0
## The ramp ends RAMP_GAP short of the mesa, RAMP_H up: the top is 9 m above the lip,
## so you need the jets (or a hop off the lip) to make it. Fall short: you hit the face.
const RAMP_LEN := 36.0
const RAMP_H := 9.0
const RAMP_W := 24.0
const RAMP_GAP := 50.0
const SLALOM_EVERY := 75.0
const TUBE_H := 10.0
const CHECK_EVERY := 250.0

# Samples, every STEP metres along the centreline.
var pos := PackedVector3Array()
var tangents := PackedVector3Array()
var right := PackedVector3Array()     # banked
var upv := PackedVector3Array()
var width := PackedFloat32Array()
var s_of := PackedFloat32Array()
var top_l := PackedFloat32Array()     # wall height above the road, each side
var top_r := PackedFloat32Array()
var rail_l := PackedByteArray()       # 1 = a bridge rail here (over the lower trench)
var rail_r := PackedByteArray()
var length := 0.0
var n := 0
var seg_s := PackedFloat32Array()     # s at each control point

# Features (s ranges along the lap).
var start_s := 0.0
var finish_s := -1.0                  # 0 or more = point to point: one run that ends here
var gap0 := 0.0
var gap1 := 0.0
var mesa0 := 0.0
var mesa1 := 0.0
var slalom: Array = []                # [{s, lateral, r}]
var checkpoints := PackedFloat32Array()
var grind_rails: Array[GrindRail] = []
var movers: Array[Mover] = []
# Last applied mover clock, including pause and reset semantics.
var movement_time := 0.0
var bridge_s := 0.0                   # the overpass (upper crossing)
var under_s := 0.0                    # the start straight under it

var mat_road: Material
var mat_rock: Material
var mat_steel: Material
var mat_strip: Material
var mat_paint: Material


func _ready() -> void:
	mat_road = load("res://materials/sand.tres")
	mat_rock = load("res://materials/rock.tres")
	mat_steel = load("res://materials/kit_steel.tres")
	mat_strip = load("res://materials/kit_strip.tres")
	mat_paint = load("res://materials/kit_paint.tres")
	var t0 := Time.get_ticks_msec()
	_sample()
	_features()
	_overpass()
	_build_road()
	_build_walls()
	_build_extras()
	_build_start_gate()
	print("[course] %.0f m, %d samples, built in %d ms" % [length, n, Time.get_ticks_msec() - t0])


## Discover authored rails once, after the runtime scene is fully assembled.
## All course types use the same registry; no per-frame scene searches.
func register_grind_rails() -> void:
	grind_rails.clear()
	_collect_grind_rails(grind_rail_root())


func grind_rail_root() -> Node3D:
	return self


## Everything that moves runs on the race clock, so it is the same in every race and stops on pause.
func register_movers() -> void:
	movers = Mover.all_under(grind_rail_root())
	for mover in movers: mover.driven = true
	move_things(0.0)


func move_things(race_time: float) -> void:
	movement_time = race_time
	for mover in movers:
		if is_instance_valid(mover): mover.set_time(race_time)


func _collect_grind_rails(node: Node) -> void:
	if node is GrindRail:
		var rail := node as GrindRail
		if rail.usable():
			grind_rails.append(rail)
		else:
			push_warning("Ignoring invalid GrindRail: " + str(grind_rail_root().get_path_to(rail)))
	for child in node.get_children():
		_collect_grind_rails(child)


func _build_extras() -> void:
	_build_mesa()
	_build_slalom()
	_build_bridge_props()


# --- the spline ------------------------------------------------------------------
func _cp(i: int) -> Vector3:
	var p: Array = PTS[posmod(i, PTS.size())]
	return Vector3(p[0] * SCALE, p[1], p[2] * SCALE)


static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	# Centripetal Catmull-Rom (no loops or cusps).
	var t1 := pow(p0.distance_to(p1), 0.5)
	var t2 := t1 + pow(p1.distance_to(p2), 0.5)
	var t3 := t2 + pow(p2.distance_to(p3), 0.5)
	t1 = maxf(t1, 0.001)
	t2 = maxf(t2, t1 + 0.001)
	t3 = maxf(t3, t2 + 0.001)
	var tt := t1 + (t2 - t1) * t
	var a1 := p0 * (t1 - tt) / t1 + p1 * tt / t1
	var a2 := p1 * (t2 - tt) / (t2 - t1) + p2 * (tt - t1) / (t2 - t1)
	var a3 := p2 * (t3 - tt) / (t3 - t2) + p3 * (tt - t2) / (t3 - t2)
	var b1 := a1 * (t2 - tt) / t2 + a2 * tt / t2
	var b2 := a2 * (t3 - tt) / (t3 - t1) + a3 * (tt - t1) / (t3 - t1)
	return b1 * (t2 - tt) / (t2 - t1) + b2 * (tt - t1) / (t2 - t1)


func _sample() -> void:
	# Dense pass, then resample evenly by arc length.
	var dense := PackedVector3Array()
	var dense_seg := PackedInt32Array()
	var m := PTS.size()
	for i in m:
		for k in 60:
			dense.append(_cr(_cp(i - 1), _cp(i), _cp(i + 1), _cp(i + 2), k / 60.0))
			dense_seg.append(i)
	var acc := PackedFloat32Array([0.0])
	for i in range(1, dense.size() + 1):
		acc.append(acc[i - 1] + dense[i - 1].distance_to(dense[i % dense.size()]))
	length = acc[acc.size() - 1]
	n = int(length / STEP)
	seg_s.resize(m + 1)
	for i in m:
		seg_s[i] = acc[i * 60]
	seg_s[m] = length
	var j := 0
	var w_raw := PackedFloat32Array()
	for i in n:
		var s := i * length / n
		while j < dense.size() - 1 and acc[j + 1] < s:
			j += 1
		var k := (s - acc[j]) / maxf(acc[j + 1] - acc[j], 0.001)
		pos.append(dense[j].lerp(dense[(j + 1) % dense.size()], k))
		s_of.append(s)
		w_raw.append(float(WIDTHS.get(dense_seg[j], 36)))
	# Smooth width changes over ~120 m.
	width.resize(n)
	for i in n:
		var acc_w := 0.0
		for d in range(-15, 16):
			acc_w += w_raw[posmod(i + d, n)]
		width[i] = acc_w / 31.0
	_build_frames()


func _build_frames() -> void:
	# Frames, with banking into turns (up to ~9 degrees).
	var bank := PackedFloat32Array()
	bank.resize(n)
	tangents.resize(n)
	for i in n:
		tangents[i] = (pos[(i + 1) % n] - pos[posmod(i - 1, n)]).normalized()
	for i in n:
		var a := tangents[posmod(i - 6, n)]
		var b := tangents[(i + 6) % n]
		var ha := Vector2(a.x, a.z)
		var hb := Vector2(b.x, b.z)
		var curv := ha.angle_to(hb) / (12.0 * STEP)   # rad per metre, signed
		bank[i] = clampf(curv * 700.0, -0.16, 0.16)
	right.resize(n)
	upv.resize(n)
	for i in n:
		var b := 0.0
		for d in range(-8, 9):
			b += bank[posmod(i + d, n)]
		b /= 17.0
		var r := tangents[i].cross(Vector3.UP).normalized()
		var u := r.cross(tangents[i]).normalized()
		# Positive curvature = a right turn (x toward z): the right edge dips, the left rises.
		r = r.rotated(tangents[i], b)
		u = u.rotated(tangents[i], b)
		right[i] = r
		upv[i] = u
	top_l.resize(n)
	top_r.resize(n)
	rail_l.resize(n)
	rail_r.resize(n)
	for i in n:
		top_l[i] = WALL_H
		top_r[i] = WALL_H


func idx(s: float) -> int:
	return posmod(int(round(fposmod(s, length) / length * n)), n)


func s_at_cp(i: int) -> float:
	return seg_s[i]


# --- features --------------------------------------------------------------------
func _features() -> void:
	start_s = lerpf(seg_s[0], seg_s[1], 0.35)
	var g := lerpf(seg_s[16], seg_s[17], 0.3)
	gap0 = g
	gap1 = g + GAP_LEN
	mesa0 = seg_s[23] + 70.0
	mesa1 = seg_s[25] - 40.0
	bridge_s = seg_s[13]
	under_s = seg_s[0]
	# The kicker before the chasm: the road rises KICK_H over KICK_LEN.
	for i in n:
		var sample_s := s_of[i]
		if sample_s > gap0 - KICK_LEN and sample_s <= gap0:
			var k := (sample_s - (gap0 - KICK_LEN)) / KICK_LEN
			pos[i] += Vector3.UP * KICK_H * k * k
	# Slalom: rock columns alternating sides across the wide top straight.
	var side := 1.0
	var s := seg_s[5] + 70.0
	while s < seg_s[8] - 50.0:
		# Columns just off centre: no straight line through, but a tight weave works.
		slalom.append({"s": s, "lateral": side * 7.0, "r": 5.5})
		side = -side
		s += SLALOM_EVERY
	var c := start_s + CHECK_EVERY
	while c < start_s + length - 60.0:
		checkpoints.append(fposmod(c, length))
		c += CHECK_EVERY


func in_gap(s: float) -> bool:
	s = fposmod(s, length)
	return s > gap0 and s < gap1


## The overpass: where the high pass (the bridge) crosses the low start straight. The
## low trench's walls stop under the bridge deck; over the low trench the bridge is an
## enclosed tube (walls + roof), so nobody jets from one road onto the other.
func _overpass() -> void:
	var near: Array[int] = []
	for i in n:
		if Vector2(pos[i].x, pos[i].z).length() < 160.0:
			near.append(i)
	for i in near:
		for sd: float in [-1.0, 1.0]:
			var edge := pos[i] + right[i] * sd * width[i] * 0.5
			for j in near:
				if absf(pos[j].y - pos[i].y) < 10.0:
					continue
				var dj := Vector2(edge.x - pos[j].x, edge.z - pos[j].z)
				# distance from this edge to the other road's centre line (approx. by its samples)
				var lat := absf(dj.dot(Vector2(right[j].x, right[j].z).normalized()))
				var along := absf(dj.dot(Vector2(tangents[j].x, tangents[j].z).normalized()))
				if along > STEP * 0.6:
					continue
				if lat < width[j] * 0.5 + 6.0:
					if pos[i].y < pos[j].y:
						var h := pos[j].y - 3.0 - pos[i].y - 0.3
						if sd < 0.0:
							top_l[i] = minf(top_l[i], h)
						else:
							top_r[i] = minf(top_r[i], h)
					else:
						if sd < 0.0:
							rail_l[i] = 1
							top_l[i] = TUBE_H
						else:
							rail_r[i] = 1
							top_r[i] = TUBE_H


# --- geometry --------------------------------------------------------------------
func _edge(i: int, sd: float, inset := 0.0) -> Vector3:
	return pos[i] + right[i] * sd * (width[i] * 0.5 - inset)


func _chunk_body(meshes: Array, name_: String) -> void:
	var body := StaticBody3D.new()
	body.name = name_
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	for mm in meshes:
		var mesh: ArrayMesh = mm[0]
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mm[1]
		body.add_child(mi)
		if mm[2]:
			var cs := CollisionShape3D.new()
			cs.shape = mesh.create_trimesh_shape()
			body.add_child(cs)


func _build_road() -> void:
	var chunk := 50
	var c := 0
	while c < n:
		var road := KitMesh.new()
		var strip := KitMesh.new()
		var under := KitMesh.new()
		for i in range(c, mini(c + chunk, n)):
			var j := (i + 1) % n
			if in_gap(s_of[i]) or in_gap(s_of[j] if j != 0 else length):
				continue
			var below := pos[i] - upv[i] * 10.0
			road.quad(_edge(i, -1), _edge(j, -1), _edge(j, 1), _edge(i, 1), below)
			# Underside (seen from the low trench under the bridge) and the slab's thickness.
			var t := upv[i] * 2.5
			var tj := upv[j] * 2.5
			under.quad(_edge(i, -1) - t, _edge(j, -1) - tj, _edge(j, 1) - tj, _edge(i, 1) - t, pos[i] + upv[i] * 10.0)
			# Edge light strips: the leading lines.
			for sd: float in [-1.0, 1.0]:
				var a0 := _edge(i, sd, 2.0) + upv[i] * 0.06
				var a1 := _edge(i, sd, 2.7) + upv[i] * 0.06
				var b0 := _edge(j, sd, 2.0) + upv[j] * 0.06
				var b1 := _edge(j, sd, 2.7) + upv[j] * 0.06
				strip.quad(a0, b0, b1, a1, pos[i] - upv[i] * 5.0)
			# The chasm's lips: faces down into the dark, so a short jump hits them.
			var jn := (j + 1) % n
			if in_gap(s_of[jn]) and not in_gap(s_of[j]):
				_lip(road, j, 1.0)    # near lip: faces into the chasm
			if not in_gap(s_of[i]) and i > 0 and in_gap(s_of[i - 1]):
				_lip(road, i, -1.0)   # far lip: faces you as you jump at it
		_chunk_body([[road.commit(), mat_road, true], [strip.commit(), mat_strip, false], [under.commit(), mat_steel, true]], "Road%d" % c)
		c += chunk


func _lip(m: KitMesh, i: int, facing: float) -> void:
	var d := upv[i] * CHASM_DEPTH
	var away := pos[i] - tangents[i] * facing * 20.0
	m.quad(_edge(i, -1), _edge(i, 1), _edge(i, 1) - d, _edge(i, -1) - d, away)


func _build_walls() -> void:
	var chunk := 50
	var c := 0
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	noise.seed = 7
	while c < n:
		var rock := KitMesh.new()
		var steel := KitMesh.new()
		var marks := KitMesh.new()
		for i in range(c, mini(c + chunk, n)):
			var j := (i + 1) % n
			for sd: float in [-1.0, 1.0]:
				var ti := top_l[i] if sd < 0.0 else top_r[i]
				var tj := top_l[j] if sd < 0.0 else top_r[j]
				var railed := (rail_l[i] if sd < 0.0 else rail_r[i]) == 1 or (rail_l[j] if sd < 0.0 else rail_r[j]) == 1
				var deep_i := CHASM_DEPTH if in_gap(s_of[i]) else DEPTH
				var deep_j := CHASM_DEPTH if in_gap(s_of[j]) else DEPTH
				if railed:
					deep_i = 2.5
					deep_j = 2.5
				var e_i := _edge(i, sd)
				var e_j := _edge(j, sd)
				var out_i := Vector3(right[i].x, 0, right[i].z).normalized() * sd
				var out_j := Vector3(right[j].x, 0, right[j].z).normalized() * sd
				var inside := (pos[i] + pos[j]) * 0.5
				if railed:
					steel.quad(e_i - Vector3.UP * deep_i, e_j - Vector3.UP * deep_j, e_j + Vector3.UP * tj, e_i + Vector3.UP * ti, inside - out_i * 100.0)
					steel.quad(e_i - Vector3.UP * deep_i, e_j - Vector3.UP * deep_j, e_j + Vector3.UP * tj, e_i + Vector3.UP * ti, inside + out_i * 100.0)
					if sd > 0.0 and (rail_l[i] == 1 or rail_l[j] == 1):
						# The tube's roof, and light bars streaming overhead.
						var li := _edge(i, -1) + Vector3.UP * TUBE_H
						var lj := _edge(j, -1) + Vector3.UP * TUBE_H
						var ri := e_i + Vector3.UP * TUBE_H
						var rj := e_j + Vector3.UP * TUBE_H
						steel.quad(li, lj, rj, ri, inside + Vector3.UP * 100.0)
						steel.quad(li, lj, rj, ri, inside - Vector3.UP * 100.0)
						if i % 2 == 0:
							marks.box((li + ri) * 0.5 - Vector3.UP * 0.2, Vector3(width[i] * 0.8, 0.12, 0.9), Basis.looking_at(tangents[i], Vector3.UP))
					continue
				# Rock face: leans back as it rises, with a ragged top.
				var lean_i := out_i * (ti * 0.06 + noise.get_noise_1d(s_of[i] * sd) * 5.0)
				var lean_j := out_j * (tj * 0.06 + noise.get_noise_1d(s_of[j] * sd) * 5.0)
				var mid_i := e_i + Vector3.UP * minf(ti, 6.0) + out_i * 0.6
				var mid_j := e_j + Vector3.UP * minf(tj, 6.0) + out_j * 0.6
				var behind := inside + out_i * 400.0
				rock.quad(e_i - Vector3.UP * deep_i, e_j - Vector3.UP * deep_j, mid_j, mid_i, behind)
				if ti > 6.0 or tj > 6.0:
					rock.quad(mid_i, mid_j, e_j + Vector3.UP * tj + lean_j, e_i + Vector3.UP * ti + lean_i, behind)
				# Distance plates every 100 m: they stream past at speed.
				if int(s_of[i] / 100.0) != int(s_of[j] / 100.0) and ti > 6.0:
					var p := e_i + Vector3.UP * 3.0 - out_i * 0.7
					marks.box(p, Vector3(0.3, 1.6, 2.4), Basis.looking_at(out_i, Vector3.UP))
		_chunk_body([[rock.commit(), mat_rock, true], [steel.commit(), mat_steel, true], [marks.commit(), mat_strip, false]], "Walls%d" % c)
		c += chunk


func _build_mesa() -> void:
	var m := KitMesh.new()
	var top := KitMesh.new()
	var lights := KitMesh.new()
	var i0 := idx(mesa0)
	var i1 := idx(mesa1)
	var hw := MESA_W * 0.5
	var i := i0
	while i != i1:
		var j := (i + 1) % n
		var up_i := Vector3.UP * MESA_H
		var up_j := Vector3.UP * MESA_H
		var li := pos[i] - right[i] * hw
		var ri := pos[i] + right[i] * hw
		var lj := pos[j] - right[j] * hw
		var rj := pos[j] + right[j] * hw
		var core := (pos[i] + pos[j]) * 0.5 + Vector3.UP * MESA_H * 0.5
		top.quad(li + up_i, lj + up_j, rj + up_j, ri + up_i, core)
		m.quad(li, lj, lj + up_j, li + up_i, core)
		m.quad(ri, rj, rj + up_j, ri + up_i, core)
		for sd: float in [-1.0, 1.0]:
			var a := pos[i] + right[i] * sd * (hw - 1.5) + up_i + Vector3.UP * 0.06
			var b := pos[j] + right[j] * sd * (hw - 1.5) + up_j + Vector3.UP * 0.06
			lights.quad(a, b, b + right[j] * sd * 0.7, a + right[i] * sd * 0.7, core)
		i = j
	# Front and back faces.
	for k in [[i0, -1.0], [i1, 1.0]]:
		var q: int = k[0]
		var li := pos[q] - right[q] * hw
		var ri := pos[q] + right[q] * hw
		m.quad(li, ri, ri + Vector3.UP * MESA_H, li + Vector3.UP * MESA_H, pos[q] + tangents[q] * float(k[1]) * -20.0 + Vector3.UP * MESA_H * 0.5)
	# The ramp: a wedge, ending RAMP_GAP before the front face.
	var r1 := idx(mesa0 - RAMP_GAP)
	var r0 := idx(mesa0 - RAMP_GAP - RAMP_LEN)
	var hr := RAMP_W * 0.5
	var a_l := pos[r0] - right[r0] * hr
	var a_r := pos[r0] + right[r0] * hr
	var b_l := pos[r1] - right[r1] * hr + Vector3.UP * RAMP_H
	var b_r := pos[r1] + right[r1] * hr + Vector3.UP * RAMP_H
	var b_l0 := pos[r1] - right[r1] * hr
	var b_r0 := pos[r1] + right[r1] * hr
	var rc := (pos[r0] + pos[r1]) * 0.5 + Vector3.UP * 2.0
	m.quad(a_l, a_r, b_r, b_l, rc - Vector3.UP * 40.0)
	m.tri(a_l, b_l0, b_l, rc)
	m.tri(a_r, b_r0, b_r, rc)
	m.quad(b_l0, b_r0, b_r, b_l, rc)
	lights.quad(a_l + right[r0] * 1.0 + Vector3.UP * 0.06, b_l + right[r1] * 1.0 + Vector3.UP * 0.06, b_r - right[r1] * 1.0 + Vector3.UP * 0.06, a_r - right[r0] * 1.0 + Vector3.UP * 0.06, rc - Vector3.UP * 40.0)
	# Chicane boulders in each channel.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var rocks := KitMesh.new()
	var shapes: Array = []
	for sd: float in [-1.0, 1.0]:
		var k := 0
		var s := mesa0 + 60.0
		while s < mesa1 - 40.0:
			var q := idx(s)
			var ch_in := hw + 2.0
			var ch_out := width[q] * 0.5 - 2.0
			var lat := lerpf(ch_in + 9.0, ch_out - 9.0, 0.0 if k % 2 == 0 else 1.0)
			var c := pos[q] + right[q] * sd * lat
			var r := rng.randf_range(6.0, 8.0)
			rocks.blob(c + Vector3.UP * r * 0.5, r, rng, Vector3(1.0, 0.8, 1.2))
			shapes.append([c + Vector3.UP * r * 0.4, r * 0.95])
			k += 1
			s += 95.0
	_chunk_body([[m.commit(), mat_rock, true], [top.commit(), mat_road, true], [lights.commit(), mat_strip, false]], "Mesa")
	var rb := StaticBody3D.new()
	rb.name = "ChannelRocks"
	rb.collision_layer = Game.LAYER_WORLD
	add_child(rb)
	var rmi := MeshInstance3D.new()
	rmi.mesh = rocks.commit()
	rmi.material_override = load("res://materials/rock_dark.tres")
	rb.add_child(rmi)
	for sh in shapes:
		var cs := CollisionShape3D.new()
		var sp := SphereShape3D.new()
		sp.radius = sh[1]
		cs.shape = sp
		cs.position = sh[0]
		rb.add_child(cs)


func _build_slalom() -> void:
	var rocks := KitMesh.new()
	var caps := KitMesh.new()
	var body := StaticBody3D.new()
	body.name = "Slalom"
	body.collision_layer = Game.LAYER_WORLD
	add_child(body)
	for p in slalom:
		var q := idx(p["s"])
		var c: Vector3 = pos[q] + right[q] * float(p["lateral"])
		var r: float = p["r"]
		rocks.prism(KitMesh.ring(c - Vector3.UP * 2.0, r * 1.2, 8, 0.2), KitMesh.ring(c + Vector3.UP * 26.0, r * 0.8, 8, 0.5))
		rocks.prism(KitMesh.ring(c + Vector3.UP * 26.0, r * 1.5, 8, 0.1), KitMesh.ring(c + Vector3.UP * 32.0, r * 1.4, 8, 0.3), false, true)
		caps.prism(KitMesh.ring(c + Vector3.UP * 0.05, r * 1.35, 8, 0.2), KitMesh.ring(c + Vector3.UP * 0.6, r * 1.3, 8, 0.2))
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = r * 1.1
		cyl.height = 34.0
		cs.shape = cyl
		cs.position = c + Vector3.UP * 15.0
		body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = rocks.commit()
	mi.material_override = load("res://materials/rock_dark.tres")
	body.add_child(mi)
	var mc := MeshInstance3D.new()
	mc.mesh = caps.commit()
	mc.material_override = mat_paint
	body.add_child(mc)


func _build_bridge_props() -> void:
	# Piers either side of the low trench, under the bridge (outside its road).
	var k := KitMesh.new()
	var lit := KitMesh.new()
	var b := idx(bridge_s)
	var u := idx(under_s)
	for sd: float in [-1.0, 1.0]:
		var p := pos[u] + right[u] * sd * (width[u] * 0.5 + 0.5)
		k.cbox(Vector3(p.x, pos[u].y + 11.0, p.z), Vector3(3.0, 22.0, 10.0), 0.6, Basis.looking_at(tangents[b], Vector3.UP))
	for d in range(-7, 8):
		var q := posmod(b + d, n)
		var a := pos[q] - upv[q] * 2.6
		lit.box(a, Vector3(width[q] * 0.6, 0.15, 0.8), Basis.looking_at(tangents[q], Vector3.UP))
	_chunk_body([[k.commit(), mat_steel, true], [lit.commit(), mat_strip, false]], "Piers")


func _build_start_gate() -> void:
	var k := KitMesh.new()
	var lit := KitMesh.new()
	var i := idx(start_s)
	var bas := Basis.looking_at(tangents[i], Vector3.UP)
	for sd: float in [-1.0, 1.0]:
		var p := pos[i] + right[i] * sd * (width[i] * 0.5 - 1.0)
		k.cbox(p + Vector3.UP * 14.0, Vector3(3.0, 28.0, 3.0), 0.5, bas)
	k.cbox(pos[i] + Vector3.UP * 29.0, Vector3(width[i] + 2.0, 3.0, 3.0), 0.5, bas)
	lit.box(pos[i] + Vector3.UP * 27.4, Vector3(width[i] - 4.0, 0.4, 3.2), bas)
	# The line on the road.
	for t in 10:
		var lat := (t - 4.5) / 4.5 * (width[i] * 0.5 - 3.0)
		if t % 2 == 0:
			lit.box(pos[i] + right[i] * lat + upv[i] * 0.07, Vector3(width[i] / 10.0, 0.05, 2.0), bas)
	_chunk_body([[k.commit(), mat_steel, true], [lit.commit(), mat_strip, false]], "StartGate")


# --- queries ---------------------------------------------------------------------
## Nearest centreline sample to `p`, searching near `hint_s` first (so the bridge and
## the road under it never get mixed up). Returns s.
func nearest_s(p: Vector3, hint_s := -1.0) -> float:
	var best := -1
	var bd := INF
	if hint_s >= 0.0:
		var h := idx(hint_s)
		for d in range(-60, 61):
			var q := posmod(h + d, n)
			var dd := pos[q].distance_squared_to(p)
			if dd < bd:
				bd = dd
				best = q
		if bd < 60.0 * 60.0:
			return s_of[best]
	for q in n:
		var dd := pos[q].distance_squared_to(p)
		if dd < bd:
			bd = dd
			best = q
	return s_of[best]


func center(s: float) -> Vector3:
	return pos[idx(s)]


func forward(s: float) -> Vector3:
	return tangents[idx(s)]


func lateral_dir(s: float) -> Vector3:
	return right[idx(s)]


func road_width(s: float) -> float:
	return width[idx(s)]


## Where to put you back: on the centreline, facing down the course.
func respawn_xform(s: float) -> Transform3D:
	var i := idx(s)
	return Transform3D(Basis.looking_at(tangents[i], upv[i]), pos[i] + upv[i] * 1.0)


## Below this you've fallen (into the chasm).
func kill_y(s: float) -> float:
	return pos[idx(s)].y - 15.0


## Does the road between two distances touch a hole that has to be jumped?
func crosses_gap(_from: float, _to: float) -> bool:
	return false


## Is progress measured from above, ignoring height? True where machines fly far over the road.
func ignores_height() -> bool:
	return false


## Grounded somewhere that is not the course? Closed courses are walled in.
func off_course(_p: Vector3, _s: float) -> bool:
	return false


## Signed distance along the lap from a to b (shortest way round).
func delta_s(a: float, b: float) -> float:
	var d := fposmod(b - a, length)
	return d - length if d > length * 0.5 else d


## The mesa ramp's lip (s) and the mesa top's height above the road.
func ramp_lip_s() -> float:
	return mesa0 - RAMP_GAP
