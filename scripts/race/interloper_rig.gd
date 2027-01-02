extends Node3D
## Puts the Interloper's body on the road beside the player and picks its pose.
## The parent is the gameplay transform. Nothing here starts an attack: see ram_sequence.gd.
const Sequence = preload("res://scripts/race/ram_sequence.gd")
const HALF := 17.0            ## half its width with the blades out
const SHUT := 9.0             ## and with them folded
const LONG := 15.0            ## half its length
const AHEAD := 46.0           ## how far in front of the player it cuts across
var model := InterloperModel.new()
var muzzle: Node3D
var wing := -1.0              ## side it is on now: -1 left, 1 right
var intended := -1.0          ## side it wants
var spot := 30.0              ## sideways distance it has settled on, clear of wrecks
var lag := 0.0                ## metres ahead of (+) or behind (-) its place beside the player
var x := 0.0                  ## distance from the middle of the road
var lag_v := 0.0
var x_v := 0.0
var half := HALF              ## half its width right now
var fresh := true
var beside := 0.0             ## station of its place beside the player, this tick
var station := 0.0            ## where flank_pose last put it along the road
var soot := 0.0
var rise := 0.0               ## its height above the road's line, eased over steps and holes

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
	half = HALF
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

## Its place on the road between attacks: beside the player, in shot. It cannot fly, so it picks a
## gap between the wrecks, and folds its blades for a tight one. To change sides it pulls ahead and
## cuts across in front, where it never hides the racer. `gap` is how far behind the player its place
## is and `back` is how far behind the player the camera is.
func flank_pose(course: Course, seq: Sequence, by: float, lateral: float, speed: float, gap: float, back: float, dt: float) -> Transform3D:
	var room := seq.config.separation
	var reach := maxf(60.0,speed*1.4)
	var found := _wrecks(course,seq,by,reach+AHEAD)
	var road := course.road_width(by)*0.5
	var ahead := lag-gap
	var behind := ahead < -back-LONG          # out of shot, behind the camera
	var best := INF
	var goal := Vector3(intended,spot,half)
	for side: float in [-1.0,1.0]:
		if side != wing and not behind and not _way_over(found,lateral,reach): continue
		for wide: float in [HALF,SHUT]:
			for out: float in [0.0,6.0,14.0,24.0,36.0,50.0,70.0,90.0]:
				var lane := lateral+side*(room+wide+out)
				if absf(lane) > road-wide or not _clear(found,lane,wide,speed*0.6): continue
				# staying put is cheap, changing sides or folding up is not
				var cost := out+(45.0 if side != wing else 0.0)+(15.0 if wide < HALF else 0.0)+absf(room+wide+out-spot)*0.3
				if not _clear(found,lane,wide,reach): cost += 55.0
				for k: float in [0.0,0.5,1.0]:
					if is_nan(Sequence.floor_at(course,by+reach*k,lane)): cost += 60.0
				if cost < best:
					best = cost
					goal = Vector3(side,room+wide+out,wide)
	var boxed := best == INF
	if not boxed:
		intended = goal.x
		spot = goal.y
	half = move_toward(half,goal.z,dt*16.0)
	if fresh:
		fresh = false
		x = lateral+intended*spot
		wing = intended
		lag = 0.0
		ahead = -gap
	var crossing := intended != wing
	var rest := 0.0
	var aim_x := lateral+intended*spot
	if boxed:
		# No clean road on either side. Drop back out of shot until there is.
		rest = gap-back-LONG*2.0
		aim_x = lateral+wing*spot
	elif crossing and not behind:
		rest = gap+AHEAD
		if ahead < AHEAD*0.72: aim_x = lateral+wing*spot
	elif ahead < -LONG*2.0 and (x-lateral)*intended < half+2.0:
		# Coming back from behind the camera: get onto its own side before passing it.
		rest = gap-back-LONG*2.0
	if (x-lateral)*intended > half: wing = intended
	var a := _ease(lag,lag_v,rest,2.6,dt)
	lag = a.x
	lag_v = a.y
	a = _ease(x,x_v,aim_x,2.8,dt)
	x = a.x
	x_v = clampf(a.y,-70.0,70.0)
	# Steer into it and it gives ground at once, so it is never on top of you.
	var least := half+minf(room,5.0)
	if not boxed and absf(ahead) < AHEAD*0.7 and (x-lateral)*wing < least:
		x = move_toward(x,lateral+wing*least,dt*70.0)
		if x_v*wing < 0.0: x_v = 0.0
	return seq.place(course,by+lag,x,clampf(-x_v*0.008,-0.3,0.3),0.0)

## Take a step in the road at the speed a heavy machine would, instead of in one frame.
func settle(course: Course, at: Vector3, s: float, dt: float, cut: bool) -> Vector3:
	var line := course.pos[course.idx(s)].y
	rise = at.y-line if cut else move_toward(rise,at.y-line,dt*60.0)
	return Vector3(at.x,line+rise,at.z)

## Is the road just ahead of the player free of wrecks, so it can cut across?
func _way_over(found: Array, lateral: float, reach: float) -> bool:
	for b: Array in found:
		if b[0] < reach+AHEAD and b[1] > 0.0 and absf((b[2]+b[3])*0.5-lateral) < 45.0: return false
	return true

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
	if sequence.phase != at.FLANK and sequence.phase != at.RETURN: half = move_toward(half,SHUT,dt*16.0)
	model.handed = 1.0 if x < lateral else -1.0
	model.over = {"lids": 1.0} if salvo else {}
	match sequence.phase:
		at.FLANK: model.go("shutting" if half < 13.0 else ("beside" if firing else "skating"))
		at.TRACK: model.go("shutting" if sequence.time > sequence.tracking*0.3 else "skating")
		at.LOCK, at.CHARGE: model.go("ram")
		at.RETURN: model.go("crashed" if sequence.held else "skating")
		at.DOWN: model.go("crashed" if sequence.time < 0.8 else "beaten")
	soot -= dt
	if sequence.hits > 1 and soot <= 0.0 and is_visible_in_tree():
		soot = 0.05
		MachineFx.of(race).puff(model.part("nozzle_R").global_position,Vector3.UP*4,3,1.2,Color("443946"),MachineFx.SOOT)
