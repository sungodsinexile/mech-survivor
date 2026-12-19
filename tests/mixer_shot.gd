extends "res://tests/probe.gd"
func _run() -> void:
	await _secs(1.0)
	Sfx.mixer.toggle()
	await _frames(5)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/mixer.png")
	print("=== DONE: 0 failures ===")
	get_tree().quit()
