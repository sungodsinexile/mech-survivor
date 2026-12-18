extends "res://tests/probe.gd"
## Open field beauty shots:
##   godot --path . --fixed-fps 60 --resolution 1280x720 res://scenes/open_main.tscn -- --test=res://tests/open_shots.gd

var cam: Camera3D

## name, from (s, u, v), to (s, u, v)
const SHOTS := [
	["plain", [250.0, 30.0, 22.0], [520.0, -20.0, 30.0]],
	["relay", [640.0, -60.0, 95.0], [950.0, 0.0, 70.0]],
	["domes", [1960.0, 90.0, 75.0], [2250.0, -40.0, 30.0]],
	["guideway", [1560.0, -140.0, 22.0], [1660.0, 40.0, 14.0]],
	["sky", [3240.0, 30.0, 150.0], [3550.0, 0.0, 120.0]],
	["liner", [2300.0, -250.0, 70.0], [2500.0, -1550.0, 60.0]],
]


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/open_%s.png" % name)
	print("shot ", name)


func _run() -> void:
	Game.enemies_enabled = false
	_clear_enemies()
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 8000.0
	main.add_child(cam)
	player.set_physics_process(false)
	player.visible = false
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
	# show the arena rings for the record
	for a in main.arenas:
		main._set_barrier(a["barriers"].get("ring"), true)
	await _secs(2.0)
	for sh in SHOTS:
		var f: Array = sh[1]
		var t: Array = sh[2]
		var p := OpenField.at(f[0], f[1], f[2])
		var q := OpenField.at(t[0], t[1], t[2])
		if sh[0] == "liner":
			q = Vector3(-1550.0, 60.0, -2500.0)
		cam.global_transform = Transform3D(Basis.looking_at(q - p, Vector3.UP), p)
		cam.current = true
		await _frames(4)
		await _shot(sh[0])
	print("=== DONE: 0 failures ===")
	get_tree().quit()
