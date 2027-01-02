class_name RacePack
extends Node
## Circuit or point-to-point race session, with checkpoint-validated progress for each rival.
## The time-trial ghost remains a separate mode: no mixed best-lap records.
const LAPS := 3
const REJOIN_AFTER := 2        # failures from one checkpoint before a rival gets help
const REJOIN_BEHIND := 150.0   # metres behind the player it must still be afterwards
const Predictive := preload("res://scripts/race/predictive_driver.gd")
const Fast := preload("res://scripts/race/fast_driver.gd")
const FastRoute := preload("res://scripts/race/fast_route.gd")
const Line := preload("res://scripts/race/racing_line.gd")
const NAMES := ["MICA", "FERRITE", "KITE", "BASALT"]
const COLORS := [Color(0.8, 0.3, 0.4), Color(0.8, 0.7, 0.2), Color(0.55, 0.45, 1.0), Color(0.25, 0.9, 0.5)]
# Slot order retains the original layout for the default five machines:
# (distance from timing line, lateral offset). Player first.
const BASE_GRID := [Vector2(16, 0), Vector2(26, -6), Vector2(26, 6), Vector2(6, -6), Vector2(6, 6)]
const FRAME_ROTATION := ["light", "heavy"]
var race: Race
var rivals: Array[RacerMech] = []
var records := {}
var finish_order: Array[RacerMech] = []
var player_place := 0
var shared_line: Line
var fast_route: FastRoute

static func _station(c: Course, s: float) -> float:
	return clampf(s,0.0,c.length) if c.finish_s>=0.0 else fposmod(s,c.length)

static func _relative_station(c: Course, s: float) -> float:
	return s-c.start_s if c.finish_s>=0.0 else fposmod(s-c.start_s,c.length)

## A deterministic maximum grid used by both menu and spawning. No slot
## beyond checkpoint one (or more than 70 m behind the timing line).
## Keep the existing authored pack/reset restrictions; extra rows need
## their own clearance checks rather than assuming the original grid fits.
static func available_grid(c: Course) -> Array[Vector2]:
	if c is FreeformCourse: return c.grid_slots()
	var slots: Array[Vector2] = []
	if c is AuthoredCourse and (c.data.is_test_road() or not c.data.pack_errors.is_empty()):
		return slots
	if c.checkpoints.is_empty():
		return slots
	var first_cp := _relative_station(c,c.checkpoints[0])
	var candidates: Array[Vector2] = []
	candidates.assign(BASE_GRID)
	# Expand around the original start, front then rear, in staggered rows.
	# Legacy aerial-course traffic brakes for a same-lane rival within
	# 10 m; give its extra rows more room (the base five remain unchanged).
	var row_spacing := 16.0 if c.gap1>c.gap0 else 10.0
	for row in range(1, 9):
		for offset in [26.0+row*row_spacing, 6.0-row*row_spacing]:
			for lateral in [-6.0, 6.0]:
				candidates.append(Vector2(offset,lateral))
	var origins: Array[Vector3] = []
	for slot in candidates:
		if slots.size() >= Game.MAX_RACERS:
			break
		if slot.x > first_cp-8.0 or slot.x < -70.0 or absf(slot.x)>c.length*0.4 or (c.finish_s>=0.0 and c.start_s+slot.x<0.0):
			continue
		var station := _station(c,c.start_s+slot.x)
		if c.road_width(station)<24.0 or c.in_gap(station):
			continue
		if c is AuthoredCourse and not c.data.clear_spawn(station,10.0):
			continue
		var origin := c.respawn_xform(station).origin+c.lateral_dir(station)*slot.y
		if origins.any(func(p): return origin.distance_to(p)<7.0):
			continue
		# Player slot is mandatory; never silently place the player in a rival slot.
		if slots.is_empty() and slot!=BASE_GRID[0]:
			return []
		slots.append(slot)
		origins.append(origin)
	return slots


func setup(r: Race) -> void:
	race = r
	var c := race.course
	var total := mini(Game.racer_count, race.pack_grid.size())
	var player_slot: Vector2 = race.pack_grid[0]
	var player_s := _station(c,c.start_s+player_slot.x)
	race.player.place_at(_grid_transform(player_s, player_slot.y))
	race.last_cp_s = player_s
	shared_line = Line.new(c) if c.gap1 <= c.gap0 else null
	# The precomputed routes are built before anything placed on open ground can be read.
	var is_open: bool = c is AuthoredCourse and not c.data.open_stretches.is_empty()
	var reactive := Game.ai_skill in ["fast","momentum","momentum_preview","momentum_economy"] and shared_line!=null
	if reactive and not is_open:
		var start := Time.get_ticks_msec()
		fast_route=FastRoute.new(c,shared_line)
		print("[fast route] linked=",fast_route.linked," build_ms=",Time.get_ticks_msec()-start)
	# Explicit session overrides are indexed by grid slot, not finish order.
	# Auto retains the original alternating defaults.
	for i in range(total-1):
		var slot: Vector2 = race.pack_grid[i+1]
		var frame_id := Game.rival_frame_choice(i)
		if frame_id=="auto": frame_id=FRAME_ROTATION[i % FRAME_ROTATION.size()]
		var m := RacerMech.new()
		m.name = NAMES[i] if i<NAMES.size() else "Rival%02d" % (i+1)
		m.is_rival = true
		m.pack_contact = true
		m.tuning = TuningStore.runtime_preset(frame_id)
		m.course = c
		m.grind_rails.assign(c.grind_rails)
		var driver: RefCounted
		if reactive:
			driver=Fast.new(c)
			driver.driver_kind=Game.ai_skill
			# Open ground: the route waits for the floor scan (ground_was_read).
			if fast_route!=null: driver.configure(fast_route,m.tuning)
		else:
			driver=Predictive.new(c)
			driver.configure(shared_line)
		driver.phase_offset = i*minf(0.065,(0.35 if fast_route!=null else Game.pilot_settings.replan)/maxi(1,total-1))
		driver.route = "high"
		driver.lane = slot.y
		driver.aggression = [0.64, 0.58, 0.52, 0.68][i % 4]
		if c.gap1 > c.gap0:
			driver.aggression = 0.70
		m.bot = driver
		m.locked = true
		add_child(m)
		var station := _station(c,c.start_s+slot.x)
		m.place_at(_grid_transform(station, driver.lane))
		var color: Color = COLORS[i] if i<COLORS.size() else Color.from_hsv(fposmod(i*0.618,1.0),0.65,0.92)
		m.model.mat_trim.albedo_color = color
		m.model.mat_glow.albedo_color = color
		rivals.append(m)
		records[m] = {"laps": 0, "cp": 0, "last_s": station, "previous_s": m.progress_s, "previous_position":m.global_position, "finish": -1.0, "stuck": 0.0, "peak": 0.0, "lap_start": 0.0, "best_lap": 0.0, "resets": 0, "off_t": 0.0, "missed_gate": false, "missed_t": 0.0, "recovery": Race.SafeRecovery.new()}
		m.fell.connect(_respawn.bind(m))
		m.destroyed.connect(_destroyed_rival.bind(m))
	var peers: Array[RacerMech] = [race.player]
	peers.append_array(rivals)
	for m in rivals:
		m.bot.peers = peers


## Open ground is readable only after a physics step. Machines are still held on the grid.
func ground_was_read() -> void:
	if shared_line!=null: shared_line.environment.ground_was_read()
	if fast_route!=null or not rivals.any(func(m): return "policy_route" in m.bot): return
	var start := Time.get_ticks_msec()
	fast_route=FastRoute.new(race.course,shared_line)
	print("[fast route] linked=",fast_route.linked," build_ms=",Time.get_ticks_msec()-start)
	for m in rivals: m.bot.configure(fast_route,m.tuning)


func _grid_transform(s: float, lateral: float) -> Transform3D:
	if race.course is FreeformCourse: return race.course.grid_transform(Vector2(s-race.course.start_s,lateral))
	if race.course is AuthoredCourse and race.course.data.in_open(s): return race.course.respawn_beside(s,lateral)
	var xf := race.course.respawn_xform(s)
	xf.origin += race.course.lateral_dir(s) * lateral
	return xf

func set_running(running: bool, unlocked: bool) -> void:
	for m in rivals:
		var active: bool = float(records[m]["finish"]) < 0.0 and not m.race_recovering
		if records[m].has("route_only"): continue
		if not running or not active: m.model.reduced_presentation = false
		m.set_physics_process(running and active)
		if m.locked and unlocked and active and race.course.gap1<=race.course.gap0:
			m.bot.begin_launch()
		m.locked = not unlocked or not active

func _destroyed_rival(m: RacerMech) -> void:
	if Game.race_recovery_delay>0.0 and race.state=="run":
		m.begin_race_recovery(Game.race_recovery_delay)
		return
	_respawn(m, "armor depleted", true)


## A rival that keeps failing from one checkpoint may skip to the next one, already rolling, but only
## while it stays well behind the player. Help from behind goes unnoticed. A rival the player has
## caught must never pull away, so nothing here moves anyone level with or ahead of the player.
func _can_rejoin(m: RacerMech,rec: Dictionary) -> bool:
	var c := race.course
	var cp: int = rec["cp"]
	if m.bot==null or not m.bot.has_method("safe_reset_lane") or cp>=c.checkpoints.size(): return false
	var gate := c.checkpoints[cp]
	if c.in_gap(gate): return false
	var there := float(rec["laps"])*c.length+_relative_station(c,gate)
	return there<_distance(race.player,race.laps_done,race.next_cp)-REJOIN_BEHIND


func _respawn(m: RacerMech, reason := "fall/reset", destroyed := false) -> void:
	var rec: Dictionary = records[m]
	if float(rec["finish"]) >= 0.0 or (not destroyed and not m.is_alive()):
		return
	race.telemetry.note_reset(race, m, reason)
	var reset_lane := float(m.bot.lane)
	if race.course.gap1 <= race.course.gap0 and not race.course is FreeformCourse:
		reset_lane = m.bot.safe_reset_lane(float(rec["last_s"]),m,reason in ["no forward progress","trapped"])
	if destroyed and race.course.finish_s<0.0:
		reset_lane = 0.0
	var reset := race.course.respawn_xform(float(rec["last_s"])) if race.course is FreeformCourse else _grid_transform(float(rec["last_s"]), reset_lane)
	if race.course is FreeformCourse and int(rec.cp)==0:
		reset=race.course.grid_transform(Vector2(float(rec.last_s)-race.course.start_s,float(m.bot.lane)))
	if race.course is AuthoredCourse and race.course.uses_world_bounds():
		if reason=="missed checkpoint":
			rec.recovery.samples.clear()
		elif reason in ["trapped","no forward progress"]:
			var gate := race.course.checkpoints[rec.cp] if rec.cp < race.course.checkpoints.size() else race.course.finish_s
			reset = rec.recovery.choose(m,race.course,int(rec.laps),int(rec.cp),reset,20.0)
			reset = rec.recovery.rival_detour(m,race.course,float(rec.last_s),gate,reset)
			rec.recovery.samples.clear()
		else:
			reset=rec.recovery.choose(m,race.course,int(rec.laps),int(rec.cp),reset)
	rec["fails"] = int(rec.get("fails",0))+1 if is_equal_approx(float(rec.get("fail_s",-1.0)),float(rec["last_s"])) else 1
	rec["fail_s"] = rec["last_s"]
	var rolling := 0.0
	if int(rec["fails"])>=REJOIN_AFTER and not race.course is FreeformCourse and _can_rejoin(m,rec):
		rec["cp"] = int(rec["cp"])+1
		rec["last_s"] = race.course.checkpoints[int(rec["cp"])-1]
		rec["fails"] = 0
		rec["rejoins"] = int(rec.get("rejoins",0))+1
		rec.recovery.samples.clear()
		reset = _grid_transform(float(rec["last_s"]),m.bot.safe_reset_lane(float(rec["last_s"]),m,false))
		rolling = m.tuning.top_speed*0.7
		print("[rival rejoin] ",m.name," at ",rec["last_s"])
	m.place_at(reset, rolling, destroyed)
	if m.bot.has_method("reset_plan"):
		m.bot.reset_plan()
		print("[rival reset] ",m.name," ",reason," checkpoint=",rec["last_s"]," lane=",reset_lane)
	rec["resets"] = int(rec.get("resets",0))+1
	rec["stuck"] = 0.0
	rec["off_t"] = 0.0
	rec["previous_s"] = m.progress_s
	rec["previous_position"]=m.global_position
	rec["missed_gate"]=false
	rec["missed_t"]=0.0
	if destroyed: m._propulsion_release_required=true
	# Place_at clears speed and uses the same checkpoint/reset rules as P1.

func tick(dt: float) -> void:
	race.director.field.prepare(self)
	var c := race.course
	for m in rivals:
		var rec: Dictionary = records[m]
		if float(rec["finish"]) >= 0.0:
			continue
		if m.race_recovering:
			if m.tick_race_recovery(dt):
				m.end_race_recovery()
				_respawn(m,"armor depleted",true)
				m.set_physics_process(true)
			continue
		if race.director.field.update(self,m,rec,dt): continue
		rec["peak"] = maxf(float(rec["peak"]), m.kmh())
		var s := m.progress_s
		var previous: float = rec["previous_s"]
		var previous_position: Vector3=rec.previous_position
		rec["previous_s"] = s
		rec["previous_position"]=m.global_position
		# A rival that is genuinely stranded uses the same reset-to-checkpoint action
		# as the player, losing time and keeping depleted experimental reserves.
		# Mirror the player's off-road recovery on open mountain terrain.
		if c.finish_s>=0.0:
			rec["off_t"] = float(rec["off_t"])+dt if m.grounded and c.off_course(m.global_position,s) else 0.0
			if float(rec["off_t"])>0.5:
				m.falls+=1
				_respawn(m,"off course")
				continue
		if c is AuthoredCourse and c.uses_world_bounds() and m.obstruction.trapped(m,dt):
			_respawn(m,"trapped")
			continue
		var no_progress := m.speed()<5.0
		# A valid rail may cross the guide at an oblique angle without losing forward motion.
		no_progress = no_progress or (not m.grinding() and c.delta_s(previous,s)<=0.1)
		rec["stuck"] = float(rec["stuck"]) + dt if no_progress else 0.0
		if float(rec["stuck"]) > 6.0:
			_respawn(m,"no forward progress / "+str(m.bot.reason) if c is FreeformCourse and not str(m.bot.reason).is_empty() else "no forward progress")
			continue
		var cp: int = rec["cp"]
		var gate := c.checkpoints[cp] if cp<c.checkpoints.size() else (c.finish_s if c.finish_s>=0.0 else c.start_s)
		var d := c.delta_s(gate,s)
		var gate_crossed := (c as AuthoredCourse).crossed_gate(previous,s,m.global_position,gate) if c is AuthoredCourse else (d>=0.0 and d<80.0)
		var valid := gate_crossed and m.global_position.y>c.center(s).y-6.0 and not m.wrong_way
		if c is FreeformCourse: valid=c.crossed_gate_volume(cp,previous_position,m.global_position)
		if c is AuthoredCourse and c.uses_world_bounds(): valid=c.world_gate_crossed(previous_position,m.global_position,gate)
		# An invalid physical pass must never award a checkpoint. But it should
		# not send the pilot around an entire extra lap either. Wait for a safe
		# landing, then use the existing last-valid-gate recovery.
		var travel := c.delta_s(previous,s)
		var ahead := c.delta_s(previous,gate)
		var missed: bool = c.crossed_gate_plane(cp,previous_position,m.global_position) if c is FreeformCourse else travel>0.0 and ahead>0.0 and ahead<=travel
		if c is AuthoredCourse and c.uses_world_bounds():
			missed=c.world_gate_crossed(previous_position,m.global_position,gate,false) and travel>0.0 and absf(c.delta_s(gate,s))<80.0
		if not valid and missed:
			rec["missed_gate"]=true
		if bool(rec["missed_gate"]):
			if valid:
				rec["missed_gate"]=false
				rec["missed_t"]=0.0
			else:
				rec["missed_t"]=float(rec["missed_t"])+dt
				if (m.grounded and (d>20.0 or float(rec["missed_t"])>1.0)) or float(rec["missed_t"])>8.0:
					_respawn(m,"missed checkpoint")
					continue
		if not valid:
			if c is AuthoredCourse and c.uses_world_bounds() and not rec.missed_gate:
				rec.recovery.record(m,c,dt,int(rec.laps),cp,float(rec.last_s))
			continue
		if cp < c.checkpoints.size():
			rec["last_s"] = gate
			rec["cp"] = cp + 1
		else:
			rec["laps"] = int(rec["laps"]) + 1
			if "completed_laps" in m.bot: m.bot.completed_laps=int(rec["laps"])
			var lap_time := race.run_t - float(rec["lap_start"])
			rec["lap_start"] = race.run_t
			rec["best_lap"] = lap_time if float(rec["best_lap"]) <= 0.0 else minf(float(rec["best_lap"]), lap_time)
			print(("[rival finish] " if c.finish_s>=0.0 else "[rival lap] ")+"%s  %s  %s" % [m.name,m.tuning.frame_id,Race.fmt_time(lap_time)])
			if c.finish_s<0.0:
				rec["cp"] = 0
				rec["last_s"] = c.start_s
			if c.finish_s>=0.0 or int(rec["laps"]) >= LAPS:
				rec["finish"] = race.run_t
				finish_order.append(m)
				# Finished opponents clear the live road, not obstruct it.
				m.set_physics_process(false)
				m.collision_layer = 0
				m.collision_mask = 0
				m.model.visible = false

## Checkpoint-constrained lap distance for live ranking, not a raw nearest-s sort.
func _distance(m: RacerMech, laps: int, cp: int) -> float:
	var c := race.course
	var d := _relative_station(c,m.progress_s)
	if c.finish_s>=0.0:
		var limit := c.finish_s-c.start_s
		if cp<c.checkpoints.size(): limit=minf(limit,c.checkpoints[cp]-c.start_s+(0.0 if c is FreeformCourse else 80.0))
		return minf(d,limit)
	if cp == 0 and d > c.length - 80.0:
		d -= c.length
	elif cp == c.checkpoints.size() and d < 80.0:
		d += c.length
	if cp < c.checkpoints.size():
		var limit := fposmod(c.checkpoints[cp] - c.start_s, c.length) + 80.0
		d = minf(d, limit)
	return float(laps) * c.length + d

func position() -> int:
	if player_place > 0:
		return player_place
	var p := _distance(race.player, race.laps_done, race.next_cp)
	var rank := 1
	for m in rivals:
		var rec: Dictionary = records[m]
		if float(rec["finish"]) >= 0.0 or _distance(m, int(rec["laps"]), int(rec["cp"])) > p:
			rank += 1
	return rank

func finish_player() -> void:
	player_place = finish_order.size() + 1
	finish_order.append(race.player)
	set_running(false, false)
