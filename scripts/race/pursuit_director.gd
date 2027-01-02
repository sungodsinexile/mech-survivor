extends RefCounted
## Authored intervals, not countdowns. Seeking into a test section and rewinding after
## a reset both derive the active encounter from the current road station.
const BACK_OUT := 150.0
const DEFAULT := preload("res://cinematics/interloper.tres")
var rams := preload("res://scripts/race/ram_sequence.gd").new()
var field := preload("res://scripts/race/rival_direction.gd").new()
var retry := {}
var preview := ""
var opened := false
var played := {}
var settings: RaceMoment
var music: AudioStreamPlayer
var active := -1
var elapsed := 0.0
var pressure := 0.0
const Rig = preload("res://scripts/race/interloper_rig.gd")
const Weapons = preload("res://scripts/race/pursuit_weapons.gd")
var rig: Rig
var weapons: Weapons
var actor: Node3D
var intro := preload("res://scripts/race/pursuit_intro.gd").new()
var seen := {}
var damage := {}              ## wrecks it has hit, per chase, for a player who leaves and comes back
var beaten := {}
var backed_out := -1          ## the chase the player last left by its entrance
var turned := 0.0             ## how long the player has been driving the other way
var previous_station := INF

func tick(race: Race, dt: float) -> void:
	var m := race.player
	var index := -1
	var course := race.course as AuthoredCourse
	var data := course.data
	if not opened:
		opened = true
		if race.section_test:
			preload("res://cinematics/lighting.gd").restore(course,data,data.section_start,preview.is_empty())
		if not race.section_test and race.state == "countdown":
			var opening := data.opening_moment
			if preview == "@opening" and opening == null: opening = load("res://cinematics/flyby.tres")
			if opening: intro.begin(race,opening)
	if intro.playing and not intro.pursuit:
		intro.advance(race,null,dt)
		return
	var running := race.state == "run" and m.is_alive() and not m.race_recovering
	if running and not preview.is_empty() and preview != "@opening":
		var station: float = data.moment_stations.get(preview,INF)
		preview = ""
		if absf(m.progress_s-station) < 5.0:
			previous_station = station - 0.1
			m.progress_s = station
			m.grounded = true
	if running:
		for i in course.data.pursuits.size():
			var interval := course.data.pursuits[i]
			# On a crest a stopped frame can settle a sample backwards after release.
			var entry := interval.x - (TrackGeometry.STEP if active == i else 0.0)
			# Driving back out does not end it at once. The start is no safer than the middle.
			if active == i: entry -= BACK_OUT
			if beaten.has(i) and active != i: continue
			if m.progress_s >= entry and m.progress_s < interval.y:
				index = i
				break
	var crossed := index >= 0 and previous_station < course.data.pursuits[index].x
	# A crest or jump can put the machine a few frames above the road.
	# Keep the crossing pending until landing rather than freezing it midair.
	if crossed and active < 0 and not seen.has(index) and m.progress_s-course.data.pursuits[index].x < 120.0:
		if not m.grounded or m.grinding() or m.spin_t > 0.0: return
	if running and active < 0 and index < 0:
		for station: float in data.cutaways:
			if previous_station < station and station <= m.progress_s and not played.has(station):
				if m.progress_s-station >= 120.0: continue
				if not m.grounded or m.grinding() or m.spin_t > 0.0: return
				played[station] = true
				previous_station = m.progress_s
				if intro.begin(race,data.cutaways[station]):
					intro.advance(race,null,dt)
					return
	previous_station = m.progress_s
	if index != active:
		if active >= 0:
			if running and index < 0 and m.progress_s < course.data.pursuits[active].x: backed_out = active
			_end(race)
		active = index
		elapsed = 0.0
		pressure = 0.0
		if active >= 0:
			if actor == null:
				actor = _build()
				race.add_child(actor)
			settings = data.pursuit_moments.get(data.pursuits[active].x,DEFAULT)
			m.rig.pursuit_distance = settings.distance_multiplier
			m.rig.pursuit_height = settings.extra_height
			m.rig.pursuit_reach = settings.furthest_camera
			m.rig.pursuit_share = settings.far_share
			rig.reset(settings.flank)
			actor.show()
			turned = 0.0
			rams.begin(race,data.pursuits[active],settings,damage.get(active,0))
			if not rams.beats.is_empty():
				if settings.weapons_enabled:
					weapons = Weapons.new()
					race.add_child(weapons)
				retry = {"at":m.global_position,"forward":course.forward(m.progress_s),"gate":race.next_cp,"last":race.last_cp_s,"splits":race.splits.duplicate()}
			else: retry.clear()
			_note(race,"pursuit_start")
			if crossed and not seen.has(active) and m.grounded and not m.grinding() and m.spin_t <= 0.0:
				intro.begin(race,settings,true)
			seen[active] = true
	if intro.playing:
		intro.rig = rig
		intro.weapons = weapons
		intro.advance(race,actor,dt)
		if intro.playing: return
		if weapons: weapons.disarm()
		if intro.pursuit and intro.enemy_shown:
			# It sets off from where the reveal left it.
			var from := rams.way.turn(course.nearest_s(actor.global_position))
			var here := rams.way.turn(m.progress_s)
			rig.take_over(from,rams.way.side(actor.global_position,from),0.0,rams.way.side(m.global_position,here))
		_note(race,"pursuit_release")
	intro.launch(dt)
	if race.pack != null:
		for rival in race.pack.rivals:
			# Encourage a chase only once the rival reaches the same authored straight.
			rival.pursuit_catchup = active >= 0 and rival.progress_s >= course.data.pursuits[active].x and m.progress_s - rival.progress_s > 80.0
	if active < 0: return
	if settings.chase_music and not music:
		music = AudioStreamPlayer.new()
		music.stream = settings.chase_music
		music.bus = "Music"
		race.add_child(music)
		Sfx.hold_playlist(race,true)
		music.play()
	elapsed += dt
	# It chases you whichever way you go. A knock or a spin is not turning round, so wait a moment.
	var way := rams.way
	var q := way.turn(m.progress_s)
	var along := m.velocity.dot(way.forward(q).normalized())
	turned = turned+dt if along < -9.0 and m.spin_t <= 0.0 else 0.0
	if turned > 0.3 and rams.can_turn():
		turned = 0.0
		rams.turn_back(race)
		q = way.turn(m.progress_s)
		along = -along
		rig.turn_back(way,way.side(m.global_position,q))
		if weapons: weapons.beat = -1
		_note(race,"pursuit_turn")
	var pace := maxf(0.0,along)
	pressure = move_toward(pressure,1.0-smoothstep(0.85,1.35,pace/maxf(1.0,m.tuning.top_speed)),dt*0.55)
	var span := course.data.pursuits[active]
	var u := clampf((m.progress_s-span.x)/(span.y-span.x),0.0,1.0)
	m.rig.pursuit_pull = 1.0-smoothstep(0.96,1.0,u)
	var gap := lerpf(maxf(settings.far_gap,settings.near_gap),settings.near_gap,pressure)
	var lateral := way.side(m.global_position,q)
	var height := m.global_position.y-way.footing(q,lateral).y
	# Between attacks the rig drives. During one, ram_sequence does, and the rig picks up from there.
	var attacking := rams.busy()
	var before := actor.global_position
	if not attacking:
		var volley := weapons != null and weapons.salvo
		actor.global_transform = rig.roam(way,rams,q,lateral,pace,gap,m.rig.back_now,rams.window(q,pace),volley,dt)
		if rams.phase == rams.Phase.FLANK:
			rig.bump(race,way,q,lateral,height,settings)
			if elapsed > dt and before.distance_to(actor.global_position) < 30.0: rams.brush(race,before,rig)
	var was := rams.phase
	rams.tick(race,actor,actor.global_transform,dt,rig)
	if not (rams.held or rams.phase == rams.Phase.DOWN):
		actor.global_position = rig.settle(way,actor.global_position,rams.station if attacking and was != rams.Phase.FLANK else rig.station,dt,elapsed <= dt)
	# It shot past, so it carries on at that speed and has to brake and wait for you.
	if rams.phase == rams.Phase.RETURN and was != rams.phase and not rams.held: rig.take_over(rams.station,rams.across,pace+settings.closing_speed*0.5,lateral)
	if active < 0 or not m.is_alive(): return
	damage[active] = rams.hits
	if rams.hits >= settings.hits_to_disable: beaten[active] = true
	rig.drive(race,rams,lateral,weapons != null and weapons.age > 0.0 and weapons.burst > 0.0 and not weapons.spent,weapons != null and weapons.salvo,dt)
	# Nothing to frame once it is stuck in a wreck behind you.
	var lost := rams.phase == rams.Phase.DOWN or rams.held and rams.station < q
	m.rig.pursuit_boss = actor if settings.keep_boss_in_shot and rig.model.visible and not lost else null
	m.rig.pursuit_half = rig.half
	if weapons: weapons.tick(race,rams,rig.muzzle.global_position,pace,lateral,dt)
	if elapsed <= dt: actor.reset_physics_interpolation()

## Driving back out of a chase and off the edge puts you at its start again, not the track's.
## What you have done to the boss stays done.
func catch_back_out(race: Race) -> bool:
	if backed_out < 0 or retry.is_empty(): return false
	var from := (race.course as AuthoredCourse).data.pursuits[backed_out].x
	if race.player.progress_s > from+5.0 or race.player.progress_s < from-3000.0: return false
	_back_to_start(race)
	return true

func retry_after_loss(race: Race) -> void:
	damage.clear()
	beaten.clear()
	_back_to_start(race)

func _back_to_start(race: Race) -> void:
	backed_out = -1
	race.next_cp = retry.gate
	race.last_cp_s = retry.last
	race.splits = retry.splits.duplicate()
	race.safe_recovery.samples.clear()
	var m := race.player
	m.place_at(Transform3D(Basis.looking_at(retry.forward),retry.at),0.0,true)
	m._propulsion_release_required = true
	race._previous_s = m.progress_s
	race._previous_position = m.global_position
	# Re-enter even on instant respawn, keeping the cinematic marked seen.
	if active >= 0: _end(race)
	previous_station = INF
	Game.style_event.emit("TRY AGAIN",0.0)
	Sfx.play("respawn")


func _end(race: Race) -> void:
	_note(race,"pursuit_end")
	if weapons:
		weapons.disarm()
		weapons.queue_free()
		weapons = null
	rams.clear(race)
	race.player.rig.pursuit_pull = 0.0
	race.player.rig.pursuit_boss = null
	actor.hide()
	intro.clear_launch()
	if music:
		music.stop()
		music.queue_free()
		music = null
		Sfx.hold_playlist(race,false)
	active = -1

func _note(race: Race, kind: String) -> void:
	if race.telemetry.started() and not race.telemetry.truncated:
		race.telemetry.events.append({"type":kind,"time_s":race.run_t,"station_m":race.player.progress_s,"cue":active,"racer":"P1"})

func _build() -> Node3D:
	var body := Node3D.new()
	body.name = "Interloper"
	rig = Rig.new()
	body.add_child(rig)
	return body
