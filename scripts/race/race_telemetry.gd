extends RefCounted
## Passive race recording. Sample state at 10 Hz; integrate controls every physics tick.
## No AI plans, raycasts, disk writes, or extra physics simulation while driving.

const PERIOD := 0.1
const MAX_ROWS := 120000
const DIRECTORY := "user://race_telemetry"
const COLUMNS := [
	"time_s", "interval_s", "laps_completed", "next_checkpoint", "station_m", "lateral_m",
	"position_x", "position_y", "position_z", "velocity_x", "velocity_y", "velocity_z",
	"heading_x", "heading_y", "heading_z", "speed_mps", "min_speed_mps", "max_speed_mps",
	"throttle", "steer", "brake", "boost_requested", "jump_held", "side_command", "vector_x", "vector_y",
	"mean_throttle", "mean_steer", "mean_abs_steer", "mean_brake", "full_throttle_s",
	"grounded_s", "ground_full_throttle_s", "ground_coast_s", "brake_input_s", "ground_nondrift_brake_s", "drift_s", "boost_request_s",
	"boost_active_s", "jet_s", "vector_request_s", "side_request_ticks", "jump_press_ticks", "grounded", "drifting", "boosting", "jetting",
	"slip_rad", "yaw_requested_rad_s", "yaw_applied_rad_s", "grip_yaw_limit_rad_s",
	"energy", "armor", "boost_spent", "armor_boost_spent", "fuel_regained", "armor_regained",
	"impact_spent", "slide_speed_lost_mps", "side_count", "side_spent", "hybrid_sustain_spent",
	"crashes", "scrapes", "contacts", "hard_landings", "falls", "deaths", "resets",
	"melee_presses", "melee_hits", "wrong_way", "finished", "ai_target_speed_mps",
	"ai_throttle_reason", "ai_brake_reason", "ai_plan_mode", "ai_plans", "ai_rollouts", "ai_lift_reason_seconds",
	"ai_preview_hazard", "ai_preview_lane_m", "ai_familiarity_laps", "ai_landing_target_m",
	"ai_landing_hazard", "ai_preview_updates", "ai_landing_plans", "race_recovering",
	"ai_escape_state", "ai_escape_attempts", "ai_retry_lane_m", "ai_retry_lane_count", "propulsion_active_s", "energy_empty_s", "propulsion_committed", "propulsion_ready",
	"melee_attempts", "attack_ready_windows", "attack_ready_seconds", "reflex_hits",
	"ranged_presses", "ranged_shots", "ranged_hits", "ranged_spent", "ranged_ready_windows", "ranged_ready_seconds", "ranged_lock_acquisitions", "ranged_lateral_delta_v",
	"slope_speed_gained_mps", "slope_speed_lost_mps", "landing_speed_retained_mps", "floor_normal_y",
	"nav_reason", "nav_plan_ms", "nav_world_queries_total", "nav_cache_hits_total", "nav_links_total", "nav_blocked_links_total",
	"grinding", "grind_rail", "grind_mounts", "grind_station_m", "grind_distance_m", "grind_entry_speed_mps", "grind_exit_speed_mps", "grind_exit",
	"ai_rail_state", "ai_rail_attempts", "ai_rail_successes", "ai_rail_last_reason",
	"ai_route_comparisons", "ai_route_rail", "ai_route_alternative", "ai_route_prefers_rail",
	"ai_route_rail_eta_s", "ai_route_alternative_eta_s", "ai_route_cost_gain_s",
	"validated_progress_m", "drift_initiations", "spinout_s", "destruction_recovery_s"
]

var metadata := {}
var settings_history: Array = []
var racers: Array = []
var events: Array = []
var row_count := 0
var truncated := false
var elapsed := 0.0
var _next_sample := PERIOD
var _reset_counts := {}
var _last_settings := {}
var _started := false
var capture_ticks := 0
var capture_usec := 0
var peak_capture_usec := 0

func started() -> bool:
	return _started

func _q(v: float) -> float:
	return snappedf(v, 0.001) if is_finite(v) else 0.0

func _settings(_r) -> Dictionary:
	var tuning := {}
	for entry in racers:
		var m: RacerMech = entry.body
		var values := {}
		for key in TuningStore.props(m.tuning):
			values[key] = m.tuning.get(key)
		tuning[entry.id] = values
	var p = Game.pilot_settings
	return {"rival_detail_mode":Game.rival_detail_mode, "experiments": Game.experiment_snapshot(), "speed_feel": Game.fx_settings.enabled.duplicate(), "frames": tuning,
		"predictive": {"horizon": p.horizon, "replan": p.replan, "margin": p.margin,
			"confidence": p.confidence, "reserve": p.reserve, "armor_reserve": p.armor_reserve, "efficient_propulsion": p.efficient_propulsion, "boost_start_buffer": p.boost_start_buffer, "familiarity": p.familiarity, "active_escape": p.active_escape, "crest_hold_fraction": p.crest_hold_fraction}}

func note_settings(r) -> void:
	if not _started or truncated: return
	var current := _settings(r)
	if current != _last_settings:
		settings_history.append({"time_s": _q(r.run_t), "values": current})
		_last_settings = current

func begin(r) -> void:
	_started = true
	var c: Course = r.course
	var section_start: Variant = null
	var section_end: Variant = null
	if r.section_test and c is AuthoredCourse:
		section_start = c.data.section_start
		section_end = c.data.section_end
	metadata = {"schema_version": 11, "course_id": Game.course_id,
		"course_title": Game.course_id.trim_prefix(TrackCatalog.PREFIX).uri_decode() if c is AuthoredCourse else Race.course_name(Game.course_id),
		"track_revision": (c as AuthoredCourse).data.fingerprint if c is AuthoredCourse else "",
		"length_m": c.length, "start_s_m": c.start_s, "finish_s_m": c.finish_s,
		"checkpoints_m": Array(c.checkpoints), "race_mode": Game.race_mode, "ai_policy_requested": Game.ai_skill,
		"racer_count_requested": Game.racer_count if r.pack!=null else 1,
		"rival_frame_overrides": Array(Game.rival_frames),
		"section_test": r.section_test, "sample_hz": 1.0/PERIOD,
		"section_start_m": section_start,
		"section_end_m": section_end,
		"physics_hz": Engine.physics_ticks_per_second,
		"recorded_utc": Time.get_datetime_string_from_system(true),
		"max_rows": MAX_ROWS}
	if c is FreeformCourse:
		metadata["world_id"]=c.world_id
		metadata["layout_id"]=c.layout_id
		metadata["track_revision"]=c.revision
	metadata["grind_rails"]=Array(c.grind_rails.map(func(rail): return {"path":str(c.grind_rail_root().get_path_to(rail)), "length_m":rail.length_m()}))
	var bodies: Array = [r.player]
	if r.pack != null: bodies.append_array(r.pack.rivals)
	for i in bodies.size():
		var m: RacerMech = bodies[i]
		var info := {"id": "P1" if i == 0 else "AI%02d" % i, "name": str(m.name),
			"frame": m.tuning.frame_id, "is_player": i == 0}
		if m.is_rival and m.bot != null:
			info["ai_policy"] = m.bot.driver_kind if "driver_kind" in m.bot else ("predictive" if r.course.gap1<=r.course.gap0 else "legacy_jump")
			info["aggression"] = m.bot.aggression
			if "pilot_profile" in m.bot:
				info["rail_interest"]=m.bot.pilot_profile.rail_interest
				info["traversal_caution"]=m.bot.pilot_profile.traversal_caution
			info["initial_lane_m"] = m.bot.lane
		var entry := {"id": info.id, "body": m, "info": info, "samples": [],
			"window": _window(), "last_progress": {}, "last_time": -1.0, "done": false,
			"was_drifting": m.drifting, "drift_initiations": 0}
		racers.append(entry)
		_reset_counts[m] = 0
		_observe_progress(r, entry)
		_emit_row(r, entry)
	note_settings(r)

func _window() -> Dictionary:
	return {"dt": 0.0, "throttle": 0.0, "steer": 0.0, "abs_steer": 0.0,
		"brake": 0.0, "full": 0.0, "ground": 0.0, "ground_full": 0.0, "ground_coast": 0.0, "brake_time": 0.0,
		"braking": 0.0, "drift": 0.0, "boost_req": 0.0, "boost": 0.0,
		"jet": 0.0, "vector": 0.0, "side_ticks": 0, "jump_ticks": 0,
		"propulsion": 0.0, "empty": 0.0, "spinout": 0.0, "destruction_recovery": 0.0, "lift_reasons": {}, "min_speed": INF, "max_speed": 0.0}

func _progress(r, m: RacerMech) -> Dictionary:
	if m == r.player:
		return {"laps": r.laps_done, "cp": r.next_cp, "resets": int(_reset_counts.get(m, 0)),
			"finished": r.state in ["finished", "arrived"]}
	var rec: Dictionary = r.pack.records[m]
	return {"laps": int(rec.laps), "cp": int(rec.cp), "resets": int(rec.resets),
		"finished": float(rec.finish) >= 0.0}

func _observe_progress(r, e: Dictionary) -> void:
	var p := _progress(r, e.body)
	if p != e.last_progress:
		events.append({"time_s": _q(r.run_t), "racer": e.id, "type": "progress",
			"laps_completed": p.laps, "next_checkpoint": p.cp,
			"resets": p.resets, "finished": p.finished,
			"station_m": _q(e.body.progress_s), "speed_mps": _q(e.body.speed())})
		e.last_progress = p

## Called by real reset paths; player counters are not otherwise kept by Race.
func note_reset(r, m: RacerMech, reason: String) -> void:
	if not _started or truncated: return
	_reset_counts[m] = int(_reset_counts.get(m, 0)) + 1
	for e in racers:
		if e.body == m:
			events.append({"time_s": _q(r.run_t), "racer": e.id,
				"type": "reset", "reason": reason, "station_m": _q(m.progress_s)})
			break

func capture(r, dt: float) -> void:
	if not _started or truncated: return
	var start_usec := Time.get_ticks_usec()
	elapsed = r.run_t
	var sample := elapsed + 0.00001 >= _next_sample
	for e in racers:
		if e.done: continue
		var m: RacerMech = e.body
		var w: Dictionary = e.window
		w.dt += dt
		w.throttle += m.throttle_in*dt
		w.steer += m.steer_in*dt
		w.abs_steer += absf(m.steer_in)*dt
		w.brake += m.brake_in*dt
		if m.throttle_in >= 0.99: w.full += dt
		if m.grounded:
			w.ground += dt
			if m.throttle_in >= 0.99: w.ground_full += dt
			if m.throttle_in < 0.05: w.ground_coast += dt
			if m.throttle_in < 0.99 and m.bot != null and "throttle_reason" in m.bot:
				var reason: String = m.bot.throttle_reason
				if reason.is_empty(): reason = "unspecified"
				w.lift_reasons[reason] = float(w.lift_reasons.get(reason, 0.0))+dt
		if m.brake_in > 0.05:
			w.brake_time += dt
			if m.grounded and not m.drifting: w.braking += dt
		if m.drifting:
			w.drift += dt
			if not e.was_drifting: e.drift_initiations+=1
		e.was_drifting=m.drifting
		if m.spin_t>0.0: w.spinout+=dt
		if m.race_recovering: w.destruction_recovery+=dt
		if m.boost_held: w.boost_req += dt
		if m.boosting: w.boost += dt
		if m.propulsion_active_tick and not m.race_recovering: w.propulsion += dt
		if m.fuel <= 0.0: w.empty += dt
		if m.jetting: w.jet += dt
		if m.vector_in != Vector2.ZERO: w.vector += dt
		if absf(m.side_in)>0.5: w.side_ticks += 1
		if m.jump_pressed: w.jump_ticks += 1
		var speed := m.speed()
		w.min_speed = minf(w.min_speed, speed)
		w.max_speed = maxf(w.max_speed, speed)
		_observe_progress(r, e)
		var finished: bool = e.last_progress.finished
		if sample or finished or r.state in ["finished", "arrived"]:
			_emit_row(r, e)
		e.done = finished
	if sample:
		while _next_sample <= elapsed+0.00001: _next_sample += PERIOD
	if row_count >= MAX_ROWS: truncated = true
	var cost := Time.get_ticks_usec()-start_usec
	capture_ticks += 1
	capture_usec += cost
	peak_capture_usec = maxi(peak_capture_usec, cost)

func _row(r, e: Dictionary) -> Array:
	var m: RacerMech = e.body
	var w: Dictionary = e.window
	var dur: float = w.dt
	var div := maxf(dur, 0.000001)
	var p := _progress(r, m)
	var pos := m.global_position
	var v := m.velocity
	var h := m.heading
	var s := m.progress_s
	var lateral: float = (pos-r.course.center(s)).dot(r.course.lateral_dir(s))
	var ai: Object = m.bot
	var has_rail: bool = ai != null and "rail_control" in ai
	var comparison: Dictionary=ai.rail_control.last_comparison if has_rail else {}
	var predictive: bool = ai != null and "corridor" in ai and ai.corridor != null
	var freeform: bool = r.course is FreeformCourse
	var has_stats: bool = predictive or (ai != null and "policy_route" in ai and ai.policy_route != null)
	var target_speed: Variant = null
	var pack_distance: Variant = null
	if has_stats: target_speed = _q(ai.target_speed)
	if r.pack != null: pack_distance = _q(r.pack._distance(m,p.laps,p.cp))
	return [
		_q(r.run_t), _q(dur), p.laps, p.cp, _q(s), _q(lateral),
		_q(pos.x), _q(pos.y), _q(pos.z), _q(v.x), _q(v.y), _q(v.z),
		_q(h.x), _q(h.y), _q(h.z), _q(m.speed()),
		_q(w.min_speed if dur > 0.0 else m.speed()), _q(w.max_speed if dur > 0.0 else m.speed()),
		_q(m.throttle_in), _q(m.steer_in), _q(m.brake_in), m.boost_held, m.jump_held,
		_q(m.side_in), _q(m.vector_in.x), _q(m.vector_in.y),
		_q(w.throttle/div), _q(w.steer/div), _q(w.abs_steer/div), _q(w.brake/div), _q(w.full),
		_q(w.ground), _q(w.ground_full), _q(w.ground_coast), _q(w.brake_time), _q(w.braking), _q(w.drift), _q(w.boost_req),
		_q(w.boost), _q(w.jet), _q(w.vector), w.side_ticks, w.jump_ticks, m.grounded, m.drifting, m.boosting, m.jetting,
		_q(m.slip), _q(m.yaw_requested), _q(m.yaw_applied), _q(m.grip_yaw_limit),
		_q(m.fuel), _q(m.armor_charge), _q(m.boost_spent), _q(m.armor_boost_spent),
		_q(m.fuel_regained), _q(m.armor_regained), _q(m.impact_spent), _q(m.slide_speed_lost),
		m.side_count, _q(m.side_spent), _q(m.hybrid_sustain_spent),
		m.crashes, m.scrapes, m.contact_hits, m.hard_landings, m.falls, m.deaths, p.resets,
		m.melee_presses, m.melee_hits, m.wrong_way, p.finished,
		target_speed, ai.throttle_reason if has_stats else "",
		ai.brake_reason if has_stats else "", str(ai.selected.get("mode", "")) if has_stats else "",
		ai.plans if has_stats else null, ai.simulations if has_stats else null, w.lift_reasons.duplicate(),
		str(ai.corridor.preview_hint.get("name", "")) if predictive else "",
		ai.corridor.preview_hint.get("lane", null) if predictive else null,
		ai.completed_laps if predictive else null, ai.landing_hint.get("lane", null) if predictive else null,
		str(ai.landing_hint.get("hazard", "")) if predictive else "",
		ai.preview_updates if predictive else null, ai.landing_plans if predictive else null, m.race_recovering,
		ai.escape_state if predictive else "", ai.escape_attempts if predictive else null,
		ai.last_retry_lane if predictive and not ai.retry_lanes.is_empty() else null, ai.retry_lanes.size() if predictive else null,
		_q(w.propulsion), _q(w.empty), m.propulsion_committed, m.can_begin_propulsion(),
		m.melee_attempts, m.attack_ready_windows, _q(m.attack_ready_seconds), m.reflex_hits,
		m.ranged_presses, m.ranged_shots, m.ranged_hits, _q(m.ranged_spent), m.ranged_ready_windows, _q(m.ranged_ready_seconds), m.ranged_lock_acquisitions, _q(m.ranged_lateral_delta_v),
		_q(m.slope_speed_gained), _q(m.slope_speed_lost), _q(m.landing_speed_retained), _q(m.floor_n.y),
		ai.reason if predictive and freeform else "", ai.last_plan_ms if predictive and freeform else null,
		r.course.query_count if freeform else null, r.course.cache_hits if freeform else null,
		r.course.link_count if freeform else null, r.course.blocked_count if freeform else null,
		m.grinding(), str(r.course.grind_rail_root().get_path_to(m.grind_rail)) if m.grinding() else "", m.grind_mounts,
		_q(m.grind_station), _q(m.grind_distance), _q(m.grind_entry_speed), _q(m.grind_exit_speed), m.grind_exit,
		ai.rail_control.state if has_rail else "", ai.rail_control.attempts if has_rail else null,
		ai.rail_control.successes if has_rail else null, ai.rail_control.last_reason if has_rail else "",
		ai.rail_control.comparison_count if has_rail else null, comparison.get("rail",""), comparison.get("other_mode",""),
		comparison.get("take_rail",null), comparison.get("rail_eta",null), comparison.get("other_eta",null) if float(comparison.get("other_eta",-1.0))>=0.0 else null, comparison.get("gain",null),
		pack_distance,
		e.drift_initiations, _q(w.spinout), _q(w.destruction_recovery)
	]

func _emit_row(r, e: Dictionary) -> void:
	if row_count >= MAX_ROWS: return
	e.samples.append(_row(r, e))
	e.last_time = r.run_t
	e.window = _window()
	row_count += 1

func status() -> String:
	if not _started: return "Race data: recording starts at GO."
	return "Race data: %.1fs • %d racers • %d samples%s" % [elapsed, racers.size(), row_count,
		" • recording limit reached" if truncated else ""]

## Derived only when saving. Keep the existing rows, events and live tick cost unchanged.
## Open stretches are in station order. One summary per stretch, even on repeated laps.
func _route_summary(g: TrackGeometry, rows: Array) -> Dictionary:
	if rows.is_empty(): return {}
	var time := COLUMNS.find("time_s")
	var station := COLUMNS.find("station_m")
	var validated := COLUMNS.find("validated_progress_m")
	var resets := COLUMNS.find("resets")
	var cp := COLUMNS.find("next_checkpoint")
	var starts := PackedFloat64Array()
	var visits := []
	for stretch in g.open_stretches:
		starts.append(stretch.s0)
		visits.append({"from_m": _q(stretch.s0), "to_m": _q(stretch.s1),
			"first_seen_s": null, "first_exit_s": null, "resets": 0})
	var previous: Array = rows[0]
	var active := -1
	var anchor: Array = rows[0]
	var longest: Variant = null
	var distance := 0.0
	var high := 0.0
	for row: Array in rows:
		var s: float = row[station]
		var advance := g.delta(previous[station], s)
		var reset_count := int(row[resets]) - int(previous[resets])
		if active >= 0:
			var visit: Dictionary = visits[active]
			if reset_count > 0:
				visit.resets += reset_count
			elif visit.first_exit_s == null and float(previous[station])+advance >= g.open_stretches[active].s1:
				visit.first_exit_s = row[time]
		active = starts.bsearch(s, false)-1
		if active >= 0:
			if s >= g.open_stretches[active].s1: active = -1
			elif visits[active].first_seen_s == null: visits[active].first_seen_s = row[time]
		# Count time spent stuck or regaining lost ground. Prefer the same
		# checkpoint-constrained progress as live ranking when a pack exists.
		if row[validated] != null:
			advance = float(row[validated])-float(previous[validated])
		distance += advance
		if distance >= high+5.0:
			high = distance
			anchor = row
		var duration := _q(float(row[time])-float(anchor[time]))
		if duration >= 2.0 and (longest == null or duration > longest.duration_s):
			longest = {"from_s": anchor[time], "duration_s": duration, "station_m": anchor[station],
				"road_points": g.segment_nodes(g.idx(anchor[station])), "next_checkpoint": anchor[cp],
				"resets": int(row[resets])-int(anchor[resets])}
		previous = row
	return {"finished": previous[COLUMNS.find("finished")], "last_time_s": previous[time],
		"last_station_m": previous[station], "road_points": g.segment_nodes(g.idx(previous[station])),
		"next_checkpoint": previous[cp], "resets": previous[resets],
		"longest_stall": longest, "open_ground": visits}

func export_data(r, directory := DIRECTORY) -> Dictionary:
	if not _started: return {"ok": false, "message": "Start a race before saving data."}
	note_settings(r)
	var records: Array = []
	var route_summary := {}
	for e in racers:
		var samples: Array = e.samples.duplicate()
		# Include unsampled interval on a mid-race pause without consuming it.
		if not truncated and not e.done and r.run_t > float(e.last_time)+0.00001:
			samples.append(_row(r, e))
		records.append({"racer": e.info, "samples": samples})
		if r.course is AuthoredCourse:
			route_summary[e.id] = _route_summary(r.course.data, samples)
	var payload := {"metadata": metadata, "columns": COLUMNS, "settings_history": settings_history,
		"events": events, "racers": records, "recorded_duration_s": _q(elapsed),
		"race_elapsed_s": _q(r.run_t), "race_state": r.state, "truncated": truncated,
		"recorder_cpu": {"capture_ticks": capture_ticks, "mean_usec": float(capture_usec)/maxi(1, capture_ticks), "peak_usec": peak_capture_usec}}
	if not route_summary.is_empty(): payload["route_summary"] = route_summary
	var absolute := ProjectSettings.globalize_path(directory)
	var err := DirAccess.make_dir_recursive_absolute(absolute)
	if err != OK: return {"ok": false, "message": "Cannot create telemetry folder: "+error_string(err)}
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var filename := "framecross_race_%s_%d.json" % [stamp, Time.get_ticks_usec()]
	var path := absolute.path_join(filename)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return {"ok": false, "message": "Cannot save race data: "+error_string(FileAccess.get_open_error())}
	file.store_string(JSON.stringify(payload))
	file.flush()
	err = file.get_error()
	file.close()
	if err != OK: return {"ok": false, "message": "Race data write failed: "+error_string(err)}
	return {"ok": true, "path": path, "message": "Saved "+filename}
