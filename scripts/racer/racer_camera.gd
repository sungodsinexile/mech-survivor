class_name RacerCamera
extends Node3D
## Chase camera. Sits behind and above where you're going (a blend of where you face
## and where you travel, so a slide or drift shows as the body angled across the
## frame). It pulls back and widens with speed. Right stick looks around and springs
## back when you let go. A world-space spring moves the chase root; its child
## pivot adds visual feedback without feeding shake back into spring state.

var player: RacerMech
var cam: Camera3D
var look_yaw := 0.0
var look_pitch := 0.0
var shake := 0.0
var _dir := Vector3.FORWARD
var feedback_pivot: Node3D
var _spring_velocity := Vector3.ZERO
var _last_target := Vector3.ZERO
var _initialized := false
var _phase := 0.0
var _roll := 0.0
var _impact_rumble := 0.0
var _road_rumble := 0.0
var _rumble_timer := 0.0
var _joy_device := -1
var _running_device := -1
# Framing mode is shared across scenes via camera settings.
var framing_mode: int:
	get: return Game.camera_settings.mode
	set(value): Game.camera_settings.mode = clampi(value, 0, 3)


func _ready() -> void:
	top_level = true
	# Camera transforms already follow the player's interpolated position per render frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	name = "ChaseRig"
	feedback_pivot = Node3D.new()
	feedback_pivot.name = "FeedbackPivot"
	add_child(feedback_pivot)
	cam = Camera3D.new()
	cam.name = "ChaseCamera"
	cam.fov = 72.0
	cam.near = 0.3
	cam.far = 6000.0
	feedback_pivot.add_child(cam)
	cam.current = true
	_dir = player.heading


## impulse is world-space camera velocity (m/s), in the incoming momentum direction.
func add_shake(s: float, impulse := Vector3.ZERO) -> void:
	shake = maxf(shake, clampf(s, 0.0, 1.0))
	_impact_rumble = maxf(_impact_rumble, clampf(s, 0.0, 1.0))
	_rumble_timer = 0.0
	if _initialized:
		_spring_velocity += impulse.limit_length(80.0) * Game.camera_settings.number("impact_kick")


## Unit-mass Hooke spring, semi-implicit Euler, at most 1/240 s per substep.
## Interpolate the moving equilibrium during the render interval, not just its end.
static func spring_step(pos: Vector3, vel: Vector3, from: Vector3, to: Vector3,
		dt: float, stiffness: float, damping: float, max_lag: float) -> Array[Vector3]:
	if stiffness <= 0.0 or max_lag <= 0.0:
		return [to, Vector3.ZERO]
	if dt <= 0.0:
		return [pos, vel]
	var steps := maxi(1, ceili(dt * 240.0))
	var h := dt / steps
	for i in steps:
		var equilibrium := from.lerp(to, float(i + 1) / steps)
		vel += ((equilibrium - pos) * stiffness - vel * damping) * h
		pos += vel * h
		# Comfort bound: never leave the mech a long way behind/ahead after a hitch.
		var offset := pos - equilibrium
		if offset.length_squared() > max_lag * max_lag:
			var axis := offset.normalized()
			pos = equilibrium + axis * max_lag
			var target_velocity := (to - from) / dt
			var outward := (vel - target_velocity).dot(axis)
			if outward > 0.0:
				vel -= axis * outward
	return [pos, vel]


func _process(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	# Teleports explicitly invalidate the spring; initialize on the new pose.
	var p := player.get_global_transform_interpolated().origin
	var t := player.tuning
	var settings = Game.camera_settings
	var spd := player.speed()
	var k := clampf(spd / maxf(t.top_speed, 1.0), 0.0, 1.3)
	var vel := player.velocity
	var flat_v := Vector3(vel.x, 0, vel.z)
	var face := Vector3(player.heading.x, 0, player.heading.z).normalized()
	var want := face
	if flat_v.length() > 8.0 and player.spin_t <= 0.0:
		var weight: float = settings.number("velocity_weight")
		match framing_mode:
			1: weight = 0.0
			2: weight = 1.0
			3: weight = smoothstep(8.0, maxf(9.0, t.top_speed), flat_v.length())
		var blended := face * (1.0 - weight) + flat_v.normalized() * weight
		want = blended.normalized() if blended.length_squared() > 0.0001 else _dir
	elif player.spin_t > 0.0:
		want = _dir   # hold still through a spin-out
	# Yaw-only interpolation avoids ambiguous slerp when heading reverses.
	if want.length_squared() > 0.001:
		_dir = _dir.rotated(Vector3.UP, _dir.signed_angle_to(want, Vector3.UP) * (1.0 - exp(-lerpf(settings.number("yaw_low"), settings.number("yaw_high"), minf(k, 1.0)) * dt))).normalized()
	# Look around (right stick), springing back.
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down") if not Game.ui_open else Vector2.ZERO
	look_yaw = lerpf(look_yaw, -look.x * deg_to_rad(settings.number("look_yaw_range")), 1.0 - exp(-settings.number("look_response") * dt))
	look_pitch = lerpf(look_pitch, -look.y, 1.0 - exp(-settings.number("look_response") * dt))
	var d := _dir.rotated(Vector3.UP, look_yaw)
	# Height follows the road's pitch a little (climbs and descents read).
	var vy := clampf(vel.y / maxf(spd, 1.0), -0.5, 0.5) if player.grounded else 0.0
	var dist := lerpf(settings.number("distance_low"), settings.number("distance_high"), minf(k, 1.0))
	var height := lerpf(settings.number("height_low"), settings.number("height_high"), minf(k, 1.0)) + look_pitch * settings.number("look_pitch_range")
	var cam_pos := p + Vector3.UP * height - d * dist + d.cross(Vector3.UP) * settings.number("side_offset") + Vector3.UP * (-vy * dist * 0.5 * settings.number("slope_follow"))
	# Don't dip below the road behind you.
	if player.course != null:
		var ry := player.course.center(player.progress_s).y
		cam_pos.y = maxf(cam_pos.y, ry + 1.5)
	if not _initialized or dt > 0.25:
		global_position = cam_pos
		_spring_velocity = Vector3.ZERO
		_initialized = true
	else:
		var result := spring_step(global_position, _spring_velocity, _last_target, cam_pos, dt,
			settings.number("spring_stiffness"), settings.number("spring_damping"),
			minf(settings.number("spring_max_lag"), dist * 0.75))
		global_position = result[0]
		_spring_velocity = result[1]
	_last_target = cam_pos
	# Keep the existing road clearance guard even when the spring overshoots.
	if player.course != null:
		var floor_y := player.course.center(player.progress_s).y + 1.5
		if global_position.y < floor_y:
			global_position.y = floor_y
			_spring_velocity.y = maxf(0.0, _spring_velocity.y)
	var target := p + Vector3.UP * settings.number("aim_height") + d * settings.number("look_ahead") + Vector3.UP * vy * 10.0 * settings.number("slope_follow")
	look_at(target, Vector3.UP)
	cam.fov = lerpf(cam.fov, lerpf(settings.number("fov_low"), settings.number("fov_high"), clampf((spd - 25.0) / 75.0, 0.0, 1.0)), 1.0 - exp(-settings.number("fov_response") * dt))
	_update_feedback(dt, minf(k, 1.0), cam_pos)
	_update_rumble(dt)


func _update_feedback(dt: float, speed_ratio: float, equilibrium: Vector3) -> void:
	var settings = Game.camera_settings
	_phase += dt * TAU
	var freq: float = settings.number("shake_frequency")
	# Continuous, deterministic oscillation instead of a random offset every frame.
	var amplitude: float = shake * shake * settings.number("shake_amount")
	var wave := Vector3(sin(_phase * freq), sin(_phase * freq * 1.37), sin(_phase * freq * 0.73))
	feedback_pivot.position = Vector3(wave.x * 0.55, wave.y * 0.38, 0.0) * amplitude
	var lateral_lag := (global_position - equilibrium).dot(global_basis.x)
	var bank := clampf(lateral_lag / 6.0, -1.0, 1.0)
	var wobble: float = settings.number("wobble_amount")
	var roll_target := deg_to_rad(wobble) * (bank * 0.8 + sin(_phase * 2.0) * speed_ratio * 0.2)
	_roll = lerpf(_roll, roll_target, 1.0 - exp(-8.0 * dt))
	feedback_pivot.rotation = Vector3(wave.y * 0.025 * amplitude, wave.x * 0.015 * amplitude,
		_roll + wave.z * 0.035 * amplitude)
	shake *= exp(-settings.number("shake_decay") * dt)
	if shake < 0.001:
		shake = 0.0


## Road feel is proportional to speed, not throttle. Drift deliberately softens it.
static func road_rumble(speed: float, top_speed: float, grounded: bool, drifting: bool,
		drift_retained: float) -> float:
	var amount := smoothstep(3.0, maxf(4.0, top_speed), speed)
	if not grounded:
		return amount * 0.1
	return amount * drift_retained if drifting else amount


func _input(event: InputEvent) -> void:
	# The most recently used pad owns feedback; a single connected pad is the fallback.
	if (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.35):
		_joy_device = event.device


func _update_rumble(dt: float) -> void:
	if Game.ui_open or player.locked or not player.is_physics_processing() or player.bot != null or not DisplayServer.window_is_focused():
		_stop_rumble()
		return
	var devices := Input.get_connected_joypads()
	if not devices.has(_joy_device):
		_joy_device = devices[0] if devices.size() == 1 else -1
	if _joy_device < 0:
		_stop_rumble()
		return
	if _running_device >= 0 and _running_device != _joy_device:
		Input.stop_joy_vibration(_running_device)
		_running_device = -1
		_rumble_timer = 0.0
	var settings = Game.camera_settings
	var speed := Vector3(player.velocity.x, 0.0, player.velocity.z).length()
	var desired: float = road_rumble(speed, player.tuning.top_speed, player.grounded, player.drifting, settings.number("rumble_drift"))
	_road_rumble = lerpf(_road_rumble, desired, 1.0 - exp(-12.0 * dt))
	_impact_rumble *= exp(-8.0 * dt)
	_rumble_timer -= dt
	if _rumble_timer <= 0.0:
		var base: float = _road_rumble * settings.number("rumble_strength")
		var impact: float = _impact_rumble * settings.number("rumble_impact")
		# Short pulses expire even if focus or gameplay processing is lost.
		if base + impact > 0.005:
			Input.start_joy_vibration(_joy_device, clampf(base + impact * 0.30, 0.0, 1.0),
				clampf(base * 0.40 + impact, 0.0, 1.0), 0.16)
			_running_device = _joy_device
		elif _running_device >= 0:
			Input.stop_joy_vibration(_running_device)
			_running_device = -1
		_rumble_timer = 0.08


func _stop_rumble() -> void:
	if _running_device >= 0:
		Input.stop_joy_vibration(_running_device)
	_running_device = -1
	_road_rumble = 0.0
	_impact_rumble = 0.0
	_rumble_timer = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_stop_rumble()


func _exit_tree() -> void:
	_stop_rumble()


func reset_lab_camera() -> void:
	_dir = Vector3(player.heading.x, 0.0, player.heading.z).normalized()
	if _dir.is_zero_approx():
		_dir = Vector3.FORWARD
	look_yaw = 0.0
	look_pitch = 0.0
	shake = 0.0
	_phase = 0.0
	_roll = 0.0
	_initialized = false
	_spring_velocity = Vector3.ZERO
	feedback_pivot.transform = Transform3D.IDENTITY
	_stop_rumble()
	cam.fov = lerpf(Game.camera_settings.number("fov_low"), Game.camera_settings.number("fov_high"), clampf((player.speed() - 25.0) / 75.0, 0.0, 1.0))
