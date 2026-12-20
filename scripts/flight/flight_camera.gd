class_name FlightCamera
extends Node3D
## Free: mouse/stick look, follows with lag. Locked: swings behind you to frame the
## target. FOV widens with speed; shake on impacts.

var player: FlightMech
var yaw := 0.0
var pitch := -0.1
var spring: SpringArm3D
var cam: Camera3D
var trauma := 0.0
var _t := 0.0
var idle_t := 0.0   # time since the player last moved the camera


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring = SpringArm3D.new()
	spring.collision_mask = Game.LAYER_WORLD
	var sh := SphereShape3D.new()
	sh.radius = 0.5
	spring.shape = sh
	spring.margin = 0.2
	add_child(spring)
	cam = Camera3D.new()
	cam.far = 2000.0
	cam.near = 0.1
	spring.add_child(cam)
	cam.current = true
	snap()


func snap() -> void:
	if player == null:
		return
	global_position = player.global_position + Vector3.UP * player.tuning.cam_height
	rotation = Vector3(pitch, yaw, 0.0)


func add_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and player.lock_target == null:
		var sens := deg_to_rad(player.tuning.mouse_sensitivity)
		yaw -= event.relative.x * sens
		pitch -= event.relative.y * sens
		idle_t = 0.0


func _process(dt: float) -> void:
	if player == null:
		return
	var tun := player.tuning
	var target := player.lock_target
	if target != null and is_instance_valid(target):
		var to: Vector3 = target.aim_center() - player.global_position
		var yaw_t := atan2(-to.x, -to.z)
		var pitch_t := clampf(atan2(to.y, Vector2(to.x, to.z).length()) * 0.75 - 0.1, -1.2, 1.1)
		var k := 1.0 - exp(-tun.lock_cam_speed * dt)
		yaw = lerp_angle(yaw, yaw_t, k)
		pitch = lerpf(pitch, pitch_t, k)
	else:
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		yaw -= look.x * deg_to_rad(tun.stick_sensitivity) * dt
		pitch -= look.y * deg_to_rad(tun.stick_sensitivity) * 0.75 * dt
		if look.length() > 0.05:
			idle_t = 0.0
		else:
			idle_t += dt
		# Hands off the camera and moving fast: swing in behind the flight path.
		var v := player.velocity
		if player.drifting:
			v = player.heading * maxf(player.speed(), 1.0)
		if idle_t > tun.cam_auto_delay and v.length() > tun.cruise_speed * 0.6 and tun.cam_auto_follow > 0.0 and tun.camera_follow:
			var k2 := 1.0 - exp(-tun.cam_auto_follow * dt * clampf(v.length() / tun.boost_speed, 0.3, 1.5))
			if Vector2(v.x, v.z).length() > 1.0:
				yaw = lerp_angle(yaw, atan2(-v.x, -v.z), k2)
			var vp := clampf(atan2(v.y, Vector2(v.x, v.z).length()) * 0.6 - 0.08, -0.9, 0.9)
			pitch = lerpf(pitch, vp, k2 * 0.6)
	pitch = clampf(pitch, deg_to_rad(-80.0), deg_to_rad(80.0))
	yaw = wrapf(yaw, -PI, PI)

	var goal := player.get_global_transform_interpolated().origin + Vector3.UP * tun.cam_height
	global_position = global_position.lerp(goal, 1.0 - exp(-tun.cam_follow * dt))
	rotation = Vector3(pitch, yaw, 0.0)
	spring.spring_length = tun.cam_distance

	var amt := clampf((player.speed() - tun.cruise_speed) / maxf(tun.boost_speed * 1.4 - tun.cruise_speed, 1.0), 0.0, 1.0)
	cam.fov = lerpf(cam.fov, lerpf(tun.fov, tun.fov_fast, amt), 1.0 - exp(-4.0 * dt))

	_t += dt
	trauma = maxf(0.0, trauma - dt * 1.8)
	var sh := trauma * trauma
	cam.h_offset = sh * 0.8 * (sin(_t * 41.0) + sin(_t * 67.3) * 0.5)
	cam.v_offset = sh * 0.8 * (sin(_t * 53.0 + 1.7) + sin(_t * 31.1) * 0.5)
