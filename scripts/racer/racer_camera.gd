class_name RacerCamera
extends Node3D
## Chase camera. Sits behind and above where you're going (a blend of where you face
## and where you travel, so a slide or drift shows as the body angled across the
## frame). It pulls back and widens with speed. Right stick looks around and springs
## back when you let go. A world-space spring moves the chase root; its child
## pivot adds visual feedback without feeding shake back into spring state.

var player: RacerMech
var pursuit_distance := 2.6
var pursuit_height := 6.0
var pursuit_pull := 0.0      # 0 normal chase, 1 pursuit framing. Not scaled by motion comfort.
## The boss to keep in shot, and half its current width. Null when there is nothing to frame.
var pursuit_boss: Node3D
var pursuit_half := 17.0
var pursuit_reach := 80.0    # the furthest the camera may pull back for it
var pursuit_share := 0.4     # how much of it to keep in shot once it is far behind
var _reach := 0.0            # extra pull-back in use, in metres
const BOSS_TALL := 23.0
const BOSS_LONG := 9.0       # half
const RISE := 0.28           # climbs this much for every metre of extra pull-back
## Ram framing. `pursuit_shot` swings out to the far side to show the boss lining up on your
## shoulder. `pursuit_close` then drops in behind you for the pass. Both run 0 to 1.
var pursuit_shot := 0.0
var pursuit_close := 0.0
var pursuit_side := 1.0      # which side the camera takes: 1 right, -1 left
var _shot := 0.0
var _close := 0.0
#                  back  height side  aim sideways, ahead, up  fov
const RAM_WIDE := [78.0, 10.0, 17.0, -20.0, 26.0, 3.5, 66.0]
const RAM_NEAR := [36.0, 5.5, 3.5, -7.0, 30.0, 5.0, 66.0]
var cam: Camera3D
var look_yaw := 0.0
var look_pitch := 0.0
var shake := 0.0
## 0 to 1: boosting hard near the top of the FOV ramp. Drives the outline shake. Speed alone
## never raises it, because normal driving can already fill the ramp.
var strain := 0.0
## 1 the moment boost lights, then falling to 0. No tilt or shake, only a short push outward.
var boost_kick := 0.0
const KICK_FALL := 0.5       # seconds
const KICK_REARM := 0.35     # boost must rest this long, so thrust flickering at top speed cannot pulse
var _boost_rest := 1.0
var _kick_shown := 0.0
var _fov := 0.0              # eased FOV without the kick
const STRAIN_FROM := 0.6   # begins at this share of the FOV ramp this machine can reach
var _dir := Vector3.FORWARD
var feedback_pivot: Node3D
var _spring_velocity := Vector3.ZERO
var _last_target := Vector3.ZERO
var _initialized := false
# Presentation-only road pitch/height. The collision solver may discard
# velocity.y or make tiny contact corrections while the road is continuous.
var _slope_pitch := 0.0
var _visual_y := 0.0
const SLOPE_RESPONSE := 10.0
const HEIGHT_RESPONSE := 16.0
const MAX_HEIGHT_CORRECTION := 0.35
var _phase := 0.0
var _roll := 0.0
var _impact_rumble := 0.0
var _road_rumble := 0.0
var _rumble_timer := 0.0
var _rumble_refresh := 0.0
var _last_motors := Vector2.ZERO
# Avoid frequent driver restarts while keeping a bounded watchdog if processing stops.
const RUMBLE_UPDATE_INTERVAL := 0.10
const RUMBLE_REFRESH_INTERVAL := 0.80
const RUMBLE_DURATION := 1.20
const RUMBLE_CHANGE_THRESHOLD := 0.025
var _joy_device := -1
var _running_device := -1
var _burn_t := -1.0          # seconds into this armor burn, -1 when there is none
## Metres from the racer to the camera now, for anything that must stay out of shot.
var back_now: float:
	get: return global_position.distance_to(player.global_position)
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
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.fov = Game.camera_settings.fov_target(player.speed())
	_fov = cam.fov
	cam.near = 0.3
	cam.far = 100000.0
	feedback_pivot.add_child(cam)
	cam.current = true
	_dir = player.heading


## impulse is world-space camera velocity (m/s), in the incoming momentum direction.
func add_shake(s: float, impulse := Vector3.ZERO) -> void:
	shake = maxf(shake, clampf(s, 0.0, 1.0))
	_impact_rumble = maxf(_impact_rumble, clampf(s, 0.0, 1.0))
	_rumble_timer = 0.0
	if _initialized and Game.camera_settings.spring_enabled():
		_spring_velocity += impulse.limit_length(80.0) * Game.camera_settings.number("impact_kick") * Game.camera_settings.number("motion_amount")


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


## Reconstruct rise from horizontal travel and the support plane. Do not use
## the solver's vertical velocity: it is zeroed on some grounded contacts.
static func road_rise(flat: Vector3, normal: Vector3) -> float:
	return -flat.dot(normal) / normal.y if normal.y > 0.6 else 0.0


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
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down") if not Game.ui_open and Game.boost_input_mode == "buttons" else Vector2.ZERO
	look_yaw = lerpf(look_yaw, -look.x * deg_to_rad(settings.number("look_yaw_range")), 1.0 - exp(-settings.number("look_response") * dt))
	look_pitch = lerpf(look_pitch, -look.y, 1.0 - exp(-settings.number("look_response") * dt))
	var d := _dir.rotated(Vector3.UP, look_yaw)
	# Use the support plane rather than transient collision velocity for
	# slope framing. A rendered camera must not alternate between level
	# and downhill aim on adjoining triangles or on a one-tick contact loss.
	var rise := vel.y
	var pitch_target := 0.0
	if player.grounded:
		var n := player.floor_n
		# The center ray avoids capsule edge normals on mesh seams.
		if player.ride_n.y > 0.6 and player.ride_n.dot(n) > 0.94:
			n = player.ride_n
		rise = road_rise(flat_v, n)
		pitch_target = clampf(rise / maxf(Vector2(flat_v.length(), rise).length(), 1.0), -0.5, 0.5)
	elif vel.y < 0.0:
		# A hop keeps the view level. A long fall tips it down, so you can see where you land.
		pitch_target = clampf(vel.y / maxf(spd, 1.0), -0.7, 0.0) * smoothstep(0.8, 2.0, player.air_t)
	if not _initialized or dt > 0.25:
		_slope_pitch = pitch_target
		_visual_y = p.y
	else:
		_slope_pitch = lerpf(_slope_pitch, pitch_target, 1.0 - exp(-SLOPE_RESPONSE * dt))
		# Follow continuous vertical travel without adding the usual lag of a
		# position low-pass on a fast descent. Filter only collision residuals,
		# bounded to 35 cm, a small fraction of the chassis height.
		var predicted_y := _visual_y + rise * dt
		_visual_y = clampf(lerpf(predicted_y, p.y, 1.0 - exp(-HEIGHT_RESPONSE * dt)), p.y - MAX_HEIGHT_CORRECTION, p.y + MAX_HEIGHT_CORRECTION)
	p.y = _visual_y
	var vy := _slope_pitch
	var framing_ratio := minf(k, 1.0) * settings.number("speed_framing")
	var dist := lerpf(settings.number("distance_low"), settings.number("distance_high"), framing_ratio)
	var height := lerpf(settings.number("height_low"), settings.number("height_high"), framing_ratio) + look_pitch * settings.number("look_pitch_range")
	dist = lerpf(dist,settings.number("distance_high") * pursuit_distance,pursuit_pull)
	height += pursuit_pull * pursuit_height
	# Motion comfort tames the sideways swing. The pull-back is framing, so it always applies in full.
	_shot = lerpf(_shot,pursuit_shot*pursuit_pull*settings.number("motion_amount"),1.0-exp(-14.0*dt))
	_close = lerpf(_close,pursuit_close,1.0-exp(-14.0*dt))
	var ram := []
	for i in RAM_WIDE.size(): ram.append(lerpf(RAM_WIDE[i],RAM_NEAR[i],_close))
	dist = lerpf(dist,ram[0],_shot)
	height = lerpf(height,ram[1],_shot)
	var across := d.cross(Vector3.UP) * pursuit_side
	var target := p + Vector3.UP * settings.number("aim_height") + d * settings.number("look_ahead") + Vector3.UP * vy * 10.0 * settings.number("slope_follow")
	target = target.lerp(p + Vector3.UP * float(ram[5]) + d * float(ram[4]) + across * float(ram[3]),_shot)
	var root := p + Vector3.UP * height - d * dist + across * float(ram[2]) * _shot + d.cross(Vector3.UP) * settings.number("side_offset") + Vector3.UP * (-vy * dist * 0.5 * settings.number("slope_follow"))
	var extra := _boss_reach(p, d, root, target, dist) * pursuit_pull
	# Out briskly, back in gently.
	_reach = lerpf(_reach, extra, 1.0 - exp(-(4.5 if extra > _reach else 1.8) * dt))
	dist += _reach
	var cam_pos := root + (Vector3.UP * RISE - d) * _reach
	# Don't dip below the road behind you.
	if player.course != null:
		var ry := player.course.center(player.progress_s).y
		cam_pos.y = maxf(cam_pos.y, ry + 1.5)
	if not _initialized or dt > 0.25 or not settings.spring_enabled():
		global_position = cam_pos
		_spring_velocity = Vector3.ZERO
		_initialized = true
	else:
		var result := spring_step(global_position, _spring_velocity, _last_target, cam_pos, dt,
			settings.number("spring_stiffness"), settings.number("spring_damping"),
			minf(settings.number("spring_max_lag"), dist * 0.75) * settings.number("motion_amount"))
		global_position = result[0]
		_spring_velocity = result[1]
	_last_target = cam_pos
	# Keep the existing road clearance guard even when the spring overshoots.
	if player.course != null:
		var floor_y := player.course.center(player.progress_s).y + 1.5
		if global_position.y < floor_y:
			global_position.y = floor_y
			_spring_velocity.y = maxf(0.0, _spring_velocity.y)
	look_at(target, Vector3.UP)
	var desired_fov: float = lerpf(settings.fov_target(spd),ram[6],_shot)
	if is_zero_approx(settings.number("fov_boost")):
		_fov = desired_fov
	else:
		_fov = lerpf(_fov, desired_fov, 1.0 - exp(-settings.number("fov_response") * dt))
	if not Game.ui_open:
		if player.boosting:
			if _boost_rest >= KICK_REARM:
				boost_kick = 1.0
			_boost_rest = 0.0
		else:
			_boost_rest += dt
		_kick_shown = lerpf(_kick_shown, boost_kick * boost_kick, 1.0 - exp(-22.0 * dt))
		boost_kick = maxf(0.0, boost_kick - dt / KICK_FALL)
	cam.fov = minf(_fov + _kick_shown * settings.number("boost_kick"), settings.FOV_MAX)
	var strain_target := smoothstep(STRAIN_FROM, 1.0, settings.speed_ramp(spd) / maxf(settings.speed_ramp(t.top_speed), 0.01)) if player.boosting else 0.0
	strain = lerpf(strain, strain_target, 1.0 - exp(-settings.number("fov_response") * dt))
	_update_feedback(dt, cam_pos)
	_update_rumble(dt)


## How much further back the camera must go to hold the boss as well as the racer. All of it when it
## is near, a share of it when it has dropped behind. The racer stays the middle of the picture.
func _boss_reach(p: Vector3, d: Vector3, root: Vector3, target: Vector3, dist: float) -> float:
	if not is_instance_valid(pursuit_boss) or pursuit_pull <= 0.0: return 0.0
	var most := maxf(0.0, pursuit_reach - dist)
	var behind := (p - pursuit_boss.global_position).dot(d)
	# Too far back for any sensible camera: let it go instead of straining after it.
	var keep := 1.0 - smoothstep(pursuit_reach * 0.85, pursuit_reach * 1.15, behind)
	if keep <= 0.0 or most <= 0.0: return 0.0
	var share := lerpf(1.0, pursuit_share, smoothstep(15.0, 45.0, behind))
	var at := pursuit_boss.global_transform
	var points: Array[Vector3] = []
	# The blades are at its front, so the tail is narrower. Its feet may run off the bottom edge. Chasing those would only shrink the racer.
	for x: float in [-1.0, 1.0]:
		for y: float in [-0.5, 1.0]:
			for z: float in [-1.0, 1.0]:
				points.append(at * Vector3(x * pursuit_half * share * (0.55 if z > 0.0 else 1.0), BOSS_TALL * 0.5 * (1.0 + y * share), z * BOSS_LONG * share))
	var screen := get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(_fov) * 0.5) * 0.94
	var wide := tall * screen.x / maxf(1.0, screen.y)
	if _holds(points, root, target, wide, tall): return 0.0
	var low := 0.0
	var high := most
	for i in 7:
		var mid := (low + high) * 0.5
		if _holds(points, root + (Vector3.UP * RISE - d) * mid, target, wide, tall): high = mid
		else: low = mid
	return high * keep


static func _holds(points: Array[Vector3], eye: Vector3, target: Vector3, wide: float, tall: float) -> bool:
	var view := Basis.looking_at(target - eye).inverse()
	for point in points:
		var v := view * (point - eye)
		if v.z > -1.0 or absf(v.x) > -v.z * wide or absf(v.y) > -v.z * tall: return false
	return true


func _update_feedback(dt: float, equilibrium: Vector3) -> void:
	if Game.ui_open:
		return   # a paused picture holds still
	var settings = Game.camera_settings
	_phase += dt * TAU
	var freq: float = settings.number("shake_frequency")
	# Continuous, deterministic oscillation instead of a random offset every frame.
	var amplitude: float = shake * shake * settings.number("shake_amount") * settings.number("motion_amount")
	var wave := Vector3(sin(_phase * freq), sin(_phase * freq * 1.37), sin(_phase * freq * 0.73))
	feedback_pivot.position = Vector3(wave.x * 0.55, wave.y * 0.38, 0.0) * amplitude
	var lateral_lag := (global_position - equilibrium).dot(global_basis.x)
	var bank := clampf(lateral_lag / 6.0, -1.0, 1.0)
	var wobble: float = settings.number("wobble_amount") * settings.number("motion_amount")
	# Only cornering tilts the view. A constant sway at speed caused motion sickness.
	var roll_target := deg_to_rad(wobble) * bank * 0.8
	_roll = lerpf(_roll, roll_target, 1.0 - exp(-8.0 * dt)) if wobble > 0.0 else 0.0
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


## Godot exposes motor amplitude, not frequency. Fine road texture defaults to the
## weak motor only; the strong motor is reserved for distinct impact feedback.
static func rumble_motors(base: float, impact: float, heavy_mix: float) -> Vector2:
	return Vector2(clampf(base * (1.0 - heavy_mix) + impact * 0.15, 0.0, 1.0),
		clampf(base * heavy_mix + impact, 0.0, 1.0))


## Heavy motor while armor pays for thrust: one knock, then a slow throb. `t` below 0 = none.
static func burn_rumble(t: float) -> float:
	if t < 0.0:
		return 0.0
	return 1.0 if t < 0.18 else (0.0 if t < 0.35 else (0.5 if fposmod(t - 0.35, 0.5) < 0.22 else 0.12))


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
		_rumble_refresh = 0.0
		_last_motors = Vector2.ZERO
	var settings = Game.camera_settings
	var speed := Vector3(player.velocity.x, 0.0, player.velocity.z).length()
	var desired: float = road_rumble(speed, player.tuning.top_speed, player.grounded, player.drifting, settings.number("rumble_drift"))
	_road_rumble = lerpf(_road_rumble, desired, 1.0 - exp(-12.0 * dt))
	_impact_rumble *= exp(-8.0 * dt)
	_rumble_timer -= dt
	_rumble_refresh -= dt
	var base: float = _road_rumble * settings.number("rumble_strength")
	var impact: float = _impact_rumble * settings.number("rumble_impact")
	var motors := rumble_motors(base, impact, settings.number("rumble_motor_blend"))
	_burn_t = _burn_t + dt if SpeedSense.burning(player) and _burn_t >= 0.0 else (0.0 if SpeedSense.burning(player) else -1.0)
	motors.y = maxf(motors.y, burn_rumble(_burn_t) * Game.fx_settings.number("burn_rumble") * settings.number("rumble_impact"))
	if maxf(motors.x, motors.y) <= 0.005:
		if _running_device >= 0:
			Input.stop_joy_vibration(_running_device)
		_running_device = -1
		_last_motors = Vector2.ZERO
		_rumble_timer = 0.0
		return
	if _rumble_timer <= 0.0:
		# Keep a continuous motor command alive instead of re-triggering every tick.
		# Only meaningful amplitude changes or the periodic watchdog send an update.
		if _running_device < 0 or _rumble_refresh <= 0.0 or motors.distance_to(_last_motors) >= RUMBLE_CHANGE_THRESHOLD:
			Input.start_joy_vibration(_joy_device, motors.x, motors.y, RUMBLE_DURATION)
			_running_device = _joy_device
			_last_motors = motors
			_rumble_refresh = RUMBLE_REFRESH_INTERVAL
		_rumble_timer = RUMBLE_UPDATE_INTERVAL


func _stop_rumble() -> void:
	if _running_device >= 0:
		Input.stop_joy_vibration(_running_device)
	_running_device = -1
	_road_rumble = 0.0
	_impact_rumble = 0.0
	_rumble_timer = 0.0
	_rumble_refresh = 0.0
	_last_motors = Vector2.ZERO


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
	_reach = 0.0
	_slope_pitch = 0.0
	_visual_y = player.global_position.y
	_spring_velocity = Vector3.ZERO
	feedback_pivot.transform = Transform3D.IDENTITY
	_stop_rumble()
	cam.fov = Game.camera_settings.fov_target(player.speed())
