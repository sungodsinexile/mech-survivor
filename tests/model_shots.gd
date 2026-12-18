extends "res://tests/probe.gd"
## Turntable of the mech model: hover and full-speed poses, plus an attack.
##   godot --path . --resolution 1280x720 -- --test=res://tests/model_shots.gd [--ace]

var cam: Camera3D

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)


func _view(from_dir: Vector3, dist: float, lift := 0.6) -> void:
	var c := player.global_position + Vector3.UP * lift
	cam.global_position = c + from_dir.normalized() * dist
	cam.look_at(c, Vector3.UP)


func _run() -> void:
	Game.enemies_enabled = false
	_clear_enemies()
	_place_on_path(30)
	player.global_position += Vector3.UP * 25.0
	await _frames(5)
	player.set_physics_process(false)
	player.rig.process_mode = Node.PROCESS_MODE_DISABLED
	cam = Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	cam.current = true
	var f := -player.global_basis.z
	var r := player.global_basis.x
	player.velocity = Vector3.ZERO
	await _secs(1.0)
	_view(f + r * 0.8 + Vector3.UP * 0.3, 9.0)
	await _frames(3)
	await _shot("m01_hover_front34")
	_view(-f + r * 0.9 + Vector3.UP * 0.35, 9.0)
	await _frames(3)
	await _shot("m02_hover_back34")
	player.velocity = f * 95.0
	player.boosting = true
	await _secs(1.2)
	_view(r + Vector3.UP * 0.25 + f * 0.15, 10.0, 0.0)
	await _frames(2)
	await _shot("m03_speed_side")
	_view(-f * 0.8 + r * 0.5 + Vector3.UP * 0.5, 10.0, 0.0)
	await _frames(2)
	await _shot("m04_speed_chase")
	# Each attack at its strike frame (with its trail where it has one).
	player.velocity = f * 0.0
	player.boosting = false
	await _secs(0.8)
	var mdl := player.model
	var shots := [["punch", 0.42], ["uppercut", 0.45], ["slam", 0.47], ["kick", 0.42], ["wave", 0.5], ["spin", 0.4]]
	var labels := {"punch": "punch", "uppercut": "uppercut", "slam": "slam", "kick": "ram", "wave": "counter", "spin": "spin"}
	var idx := 5
	for sh in shots:
		mdl.play(sh[0])
		if sh[0] == "spin":
			mdl.spin()
		var dur: float = mdl.CLIPS[sh[0]]["dur"]
		await _secs(dur * float(sh[1]))
		var c := player.global_position + Vector3.UP * 0.5
		if sh[0] == "spin":
			Game.arc(c, f, r, 9.0, 0.0, TAU, Color(0.5, 0.95, 1.0, 0.9), 0.25, 0.3)
		elif sh[0] == "wave":
			Game.arc(c + f * 3.0, r + Vector3.UP, f, 6.0, -1.2, 1.2, Color(0.75, 0.97, 1.0, 1.0), 0.35, 0.4)
			Game.arc(c + f * 3.0, -r + Vector3.UP, f, 6.0, -1.2, 1.2, Color(0.75, 0.97, 1.0, 1.0), 0.35, 0.4)
		_view(f + r * 0.9 + Vector3.UP * 0.25, 10.0)
		await _frames(2)
		await _shot("m%02d_%s" % [idx, labels[sh[0]]])
		idx += 1
		await _secs(0.5)
	# Quick boost: mid-dash
	player.set_physics_process(true)
	player.velocity = Vector3.ZERO
	await _frames(2)
	Input.action_press("move_right", 1.0)
	await _frames(2)
	Input.action_press("dodge")
	await _frames(2)
	Input.action_release("dodge")
	Input.action_release("move_right")
	await _frames(5)
	_view(f + Vector3.UP * 0.3, 14.0)
	await _frames(1)
	await _shot("m%02d_quickboost" % idx)
	player.set_physics_process(false)
	await _secs(0.5)
	# The ace, posed, then a fight frame through the normal camera (boss bar).
	var ace := Ace.new()
	ace.position = player.global_position + f * 14.0 + r * 3.0
	ace.set_meta("arena", -1)
	main.add_child(ace)
	await _frames(3)
	ace.frozen = true
	ace._face(player.global_position, 1.0, 100.0)
	ace.velocity = Vector3.ZERO
	await _secs(0.8)
	var ac := ace.global_position
	cam.global_position = ac + (-f + r * 0.9 + Vector3.UP * 0.35).normalized() * 9.0
	cam.look_at(ac + Vector3.UP * 0.6, Vector3.UP)
	await _frames(3)
	await _shot("m20_ace")
	ace.velocity = (player.global_position - ace.global_position).normalized() * 110.0
	ace.boosting = true
	ace._go(Ace.S.WINDUP, 99.0)
	ace.threat = 0.9
	ace.model.burst()
	await _secs(0.6)
	cam.global_position = ac + (r * 1.0 + Vector3.UP * 0.2 + f * 0.3).normalized() * 11.0
	cam.look_at(ac, Vector3.UP)
	await _frames(2)
	await _shot("m21_ace_speed")
	cam.current = false
	player.rig.process_mode = Node.PROCESS_MODE_INHERIT
	player.set_physics_process(true)
	player.global_position = ace.global_position - f * 45.0 + Vector3.UP * 4.0
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.lock_target = ace
	player.soft_target = ace
	ace.hp = ace.max_hp * 0.62
	ace.guard = 55.0
	await _secs(1.0)
	await _shot("m22_ace_fight_hud")
	get_tree().quit()
