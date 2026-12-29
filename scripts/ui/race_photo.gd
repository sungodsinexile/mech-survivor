extends Node
## Development races only. Move the existing camera so its ink pass stays attached.
var _camera: Camera3D
var _pose: Transform3D
var _fov: float
var _mouse_mode: Input.MouseMode
var _saving := false
@onready var _hud: CanvasLayer = get_parent().hud


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_process(false)


func _input(event: InputEvent) -> void:
	if Game.ui_open or (get_tree().paused and _camera == null):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F10:
				_capture(event.shift_pressed)
			KEY_F11:
				if not _saving:
					_hud.visible = not _hud.visible
			KEY_F12:
				if _camera:
					_resume()
				else:
					_freeze()
			_:
				if not _camera:
					return
	elif not _camera:
		return
	if _camera:
		if event.is_action_pressed("menu"):
			_resume()
		elif event is InputEventMouseMotion:
			_camera.global_rotate(Vector3.UP, -event.relative.x * 0.002)
			_camera.rotate_object_local(Vector3.RIGHT, -event.relative.y * 0.002)
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_camera.fov = maxf(15.0, _camera.fov - 3.0)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_camera.fov = minf(125.0, _camera.fov + 3.0)
	get_viewport().set_input_as_handled()


func _freeze() -> void:
	_camera = get_viewport().get_camera_3d()
	if not _camera:
		return
	_pose = _camera.global_transform
	_fov = _camera.fov
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().paused = true
	set_process(true)


func _process(delta: float) -> void:
	var direction := Vector3(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_E)) - int(Input.is_physical_key_pressed(KEY_Q)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	var speed := 75.0 if Input.is_key_pressed(KEY_SHIFT) else 10.0
	_camera.translate_object_local(direction.normalized() * speed * delta)
	_camera.reset_physics_interpolation()


func _resume() -> void:
	set_process(false)
	if is_instance_valid(_camera):
		_camera.global_transform = _pose
		_camera.fov = _fov
		_camera.reset_physics_interpolation()
	_camera = null
	Input.mouse_mode = _mouse_mode
	get_tree().paused = false


func _exit_tree() -> void:
	if is_processing():
		_resume()


func _capture(clean: bool) -> void:
	if _saving or DisplayServer.get_name() == "headless":
		return
	_saving = true
	var was_visible := _hud.visible
	if clean:
		_hud.hide()
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_hud.visible = was_visible
	_saving = false
	if image == null or image.is_empty():
		push_warning("Photo capture failed: no viewport image.")
		return
	var folder := ProjectSettings.globalize_path("user://shots")
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := folder.path_join("FRAMECROSS_%s_%d.png" % [stamp, Time.get_ticks_usec()])
	var err := DirAccess.make_dir_recursive_absolute(folder)
	if err == OK:
		err = image.save_png(path)
	if err != OK:
		push_warning("Cannot save %s (%s)" % [path, error_string(err)])
	else:
		print("[photo] ", path)
