extends Node
## Renders reference screenshots to user://shots:  godot --path . --fixed-fps 60 -- --shots

var player: FlightMech


func _ready() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)


func _place(pos: Vector3, yaw: float, pitch := 0.0) -> void:
	player.place_at(Transform3D(Basis(Vector3.UP, yaw), pos))
	player.rig.pitch = pitch


func _run() -> void:
	await _frames(20)
	await _shot("t01_spawn")
	# Mech close-up hovering
	player.tuning.cam_distance = 6.0
	var turn := player.tuning.body_turn_speed
	player.tuning.body_turn_speed = 0.0
	_place(Vector3(0, 40, 144), 0.0, -0.05)
	player.rotation.y = PI * 0.75
	await _frames(30)
	await _shot("t02_mech_hover")
	player.tuning.body_turn_speed = turn
	player.tuning.cam_distance = 10.0
	# Boosting down a street, low
	_place(Vector3(-150, 4, 144), -PI * 0.5, -0.05)
	player.tempo = 70.0
	await _frames(5)
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _frames(70)
	await _shot("t03_street_boost")
	Input.action_release("move_forward")
	Input.action_release("boost")
	await _frames(40)
	# Above the rooftops looking at the spire
	_place(Vector3(80, 120, 120), PI * 0.2, -0.25)
	await _frames(30)
	await _shot("t04_rooftops")
	# Lock-on on a wasp swarm, then strike
	_place(Vector3(0, 60, 100), 0.0, 0.0)
	await _frames(30)
	Input.action_press("lock")
	await _frames(2)
	Input.action_release("lock")
	await _frames(40)
	await _shot("t05_lock")
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _frames(25)
	Input.action_press("melee")
	await _frames(3)
	Input.action_release("melee")
	await _frames(8)
	await _shot("t06_strike")
	Input.action_release("move_forward")
	Input.action_release("boost")
	await _frames(60)
	await _shot("t07_after")
	get_tree().quit()
