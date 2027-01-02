extends Node3D
## Puts the Interloper's body on the road beside the player and picks its pose.
## The parent is the gameplay transform. Nothing here starts an attack: see ram_sequence.gd.
const Sequence = preload("res://scripts/race/ram_sequence.gd")
const HALF := 17.0            ## half its width with the blades out
const TAIL := 80.0            ## it drops this far back, behind the camera, to change sides
var model := InterloperModel.new()
var muzzle: Node3D
var wing := -1.0              ## side it is on now: -1 left, 1 right
var intended := -1.0          ## side it wants
var spot := 30.0              ## sideways distance it has settled on, clear of wrecks
var lag := 0.0                ## metres ahead of (+) or behind (-) its place beside the player
var x := 0.0                  ## distance from the middle of the road
var lag_v := 0.0
var x_v := 0.0
var fresh := true
var beside := 0.0             ## station of its place beside the player, this tick
var station := 0.0            ## where flank_pose last put it along the road
var soot := 0.0

func _ready() -> void:
	add_child(model)
	muzzle = model.part("muzzle")
	reset()

func reset(start_side := 0) -> void:
	wing = -1.0 if start_side == 0 else 1.0
	intended = wing
	fresh = true
	lag = 0.0
	lag_v = 0.0
	x_v = 0.0
	model.damage = 0
	model.over = {}
	model.snap("skating")

## Wrecks near `station` as [nearest, furthest, left, right], in road metres.
func _wrecks(c: Course, seq: Sequence, station: float, reach: float) -> Array:
	var found := []
	var at := c.center(station)
	var f := c.forward(station)
	var r := c.lateral_dir(station)
	for car in seq.targets:
		if not is_instance_valid(car) or not car.mesh or not car.is_visible_in_tree(): continue
		var size := car.get_aabb().size.length()*car.global_basis.get_scale().length()
		if car.global_position.distance_to(at) > reach+size: continue
		var b := [INF,-INF,INF,-INF]
		for i in 8:
			var p: Vector3 = car.global_transform*car.get_aabb().get_endpoint(i)-at
			b = [minf(b[0],p.dot(f)),maxf(b[1],p.dot(f)),minf(b[2],p.dot(r)),maxf(b[3],p.dot(r))]
		found.append(b)
	return found

func _clear(found: Array, lane: float, half: float, reach: float) -> bool:
	for b: Array in found:
		if b[0] < reach and b[1] > -14.0 and b[2] < lane+half and b[3] > lane-half: return false
	return true

## Which shoulder a ram should wait behind: the nearer one, unless a wreck or the wall is there.
func shoulder(c: Course, seq: Sequence, from: float, lateral: float, pace: float, wide: float) -> float:
	var found := _wrecks(c,seq,from,pace*3.5)
	var limit := c.road_width(from)*0.5-9.0
	for side: float in [wing,-wing]:
		if absf(lateral+side*wide) < limit and _clear(found,lateral+side*wide,10.0,pace*3.0): return side
	return wing if absf(lateral+wing*wide) < limit else -wing

## Its place on the road between attacks. It cannot fly, so it picks a gap between the wrecks.
## With no gap beside the player, or on a bend, it waits behind the camera until there is one.
func flank_pose(course: Course, seq: Sequence, by: float, lateral: float, speed: float, elapsed: float, dt: float) -> Transform3D:
	var gap := seq.config.separation
	var reach := maxf(60.0,speed*1.4)
	var found := _wrecks(course,seq,by,reach)
	var limit := course.road_width(by)*0.5-HALF
	var best := INF
	var goal := Vector2(intended,0.0)
	var turning := not Sequence.straight(course,by-100.0,300.0)
	for side: float in [-1.0,1.0]:
		if turning: break
		for out: float in [0.0,8.0,16.0,26.0,38.0,-6.0]:
			var lane := lateral+side*(gap+out)
			if absf(lane) > limit or not _clear(found,lane,HALF,reach): continue
			# staying put is cheap, changing sides is not
			var cost := absf(out)+(45.0 if side != wing else 0.0)+absf(gap+out-spot)*0.3
			if cost < best:
				best = cost
				goal = Vector2(side,gap+out)
	var hidden := best == INF
	if not hidden:
		intended = goal.x
		spot = goal.y
	var crossing := intended != wing
	var back := -TAIL if hidden or crossing else 0.0
	if fresh:
		fresh = false
		x = lateral+intended*spot
		wing = intended
		lag = back
	if crossing and lag < -TAIL*0.7 and signf(x-lateral) == intended: wing = intended
	# Never cut across between the camera and the player.
	var aim_x := lateral+intended*spot
	if hidden or (crossing and lag > -TAIL*0.7 and signf(x-lateral) != intended): aim_x = lateral+wing*spot
	# Out of shot and with no clean road to stand on.
	model.visible = not (turning and lag < -TAIL*0.6)
	var a := _ease(lag,lag_v,back,2.6,dt)
	lag = a.x
	lag_v = a.y
	# Swing wide while coming past the camera.
	if lag < -25.0: aim_x = clampf(aim_x+signf(aim_x-lateral)*10.0,-limit,limit)
	a = _ease(x,x_v,aim_x,2.8,dt)
	x = a.x
	x_v = clampf(a.y,-70.0,70.0)
	return seq.place(course,by+lag,x,clampf(-x_v*0.008,-0.3,0.3),0.0)

static func _ease(now: float, vel: float, goal: float, w: float, dt: float) -> Vector2:
	var off := now-goal
	var push := (vel+off*w)*dt
	var fade := exp(-w*dt)
	return Vector2(goal+(off+push)*fade,(vel-push*w)*fade)

## After an attack, carry on from wherever the attack left it.
func take_over(by: float, from_s: float, from_x: float, lateral: float) -> void:
	model.visible = true
	lag = from_s-by
	x = from_x
	lag_v = 0.0
	x_v = 0.0
	fresh = false
	if absf(from_x-lateral) > 3.0:
		wing = signf(from_x-lateral)
		intended = wing

## Playing its part in the reveal. The cinematic says which pose.
func act(pose: String, cut := false) -> void:
	model.visible = true
	model.handed = 1.0
	model.over = {}
	if not model.POSES.has(pose): return
	if cut: model.snap(pose)
	else: model.go(pose)

func drive(race: Race, sequence: Sequence, lateral: float, firing: bool, salvo: bool, dt: float) -> void:
	var at := Sequence.Phase
	model.damage = sequence.hits
	if sequence.phase != at.FLANK and sequence.phase != at.RETURN: model.visible = true
	model.handed = 1.0 if x < lateral else -1.0
	model.over = {"lids": 1.0} if salvo else {}
	match sequence.phase:
		at.FLANK: model.go("beside" if firing else "skating")
		at.TRACK: model.go("shutting" if sequence.time > sequence.tracking*0.3 else "skating")
		at.LOCK, at.CHARGE: model.go("ram")
		at.RETURN: model.go("crashed" if sequence.held else "skating")
		at.DOWN: model.go("crashed" if sequence.time < 0.8 else "beaten")
	soot -= dt
	if sequence.hits > 1 and soot <= 0.0 and is_visible_in_tree():
		soot = 0.05
		MachineFx.of(race).puff(model.part("nozzle_R").global_position,Vector3.UP*4,3,1.2,Color("443946"),MachineFx.SOOT)
