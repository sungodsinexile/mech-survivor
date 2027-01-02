extends RefCounted
## Per-racer history for authored world-boundary courses. Gate credit is never granted by recovery.
const INTERVAL := 0.2
const MAX_SAMPLES := 50
var samples: Array[Dictionary] = []
var wait := 0.0
## Places that failed within seconds of being chosen, such as a shore that slides into the water.
## Each further failure rules out another, until the checkpoint is all that's left.
const RETRY_SECONDS := 8.0
const RETRY_RADIUS := 40.0
var bad: Array[Vector3] = []
var chosen := Vector3.INF
var chosen_tick := 0

func record(m: RacerMech,course: AuthoredCourse,dt: float,lap: int,cp: int,last_s: float) -> void:
	wait-=dt
	if wait>0.0: return
	wait=INTERVAL
	if not m.is_alive() or not m.grounded or m.grinding() or m.spin_t>0.0 or m.wrong_way or m.floor_n.y<0.75: return
	var s := m.progress_s
	var next := course.checkpoints[cp] if cp<course.checkpoints.size() else (course.finish_s if course.finish_s>=0.0 else course.start_s)
	# A missed gate must not become a new recovery anchor beyond that gate.
	var from_last := course.data.delta(last_s,s)
	var to_next := course.data.delta(last_s,next)
	if from_last< -2.0 or from_last>to_next+2.0: return
	var p := m.global_position
	if course.out_of_bounds(p,p): return
	var heading := Vector3(m.heading.x,0,m.heading.z).normalized()
	if heading.length_squared()<0.5: return
	samples.append({"xf":Transform3D(Basis.looking_at(heading),p),"s":s,"lap":lap,"cp":cp})
	if samples.size()>MAX_SAMPLES: samples.pop_front()

func choose(m: RacerMech,course: AuthoredCourse,lap: int,cp: int,fallback: Transform3D, retreat := 0.0) -> Transform3D:
	var tick := Engine.get_physics_frames()
	if chosen.is_finite() and tick-chosen_tick<int(RETRY_SECONDS*Engine.physics_ticks_per_second): bad.append(chosen)
	else: bad.clear()
	chosen=Vector3.INF
	chosen_tick=tick
	var space := m.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius=1.3
	shape.height=4.2
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape=shape
	room.collision_mask=Game.LAYER_WORLD|Game.LAYER_PLAYER
	room.exclude=[m.get_rid()]
	for i in range(samples.size()-1,-1,-1):
		var sample := samples[i]
		if sample.lap!=lap or sample.cp!=cp: continue
		var xf: Transform3D=sample.xf
		if bad.any(func(spot: Vector3) -> bool: return spot.distance_to(xf.origin)<RETRY_RADIUS): continue
		if retreat > 0.0 and (course.delta_s(sample.s,m.progress_s) < retreat or xf.origin.distance_to(m.global_position) < retreat): continue
		# Require stable floor beneath the centre and both feet, not a moving platform or edge.
		var valid := true
		for x in [-1.6,0.0,1.6]:
			var p := xf.origin+xf.basis.x*float(x)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*0.8,p+Vector3.DOWN*2.0,Game.LAYER_WORLD))
			if hit.is_empty() or hit.normal.y<0.75 or (hit.collider is Node and Mover.moves(hit.collider,course)):
				valid=false
				break
		if not valid: continue
		xf.origin.y+=0.55
		if course.out_of_bounds(xf.origin,xf.origin): continue
		room.transform=Transform3D(Basis.IDENTITY,xf.origin+Vector3.UP*2.2)
		if not space.intersect_shape(room,1).is_empty(): continue
		samples.resize(i+1)
		chosen=xf.origin
		return xf
	samples.clear()
	return fallback

## A different approach to the same obstacle. No advance and no checkpoint credit.
func rival_detour(m: RacerMech, course: AuthoredCourse, last_s: float, next_s: float, fallback: Transform3D) -> Transform3D:
	if course.data.closed: return fallback
	var space := m.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 1.5
	shape.height = 4.4
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = shape
	room.collision_mask = Game.LAYER_WORLD | Game.LAYER_PLAYER
	room.exclude = [m.get_rid()]
	var blocked_side := (m.global_position - course.center(m.progress_s)).dot(course.lateral_dir(m.progress_s))
	var direction := -1.0 if blocked_side > 0.0 else 1.0
	for back in [14.0, 32.0, 56.0]:
		var s := minf(m.progress_s, next_s) - float(back)
		if s <= last_s or course.in_gap(s): continue
		var half := course.road_width(s) * 0.5 - 3.0
		if half < 2.0: continue
		var forward := course.forward(s)
		var right := course.lateral_dir(s)
		for fraction in [0.55, 0.25, 0.82, 0.0, -0.55]:
			var side := half * direction * float(fraction)
			if absf(side - blocked_side) < 5.0: continue
			var p := course.surface_at(s,side)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*4.0,p-Vector3.UP*5.0,Game.LAYER_WORLD))
			if hit.is_empty() or hit.normal.y < 0.78 or Mover.moves(hit.collider,course): continue
			var foot: Vector3 = hit.position + Vector3.UP * 0.5
			if course.out_of_bounds(foot,foot) or absf(course.nearest_s(foot)-s) > 6.0: continue
			room.transform = Transform3D(Basis.IDENTITY,foot+Vector3.UP*2.3)
			if not space.intersect_shape(room,1).is_empty(): continue
			var clear := true
			for offset in [-1.4, 0.0, 1.4]:
				var start := foot + right * float(offset)
				var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start+Vector3.UP,start-Vector3.UP*2,Game.LAYER_WORLD))
				if floor_hit.is_empty() or floor_hit.normal.y < 0.75:
					clear = false
					break
				start.y += 1.5
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(start,start+forward*(float(back)+12.0),Game.LAYER_WORLD)).is_empty():
					clear = false
					break
			if clear: return Transform3D(Basis.looking_at(forward,hit.normal),foot)
	return fallback
