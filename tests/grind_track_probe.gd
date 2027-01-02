extends "res://tests/probe_base.gd"
## Authored Track Lab regression, using the Shipyard rail in the saved scene.
## --course=custom_shipyard%20obstacle%20avoidance%20test --shared-tuning
## --test=res://tests/grind_track_probe.gd
## Add --pack to just verify all competitors receive the same registry.

class Cruise:
	func drive(_m: RacerMech) -> Dictionary:
		return {"throttle": 1.0}

func _run() -> void:
	await _frames(3)
	if Game.course_id == "speedway":
		check("stock course has no registered rails", race.course.grind_rails.is_empty() and player.grind_rails.is_empty())
		get_tree().quit(1 if fails else 0)
		return
	check("Shipyard uses authored Track Lab course", race.course is AuthoredCourse)
	var rail := race.course.get_node_or_null("GrindRail") as GrindRail
	check("authored rail survives scenery adoption and is usable", rail != null and rail.usable())
	check("player receives actual Shipyard rail", rail != null and race.course.grind_rails.has(rail) and player.grind_rails == race.course.grind_rails)
	if fails:
		get_tree().quit(1)
		return
	if "--pack" in OS.get_cmdline_user_args():
		check("pack loads and rivals receive actual rail", race.pack != null and not race.pack.rivals.is_empty() and race.pack.rivals.all(func(m): return m.grind_rails == race.course.grind_rails))
		get_tree().quit(1 if fails else 0)
		return
	# Controlled local approach, not a scripted attachment or rail-only physics.
	# No position/velocity overrides once the race starts.
	var tangent := rail.tangent_at(0.0)
	var origin := rail.point_at(0.0) - tangent * 2.0 + Vector3.UP * 0.15
	player.place_at(Transform3D(Basis.looking_at(tangent), origin), 40.0)
	player.grounded = false
	race._previous_s = player.progress_s
	race._previous_position = origin
	player.bot = Cruise.new()
	race.count_t = 0.001
	print("[rail approach] ", origin, " tangent ", tangent, " length ",rail.length_m())
	for i in 360:
		await _frames(1)
		if player.grind_mounts > 0 and not player.grinding():
			break
	check("automatic capture on Shipyard rail", player.grind_mounts > 0, str([player.global_position,player.grind_mounts,player.grind_exit]))
	check("full physical traversal and natural exit", player.grind_exit == "end" and player.grind_distance >= rail.length_m() - 0.1 and player.falls == 0 and player.crashes == 0, str(player.grind_distance))
	check("telemetry includes Shipyard rail", race.telemetry.metadata.get("grind_rails",[]).any(func(r): return r.path == "GrindRail"))
	var column: int = race.telemetry.COLUMNS.find("grind_rail")
	check("telemetry identifies the mounted rail", race.telemetry.racers[0].samples.any(func(row): return row[column] == "GrindRail"))
	print("[rail result] ", player.grind_exit, " distance ",player.grind_distance, " falls ",player.falls," crashes ",player.crashes)
	get_tree().quit(1 if fails else 0)
