extends Node
## godot --headless --fixed-fps 60 --path . res://scenes/piloting_lab.tscn -- --grind-test --shared-tuning
var lab: Node
var failures := 0

class Driver:
	extends RefCounted
	var hop := false
	var boost := false
	var vector := Vector2.ZERO
	var throttle := 1.0
	var brake := 0.0
	func drive(_mech: RacerMech) -> Dictionary:
		return {"throttle": throttle, "jump": hop, "boost": boost, "brake": brake, "vector": Vector2.UP if boost else vector}

func _ready() -> void:
	_run.call_deferred()

func check(label: String, ok: bool) -> void:
	print("[grind] ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func setup(lane: int, frame: String, driver: Driver) -> void:
	Game.frame_id = frame
	lab.player.tuning = TuningStore.runtime_preset(frame)
	lab.scenario = lab.FIRST_GRIND + lane
	lab.reset_trial()
	lab.countdown = 0.0
	lab.player.bot = driver

func mount(limit := 180) -> bool:
	for i in limit:
		await get_tree().physics_frame
		if lab.player.grinding():
			return true
	return false

func _run() -> void:
	var d := Driver.new()
	var p: RacerMech = lab.player
	for id in ["light", "medium", "heavy"]:
		setup(0, id, d)
		var mounted := await mount()
		check(id + " straight mounts", mounted)
		if not mounted:
			continue
		check(id + " entry preserves longitudinal speed", absf(p.speed() - p.grind_entry_speed) < 0.8)
		var initial := p.grind_station
		await frames(30)
		check(id + " traverses and stays constrained", p.grinding() and p.grind_station > initial + 10.0 and p.global_position.distance_to(p.grind_rail.point_at(p.grind_station)) < 0.05)
		var speed_before := p.speed()
		d.hop = true
		await frames(2)
		d.hop = false
		check(id + " jump dismounts, preserves forward momentum", not p.grinding() and p.grind_exit == "jump" and p.velocity.y > 0.0 and absf(p.velocity.dot(Vector3.FORWARD) - speed_before) < 2.0)
		await frames(6)
		check(id + " no immediate recapture", p.grind_mounts == 1)
	# Natural endpoint, slope and curve.
	for lane in [0, 2, 3, 4]:
		setup(lane, "light", d)
		var mounted := await mount()
		check("lane %d mounts" % lane, mounted)
		if not mounted:
			print("[grind] position ", p.global_position, " velocity ", p.velocity)
			continue
		var rail_length := p.grind_rail.length_m()
		for i in 600:
			await get_tree().physics_frame
			if not p.grinding():
				break
		check("lane %d natural exit" % lane, p.grind_exit == "end" and p.grind_distance > rail_length - 5.0 and p.grind_exit_speed > 10.0)
		if lane == 2:
			check("downhill contributes momentum", p.slope_speed_gained > 0.1)
		if lane == 3:
			check("curve changes heading", p.heading.x > 0.4)
	# Elevated rail: a real hop near the entry zone.
	setup(1, "light", d)
	while p.global_position.z > 362:
		await frames(1)
	d.hop = true
	await frames(16)
	d.hop = false
	check("elevated rail mounts after hop", await mount(180) or p.grind_mounts > 0)
	# Capture rejects a fast pass underneath and a transverse trajectory.
	var r: GrindRail = lab.grinds.lanes[1][0]
	var q := r.point_at(25.0)
	check("reject underneath", r.capture(q + Vector3(0,-1,2), q + Vector3(0,-1,-2), Vector3(0,0,-100)).is_empty())
	check("reject transverse", r.capture(q + Vector3(-2,0,0), q + Vector3(2,0,0), Vector3(100,0,0)).is_empty())
	check("swept high-speed crossing catches rail", not r.capture(q + Vector3(1.1,0.2,2), q + Vector3(-0.1,0.2,-2), Vector3(-30,0,-100)).is_empty())
	# Forward boost spends resources through the existing controller.
	setup(0, "light", d)
	check("boost trial mounts", await mount())
	p.fuel = p.tuning.fuel_max # isolate propulsion from the empty-grid experiment
	var before := p.speed()
	var spent := p.boost_spent
	d.boost = true
	await frames(25)
	d.boost = false
	check("rail boost is paid", p.boost_spent > spent and p.speed() > before)
	# A jump can transfer to a registered neighboring rail; no artificial teleport.
	var old_mode := Game.boost_input_mode
	Game.boost_input_mode = "hybrid"
	setup(5, "light", d)
	check("parallel trial mounts main", await mount())
	p.fuel = p.tuning.fuel_max
	var first := p.grind_rail
	d.hop = true
	d.vector = Vector2.RIGHT
	await frames(17)
	d.hop = false
	d.vector = Vector2.ZERO
	for i in 100:
		await frames(1)
		if p.grinding() and p.grind_rail != first:
			break
	check("parallel jump and paid lateral boost transfers", p.grinding() and p.grind_rail != first and p.grind_mounts == 2 and p.boost_spent > 0.0)
	Game.boost_input_mode = old_mode
	# A real obstacle must interrupt a rail, not be passed through by the constraint.
	setup(0, "light", d)
	check("blocked trial mounts", await mount())
	var block := StaticBody3D.new()
	block.collision_layer = Game.LAYER_WORLD
	var box := BoxShape3D.new()
	box.size = Vector3(8, 6, 2)
	var collider := CollisionShape3D.new()
	collider.shape = box
	block.add_child(collider)
	lab.add_child(block)
	block.global_position = p.grind_rail.point_at(p.grind_station + 12.0) + Vector3.UP * 2
	for i in 40:
		await frames(1)
		if not p.grinding():
			break
	check("body collision breaks attachment", not p.grinding() and p.grind_exit == "blocked" and p.scrapes + p.crashes > 0 and p.global_position.z > block.global_position.z + 1.0 and p.speed() < 5.0)
	block.queue_free()
	# Reset and legacy isolation.
	lab.scenario = 1
	lab.reset_trial()
	check("reset removes rail state and registrations", not p.grinding() and p.grind_mounts == 0 and p.grind_rails.is_empty())
	lab.select_wing(2)
	check("grinding wing selection", lab.scenario == lab.FIRST_GRIND)
	lab.scenario = lab.NAMES.size() - 1
	lab.next_scenario()
	check("grinding wing wraps independently", lab.scenario == lab.FIRST_GRIND)
	print("[grind] failures: ", failures)
	get_tree().quit(1 if failures else 0)
