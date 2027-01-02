extends RefCounted
## The pack owns records and recovery. The director chooses how to simulate a trailing
## racer. Only the opt-in pursuit experiment can advance an off-camera race record.
var sleeps := 0
var returns := 0
var route_ticks := 0
var _planes: Array[Plane] = []
var _directed := false
var _pace := 0.0
var _close := false

func prepare(pack: RacePack) -> void:
	var r := pack.race
	var camera := r.get_viewport().get_camera_3d()
	_planes.clear()
	if camera and Game.rival_detail_mode > 0:
		_planes = camera.get_frustum()
	var c := r.course
	_directed = Game.rival_detail_mode == 2 and c is AuthoredCourse and c.finish_s > 0 and not r.section_test and not c.data.pursuits.is_empty() and pack.fast_route != null and pack.fast_route.linked
	if not _directed:
		_close = false
		_pace = 0
		return
	var s := r.player.progress_s
	_pace = maxf(0,r.player.velocity.dot(c.forward(s)))
	# Call the field together before the reveal, during flight and on the run home.
	_close = c.finish_s-s < 1800
	for span in c.data.pursuits:
		if s >= span.x-900 and s < span.y+300: _close = true

func _outside(p: Vector3, margin: float) -> bool:
	for plane in _planes:
		if plane.distance_to(p)>margin: return true
	return false

func update(pack: RacePack, m: RacerMech, rec: Dictionary, dt: float) -> bool:
	var r := pack.race
	var player := r.player
	var gap := player.progress_s-m.progress_s
	var far := player.global_position.distance_squared_to(m.global_position)>65.0*65.0
	var asleep := rec.has("route_only")
	m.model.reduced_presentation = asleep or (far and _outside(m.global_position,12.0))
	if not asleep and (not _directed or not m.model.reduced_presentation or player.race_recovering): return false
	var slot := pack.rivals.find(m)
	var leader := slot<2
	var trail := (52.0 if _close else 95.0)+slot*18.0 if leader else minf(320,170.0+slot*24.0)
	var enter := 190.0 if leader and _close else maxf(320.0,trail+110.0)
	var remaining := r.course.finish_s-player.progress_s
	if leader and remaining<1200: enter=130.0
	# At the line an actual racer 100 m back matters more than an invisible
	# one waiting to close the last 50 m. Hand back as soon as the lane clears.
	if leader and remaining<400:
		trail = 80.0+slot*12.0
		enter = 125.0
	if not asleep:
		if gap<enter: return false
		if not m.is_alive() or m.grinding() or m.model.moves.current!="" or m.spin_t>0: return false
		if not m.bot is RacePack.Fast or m.bot.profile.is_empty(): return false
		rec.route_only = Vector2i(m.collision_layer,m.collision_mask)
		m.collision_layer = 0
		m.collision_mask = 0
		m.set_physics_process(false)
		m.model.hide()
		sleeps += 1
		_event(r,m,"route_begin")
	route_ticks += 1
	if player.race_recovering: return true
	var c := r.course as AuthoredCourse
	var route := pack.fast_route
	# Falling through a stacked crossing can snap the nearest guide point to
	# another road. Start at least at the last earned checkpoint, within a
	# bounded approach to the player. This assist is for directed races only.
	var station := maxf(m.progress_s,maxf(rec.last_s,player.progress_s-650))
	station = minf(station,maxf(m.progress_s,player.progress_s-trail))
	gap = player.progress_s-station
	# A retry can put the player kilometres behind an invisible record.
	if gap < 32.0 or rec.cp > r.next_cp or rec.last_s>station:
		station = maxf(c.start_s,player.progress_s-trail)
		m.progress_s = station
		m.global_position = route.point(station)
		rec.cp = 0
		rec.last_s = c.start_s
		while rec.cp < r.next_cp and c.checkpoints[rec.cp] < station:
			rec.last_s = c.checkpoints[rec.cp]
			rec.cp += 1
		gap = player.progress_s-station
	var pace := minf(m.tuning.top_speed,route.target_speed(m.bot.profile,station))
	if gap>trail:
		# Catch-up is confined to the invisible approach, never the final pass.
		var closing := 95.0 if leader and _close else 45.0
		if leader and remaining<400: closing = 155.0
		station += minf(gap-trail,maxf(0.7*pace,_pace+closing)*dt)
		m.progress_s = station
		m.global_position = route.point(station)
		m.velocity = c.forward(station)*pace
		# Credit only gates behind both participants. Never advance the finish.
		while rec.cp < r.next_cp and rec.cp < c.checkpoints.size() and c.checkpoints[rec.cp] < station:
			rec.last_s = c.checkpoints[rec.cp]
			rec.cp += 1
		if _directed and player.progress_s-station > trail+1.0 and _outside(m.global_position,20.0): return true
	if c.in_gap(station) or (c.ground and c.ground.crosses_hole(station-8.0,station+65.0)): return true
	var lane: float = m.bot.safe_reset_lane(station,m,false)
	var xf := pack._grid_transform(station,lane)
	if xf.origin.distance_to(player.global_position)<32.0 or (_directed and not _outside(xf.origin,10.0)): return true
	if c.ground and c.ground.state_at(station,lane)!=LaneFloor.CLEAR: return true
	if not route.corridor.blocker_hit(xf.origin,xf.origin,3.0).is_empty(): return true
	if c.nearest_s(xf.origin,station)<float(rec.last_s)-1.0: return true
	for peer in pack.rivals:
		if peer!=m and peer.is_physics_processing() and peer.global_position.distance_to(xf.origin)<10: return true
	var mask: Vector2i = rec.route_only
	rec.erase("route_only")
	m.place_at(xf,minf(1.05*m.tuning.top_speed,maxf(pace,_pace)),false)
	m.progress_s = c.nearest_s(xf.origin,station)
	m.bot.reset_plan()
	m.collision_layer = mask.x
	m.collision_mask = mask.y
	m.model.reduced_presentation = false
	m.model.show()
	m.set_physics_process(true)
	rec.previous_s = m.progress_s
	rec.previous_position = m.global_position
	rec.stuck = 0.0
	rec.fails = 0
	rec.off_t = 0.0
	rec.missed_gate = false
	rec.missed_t = 0.0
	rec.recovery.samples.clear()
	returns += 1
	_event(r,m,"route_return")
	return true

func _event(r: Race,m: RacerMech,kind: String) -> void:
	if r.telemetry.started() and not r.telemetry.truncated:
		r.telemetry.events.append({"type":kind,"time_s":r.run_t,"racer":m.name,"station_m":m.progress_s,"gap_m":r.player.progress_s-m.progress_s})
