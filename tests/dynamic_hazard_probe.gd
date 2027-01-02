extends "res://tests/probe_base.gd"
const Line := preload("res://scripts/race/racing_line.gd")
const Route := preload("res://scripts/race/fast_route.gd")
const Tactics := preload("res://scripts/race/pilot_dynamic_tactics.gd")
const Hazards := preload("res://scripts/race/pilot_dynamic_hazards.gd")

func body_at(p: Vector3,size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer=Game.LAYER_WORLD
	body.position=p
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size=size
	cs.shape=box
	body.add_child(cs)
	race.course.add_child(body)
	return body

func _run() -> void:
	await _frames(4)
	if not race.course.movers.is_empty():
		var registered := Hazards.new(race.course.movers)
		check("authored course moving collision discovered",not registered.entries.is_empty(),str(registered.entries.size()))
	var p := Vector3(8000,500,8000)
	var body := body_at(p+Vector3.UP*3.0,Vector3(4,6,4))
	var m := Mover.from_settings({"from_offset":Vector3(-20,0,0),"to_offset":Vector3(20,0,0),"speed":20.0,"pause":0.0,"ease_time":0.0})
	body.add_child(m)
	var h := Hazards.new([m])
	var before := body.transform
	check("actual collision registered",h.entries.size()==1)
	check("crossing at the arrival time is unsafe",not h.hit(p+Vector3(0,0,-8),p+Vector3(0,0,8),1.3,0.8,1.2).is_empty())
	check("same path at clear phase is safe",h.hit(p+Vector3(0,0,-8),p+Vector3(0,0,8),1.3,0.0,0.15).is_empty())
	check("forecast does not mutate actual body",body.transform==before)
	check("vertical clearance",h.hit(p+Vector3(0,-20,-8),p+Vector3(0,-20,8),1.3,0.8,1.2).is_empty())
	check("remote query is rejected",not h.nearby(Vector3.ZERO,500.0))
	var n := h.tests
	h.hit(Vector3.ZERO,Vector3.ONE,1.3,0.0,1.0)
	check("broadphase avoids narrow checks",h.tests==n)
	for i in 25:
		var t:=i*0.09
		m.set_time(t)
		var q:=body.global_position-Vector3.UP*3.0
		check("slide forecast contains actual pose "+str(i),not h.hit(q,q,1.3,t,t).is_empty())
	body.free()
	body=body_at(p+Vector3.UP*3.0,Vector3(30,6,2))
	m=Mover.from_settings({"movement":Mover.Movement.SPIN,"turn_speed":180.0})
	body.add_child(m)
	h=Hazards.new([m])
	for i in 16:
		var t:=i*0.073
		m.set_time(t)
		var q:=body.global_transform*Vector3(13.5,-3,0)
		check("spin forecast contains actual arm "+str(i),not h.hit(q,q,1.3,t,t).is_empty())
	body.free()
	if not race.course is AuthoredCourse: _lane_choices()
	get_tree().quit(1 if fails else 0)

func _lane_choices() -> void:
	var c := race.course
	var line := Line.new(c)
	var route := Route.new(c,line)
	var s := 150.0
	var lateral := route.offset_at(s)
	var at := route.corridor.point(s+40.0,route.offset_at(s+40.0))
	var across := c.lateral_dir(s+40.0)
	var body := body_at(at+Vector3.UP*3.0,Vector3(4,6,4))
	var motion := Mover.from_settings({"from_offset":Vector3.ZERO,"to_offset":across*30.0,"speed":1.0,"pause":5.0,"ease_time":0.0})
	body.add_child(motion)
	line.environment.dynamic=Hazards.new([motion])
	c.movement_time=0.0
	var tactics := Tactics.new()
	var result := tactics.decide(route,s,lateral,0.0,30.0,40.0,true)
	check("blocked arrival chooses alternate lane",absf(result.lane)>0.0 and not is_finite(result.cap),str(result))
	result=tactics.decide(route,s,lateral,0.0,50.0,40.0,false)
	check("no lane available yields braking cap",is_finite(result.cap) and result.cap<50.0,str(result))
	c.movement_time=30.0
	result=tactics.decide(route,s,lateral,0.0,30.0,40.0,true)
	check("clear phase keeps original pace and lane",result.lane==0.0 and not is_finite(result.cap),str(result))
	body.free()
