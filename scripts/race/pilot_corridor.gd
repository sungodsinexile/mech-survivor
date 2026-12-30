extends RefCounted
## Local, ground-route lattice. Each link must clear the *whole* blocker footprint.
## Station coordinates are relative to the plan origin, so the lap seam is harmless.
const STEP := 12.0
const BODY_RADIUS := 1.3
const BlockerIndex := preload("res://scripts/race/pilot_blocker_index.gd")
var _index: BlockerIndex
const PilotEnvironment := preload("res://scripts/race/pilot_environment.gd")
var environment: PilotEnvironment
var direct_plans := 0
var lattice_plans := 0
var blocker_queries := 0
var blocker_tests := 0
var course: Course
var line: RefCounted
var obstacles: Array[Dictionary] = []
var margin := 1.4
var closed := true
const PREVIEW_STEP := 24.0
var preview_hint := {}

func _init(c: Course, reference_line: RefCounted) -> void:
	course = c
	closed = c.finish_s < 0.0
	line = reference_line
	if c is AuthoredCourse:
		closed = c.data.closed
		obstacles = c.data.blockers.filter(func(b): return not b.has("mover"))
	environment = line.environment if line!=null else PilotEnvironment.new(c)
	_index = environment.static_index(obstacles)

func point(s: float, offset: float = 0.0) -> Vector3:
	if course is FreeformCourse:
		var open_fraction := clampf(s/course.length,0,1)*(course.n-1)
		var open_start := int(open_fraction)
		var open_end := mini(open_start+1,course.n-1)
		var p := course.pos[open_start].lerp(course.pos[open_end],open_fraction-open_start)+course.right[open_start].lerp(course.right[open_end],open_fraction-open_start).normalized()*offset
		var hit: Dictionary=course.surface_sample(p)
		return hit.get("position",p)
	if course is AuthoredCourse and course.data.version == 2:
		return course.surface_at(s, offset)
	# Older Course queries snap to samples; interpolate for the planner only.
	var f := fposmod(s, course.length) / course.length * course.n if closed else clampf(s/course.length,0,1)*(course.n-1)
	var i := mini(int(f), course.n - 1)
	var j := (i + 1) % course.n if closed else mini(i+1,course.n-1)
	return course.pos[i].lerp(course.pos[j], f - i) + course.right[i].lerp(course.right[j], f - i).normalized() * offset

func station(p: Vector3, hint: float) -> float:
	var s := course.nearest_s(p, hint)
	if not course is FreeformCourse and not (course is AuthoredCourse and course.data.version == 2):
		s += _station_correction(s,p-course.center(s))
	return s if closed else clampf(s,0.0,course.length)

## Predictor steps are short and remain near the current road segment.
## Avoid a full Course.nearest_s search for every hypothetical physics step.
func project_step(p: Vector3, hint: float) -> float:
	var s := hint
	for i in 3:
		var tangent := course.forward(s)
		s += clampf(_station_correction(s,p-point(s)), -25.0,25.0) if not closed or course.ignores_height() else clampf((p-point(s)).dot(tangent),-25.0,25.0)
		if not closed: s=clampf(s,0.0,course.length)
	return s

# RacerMech updates progress_s after every movement, including resets. The
# next input tick can reuse this exact V2 projection; stock tracks still need
# the fractional correction from the nearest sample.
func racer_station(m: RacerMech) -> float:
	var s := m.progress_s
	if not course is FreeformCourse and not (course is AuthoredCourse and course.data.version == 2):
		s += _station_correction(s,m.global_position-course.center(s))
	return s if closed else clampf(s,0.0,course.length)

# Descent stations are horizontal metres, including while hundreds of metres
# above the road. Never turn vertical separation into fictitious progress.
func _station_correction(s: float, displacement: Vector3) -> float:
	var tangent := course.forward(s)
	if course.ignores_height():
		tangent.y=0.0
		# Track Lab distances follow the slope; the descent's are level.
		var per_metre := tangent.length() if course is AuthoredCourse or course is FreeformCourse else 1.0
		displacement.y=0.0
		return displacement.dot(tangent.normalized())/maxf(per_metre,0.05)
	return displacement.dot(tangent)

func lateral(s: float, p: Vector3) -> float:
	var offset := p-point(s)
	var axis := course.lateral_dir(s)
	if course.ignores_height():
		offset.y=0.0
		axis.y=0.0
		axis=axis.normalized()
	return offset.dot(axis)

func limit(s: float) -> float:
	return course.road_width(s) * 0.5 - BODY_RADIUS - margin

## Slab intersection of a line segment and an inflated, yaw-aligned box.
## Circular columns use their real radius, boxes their real oriented extent.
func blocker_candidates(a: Vector3,b: Vector3,pad: float) -> Array[Dictionary]:
	if obstacles.is_empty(): return []
	# Probes may replace the blocker array; live compiled courses are immutable.
	if _index == null or not _index.matches(obstacles):
		_index = BlockerIndex.new(obstacles)
	blocker_queries += 1
	return _index.query(a,b,pad*1.414214)

func blocker_hit(a: Vector3, b: Vector3, pad: float) -> String:
	if course is FreeformCourse: return course.link_blocked(a,b,pad)
	return _hit_candidates(a,b,pad,blocker_candidates(a,b,pad))

func _hit_candidates(a: Vector3,b: Vector3,pad: float,candidates: Array[Dictionary]) -> String:
	var broad_pad := pad*1.414214
	var lo_x := minf(a.x,b.x)-broad_pad
	var hi_x := maxf(a.x,b.x)+broad_pad
	var lo_z := minf(a.z,b.z)-broad_pad
	var hi_z := maxf(a.z,b.z)+broad_pad
	for o in candidates:
		blocker_tests += 1
		var origin: Vector3 = o.position
		var size: Vector3 = o.size
		var reach: float = o.reach
		if origin.x < lo_x-reach or origin.x > hi_x+reach or origin.z < lo_z-reach or origin.z > hi_z+reach:
			continue
		# Body is upright, its feet are the path reference.
		if minf(a.y, b.y) > origin.y + size.y or maxf(a.y, b.y) + 4.2 < origin.y:
			continue
		var inverse: Basis = o.inverse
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

## On open ground: does the floor that was built there carry a machine from one spot to the other?
func floor_blocks(s0: float,a: float,s1: float,b: float) -> String:
	if not course is AuthoredCourse or course.ground==null: return ""
	return course.ground.blocked(s0,a,s1,b)

func link_clear(s: float, a: float, b: float, step: float) -> bool:
	if not floor_blocks(s,a,s+step,b).is_empty(): return false
	if absf(b) > limit(s + step) or (absf((a+b)*0.5) > limit(s+step*0.5) and absf(b)>=absf(a)):
		return false
	return (not course is FreeformCourse and obstacles.is_empty()) or blocker_hit(point(s,a), point(s+step,b), BODY_RADIUS+margin).is_empty()

## Cheap smooth candidate. Each segment is still checked against the very same
## footprint and edge tests; a failed direct path falls back to the lattice.
## A coarse, shared preview of static hazards on the reference line. This only
## suggests a lane; the ordinary lattice and sweeps still decide what is legal.
func preview_bin(s: float) -> Dictionary:
	var preview_s := fposmod(s,course.length) if closed else clampf(s,0.0,course.length)
	var bin := floori(preview_s/PREVIEW_STEP)
	var key := Vector2i(bin,roundi(margin*20.0))
	if environment.hazard_cache.has(key): return environment.hazard_cache[key]
	var at := float(bin)*PREVIEW_STEP
	var end := at+PREVIEW_STEP if closed else minf(at+PREVIEW_STEP,course.length)
	var pad := BODY_RADIUS+margin
	var a := clampf(line.offset_at(at),-maxf(0.0,limit(at)),maxf(0.0,limit(at)))
	var b := clampf(line.offset_at(end),-maxf(0.0,limit(end)),maxf(0.0,limit(end)))
	var name := blocker_hit(point(at,a),point(end,b),pad)
	if name.is_empty(): name=blocker_hit(point(at),point(end),pad)
	var result := _hazard(name,at+PREVIEW_STEP*0.5) if not name.is_empty() else {}
	environment.hazard_cache[key] = result
	return result


# Evaluate the entire footprint (including approach and exit), not just the
# bin in which the first intersection was found. Static geometry only.
func _hazard(name: String, fallback_station: float) -> Dictionary:
	var hazard_s := fallback_station
	var span := PREVIEW_STEP
	for o in obstacles:
		if str(o.name)==name:
			hazard_s=float(o.get("s",fallback_station))
			span=maxf(PREVIEW_STEP,float(o.get("r",(o.size as Vector3).length()*0.5))+BODY_RADIUS+margin+12.0)
			break
	var cache_key := "%s:%d:%d" % [name,roundi(hazard_s),roundi(margin*20.0)]
	if environment.hazard_cache.has(cache_key): return environment.hazard_cache[cache_key]
	var cap := INF
	for offset in [-span,-span*0.5,0.0,span*0.5,span]:
		cap=minf(cap,limit(hazard_s+offset))
	var options: Array[float]=[]
	if cap>0.0:
		for fraction in [-0.92,-0.70,-0.45,-0.20,0.0,0.20,0.45,0.70,0.92]:
			var lane := cap*float(fraction)
			var clear := true
			var steps := maxi(1,ceili(2.0*span/STEP))
			for i in steps:
				var a := hazard_s-span+2.0*span*float(i)/steps
				var b := hazard_s-span+2.0*span*float(i+1)/steps
				if not link_clear(a,lane,lane,b-a):
					clear=false
					break
			if clear: options.append(lane)
	var result := {"station":hazard_s,"name":name,"lanes":options,"span":span}
	environment.hazard_cache[cache_key]=result
	return result


func preview(s: float, initial: float, distance: float) -> Dictionary:
	if obstacles.is_empty(): return {}
	for i in range(0,ceili(minf(distance,course.length*0.45)/PREVIEW_STEP)+1):
		var at := s+float(i)*PREVIEW_STEP
		if not closed and at>course.length: break
		var hazard := preview_bin(at)
		# A landing or off-apex approach can miss the center/reference line.
		# Check the actual incoming lane only within ordinary sight range.
		if hazard.is_empty() and i*PREVIEW_STEP<=190.0:
			var end := at+PREVIEW_STEP if closed else minf(at+PREVIEW_STEP,course.length)
			var a := clampf(initial,-maxf(0.0,limit(at)),maxf(0.0,limit(at)))
			var b := clampf(initial,-maxf(0.0,limit(end)),maxf(0.0,limit(end)))
			var name := blocker_hit(point(at,a),point(end,b),BODY_RADIUS+margin)
			if not name.is_empty(): hazard=_hazard(name,at+PREVIEW_STEP*0.5)
		if hazard.is_empty() or hazard.lanes.is_empty(): continue
		if course.delta_s(s,float(hazard.station)) < -float(hazard.span): continue
		var lane := 0.0
		var best := INF
		for x in hazard.lanes:
			var cost := absf(float(x)-initial)+0.35*absf(float(x)-line.offset_at(float(hazard.station)))
			if cost<best:
				best=cost
				lane=float(x)
		var result := hazard.duplicate()
		result["lane"]=lane
		result["distance"]=distance
		return result
	return {}


# Keep an approach through the whole hazard. A new observation must not erase
# the lane merely because the blocker is now behind the current sampling bin.
func committed_preview(s: float, fresh: Dictionary, previous: Dictionary) -> Dictionary:
	if previous.is_empty(): return fresh
	var ahead := course.delta_s(s,float(previous.station))
	if ahead < -float(previous.get("span",24.0))-12.0: return fresh
	if ahead>maxf(650.0,float(previous.distance)+100.0): return fresh
	if not fresh.is_empty() and fresh.name==previous.name:
		for x in fresh.lanes:
			if absf(float(x)-float(previous.lane))<0.5:
				fresh.lane=previous.lane
				fresh.distance=maxf(float(previous.distance),float(fresh.distance))
				return fresh
		return fresh # the old approach is no longer geometrically viable
	if not fresh.is_empty() and course.delta_s(s,float(fresh.station))<ahead-24.0:
		return fresh # a newly identified nearer blocker takes priority
	return previous


func _preferred(s: float, cap: float, bias: float) -> float:
	var preferred := clampf(line.offset_at(s) if line != null else 0.0,-cap,cap)
	preferred=lerpf(preferred,bias*cap,absf(bias)*0.55)
	if course is AuthoredCourse and course.ground!=null: preferred=clampf(course.ground.nearest_clear(s,preferred),-cap,cap)
	if not preview_hint.is_empty():
		var ahead := course.delta_s(s,float(preview_hint.station))
		var span := float(preview_hint.get("span",24.0))
		var reach := maxf(span+72.0,float(preview_hint.distance))
		var weight := (1.0-smoothstep(span+48.0,reach,ahead)) if ahead>=0.0 else (1.0-smoothstep(span,span+45.0,-ahead))
		preferred=lerpf(preferred,clampf(float(preview_hint.lane),-cap,cap),weight)
	return preferred


# Short walking-speed escape waypoints. A lateral/backward leg is permitted,
# but no teleport, reverse progress credit, or movement through a footprint.
func escape_waypoint(s: float, initial: float, desired: float, position: Vector3) -> Dictionary:
	var best := {}
	var best_score := -INF
	for ds in [0.0,6.0,-6.0,12.0,-12.0]:
		var at := s+float(ds)
		if not closed and (at<0.0 or at>course.length): continue
		if course.in_gap(at): continue
		var cap := maxf(0.0,limit(at))
		for dx in [-10.0,-5.0,0.0,5.0,10.0]:
			var lat := clampf(initial+float(dx),-cap,cap)
			var target := point(at,lat)
			if course.in_gap((s+at)*0.5) or absf((initial+lat)*0.5)>maxf(0.0,limit((s+at)*0.5)): continue
			if target.distance_to(position)<3.5: continue
			if not blocker_hit(position,target,BODY_RADIUS+0.25).is_empty(): continue
			if not floor_blocks(at,lat,at,lat).is_empty(): continue
			var score := (absf(initial-desired)-absf(lat-desired))*2.5+float(ds)*0.25-target.distance_to(position)*0.07
			if score>best_score:
				best_score=score
				best={"station":at,"lane":lat,"point":target}
	return best


func direct_plan(start: float, initial: float, slope: float, distance: float, bias: float, hold_lane := false, require_gentle := false, forced_offset := INF) -> Dictionary:
	var steps := ceili(distance / STEP)
	if not closed:
		steps = mini(steps, maxi(0,ceili((course.length-start)/STEP)))
	var offsets := PackedFloat32Array([initial])
	var points := PackedVector3Array([point(start,initial)])
	for i in range(1,steps+1):
		var s := start+i*STEP
		var cap := limit(s)
		if cap<0.0: return {}
		var preferred := clampf(forced_offset,-cap,cap) if is_finite(forced_offset) else _preferred(s,cap,bias)
		var transition := 96.0
		if not preview_hint.is_empty():
			transition=clampf(course.delta_s(start,float(preview_hint.station))-float(preview_hint.get("span",24.0)),24.0,96.0)
		var blend := smoothstep(0.0,transition,float(i)*STEP)
		var residual := slope * minf(float(i)*STEP,24.0) * (1.0-blend)
		var x := clampf(initial if hold_lane else lerpf(initial,preferred,blend)+residual,-cap,cap)
		var prev := offsets[-1]
		if absf(x-prev)>STEP:
			return {}
		offsets.append(x)
		points.append(point(s,x))
	if require_gentle and not gentle_path(points): return {}
	for i in range(1,offsets.size()):
		var s := start+(i-1)*STEP
		if not link_clear(s,offsets[i-1],offsets[i],STEP): return {}
	return {"start":start,"offsets":offsets,"points":points,"complete":true,"bias":bias,"direct":true}

## Preserve the lattice for tight geometry; the direct path is a routine
## optimization, not a new technical-corner line optimizer.
func gentle_path(points: PackedVector3Array) -> bool:
	for i in range(1,points.size()-1):
		var a := points[i]-points[i-1]
		var b := points[i+1]-points[i]
		a.y=0.0
		b.y=0.0
		if a.angle_to(b)/maxf(1.0,(a.length()+b.length())*0.5)>0.0022:
			return false
	return true

## Beam-like dynamic programming: one best predecessor per sampled offset.
## Slope and slope-change costs keep avoidance transitions gradual.
## An incomplete corridor reports its reachable end, never a fake clear lane.
func plan(start: float, initial: float, slope: float, distance: float, bias: float, force_lattice := false) -> Dictionary:
	if not force_lattice:
		var direct := direct_plan(start,initial,slope,distance,bias,false,true)
		if not direct.is_empty():
			direct_plans += 1
			return direct
	# Try bounded smooth detours before the full lattice. Every link
	# still receives the same collision checks.
	if course is FreeformCourse and not force_lattice:
		var cap := maxf(0.0,limit(start))
		var sign_hint := -1.0 if bias<0.0 or (bias==0.0 and initial<=0.0) else 1.0
		for fraction in [0.35,0.65,0.90]:
			for side in [sign_hint,-sign_hint]:
				var detour := direct_plan(start,initial,slope,distance,bias,false,false,cap*float(fraction)*float(side))
				if not detour.is_empty():
					direct_plans+=1
					return detour
	lattice_plans += 1
	var layers: Array = [[{"x": initial, "slope": slope, "cost": 0.0, "parent": -1}]]
	var steps := ceili(distance / STEP)
	if not closed:
		steps = mini(steps, maxi(0,ceili((course.length-start)/STEP)))
	for i in range(1, steps+1):
		var s := start + i*STEP
		var cap := limit(s)
		if cap < 0.0:
			break
		var preferred := _preferred(s,cap,bias)
		var candidates: Array[float] = [preferred]
		var initial_lane := clampf(initial,-cap,cap)
		if absf(initial_lane-preferred)>0.3: candidates.append(initial_lane)
		var lane_count := clampi(ceili(cap/5.0),4,24) if course is FreeformCourse else 4
		for j in range(-lane_count,lane_count+1):
			var x := cap * float(j)/lane_count
			if absf(x-preferred)>0.3 and absf(x-initial_lane)>0.3: candidates.append(x)
		var next: Array = []
		var prev: Array = layers[-1]
		var mid_cap := limit(s-STEP*0.5)
		var from_points := PackedVector3Array()
		for p in prev: from_points.append(point(s-STEP,float(p.x)))
		# All links in this layer lie in the union of their endpoint bounds.
		# Query the shared grid once per layer instead of once per edge.
		var end_points := PackedVector3Array()
		for x in candidates: end_points.append(point(s,x))
		var lo := from_points[0]
		var hi := lo
		for p in from_points:
			lo=lo.min(p)
			hi=hi.max(p)
		for p in end_points:
			lo=lo.min(p)
			hi=hi.max(p)
		var blockers := blocker_candidates(lo,hi,BODY_RADIUS+margin)
		for k in candidates.size():
			var x := candidates[k]
			var end := end_points[k]
			var best := INF
			var parent := -1
			var best_slope := 0.0
			for j in prev.size():
				var p: Dictionary = prev[j]
				var dx := (x - float(p.x))/STEP
				if absf(dx) > 1.0:
					continue
				var cost := float(p.cost) + 14.0*pow(dx-float(p.slope),2) + 2.5*dx*dx + 0.012*pow(x-preferred,2)
				if cost < best and (absf((float(p.x)+x)*0.5)<=mid_cap or absf(x)<absf(float(p.x))) and (course.link_blocked(from_points[j],end,BODY_RADIUS+margin).is_empty() if course is FreeformCourse else ((blockers.is_empty() or _hit_candidates(from_points[j],end,BODY_RADIUS+margin,blockers).is_empty()) and floor_blocks(s-STEP,float(p.x),s,x).is_empty())):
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
