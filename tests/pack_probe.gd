extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 --path . -- --pack --course=speedway --test=res://tests/pack_probe.gd
const Driver := preload("res://scripts/race/rival_driver.gd")

func _run() -> void:
	await _frames(5)
	var p := race.pack
	var c := race.course
	if "--high-drift" in OS.get_cmdline_user_args():
		player.tuning.drift_grip = 90.0
		if p != null:
			for rival in p.rivals:
				rival.tuning.drift_grip = 90.0
	check("pack spawned four same-physics racers", p != null and p.rivals.size() == 4 and get_tree().get_nodes_in_group("player").size() == 1)
	if p == null:
		get_tree().quit(1)
		return
	check("rivals have no competing cameras", p.rivals.all(func(m): return m.rig == null and m.tuning != null and m.is_rival))
	check("collision mask and default modes", player.pack_contact and (player.collision_mask & Game.LAYER_PLAYER) != 0 and player.resource_mode == "shared" and player.boost_mode == "sustained")
	check("boost namespaces differ", Race.ghost_path_for(Game.course_id, Game.frame_id, "shared", "pulse") != Race.ghost_path_for(Game.course_id, Game.frame_id, "shared", "sustained"))
	if Game.course_id == "speedway":
		check("speedway length and constant width", c.length > 3300.0 and c.length < 3500.0 and is_equal_approx(c.road_width(20.0), 48.0))
		check("speedway has long straight", c.forward(50.0).angle_to(c.forward(750.0)) < 0.01)
	elif Game.course_id == "ridgeline":
		var top := -INF
		for pos in c.pos:
			top = maxf(top, pos.y)
		check("ridgeline has elevation and checkpoints", top > 25.0 and c.checkpoints.size() > 25)
	# Countdown and menu pause.
	var initial := p.rivals[0].global_position
	await _frames(15)
	check("rival locked during countdown", p.rivals[0].locked and initial.distance_to(p.rivals[0].global_position) < 3.0)
	Game.ui_open = true
	await _frames(3)
	var paused := p.rivals[0].global_position
	var t := race.count_t
	await _frames(12)
	check("menu pauses pack and timer", p.rivals[0].global_position.is_equal_approx(paused) and is_equal_approx(t, race.count_t))
	Game.ui_open = false
	# Test symmetric contact accounting with deterministic input, then put grid back.
	var other := p.rivals[0]
	var before := player.fuel
	var other_before := other.fuel
	other.velocity = Vector3.ZERO
	player.velocity = Vector3.FORWARD * 30.0
	player._racer_contact(other, Vector3.BACK, player.velocity)
	check("relative contact debits both shared reserves", player.fuel < before and other.fuel < other_before and player.contact_hits == 1 and other.contact_hits == 1)
	check("relative contact imparts momentum, no spinout", other.velocity.z < 0.0 and player.spin_t == 0.0 and other.spin_t == 0.0)
	var after := other.fuel
	player._racer_contact(other, Vector3.BACK, Vector3.FORWARD * 30.0)
	check("same pair not double-damaged this tick", is_equal_approx(after, other.fuel))
	player.place_at(p._grid_transform(c.start_s + 16.0, 0.0))
	other.place_at(p._grid_transform(c.start_s + 26.0, float(other.bot.lane)))
	# Run independent NPC physics, with a bot on the player seat to finish the race.
	var driver := Driver.new(c)
	driver.lane = 0.0
	driver.aggression = 0.60
	driver.peers.assign([player] + p.rivals)
	player.bot = driver
	race.count_t = 0.05
	var limit := 240.0 if Game.course_id != "original" else 480.0
	var elapsed := 0.0
	var seen_boost := false
	var seen_position_change := false
	var initial_rank := p.position()
	while race.state != "finished" and elapsed < limit:
		await _frames(1)
		elapsed += 1.0 / 60.0
		seen_boost = seen_boost or p.rivals.any(func(m): return m.boosting)
		seen_position_change = seen_position_change or p.position() != initial_rank
	player.bot = null
	var laps := []
	for m in p.rivals:
		var rec: Dictionary = p.records[m]
		laps.append(int(rec["laps"]))
		print("[pack] ", m.name, " laps=", rec["laps"], " finish=", rec["finish"], " peak=", rec["peak"], " crashes=", m.crashes, " falls=", m.falls, " contact=", m.contact_hits, " shunts=", m.side_count)
	check("at least three rivals complete one lap", laps.count(0) <= 1, str(laps))
	check("player completes three validated laps", race.state == "finished" and race.laps_done == 3, "elapsed %.2fs" % elapsed)
	check("live rank changes during race", seen_position_change)
	if Game.course_id == "speedway" or Game.course_id == "ridgeline":
		check("AI uses sustained boost on open sections", seen_boost)
	check("pack finish placement valid", p.player_place >= 1 and p.player_place <= 5 and p.finish_order.has(player))
	check("pack does not load time trial ghost", not race.ghost_model.visible)
	if "--high-drift" in OS.get_cmdline_user_args() and Game.ai_skill == "expert":
		check("high-grip rivals actually enter drift using controls", p.rivals.any(func(m): return m.bot.drift_entries > 0))
	print("=== PACK DONE: %d failures ===" % fails)
	get_tree().quit(1 if fails else 0)
