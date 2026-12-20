extends "res://tests/probe.gd"
## THE DUEL: straight into a 1v1, nobody else; the ace is 1.5x; soft edges;
## ACE DOWN / SHOT DOWN.
##   godot --headless --fixed-fps 60 --path . res://scenes/duel_main.tscn -- --test=res://tests/duel_probe.gd

func _run() -> void:
	await _frames(15)
	var dm := main.get_node("DuelMission")
	var ace: Enemy = dm.ace
	var others := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != ace:
			others += 1
	check("you start in the arena with the ace, and nobody else", ace != null and ace.is_alive() and others == 0 and Vector2(player.global_position.x, player.global_position.z).length() < DuelBuilder.R_PLAY,
		"ace %s, others %d, you at %.0f m from the centre" % [str(ace), others, Vector2(player.global_position.x, player.global_position.z).length()])
	var model = ace.get("model")
	check("the ace is 1.5x your size (model and hit size)", model != null and (model as Node3D).scale.x > player.model.scale.x * 1.6 and ace.radius > 3.5, "model %.2f vs you %.2f, radius %.1f" % [(model as Node3D).scale.x, player.model.scale.x, ace.radius])
	# the ace engages from across the crater
	var d0 := ace.global_position.distance_to(player.global_position)
	await _secs(4.0)
	var d := ace.global_position.distance_to(player.global_position)
	check("the ace comes for you", d < d0 - 120.0, "%.0f -> %.0f m apart in 4 s" % [d0, d])
	# soft edge: fly outwards at speed, get turned back
	ace.set_physics_process(false)
	# The fox x wasp model, and its sting tell: tail curls up, ears flatten.
	var fox := model as FoxAceModel
	var rest_tail: float = fox.tail[0].rotation.x if fox != null else 0.0
	ace.set("state", ace.S.WINDUP)
	ace.set("threat", 1.0)
	await _secs(0.6)
	check("the ace is the fox x wasp; winding up a lunge curls its tail over and flattens its ears",
		fox != null and fox.tell > 0.8 and fox.tail[0].rotation.x < rest_tail - 0.8 and fox.ears[0].rotation.x > 0.6,
		"tell %.2f, tail %.2f -> %.2f, ear %.2f" % [fox.tell if fox else 0.0, rest_tail, fox.tail[0].rotation.x if fox else 0.0, fox.ears[0].rotation.x if fox else 0.0])
	ace.set("state", ace.S.ORBIT)
	ace.set("threat", 0.0)
	var w := Wasp.new()
	var l := Lancer.new()
	check("the warning sound: flat from your cockpit, only for dangerous wind-ups (lancer yes, wasp bullets no)",
		not Sfx.ev("tell").positional and l.tell_sound and ace.tell_sound and not w.tell_sound, "")
	w.free()
	l.free()
	player.place_at(Transform3D(Basis.looking_at(Vector3(0, 0, 1), Vector3.UP), Vector3(0, 80, DuelBuilder.R_PLAY - 20.0)))
	player.velocity = Vector3(0, 0, 70)
	var far := 0.0
	for i in 240:
		player.velocity = player.velocity.normalized() * 70.0 if i < 5 else player.velocity
		await get_tree().physics_frame
		far = maxf(far, Vector2(player.global_position.x, player.global_position.z).length())
	check("the arena's edge turns you back, it doesn't stop you", far < DuelBuilder.R_RIM - 60.0 and player.velocity.z < 0.0, "furthest %.0f m (rim at %.0f)" % [far, DuelBuilder.R_RIM])
	ace.set_physics_process(true)
	# ACE DOWN
	ace.hp = 0.0
	ace.dying = true
	await _secs(2.5)
	if is_instance_valid(ace) and ace.is_alive():
		ace.queue_free()
		await _frames(3)
	check("beat it: ACE DOWN, with results", main.results.get("title", "") == "ACE DOWN" and bool(main.results.get("cleared", false)), str(main.results.get("title", "")))
	# go down: SHOT DOWN (reset the run's end first, to test it on its own)
	main.finished = false
	main.results = {}
	dm.done = false
	dm.started = false   # (the ace is gone; keep the mission from re-finishing as ACE DOWN)
	player.take_damage(99999.0, player.global_position + Vector3(0, 0, 10), 0.0, true)
	await _secs(2.8)
	check("go down: SHOT DOWN, with results (Start runs it again)", main.results.get("title", "") == "SHOT DOWN" and not bool(main.results.get("cleared", true)), str(main.results.get("title", "")))
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
