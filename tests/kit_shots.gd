extends "res://tests/probe.gd"
## Level-kit beauty shots (HAZE INK, selective ink), static cameras placed along
## the canyon, plus a greyscale copy of each to check value structure.
##   godot --path . --fixed-fps 60 --resolution 1280x720 -- --test=res://tests/kit_shots.gd [--palettes=1] [--only=a,b]

var cam: Camera3D

## name, s, u, v, look-ahead s, look u, look v
const SHOTS := [
	["start", 30.0, 14.0, 9.0, -60.0, 0.0, 9.0],
	["canyon", 420.0, -12.0, 40.0, 560.0, 6.0, 40.0],
	["gate", 640.0, 10.0, 60.0, 780.0, 0.0, 45.0],
	["arena", 860.0, -70.0, 75.0, 1010.0, 40.0, 35.0],
	["mesa", 1380.0, 20.0, 30.0, 1526.0, 0.0, 20.0],
	["low", 2120.0, 8.0, 6.0, 2200.0, -3.0, 4.0],
]


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/kit_%s.png" % name)
	print("shot ", name)


func _run() -> void:
	var director: StyleDirector
	for c in main.get_children():
		if c is StyleDirector:
			director = c
	Game.enemies_enabled = false
	_clear_enemies()
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 6000.0
	main.add_child(cam)
	player.set_physics_process(false)
	player.visible = false
	var hud := main.get_node_or_null("FlightHud")
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = false
	var pal := 1
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--palettes="):
			pal = int(a.substr(11))
		if a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	Game.style = 5
	Game.palette = pal
	Game.ink_mode = 1
	director.apply()
	await _secs(2.0)
	for sh in SHOTS:
		if only.size() > 0 and not (sh[0] in only):
			continue
		var p := CanyonPath.world(sh[1], sh[2], sh[3])
		var t := CanyonPath.world(sh[4], sh[5], sh[6])
		cam.global_transform = Transform3D(Basis.looking_at(t - p, Vector3.UP), p)
		cam.current = true
		await _frames(4)
		await _shot("%s_p%d" % [sh[0], pal])
	# Close-ups of the props (the backface/gap check), from two sides each.
	var lvl := main.get_node("Level")
	var targets := []
	for n in lvl.get_children():
		if String(n.name).begins_with("Island_") and targets.size() < 1:
			targets.append(["barge", n, 34.0])
	for n in lvl.get_node("Dressing").get_children():
		if String(n.name) == "Wagon_4":
			targets.append(["pod", n, 14.0])
		if String(n.name) == "Wagon_7":
			targets.append(["fallen", n, 16.0])
	for t in targets:
		if only.size() > 0 and not (t[0] in only):
			continue
		var c: Vector3 = (t[1] as Node3D).global_position
		for k in 2:
			var off: Vector3 = Vector3(1.0 if k == 0 else -0.8, 0.45 if k == 0 else -0.25, 0.7 if k == 0 else -1.0).normalized() * t[2]
			if t[0] != "barge":
				off.y = absf(off.y) + 1.0
			cam.global_transform = Transform3D(Basis.looking_at(-off, Vector3.UP), c + off)
			await _frames(4)
			await _shot("%s%d_p%d" % [t[0], k, pal])
	print("=== DONE: 0 failures ===")
	get_tree().quit()
