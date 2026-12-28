extends RefCounted
## Per-racer history for authored world-boundary courses. Gate credit is never granted by recovery.
const INTERVAL := 0.2
const MAX_SAMPLES := 50
var samples: Array[Dictionary] = []
var wait := 0.0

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

func choose(m: RacerMech,course: AuthoredCourse,lap: int,cp: int,fallback: Transform3D) -> Transform3D:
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
		return xf
	samples.clear()
	return fallback
