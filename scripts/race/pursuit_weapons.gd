extends Node3D
## One bounded pool per chase. All motion advances on director ticks, including pauses.
const Sequence = preload("res://scripts/race/ram_sequence.gd")
const STANDARD = preload("res://cinematics/standard_assault.tres")
const MAX_ROCKETS := 5
var gun := AudioStreamPlayer.new()
var trace: MeshInstance3D
var rings: Array[MeshInstance3D] = []
var rockets: Array[MeshInstance3D] = []
var starts: Array[Vector3] = []
var goals: Array[Vector3] = []
var arcs: Array[Vector3] = []
var beat := -1
var age := 0.0
var burst := 0.0
var cooldown := 0.0
var aim := 0.0
var salvo := false
var spent := false
var salvo_hit := false
var flight := 0.0
var trace_life := 0.0
var pattern: AssaultPattern
var fired := 0
var volleys := 0
var impacts := 0

func _piece(mesh: Mesh, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = Game.glow_mat(color,2.2)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.hide()
	add_child(instance)
	return instance

func _ready() -> void:
	add_child(gun)
	var key := "interloper_gun" if Sfx.has_sound("interloper_gun") else "gun"
	if Sfx.has_sound(key):
		var event := Sfx.ev(key)
		var stream := event.stream
		if stream is AudioStreamRandomizer:
			stream = stream.get_stream(randi() % stream.streams_count)
		gun.stream = Sfx._looped(stream)
		gun.bus = event.bus
		gun.volume_db = event.volume_db - 5
	trace = _piece(BoxMesh.new(),Color("ffbf38"))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.9
	ring.outer_radius = 1.0
	ring.rings = 24
	ring.ring_segments = 6
	var head := SphereMesh.new()
	head.radius = 0.44
	head.height = 0.88
	for i in MAX_ROCKETS:
		rings.append(_piece(ring,Color("ff5520")))
		rockets.append(_piece(head,Color("fff4ac")))

func _process(_dt: float) -> void:
	if gun.playing or gun.stream_paused: gun.stream_paused = Game.ui_open

func disarm() -> void:
	gun.stop()
	trace.hide()
	trace_life = 0
	salvo = false
	for i in MAX_ROCKETS:
		rings[i].hide()
		rockets[i].hide()

func tick(race: Race, seq: Sequence, muzzle: Vector3, pace: float, side: float, dt: float) -> void:
	if seq.phase != Sequence.Phase.FLANK or seq.next >= seq.beats.size():
		if trace.visible or salvo or gun.playing: disarm()
		return
	var target := seq.beats[seq.next]
	var remaining := (target-seq.way.turn(race.player.progress_s))/maxf(pace,1.0)-seq.config.tracking_seconds-seq.config.dodge_seconds
	if beat != seq.next:
		beat = seq.next
		pattern = (race.course as AuthoredCourse).data.assaults.get(seq.way.turn(target),seq.config.assault)
		if not pattern: pattern = STANDARD
		age = -0.7 if beat == 0 else 0.0
		aim = side
		burst = 0
		cooldown = 0
		spent = false
		salvo_hit = false
	age += dt
	trace_life -= dt
	if trace_life <= 0: trace.hide()
	if age < 0: return
	var window := remaining-pattern.quiet_seconds
	var duration := pattern.flight_seconds+pattern.stagger_seconds*(pattern.missile_count-1)
	if spent:
		# Leave breathing room after a volley. Only start another phrase if the
		# next car is still far enough away for at least one readable attack.
		var pause := 1.1
		var minimum := duration if pattern.missile_count>0 else pattern.burst_seconds
		if not seq.from_targets or minimum<=0 or window < pause+minimum+0.15: return
		age = -pause
		spent = false
		burst = 0
		cooldown = 0
		salvo_hit = false
		aim = side
		return
	if window <= 0:
		disarm()
		spent = true
		return
	if gun.playing and (not Sfx.enabled or burst >= pattern.burst_seconds): gun.stop()
	if salvo:
		_fly(race,dt)
		return
	var room := pattern.missile_count > 0 and window >= duration+dt
	if seq.from_targets and burst == 0 and not room and window < minf(pattern.burst_seconds,0.35):
		spent = true
		return
	var margin := dt*2.5
	if seq.from_targets and burst==0:
		margin = maxf(margin,minf(pattern.burst_seconds,0.35))
	if burst < pattern.burst_seconds and (not room or window > duration+margin):
		aim = lerpf(aim,side,1.0-exp(-dt/pattern.aim_lag))
		cooldown -= dt
		if burst == 0: race.director._note(race,"cannon_fire")
		burst += dt
		if cooldown <= 0:
			cooldown = 1.0/pattern.rounds_per_second
			_shoot(race,seq.way,muzzle,pace,side)
	else:
		gun.stop()
		if room: _launch(race,seq,pace,side)
		else: spent = true

func _shoot(race: Race, c: Sequence.RoadWay, muzzle: Vector3, pace: float, side: float) -> void:
	var m := race.player
	# Walk a diagonal line up the road. At speed it passes beside the pilot.
	var lag := clampf(pace*pattern.aim_lag-12,0,8)
	var s := maxf(0,c.turn(m.progress_s)-lag)
	var line := aim + sin(fired*2.4)*1.5
	if lag >= 1.8:
		s = minf(c.course.length,c.turn(m.progress_s)+lerpf(24,-6,burst/maxf(pattern.burst_seconds,0.01)))
		line += (1.0 if fired%2 else -1.0)*lag
	var at := c.center(s)+c.lateral_dir(s)*line+Vector3.UP*0.15
	var fx := MachineFx.of(race)
	fired += 1
	var hit := lag < 1.8 and absf(side-line)<1.0 and absf(m.global_position.y-at.y)<3.5
	if hit: at = m.global_position+Vector3.UP
	var ray := at-muzzle
	if ray.length_squared() > 0.01:
		trace.global_transform = Transform3D(Basis.looking_at(ray.normalized(),Vector3.UP).scaled_local(Vector3(0.11,0.11,ray.length())),(at+muzzle)*0.5)
		trace.reset_physics_interpolation()
		trace.show()
		trace_life = 0.055
	fx.star(muzzle,1.5,Color.GOLD,0.065)
	fx.sparks(at,Vector3.UP,6,20,0.8,at.y)
	fx.chips(at,Vector3.UP,3,10,at.y,fx.ground_color)
	if Sfx.enabled and gun.stream and not gun.playing: gun.play()
	if hit: m.take_pursuit_fire(pattern.round_damage,false)

func _launch(race: Race, seq: Sequence, pace: float, side: float) -> void:
	var c := seq.way
	var m := race.player
	starts.clear()
	goals.clear()
	arcs.clear()
	flight = 0
	salvo = true
	volleys += 1
	for i in pattern.missile_count:
		var t := pattern.flight_seconds+i*pattern.stagger_seconds
		var s := minf(seq.end_s,c.turn(m.progress_s)+pace*t)
		var flank := -1.0 if i%2 else 1.0
		var lateral := c.lateral_dir(s)
		var offset := side+flank*ceilf(i*0.5)*pattern.blast_radius*2.4
		var half := c.road_width(s)*0.48
		var goal := c.center(s)+lateral*clampf(offset,-half,half)
		starts.append(race.director.actor.global_position+Vector3.UP*10+lateral*flank*4)
		goals.append(goal)
		arcs.append(lateral*flank*(14+i*5)+Vector3.UP*(18+6*i))
		var up := lateral.cross(c.forward(s)).normalized()
		rings[i].global_transform = Transform3D(Basis.looking_at(c.forward(s),up),goal+up*0.25)
		rings[i].scale = Vector3.ONE*pattern.blast_radius
		rings[i].reset_physics_interpolation()
		rings[i].show()
		rockets[i].global_position = starts[i]
		rockets[i].reset_physics_interpolation()
		rockets[i].show()
	Sfx.play("interloper_missiles")
	race.director._note(race,"missile_volley")

## For the reveal. Nothing here hurts anyone.
func show_fire(race: Race, muzzle: Vector3, at: Vector3, dt: float) -> void:
	trace_life -= dt
	cooldown -= dt
	if trace_life <= 0: trace.hide()
	if cooldown > 0: return
	cooldown = 0.085
	var ray := at-muzzle
	trace.global_transform = Transform3D(Basis.looking_at(ray.normalized(),Vector3.UP).scaled_local(Vector3(0.22,0.22,ray.length())),(at+muzzle)*0.5)
	trace.reset_physics_interpolation()
	trace.show()
	trace_life = 0.05
	MachineFx.of(race).star(muzzle,3.4,Color.GOLD,0.07)
	if Sfx.enabled and gun.stream and not gun.playing: gun.play()

func show_volley(tubes: Array[Vector3], marks: Array[Vector3]) -> void:
	pattern = AssaultPattern.new()
	pattern.flight_seconds = 1.75
	pattern.stagger_seconds = 0.13
	starts = tubes
	goals = marks
	arcs.clear()
	flight = 0
	salvo = true
	salvo_hit = true
	for i in goals.size():
		var out := (goals[i]-starts[i]).cross(Vector3.UP).normalized()*(18.0 if i%2 else -18.0)
		arcs.append(out*(0.5+i*0.3)+Vector3.UP*(34.0+7.0*i))
		rockets[i].global_position = starts[i]
		rockets[i].reset_physics_interpolation()
		rockets[i].show()
	Sfx.play("interloper_missiles")

func show_tick(race: Race, dt: float) -> void:
	if salvo: _fly(race,dt)

func _fly(race: Race, dt: float) -> void:
	flight += dt
	var fx := MachineFx.of(race)
	for i in goals.size():
		if not rockets[i].visible: continue
		var t := minf(1,flight/(pattern.flight_seconds+i*pattern.stagger_seconds))
		var goal := goals[i]
		var pos := starts[i].lerp(goal,t)+arcs[i]*sin(t*PI)
		var last := rockets[i].global_position
		rockets[i].global_position = pos
		var count := clampi(ceili(last.distance_to(pos)/1.25),1,6)
		for k in count:
			fx.puff(last.lerp(pos,float(k)/count),Vector3.UP,1.5,0.55,Color("fff5df"),MachineFx.BURST)
		if t < 1: continue
		rings[i].hide()
		rockets[i].hide()
		impacts += 1
		fx.concussion_burst(goal,Vector3.UP,goal.y)
		if Sfx.has_sound("interloper_blast"):
			Sfx.play("interloper_blast",goal)
		else:
			Sfx.play("crash",goal,-4,1.15)
		if not salvo_hit and race.player.global_position.distance_to(goal) <= pattern.blast_radius:
			salvo_hit = true
			race.director._note(race,"missile_hit")
			race.player.take_pursuit_fire(pattern.volley_damage,true)
			if not is_inside_tree() or is_queued_for_deletion() or race.player.race_recovering: return
	if not rockets[goals.size()-1].visible:
		spent = true
		salvo = false
