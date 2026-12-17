class_name CameraRig
extends Node3D
## Over-the-shoulder camera. Follows the mech with a little lag (sells speed),
## widens FOV while boosting, and shakes on impacts.

var player: PlayerMech
var yaw := 0.0
var pitch := -0.1
var spring: SpringArm3D
var cam: Camera3D
var trauma := 0.0
var _t := 0.0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring = SpringArm3D.new()
	spring.collision_mask = Game.LAYER_WORLD
	var sh := SphereShape3D.new()
	sh.radius = 0.45
	spring.shape = sh
	spring.margin = 0.2
	add_child(spring)
	cam = Camera3D.new()
	cam.far = 1500.0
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
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := deg_to_rad(player.tuning.mouse_sensitivity)
		yaw -= event.relative.x * sens
		pitch -= event.relative.y * sens


func _process(dt: float) -> void:
	if player == null:
		return
	var tun := player.tuning
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	yaw -= look.x * deg_to_rad(tun.stick_sensitivity) * dt
	pitch -= look.y * deg_to_rad(tun.stick_sensitivity) * 0.7 * dt
	pitch = clampf(pitch, deg_to_rad(-70.0), deg_to_rad(55.0))
	yaw = wrapf(yaw, -PI, PI)

	var goal := player.get_global_transform_interpolated().origin + Vector3.UP * tun.cam_height
	global_position = global_position.lerp(goal, 1.0 - exp(-tun.cam_follow_lag * dt))
	rotation = Vector3(pitch, yaw, 0.0)
	spring.position = Vector3(tun.cam_shoulder, 0.0, 0.0)
	spring.spring_length = tun.cam_distance

	var walk := player.s("walk_speed")
	var boost_top := maxf(player.s("boost_speed"), walk + 1.0)
	var amt := clampf((player.horizontal_speed() - walk) / (boost_top - walk), 0.0, 1.0)
	var target_fov := lerpf(tun.fov, tun.boost_fov, amt)
	cam.fov = lerpf(cam.fov, target_fov, 1.0 - exp(-5.0 * dt))

	_t += dt
	trauma = maxf(0.0, trauma - dt * 1.8)
	var sh := trauma * trauma
	cam.h_offset = sh * 0.7 * (sin(_t * 41.0) + sin(_t * 67.3) * 0.5)
	cam.v_offset = sh * 0.7 * (sin(_t * 53.0 + 1.7) + sin(_t * 31.1) * 0.5)
