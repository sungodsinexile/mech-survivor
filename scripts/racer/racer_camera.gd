class_name RacerCamera
extends Node3D
## Chase camera. Sits behind and above where you're going (a blend of where you face
## and where you travel, so a slide or drift shows as the body angled across the
## frame). It pulls back and widens with speed. Right stick looks around and springs
## back when you let go. Only the camera's direction is smoothed, never its distance,
## so it never falls behind at 400 km/h.

var player: RacerMech
var cam: Camera3D
var yaw := 0.0
var pitch := -0.12
var look_yaw := 0.0
var look_pitch := 0.0
var shake := 0.0
var _dir := Vector3.FORWARD


func _ready() -> void:
	top_level = true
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
	var spd := player.speed()
	var k := clampf(spd / maxf(t.top_speed, 1.0), 0.0, 1.3)
	var vel := player.velocity
	var flat_v := Vector3(vel.x, 0, vel.z)
	var face := Vector3(player.heading.x, 0, player.heading.z).normalized()
	var want := face
	if flat_v.length() > 8.0 and player.spin_t <= 0.0:
		want = (face * 0.45 + flat_v.normalized() * 0.55).normalized()
	elif player.spin_t > 0.0:
		want = _dir   # hold still through a spin-out
	_dir = _dir.slerp(want, 1.0 - exp(-(6.0 + 4.0 * k) * dt)).normalized()
	# Look around (right stick), springing back.
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down") if not Game.ui_open else Vector2.ZERO
	look_yaw = lerpf(look_yaw, -look.x * 2.4, 1.0 - exp(-(8.0 if look.length() > 0.1 else 4.0) * dt))
	look_pitch = lerpf(look_pitch, -look.y * 0.5, 1.0 - exp(-6.0 * dt))
	var d := _dir.rotated(Vector3.UP, look_yaw)
	# Height follows the road's pitch a little (climbs and descents read).
	var vy := clampf(vel.y / maxf(spd, 1.0), -0.5, 0.5) if player.grounded else 0.0
	var dist := lerpf(9.5, 14.0, minf(k, 1.0))
	var height := lerpf(3.6, 4.6, minf(k, 1.0)) + look_pitch * 6.0
	var cam_pos := p + Vector3.UP * height - d * dist + Vector3.UP * (-vy * dist * 0.5)
	# Don't dip below the road behind you.
	if player.course != null:
		var ry := player.course.center(player.progress_s).y
		cam_pos.y = maxf(cam_pos.y, ry + 1.5)
	global_position = cam_pos
	var target := p + Vector3.UP * 2.0 + d * 18.0 + Vector3.UP * vy * 10.0
	look_at(target, Vector3.UP)
	cam.fov = lerpf(cam.fov, 70.0 + 24.0 * clampf((spd - 25.0) / 75.0, 0.0, 1.0), 1.0 - exp(-4.0 * dt))
	if shake > 0.0:
		shake = maxf(0.0, shake - dt * 1.6)
		cam.h_offset = (randf() - 0.5) * shake * 0.8
		cam.v_offset = (randf() - 0.5) * shake * 0.8
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
