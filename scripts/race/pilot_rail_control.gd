extends RefCounted
## Optional movement policy. Returns ordinary controller inputs or {} to defer
## to the established ground/air driver. Never attaches a racer itself.
var choice := {}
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
	state=""
	_scan=0.0
	_cooldown=0.0
	_flight=0.0
	_mounted=false

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

func _hop_time(m: RacerMech,height: float) -> float:
	var v := m.tuning.jump_speed
	var g := m.tuning.gravity
	# A low rail only needs enough height to capture; prefer the rising
	# intersection to avoid sending high-jump frames far over the rail.
	var h := maxf(0.0,height+0.12)
	var disc := v*v-2.0*g*h
	if disc<=0.0: return -1.0
	var rising := (v-sqrt(disc))/g
	# The physics ignores rail capture on the jump-press tick.
	return rising if rising>=2.0/Engine.physics_ticks_per_second else (v+sqrt(disc))/g

func _has_traffic(m: RacerMech, peers: Array[RacerMech], option: Dictionary) -> bool:
	var rail: GrindRail=option.rail
	var forward: Vector3=option.tangent
	var entry: Vector3=option.entry
	for peer in peers:
		if peer==m or not is_instance_valid(peer) or not peer.is_physics_processing(): continue
		if peer.grind_rail==rail: return true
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
		if absf(rel.dot(forward))<18.0 and absf(rel.dot(forward.cross(Vector3.UP)))<4.0 and absf(rel.y)<4.0: return true
	return false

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

func _select(m: RacerMech,corridor: RefCounted,peers: Array[RacerMech],interest: float) -> Dictionary:
	var best := -INF
	var selected := {}
	var spd := _flat(m.velocity).length()
	var station: float=corridor.racer_station(m)
	for option in corridor.environment.rail_options(corridor):
		var rail: GrindRail=option.rail
		var d: float=corridor.course.delta_s(station,option.station)
		if d<15.0 or d>clampf(spd*1.8,55.0,200.0): continue
		if corridor.course.crosses_gap(station,station+d): continue
		if corridor.course is AuthoredCourse and corridor.course.ground!=null:
			var from_lat: float=corridor.lateral(station,m.global_position)
			var to_lat: float=corridor.lateral(option.station,option.entry)
			if not corridor.floor_blocks(station,from_lat,station+d,to_lat).is_empty(): continue
		var entry: Vector3=option.entry
		var tangent := _flat(option.tangent).normalized()
		var rel := entry-m.global_position
		var side := absf(rel.dot(tangent.cross(Vector3.UP)))
		if rel.dot(tangent)<12.0 or side>minf(20.0,d*0.25): continue
		if _flat(m.heading).normalized().dot(tangent)<0.80: continue
		var hop: bool=float(option.height)>0.40
		if hop and (_hop_time(m,float(option.height))<=0.0 or m.floor_n.y<0.96): continue
		if spd>m.tuning.top_speed*1.2 and side>5.0: continue
		if _has_traffic(m,peers,option) or not _clear(m,corridor,option,spd,d): continue
		# Small preference for an equivalent rail, not a mandate to take
		# every rail. Extra approach distance and a hop consume the margin.
		var gain: float=option.progress-option.length+minf(9.0,option.progress*0.10)*interest-side*0.35-(2.0 if hop else 0.0)
		# Estimate the road's corner pace from the shared reference, while
		# a rail can preserve longitudinal speed through the same section.
		if corridor.line!=null:
			var reference_speed := maxf(18.0,minf(m.tuning.top_speed,spd))
			var corner_bonus := 0.0
			for i in range(1,option.stations.size()):
				var ds: float=maxf(0.0,corridor.course.delta_s(option.stations[i-1],option.stations[i]))
				var k: float=absf(corridor.line.curvature_at(option.stations[i]))
				var road_speed := minf(reference_speed,sqrt(m.tuning.grip*0.75/maxf(k,0.00001)))
				corner_bonus+=ds*(reference_speed/maxf(road_speed,10.0)-1.0)
			gain+=minf(18.0,corner_bonus)
		# Avoiding a hole is a genuine racing advantage, not a preference for rails.
		if option.get("crosses_hole",false): gain+=30.0
		if gain<0.0: continue
		var score := gain-d*0.012
		if score>best:
			best=score
			selected=option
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

func controls(m: RacerMech,corridor: RefCounted,peers: Array[RacerMech],dt: float,interest: float) -> Dictionary:
	# Even an incidental capture needs dedicated rail controls, not road
	# steering or drift/braking commands while constrained to the track.
	if m.grinding():
		if not _mounted:
			_mounted=true
			if not choice.is_empty() and m.grind_rail==choice.rail: successes+=1
		state="grind"
		var speed := m.speed()
		var cap := INF
		for peer in peers:
			if peer==m or not is_instance_valid(peer) or peer.grind_rail!=m.grind_rail: continue
			var ds := (peer.grind_station-m.grind_station)*m.grind_direction
			if ds>0.0 and ds<maxf(14.0,speed*0.75):
				cap=minf(cap,maxf(0.0,peer.speed()+(ds-8.0)*0.9))
		var brake := clampf((speed-cap)/8.0,0.0,1.0) if is_finite(cap) else 0.0
		return {"throttle":0.0 if brake>0.05 else 1.0,"steer":0.0,"brake":brake,"jump":false,"boost":false,"mode":"rail grind"}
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
		choice=_select(m,corridor,peers,interest)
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
	if along< -maxf(16.0,speed*0.22) or absf(side)>24.0 or h.dot(tangent)<0.45:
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
			if _has_traffic(m,peers,choice) or not _clear(m,corridor,choice,speed,along):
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
		if speed>desired_speed+2.0:
			throttle=0.0
			brake=0.0 if m.drifting else clampf((speed-desired_speed)/10.0,0.0,1.0)
		if float(choice.height)>0.40:
			var height := entry.y-m.global_position.y
			var flight_time := _hop_time(m,height)
			if flight_time<=0.0: return _abandon("hop exceeds frame capability")
			var arrival := along/maxf(1.0,along_speed)
			if arrival<=flight_time+dt*1.5:
				if absf(side-side_speed*flight_time)>rail.capture_radius*0.8 or along_speed<rail.min_entry_speed or absf(demand)>0.12 or m.jump_held:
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
