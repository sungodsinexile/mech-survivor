extends RefCounted
## Local comparison over equal forward progress, shared by predictive and fast
## policies. Geometry is cached per opportunity; only the pace estimate depends
## on the frame/pilot. This is a ranking heuristic, not a physics rollout.
const STEP := 12.0
const MAX_STEPS := 48
const BODY_PAD := 2.4
const RAIL_SETTLE := 0.04

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0.0,v.z)

static func _unsupported(course: Course,s: float,lat: float) -> bool:
	if course is AuthoredCourse:
		if course.data.in_gap(s): return true
		if course.ground!=null and course.data.in_open(s):
			return course.ground.state_at(s,lat)>=LaneFloor.NOTHING
		return false
	return course.in_gap(s)

## Geometry-only candidate lanes sampled between the rail entry and its exit.
## The ground planner still owns execution. These are alternatives for costing,
## never directives that override the tactical planner or promise a safe route.
static func build_ground(course: Course,corridor: RefCounted,option: Dictionary) -> Dictionary:
	var start: float=option.get("launch_s",option.station)
	var span: float=option.progress+course.delta_s(start,float(option.station))
	var count := clampi(ceili(span/STEP),2,MAX_STEPS)
	var routes: Array[Dictionary]=[]
	var signatures := {}
	var mandatory: bool = course.data.crosses_gap(start,start+span) if course is AuthoredCourse else course.crosses_gap(start,start+span)
	if course is AuthoredCourse and course.ground!=null:
		mandatory=mandatory or course.ground.full_width_hole(start,start+span)
	for fraction: float in [2.0,0.0,-0.62,0.62,-0.88,0.88]:
		var points := PackedVector3Array()
		var offsets := PackedFloat32Array()
		var stations := PackedFloat32Array()
		var valid := true
		for i in range(count+1):
			var s := start+span*float(i)/count
			var cap: float=maxf(0.0,corridor.limit(s)-0.5)
			var offset: float=clampf(corridor.line.offset_at(s),-cap,cap) if fraction==2.0 and corridor.line!=null else clampf(fraction,-1.0,1.0)*cap
			if fraction==2.0 and corridor.line==null: offset=0.0
			points.append(corridor.point(s,offset))
			offsets.append(offset)
			stations.append(s)
			if i==0: continue
			if not corridor.blocker_hit(points[i-1],points[i],BODY_PAD).is_empty() or not corridor.floor_blocks(stations[i-1],offsets[i-1],s,offset).is_empty():
				valid=false
				break
			if course is AuthoredCourse and course.uses_world_bounds() and course.out_of_bounds(points[i-1]+Vector3.UP*0.2,points[i]+Vector3.UP*0.2):
				valid=false
				break
		if not valid: continue
		var signature := str(offsets)
		if signatures.has(signature): continue
		signatures[signature]=true
		# Coalesce unsupported pieces; a path that is legal on a continuous
		# deck is different from one that assumes a ballistic crossing.
		var flights: Array[Dictionary]=[]
		if not course.crosses_gap(start,start+span) and not (course is AuthoredCourse and course.ground!=null):
			routes.append({"points":points,"offsets":offsets,"stations":stations,"flights":flights})
			continue
		var opened := false
		var lip := points[0]
		var lip_s: float=stations[0]
		var lip_lat: float=offsets[0]
		var lip_index := 0
		var last_supported := points[0]
		var last_s: float=stations[0]
		var last_lat: float=offsets[0]
		if _unsupported(course,last_s,last_lat): continue
		for i in range(1,stations.size()):
			var substeps := maxi(1,ceili((stations[i]-stations[i-1])/2.0))
			for k in range(1,substeps+1):
				var f := float(k)/substeps
				var ss := lerpf(stations[i-1],stations[i],f)
				var lat := lerpf(offsets[i-1],offsets[i],f)
				if _unsupported(course,ss,lat):
					if not opened:
						opened=true
						lip=last_supported
						lip_s=last_s
						lip_lat=last_lat
						lip_index=i-1
					continue
				var pos: Vector3=corridor.point(ss,lat)
				if opened:
					var before: Vector3=corridor.point(lip_s-4.0,lip_lat)
					var departure := lip-before
					var delta := pos-lip
					var slope := departure.y/maxf(0.1,_flat(departure).length())
					flights.append({"first":lip_index,"last":i,"width":_flat(delta).length(),
						"rise":delta.y,"slope":clampf(slope,-0.8,0.8),"landing":pos})
					opened=false
				last_supported=pos
				last_s=ss
				last_lat=lat
		if opened: continue
		routes.append({"points":points,"offsets":offsets,"stations":stations,"flights":flights})
	return {"routes":routes,"mandatory_hole":mandatory,"start":start,"span":span}

## Estimate a physically attainable speed/time trace. No boost is assumed.
## Brake backward into corners, accelerate forward with a conservative
## approximation to the frame's ordinary throttle falloff.
static func pace(t: FrameStats,points: PackedVector3Array,speed: float,constrained: bool,start_cap := INF) -> Dictionary:
	if points.size()<2: return {"eta":0.0,"speed":speed,"speeds":PackedFloat32Array([speed])}
	var caps := PackedFloat32Array()
	caps.resize(points.size())
	caps.fill(maxf(t.top_speed,12.0))
	caps[0]=minf(caps[0],start_cap)
	if not constrained:
		for i in range(1,points.size()-1):
			var a := _flat(points[i]-points[i-1])
			var b := _flat(points[i+1]-points[i])
			var curvature := a.angle_to(b)/maxf(1.0,(a.length()+b.length())*0.5)
			if curvature>0.0001:
				var cap := minf(t.top_speed,sqrt(t.grip*0.8/curvature))
				# A frame cannot turn faster than its yaw authority either.
				for k in 10:
					if cap*curvature<=lerpf(t.turn_low,t.turn_high,clampf(cap/t.top_speed,0.0,1.0))*0.9: break
					cap*=0.9
				caps[i]=maxf(8.0,cap)
	for i in range(caps.size()-2,-1,-1):
		var d := points[i].distance_to(points[i+1])
		caps[i]=minf(caps[i],sqrt(caps[i+1]*caps[i+1]+2.0*maxf(t.brake*0.75,1.0)*d))
	var speeds := PackedFloat32Array()
	var v := maxf(8.0,minf(speed,caps[0]))
	speeds.append(v)
	var eta := 0.0
	for i in range(1,points.size()):
		var d := points[i-1].distance_to(points[i])
		var accel := maxf(0.0,t.accel*(1.0-pow(clampf(v/t.top_speed,0.0,1.0),t.accel_falloff))*0.7)
		var next := maxf(8.0,minf(caps[i],sqrt(v*v+2.0*accel*d)))
		eta+=2.0*d/maxf(16.0,v+next)
		v=next
		speeds.append(v)
	return {"eta":eta,"speed":v,"speeds":speeds}

static func _approach(t: FrameStats,from: Vector3,to: Vector3,speed: float,side: float) -> Dictionary:
	var distance := _flat(to-from).length()
	# Both paths have to pay for the lateral maneuver; approximate its
	# available turn-in speed over the approach, rather than teleporting.
	var cap := t.top_speed
	if side>1.5:
		cap=minf(cap,maxf(22.0,sqrt(t.grip*0.55*distance*distance/maxf(side*2.0,1.0))))
	return pace(t,PackedVector3Array([from,to]),speed,false,cap)

## Existing ground/air drivers can coast off a lip. A flight is only credited
## if normal ballistic momentum, at this estimated speed, clears the opening.
## Deliberate ground-to-ground jump input is not assumed or simulated yet.
static func coast_flight(t: FrameStats,width: float,rise: float,slope: float,speed: float) -> Dictionary:
	if width<=0.0 or speed<8.0: return {"viable":false,"risk":INF}
	var duration := width/speed
	var initial_y := speed*slope
	var clearance := initial_y*duration-0.5*t.gravity*duration*duration-rise
	if clearance<0.3: return {"viable":false,"risk":INF}
	var discriminant := initial_y*initial_y-2.0*t.gravity*rise
	if discriminant<0.0: return {"viable":false,"risk":INF}
	var landing_t := (initial_y+sqrt(discriminant))/t.gravity
	return {"viable":true,"risk":0.18+0.45/(1.0+clearance),"landing_extra":maxf(0.0,landing_t*speed-width)}

## Compare routes at the same downstream station. If our bounded lane samples
## find no ground route, only a proven full-width hole may make it mandatory.
## Unknown geometry is deliberately NOT a free advantage for rails.
static func compare(m: RacerMech,corridor: RefCounted,option: Dictionary,side: float,hop: bool,interest: float,risk_aversion: float) -> Dictionary:
	var t := m.tuning
	var speed := _flat(m.velocity).length()
	var start: float=option.station
	var s: float=corridor.racer_station(m)
	var d: float=corridor.course.delta_s(s,start)
	var approach := _approach(t,m.global_position,option.entry,speed,side)
	var rail_points := PackedVector3Array(option.samples)
	var rail_pace := pace(t,rail_points,float(approach.speed),true)
	var rail_eta: float=float(approach.eta)+float(rail_pace.eta)+RAIL_SETTLE
	var rail_risk := 0.035+side*0.004+(0.07 if hop else 0.0)+(0.04 if option.get("off_road",false) else 0.0)
	var credit := minf(0.22,float(option.progress)*0.0025)*interest
	var rail_cost := rail_eta+rail_risk*risk_aversion-credit
	var alternatives: Dictionary=option.get("ground_comparison",{})
	var ground_start: float=alternatives.get("start",start)
	var ground_d: float=corridor.course.delta_s(s,ground_start)
	var best := INF
	var best_eta := INF
	var best_mode := ""
	var best_risk := 0.0
	var current_lat: float=corridor.lateral(s,m.global_position)
	for route: Dictionary in alternatives.get("routes",[]):
		var points: PackedVector3Array=route.points
		var lat: float=route.offsets[0]
		if not corridor.blocker_hit(m.global_position,points[0],BODY_PAD).is_empty(): continue
		if not corridor.floor_blocks(s,current_lat,s+ground_d,lat).is_empty(): continue
		var access := _approach(t,m.global_position,points[0],speed,absf(lat-current_lat))
		var ground := pace(t,points,float(access.speed),false)
		var viable := true
		var risk := 0.0
		for f: Dictionary in route.flights:
			var result := coast_flight(t,f.width,f.rise,f.slope,ground.speeds[f.first])
			if not result.viable:
				viable=false
				break
			# Do not count a flight that overshoots the comparison section.
			var landing_room := _flat(points[-1]-Vector3(f.landing)).length()
			if result.landing_extra>landing_room+4.0:
				viable=false
				break
			risk+=float(result.risk)
		if not viable: continue
		var eta := float(access.eta)+float(ground.eta)
		var cost := eta+risk*risk_aversion
		if cost<best:
			best=cost
			best_eta=eta
			best_mode="ground" if route.flights.is_empty() else "coast flight"
			best_risk=risk
	if not is_finite(best):
		if alternatives.get("mandatory_hole",false):
			return {"take_rail":true,"gain":maxf(0.35,float(option.progress)/maxf(t.top_speed,12.0)*0.2),"rail_eta":rail_eta,"other_eta":-1.0,"other_mode":"unreachable hole","rail_risk":rail_risk,"other_risk":0.0}
		# Unknown / more complicated terrain: don't claim a made-up detour
		# saving. Compare with a straight, uninterrupted baseline instead.
		var optimistic := pace(t,PackedVector3Array([Vector3.ZERO,Vector3(0,0,-maxf(1.0,d+float(option.progress)))]),speed,false)
		best_eta=float(optimistic.eta)
		best=best_eta
		best_mode="unresolved ground"
	var gain := best-rail_cost
	return {"take_rail":gain>=0.0,"gain":gain,"rail_eta":rail_eta,"other_eta":best_eta,"other_mode":best_mode,"rail_risk":rail_risk,"other_risk":best_risk}
