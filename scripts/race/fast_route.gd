extends RefCounted
## Shared static route: solve a narrow graph once when launching the race.
## Only XZ turning demand enters the speed table. Crests are not corners.
const Corridor = preload("res://scripts/race/pilot_corridor.gd")
const STEP := 12.0
const LANE := 8.0
const OFFSETS := [0.0, -0.25, 0.25, -0.50, 0.50, -0.75, 0.75, -1.0, 1.0]
var course: Course
var corridor: Corridor
var closed: bool
var count: int
var step: float
var offsets := PackedFloat32Array()
var curvature := PackedFloat32Array()
var profiles := {}
var linked := true

func _init(c: Course, reference_line: RefCounted) -> void:
	course = c
	corridor = Corridor.new(c, reference_line)
	corridor.margin = 0.8
	closed = corridor.closed
	count = maxi(2, ceili(c.length / STEP))
	step = c.length / count
	# Duplicate the seam for a continuous closed-route solution.
	var rows: Array[PackedFloat32Array] = []
	var points: Array[PackedVector3Array] = []
	for i in count + 1:
		var s := i * step
		var limit := maxf(0.0, corridor.limit(s) - 1.0)
		var row := PackedFloat32Array([clampf(reference_line.offset_at(s), -limit, limit)])
		var open: bool = c is AuthoredCourse and c.ground!=null and c.data.in_open(s)
		if open:
			# A link moves at most 0.9 m sideways per metre: wide floors need lanes close enough to reach.
			var lanes := maxi(9, ceili(2.0*limit/LANE)+1)
			for k in lanes: row.append(lerpf(-limit,limit,float(k)/(lanes-1)))
		else:
			for f in OFFSETS:
				row.append(limit * f)
		rows.append(row)
		var p := PackedVector3Array()
		for x in row: p.append(corridor.point(s,x))
		points.append(p)
	var start := 0
	for j in rows[0].size():
		if corridor.blocker_hit(points[0][j],points[0][j],Corridor.BODY_RADIUS+corridor.margin).is_empty():
			start = j
			break
	var costs := PackedFloat64Array()
	costs.resize(rows[0].size())
	costs.fill(INF)
	costs[start] = 0.0
	var parents: Array[PackedInt32Array] = []
	for i in range(1,count+1):
		var next := PackedFloat64Array()
		next.resize(rows[i].size())
		next.fill(INF)
		var parent := PackedInt32Array()
		parent.resize(next.size())
		parent.fill(-1)
		var s := i*step
		for j in next.size():
			if closed and i==count and j!=start: continue
			# Cheapest first. Clearance is the slow part, so stop at the first link that is clear.
			var links: Array[Vector2] = []
			for k in costs.size():
				if not is_finite(costs[k]): continue
				var dx := rows[i][j]-rows[i-1][k]
				if absf(dx)>step*0.9: continue
				links.append(Vector2(costs[k]+dx*dx*0.13+pow(rows[i][j]-rows[i][0],2)*0.012,k))
			links.sort()
			for link in links:
				var k := int(link.y)
				if not corridor.link_clear(s-step,rows[i-1][k],rows[i][j],step): continue
				next[j]=link.x
				parent[j]=k
				break
		parents.append(parent)
		costs=next
	var last := start
	if not closed:
		for j in costs.size():
			if costs[j]<costs[last]: last=j
	offsets.resize(count+1)
	if last<0 or not is_finite(costs[last]):
		# Keep an honest fallback, not a teleport or invented route. Local
		# clearance can stop the racer in a genuinely blocked corridor.
		linked=false
		for i in count+1: offsets[i]=rows[i][0]
	else:
		for i in range(count,0,-1):
			offsets[i]=rows[i][last]
			last=parents[i-1][last]
		offsets[0]=rows[0][last]
	for i in count+1:
		var s := i*step
		if course.crosses_gap(s-step*2.5,s+step*2.5):
			curvature.append(0.0)
			continue
		var a := _flat(point(s)-point(s-step*1.5))
		var b := _flat(point(s+step*1.5)-point(s))
		curvature.append(absf(a.angle_to(b))/maxf(1.0,(a.length()+b.length())*0.5) if a.length()>1.0 and b.length()>1.0 else 0.0)

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

func _fraction(s: float) -> float:
	return fposmod(s,course.length)/step if closed else clampf(s/step,0.0,float(count))

func offset_at(s: float) -> float:
	var f := _fraction(s)
	var i := mini(int(f),count)
	return lerpf(offsets[i],offsets[mini(i+1,count)],f-i)

func point(s: float, extra := 0.0) -> Vector3:
	var limit := maxf(0.0,corridor.limit(s))
	return corridor.point(s,clampf(offset_at(s)+extra,-limit,limit))

func profile_key(t: FrameStats) -> String:
	return var_to_str([t.frame_id,t.grip,t.turn_high,t.drift_turn,t.brake])

func speed_profile(t: FrameStats) -> PackedFloat32Array:
	# Share equal effective frame tuning; live dev-menu changes invalidate it.
	var key := profile_key(t)
	if profiles.has(key): return profiles[key]
	var envelope := PackedFloat32Array()
	for i in count+1:
		var k := curvature[i]
		var cap := INF
		if k>0.00015:
			# Ordinary drift gives rotation authority, but not unlimited grip.
			cap=minf(sqrt(t.grip*0.95/k),maxf(t.turn_high,t.drift_turn)*0.90/k)
		envelope.append(cap)
	# Back-propagate horizontal braking demand around the entire circuit.
	# Two spans carry braking requirements across the lap seam.
	for pass_i in (2 if closed else 1):
		if closed: envelope[count]=minf(envelope[count],envelope[0])
		for i in range(count-1,-1,-1):
			envelope[i]=minf(envelope[i],sqrt(envelope[i+1]*envelope[i+1]+2.0*t.brake*0.65*step))
	profiles[key]=envelope
	return envelope

func target_speed(profile: PackedFloat32Array, s: float) -> float:
	var f := _fraction(s)
	var i := mini(int(f),count)
	# Interpolating INF produces NaN. Use the finite endpoint if necessary.
	var a := profile[i]
	var b := profile[mini(i+1,count)]
	if not is_finite(a): return b
	if not is_finite(b): return a
	return lerpf(a,b,f-i)
