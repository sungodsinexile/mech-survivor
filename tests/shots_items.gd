extends Node
## Renders reference screenshots of the new items to user://shots.
##   godot --path . --fixed-fps 60 -- --test=res://tests/shots_items.gd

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
	print("shot ", name)


func _place(pos: Vector3, yaw: float, pitch := -0.1) -> void:
	player.place_at(Transform3D(Basis(Vector3.UP, yaw), pos))
	player.velocity = Vector3.ZERO
	player.rig.pitch = pitch


func _give(arm: String, kind: String) -> void:
	player.arms[arm] = Loot.base_weapon(kind)
	player._reset_arm(arm)
	player._recalc()


func _drone(pos: Vector3) -> PracticeDrone:
	var d := PracticeDrone.new()
	d.aggressive = false
	d.move_speed = 0.0
	d.hover_height = pos.y
	d.drop_chance = 0.0
	d.position = pos
	get_tree().current_scene.add_child(d)
	return d


func _aim(at: Vector3) -> void:
	var to := at - player.rig.cam.global_position
	player.rig.yaw = atan2(-to.x, -to.z)
	player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _run() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	player.parts["FRAME"] = Loot.roll_part(rng, "FRAME", "Reverse-Joint")
	_give("R", "railgun")
	_give("L", "pile")
	await _frames(10)

	# Reverse-joint legs, side-ish view with railgun + pile driver
	var turn := player.tuning.body_turn_speed
	player.tuning.body_turn_speed = 0.0
	player.tuning.cam_distance = 7.5
	player.tuning.cam_height = 4.0
	_place(Vector3(10, 0.2, 100), 0.0, -0.05)
	player.rotation.y = PI * 0.6
	await _frames(40)
	await _shot("i01_reverse_legs")
	Input.action_press("jump")
	await _frames(30)
	await _shot("i02_leap_crouch")
	Input.action_release("jump")
	await _frames(90)
	player.tuning.body_turn_speed = turn
	player.tuning.cam_distance = 10.5
	player.tuning.cam_height = 6.2

	# Railgun charge + beam
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var d := _drone(Vector3(-80, 6, 115))
	await _frames(20)
	_aim(d.global_position)
	await _frames(10)
	Input.action_press("fire_right")
	await _frames(60)
	await _shot("i03_rail_charged")
	Input.action_release("fire_right")
	await _frames(3)
	await _shot("i04_rail_beam")
	await _frames(30)
	d.queue_free()

	# Missiles
	_give("R", "missiles")
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var d2 := _drone(Vector3(-65, 8, 112))
	await _frames(20)
	_aim(d2.global_position + Vector3(0, 0, 4))
	await _frames(10)
	Input.action_press("fire_right")
	await _frames(2)
	Input.action_release("fire_right")
	await _frames(16)
	await _shot("i05_missiles")
	await _frames(60)
	d2.queue_free()

	# Pile driver strike
	_place(Vector3(-110, 0.2, 115), -PI * 0.5)
	var d3 := _drone(Vector3(-104, 5, 115))
	d3.max_hp = 5000.0
	d3.hp = 5000.0
	await _frames(20)
	_aim(d3.global_position)
	await _frames(10)
	Input.action_press("fire_left")
	await _frames(4)
	Input.action_release("fire_left")
	await _frames(2)
	await _shot("i06_pile_strike")
	await _frames(40)
	d3.queue_free()

	# Tether on the tower
	_give("R", "grapple")
	_place(Vector3(-40, 0.2, 4), 0.0)
	await _frames(20)
	_aim(Vector3(-40, 24, -10))
	await _frames(5)
	Input.action_press("fire_right")
	await _frames(45)
	player.rig.yaw += 0.5
	player.rig.pitch = 0.05
	await _frames(15)
	await _shot("i07_tether_climb")
	Input.action_release("fire_right")
	await _frames(120)

	# Pickup panel for the tether
	_place(Vector3(20, 0.2, 100), 0.0, -0.2)
	player.arms["R"] = Loot.stock_rifle()
	player._reset_arm("R")
	Pickup.spawn(get_tree().current_scene, Vector3(20, 0.2, 97), Loot.roll_weapon(rng, "grapple"))
	await _frames(30)
	await _shot("i08_tether_panel")

	# Tuning panel with spawn buttons
	var tp: CanvasLayer = null
	for n in get_tree().current_scene.get_children():
		if n is TuningPanel:
			tp = n
	tp.visible = true
	await _frames(10)
	await _shot("i09_tuning_spawn")
	get_tree().quit()
