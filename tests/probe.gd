extends Node
## Headless probe:  godot --headless --fixed-fps 60 --path . -- --probe

var player: FlightMech
var fails := 0
var events: Array = []


func _ready() -> void:
	Game.style_event.connect(func(l, g): events.append([l, g]))
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(t: float) -> void:
	await _frames(int(t * 60.0))


func check(name: String, ok: bool, detail: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + name + "  " + detail)
	if not ok:
		fails += 1


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "ascend", "descend", "boost", "dodge", "melee", "vanish", "lock"]:
		Input.action_release(a)


func _place(pos: Vector3, yaw: float, pitch := 0.0) -> void:
	player.place_at(Transform3D(Basis(Vector3.UP, yaw), pos))
	player.rig.pitch = pitch
	player.lock_target = null
	player.tempo = 0.0
	player.combo_n = 0
	player.ap = player.tuning.ap_max


func _tap(action: String, frames := 3) -> void:
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)


func _wasp(pos: Vector3) -> Wasp:
	var w := Wasp.new()
	w.frozen = true
	w.position = pos
	get_tree().current_scene.add_child(w)
	return w


func _had(label: String) -> bool:
	for e in events:
		if str(e[0]).begins_with(label):
			return true
	return false


func _run() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	get_tree().current_scene.set("wasp_count", 0)
	get_tree().current_scene.set("brute_count", 0)
	await _frames(10)
	var t := player.tuning
	print("=== FLIGHT ===")
	# Open sky above the rooftops.
	_place(Vector3(-150, 170, 150), -PI * 0.25)
	await _frames(10)
	Input.action_press("move_forward")
	var t90 := -1.0
	for i in 120:
		await get_tree().physics_frame
		if t90 < 0.0 and player.speed() > t.cruise_speed * 0.9:
			t90 = i / 60.0
	check("cruise speed", absf(player.speed() - t.cruise_speed) < 0.6, "%.1f m/s, 90%% in %.2fs" % [player.speed(), t90])
	Input.action_press("boost")
	var tb := -1.0
	for i in 150:
		await get_tree().physics_frame
		if tb < 0.0 and player.speed() > t.boost_speed * 0.95:
			tb = i / 60.0
	check("boost speed (tempo boosts it further)", player.speed() > t.boost_speed * 0.97, "%.1f m/s, 95%% in %.2fs, tempo now %.0f" % [player.speed(), tb, player.tempo])
	var v0 := player.velocity.normalized()
	Input.action_release("move_forward")
	Input.action_press("move_right")
	var tt := -1.0
	for i in 120:
		await get_tree().physics_frame
		if tt < 0.0 and player.velocity.normalized().dot(v0) < 0.05:
			tt = i / 60.0
	check("90-degree turn at boost speed carves", tt > 0.3, "%.2fs while holding %.0f m/s" % [tt, player.speed()])
	_release_all()
	await _secs(2.0)
	var p0 := player.global_position
	await _tap("dodge")
	var had_iframes := player.iframes > 0.0
	await _secs(0.5)
	check("dodge: burst + i-frames", had_iframes and player.global_position.distance_to(p0) > 5.0, "moved %.1f m" % player.global_position.distance_to(p0))
	player.tempo = 0.0
	await _secs(0.5)

	print("=== MELEE ===")
	_place(Vector3(-100, 170, -100), 0.0)
	var w := _wasp(Vector3(-100, 170, -118))
	await _frames(5)
	player.lock_target = w
	await _frames(5)
	await _tap("melee")
	await _secs(0.8)
	var stand := player.last_strike_damage
	var stand_close := player.last_closing
	w.queue_free()
	_place(Vector3(-100, 170, -40), 0.0)
	var w2 := _wasp(Vector3(-100, 170, -120))
	await _frames(5)
	player.lock_target = w2
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _secs(1.4)
	player.tempo = 0.0
	await _tap("melee")
	await _secs(0.8)
	_release_all()
	check("speed is damage", player.last_strike_damage > stand * 2.5, "standing dash %.0f dmg (closing %.0f m/s), boosting %.0f dmg (closing %.0f m/s)" % [stand, stand_close, player.last_strike_damage, player.last_closing])
	check("a fast hit launches and kills a wasp", not is_instance_valid(w2) or not w2.is_alive(), "")
	await _secs(1.0)

	# 3-hit rush launches
	_place(Vector3(-100, 170, -100), 0.0)
	var w3 := _wasp(Vector3(-100, 170, -110))
	w3.max_hp = 2000.0
	w3.hp = 2000.0
	await _frames(5)
	player.lock_target = w3
	for k in 3:
		await _tap("melee")
		await _secs(0.25)
	check("3-hit rush launches", w3.launched() and player.combo_n >= 3, "combo %d, wasp speed %.1f" % [player.combo_n, w3.velocity.length()])
	# Vanish
	player.tempo = 60.0
	var hp_before := w3.hp
	await _frames(5)
	var ready := player.vanish_ready()
	await _tap("vanish")
	await _secs(0.3)
	check("vanish blinks to the launched enemy and spikes it", ready and w3.hp < hp_before - 20.0 and player.tempo < 60.0, "ready=%s, hp %.0f -> %.0f, tempo 60 -> %.0f" % [ready, hp_before, w3.hp, player.tempo])
	await _secs(2.0)
	if is_instance_valid(w3):
		w3.queue_free()

	# Launch into the spire: wall splat
	events.clear()
	_place(Vector3(0, 80, 120), 0.0)
	var w4 := _wasp(Vector3(0, 80, 40))
	w4.max_hp = 2000.0
	w4.hp = 2000.0
	await _frames(5)
	player.lock_target = w4
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _secs(1.3)
	await _tap("melee")
	_release_all()
	await _secs(1.5)
	check("launch into a wall = WALL SPLAT", _had("WALL SPLAT"), "events %s, wasp hp %.0f" % [str(events), w4.hp])
	if is_instance_valid(w4):
		w4.queue_free()

	# Brute armor
	events.clear()
	_place(Vector3(-100, 170, -100), 0.0)
	var b := Brute.new()
	b.frozen = true
	b.position = Vector3(-100, 170, -112)
	get_tree().current_scene.add_child(b)
	await _frames(5)
	player.lock_target = b
	await _tap("melee")
	await _secs(0.6)
	var clanged := _had("CLANG")
	var bhp := b.hp
	_place(Vector3(-100, 170, -30), 0.0)
	player.lock_target = b
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _secs(1.3)
	await _tap("melee")
	await _secs(0.6)
	_release_all()
	check("brute: slow hit clangs, fast hit breaks armor", clanged and b.hp < bhp, "clang=%s, hp %.0f -> %.0f" % [clanged, bhp, b.hp])
	b.queue_free()
	await _secs(0.5)

	print("=== TEMPO ===")
	events.clear()
	_place(Vector3(-100, 170, -100), 0.0)
	await _frames(5)
	var scene := get_tree().current_scene
	Projectile.fire(scene, player.global_position + Vector3(2.5, 0, -40), Vector3(0, 0, 60), 30.0, false, Color.RED, 1.4, 0.0, 3.0)
	await _secs(1.2)
	check("near miss = CLOSE CALL", _had("CLOSE CALL"), "AP %.0f" % player.ap)
	events.clear()
	Projectile.fire(scene, player.global_position + Vector3(0, 0, -30), Vector3(0, 0, 60), 30.0, false, Color.RED, 1.4, 0.0, 3.0)
	await _secs(0.4)
	await _tap("dodge")
	await _secs(0.8)
	check("dodge through a shot = PERFECT DODGE, no damage", _had("PERFECT DODGE") and player.ap >= t.ap_max, "AP %.0f, events %s" % [player.ap, str(events)])
	events.clear()
	# Skim the street
	_place(Vector3(-150, 3, 144), -PI * 0.5)
	await _frames(5)
	Input.action_press("move_forward")
	Input.action_press("boost")
	var skimmed := false
	var tempo_peak := 0.0
	for i in 150:
		await get_tree().physics_frame
		skimmed = skimmed or player.skimming
		tempo_peak = maxf(tempo_peak, player.tempo)
	_release_all()
	check("flying low and fast = SKIMMING, tempo builds", skimmed and tempo_peak > 10.0, "tempo peak %.0f (rank %s)" % [tempo_peak, player.rank()])
	var tp := player.tempo
	await _secs(4.0)
	check("tempo decays when you slow down", player.tempo < tp - 10.0, "%.0f -> %.0f" % [tp, player.tempo])
	# Crash into the spire
	events.clear()
	_place(Vector3(0, 100, 80), 0.0)
	Input.action_press("move_forward")
	Input.action_press("boost")
	await _secs(2.5)
	_release_all()
	check("boosting head-on into a wall = CRASH", _had("CRASH"), "speed after %.1f" % player.speed())
	await _secs(1.0)

	print("=== LOCK ===")
	_place(Vector3(-100, 170, -100), 0.0)
	var w5 := _wasp(Vector3(-103, 172, -150))
	await _frames(10)
	await _tap("lock")
	check("lock-on grabs the enemy near the crosshair", player.lock_target == w5, "")
	await _secs(1.0)
	var cam_to := (w5.global_position - player.rig.cam.global_position).normalized()
	check("locked camera frames the target", (-player.rig.cam.global_basis.z).angle_to(cam_to) < deg_to_rad(20.0), "")
	w5.queue_free()
	await _frames(5)

	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)
