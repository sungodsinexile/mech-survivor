extends RefCounted
## Optional movement policy. Returns ordinary controller inputs or {} to defer
## to the established ground/air driver. Never attaches a racer itself.
const RouteChoice := preload("res://scripts/race/pilot_route_choice.gd")
var choice := {}
var last_comparison := {}
var comparison_count := 0
var state := ""
var attempts := 0
var successes := 0
var last_reason := ""
var _scan := 0.0
var _cooldown := 0.0
var _flight := 0.0
var _mounted := false

func reset() -> void:
	choice={}
	last_comparison={}
	state=""
	_scan=0.0
	_cooldown=0.0
	_flight=0.0
	_mounted=false

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

func _hop_time(m: RacerMech,height: float,descending := false) -> float:
	var v := m.tuning.jump_speed
	var g := m.tuning.gravity
	# A low rail only needs enough height to capture; prefer the rising
	# intersection to avoid sending high-jump frames far over the rail.
	var h := maxf(0.0,height+0.12)
	var disc := v*v-2.0*g*h
	if disc<=0.0: return -1.0
	var rising := (v-sqrt(disc))/g
	# A gap entry needs runway before the lip, so target the descending
	# intersection instead. The physics ignores capture on the jump-press tick.
	return rising if not descending and rising>=2.0/Engine.physics_ticks_per_second else (v+sqrt(disc))/g

func _has_traffic(m: RacerMech, peers: Array[RacerMech], option: Dictionary) -> bool:
	var rail: GrindRail=option.rail
	var forward: Vector3=option.tangent
	var entry: Vector3=option.entry
	for peer in peers:
		if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
		if peer.grind_rail==rail:
			var advance := peer.grind_station if option.direction>0.0 else rail.length_m()-peer.grind_station
			if peer.grind_direction!=option.direction or advance<12.0: return true
			continue
		var rel := peer.global_position-entry
		# Short synchronized approach check, not a blanket exclusion zone
		# for all opponents in the vicinity of the rail.
		var travel := entry-m.global_position
		var arrival := travel.length()/maxf(12.0,m.speed())
		if peer.global_position.distance_to(m.global_position)<travel.length()+peer.speed()*arrival+12.0:
			for i in range(1,5):
				var f := float(i)/4.0
				var other := peer.global_position+peer.velocity*arrival*f
				var ours := m.global_position+travel*f
				if absf(other.y-ours.y)<4.0 and _flat(other-ours).length()<3.8: return true
		if absf(rel.dot(forward))<18.0 and absf(rel.dot(forward.cross(Vector3.UP)))<4.0 and absf(rel.y)<4.0 and rel.dot(forward)>(m.global_position-entry).dot(forward): return true
	return false

## A required crossing must not be abandoned just because another pilot
## is using it. Follow a slower pilot into the capture window, with a speed
## cap based on spacing. Do not yield to a racer behind us.
func _required_traffic_cap(m: RacerMech,peers: Array[RacerMech],option: Dictionary) -> float:
	var tangent := _flat(option.tangent).normalized()
	var entry: Vector3=option.entry
	var rail: GrindRail=option.rail
	var along := (entry-m.global_position).dot(tangent)
	var right := tangent.cross(Vector3.UP)
	var cap := INF
	for peer in peers:
		if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
		var gap := (peer.global_position-m.global_position).dot(tangent)
		var other_speed := maxf(0.0,peer.velocity.dot(tangent))
		if peer.grind_rail==rail:
			var progress := peer.grind_station if option.direction>0.0 else rail.length_m()-peer.grind_station
			gap=along+progress
			if peer.grind_direction!=option.direction:
				cap=minf(cap,maxf(0.0,(along-8.0)*0.9))
				continue
			other_speed=peer.speed()
		else:
			if absf(peer.global_position.y-m.global_position.y)>4.0: continue
			# Compare with the intended turn-in, not an entire road-width
			# exclusion zone. An adjacent pilot on another rail is not traffic.
			var f := clampf(gap/maxf(along,1.0),0.0,1.0)
			var lane := m.global_position.lerp(entry,f)
			if absf((peer.global_position-lane).dot(right))>4.0: continue
		if gap<=0.0 or gap>maxf(60.0,m.speed()*1.4): continue
		cap=minf(cap,maxf(0.0,other_speed+(gap-9.0)*0.9))
	return cap

func _clear(m: RacerMech,corridor: RefCounted,option: Dictionary,speed: float,along: float) -> bool:
	var entry: Vector3=option.entry
	var now: float=corridor.environment.race_time()
	var estimate := maxf(12.0,speed)
	if not corridor.blocker_hit(m.global_position,entry,1.6).is_empty(): return false
	if not corridor.environment.dynamic.hit(m.global_position,entry,1.6,now,now+maxf(0.0,along)/estimate).is_empty(): return false
	var sample: Array[Vector3]=option.samples
	var t := now+maxf(0.0,along)/estimate
	for i in range(1,sample.size()):
		var next_t := t+sample[i-1].distance_to(sample[i])/estimate
		if not corridor.environment.dynamic.hit(sample[i-1],sample[i],1.6,t,next_t).is_empty(): return false
		t=next_t
	return true

func _select(m: RacerMech,corridor: RefCounted,peers: Array[RacerMech],interest: float,caution := 1.0) -> Dictionary:
	var best := -INF
	var selected := {}
	var scan_best := {}
	var selected_comparison := {}
	var spd := _flat(m.velocity).length()
	var station: float=corridor.racer_station(m)
	for option in corridor.environment.rail_options(corridor):
		var rail: GrindRail=option.rail
		var d: float=corridor.course.delta_s(station,option.station)
		# Compare a near-lip hop with adjacent grounded entries in the
		# same scan; it needs an earlier launch despite a later rail start.
		var gap_entry: bool=option.get("gap_entry",false)
		var horizon := clampf(spd*1.8,55.0,200.0)+(20.0 if gap_entry else 0.0)
		if d<15.0 or d>horizon: continue
		var launch_s: float=option.get("launch_s",option.station)
		var approach_d: float=corridor.course.delta_s(station,launch_s)
		if approach_d<6.0 or corridor.course.crosses_gap(station,station+approach_d): continue
		if corridor.course is AuthoredCourse and corridor.course.ground!=null:
			var from_lat: float=corridor.lateral(station,m.global_position)
			var to_lat: float=corridor.lateral(option.station,option.entry)
			if not corridor.floor_blocks(station,from_lat,station+approach_d,to_lat).is_empty(): continue
		var entry: Vector3=option.entry
		var tangent := _flat(option.tangent).normalized()
		var rel := entry-m.global_position
		var side := absf(rel.dot(tangent.cross(Vector3.UP)))
		var spans_hole: bool=option.ground_comparison.mandatory_hole
		var max_side := minf(40.0 if spans_hole else 20.0,d*0.25)
		if rel.dot(tangent)<12.0 or side>max_side: continue
		if _flat(m.heading).normalized().dot(tangent)<0.80: continue
		var hop: bool=float(option.height)>0.40 or gap_entry
		if hop and (_hop_time(m,float(option.get("launch_height",option.height)),gap_entry)<=0.0 or m.floor_n.y<0.96): continue
		if not _clear(m,corridor,option,spd,d): continue
		var comparison := RouteChoice.compare(m,corridor,option,side,hop,interest,caution)
		var required: bool=comparison.other_mode=="unreachable hole"
		if not required and side>20.0: continue
		if spd>m.tuning.top_speed*1.2 and side>5.0:
			var braking_distance := (spd*spd-pow(m.tuning.top_speed,2.0))/(2.0*maxf(m.tuning.brake*0.8,1.0))
			if not required or approach_d<braking_distance+20.0: continue
		if not required and _has_traffic(m,peers,option): continue
		comparison_count+=1
		comparison["rail"]=str(option.rail.name)
		if scan_best.is_empty() or float(comparison.gain)>float(scan_best.gain):
			scan_best=comparison
		if not comparison.take_rail: continue
		var traffic_cap := _required_traffic_cap(m,peers,option) if required else INF
		# Among equally necessary rails prefer the one we can reach fastest,
		# and whose entry is not already congested.
		var queue_cost := maxf(0.0,d/maxf(traffic_cap,10.0)-d/maxf(spd,10.0)) if is_finite(traffic_cap) else 0.0
		var score := float(comparison.gain)-d*0.0002
		if required:
			# Route choice is spatial as well as temporal. Keep an accessible
			# crossing near the current lane ahead of a long cross-pack merge.
			var reservations := 0
			for peer in peers:
				if peer==m or not is_instance_valid(peer) or peer.bot==null or not "rail_control" in peer.bot: continue
				var other: Dictionary=peer.bot.rail_control.choice
				if not other.is_empty() and other.rail==rail: reservations+=1
			score-=float(comparison.rail_eta)*0.12+queue_cost+side*0.015+reservations*0.10
		if score>best:
			best=score
			selected=option.duplicate()
			selected["required"]=required
			selected["max_approach_side"]=maxf(24.0,side+4.0) if required else 24.0
			selected_comparison=comparison
	if not selected_comparison.is_empty(): last_comparison=selected_comparison
	elif not scan_best.is_empty(): last_comparison=scan_best
	return selected

func _hop_clear(m: RacerMech,corridor: RefCounted,t: float) -> bool:
	var pos := m.global_position
	var launch := m.velocity+m.floor_n*m.tuning.jump_speed
	var now: float=corridor.environment.race_time()
	var prev := pos
	for i in range(1,7):
		var elapsed := t*i/6.0
		var q := pos+launch*elapsed+Vector3.DOWN*0.5*m.tuning.gravity*elapsed*elapsed
		if not corridor.blocker_hit(prev,q,1.6).is_empty(): return false
		if not corridor.environment.dynamic.hit(prev,q,1.6,now+t*(i-1)/6.0,now+elapsed).is_empty(): return false
		prev=q
	return true

func _abandon(reason: String) -> Dictionary:
	choice={}
	state=""
	last_reason=reason
	_cooldown=1.5
	_flight=0.0
	return {}

func controls(m: RacerMech,corridor: RefCounted,peers: Array[RacerMech],dt: float,interest: float,caution := 1.0) -> Dictionary:
	# Even an incidental capture needs dedicated rail controls, not road
	# steering or drift/braking commands while constrained to the track.
	if m.grinding():
		if not _mounted:
			_mounted=true
			if not choice.is_empty() and m.grind_rail==choice.rail: successes+=1
		state="grind"
		var approach_speed := m.speed()
		var cap := INF
		for peer in peers:
			if peer==m or not is_instance_valid(peer) or peer.grind_rail!=m.grind_rail: continue
			var ds := (peer.grind_station-m.grind_station)*m.grind_direction
			if ds>0.0 and ds<maxf(14.0,approach_speed*0.75):
				cap=minf(cap,maxf(0.0,peer.speed()+(ds-8.0)*0.9))
		var approach_brake := clampf((approach_speed-cap)/8.0,0.0,1.0) if is_finite(cap) else 0.0
		return {"throttle":0.0 if approach_brake>0.05 else 1.0,"steer":0.0,"brake":approach_brake,"jump":false,"boost":false,"mode":"rail grind"}
	if _mounted:
		_mounted=false
		return _abandon("rail released")
	if corridor==null or corridor.environment.rails().is_empty(): return {}
	_cooldown=maxf(0.0,_cooldown-dt)
	if _cooldown>0.0 or interest<=0.0: return {}
	if choice.is_empty():
		if not m.grounded: return {}
		_scan-=dt
		if _scan>0.0: return {}
		_scan=0.2
		choice=_select(m,corridor,peers,interest,caution)
		if choice.is_empty(): return {}
		state="approach"
		attempts+=1
	var rail: GrindRail=choice.rail
	if not is_instance_valid(rail): return _abandon("rail removed")
	var entry: Vector3=choice.entry
	var tangent := _flat(choice.tangent).normalized()
	var right := tangent.cross(Vector3.UP)
	var rel := entry-m.global_position
	var along := rel.dot(tangent)
	var side := rel.dot(right)
	var v := _flat(m.velocity)
	var speed := v.length()
	var h := _flat(m.heading).normalized()
	var along_speed := v.dot(tangent)
	var side_speed := v.dot(right)
	if along< -maxf(16.0,speed*0.22) or absf(side)>float(choice.get("max_approach_side",24.0)) or h.dot(tangent)<0.45:
		return _abandon("missed or misaligned entry")
	if state=="hop":
		_flight+=dt
		if _flight>1.4 or (m.grounded and _flight>0.12):
			return _abandon("hop missed")
	else:
		if not m.grounded: return _abandon("unexpected airborne approach")
		_scan-=dt
		if _scan<=0.0:
			_scan=0.16
			if (not choice.get("required",false) and _has_traffic(m,peers,choice)) or not _clear(m,corridor,choice,speed,along):
				return _abandon("approach blocked")
	var aim := (tangent+right*clampf((side-side_speed*0.15)/clampf(maxf(along,0.0)*0.65,12.0,65.0),-0.40,0.40)).normalized()
	var demand := -h.signed_angle_to(aim,Vector3.UP)
	var steer := clampf(demand*3.3,-0.49,0.49)
	var throttle := 1.0
	var brake := 0.0
	var desired_speed := maxf(speed,m.tuning.top_speed)
	var jump := false
	if state!="hop":
		var remaining := maxf(0.0,along)
		# Allow turn-in time without drifting or igniting a lateral shunt.
		if absf(side)>1.5:
			desired_speed=minf(desired_speed,maxf(22.0,sqrt(maxf(0.0,m.tuning.grip*0.55*remaining*remaining/maxf(absf(side)*2.0,1.0)))))
		if choice.get("required",false):
			desired_speed=minf(desired_speed,_required_traffic_cap(m,peers,choice))
		if speed>desired_speed+2.0:
			throttle=0.0
			brake=0.0 if m.drifting else clampf((speed-desired_speed)/10.0,0.0,1.0)
		if float(choice.height)>0.40 or choice.get("gap_entry",false):
			var height := entry.y-m.global_position.y
			var flight_time := _hop_time(m,height,choice.get("gap_entry",false))
			if flight_time<=0.0: return _abandon("hop exceeds frame capability")
			var arrival := along/maxf(1.0,along_speed)
			if arrival<=flight_time+dt*1.5:
				if absf(side-side_speed*flight_time)>rail.capture_radius*0.8 or along_speed<rail.min_entry_speed or absf(demand)>0.12 or m.jump_held:
					# While there is still safe runway, align and retry instead
					# of throwing away the only crossing at the first window.
					if choice.get("gap_entry",false) and corridor.course.delta_s(corridor.racer_station(m),float(choice.launch_s))>4.0:
						return {"throttle":0.0,"brake":maxf(brake,0.35),"steer":steer,"jump":false,"boost":false,"mode":"rail align"}
					return _abandon("hop launch window missed")
				if not _hop_clear(m,corridor,flight_time): return _abandon("hop path blocked")
				state="hop"
				_flight=0.0
				jump=true
				throttle=0.0
				brake=0.0
	elif not m.grounded:
		throttle=0.0
	return {"throttle":throttle,"brake":brake,"steer":steer,"jump":jump,"boost":false,"mode":"rail "+state}
