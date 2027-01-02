extends RefCounted
## Lightweight timed lane selection for the fast/momentum controller.
## A collision-free static line is preferred unless its arrival window is unsafe.
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
var last_hit := ""

func conflict(route: RefCounted,s: float,lateral: float,extra: float,speed: float,reach: float,check_static: bool) -> float:
	var corridor: Corridor = route.corridor
	var prev := corridor.point(s,lateral)
	var now := corridor.environment.race_time()
	var travel_speed := maxf(speed,12.0)
	var last_d := 0.0
	var steps := maxi(1,ceili(reach/12.0))
	for i in range(1,steps+1):
		var d := reach*i/steps
		var station := s+d
		if not corridor.closed: station=minf(station,corridor.course.length)
		var limit := maxf(0.0,corridor.limit(station))
		var target := clampf(route.offset_at(station)+extra,-limit,limit)
		var x := move_toward(lateral,target,d/travel_speed*14.0)
		var p := corridor.point(station,x)
		if check_static and not corridor.blocker_hit(prev,p,Corridor.BODY_RADIUS+0.8).is_empty(): return last_d
		var hit := corridor.environment.dynamic.hit(prev,p,Corridor.BODY_RADIUS+0.8,now+last_d/travel_speed,now+d/travel_speed)
		if not hit.is_empty():
			last_hit=hit
			return last_d
		prev=p
		last_d=d
	return INF

func decide(route: RefCounted,s: float,lateral: float,extra: float,speed: float,brake: float,allow_lane_change: bool) -> Dictionary:
	last_hit=""
	var corridor: Corridor = route.corridor
	var reach := clampf(maxf(speed*2.3,speed*speed/(2.0*maxf(1.0,brake)*0.65)+25.0),45.0,360.0)
	if not corridor.environment.dynamic.nearby(corridor.point(s,lateral),reach+20.0):
		return {"lane":extra,"cap":INF}
	var distance := conflict(route,s,lateral,extra,speed,reach,false)
	if not is_finite(distance): return {"lane":extra,"cap":INF}
	if allow_lane_change:
		for candidate in [extra-6.0,extra+6.0,extra-12.0,extra+12.0,extra-24.0,extra+24.0]:
			if not is_finite(conflict(route,s,lateral,candidate,speed,reach,true)):
				return {"lane":candidate,"cap":INF}
	return {"lane":extra,"cap":sqrt(2.0*maxf(1.0,brake)*0.65*maxf(0.0,distance-8.0))}
