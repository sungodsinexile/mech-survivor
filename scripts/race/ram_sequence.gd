extends RefCounted
## The timeline schedules intercepts by station. Only TRACK reads player lateral
## position. Once committed, the machine follows that lane over the road profile.
enum Phase { FLANK, TRACK, LOCK, CHARGE, RETURN, DOWN }
const GAP := 15.0
const REACH := 64.0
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
var station := 0.0
var speed := 0.0
var previous_gap := 0.0
var previous_side := 0.0
var previous_height := 0.0
var stagger := false
var start_pose: Transform3D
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
				beats.append(front-settings.counter_lead)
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

func clear(race: Race) -> void:
	race.player.pursuit_armor_lock = false
	if is_instance_valid(overlay): overlay.queue_free()
	overlay = null
	targets.clear()
	beats.clear()

func _cue(text: String, color: Color, size := 0.047) -> void:
	message.text = text
	message.add_theme_color_override("font_color",color)
	message.add_theme_font_size_override("font_size",roundi(message.get_viewport_rect().size.y*size))

func _pose(c: Course, s: float, offset: float, height: float, pitch: float) -> Transform3D:
	var at := c.center(s) + c.lateral_dir(s)*offset + Vector3.UP*height
	var basis := Basis.looking_at(c.forward(s)) * Basis(Vector3.RIGHT,pitch)
	# Pivot around the chest as the machine pitches into a dive.
	return Transform3D(basis,at + (Vector3.UP-basis.y)*5.0)

# Sweep from shin to chest. Use identical bounds for scheduling and actual hits.
func _bounds(mesh: MeshInstance3D) -> AABB:
	var box := (mesh.global_transform*mesh.get_aabb()).grow(config.counter_margin)
	return AABB(box.position-Vector3.UP*5.0,box.size+Vector3.UP*5.0)

# Find the near face on a drivable line through this car, ignoring its export pivot.
# Only done when entering the chase. Test the road floor even on open-ground spans.
func _front(c: Course, span: Vector2, mesh: MeshInstance3D) -> float:
	if not mesh.mesh or not mesh.is_visible_in_tree(): return INF
	var box := _bounds(mesh)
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
	var a := c.center(start)+c.lateral_dir(start)*offset+Vector3.UP*1.6
	while start < finish:
		var stop := minf(start+5.0,finish)
		var b := c.center(stop)+c.lateral_dir(stop)*offset+Vector3.UP*1.6
		var hit: Variant = box.intersects_segment(a,b)
		if hit != null:
			return lerpf(start,stop,clampf(a.distance_to(hit)/maxf(0.001,a.distance_to(b)),0,1))
		start = stop
		a = b
	return INF

func _collision(a: Vector3, b: Vector3) -> Variant:
	var nearest: Variant = null
	for target in targets:
		if not is_instance_valid(target) or not target.mesh or not target.is_visible_in_tree(): continue
		var hit: Variant = _bounds(target).intersects_segment(a,b)
		if hit != null and (nearest == null or a.distance_squared_to(hit)<a.distance_squared_to(nearest)):
			nearest = hit
	return nearest

func _recover(actor: Node3D, crashed: bool) -> void:
	start_pose = actor.global_transform
	stagger = crashed
	time = 0
	phase = Phase.RETURN

func tick(race: Race, actor: Node3D, flank: Transform3D, dt: float) -> void:
	if beats.is_empty() or phase == Phase.DOWN: return
	var m := race.player
	var c := race.course
	var s := m.progress_s
	var side := (m.global_position-c.center(s)).dot(c.lateral_dir(s))
	var height := m.global_position.y-c.center(s).y
	var pace := maxf(0,m.velocity.dot(c.forward(s)))
	var warn := config.tracking_seconds + config.dodge_seconds
	var fx := MachineFx.of(race)
	time += dt
	match phase:
		Phase.FLANK:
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
			_cue("TARGETING",Color("ffd568"))
			Sfx.play("interloper_track")
			race.director._note(race,"ram_tracking")
		Phase.TRACK:
			var t := smoothstep(0,tracking,time)
			lane = side
			actor.global_transform = flank.interpolate_with(_pose(c,s-GAP,lane,8,-0.45),t)
			if time >= tracking:
				phase = Phase.LOCK
				time = 0
				_cue("DODGE!",Color("ff582d"),0.078)
				Sfx.play("interloper_dodge")
				fx.star(actor.global_position+Vector3.UP*7,5.0,Color.ORANGE)
				race.director._note(race,"ram_commit")
		Phase.LOCK:
			var delay := maxf(0,config.dodge_seconds-GAP/config.closing_speed)
			station = maxf(0,s-GAP)
			actor.global_transform = _pose(c,station,lane,8,-0.45)
			if time >= delay:
				speed = pace+config.closing_speed
				previous_gap = station-s
				previous_side = side
				previous_height = height
				time = 0
				phase = Phase.CHARGE
				Sfx.play("interloper_charge")
		Phase.CHARGE:
			var old := station
			station = minf(end_s,station+speed*dt)
			var gap := station-s
			var pass_player := previous_gap < 0 and gap >= 0
			var fraction := -previous_gap/(gap-previous_gap) if pass_player else 1.0
			var miss := absf(lerpf(previous_side,side,fraction)-lane)
			var strike := pass_player and miss < 4.0 and lerpf(previous_height,height,fraction) < 7.0
			var stop := lerpf(old,station,fraction) if strike else station
			var a := c.center(old)+c.lateral_dir(old)*lane+Vector3.UP*1.6
			var b := c.center(stop)+c.lateral_dir(stop)*lane+Vector3.UP*1.6
			var hit: Variant = _collision(a,b)
			var dive := smoothstep(0,GAP/config.closing_speed,time)
			actor.global_transform = _pose(c,stop,lane,lerpf(8,-2,dive),-1.1)
			previous_gap = gap
			previous_side = side
			previous_height = height
			if hit != null:
				hits += 1
				_cue("DISABLED" if hits >= config.hits_to_disable else "IMPACT  %d / %d" % [hits,config.hits_to_disable],RaceHud.PAPER)
				fx.crash(hit,Vector3.UP,c.forward(stop)*speed,true,Color.ORANGE,hit.y-1)
				Sfx.play("interloper_counter")
				if hits >= config.hits_to_disable: Sfx.play("interloper_disabled")
				m.rig.add_shake(0.3)
				race.director._note(race,"ram_counter")
				_recover(actor,true)
			elif strike:
				_cue("HIT" if miss < 2.8 else "GRAZE",Color.ORANGE_RED)
				fx.hit(b,-c.forward(stop),1.0,Color.ORANGE,b.y-1.6)
				Sfx.play("interloper_hit")
				race.director._note(race,"ram_hit")
				_recover(actor,false)
				m.take_ram(config.ram_damage*(1.0 if miss < 2.8 else 0.5),c.forward(stop))
			elif gap > REACH or time > 1.25 or station >= end_s:
				_cue("",RaceHud.PAPER)
				Sfx.play("interloper_pass")
				race.director._note(race,"ram_miss")
				_recover(actor,false)
		Phase.RETURN:
			var t := clampf(time/(config.recovery_seconds*(1.5 if stagger else 1.0)),0,1)
			var u := smoothstep(0,1,t)
			var pose := start_pose.interpolate_with(flank,u)
			pose.origin += Vector3.UP*sin(PI*t)*12.0
			pose.basis *= Basis(Vector3.FORWARD,t*TAU if stagger else sin(PI*t)*0.7)
			if stagger:
				if hits >= config.hits_to_disable: pose.origin = start_pose.origin-Vector3.UP*t*9.0
				fx.sparks(pose.origin+Vector3.UP*3,-c.forward(s),4,30,0.7,pose.origin.y)
			actor.global_transform = pose
			if t >= 1:
				message.text = ""
				if hits >= config.hits_to_disable:
					phase = Phase.DOWN
					actor.hide()
					m.pursuit_armor_lock = false
					race.director._note(race,"ram_disabled")
				else: phase = Phase.FLANK
