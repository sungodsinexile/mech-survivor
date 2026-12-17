extends Node
## Headless probe:  godot --headless --fixed-fps 60 --path . -- --probe
## Also:            ... -- --probe --no-enemies   (checks the enemies-off switch)

var player: FlightMech
var main: Node
var fails := 0
var events: Array = []
var autopilot := false
var ap_index := 0


func _ready() -> void:
	main = get_tree().current_scene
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
	for a in ["move_forward", "move_back", "move_left", "move_right", "ascend", "descend", "dodge", "gun",
			"atk_strike", "atk_slash", "atk_slam", "atk_kick", "ultimate", "lock"]:
		Input.action_release(a)


func _path(i: int) -> Node3D:
	return main.path[clampi(i, 0, main.path.size() - 1)]


func _place_on_path(i: int, yaw_offset := 0.0) -> void:
	var m := _path(i)
	var x := m.global_transform
	x.basis = Basis(Vector3.UP, x.basis.get_euler().y + yaw_offset)
	player.place_at(x)
	player.lock_target = null
	player.tempo = 0.0
	player.ult = 0.0
	player.ap = player.tuning.ap_max
	player.combat.combo_t = 0.0
	player.combat.queue.clear()
	main.path_index = i
	ap_index = i


func _tap(action: String, frames := 2) -> void:
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)
	await _frames(1)


func _wasp(pos: Vector3, hp := 45.0) -> Wasp:
	var w := Wasp.new()
	w.frozen = true
	w.position = pos
	main.add_child(w)
	w.max_hp = hp
	w.hp = hp
	return w


func _had(label: String) -> bool:
	for e in events:
		if str(e[0]).begins_with(label):
			return true
	return false


func _clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.queue_free()
	player.combat.stick_t = 0.0
	player.combat.target = null


## Steer the camera at the racing line a few markers ahead (stick forward then follows it).
func _physics_process(_dt: float) -> void:
	if not autopilot:
		return
	var best := ap_index
	var bd := INF
	for i in range(ap_index, mini(ap_index + 6, main.path.size())):
		var d: float = _path(i).global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = i
	ap_index = best
	var lookahead := 3 + int(player.speed() / 40.0)
	var tgt: Vector3 = _path(ap_index + lookahead).global_position
	var to := tgt - player.rig.cam.global_position
	player.rig.yaw = atan2(-to.x, -to.z)
	player.rig.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	player.rig.idle_t = 0.0


func _fly_ahead(seconds: float, strength := 1.0) -> void:
	autopilot = true
	Input.action_press("move_forward", strength)
	await _secs(seconds)


func _run() -> void:
	await _frames(5)
	if "--no-enemies" in OS.get_cmdline_user_args():
		print("=== ENEMIES OFF ===")
		check("enemies-off spawns nothing", get_tree().get_nodes_in_group("enemy").size() == 0, "%d enemies" % get_tree().get_nodes_in_group("enemy").size())
		get_tree().quit(fails)
		return
	var enemy_count := get_tree().get_nodes_in_group("enemy").size()
	check("level spawns its canyon enemies", enemy_count >= 15, "%d enemies at markers" % enemy_count)
	# Unit tests below spawn their own enemies; keep the arenas from locking around them.
	Game.enemies_enabled = false
	_clear_enemies()
	await _frames(5)
	var t := player.tuning

	print("=== FLIGHT ===")
	_place_on_path(50)
	await _frames(5)
	await _fly_ahead(1.8, 0.4)
	check("light stick = cruise", absf(player.speed() - t.cruise_speed) < 2.0, "%.1f m/s (cruise %.0f)" % [player.speed(), t.cruise_speed])
	Input.action_press("move_forward", 1.0)
	var t95 := -1.0
	for i in 180:
		await get_tree().physics_frame
		if t95 < 0.0 and player.speed() > t.boost_speed * 0.95:
			t95 = i / 60.0
	check("full stick = boost, no button", player.boosting and player.speed() > t.boost_speed * 0.95, "%.1f m/s, 95%% in %.2fs, tempo %.0f" % [player.speed(), t95, player.tempo])
	var v0 := player.speed()
	Input.action_release("move_forward")
	await _secs(1.0)
	check("let go = coast down", player.speed() < v0 - 20.0 and player.speed() > 5.0, "%.0f -> %.0f m/s in 1s" % [v0, player.speed()])
	Input.action_press("move_forward", 1.0)
	await _secs(1.5)
	Input.action_release("move_forward")
	Input.action_press("dodge")
	await _secs(0.8)
	Input.action_release("dodge")
	check("hold L2, stick centered = brake", player.speed() < 5.0, "%.1f m/s after 0.8s" % player.speed())
	autopilot = false

	# Dodge
	_place_on_path(52)
	await _frames(5)
	var p0 := player.global_position
	Input.action_press("move_right", 1.0)
	await _frames(2)
	await _tap("dodge")
	var had_i := player.iframes > 0.0
	Input.action_release("move_right")
	await _secs(0.4)
	check("tap L2 + stick = dodge with i-frames", had_i and player.global_position.distance_to(p0) > 6.0, "moved %.1f m" % player.global_position.distance_to(p0))

	# Drift: boost along the path, then hold L2 + stick right
	_place_on_path(48)
	await _frames(5)
	await _fly_ahead(1.5)
	autopilot = false
	var vdir0 := player.velocity.normalized()
	var spd0 := player.speed()
	Input.action_release("move_forward")
	Input.action_press("move_right", 1.0)
	Input.action_press("dodge")
	await _secs(0.5)
	var head_turn := rad_to_deg(player.heading.angle_to(vdir0))
	var vel_turn := rad_to_deg(player.velocity.normalized().angle_to(vdir0))
	var drifting := player.drifting
	events.clear()
	Input.action_release("dodge")
	await _frames(2)
	var vel_after := rad_to_deg(player.velocity.normalized().angle_to(vdir0))
	Input.action_release("move_right")
	check("drift: body swings, momentum slides, release fires you out", drifting and head_turn > 60.0 and vel_turn < head_turn * 0.5 and vel_after > 60.0 and _had("DRIFT BOOST"),
		"heading turned %.0f°, velocity only %.0f° while sliding, %.0f° after release; speed %.0f -> %.0f" % [head_turn, vel_turn, vel_after, spd0, player.speed()])
	_release_all()
	await _secs(1.0)

	# Altitude on the bumpers
	_place_on_path(52)
	await _frames(5)
	var y0 := player.global_position.y
	Input.action_press("ascend")
	await _secs(1.0)
	Input.action_release("ascend")
	check("R1 climbs", player.global_position.y > y0 + 15.0, "+%.1f m in 1s" % (player.global_position.y - y0))

	# Crash into a canyon wall (inside node 1, turned 90° from the path)
	events.clear()
	_place_on_path(55, PI * 0.5)
	await _frames(5)
	Input.action_press("move_forward", 1.0)
	await _secs(4.0)
	_release_all()
	check("boosting head-on into a wall = CRASH (not a dead stop)", _had("CRASH"), "speed after %.0f m/s" % player.speed())

	print("=== COMBAT ===")
	# Speed is damage
	_place_on_path(55)
	await _frames(5)
	var fwd := -player.global_basis.z
	var w := _wasp(player.global_position + fwd * 15.0, 2000.0)
	await _frames(3)
	await _tap("atk_strike")
	await _secs(0.5)
	var stand := player.combat.last_damage
	if is_instance_valid(w): w.queue_free()
	_clear_enemies()
	_place_on_path(45)
	await _frames(3)
	var w2 := _wasp(_path(62).global_position, 2000.0)
	await _fly_ahead(0.1)
	for i in 300:
		await get_tree().physics_frame
		if player.global_position.distance_to(w2.global_position) < 40.0:
			break
	player.tempo = 0.0
	autopilot = false
	player.lock_target = w2
	await _tap("atk_strike")
	for i in 60:
		await get_tree().physics_frame
		if player.combat.last_damage != stand:
			break
	var fast := player.combat.last_damage
	check("speed is damage", fast > stand * 4.0, "standing %.0f, at %.0f km/h %.0f" % [stand, player.combat.momentum * 3.6, fast])
	# Mash after the fast entry: follow-ups keep the momentum
	var dmgs := []
	for k in 4:
		await _tap("atk_slash" if k % 2 == 0 else "atk_strike")
		await _secs(0.1)
		dmgs.append(player.combat.last_damage)
	check("mashing after a fast entry keeps hitting hard", (dmgs[3] as float) > fast * 0.4 and player.combat.combo_n >= 4, "follow-ups %s, combo %d" % [str(dmgs.map(func(x): return roundi(x))), player.combat.combo_n])
	_release_all()
	if is_instance_valid(w2): w2.queue_free()
	_clear_enemies()
	await _secs(0.5)

	# Tier 1 moves
	_place_on_path(55)
	await _frames(3)
	fwd = -player.global_basis.z
	var side := player.global_basis.x
	var a1 := _wasp(player.global_position + fwd * 6.0 + side * 2.0, 2000.0)
	var a2 := _wasp(player.global_position + fwd * 6.0 - side * 2.0, 2000.0)
	await _frames(3)
	await _tap("atk_slash")
	await _secs(0.2)
	check("□ slash cleaves two enemies", a1.hp < 2000.0 and a2.hp < 2000.0, "hp %.0f / %.0f" % [a1.hp, a2.hp])
	if is_instance_valid(a1): a1.queue_free()
	if is_instance_valid(a2): a2.queue_free()
	var s1 := _wasp(player.global_position + fwd * 6.0, 2000.0)
	await _frames(3)
	player.combat.combo_t = 0.0
	await _tap("atk_slam")
	await _frames(3)
	check("△ slam spikes downward", s1.velocity.y < -15.0 and s1.launched(), "enemy vy %.0f" % s1.velocity.y)
	if is_instance_valid(s1): s1.queue_free()
	var k1 := _wasp(player.global_position + fwd * 6.0, 2000.0)
	await _frames(3)
	player.combat.combo_t = 0.0
	await _tap("atk_kick")
	await _frames(3)
	check("○ kick launches", k1.launched(), "enemy speed %.0f" % k1.velocity.length())
	# Tier 2: ✕ becomes vanish on a launched enemy
	player.tempo = 55.0
	await _frames(2)
	var name2 := player.combat.move_name("strike")
	var hp_before := k1.hp
	await _tap("atk_strike")
	await _frames(4)
	check("tier 2: ✕ = VANISH onto the launched enemy", name2 == "VANISH" and k1.hp < hp_before and player.global_position.distance_to(k1.global_position) < 12.0, "button read '%s', hp %.0f -> %.0f" % [name2, hp_before, k1.hp])
	if is_instance_valid(k1): k1.queue_free()
	_clear_enemies()
	await _secs(0.3)

	# Tier 2 kick = flip kick (upward), slam shockwave
	_place_on_path(55)
	await _frames(3)
	fwd = -player.global_basis.z
	player.tempo = 55.0
	var f1 := _wasp(player.global_position + fwd * 6.0, 2000.0)
	await _frames(3)
	await _tap("atk_kick")
	await _frames(3)
	check("tier 2: ○ = FLIP KICK launches upward", f1.velocity.y > 20.0, "enemy vy %.0f" % f1.velocity.y)
	if is_instance_valid(f1): f1.queue_free()
	player.tempo = 55.0
	player.combat.combo_t = 0.0
	var m1 := _wasp(player.global_position + fwd * 6.0, 2000.0)
	var m2 := _wasp(player.global_position + fwd * 6.0 + side * 7.0, 2000.0)
	await _frames(3)
	await _tap("atk_slam")
	await _frames(3)
	check("tier 2: △ = METEOR shockwave hits a second enemy", m2.hp < 2000.0, "second enemy hp %.0f" % m2.hp)
	if is_instance_valid(m1): m1.queue_free()
	if is_instance_valid(m2): m2.queue_free()
	_clear_enemies()
	await _secs(0.3)

	# Tier 3: triple rush, tornado, air slash
	_place_on_path(55)
	await _frames(3)
	fwd = -player.global_basis.z
	player.tempo = 95.0
	player.combat.combo_t = 0.0
	var r1 := _wasp(player.global_position + fwd * 6.0, 4000.0)
	await _frames(3)
	await _tap("atk_strike")
	await _secs(0.3)
	check("tier 3: ✕ = TRIPLE RUSH (3 hits from one press)", player.combat.combo_n >= 3, "combo %d" % player.combat.combo_n)
	if is_instance_valid(r1): r1.queue_free()
	player.tempo = 95.0
	player.combat.combo_t = 0.0
	var far := _wasp(player.global_position + fwd * 40.0, 4000.0)
	await _frames(3)
	player.lock_target = null
	await _tap("atk_slash")
	await _frames(3)
	check("tier 3: □ = AIR SLASH hits 40 m ahead", far.hp < 4000.0, "hp %.0f" % far.hp)
	if is_instance_valid(far): far.queue_free()
	_clear_enemies()
	await _secs(0.3)

	# Machine gun: wears down, can't kill, leaves BROKEN
	events.clear()
	_place_on_path(55)
	await _frames(3)
	fwd = -player.global_basis.z
	var g := _wasp(player.global_position + fwd * 25.0, 45.0)
	await _frames(3)
	player.lock_target = g
	Input.action_press("gun")
	await _secs(3.0)
	Input.action_release("gun")
	await _frames(5)
	check("R2 gun chips to the floor but can't kill; enemy BROKEN", g.is_alive() and g.broken and absf(g.hp - 45.0 * t.gun_floor) < 0.5, "hp %.1f, broken=%s" % [g.hp, g.broken])
	events.clear()
	player.tempo = 0.0
	await _tap("atk_kick")
	await _secs(2.0)
	check("melee on a BROKEN enemy = BREAK", _had("BREAK"), "events %s" % str(events.map(func(e): return e[0])))
	_clear_enemies()
	await _secs(0.3)

	# Kill boost + retarget
	_place_on_path(55)
	await _frames(3)
	fwd = -player.global_basis.z
	side = player.global_basis.x
	var kb := _wasp(player.global_position + fwd * 6.0, 45.0)
	var nxt := _wasp(player.global_position + fwd * 30.0 + side * 30.0, 45.0)
	await _frames(3)
	player.lock_target = kb
	player.tempo = 0.0
	var spd_before := player.speed()
	player.combat.momentum = 60.0
	player.combat.combo_t = 0.5
	await _tap("atk_kick")
	await _frames(3)
	check("kill = speed boost (wasp)", not kb.is_alive() and player.speed() > 55.0, "speed %.0f -> %.0f m/s (+%.1f from a %d HP wasp)" % [spd_before, player.speed(), player.last_kill_boost, 45])
	check("kill while locked = lock jumps to the next enemy", player.lock_target == nxt, "")
	_clear_enemies()
	await _secs(0.5)
	_place_on_path(55)
	await _frames(3)
	var br := Brute.new()
	br.frozen = true
	br.position = player.global_position - player.global_basis.z * 7.0
	main.add_child(br)
	await _frames(3)
	br.hp = 1.0
	player.combat.momentum = 70.0
	player.combat.combo_t = 0.5
	await _tap("atk_kick")
	await _frames(3)
	check("kill a brute = big speed boost", player.last_kill_boost > 25.0, "+%.0f m/s" % player.last_kill_boost)
	_clear_enemies()
	await _secs(0.5)

	# Overdrive
	_place_on_path(55)
	await _frames(3)
	fwd = -player.global_basis.z
	side = player.global_basis.x
	var od := []
	for k in 4:
		od.append(_wasp(player.global_position + fwd * (20.0 + k * 12.0) + side * (k * 8.0 - 12.0), 300.0))
	await _frames(3)
	player.ult = 100.0
	await _tap("ultimate")
	await _secs(1.5)
	var hit := od.filter(func(e): return not is_instance_valid(e) or not e.is_alive() or e.hp < 300.0).size()
	check("L3 OVERDRIVE hits every enemy in range", hit == 4 and Engine.time_scale == 1.0 and player.ult == 0.0, "%d/4 hit" % hit)
	_clear_enemies()
	await _secs(1.0)

	print("=== FULL RUN (autopilot along the racing line, enemies cleared) ===")
	events.clear()
	_place_on_path(0)
	main.best_index = 0
	main.elapsed = 0.0
	await _frames(5)
	autopilot = true
	Input.action_press("move_forward", 1.0)
	var crashes := 0
	var max_spd := 0.0
	var slow_t := 0.0
	var ran := 0.0
	while not main.finished and ran < 150.0:
		await get_tree().physics_frame
		ran += 1.0 / 60.0
		max_spd = maxf(max_spd, player.speed())
		if player.speed() < t.boost_speed * 0.6 and ran > 2.0:
			slow_t += 1.0 / 60.0
	for e in events:
		if e[0] == "CRASH":
			crashes += 1
	_release_all()
	autopilot = false
	check("the canyon can be flown start to finish at speed", main.finished and crashes <= 2,
		"%.1fs for %.0f m, crashes %d, top %.0f km/h, %.1fs below 60%% boost speed, progress %.0f%%" % [ran, 3880.0, crashes, max_spd * 3.6, slow_t, main.progress() * 100.0])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit(fails)
