extends Node3D
## The jump wing of the piloting laboratory: one lane per jump, side by side, plus a
## recorder that measures every flight. It changes nothing about how a mech drives.
##
## TO ADD OR CHANGE A JUMP, edit JUMPS below. A lane is drawn from the side, like a pen
## moving forward. Each step in a "path" is one of:
##   [length]          go straight on, this many metres
##   [angle, radius]   bend until the road points this many degrees up (+) or down (-)
##
##   name    shown in the menu
##   speed   entry speed in m/s. With full throttle you gain more before the lip.
##   from    height of the starting deck (0 = the floor)
##   path    the run-up. Where it ends is the LIP.
##   next    pieces after the lip, in order:
##             gap     metres of empty air before the piece
##             up      height of its start above the end of the piece before it
##             floor   true = ignore "up" and set the height so the piece ends on the floor
##             path    as above
##             yaw     degrees the piece is turned (+ = left)
##             side    metres it is moved sideways (+ = right)
##             wide    its width
##   wide    width of the run-up
##   land    [first, last] metres past the lip: the green target
##   flies   false = no lip: whether you leave the ground depends on the frame's road hold
##   holds   true = the old floor snap (Experiments > Road contact) never throws you here

const JUMPS: Array[Dictionary] = [
	# Kickers: a ramp that stops, and a flat landing.
	{"name": "Kicker / small", "speed": 35.0, "path": [[25], [8, 100], [18]], "land": [28, 58]},
	{"name": "Kicker / medium", "speed": 60.0, "path": [[45], [10, 120], [18]], "land": [70, 110]},
	{"name": "Kicker / large", "speed": 80.0, "path": [[90], [15, 130], [24]], "land": [135, 190]},
	# Tabletops: the deck fills the gap, so coming up short is safe.
	{"name": "Tabletop / small", "speed": 35.0, "path": [[25], [8, 100], [18]], "land": [26, 58],
		"next": [{"gap": 0, "path": [[26], [-5, 60], [8], [0, 20]], "floor": true}]},
	{"name": "Tabletop / medium", "speed": 60.0, "path": [[45], [10, 120], [18]], "land": [55, 104],
		"next": [{"gap": 0, "path": [[68], [-7, 80], [12], [0, 80]], "floor": true}]},
	{"name": "Tabletop / large", "speed": 80.0, "path": [[90], [15, 130], [24]], "land": [120, 180],
		"next": [{"gap": 0, "path": [[120], [-12, 100], [17], [0, 120]], "floor": true}]},
	{"name": "Tabletop / level lip", "speed": 60.0, "path": [[45], [10, 120], [18]], "land": [55, 104], "holds": true,
		"next": [{"gap": 0, "up": 0.0, "path": [[60], [-7, 80], [30], [0, 80]], "floor": true}]},
	# Gaps: nothing to catch you. Come up short and you hit the far face.
	{"name": "Gap / small", "speed": 35.0, "path": [[25], [8, 100], [18]], "land": [22, 54],
		"next": [{"gap": 20, "path": [[16], [-5, 40], [8], [0, 60]], "floor": true}]},
	{"name": "Gap / medium", "speed": 60.0, "path": [[45], [10, 120], [18]], "land": [46, 98],
		"next": [{"gap": 44, "path": [[24], [-8, 60], [8], [0, 80]], "floor": true}]},
	{"name": "Gap / large", "speed": 80.0, "path": [[90], [15, 130], [24]], "land": [100, 175],
		"next": [{"gap": 95, "path": [[28], [-12, 60], [24], [0, 80]], "floor": true}]},
	# Drops: a level deck that ends.
	{"name": "Drop / 5 m to flat", "speed": 60.0, "from": 5.0, "path": [[70]], "land": [30, 60]},
	{"name": "Drop / 15 m to flat", "speed": 70.0, "from": 15.0, "path": [[90]], "land": [60, 100]},
	{"name": "Drop / 40 m to flat", "speed": 80.0, "from": 40.0, "path": [[100]], "land": [110, 165]},
	{"name": "Drop / 15 m to downhill", "speed": 70.0, "from": 15.0, "path": [[90]], "land": [37, 92],
		"next": [{"gap": 35, "path": [[-10, 10], [52], [0, 60]], "floor": true}]},
	{"name": "Drop / 40 m to downhill", "speed": 80.0, "from": 40.0, "path": [[100]], "land": [74, 150],
		"next": [{"gap": 70, "path": [[-16, 10], [71], [0, 80]], "floor": true}]},
	# Height changes.
	{"name": "Step up / 2 m", "speed": 60.0, "path": [[45], [10, 120], [18]], "land": [25, 75],
		"next": [{"gap": 22, "up": 2.0, "path": [[110], [-8, 80], [36], [0, 80]]}]},
	{"name": "Step up / 5 m", "speed": 80.0, "path": [[90], [15, 130], [24]], "land": [45, 130],
		"next": [{"gap": 40, "up": 5.0, "path": [[150], [-10, 100], [70], [0, 100]]}]},
	{"name": "Big air / 30 m tower", "speed": 80.0, "from": 30.0, "path": [[90], [12, 140], [16]], "land": [110, 205],
		"next": [{"gap": 105, "path": [[-17, 10], [86], [0, 100]], "floor": true}]},
	# Steering in the air.
	{"name": "Hip / landing turns 25 deg left", "speed": 60.0, "path": [[45], [10, 120], [18]], "land": [50, 100],
		"next": [{"gap": 42, "yaw": 25.0, "wide": 34, "path": [[26], [-8, 60], [8], [0, 80]], "floor": true}]},
	{"name": "Offset / landing 14 m right", "speed": 65.0, "path": [[60], [12, 120], [18]], "land": [55, 125], "wide": 16.0,
		"next": [{"gap": 50, "side": 14.0, "wide": 16.0, "path": [[54], [-8, 60], [14], [0, 80]], "floor": true}]},
	# Road shape with no lip. Road hold decides who gets thrown, and by how much.
	{"name": "Bump / 15 cm", "speed": 70.0, "path": [[90], [4, 30], [-4, 30], [0, 30], [200]], "flies": false},
	{"name": "Bump / 45 cm", "speed": 70.0, "path": [[90], [7, 30], [-7, 30], [0, 30], [200]], "flies": false},
	{"name": "Hill / smooth", "speed": 80.0, "path": [[90], [6, 200], [-6, 200], [0, 200], [60]], "flies": false},
	{"name": "Crest / gentle", "speed": 80.0, "path": [[90], [8, 200], [-8, 300], [0, 200], [60]], "flies": false},
	{"name": "Crest / sharp", "speed": 80.0, "path": [[90], [12, 150], [10], [-12, 40], [10], [0, 150], [60]], "flies": false},
	{"name": "Rollers / small", "speed": 60.0, "path": [[60], [6, 40], [-6, 40], [6, 40], [-6, 40], [6, 40], [-6, 40], [6, 40], [-6, 40], [0, 40], [60]], "flies": false},
	{"name": "Rollers / large", "speed": 60.0, "path": [[60], [10, 60], [-10, 60], [10, 60], [-10, 60], [10, 60], [-10, 60], [0, 60], [60]], "flies": false},
]

const FIRST_X := 560.0          # the first lane, clear of the handling lanes
const SPACING := 54.0
const START_Z := 430.0          # every lane starts here and runs toward -Z
const LANE_WIDTH := 26.0
const LIP_STEP := 1.8           # default drop from the lip to the next piece
const MIN_AIR := 0.12           # shorter hops off the ground are not recorded (s)
const ROAD := [Color(0.15, 0.2, 0.25), Color(0.19, 0.25, 0.31)]
const SIDE := Color(0.1, 0.14, 0.19)
const LIP := Color(0.85, 0.32, 0.05)
const TARGET := Color(0.12, 0.5, 0.24)

var lanes: Array[Dictionary] = []   # per jump: lip, start, pieces
var active := -1                    # which jump is being driven, -1 = none
var flights: Array[Dictionary] = []  # this trial's jumps, oldest first
var _signs: Node3D
var _flight := {}
var _was_grounded := true
var _settle := {}
var _air_velocity := Vector3.ZERO


static func names() -> Array:
	return JUMPS.map(func(j): return "Jump: " + j.name)


static func speeds() -> Array:
	return JUMPS.map(func(j): return j.speed)


static func starts() -> Array:
	var out := []
	for i in JUMPS.size():
		out.append(Vector3(FIRST_X + i * SPACING, float(JUMPS[i].get("from", 0.0)) + 0.1, START_Z))
	return out


# --- building --------------------------------------------------------------------
## Turn a path into side-view points (x = metres forward, y = height), starting at 0, 0.
static func trace(path: Array) -> PackedVector2Array:
	var at := Vector2.ZERO
	var angle := 0.0
	var points := PackedVector2Array([at])
	for step: Array in path:
		if step.size() == 1:
			var pieces := maxi(1, ceili(float(step[0]) / 5.0))
			for i in pieces:
				at += Vector2.from_angle(angle) * float(step[0]) / pieces
				points.append(at)
		else:
			var target := deg_to_rad(float(step[0]))
			var length := absf(target - angle) * float(step[1])
			var pieces := maxi(1, ceili(length / 2.0))
			var from := angle
			for i in pieces:
				angle = lerpf(from, target, (i + 0.5) / pieces)   # chord direction
				at += Vector2.from_angle(angle) * length / pieces
				points.append(at)
			angle = target
	return points


func _ready() -> void:
	name = "JumpWing"
	var width := SPACING * (JUMPS.size() + 1)
	_floor(Vector3(500.0 + width * 0.5, -1.0, 0.0), Vector3(width, 2.0, 1000.0))
	for i in JUMPS.size():
		lanes.append(_build_lane(i))


func _build_lane(i: int) -> Dictionary:
	var jump := JUMPS[i]
	var root := Node3D.new()
	root.position = Vector3(FIRST_X + i * SPACING, 0.0, START_Z)
	add_child(root)
	var run := trace([[20]] + jump.path)
	var height := maxf(float(jump.get("from", 0.0)), 0.04)   # just clear of the floor, or they flicker
	var pieces: Array[Dictionary] = []
	pieces.append({"points": run, "xf": Transform3D(Basis.IDENTITY, Vector3(0, height, 20.0)), "start": -20.0, "wide": float(jump.get("wide", LANE_WIDTH))})
	var lip := run[-1].x - 20.0
	var end := Vector2(lip, height + run[-1].y)
	for next: Dictionary in jump.get("next", []):
		var points := trace(next.path)
		var start := end.x + float(next.gap)
		var y := end.y + float(next.get("up", -LIP_STEP))
		if next.get("floor", false):
			y = 0.04 - points[-1].y
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(next.get("yaw", 0.0)))), Vector3(float(next.get("side", 0.0)), y, -start))
		pieces.append({"points": points, "xf": xf, "start": start, "wide": float(next.get("wide", LANE_WIDTH))})
		end = Vector2(start + points[-1].x, y + points[-1].y)
	for piece in pieces:
		_solid(root, piece)
	var first: Dictionary = pieces[0]
	if jump.get("flies", true):
		_paint(root, first, lip - 1.5, lip, LIP)
	if jump.has("land"):
		_paint_target(root, pieces, lip + float(jump.land[0]), lip + float(jump.land[1]))
	_label(root, jump.name, Vector3(-float(first.wide) * 0.5 - 4.0, height + 5.0, -45.0), 220)
	return {"root": root, "lip": lip, "lip_y": height + run[-1].y, "pieces": pieces}


## A road piece: driving surface, sides and ends, down to the floor. Drawn and collided
## with the same triangles, so what you see is what you hit.
func _solid(root: Node3D, piece: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var p: PackedVector2Array = piece.points
	var half := float(piece.wide) * 0.5
	var base: float = -piece.xf.origin.y - 0.5
	for i in p.size() - 1:
		var al := Vector3(-half, p[i].y, -p[i].x)
		var ar := Vector3(half, p[i].y, -p[i].x)
		var bl := Vector3(-half, p[i + 1].y, -p[i + 1].x)
		var br := Vector3(half, p[i + 1].y, -p[i + 1].x)
		_quad(st, al, bl, br, ar, ROAD[int(p[i].x / 10.0) % 2])
		_quad(st, Vector3(al.x, base, al.z), Vector3(bl.x, base, bl.z), bl, al, SIDE)
		_quad(st, ar, br, Vector3(br.x, base, br.z), Vector3(ar.x, base, ar.z), SIDE)
	for i: int in [0, p.size() - 1]:
		var l := Vector3(-half, p[i].y, -p[i].x)
		var r := Vector3(half, p[i].y, -p[i].x)
		var lb := Vector3(l.x, base, l.z)
		var rb := Vector3(r.x, base, r.z)
		if i == 0:
			_quad(st, lb, l, r, rb, SIDE)
		else:
			_quad(st, rb, r, l, lb, SIDE)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _material()
	node.transform = piece.xf
	root.add_child(node)
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	var collision := CollisionShape3D.new()
	collision.shape = node.mesh.create_trimesh_shape()
	body.add_child(collision)
	node.add_child(body)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_color(color)
		st.add_vertex(v)


## Paint a stretch of one piece, from and to in metres along the lane.
func _paint(root: Node3D, piece: Dictionary, from: float, to: float, color: Color) -> void:
	var p: PackedVector2Array = piece.points
	var a := maxf(from - float(piece.start), 0.0)
	var b := minf(to - float(piece.start), p[-1].x)
	if b - a < 0.2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := float(piece.wide) * 0.5 - 1.0
	var steps := maxi(1, ceili((b - a) / 2.0))
	for i in steps:
		var x0 := lerpf(a, b, float(i) / steps)
		var x1 := lerpf(a, b, float(i + 1) / steps)
		var y0 := height_on(p, x0) + 0.06
		var y1 := height_on(p, x1) + 0.06
		_quad(st, Vector3(-half, y0, -x0), Vector3(-half, y1, -x1), Vector3(half, y1, -x1), Vector3(half, y0, -x0), color)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _material()
	node.transform = piece.xf
	root.add_child(node)


## The green target: on the landing piece where there is one, on the floor where not.
func _paint_target(root: Node3D, pieces: Array[Dictionary], from: float, to: float) -> void:
	var covered := from
	for i in range(1, pieces.size()):
		_paint(root, pieces[i], from, to, TARGET)
		covered = maxf(covered, float(pieces[i].start) + pieces[i].points[-1].x)
	if covered < to:
		var ground := {"points": PackedVector2Array([Vector2.ZERO, Vector2(to - covered, 0)]), "xf": Transform3D(Basis.IDENTITY, Vector3(0, 0, -covered)), "start": covered, "wide": LANE_WIDTH}
		_paint(root, ground, covered, to, TARGET)


static func height_on(p: PackedVector2Array, x: float) -> float:
	for i in p.size() - 1:
		if x <= p[i + 1].x:
			return lerpf(p[i].y, p[i + 1].y, clampf(inverse_lerp(p[i].x, p[i + 1].x, x), 0.0, 1.0))
	return p[-1].y


func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return mat


func _floor(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	body.position = pos
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.25, 0.29)
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)


func _label(parent: Node3D, text: String, pos: Vector3, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.012
	label.outline_size = 24
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.position = pos
	parent.add_child(label)


## Distance boards beside the lane being driven, every 20 m past the lip.
func _show_distances() -> void:
	if is_instance_valid(_signs):
		_signs.queue_free()
	_signs = null
	if active < 0 or not JUMPS[active].get("flies", true):
		return
	_signs = Node3D.new()
	lanes[active].root.add_child(_signs)
	var lip: float = lanes[active].lip
	for d in range(20, 281, 20):
		if lip + d > START_Z + 480.0:
			break
		_label(_signs, "%d m" % d, Vector3(-LANE_WIDTH * 0.5 - 5.0, 3.0, -lip - d), 260)


# --- measuring -------------------------------------------------------------------
## Called at every reset. `jump` is an index into JUMPS, or -1 outside this wing.
func begin(jump: int) -> void:
	if jump != active:
		active = jump
		_show_distances()
	flights.clear()
	_flight = {}
	_settle = {}
	_was_grounded = true


## Metres past the lip, along the lane.
func past_lip(at: Vector3) -> float:
	return START_Z - at.z - float(lanes[active].lip)


## Read-only: call once per physics tick while a jump trial is running.
func measure(m: RacerMech, dt: float) -> void:
	if active < 0:
		return
	if not _settle.is_empty():
		# One tick after touchdown the landing penalty has been applied.
		_finish(m)
	if m.grounded:
		if not _flight.is_empty():
			_touchdown(m)
		_flight = {}
	else:
		if _was_grounded or _flight.is_empty():
			var flat := Vector2(m.velocity.x, m.velocity.z).length()
			_flight = {"from": m.global_position, "speed": flat, "angle": rad_to_deg(atan2(m.velocity.y, flat)), "air": 0.0, "peak": 0.0, "crashes": m.crashes, "hopped": m.hopped, "jets": 0.0}
		_flight.air += dt
		_flight.peak = maxf(_flight.peak, m.global_position.y - _flight.from.y)
		_flight.jets += dt if m.jetting else 0.0
		_air_velocity = m.velocity
	_was_grounded = m.grounded


func _touchdown(m: RacerMech) -> void:
	if _flight.air < MIN_AIR:
		return
	_settle = _flight.duplicate()
	_settle.to = m.global_position
	_settle.arrive = Vector2(_air_velocity.x, _air_velocity.z).length()
	_settle.impact = m._land_vy


func _finish(m: RacerMech) -> void:
	var f := _settle
	_settle = {}
	var travel: Vector3 = f.to - f.from
	var d := past_lip(f.to)
	var verdict := ""
	if JUMPS[active].has("land"):
		var land: Array = JUMPS[active].land
		verdict = "ON TARGET" if d >= land[0] and d <= land[1] else ("SHORT by %.0f m" % (land[0] - d) if d < land[0] else "LONG by %.0f m" % (d - land[1]))
	if m.crashes > f.crashes:
		verdict = "CRASHED, " + verdict
	flights.append({"takeoff_speed": f.speed, "takeoff_angle": f.angle, "air_time": f.air, "distance": Vector2(travel.x, travel.z).length(), "peak": f.peak,
		"past_lip": d, "impact": f.impact, "speed_change": Vector2(m.velocity.x, m.velocity.z).length() - f.arrive, "hopped": f.hopped, "jet_time": f.jets, "result": verdict})


func summary() -> String:
	if active < 0:
		return ""
	if flights.is_empty():
		return "Flight: none yet"
	var f: Dictionary = flights[-1]
	var total := 0.0
	for flight in flights:
		total += flight.air_time
	return "Flight %d: %s | %.2f s in the air so far\nTakeoff %.0f m/s at %+.0f deg%s | %.2f s | %.0f m | peak +%.1f m\nTouchdown %.1f m/s into the road | speed %+.0f m/s" % [
		flights.size(), f.result if f.result != "" else "landed", total, f.takeoff_speed, f.takeoff_angle, " (hop)" if f.hopped else "", f.air_time, f.distance, f.peak, f.impact, f.speed_change]
