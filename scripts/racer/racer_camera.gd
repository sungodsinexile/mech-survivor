class_name RacerCamera
extends Node3D
## Chase camera. Sits behind and above where you're going (a blend of where you face
## and where you travel, so a slide or drift shows as the body angled across the
## frame). It pulls back and widens with speed. Right stick looks around and springs
## back when you let go. Only the camera's direction is smoothed, never its distance,
## so it never falls behind at 400 km/h.

var player: RacerMech
var cam: Camera3D
var look_yaw := 0.0
var look_pitch := 0.0
var shake := 0.0
var _dir := Vector3.FORWARD
# Framing mode is shared across scenes via camera settings.
var framing_mode: int:
	get: return Game.camera_settings.mode
	set(value): Game.camera_settings.mode = clampi(value, 0, 3)


func _ready() -> void:
	top_level = true
	# Camera transforms already follow the player's interpolated position per render frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.3
	cam.far = 6000.0
	add_child(cam)
	cam.current = true
	_dir = player.heading


func add_shake(s: float) -> void:
	shake = maxf(shake, s)


func _process(dt: float) -> void:
	if player == null or not is_instance_valid(player):
		return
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
	global_position = cam_pos
	var target := p + Vector3.UP * settings.number("aim_height") + d * settings.number("look_ahead") + Vector3.UP * vy * 10.0 * settings.number("slope_follow")
	look_at(target, Vector3.UP)
	cam.fov = lerpf(cam.fov, lerpf(settings.number("fov_low"), settings.number("fov_high"), clampf((spd - 25.0) / 75.0, 0.0, 1.0)), 1.0 - exp(-settings.number("fov_response") * dt))
	if shake > 0.0:
		shake = maxf(0.0, shake - dt * 1.6)
		cam.h_offset = (randf() - 0.5) * shake * 0.8 * settings.number("shake_amount")
		cam.v_offset = (randf() - 0.5) * shake * 0.8 * settings.number("shake_amount")
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func reset_lab_camera() -> void:
	_dir = Vector3(player.heading.x, 0.0, player.heading.z).normalized()
	look_yaw = 0.0
	look_pitch = 0.0
	shake = 0.0
	cam.h_offset = 0.0
	cam.v_offset = 0.0
	cam.fov = lerpf(Game.camera_settings.number("fov_low"), Game.camera_settings.number("fov_high"), clampf((player.speed() - 25.0) / 75.0, 0.0, 1.0))
