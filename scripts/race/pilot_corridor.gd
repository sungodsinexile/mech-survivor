extends RefCounted
## Local, ground-route lattice. Each link must clear the *whole* blocker footprint.
## Station coordinates are relative to the plan origin, so the lap seam is harmless.
const STEP := 12.0
const BODY_RADIUS := 1.3
var course: Course
var line: RefCounted
var obstacles: Array[Dictionary] = []
var margin := 1.4
var closed := true

func _init(c: Course, reference: RefCounted) -> void:
	course = c
	line = reference
	if c is AuthoredCourse:
		closed = c.data.closed
		obstacles = c.data.blockers

func point(s: float, offset: float = 0.0) -> Vector3:
	if course is AuthoredCourse and course.data.version == 2:
		return course.surface_at(s, offset)
	# Older Course queries snap to samples; interpolate for the planner only.
	var f := fposmod(s, course.length) / course.length * course.n if closed else clampf(s/course.length,0,1)*(course.n-1)
	var i := mini(int(f), course.n - 1)
	var j := (i + 1) % course.n if closed else mini(i+1,course.n-1)
	return course.pos[i].lerp(course.pos[j], f - i) + course.right[i].lerp(course.right[j], f - i).normalized() * offset

func station(p: Vector3, hint: float) -> float:
	var s := course.nearest_s(p, hint)
	if not (course is AuthoredCourse and course.data.version == 2):
		s += (p - course.center(s)).dot(course.forward(s))
	return s

## Predictor steps are short and remain near the current road segment.
## Avoid a full Course.nearest_s search for every hypothetical physics step.
func project_step(p: Vector3, hint: float) -> float:
	var s := hint
	for i in 3:
		var tangent := course.forward(s)
		s += clampf((p-point(s)).dot(tangent),-25.0,25.0)
		if not closed: s=clampf(s,0.0,course.length)
	return s

func lateral(s: float, p: Vector3) -> float:
	return (p - point(s)).dot(course.lateral_dir(s))

func limit(s: float) -> float:
	return course.road_width(s) * 0.5 - BODY_RADIUS - margin

## Slab intersection of a line segment and an inflated, yaw-aligned box.
## Circular columns use their real radius, boxes their real oriented extent.
func blocker_hit(a: Vector3, b: Vector3, pad: float) -> String:
	for o in obstacles:
		var origin: Vector3 = o.position
		var size: Vector3 = o.size
		var reach := maxf(size.x,size.z)*0.75+pad
		if origin.x < minf(a.x,b.x)-reach or origin.x > maxf(a.x,b.x)+reach or origin.z < minf(a.z,b.z)-reach or origin.z > maxf(a.z,b.z)+reach:
			continue
		# Body is upright, its feet are the path reference.
		if minf(a.y, b.y) > origin.y + size.y or maxf(a.y, b.y) + 4.2 < origin.y:
			continue
		var inverse: Basis = o.basis.inverse()
		var x := inverse * (a - origin)
		var y := inverse * (b - origin)
		var ax := Vector2(x.x, x.z)
		var bx := Vector2(y.x, y.z)
		if int(o.shape) == 1:
			var radius := maxf(size.x, size.z) * 0.5 + pad
			if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, ax, bx).length() <= radius:
				return str(o.name)
		else:
			var half := Vector2(size.x, size.z) * 0.5 + Vector2.ONE * pad
			var d := bx - ax
			var lo := 0.0
			var hi := 1.0
			for k in 2:
				if absf(d[k]) < 0.0001:
					if absf(ax[k]) > half[k]:
						lo = 2.0
				else:
					var p := (-half[k] - ax[k]) / d[k]
					var q := (half[k] - ax[k]) / d[k]
					lo = maxf(lo, minf(p, q))
					hi = minf(hi, maxf(p, q))
			if lo <= hi:
				return str(o.name)
	return ""

func link_clear(s: float, a: float, b: float, step: float) -> bool:
	if absf(b) > limit(s + step) or (absf((a+b)*0.5) > limit(s+step*0.5) and absf(b)>=absf(a)):
		return false
	return obstacles.is_empty() or blocker_hit(point(s,a), point(s+step,b), BODY_RADIUS+margin).is_empty()

## Beam-like dynamic programming: one best predecessor per sampled offset.
## Slope and slope-change costs keep avoidance transitions gradual.
## An incomplete corridor reports its reachable end, never a fake clear lane.
func plan(start: float, initial: float, slope: float, distance: float, bias: float) -> Dictionary:
	var layers: Array = [[{"x": initial, "slope": slope, "cost": 0.0, "parent": -1}]]
	var steps := ceili(distance / STEP)
	if not closed:
		steps = mini(steps, floori((course.length-start)/STEP))
	for i in range(1, steps+1):
		var s := start + i*STEP
		var cap := limit(s)
		if cap < 0.0:
			break
		var preferred := clampf(line.offset_at(s) if line != null and closed else 0.0, -cap, cap)
		preferred = lerpf(preferred, bias*cap, absf(bias)*0.55)
		var candidates: Array[float] = [preferred]
		var initial_lane := clampf(initial,-cap,cap)
		if absf(initial_lane-preferred)>0.3: candidates.append(initial_lane)
		for j in range(-4,5):
			var x := cap * float(j)/4.0
			if absf(x-preferred)>0.3 and absf(x-initial_lane)>0.3: candidates.append(x)
		var next: Array = []
		var prev: Array = layers[-1]
		for x in candidates:
			var best := INF
			var parent := -1
			var best_slope := 0.0
			for j in prev.size():
				var p: Dictionary = prev[j]
				var dx := (x - float(p.x))/STEP
				if absf(dx) > 1.0:
					continue
				var cost := float(p.cost) + 14.0*pow(dx-float(p.slope),2) + 2.5*dx*dx + 0.012*pow(x-preferred,2)
				if cost < best and link_clear(s-STEP,float(p.x),x,STEP):
					best = cost
					parent = j
					best_slope = dx
			if parent >= 0:
				next.append({"x":x,"slope":best_slope,"cost":best,"parent":parent})
		if next.is_empty():
			break
		layers.append(next)
	var last: Array = layers[-1]
	var winner := 0
	for j in last.size():
		if float(last[j].cost) < float(last[winner].cost):
			winner = j
	var offsets := PackedFloat32Array()
	offsets.resize(layers.size())
	for i in range(layers.size()-1,-1,-1):
		offsets[i] = layers[i][winner].x
		winner = layers[i][winner].parent
	var points := PackedVector3Array()
	for i in offsets.size():
		points.append(point(start+i*STEP,offsets[i]))
	return {"start":start,"offsets":offsets,"points":points,"complete":layers.size()==steps+1,"bias":bias}

func path_at(path: Dictionary, s: float) -> Vector3:
	var pts: PackedVector3Array = path.points
	var f := clampf((s-float(path.start))/STEP,0.0,pts.size()-1.0)
	var i := int(f)
	return pts[i].lerp(pts[mini(i+1,pts.size()-1)],f-i)
