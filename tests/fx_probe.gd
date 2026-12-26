extends "res://tests/probe_base.gd"
## Machine effects: the right one fires for the right reason, and racing creates no nodes.
##   godot --headless --fixed-fps 60 --path . -- --pack --course=custom_scrapyard_test --test=res://tests/fx_probe.gd


class Hold:
	var d := {}
	func _init(x: Dictionary) -> void: d = x
	func drive(_m: Object) -> Dictionary: return d


var fx: MachineFx


func _put(at: Vector3, dir: Vector3, speed: float, input: Dictionary) -> void:
	race.state = "run"
	player.locked = false
	player.bot = Hold.new(input)
	player.place_at(Transform3D(Basis.looking_at(dir, Vector3.UP), at), speed)
	player.fuel = player.tuning.fuel_max
	await _frames(6)


## What was born over some ticks.
func _during(ticks: int) -> Dictionary:
	var a := fx.born.duplicate()
	await _frames(ticks)
	var out := {}
	for k: String in a:
		out[k] = fx.born[k] - a[k]
	return out


func _run() -> void:
	await _frames(10)
	fx = MachineFx.of(player)
	for r in race.pack.rivals:
		r.set_physics_process(false)          # one machine at a time, so counts mean something
		r.model.set_physics_process(false)
	await _put(Vector3(0, 1, 170), Vector3.FORWARD, 0.0, {})
	await _frames(120)
	var n := await _during(30)
	check("standing still raises nothing", n["puff"] == 0 and n["spark"] == 0, str(n))
	await _put(Vector3(0, 1, 170), Vector3.FORWARD, 70.0, {"throttle": 1.0})
	n = await _during(30)
	check("road: dust and tracks, no sparks", n["puff"] > 15 and n["track"] > 30 and n["spark"] == 0, str(n))
	await _put(Vector3(285, 9, 50), Vector3.BACK, 40.0, {"throttle": 1.0})
	n = await _during(24)
	check("steel deck: sparks, no dust", n["spark"] > 20 and n["puff"] == 0, str(n))
	await _put(Vector3(20.5, 1, 62), Vector3(0.12, 0, -1).normalized(), 60.0, {"throttle": 1.0, "steer": 0.2})
	var before := player.scrapes
	n = await _during(50)
	check("wall: scrape sparks", player.scrapes > before and n["spark"] > 25, str(n))
	check("a scrape is not a firework", n["spark"] < 700, str(n["spark"]))
	await _put(Vector3(8, 1, 55), Vector3(1, 0, -0.25).normalized(), 50.0, {"throttle": 1.0})
	before = player.crashes
	n = await _during(50)
	check("crash: a star, sparks, chips and dust", player.crashes > before and n["star"] >= 1 and n["spark"] > 30, str(n))
	await _put(Vector3(0, 20, 170), Vector3.FORWARD, 20.0, {})
	before = player.hard_landings
	n = await _during(80)
	check("hard landing: a skirt of dust", player.hard_landings > before and n["puff"] >= 14, str(n))
	await _put(Vector3(0, 1, 170), Vector3.FORWARD, 60.0, {"throttle": 1.0, "boost": true})
	check("boost lengthens the flame", player.boosting and float(player.model._main_flames[0].get_instance_shader_parameter("reach")) > 3.0)

	# The Visuals menu: switches, amounts, and effects that hold still to be adjusted.
	var set := Game.fx_settings
	var road := {"throttle": 1.0}
	set.set_number("dust_amount", 1.0)
	await _put(Vector3(0, 1, 170), Vector3.FORWARD, 70.0, road)
	var full := await _during(30)
	set.set_number("dust_amount", 0.25)
	await _put(Vector3(0, 1, 170), Vector3.FORWARD, 70.0, road)
	var low := await _during(30)
	check("dust amount scales how much is raised", low["puff"] > 0 and low["puff"] < full["puff"] * 0.45, "%d down to %d" % [full["puff"], low["puff"]])
	set.set_on("dust", false)
	set.set_on("marks", false)
	await _put(Vector3(0, 1, 170), Vector3.FORWARD, 70.0, road)
	n = await _during(30)
	check("switched off means none", n["puff"] == 0 and n["track"] == 0, str(n))
	set.reset_defaults()
	var solid: Shader = fx._mat["puff"].shader
	set.set_number("dust_opacity", 0.5)
	check("see-through dust uses its own shader", fx._mat["puff"].shader != solid)
	set.reset_defaults()
	check("reset brings the solid look back", fx._mat["puff"].shader == solid)
	Game.ui_open = true
	await _frames(2)
	var clock := fx.now
	await _frames(30)
	check("effects hold still while a menu is open", fx.now == clock)
	Game.ui_open = false
	await _frames(5)
	check("and carry on afterwards", fx.now > clock)

	# A real pack race: fixed pools, so no nodes come or go.
	for r in race.pack.rivals:
		r.set_physics_process(true)
		r.model.set_physics_process(true)
	await _put(Vector3(0, 1, 170), Vector3.FORWARD, 60.0, {})
	player.bot = (load("res://tests/bot_driver.gd") as GDScript).new(race.course)
	await _frames(60)
	var nodes := fx.get_child_count()
	var t0 := Time.get_ticks_usec()
	n = await _during(600)
	var ms := (Time.get_ticks_usec() - t0) / 600000.0
	check("effects never create nodes", fx.get_child_count() == nodes and nodes == 4, "%d" % nodes)
	check("pools are big enough for a pack", n["puff"] / 10.0 * 0.8 < MachineFx.POOL["puff"] and n["spark"] / 10.0 * 0.6 < MachineFx.POOL["spark"], "%s in 10 s" % n)
	print("  whole game, %d racers: %.2f ms per tick on this machine" % [race.pack.rivals.size() + 1, ms])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
