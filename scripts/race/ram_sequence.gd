extends RefCounted
## One ram: it drops back to your shoulder and shuts (TRACK), its lamps paint the lane you are in.
## DODGE fixes that lane (LOCK). It rocks back, swerves in from the side and goes straight down
## the lane (CHARGE). Only TRACK reads where the player is. The timeline schedules by station.
enum Phase { FLANK, TRACK, LOCK, CHARGE, RETURN, DOWN }
const REACH := 64.0
const SHOULDER := 31.0        ## metres to the side it waits at
const WINDUP := 0.375         ## share of the dodge time it spends rocking back before it goes
const LANE := 8.0             ## half the painted lane, and half the shut blades
const SIGHT := 260.0          ## how far ahead the lane is painted
var phase := Phase.FLANK
var beats: Array[float] = []
var from_targets := false
var skipped := 0
var next := 0
var hits := 0
var targets: Array[MeshInstance3D] = []
var time := 0.0
var tracking := 0.0
var lane := 0.0
var lane_end := 0.0           ## station where the lane stops: the wreck it would hit
var side_on := -1.0           ## shoulder it waits behind: -1 left, 1 right
var station := 0.0            ## where it is along the road
var across := 0.0             ## and how far from the middle
var speed := 0.0
var launched := 0.0           ## player's station when it went
var from := Vector2.ZERO      ## where TRACK began: metres from the player, and across
var shave := 0.0              ## drift toward a player who is already clear
var held := false             ## stuck in a wreck
var prey: MeshInstance3D      ## the wreck at the end of the lane
var found: MeshInstance3D     ## what _collision last hit
var pull := 0.0               ## once past the player, it drifts to hit that wreck square
var yaw := 0.0
var lean := 0.0
var paint: MeshInstance3D
var wave := ImmediateMesh.new()
var previous_gap := 0.0
var previous_side := 0.0
var previous_height := 0.0
var stagger := false
var overlay: CanvasLayer
var message: Label
var config: RaceMoment
var end_s := 0.0

func begin(race: Race, span: Vector2, settings: RaceMoment) -> void:
	config = settings
	end_s = span.y
	phase = Phase.FLANK
	hits = 0
	from_targets = false
	skipped = 0
	next = 0
	beats.clear()
	targets.clear()
	var roots: Array[Node] = []
	for node in race.get_tree().get_nodes_in_group("ram_target"):
		if not race.course.is_ancestor_of(node): continue
		roots.append(node)
		if node is MeshInstance3D: targets.append(node)
		for mesh in node.find_children("*","MeshInstance3D",true,false):
			targets.append(mesh)
	if not settings.charges_enabled: return
	var data := (race.course as AuthoredCourse).data
	for cue in data.ram_stations:
		if cue > span.x and cue < span.y: beats.append(cue)
	if beats.is_empty() and settings.use_ram_targets:
		for root in roots:
			var front := INF
			for mesh in targets:
				if mesh == root or root.is_ancestor_of(mesh):
					front = minf(front,_front(race.course,span,mesh))
			if front < span.y and front-settings.counter_lead > span.x:
				# Lining up on a bend would swing the boss and its lane off the road.
				if straight(race.course,front-settings.counter_lead-480.0,580.0): beats.append(front-settings.counter_lead)
		from_targets = not beats.is_empty()
	if beats.is_empty():
		for beat in settings.charge_beats:
			if beat > 0 and beat < 1: beats.append(lerpf(span.x,span.y,beat))
	beats.sort()
	if beats.is_empty(): return
	race.player.pursuit_armor_lock = true
	overlay = CanvasLayer.new()
	overlay.layer = 4
	race.add_child(overlay)
	message = Label.new()
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.add_theme_font_override("font",load(RaceHud.FONT_PATH))
	message.add_theme_constant_override("outline_size",6)
	message.add_theme_color_override("font_outline_color",RaceHud.INK)
	overlay.add_child(message)
	message.anchor_right = 1
	message.anchor_top = 0.21
	paint = MeshInstance3D.new()
	paint.name = "RamLane"
	paint.mesh = wave
	paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.set_meta("no_style",true)
	paint.extra_cull_margin = 500
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.vertex_color_use_as_albedo = true
	paint.material_override = ink
	race.add_child(paint)

func clear(race: Race) -> void:
	race.player.pursuit_armor_lock = false
	if is_instance_valid(overlay): overlay.queue_free()
	overlay = null
	if is_instance_valid(paint): paint.queue_free()
	paint = null
	race.player.rig.pursuit_shot = 0.0
	race.player.rig.pursuit_close = 0.0
	targets.clear()
	beats.clear()

func _cue(text: String, color: Color, size := 0.047) -> void:
	message.text = text
	message.add_theme_color_override("font_color",color)
	message.add_theme_font_size_override("font_size",roundi(message.get_viewport_rect().size.y*size))

## True if the road hardly turns over the next stretch. Also false where swapped handles make
## the centre line double back on itself, which a racer never sees but the boss would follow.
static func straight(c: Course, s: float, reach: float) -> bool:
	var ahead := c.forward(maxf(0,s)).slide(Vector3.UP).normalized()
	for i in ceili(reach/25.0):
		if c.forward(maxf(0,s+25.0*(i+1))).slide(Vector3.UP).normalized().dot(ahead) < 0.985: return false
	return true

## Height of the road under one lane. NAN where the road is broken away and there is only the drop.
static func floor_at(c: Course, s: float, offset: float) -> float:
	var road := c as AuthoredCourse
	if road == null or road.data.version == 1 or road.ground == null: return c.center(s).y
	var lowest := road.pos[road.idx(s)].y-40.0
	for near: float in [0.0,-6.0,6.0]:
		var y := road._floor_y(s,offset+near)
		if not is_nan(y) and y > lowest: return y
	return NAN

## A point on that lane. Over a hole it carries on level with the road's own line.
static func footing(c: Course, s: float, offset: float) -> Vector3:
	var at := c.center(s)+c.lateral_dir(s)*offset
	var y := floor_at(c,s,offset)
	at.y = c.pos[c.idx(s)].y-6.0 if is_nan(y) else y
	return at

## Standing on the road at a station, a distance from the middle, turned and leaning.
func place(c: Course, s: float, offset: float, turn := 0.0, roll := 0.0) -> Transform3D:
	var at := footing(c,s,offset)
	return Transform3D(Basis.looking_at(c.forward(s))*Basis(Vector3.UP,turn)*Basis(Vector3.BACK,roll),at)

# Sweep from shin to chest. Use identical bounds for scheduling and actual hits.
# The box turns with the wreck. A road-aligned box would put corners far out over open road.
func _hit_wreck(mesh: MeshInstance3D, a: Vector3, b: Vector3) -> Variant:
	var size := mesh.global_basis.get_scale()
	var frame := Transform3D(mesh.global_basis.orthonormalized(),mesh.global_position)
	var box := mesh.get_aabb()
	box = AABB(box.position*size,box.size*size).grow(config.counter_margin)
	box = AABB(box.position-Vector3.UP*5.0,box.size+Vector3.UP*5.0)
	var back := frame.affine_inverse()
	var hit: Variant = box.intersects_segment(back*a,back*b)
	return null if hit == null else frame*(hit as Vector3)

# Find the near face on a drivable line through this car, ignoring its export pivot.
# Only done when entering the chase. Test the road floor even on open-ground spans.
func _front(c: Course, span: Vector2, mesh: MeshInstance3D) -> float:
	if not mesh.mesh or not mesh.is_visible_in_tree(): return INF
	var box := (mesh.global_transform*mesh.get_aabb()).grow(config.counter_margin)
	var center := box.get_center()
	var radius := box.size.length()*0.5+10.0
	var best := INF
	var station_s := span.x
	for i in range(c.idx(span.x),c.idx(span.y)+1,6):
		var dist := c.pos[i].distance_squared_to(center)
		if dist < best:
			best = dist
			station_s = c.s_of[i]
	var half := maxf(0,c.road_width(station_s)*0.5-2.0)
	var offset := clampf((center-c.center(station_s)).dot(c.lateral_dir(station_s)),-half,half)
	var start := maxf(span.x,station_s-radius)
	var finish := minf(span.y,station_s+radius)
	var a := footing(c,start,offset)+Vector3.UP*1.6
	while start < finish:
		var stop := minf(start+5.0,finish)
		var b := footing(c,stop,offset)+Vector3.UP*1.6
		var hit: Variant = _hit_wreck(mesh,a,b)
		if hit != null:
			return lerpf(start,stop,clampf(a.distance_to(hit)/maxf(0.001,a.distance_to(b)),0,1))
		start = stop
		a = b
	return INF

func _collision(a: Vector3, b: Vector3) -> Variant:
	var nearest: Variant = null
	found = null
	for target in targets:
		if not is_instance_valid(target) or not target.mesh or not target.is_visible_in_tree(): continue
		var hit: Variant = _hit_wreck(target,a,b)
		if hit != null and (nearest == null or a.distance_squared_to(hit)<a.distance_squared_to(nearest)):
			nearest = hit
			found = target
	return nearest

func _recover(crashed: bool) -> void:
	stagger = crashed
	held = crashed
	time = 0
	phase = Phase.RETURN

## Chevrons on the road, from just behind the player to the wreck at the end of the lane.
func _paint_lane(c: Course, s: float, grow: float) -> void:
	wave.clear_surfaces()
	paint.visible = grow > 0.01
	if not paint.visible: return
	var start := maxf(s-95.0,station+12.0) if phase == Phase.CHARGE else s-lerpf(10.0,95.0,grow)
	start = maxf(0.0,start)
	var stop := lerpf(start,lane_end,grow)
	if stop-start < 2.0: return
	var color := Color(1.0,0.72,0.2,0.8) if phase == Phase.TRACK else Color(1.0,0.16,0.07,0.95)
	wave.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(points: Array) -> void:
		for i: int in [0,1,2,0,2,3]:
			var p: Vector2 = points[i]
			wave.surface_set_color(color)
			wave.surface_add_vertex(footing(c,p.y,lane+p.x)+Vector3.UP*0.45)
	var k := start
	while k < stop:
		var e := minf(k+10.0,stop)
		for w: float in [-LANE,LANE-1.2]: quad.call([Vector2(w,k),Vector2(w,e),Vector2(w+1.2,e),Vector2(w+1.2,k)])
		k = e
	k = ceilf(start/20.0)*20.0
	while k+10.0 < stop:
		for x: float in [-6.0,6.0]: quad.call([Vector2(x,k),Vector2(0,k+7.0),Vector2(0,k+10.0),Vector2(x,k+3.0)])
		k += 20.0
	wave.surface_end()

## The first wreck down this lane, or as far as the lane is painted.
func _lane_stop(c: Course, s: float) -> float:
	prey = null
	var k := s
	while k < minf(s+SIGHT,end_s):
		var e := minf(k+20.0,end_s)
		var a := footing(c,k,lane)+Vector3.UP*1.6
		var b := footing(c,e,lane)+Vector3.UP*1.6
		var hit: Variant = _collision(a,b)
		if hit != null:
			prey = found
			return lerpf(k,e,a.distance_to(hit)/maxf(0.001,a.distance_to(b)))
		if e <= k: break
		k = e
	return minf(s+SIGHT,end_s)

## `rig` is where the body would be between attacks. It answers questions about free road.
func tick(race: Race, actor: Node3D, flank: Transform3D, dt: float, rig: Node3D = null) -> void:
	if beats.is_empty(): return
	if phase == Phase.DOWN:
		time += dt
		actor.global_transform = place(race.course,station,across,yaw)
		if time > 5.0: actor.hide()
		return
	var m := race.player
	var c := race.course
	var s := m.progress_s
	var side := (m.global_position-c.center(s)).dot(c.lateral_dir(s))
	var height := m.global_position.y-footing(c,s,side).y
	var pace := maxf(0,m.velocity.dot(c.forward(s)))
	var warn := config.tracking_seconds + config.dodge_seconds
	var fx := MachineFx.of(race)
	# It reaches the player at closing speed after `run` seconds, so this is how far back it waits.
	var run := config.dodge_seconds*(1.0-WINDUP)
	var wait := minf(config.closing_speed*run/1.5,config.lineup_distance)
	# Starting nearer, it holds back longer and lunges harder. Same arrival time, same passing speed.
	var lunge := config.closing_speed*run/maxf(1.0,wait)
	var view := m.rig
	time += dt
	match phase:
		Phase.FLANK:
			view.pursuit_shot = move_toward(view.pursuit_shot,0.0,dt*1.4)
			view.pursuit_close = move_toward(view.pursuit_close,0.0,dt*1.4)
			# A dense cluster must never turn into a surprise lock after recovery.
			var earliest := s+pace*maxf(0,warn-2.0*dt) if from_targets else s
			while next < beats.size() and beats[next] <= earliest:
				if from_targets:
					skipped += 1
					race.director._note(race,"ram_skipped")
				next += 1
			if next >= beats.size() or s+pace*warn < beats[next]: return
			# A previous pass may have run long. Shorten tracking, never the dodge window.
			tracking = clampf((beats[next]-s)/maxf(1,pace)-config.dodge_seconds,0.3,config.tracking_seconds)
			next += 1
			time = 0
			phase = Phase.TRACK
			side_on = rig.shoulder(c,self,s-wait,side,pace,SHOULDER)
			from = Vector2(rig.station-s,rig.x)
			view.pursuit_side = -side_on
			_cue("TARGETING",Color("ffd568"))
			Sfx.play("interloper_track")
			race.director._note(race,"ram_tracking")
		Phase.TRACK:
			var t := clampf(time/tracking,0,1)
			var e := smoothstep(0,0.68,t)
			lane = side
			# Changing shoulder happens behind the camera.
			var dip := 45.0*sin(PI*e) if signf(from.y-side) != side_on else 0.0
			station = maxf(0,s+lerpf(from.x,-wait+3.0,e)-dip)
			across = lerpf(from.y,lane+side_on*SHOULDER,e)
			yaw = side_on*0.34*smoothstep(0.45,0.95,t)
			lean = 0.0
			actor.global_transform = place(c,station,across,yaw)
			view.pursuit_shot = smoothstep(0.05,0.66,t)
			lane_end = _lane_stop(c,s)
			_paint_lane(c,s,smoothstep(0.5,0.72,t))
			if time >= tracking:
				phase = Phase.LOCK
				time = 0
				_cue("DODGE!",Color("ff582d"),0.078)
				Sfx.play("interloper_dodge")
				race.director._note(race,"ram_commit")
		Phase.LOCK:
			var t := clampf(time/(config.dodge_seconds*WINDUP),0,1)
			station = maxf(0,s-wait+3.0-3.0*smoothstep(0,1,t))
			across = lane+side_on*(SHOULDER+1.5*smoothstep(0,1,t))
			actor.global_transform = place(c,station,across,yaw)
			view.pursuit_shot = 1.0
			_paint_lane(c,s,1.0)
			if t >= 1:
				speed = pace
				launched = s
				previous_gap = station-s
				previous_side = side
				previous_height = height
				shave = 0
				pull = 0
				time = 0
				phase = Phase.CHARGE
				Sfx.play("interloper_charge")
		Phase.CHARGE:
			var old := station
			var old_x := across
			var u := time/run
			# Speeds up all the way in, then keeps the speed it had at the pass.
			station = launched+speed*time+(-wait*(1.0-pow(u,lunge)) if u < 1.0 else config.closing_speed*(time-run))
			station = clampf(station,old,end_s)
			var gap := station-s
			# A player who is well clear still gets a close shave.
			var away := side-lane
			var spare := clampf(absf(away)-LANE-5.0,0.0,5.0)*signf(away)
			shave = move_toward(shave,spare if gap < 4.0 else 0.0,dt*16.0)
			if gap > 5.0 and is_instance_valid(prey):
				var middle := (prey.global_transform*prey.get_aabb()).get_center()
				pull = move_toward(pull,clampf((middle-c.center(station)).dot(c.lateral_dir(station))-lane,-14.0,14.0),dt*45.0)
			across = lane+side_on*(SHOULDER+1.5)*(1.0-smoothstep(0.0,0.72,u))+shave+pull
			yaw = side_on*(0.34*(1.0-smoothstep(0.36,0.8,u))+0.22*smoothstep(0.0,0.2,u)*(1.0-smoothstep(0.34,0.66,u)))
			lean = -side_on*(0.16*smoothstep(0.0,0.27,u)*(1.0-smoothstep(0.47,0.8,u))-0.07*smoothstep(0.53,0.73,u)*(1.0-smoothstep(0.73,1.0,u)))
			view.pursuit_shot = 1.0
			view.pursuit_close = smoothstep(0.0,0.87,u)
			var pass_player := previous_gap < 0 and gap >= 0
			var fraction := -previous_gap/(gap-previous_gap) if pass_player else 1.0
			var miss := absf(lerpf(previous_side,side,fraction)-lerpf(old_x,across,fraction))
			var strike := pass_player and miss < config.hit_width*0.5 and lerpf(previous_height,height,fraction) < 7.0
			var stop := lerpf(old,station,fraction) if strike else station
			var stop_x := lerpf(old_x,across,fraction) if strike else across
			var a := footing(c,old,old_x)+Vector3.UP*1.6
			var b := footing(c,stop,stop_x)+Vector3.UP*1.6
			var hit: Variant = _collision(a,b)
			if pass_player and not strike:
				view.add_shake(0.55*clampf(1.0-(miss-LANE)/14.0,0.15,1.0))
				Sfx.play("interloper_pass")
			previous_gap = gap
			previous_side = side
			previous_height = height
			_paint_lane(c,s,1.0 if hit == null and not strike and station < lane_end else 0.0)
			if hit != null:
				hits += 1
				# Its nose is against the wreck, not inside it.
				station = maxf(0.0,lerpf(old,stop,a.distance_to(hit)/maxf(0.001,a.distance_to(b)))-12.0)
				across = stop_x
				_cue("DISABLED" if hits >= config.hits_to_disable else "IMPACT  %d / %d" % [hits,config.hits_to_disable],RaceHud.PAPER)
				fx.crash(hit,Vector3.UP,c.forward(stop)*(speed+config.closing_speed),true,Color.ORANGE,hit.y-1)
				for i in 3: fx.sparks(hit+Vector3.UP*(3.0+i*3.0),-c.forward(stop),16,45,1.4,hit.y-1.6)
				Sfx.play("interloper_counter")
				m.rig.add_shake(0.5)
				race.director._note(race,"ram_counter")
				if hits >= config.hits_to_disable: Sfx.play("interloper_disabled")
				_recover(true)
			elif strike:
				_cue("HIT" if miss < config.hit_width*0.35 else "GRAZE",Color.ORANGE_RED)
				fx.hit(b,-c.forward(stop),1.0,Color.ORANGE,b.y-1.6)
				Sfx.play("interloper_hit")
				race.director._note(race,"ram_hit")
				_recover(false)
				m.take_ram(config.ram_damage*(1.0 if miss < config.hit_width*0.35 else 0.5),c.forward(stop))
			elif gap > REACH or time > run+1.25 or station >= end_s:
				_cue("",RaceHud.PAPER)
				race.director._note(race,"ram_miss")
				_recover(false)
			actor.global_transform = place(c,station,across,yaw,lean)
		Phase.RETURN:
			view.pursuit_shot = move_toward(view.pursuit_shot,0.0,dt*1.4)
			view.pursuit_close = move_toward(view.pursuit_close,0.0,dt*1.4)
			_paint_lane(c,s,0.0)
			if held:
				# Stuck in the wreck until it is out of shot behind the camera. Then it gives chase.
				actor.global_transform = place(c,station,across,yaw-side_on*0.35*smoothstep(0,0.3,time))
				if hits >= config.hits_to_disable:
					if time < 1.0: return
					# It stays where it fell.
					phase = Phase.DOWN
					time = 0
					yaw -= side_on*0.35
					message.text = ""
					m.pursuit_armor_lock = false
					race.director._note(race,"ram_disabled")
					return
				if s-station < view.back_now+30.0 and time < 2.4: return
				held = false
				time = 0
				rig.take_over(rig.beside,station,across,side)
				return
			actor.global_transform = flank
			if time >= config.recovery_seconds:
				message.text = ""
				phase = Phase.FLANK
