extends "res://tests/probe_base.gd"
## Regression on the actual triangle-mesh mountain descent. Run:
## godot --headless --fixed-fps 60 --path . -- --course=descent --test=res://tests/slope_camera_probe.gd --shared-tuning
## The old smooth-plane probe could not reveal backface seam contacts.

class HoldThrottle:
	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle": 1.0}

func _run() -> void:
	await _frames(4)
	check("descent course selected", race.course is DescentCourse)
	if fails > 0:
		get_tree().quit(1)
		return
	race.set_physics_process(false)
	var c := race.course
	var m := player
	m.tuning = TuningStore.runtime_preset("light")
	# Start on the long, straight 20-degree road, aligned to its actual tangent.
	var station := 440.0
	var xf := c.respawn_xform(station)
	m.reset_lab_state(xf, m.tuning.top_speed, true)
	m.bot = HoldThrottle.new()
	m.locked = false
	var contact_ticks := 0
	for i in 180:
		await _frames(1)
		contact_ticks = contact_ticks + 1 if m.grounded else 0
		if contact_ticks >= 20: break
	check("settled on the descending road", contact_ticks >= 20)
	var previous_pitch := m.rig._slope_pitch
	var previous_aim := asin(clampf(-m.rig.global_basis.z.y,-1.0,1.0))
	var previous_speed := m.speed()
	var previous_y := m.rig._last_target.y - m.global_position.y
	var peak_pitch := 0.0
	var peak_aim := 0.0
	var peak_height := 0.0
	var peak_speed_loss := 0.0
	var unsupported := 0
	for i in 150:
		await _frames(1)
		var pitch := m.rig._slope_pitch
		var aim := asin(clampf(-m.rig.global_basis.z.y,-1.0,1.0))
		var height := m.rig._last_target.y - m.global_position.y
		peak_pitch=maxf(peak_pitch,absf(pitch-previous_pitch))
		peak_aim=maxf(peak_aim,absf(rad_to_deg(aim-previous_aim)))
		peak_height=maxf(peak_height,absf(height-previous_y))
		peak_speed_loss=maxf(peak_speed_loss,previous_speed-m.speed())
		if not m.grounded: unsupported += 1
		previous_pitch=pitch
		previous_aim=aim
		previous_y=height
		previous_speed=m.speed()
	print("[descent camera] speed=",m.kmh()," peak pitch step=",peak_pitch," peak aim step deg=",peak_aim," target height step=",peak_height," per-tick speed loss=",peak_speed_loss," unsupported ticks=",unsupported)
	check("no repeated floor detachments", unsupported == 0)
	check("benign road seams do not erase speed", peak_speed_loss < 1.0)
	check("smooth pitch tracking", peak_pitch < 0.025 and peak_aim < 1.0)
	check("camera chase height does not pulse", peak_height < 0.25)
	check("downhill speed meaningfully exceeds base speed",m.speed() > m.tuning.top_speed*1.12)
	check("no real collision or hard landing",m.crashes==0 and m.hard_landings==0)
	get_tree().quit(1 if fails else 0)
