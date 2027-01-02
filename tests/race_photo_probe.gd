extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 -- --test=res://tests/race_photo_probe.gd

func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	get_viewport().push_input(event)
	event.pressed = false
	get_viewport().push_input(event)


func _run() -> void:
	await _frames(4)
	var cam := get_viewport().get_camera_3d()
	var pose := cam.global_transform
	var fov := cam.fov
	_press(KEY_F11)
	check("hide race HUD", not race.hud.visible)
	_press(KEY_F12)
	check("freeze", get_tree().paused)
	var remaining := race.count_t
	await get_tree().process_frame
	await get_tree().process_frame
	check("countdown stopped", remaining == race.count_t)
	var look := InputEventMouseMotion.new()
	look.relative = Vector2(40, 20)
	get_viewport().push_input(look)
	check("rotate camera", not cam.global_transform.is_equal_approx(pose))
	cam.fov = 36.0
	_press(KEY_F11)
	check("show HUD while frozen", race.hud.visible)
	_press(KEY_ESCAPE)
	check("resume without menu", not get_tree().paused and not Game.ui_open)
	check("restore camera", cam.global_transform.is_equal_approx(pose) and is_equal_approx(cam.fov, fov))
	_press(KEY_F12)
	_press(KEY_F12)
	check("repeat toggle", not get_tree().paused)
	print("PHOTO PROBE: ", fails, " failures")
	get_tree().quit(int(fails != 0))
