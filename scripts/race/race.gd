class_name Race
extends Node3D
## Solo time trial or three-lap pack race. A 3-2-1 standing start just past the line,
## then lap after lap. Checkpoints every 250 m give split deltas against your best lap;
## your best lap (per frame) is saved with its ghost, which races you from then on.
## Fall into the chasm (or hold △) and you're back at the last checkpoint at a
## standstill: the time it costs is the penalty.
## D-pad ◀ ▶ switches frame (and restarts); Start restarts; Esc for the menu.

const COUNTDOWN := 3.0
const Telemetry = preload("res://scripts/race/race_telemetry.gd")
const GHOST_EVERY := 2          # record every 2nd physics frame (30 Hz)

var telemetry := Telemetry.new()
var director := preload("res://scripts/race/pursuit_director.gd").new()
var _telemetry_paused := false
var course: Course
var player: RacerMech
var hud: RaceHud
var _profile_label: Label
var _profile_delay := 0.0
var ghost_model: RacerModel
var pack: RacePack
var pack_grid: Array[Vector2] = []

var state := "countdown"
var _initial_recharge_scale := 1.0
var _mixed_resource_run := false
var count_t := COUNTDOWN
var lap := 1
var lap_t := 0.0
var run_t := 0.0
var last_lap := 0.0
var best_lap := 0.0
var laps_done := 0
var next_cp := 0
var last_cp_s := 0.0
var splits := PackedFloat32Array()        # this lap
var best_splits := PackedFloat32Array()   # the best lap's
var last_delta := 0.0
var delta_t := 0.0
var lap_crashes := 0
var lap_falls := 0
var _rec: Array = []                      # [t, Transform3D] this lap
var _ghost: Array = []                    # best lap
var _frame_i := 0
var _fade := 0.0
var section_test := false
var _previous_s := 0.0
var _previous_position := Vector3.ZERO
var _freeform_checked := false
var _ground_read := false
const SafeRecovery := preload("res://scripts/race/safe_recovery.gd")
var _lost_in_pursuit := false
var safe_recovery := SafeRecovery.new()
var _course_error := ""
var section_exit_speed := 0.0
# Point to point: "arrived" lets the machine roll to a stop behind the result.
var arrival_delta := 0.0
var arrival_first := true
var _off_t := 0.0


var trial_targets := []

func _ready() -> void:
	if Campaign.begin_scene(self):
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	Game.race_profile.reset()
	if "--profile-ai" in OS.get_cmdline_user_args():
		Game.set_ai_profile(true)
	if not Game.race_startup_applied:
		Game.race_startup_applied = true
		if "--technical" in OS.get_cmdline_user_args():
			Game.course_id = "technical"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--course="):
				Game.course_id = a.trim_prefix("--course=")
				# Godot decodes command-line percent escapes before scripts see them.
				# Restore the catalog's canonical ID for filenames containing spaces.
				if Game.course_id.begins_with(TrackCatalog.PREFIX):
					var raw := Game.course_id.trim_prefix(TrackCatalog.PREFIX).uri_decode()
					var canonical := TrackCatalog.id_for(TrackCatalog.ROOT+raw+".tscn")
					if not canonical.is_empty(): Game.course_id=canonical
		if "--heavy" in OS.get_cmdline_user_args():
			Game.frame_id = "heavy"
		if "--section" in OS.get_cmdline_user_args():
			Game.section_test = true
		if "--pack" in OS.get_cmdline_user_args():
			Game.race_mode = "pack"
	match Game.course_id:
		"technical": course = TechnicalCourse.new()
		"speedway": course = SpeedwayCourse.new()
		"ridgeline": course = RidgelineCourse.new()
		"descent": course = DescentCourse.new()
		_:
			if Game.course_id.begins_with(TrackCatalog.PREFIX):
				var source := TrackCatalog.layout(Game.course_id)
				var data := TrackCatalog.compile_layout(Game.course_id,source)
				if data != null and data.errors.is_empty():
					var authored := AuthoredCourse.new()
					authored.data = data
					course = authored
					if Game.section_test and Game.drive_from.get("course","")==Game.course_id:
						data.begin_section_at(float(Game.drive_from["s"]),float(Game.drive_from["speed_kmh"])/3.6)
					section_test = (Game.section_test or data.is_test_road()) and data.section_start >= 0.0
					if section_test: Game.race_mode = "trial"
					var issues := data.session_errors(section_test,Game.race_mode=="pack")
					if not issues.is_empty():
						# Try solo on a closed route that cannot safely hold a pack.
						if not section_test and Game.race_mode=="pack" and data.solo_errors.is_empty():
							Game.race_mode="trial"
							_course_error="Pack unavailable: "+"; ".join(issues)+" — using solo"
						elif not section_test and data.section_start>=0 and data.section_errors.is_empty():
							section_test=true
							Game.race_mode="trial"
							_course_error="Full race unavailable: "+"; ".join(issues)+" — using section"
						else:
							_course_error="Session unavailable: "+"; ".join(issues)+" — loaded proving ground"
							course=null
							authored.free()
							Game.course_id="original"
							section_test=false
					Game.section_test=section_test
				else:
					_course_error = "Invalid course: " + ("missing file" if data == null else "; ".join(data.errors)) + " — loaded proving ground"
					push_error(_course_error)
					Game.course_id = "original"
					Game.section_test = false
				if course is AuthoredCourse: course.source_layout = source
				elif source != null: source.free()
			if Game.course_id.begins_with(FreeformCatalog.PREFIX):
				var layout := FreeformCatalog.layout(Game.course_id)
				if layout != null:
					var freeform := FreeformCourse.new()
					if freeform.configure(layout,Game.course_id):
						course = freeform
						if Game.race_mode=="pack" and Game.ai_skill!="predictive":
							_course_error="Freeform Phase 1 supports Predictive only; requested policy unavailable — solo session"
							Game.race_mode="trial"
					else:
						_course_error="Invalid freeform layout: "+"; ".join(freeform.errors)
						freeform.dispose_unattached()
						freeform.free()
				else: _course_error="Missing freeform layout"
				if course == null: Game.course_id="original"
			if course == null: course = Course.new()
	if not section_test: Game.section_test = false
	course.name = "Course"
	add_child(course)
	_environment()
	course.register_grind_rails()
	course.register_movers()
	add_child(SpeedRefs.new(course))
	if not section_test:
		pack_grid = RacePack.available_grid(course)
	if Game.race_mode == "pack" and pack_grid.size() < Game.MIN_RACERS:
		Game.race_mode = "trial"
		_course_error = "Pack unavailable: no safe starting grid — using solo"
	elif Game.race_mode == "pack" and pack_grid.size() < Game.racer_count:
		_course_error = "Grid fits %d of %d requested racers — using %d" % [pack_grid.size(),Game.racer_count,pack_grid.size()]
	player = RacerMech.new()
	player.name = "Player"
	player.course = course
	player.grind_rails.assign(course.grind_rails)
	player.pack_contact = Game.race_mode == "pack"
	add_child(player)
	_grid()
	if player.pack_contact:
		pack = RacePack.new()
		pack.name = "RacePack"
		add_child(pack)
		pack.setup(self)
	if not section_test:
		player.prepare_opening_charge()
		if pack != null:
			for rival in pack.rivals:
				rival.prepare_opening_charge()
	_previous_s = player.progress_s
	_previous_position = player.global_position
	ghost_model = RacerModel.new()
	ghost_model.setup(Game.frame_id, true)
	ghost_model.visible = false
	add_child(ghost_model)
	_initial_recharge_scale = Game.boost_recharge_scale
	if trial_targets.is_empty(): _load_best()
	hud = RaceHud.new()
	hud.race = self
	hud.player = player
	add_child(hud)
	_profile_label = Label.new()
	hud.add_child(_profile_label)
	_profile_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_profile_label.offset_left = -340.0
	_profile_label.offset_right = -16.0
	_profile_label.offset_top = 110.0
	_profile_label.add_theme_font_size_override("font_size",14)
	_profile_label.add_theme_color_override("font_color",Color.WHITE)
	_profile_label.add_theme_color_override("font_shadow_color",Color.BLACK)
	_profile_label.add_theme_constant_override("shadow_offset_x",2)
	_profile_label.add_theme_constant_override("shadow_offset_y",2)
	_profile_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_profile_label.hide()
	if not Campaign.active:
		var tp := TuningPanel.new()
		tp.player = player
		add_child(tp)
	add_child(StyleDirector.new())
	if not Campaign.active:
		add_child(preload("res://scripts/ui/race_photo.gd").new())
	if course is AuthoredCourse:
		director.preview = Game.get_meta("moment_preview","")
		if Game.has_meta("moment_preview"): Game.remove_meta("moment_preview")
		if section_test and director.preview != "": count_t = 0.0
	player.fell.connect(_on_fell)
	player.destroyed.connect(_on_destroyed)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not _course_error.is_empty():
		print("[session] ",_course_error)
		Game.say(_course_error, Color.ORANGE)
	var tests := []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			tests.append(arg.substr(7))
	for path in tests:
		var probe: Node = load(path).new()
		probe.set("race", self)
		probe.set("player", player)
		add_child(probe)


## Run after course scenery enters the tree. A stage can supply either component
## independently. StyleDirector manages only the defaults here under Race.
func _environment() -> void:
	var worlds := course.find_children("*", "WorldEnvironment", true, false)
	if not worlds.any(func(world: WorldEnvironment) -> bool: return world.environment != null):
		var we := WorldEnvironment.new()
		var env := Environment.new()
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		sky.sky_material = ProceduralSkyMaterial.new()
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.fog_enabled = true
		env.fog_density = 0.0012
		env.glow_enabled = false
		we.environment = env
		add_child(we)
	if course.find_children("*", "DirectionalLight3D", true, false).is_empty():
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-52, 35, 0)
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 300.0
		add_child(sun)


func _grid() -> void:
	var s := (course as AuthoredCourse).data.section_start if section_test else course.start_s + (0.0 if course is FreeformCourse else 6.0)
	player.place_at(course.respawn_xform(s))
	player.locked = true
	last_cp_s = s


func _ghost_path() -> String:
	return ghost_path_for(Game.course_id, Game.frame_id, (course as AuthoredCourse).data.fingerprint if course is AuthoredCourse else "")


static func ghost_path_for(course_id: String, frame_id: String, revision := "") -> String:
	if course_id.begins_with(FreeformCatalog.PREFIX):
		if revision.is_empty(): revision=FreeformCatalog.revision(course_id)
		if not revision.is_empty(): course_id += "_" + revision
	if course_id.begins_with(TrackCatalog.PREFIX):
		if revision.is_empty():
			var data := TrackCatalog.compile(course_id)
			if data != null: revision = data.fingerprint
		if not revision.is_empty(): course_id += "_" + revision
	var suffix := "_" + Game.boost_input_mode if Game.boost_input_mode != "buttons" else ""
	if Game.boost_speed_mode == "resource": suffix += "_resource_speed"
	if Game.start_energy_empty: suffix += "_empty"
	if Game.armor_active_only: suffix += "_committed"
	if not is_equal_approx(Game.boost_recharge_scale, 1.0): suffix += "_charge%d" % roundi(Game.boost_recharge_scale * 100.0)
	return "user://best_momentum_%s_%s_separate_sustained%s.dat" % [course_id, frame_id, suffix]


func _load_best() -> void:
	if section_test or pack != null or _testing() or not FileAccess.file_exists(_ghost_path()):
		return
	var f := FileAccess.open(_ghost_path(), FileAccess.READ)
	if f == null:
		return
	var d = f.get_var()
	if d is Dictionary and d.get("len", 0.0) == course.length:
		best_lap = d["best"]
		best_splits = d["splits"]
		_ghost = d["ghost"]


func _save_best() -> void:
	if section_test or pack != null or _testing() or _mixed_resource_run:
		return
	var f := FileAccess.open(_ghost_path(), FileAccess.WRITE)
	if f != null:
		f.store_var({"best": best_lap, "splits": best_splits, "ghost": _ghost, "len": course.length})


func _testing() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test="):
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_open: return
	if director.intro.playing and event.is_action_pressed("restart"):
		if not director.intro.moment.skippable: return
		director.intro.skip = true
		get_viewport().set_input_as_handled()
		return
	if Campaign.active: return
	if event.is_action_pressed("restart"):
		Sfx.play("race_reset")
		get_tree().reload_current_scene()
	elif event.is_action_pressed("frame_next") or event.is_action_pressed("frame_prev"):
		switch_frame(RigFrames.next(Game.frame_id, 1 if event.is_action_pressed("frame_next") else -1))


func switch_frame(id := "") -> void:
	Game.frame_id = id if id != "" else RigFrames.next(Game.frame_id)
	get_tree().reload_current_scene()



func _process(dt: float) -> void:
	if not is_instance_valid(_profile_label): return
	_profile_label.visible=Game.ai_profile
	if not Game.ai_profile: return
	_profile_delay-=dt
	if _profile_delay>0.0: return
	_profile_delay=0.3
	var info := Game.race_profile.summary()
	if pack!=null:
		var plans := 0
		var rolls := 0
		var routine := 0
		var closest: RacerMech
		var distance := INF
		for m in pack.rivals:
			plans+=m.bot.plans
			rolls+=m.bot.simulations
			routine+=m.bot.routine_plans
			var d := m.global_position.distance_squared_to(player.global_position)
			if d<distance:
				distance=d
				closest=m
		info += "\nDriver: %s | Plans %d | Routine %d | Rollouts %d" % ["legacy jump" if course.gap1>course.gap0 else Game.ai_skill,plans,routine,rolls]
		if closest!=null and ("policy_route" in closest.bot or ("corridor" in closest.bot and closest.bot.corridor!=null)):
			info += "\n%s: %d km/h | envelope %d" % [closest.name,roundi(closest.kmh()),roundi(closest.bot.target_speed*3.6)]
			info += "\nThrottle %d%% | full %.0f%% (ground)" % [roundi(closest.throttle_in*100.0),100.0*closest.bot.full_throttle_seconds/maxf(0.001,closest.bot.grounded_input_seconds)]
			info += "\n%s" % (closest.bot.throttle_reason if closest.bot.throttle_reason!="" else str(closest.bot.selected.get("mode","launch")))
	_profile_label.text=info


func _physics_process(dt: float) -> void:
	if course is AuthoredCourse and not _ground_read:
		_ground_read=true
		course.read_ground()
		if course.ground!=null and pack!=null: pack.ground_was_read()
		# Driving from a point on open ground: stand on the floor that is really there.
		if section_test and course.data.in_open(course.data.section_start): _grid()
	if course is FreeformCourse and not _freeform_checked:
		_freeform_checked=true
		var diagnostics: Array[Dictionary]=course.spawn_clearance_diagnostics(pack.rivals.size()+1 if pack!=null else 1)
		FreeformLayout.save_clearance_report(Game.course_id,diagnostics)
		if not diagnostics.is_empty():
			_course_error="Invalid freeform grid/reset"
			var messages := PackedStringArray()
			for diagnostic in diagnostics:
				messages.append(diagnostic.message)
				push_error(diagnostic.message)
			hud.show_clearance_failure(messages)
			state="finished"
	if not is_equal_approx(Game.boost_recharge_scale, _initial_recharge_scale):
		_mixed_resource_run = true
	player.set_physics_process(not Game.ui_open and state != "finished" and not player.race_recovering)
	if pack != null:
		pack.set_running(not Game.ui_open and state != "finished", state == "run")
	if Game.ui_open:
		_telemetry_paused = true
		return
	if _telemetry_paused:
		_telemetry_paused = false
		telemetry.note_settings(self)
	if course is AuthoredCourse:
		director.tick(self,dt)
		if director.intro.playing:
			player.set_physics_process(false)
			if pack != null: pack.set_running(false,true)
			return
	if state == "finished":
		return
	if state == "arrived":
		player.velocity = player.velocity.move_toward(Vector3(0.0, player.velocity.y, 0.0), 32.0 * dt)
		return
	_fade = maxf(0.0, _fade - dt * 2.0)
	delta_t = maxf(0.0, delta_t - dt)
	if state == "countdown":
		var before := int(ceil(count_t))
		count_t -= dt
		if int(ceil(count_t)) != before and count_t > 0.0:
			Sfx.play("countdown")
		if count_t <= 0.0:
			state = "run"
			player.locked = false
			if section_test and (course as AuthoredCourse).data.version==2:
				_apply_section_entry()
			if pack != null:
				pack.set_running(true, true)
			telemetry.begin(self)
			Sfx.play("go")
		return
	lap_t += dt
	run_t += dt
	course.move_things(run_t)
	_frame_i += 1
	if not section_test and trial_targets.is_empty() and _frame_i % GHOST_EVERY == 0:
		_rec.append([lap_t, player.model.global_transform])
	if pack != null:
		pack.tick(dt)
	if player.race_recovering:
		if player.tick_race_recovery(dt):
			player.end_race_recovery()
			_respawn_destroyed_player()
			player.set_physics_process(true)
		telemetry.capture(self,dt)
		return
	if course is AuthoredCourse and course.uses_world_bounds() and player.obstruction.trapped(player,dt):
		_on_fell(true)
		return
	if section_test:
		var authored := course as AuthoredCourse
		if authored.crossed_gate(_previous_s, player.progress_s, player.global_position, authored.data.section_end):
			section_exit_speed = player.kmh()
			state = "finished"
			player.locked = true
			print("[section] %.2fs exit %.1f km/h charge %.2f shunts %d crashes %d falls %d" % [lap_t,player.kmh(),player.fuel,player.side_count,player.crashes,player.falls])
	else:
		_off_t = _off_t + dt if player.grounded and course.off_course(player.global_position, player.progress_s) else 0.0
		if _off_t > 0.5:
			_off_t = 0.0
			player.falls += 1
			_on_fell()
		_checkpoints()
		if course is AuthoredCourse and course.uses_world_bounds():
			safe_recovery.record(player,course,dt,laps_done,next_cp,last_cp_s)
	_previous_s = player.progress_s
	_previous_position = player.global_position
	if pack == null and not section_test and trial_targets.is_empty():
		_play_ghost()
	telemetry.capture(self, dt)


func _checkpoints() -> void:
	var s := player.progress_s
	if course is FreeformCourse:
		if not course.crossed_gate_volume(next_cp,_previous_position,player.global_position): return
		if next_cp>=course.checkpoints.size():
			_finish_lap()
		else:
			splits.append(lap_t)
			last_cp_s=course.checkpoints[next_cp]
			if best_splits.size()>next_cp:
				last_delta=lap_t-best_splits[next_cp]
				delta_t=2.5
			next_cp+=1
		return
	if course is AuthoredCourse:
		var last_gate := course.finish_s if course.finish_s >= 0.0 else course.start_s
		var gate := course.checkpoints[next_cp] if next_cp < course.checkpoints.size() else last_gate
		var valid: bool = course.world_gate_crossed(_previous_position,player.global_position,gate) if course.uses_world_bounds() else course.crossed_gate(_previous_s,s,player.global_position,gate)
		if not valid: return
		if next_cp >= course.checkpoints.size():
			_finish_lap()
		else:
			splits.append(lap_t)
			last_cp_s = gate
			if best_splits.size() > next_cp:
				last_delta = lap_t-best_splits[next_cp]
				delta_t = 2.5
			next_cp += 1
		return
	var on_road := player.global_position.y > course.center(s).y - 6.0
	if not on_road or (pack != null and player.wrong_way):
		return
	var cps := course.checkpoints
	if next_cp < cps.size():
		var d := course.delta_s(cps[next_cp], s)
		if d >= 0.0 and d < 80.0:
			splits.append(lap_t)
			last_cp_s = cps[next_cp]
			if best_splits.size() > next_cp:
				last_delta = lap_t - best_splits[next_cp]
				delta_t = 2.5
			next_cp += 1
	else:
		var d := course.delta_s(course.finish_s if course.finish_s >= 0.0 else course.start_s, s)
		if d >= 0.0 and d < 80.0:
			_finish_lap()


func _finish_lap() -> void:
	last_lap = lap_t
	laps_done += 1
	if player.bot!=null and "completed_laps" in player.bot: player.bot.completed_laps=laps_done
	if not trial_targets.is_empty():
		if course.finish_s >= 0.0 or laps_done >= RacePack.LAPS:
			state = "finished"
			player.locked = true
			player.set_physics_process(false)
		else:
			Sfx.play("lap")
			_next_lap()
		return
	if course.finish_s>=0.0 and pack!=null:
		print("[finish] %s  crashes %d falls %d" % [fmt_time(lap_t),player.crashes,player.falls])
		pack.finish_player()
		state = "finished"
		player.locked = true
		player.set_physics_process(false)
		return
	arrival_first = best_lap <= 0.0
	arrival_delta = lap_t - best_lap
	var best := best_lap <= 0.0 or lap_t < best_lap
	# The finish has its own signal (RaceAudio), so the last lap doesn't also chime.
	var final := course.finish_s >= 0.0 or (pack != null and laps_done >= RacePack.LAPS)
	if best:
		best_lap = lap_t
		best_splits = splits.duplicate()
		_ghost = _rec.duplicate()
		_save_best()
		Game.style_event.emit("NEW BEST  %s" % fmt_time(lap_t), 0.0)
		if not final:
			Sfx.play("best_lap")
	else:
		Game.style_event.emit("LAP  %s  (%s)" % [fmt_time(lap_t), fmt_delta(lap_t - best_lap)], 0.0)
		if not final:
			Sfx.play("lap")
	print("[lap] %d  %s  best %s  crashes %d falls %d" % [lap, fmt_time(lap_t), fmt_time(best_lap), player.crashes - lap_crashes, player.falls - lap_falls])
	if course.finish_s >= 0.0:
		state = "arrived"
		player.locked = true
		return
	print("[resources] cumulative thrust %.2f impact %.2f regained %.2f contacts %d" % [player.boost_spent, player.impact_spent, player.fuel_regained, player.contact_hits])
	_next_lap()
	if pack != null and laps_done >= RacePack.LAPS:
		pack.finish_player()
		state = "finished"
		player.locked = true
		player.set_physics_process(false)


func _next_lap() -> void:
	lap += 1
	lap_t = 0.0
	next_cp = 0
	splits = PackedFloat32Array()
	_rec = []
	last_cp_s = course.start_s
	lap_crashes = player.crashes
	lap_falls = player.falls


func _play_ghost() -> void:
	if _ghost.is_empty():
		ghost_model.visible = false
		return
	var t := lap_t
	var last: Array = _ghost[_ghost.size() - 1]
	if t > float(last[0]):
		ghost_model.visible = false
		return
	# Binary search the sample.
	var lo := 0
	var hi := _ghost.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if float(_ghost[mid][0]) <= t:
			lo = mid
		else:
			hi = mid
	var a: Array = _ghost[lo]
	var b: Array = _ghost[hi]
	var k := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0)
	var xa: Transform3D = a[1]
	var xb: Transform3D = b[1]
	ghost_model.global_transform = xa.interpolate_with(xb, k)
	ghost_model.visible = true


func _apply_section_entry() -> void:
	var d := (course as AuthoredCourse).data
	player.place_at(course.respawn_xform(d.section_start),d.section_speed)
	player.fuel=player.tuning.fuel_max*clampf(d.section_charge,0,1)
	player.armor_charge=player.tuning.armor_max # section charge controls energy; zero armor is lethal
	_previous_s=player.progress_s

func _on_destroyed() -> void:
	_lost_in_pursuit = director.active >= 0 and not director.retry.is_empty() and director.rams.phase != director.rams.Phase.DOWN
	if Game.race_recovery_delay>0.0 and state=="run":
		player.begin_race_recovery(Game.race_recovery_delay)
		Game.style_event.emit("FRAME LOST", 0.0)
		return
	_respawn_destroyed_player()


func _respawn_destroyed_player() -> void:
	telemetry.note_reset(self, player, "armor depleted")
	_fade = 1.0
	if _lost_in_pursuit:
		_lost_in_pursuit = false
		director.retry_after_loss(self)
		return
	var s := last_cp_s
	if section_test and course is AuthoredCourse:
		s = (course as AuthoredCourse).data.section_start
	var xf := course.respawn_xform(s)
	if not section_test and course is AuthoredCourse and course.uses_world_bounds():
		xf=safe_recovery.choose(player,course,laps_done,next_cp,xf)
	player.place_at(xf, 0.0, true)
	player._propulsion_release_required=true
	if player.bot!=null and player.bot.has_method("reset_plan"): player.bot.reset_plan()
	_previous_s = player.progress_s
	_previous_position = player.global_position
	Game.style_event.emit("BACK ON TRACK", 0.0)
	Sfx.play("respawn")


func _on_fell(trapped := false) -> void:
	telemetry.note_reset(self, player, "trapped" if trapped else "fall / manual reset / off course")
	_fade = 1.0
	if not trapped and director.catch_back_out(self): return
	var s := last_cp_s
	if section_test and (course as AuthoredCourse).data.version==2:
		_apply_section_entry()
	else:
		var xf := course.respawn_xform(s)
		if course is AuthoredCourse and course.uses_world_bounds():
			xf=safe_recovery.choose(player,course,laps_done,next_cp,xf,12.0 if trapped else 0.0)
		player.place_at(xf, 0.0, false)
	if player.bot!=null and player.bot.has_method("reset_plan"): player.bot.reset_plan()
	_previous_s = player.progress_s
	_previous_position = player.global_position
	Game.style_event.emit("BACK ON TRACK", 0.0)
	Sfx.play("fall")


static func course_name(id: String) -> String:
	if id.begins_with(FreeformCatalog.PREFIX): return FreeformCatalog.title(id).to_upper()
	if id.begins_with(TrackCatalog.PREFIX): return TrackCatalog.title(id).to_upper()
	match id:
		"technical": return "TECHNICAL CIRCUIT"
		"speedway": return "SPEEDWAY"
		"ridgeline": return "RIDGELINE"
		"descent": return "MOUNTAIN DESCENT"
		_: return "PROVING GROUND"


static func fmt_time(t: float) -> String:
	if t <= 0.0:
		return "--:--.--"
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


static func fmt_delta(d: float) -> String:
	return ("+%.2f" % d) if d >= 0.0 else ("−%.2f" % -d)
