extends "res://tests/probe_base.gd"
## The scrapyard kit: every piece, the course hook-up, and driving over, under and through it.
##   godot --headless --fixed-fps 60 --path . -- --pack --course=custom_scrapyard_test --test=res://tests/kit_probe.gd

const DIR := "res://art/kits/scrapyard/"
const Bot := preload("res://tests/bot_driver.gd")


func _pieces() -> void:
	var bad: Array[String] = []
	var count := 0
	for f in ResourceLoader.list_directory(DIR):
		if f.get_extension() != "glb":
			continue
		count += 1
		var p: Node = (load(DIR + f) as PackedScene).instantiate()
		var ok := p is KitPiece and (p as KitPiece).footprint.has_volume()
		for mi: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			ok = ok and mi.material_override != null and mi.material_override.resource_path.begins_with("res://materials/kit_")
		for b: StaticBody3D in p.find_children("*", "StaticBody3D", true, false):
			ok = ok and b.collision_layer == Game.LAYER_WORLD and b.collision_mask == 0
		if not ok:
			bad.append(f)
		p.free()
	check("every piece imports ready to use", bad.is_empty() and count >= 30, "%d pieces, problems: %s" % [count, bad])


## Coast in a straight line through a set piece. Returns [distance made, highest point, crashes].
func _run_through(from: Vector3, to: Vector3, speed: float, ticks: int) -> Array:
	player.bot = null
	player.set("locked", false)
	race.state = "run"
	var fwd := (to - from).normalized()
	player.place_at(Transform3D(Basis.looking_at(fwd, Vector3.UP), from), speed)
	var crashes := player.crashes
	var top := from.y
	for i in ticks:
		await _frames(1)
		top = maxf(top, player.global_position.y)
	return [(player.global_position - from).dot(fwd), top, player.crashes - crashes]


func _run() -> void:
	await _frames(10)
	_pieces()
	var c := race.course as AuthoredCourse
	check("course compiles for a pack", race._course_error == "" and c.data.pack_errors.is_empty())
	check("scenery survives into the race", KitPiece.all_under(c).size() > 250, "%d pieces" % KitPiece.all_under(c).size())
	var kit := c.data.blockers.filter(func(b): return b.has("kit"))
	check("rivals are told about pieces on the road", kit.size() > 5, "%d" % kit.size())
	check("nothing off the road is treated as an obstacle", kit.all(func(b): return absf(b.lat) <= c.road_width(b.s) * 0.5 + b.r))
	for r in race.pack.rivals:
		r.collision_mask = Game.LAYER_WORLD
	player.collision_mask = Game.LAYER_WORLD

	var over := await _run_through(Vector3(285, 1, -40), Vector3(285, 1, 100), 60.0, 110)
	check("up the ramps and along the deck", over[2] == 0 and over[1] > 7.5 and over[0] > 80.0, "made %.0f m, height %.1f m, crashes %d" % over)
	var under := await _run_through(Vector3(285, 1, 125), Vector3(285, 1, 40), 60.0, 60)
	check("underneath the deck", under[2] == 0 and under[1] < 4.0 and under[0] > 40.0, "made %.0f m, height %.1f m, crashes %d" % under)
	var tunnel := await _run_through(Vector3(12, 1, 0), Vector3(12, 1, -120), 90.0, 75)
	check("through the hull", tunnel[2] == 0 and tunnel[0] > 90.0, "made %.0f m, height %.1f m, crashes %d" % tunnel)
	var heap := await _run_through(Vector3(236, 1, 110), Vector3(236, 1, 60), 45.0, 90)
	check("over the small pile", heap[2] == 0 and heap[1] > 2.5, "made %.0f m, height %.1f m, crashes %d" % heap)

	# A real race.
	player.bot = Bot.new(c)
	await _place(c.start_s + 20.0, 20.0)
	var start: int = player.crashes
	var laps := {}
	for i in 60 * 75:
		await _frames(1)
	for r in race.pack.rivals:
		laps[r.name] = "%d laps, %d crashes, %d falls" % [race.pack.records[r].laps, r.crashes, r.falls]
	check("every rival completes a lap", race.pack.rivals.all(func(r): return race.pack.records[r].laps >= 1), str(laps))
	check("rivals do not run into the scenery", race.pack.rivals.all(func(r): return r.crashes <= 1), str(laps))
	check("a driver gets round without trouble", player.crashes - start <= 2 and player.falls == 0, "crashes %d, falls %d" % [player.crashes - start, player.falls])
	print("=== DONE: %d failures ===" % fails)
	get_tree().quit()
