class_name RacePack
extends Node
## Three-lap race session, with checkpoint-validated progress for each rival.
## The time-trial ghost remains a separate mode: no mixed best-lap records.
const LAPS := 3
const Predictive := preload("res://scripts/race/predictive_driver.gd")
const Driver := preload("res://scripts/race/racing_driver.gd")
const Line := preload("res://scripts/race/racing_line.gd")
const NAMES := ["MICA", "FERRITE", "KITE", "BASALT"]
const COLORS := [Color(0.8, 0.3, 0.4), Color(0.8, 0.7, 0.2), Color(0.55, 0.45, 1.0), Color(0.25, 0.9, 0.5)]
var race: Race
var rivals: Array[RacerMech] = []
var records := {}
var finish_order: Array[RacerMech] = []
var player_place := 0

func setup(r: Race) -> void:
	race = r
	var c := race.course
	# Grid is forward of the timing line, but before the first checkpoint.
	race.player.place_at(_grid_transform(c.start_s + 16.0, 0.0))
	race.last_cp_s = c.start_s + 16.0
	var shared_line: Line = Line.new(c) if c.gap1 <= c.gap0 and Game.ai_skill != "classic" else null
	for i in NAMES.size():
		var m := RacerMech.new()
		m.name = NAMES[i]
		m.is_rival = true
		m.pack_contact = true
		m.tuning = TuningStore.runtime_preset("light" if i % 2 == 0 else "heavy")
		m.course = c
		var driver: Driver = Predictive.new(c) if Game.ai_skill == "predictive" else Driver.new(c)
		driver.configure(Game.ai_skill, shared_line)
		if driver is Predictive: driver.phase_offset = i*0.065
		driver.route = "high"
		driver.lane = [-6.0, 6.0, -6.0, 6.0][i]
		driver.aggression = [0.64, 0.58, 0.52, 0.68][i]
		driver.reserve = [0.28, 0.38, 0.45, 0.33][i]
		if Game.ai_skill != "classic" and c.gap1 > c.gap0:
			driver.aggression = 0.82 if Game.ai_skill == "expert" else 0.70
		m.bot = driver
		m.locked = true
		add_child(m)
		var s := c.start_s + (26.0 if i < 2 else 6.0)
		m.place_at(_grid_transform(s, driver.lane))
		m.model.mat_trim.albedo_color = COLORS[i]
		m.model.mat_glow.albedo_color = COLORS[i]
		var label := Label3D.new()
		label.text = NAMES[i]
		label.position = Vector3(0, 6.8, 0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 48
		label.pixel_size = 0.025
		label.outline_size = 8
		label.modulate = COLORS[i]
		m.model.add_child(label)
		rivals.append(m)
		records[m] = {"laps": 0, "cp": 0, "last_s": s, "previous_s": m.progress_s, "finish": -1.0, "stuck": 0.0, "peak": 0.0, "lap_start": 0.0, "best_lap": 0.0, "resets": 0}
		m.fell.connect(_respawn.bind(m))
	var peers: Array[RacerMech] = [race.player]
	peers.append_array(rivals)
	for m in rivals:
		m.bot.peers = peers

func _grid_transform(s: float, lateral: float) -> Transform3D:
	var xf := race.course.respawn_xform(s)
	xf.origin += race.course.lateral_dir(s) * lateral
	return xf

func set_running(running: bool, unlocked: bool) -> void:
	for m in rivals:
		var active: bool = float(records[m]["finish"]) < 0.0
		m.set_physics_process(running and active)
		m.locked = not unlocked or not active

func _respawn(m: RacerMech, reason := "fall/reset") -> void:
	var rec: Dictionary = records[m]
	if float(rec["finish"]) >= 0.0:
		return
	var reset_lane := float(m.bot.lane)
	if m.bot is Predictive and race.course.gap1 <= race.course.gap0:
		reset_lane = m.bot.safe_reset_lane(float(rec["last_s"]),m)
	m.place_at(_grid_transform(float(rec["last_s"]), reset_lane), 0.0, m.resource_mode == "legacy")
	if m.bot.has_method("reset_plan"):
		m.bot.reset_plan()
		print("[predictive reset] ",m.name," ",reason," checkpoint=",rec["last_s"]," lane=",reset_lane)
	rec["resets"] = int(rec.get("resets",0))+1
	rec["stuck"] = 0.0
	rec["previous_s"] = m.progress_s
	# Place_at clears speed and uses the same checkpoint/reset rules as P1.

func tick(dt: float) -> void:
	var c := race.course
	for m in rivals:
		var rec: Dictionary = records[m]
		if float(rec["finish"]) >= 0.0:
			continue
		rec["peak"] = maxf(float(rec["peak"]), m.kmh())
		var s := m.progress_s
		var previous: float = rec["previous_s"]
		rec["previous_s"] = s
		# A rival that is genuinely stranded uses the same reset-to-checkpoint action
		# as the player, losing time and keeping depleted experimental reserves.
		var no_progress := m.speed()<5.0
		if m.bot is Predictive:
			no_progress = no_progress or c.delta_s(previous,s)<=0.1
		rec["stuck"] = float(rec["stuck"]) + dt if no_progress else 0.0
		if float(rec["stuck"]) > (6.0 if m.bot is Predictive else 4.0):
			_respawn(m,"no forward progress")
			continue
		if m.global_position.y <= c.center(s).y - 6.0 or m.wrong_way:
			continue
		var cp: int = rec["cp"]
		if cp < c.checkpoints.size():
			var d := c.delta_s(c.checkpoints[cp], s)
			if (c as AuthoredCourse).crossed_gate(previous,s,m.global_position,c.checkpoints[cp]) if c is AuthoredCourse else (d >= 0.0 and d < 80.0):
				rec["last_s"] = c.checkpoints[cp]
				rec["cp"] = cp + 1
		else:
			var d := c.delta_s(c.start_s, s)
			if (c as AuthoredCourse).crossed_gate(previous,s,m.global_position,c.start_s) if c is AuthoredCourse else (d >= 0.0 and d < 80.0):
				rec["laps"] = int(rec["laps"]) + 1
				var lap_time := race.run_t - float(rec["lap_start"])
				rec["lap_start"] = race.run_t
				rec["best_lap"] = lap_time if float(rec["best_lap"]) <= 0.0 else minf(float(rec["best_lap"]), lap_time)
				print("[rival lap] %s  %s  %s" % [m.name, m.tuning.frame_id, Race.fmt_time(lap_time)])
				rec["cp"] = 0
				rec["last_s"] = c.start_s
				if int(rec["laps"]) >= LAPS:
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
	var d := fposmod(m.progress_s - c.start_s, c.length)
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
