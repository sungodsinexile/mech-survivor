extends "res://tests/probe_base.gd"
## --course=speedway --pack --racers=10 --shared-tuning --profile-ai
const Driver := preload("res://scripts/race/predictive_driver.gd")
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Line := preload("res://scripts/race/racing_line.gd")

class GradeCourse extends AuthoredCourse:
	var tilt := 0.4
	var crest := 0.0
	func forward(_s: float) -> Vector3:
		return Vector3(0.0,tilt,-sqrt(1.0-tilt*tilt))
	func lateral_dir(_s: float) -> Vector3:
		return Vector3.RIGHT
	func vertical_curvature(_s: float) -> float:
		return crest

func _run() -> void:
	await _frames(3)
	var c := race.course
	var line := Line.new(c)
	var corridor := Corridor.new(c,line)
	var shared := Corridor.new(c,line)
	check("static blocker index shared",corridor._index==shared._index)
	# Regression for absolute grade cap: a constant 24 degree slope does
	# not require braking, but a convex grade transition still does.
	var slope := GradeCourse.new()
	slope.data=TrackGeometry.new()
	slope.data.version=2
	var d := Driver.new(slope)
	var points := PackedVector3Array()
	for i in 12: points.append(slope.forward(0.0)*i*Corridor.STEP)
	var path := {"points":points,"start":0.0,"complete":true}
	var normal := slope.lateral_dir(0.0).cross(slope.forward(0.0)).normalized()
	var top := player.tuning.boost_speed_ceiling(slope.forward(0.0),normal)
	var envelope := d._envelope(path,player)
	check("constant uphill grade retains full speed",is_equal_approx(envelope[5],top))
	slope.tilt=-0.4
	for i in points.size(): points[i]=slope.forward(0.0)*i*Corridor.STEP
	path.points=points
	normal=slope.lateral_dir(0.0).cross(slope.forward(0.0)).normalized()
	top=player.tuning.boost_speed_ceiling(slope.forward(0.0),normal)
	envelope=d._envelope(path,player)
	check("constant downhill grade retains full speed",is_equal_approx(envelope[5],top))
	slope.crest=-0.012
	envelope=d._envelope(path,player)
	check("actual crest constrains speed",envelope[5]<top*0.8)
	slope.free()
	# A large static scenery list must not all enter narrow-phase checks.
	corridor.obstacles=[]
	var at := corridor.point(c.start_s+48.0)
	var side := c.lateral_dir(c.start_s+48.0)
	corridor.obstacles.append({"name":"near","position":at,"basis":Basis.looking_at(c.forward(c.start_s+48.0),Vector3.UP),"size":Vector3(4,5,4),"shape":0})
	for i in 500:
		corridor.obstacles.append({"name":"far","position":at+Vector3(500.0+i*30.0,0.0,500.0),"basis":Basis.IDENTITY,"size":Vector3(8,8,8),"shape":0})
	var before := corridor.blocker_tests
	check("swept blocker preserved",corridor.blocker_hit(at-side*12.0,at+side*12.0,1.3)=="near")
	check("broad phase excludes distant scenery",corridor.blocker_tests-before<5)
	# The inflated corner of a yawed box can extend by sqrt(2)*pad.
	var yaw := Basis(Vector3.UP,PI*0.25)
	corridor.obstacles=[{"name":"rotated","position":at,"basis":yaw,"size":Vector3(4,2,4),"shape":0}]
	var corner := at+yaw*Vector3(3.9,0,3.9)
	check("inflated rotated corner still detected",corridor.blocker_hit(corner,corner,2.0)=="rotated")
	check("above blocker remains clear",corridor.blocker_hit(at-side*12.0+Vector3.UP*30,at+side*12.0+Vector3.UP*30,1.3)=="")
	corridor.obstacles=[]
	var points_straight := PackedVector3Array([Vector3.ZERO,Vector3(0,0,-12),Vector3(0,0,-24)])
	var points_turn := PackedVector3Array([Vector3.ZERO,Vector3(0,0,-12),Vector3(12,0,-12)])
	check("gentle shortcut and technical fallback",corridor.gentle_path(points_straight) and not corridor.gentle_path(points_turn))
	check("first shared ordinary plan allowed",line.claim_plan(false))
	check("second shared ordinary plan deferred",not line.claim_plan(false))
	check("urgent recovery can bypass budget",line.claim_plan(true))
	await _frames(1)
	check("next tick opens budget",line.claim_plan(false))
	if race.pack!=null:
		Game.set_ai_profile(true)
		race.count_t=0.05
		await _secs(0.35)
		check("most racers immediately accelerate",race.pack.rivals.filter(func(m): return m.speed()>4.0).size()>=ceili(race.pack.rivals.size()*0.8))
		check("dedicated launch executed",race.pack.rivals.all(func(m): return m.bot.launch_ticks>0))
		await _secs(5.0)
		check("all starters begin predictive planning",race.pack.rivals.all(func(m): return m.bot.plans>0))
		check("profile records physics, planning and rigs",Game.race_profile.totals.has("planning") and Game.race_profile.totals.has("collision") and Game.race_profile.totals.has("rig") and Game.race_profile.totals.has("tracking"))
		print(Game.race_profile.summary())
	print("PHASE 2 PROBE: ",fails," failures")
	get_tree().quit(1 if fails else 0)
