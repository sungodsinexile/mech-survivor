extends Node
## Renders a few reference screenshots to user://shots (needs a GPU or software Vulkan).
##   godot --path . -- --shots

var player: PlayerMech


func _ready() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://shots")
	img.save_png("user://shots/%s.png" % name)
	print("shot ", ProjectSettings.globalize_path("user://shots/%s.png" % name))


func _place(pos: Vector3, yaw: float, pitch := -0.1) -> void:
	player.place_at(Transform3D(Basis(Vector3.UP, yaw), pos))
	player.velocity = Vector3.ZERO
	player.rig.pitch = pitch


func _run() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	await _frames(30)
	await _shot("01_spawn")

	# Front view of the mech
	var turn := player.tuning.body_turn_speed
	player.tuning.body_turn_speed = 0.0
	_place(Vector3(10, 0.2, 100), 0.0, -0.05)
	player.rotation.y = PI * 0.85
	player.tuning.cam_distance = 7.0
	await _frames(40)
	await _shot("02_mech_front")
	player.rotation.y = PI * 0.35
	await _frames(20)
	await _shot("03_mech_side")
	player.tuning.body_turn_speed = turn
	player.tuning.cam_distance = 10.5

	# Boosting
	_place(Vector3(-110, 0.2, 112), -PI * 0.5)
	await _frames(10)
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _frames(40)
	await _shot("04_ground_boost")
	Input.action_press("move_left")
	await _frames(20)
	await _shot("05_boost_carve")
	Input.action_release("move_left")
	Input.action_release("boost")
	Input.action_release("move_forward")
	await _frames(60)

	# Jump boost
	_place(Vector3(-20, 0.2, 80), 0.0, 0.15)
	await _frames(20)
	Input.action_press("jump")
	await _frames(30)
	await _shot("06_jump_boost")
	Input.action_release("jump")
	await _frames(120)

	# Overview from the tower top, looking south over the trench
	_place(Vector3(-40, 32.3, -15), PI * 0.82, -0.3)
	await _frames(40)
	await _shot("07_tower_view_south")
	_place(Vector3(0, 14.2, 50), 0.0, -0.15)
	await _frames(40)
	await _shot("08_bridge_view_north")

	# Pickup panel
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	_place(Vector3(20, 0.2, 100), 0.0, -0.2)
	Pickup.spawn(get_tree().current_scene, Vector3(20, 0.2, 97), Loot.roll_weapon(rng, "shotgun"))
	await _frames(40)
	await _shot("09_pickup_panel")

	# Lock-on with a drone
	var d := PracticeDrone.new()
	d.aggressive = false
	d.move_speed = 0.0
	d.position = Vector3(-30, 7, 60)
	get_tree().current_scene.add_child(d)
	_place(Vector3(-30, 0.2, 88), 0.0, 0.0)
	await _frames(20)
	var to := d.global_position - player.rig.cam.global_position
	player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	player.rig.yaw = atan2(-to.x, -to.z)
	await _frames(30)
	Input.action_press("fire_right")
	await _frames(12)
	await _shot("10_lock_and_fire")
	Input.action_release("fire_right")
	await _frames(20)
	get_tree().quit()
