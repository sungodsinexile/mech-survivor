extends Node
## Run: godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --lab-test
var lab: Node
var failures := 0

func _ready() -> void:
	call_deferred("_run")

func check(label: String, ok: bool) -> void:
	print("[lab test] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

class HoldThrottle:
	func drive(_mech) -> Dictionary:
		return {"throttle": 1.0}


func _run() -> void:
	await frames(3)
	for i in lab.NAMES.size():
		lab.scenario = i
		lab.reset_trial()
		check("initial state: " + lab.NAMES[i], lab.player.global_position.is_equal_approx(lab.STARTS[i]) and is_equal_approx(lab.player.speed(), lab.SPEEDS[i]) and lab.player.crashes == 0 and lab.telemetry.rows.is_empty())
		await frames(100)
		check("recorded physics: " + lab.NAMES[i], lab.telemetry.rows.size() > 0 and lab.telemetry.rows[0].size() == lab.telemetry.HEADER.split(",").size())
	# Controlled rule probes: same impact/airborne state, different experiment flags.
	lab.scenario = 2
	lab.reset_trial()
	var m: RacerMech = lab.player
	m.bot = HoldThrottle.new()
	await frames(260)
	check("wall lane produces a crash", m.crashes > 0)
	m.bot = null
	lab.scenario = 3
	lab.reset_trial()
	m.bot = HoldThrottle.new()
	var peak_y := 0.0
	for i in 270:
		await frames(1)
		peak_y = maxf(peak_y, m.global_position.y)
	check("ramp lane gains elevation", peak_y > 3.0)
	m.bot = null
	lab.scenario = 2
	lab.reset_trial()
	m._crash(m.global_position, Vector3.BACK, Vector3.FORWARD * 45.0)
	var forced_velocity := m.velocity
	check("forced recovery locks control", m.spin_t > 0.0)
	lab.toggle_recovery()
	m._crash(m.global_position, Vector3.BACK, Vector3.FORWARD * 45.0)
	check("active recovery keeps same impact penalty, no lockout", m.spin_t == 0.0 and m.velocity.is_equal_approx(forced_velocity))
	lab.scenario = 4
	lab.reset_trial()
	m.steer_in = 1.0
	m._air(0.5)
	check("stock alignment redirects horizontal motion", absf(m.velocity.x) > 0.1)
	check("active recovery opt-in resets trial", lab.player.active_recovery and lab.telemetry.rows.is_empty())
	lab.toggle_air_alignment()
	check("air alignment off", is_zero_approx(lab.player.air_alignment_rate))
	m.steer_in = 1.0
	m._air(0.5)
	check("alignment off changes heading, not horizontal velocity", absf(m.heading.x) > 0.01 and absf(m.velocity.x) < 0.001)
	lab.cycle_camera()
	check("camera changes", lab.player.rig.framing_mode == 1)
	await frames(100)
	Game.ui_open = true
	await frames(2)
	var n: int = lab.telemetry.rows.size()
	await frames(10)
	check("menu pauses samples", lab.telemetry.rows.size() == n)
	Game.ui_open = false
	await frames(10)
	check("resume records", lab.telemetry.rows.size() > n)
	var msg: String = lab.telemetry.export_csv()
	check("CSV exports", msg.begins_with("Saved: ") and FileAccess.file_exists(msg.trim_prefix("Saved: ")))
	if msg.begins_with("Saved: "):
		var path := msg.trim_prefix("Saved: ")
		var file := FileAccess.open(path, FileAccess.READ)
		check("CSV header matches", file != null and file.get_line() == lab.telemetry.HEADER)
		if file != null:
			file.close()
		check("JSON metadata exported", FileAccess.file_exists(path.trim_suffix(".csv") + ".json"))
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path.trim_suffix(".csv") + ".json")
	Game.ui_open = true
	await frames(2)
	m.tuning.accel += 1.0
	Game.ui_open = false
	await frames(2)
	check("tuning changes restart trial and resnapshot", lab.telemetry.rows.is_empty() and not lab.telemetry.tuning_changed())
	# Exercise actual menu callbacks, not just the underlying lab methods.
	DevMenu.open()
	var previous: int = lab.scenario
	for b in DevMenu._lab_buttons:
		if b.text == "Next lab scenario":
			b.pressed.emit()
			break
	check("menu scenario action routes and closes menu", lab.scenario == (previous + 1) % lab.NAMES.size() and not Game.ui_open)
	print("[lab test] %d failures" % failures)
	get_tree().quit(1 if failures else 0)
