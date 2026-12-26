extends RefCounted
## Geometry-only line planner for unobstructed circuits. Minimize sampled squared
## turn angle per metre within the road width, with a tiny length tie-breaker.
## Coordinates stay inside the road; this is a reference path, never a movement.
var course: Course
# Shared immutable broad phase, initialized by the first corridor.
var blocker_index: RefCounted
# Shared route-relative coarse obstacle queries, keyed by station bin and margin.
var hazard_cache := {}
# One ordinary expensive replan per physics tick per race. Urgent recovery
# and initial plans may bypass the budget; never hold a missing/expired plan.
var _plan_frame := -1
var _plan_claims := 0

func claim_plan(urgent: bool) -> bool:
	var frame := Engine.get_physics_frames()
	if frame!=_plan_frame:
		_plan_frame=frame
		_plan_claims=0
	if _plan_claims>0 and not urgent: return false
	_plan_claims+=1
	return true

var closed := true
var count: int
var step: float
var centers := PackedVector3Array()
var sides := PackedVector3Array()
var limits := PackedFloat32Array()
var offsets := PackedFloat32Array()
var points := PackedVector3Array()
var curvature := PackedFloat32Array()
var ds := PackedFloat32Array()

func _init(c: Course) -> void:
	course = c
	closed = c.finish_s < 0.0 and (not c is AuthoredCourse or c.data.closed)
	count = maxi(32, int(ceil(c.length / 12.0))) + (0 if closed else 1)
	step = c.length / (count if closed else count-1)
	for i in count:
		var k := float(i) * (c.n if closed else c.n-1) / (count if closed else count-1)
		var j := int(k)
		var f := k - j
		var next := (j + 1) % c.n if closed else mini(j+1,c.n-1)
		centers.append(c.pos[j].lerp(c.pos[next], f))
		sides.append(c.right[j].lerp(c.right[next], f).normalized())
		limits.append(maxf(0.0, lerpf(c.width[j], c.width[next], f) * 0.5 - 4.0))
		offsets.append(0.0)
		points.append(centers[i])
	# Seed an outside-entry / inside-apex / outside-exit line from signed
	# curvature contrast. A broad filter identifies the whole corner while
	# a narrow filter picks out its apex. Then refine the seed locally.
	var raw := PackedFloat32Array()
	for i in count:
		var a := _flat(centers[i] - centers[_index(i-1)])
		var b := _flat(centers[_index(i+1)] - centers[i])
		raw.append(a.signed_angle_to(b, Vector3.UP) / step)
	var seed := PackedFloat32Array()
	for i in count:
		var near := 0.0
		var broad := 0.0
		for j in range(-2, 3):
			near += raw[_index(i+j)] / 5.0
		for j in range(-9, 10):
			broad += raw[_index(i+j)] / 19.0
		seed.append(clampf(-(near - broad) * 1500.0, -limits[i] * 0.85, limits[i] * 0.85))
	for iteration in 4:
		var smoothed := seed.duplicate()
		for i in count:
			smoothed[i] = (seed[_index(i-1)] + 2.0 * seed[i] + seed[_index(i+1)]) * 0.25
		seed = smoothed
	for i in count:
		_set_offset(i, _safe(i,seed[i]))
	# Coordinate descent alternates direction to avoid a directional bias.
	for pass_i in 72:
		var delta := 2.0 if pass_i < 32 else (0.8 if pass_i < 56 else 0.25)
		for k in count:
			var i := k if pass_i % 2 == 0 else count - k - 1
			var orig := offsets[i]
			var best := orig
			var best_cost := _local_cost(i)
			for sign_i in [-1.0, 1.0]:
				var candidate := _safe(i,clampf(orig + delta * sign_i, -limits[i], limits[i]))
				_set_offset(i, candidate)
				var cost := _local_cost(i)
				if cost < best_cost:
					best_cost = cost
					best = candidate
			_set_offset(i, best)
	for i in count:
		var a := _flat(points[i] - points[_index(i-1)])
		var b := _flat(points[_index(i+1)] - points[i])
		curvature.append(a.signed_angle_to(b, Vector3.UP) / maxf(1.0, (a.length() + b.length()) * 0.5))
		ds.append(maxf(1.0, points[i].distance_to(points[_index(i+1)])))

func _safe(i: int,x: float) -> float:
	if not closed and (i==0 or i==count-1): return 0.0
	if course is AuthoredCourse:
		return (course as AuthoredCourse).data.safe_offset(i*step,x)
	return x

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _set_offset(i: int, x: float) -> void:
	offsets[i] = x
	points[i] = centers[i] + sides[i] * x

func _local_cost(i: int) -> float:
	var cost := 0.0
	for k in range(i - 1, i + 2):
		var a := _flat(points[_index(k)] - points[_index(k-1)])
		var b := _flat(points[_index(k+1)] - points[_index(k)])
		var ang := a.angle_to(b)
		cost += ang * ang / maxf(1.0, (a.length() + b.length()) * 0.5)
	# Tiny length and center preferences break ties on very straight sections.
	return cost + 0.000015 * (points[i].distance_to(points[_index(i-1)]) + points[i].distance_to(points[_index(i+1)])) + 0.0000001 * offsets[i] * offsets[i]

func _index(i: int) -> int:
	return posmod(i,count) if closed else clampi(i,0,count-1)

func _fraction(s: float) -> float:
	return fposmod(s,course.length)/step if closed else clampf(s/step,0.0,count-1.0)

func sample_index(s: float) -> int:
	return _index(int(floor(_fraction(s))))

func offset_at(s: float) -> float:
	var j := _fraction(s)
	var i := _index(int(j))
	return lerpf(offsets[i], offsets[_index(i+1)], j-i)

func point_at(s: float) -> Vector3:
	var j := _fraction(s)
	var i := _index(int(j))
	return points[i].lerp(points[_index(i+1)], j-i)

func curvature_at(s: float) -> float:
	var j := _fraction(s)
	var i := _index(int(j))
	return lerpf(curvature[i], curvature[_index(i+1)], j-i)
