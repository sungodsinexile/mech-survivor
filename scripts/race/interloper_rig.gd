extends Node3D
## Drives the Interloper between attacks, and picks its pose all the time.
##
## It is a machine with its own speed and weight, not something hung off the player. Every couple of
## seconds it chooses a MOVE. A move says where it would like to be, and the steering gets it there as
## fast as its weight allows, round the wrecks. So it gets left behind by a boost, overshoots when you
## brake, and runs wide. All distances are in road_way terms: along the road the way the chase is
## going, and metres to the right of the middle.
## The rams themselves are in ram_sequence.gd. The sideswipe is here.
const Sequence = preload("res://scripts/race/ram_sequence.gd")
const RoadWay = preload("res://scripts/race/road_way.gd")
enum Move { PACE, WIDE, LEAD, CROSS, DROP, SWIPE }
## Seconds each lasts, and how often it is picked.
const MOVES := {
	Move.PACE: [1.1, 2.1, 2.6],     # alongside
	Move.WIDE: [1.3, 2.2, 1.8],     # swings out to the far lanes
	Move.LEAD: [1.8, 3.0, 2.2],     # surges ahead and turns to look at you
	Move.CROSS: [2.6, 3.4, 2.4],    # cuts across your bow to the other side
	Move.DROP: [1.0, 1.6, 1.0],     # falls in behind your shoulder
	Move.SWIPE: [2.6, 2.6, 3.0],    # rears a blade, then swings it across at you
}
const HALF := 17.0            ## half its width with the blades out
const SHUT := 9.0             ## and with them folded
const LONG := 15.0            ## half its length
const GRIP := 52.0            ## how hard it can change direction sideways, m/s²
const DRIFT := 34.0           ## fastest it travels sideways
const WINDUP := 0.7           ## blade up before a sideswipe: the warning
var model := InterloperModel.new()
var muzzle: Node3D
var move := Move.PACE
var clock := 0.0              ## left in this move
var age := 0.0                ## into this move
var wing := -1.0              ## side of the player it is on: -1 left, 1 right
var station := 0.0            ## where it is along the road
var x := 0.0                  ## and across it
var v := 0.0                  ## speed along the road
var u := 0.0                  ## and across it
var lane := 0.0               ## where the steering is heading
var half := HALF              ## half its width right now
var want_half := HALF
var z := 0.0                  ## metres ahead of the player
var yaw := 0.0
var lean := 0.0
var spin := 0.0               ## left of a U-turn
var anchor := 0.0             ## the player's lane, as it last bothered to notice it
var plan_t := 0.0
var waited := 0.0             ## spent getting into place for a sideswipe
var unseen := false
var was_at := 0.0
var heading := 0.0            ## how fast the player is moving sideways
var hurry := false            ## get clear of the player now
var squeezed := 0.0           ## for a moment after the player crowds it, what it hits is the player's doing
var braking := INF            ## fastest it dares go with a wreck in its path
var swiping := false          ## the blade is coming across
var swipe_x := 0.0
var touch := 0.0              ## until it can bump the player again
var fresh := true
var soot := 0.0
var rise := 0.0               ## its height above the road's line, eased over steps and holes
var dice := RandomNumberGenerator.new()

func _ready() -> void:
	add_child(model)
	muzzle = model.part("muzzle")
	reset()

func reset(start_side := 0) -> void:
	wing = -1.0 if start_side == 0 else 1.0
	fresh = true
	move = Move.PACE
	clock = 1.5
	age = 0.0
	u = 0.0
	yaw = 0.0
	lean = 0.0
	spin = 0.0
	half = HALF
	want_half = HALF
	swiping = false
	braking = INF
	plan_t = 0.0
	dice.seed = 7
	model.damage = 0
	model.over = {}
	model.snap("skating")

## Wrecks near `q` as [nearest, furthest, left, right], in road metres.
func _wrecks(way: RoadWay, seq: Sequence, q: float, reach: float) -> Array:
	var found := []
	var at := way.center(q)
	var f := way.forward(q)
	var r := way.lateral_dir(q)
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

func _clear(found: Array, across: float, wide: float, reach: float) -> bool:
	for b: Array in found:
		if b[0] < reach and b[1] > -14.0 and b[2] < across+wide and b[3] > across-wide: return false
	return true

## Which shoulder a ram should wait behind: the nearer one, unless a wreck or the wall is there.
func shoulder(way: RoadWay, seq: Sequence, from: float, lateral: float, pace: float, wide: float) -> float:
	var found := _wrecks(way,seq,from,pace*3.5)
	var limit := way.road_width(from)*0.5-9.0
	for side: float in [wing,-wing]:
		if absf(lateral+side*wide) < limit and _clear(found,lateral+side*wide,10.0,pace*3.0): return side
	return wing if absf(lateral+wing*wide) < limit else -wing

## One tick of driving. `q` and `lateral` are where the player is, `pace` how fast it is going,
## `gap` how far back it likes to sit, `back` how far behind the player the camera is, and `window`
## the seconds until the next ram wants to line up.
func roam(way: RoadWay, seq: Sequence, q: float, lateral: float, pace: float, gap: float, back: float, window: float, busy: bool, dt: float) -> Transform3D:
	var config := seq.config
	var room := config.separation
	var edge := way.road_width(q)*0.5-SHUT-2.0
	if fresh:
		fresh = false
		if not _fits(wing,lateral,edge): wing = -wing
		station = q-gap
		x = lateral+wing*(room+HALF)
		lane = x
		v = pace
		anchor = lateral
		was_at = lateral
		heading = 0.0
	z = station-q
	age += dt
	clock -= dt
	touch -= dt
	squeezed = 1.5 if absf(z) < 25.0 and absf(x-lateral) < half+14.0 else squeezed-dt
	if clock <= 0.0: _choose(config,window,busy)
	# It notices you change lane, a beat late, and only once it is worth the trouble.
	if absf(lateral-anchor) > 11.0: anchor = lerpf(anchor,lateral,1.0-exp(-2.2*dt))
	if absf(x-lateral) > half: wing = signf(x-lateral)
	# Read where you are heading, so it gets out of a closing gap before it is shut in.
	heading = lerpf(heading,clampf((lateral-was_at)/maxf(dt,0.001),-60.0,60.0),1.0-exp(-10.0*dt))
	was_at = lateral
	hurry = false
	if not _fits(wing,lateral+heading*0.8,edge-6.0) and _fits(-wing,lateral,edge):
		# You are against the wall on its side. Level with you it surges ahead and cuts over. From
		# behind it slides straight across, quickly, rather than sit between you and the camera.
		hurry = true
		if z < -12.0: wing = -wing
		elif move != Move.CROSS:
			move = Move.CROSS
			clock = 3.0
			age = 0.3
			_over = -wing
	elif z < -12.0 and z > -back and absf(x-lateral) < half+4.0: hurry = true
	var goal_z := -gap
	var want := anchor+wing*(room+HALF)
	swiping = false
	match move:
		Move.PACE: goal_z += 5.0*sin(age*1.7)
		Move.WIDE:
			goal_z = 14.0
			want += wing*(18.0+12.0*sin(age*1.4))
		Move.LEAD:
			goal_z = 58.0
			if z > 28.0: want = anchor+wing*(20.0+10.0*sin(age*1.3))
		Move.CROSS:
			# Pull clear of your nose first, then swing over.
			goal_z = 50.0
			if z > 32.0 and age > 0.3: want = anchor+_over*(room+HALF)
			if wing == _over and absf(x-lateral) > half+4.0: goal_z = -gap
		Move.DROP:
			goal_z = -36.0
			want = anchor+wing*(room*0.6+HALF)
		Move.SWIPE:
			goal_z = -2.0
			if age < WINDUP:
				want += wing*8.0
				swipe_x = lateral-wing*4.0
				# It has to be beside you to start. If not, think of something else.
				if absf(z+2.0) > 16.0 and waited < 3.0:
					age = 0.0
					waited += dt
					clock = 2.0
				elif absf(z+2.0) > 16.0: clock = 0.0
			elif age < WINDUP+0.65:
				swiping = true
				want = swipe_x
	# Never through you: coming back alongside waits until its own side is clear.
	var inside := absf(x-lateral) < half+4.0
	if inside and z > 20.0 and goal_z < 20.0: goal_z = 36.0
	if inside and z < -24.0 and goal_z > -24.0: goal_z = minf(z,-38.0)
	_steer_plan(way,seq,lateral,want,back,dt)
	# Going back, the road stops where the chase began. It pulls up there and lets you go.
	if way.dir < 0.0: braking = minf(braking,maxf(0.0,sqrt(maxf(0.0,2.0*120.0*(seq.end_s-25.0-station)))))
	_drive(way,q,pace,goal_z,dt)
	return way.place(station,x,yaw+spin,lean)

var _over := 1.0

func _fits(side: float, lateral: float, edge: float) -> bool: return lateral*side+SHUT+5.0 < edge

func _choose(config: RaceMoment, window: float, busy: bool) -> void:
	var was := move
	age = 0.0
	move = Move.PACE
	var bold := config.restlessness
	if window > 1.6 and was != Move.SWIPE:
		var total := 0.0
		var odds := {}
		for m: int in MOVES:
			var weight: float = MOVES[m][2]
			if m != Move.PACE: weight *= bold*2.0
			if m == was: weight *= 0.15
			if m == Move.SWIPE: weight = weight*config.swipe_chance*2.0 if window > 3.0 and not busy and absf(z) < 45.0 else 0.0
			if m == Move.CROSS and window < 3.0: weight = 0.0
			odds[m] = weight
			total += weight
		var pick := dice.randf()*total
		for m: int in odds:
			pick -= odds[m]
			if pick <= 0.0:
				move = m as Move
				break
	clock = dice.randf_range(MOVES[move][0],MOVES[move][1])
	_over = -wing
	waited = 0.0

## Pick a lane that gets near `want` without meeting a wreck, a hole, the wall or the player.
func _steer_plan(way: RoadWay, seq: Sequence, lateral: float, want: float, back: float, dt: float) -> void:
	plan_t -= dt
	if swiping:
		lane = want
		want_half = HALF
		plan_t = 0.0
		braking = INF
		return
	if plan_t > 0.0: return
	plan_t = 0.0 if hurry else 0.1
	var speed := maxf(v,30.0)
	# Out of shot behind the camera it just has to get back.
	unseen = z < -back-12.0
	var found := [] if unseen else _wrecks(way,seq,station,speed*3.4)
	var road := way.road_width(station)*0.5
	var near := z < 24.0 and z > -24.0
	var hiding := z <= -24.0 and z > -back          # it would stand between you and the camera
	var best := INF
	var old := lane
	for wide: float in [HALF,SHUT]:
		var limit := road-wide-2.0
		for i in 48:
			var at := clampf(want,-limit,limit) if i == 0 else -limit+2.0*limit*(i-1)/46.0
			var cost := absf(at-want)+absf(at-old)*0.3+(0.0 if wide == HALF else 14.0)
			if (near or hiding) and (at-lateral)*wing < wide+5.0: cost += 250.0
			for b: Array in found:
				if b[1] < -LONG: continue
				var t: float = maxf(0.0,b[0]-LONG)/speed
				if b[2] < at+wide+4.0 and b[3] > at-wide-4.0: cost += 500.0 if t < 1.2 else (160.0 if t < 2.2 else 50.0)
				# and nothing in the way while it slides over
				if t < 0.15+absf(at-x)/DRIFT and b[2] < maxf(at,x)+wide and b[3] > minf(at,x)-wide: cost += 300.0
			if cost >= best: continue
			for k: float in [0.0,0.6,1.3]:
				if is_nan(way.floor_at(station+speed*k,at)): cost += 60.0
			if cost < best:
				best = cost
				lane = at
				want_half = wide
	# Still pointed at one? Brake, like anybody would.
	braking = INF
	for b: Array in found:
		if b[0] > LONG and b[2] < x+half and b[3] > x-half: braking = minf(braking,maxf(18.0,(b[0]-LONG-6.0)*1.1))

func _drive(way: RoadWay, q: float, pace: float, goal_z: float, dt: float) -> void:
	half = move_toward(half,want_half,dt*18.0)
	var err := q+goal_z-station
	# Left well behind, it opens the engines right up.
	var chase := smoothstep(28.0,75.0,err)
	var aim := minf(pace+clampf(err*0.95,-44.0,44.0)+chase*90.0,braking)
	if unseen: aim = minf(pace+150.0,braking)
	var push := 420.0 if unseen else lerpf(76.0,210.0,chase) if aim > v else (160.0 if z > 75.0 or braking < v else 80.0)
	v = move_toward(v,aim,push*dt)
	station += v*dt
	var grip := 210.0 if swiping else (150.0 if hurry else GRIP)
	var off := lane-x
	var fast := 64.0 if swiping or hurry else DRIFT
	var aim_u := signf(off)*minf(minf(fast,absf(off)*3.0),sqrt(1.3*grip*absf(off)))
	var was := u
	u = move_toward(u,aim_u,grip*dt)
	x += u*dt
	var limit := way.road_width(station)*0.5-half
	if absf(x) > limit:
		x = signf(x)*limit
		u = 0.0
	# Nose into the turn, body thrown out of it.
	yaw = lerpf(yaw,-atan2(u,maxf(absf(v),45.0))*1.7,1.0-exp(-7.0*dt))
	lean = lerpf(lean,clampf(-u*0.006-(u-was)/maxf(dt,0.001)*0.0022,-0.3,0.3),1.0-exp(-8.0*dt))
	spin = move_toward(spin,0.0,dt*2.6)

## Metal on metal: it shoves the player aside and is shoved back. A swinging blade hurts as well.
func bump(race: Race, way: RoadWay, q: float, lateral: float, height: float, config: RaceMoment) -> void:
	if touch > 0.0 or absf(z) > 12.0 or height > 9.0: return
	var off := lateral-x
	if absf(off) > half-1.0: return
	var side := signf(off) if off != 0.0 else -wing
	var m := race.player
	var right := way.lateral_dir(q)
	var at := m.global_position+Vector3.UP
	var fx := MachineFx.of(race)
	touch = 0.5
	if swiping:
		touch = 1.2
		fx.star(at,7.0,Color("ffb35a"),0.16)
		fx.sparks(at,right*side,90,55,0.8,at.y-1.0,0.12)
		Sfx.play("interloper_hit")
		race.director._note(race,"swipe_hit")
		m.take_shove(right*side*30.0,config.swipe_damage)
	else:
		fx.sparks(at,right*side,36,34,0.7,at.y-1.0,0.09)
		Sfx.play("interloper_pass")
		m.take_shove(right*side*15.0,0.0)
	u = -side*12.0

## The player has turned round. It keeps its speed and weight, now backwards, and swings about.
func turn_back(way: RoadWay, lateral: float) -> void:
	station = way.turn(station)
	x = -x
	v = -v
	u = -u
	lane = x
	anchor = lateral
	was_at = lateral
	heading = 0.0
	wing = signf(x-lateral) if x != lateral else 1.0
	yaw = 0.0
	spin = PI*wing
	move = Move.PACE
	clock = 1.6
	age = 0.0
	plan_t = 0.0

## Take a step in the road at the speed a heavy machine would, instead of in one frame.
func settle(way: RoadWay, at: Vector3, q: float, dt: float, cut: bool) -> Vector3:
	var line := way.line(q)
	rise = at.y-line if cut else move_toward(rise,at.y-line,dt*60.0)
	return Vector3(at.x,line+rise,at.z)

## Carry on from wherever an attack or the reveal left it.
func take_over(at: float, across: float, speed: float, lateral: float) -> void:
	model.visible = true
	station = at
	x = across
	lane = across
	v = speed
	u = 0.0
	yaw = 0.0
	lean = 0.0
	spin = 0.0
	anchor = lateral
	was_at = lateral
	heading = 0.0
	swiping = false
	half = SHUT
	fresh = false
	plan_t = 0.0
	touch = 0.6
	move = Move.PACE
	clock = 1.2
	age = 0.0
	if absf(across-lateral) > 3.0: wing = signf(across-lateral)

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
	model.handed = 1.0 if (sequence.across if sequence.busy() else x) < lateral else -1.0
	model.over = {"lids": 1.0} if salvo else {}
	match sequence.phase:
		at.FLANK: model.go(_manner(firing))
		at.TRACK: model.go("shutting" if sequence.time > sequence.tracking*0.3 else "skating")
		at.LOCK, at.CHARGE: model.go("ram")
		at.RETURN: model.go("crashed" if sequence.held else "skating")
		at.DOWN: model.go("crashed" if sequence.time < 0.8 else "beaten")
	# Each wreck leaves it burning harder.
	soot -= dt
	if sequence.hits > 0 and soot <= 0.0 and is_visible_in_tree() and model.visible:
		soot = 0.05
		var fx := MachineFx.of(race)
		var at_fire := model.part("engine_R").global_position
		fx.puff(at_fire,Vector3.UP*6,2.4+sequence.hits*1.1,1.1+sequence.hits*0.25,Color("443946"),MachineFx.SOOT)
		if dice.randf() < 0.3*sequence.hits: fx.puff(at_fire,Vector3.UP*9,1.6+sequence.hits*0.5,0.35,Color("ff8a2a"),MachineFx.BURST)

func _manner(firing: bool) -> String:
	if move == Move.SWIPE and age < WINDUP and absf(z+2.0) < 16.0: return "cocked"
	if half < 13.0: return "shutting"
	if z > 34.0 and move == Move.LEAD: return "facing"
	return "beside" if firing or swiping else "skating"
