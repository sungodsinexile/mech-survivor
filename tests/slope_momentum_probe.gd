extends "res://tests/probe_base.gd"
## Isolated real collision surfaces; no steering, boosts, track boundaries or AI.
const DT := 1.0 / 60.0

func _road(angle: float, origin: Vector3) -> StaticBody3D:
	var road := StaticBody3D.new()
	road.collision_layer = Game.LAYER_WORLD
	var c := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(80, 2, 1600)
	c.shape = shape
	c.position = Vector3.DOWN
	road.add_child(c)
	race.add_child(road)
	road.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(angle)), origin)
	return road

func _skate(angle: float, scale_: float, origin: Vector3) -> Dictionary:
	var road := _road(angle, origin)
	await _frames(2)
	var m := player
	var n := road.global_basis.y
	var dir := -road.global_basis.z
	m.reset_lab_state(Transform3D(road.global_basis, origin - n * 0.08), m.tuning.top_speed, true)
	m.floor_n = n
	m.ride_n = n
	m.velocity = dir*m.tuning.top_speed
	m.tuning.slope_gravity_scale = scale_
	m.throttle_in = 1.0
	var grounded_ticks := 0
	var initial := m.velocity.length()
	for i in 180:
		if m.grounded: m._ground(DT)
		else: m._air(DT)
		var pre := m.velocity
		m.move_and_slide()
		m._after_move(pre, DT)
		if m.grounded: grounded_ticks += 1
		await _frames(1)
	var speed := m.velocity.slide(n).length()
	print("[slope] ",angle," deg scale=",scale_," speed ",initial," -> ",speed," | grounded=",grounded_ticks," gravity gain/loss=",m.slope_speed_gained,"/",m.slope_speed_lost)
	road.queue_free()
	await _frames(2)
	return {"speed":speed,"grounded":grounded_ticks}

func _landing(angle: float, transfer: float, origin: Vector3, vy: float) -> Dictionary:
	var road := _road(angle, origin)
	await _frames(2)
	var m := player
	m.reset_lab_state(Transform3D(Basis.IDENTITY, origin+Vector3.UP*2.0), 65.0, false)
	m.tuning.slope_landing_transfer=transfer
	m.velocity = Vector3(0, vy, -65)
	var before := Vector3.ZERO
	var landed := false
	for i in 60:
		m._air(DT)
		before=m.velocity
		m.move_and_slide()
		m._after_move(before, DT)
		if m.grounded:
			landed=true
			break
		await _frames(1)
	var result := {"landed":landed,"speed":m.velocity.slide(road.global_basis.y).length(),"impact":m._land_vy,"hard":m.hard_landings,"retained":m.landing_speed_retained,"incoming":before.length()}
	print("[landing] ",angle," deg transfer=",transfer," ",result)
	road.queue_free()
	await _frames(2)
	return result

func _run() -> void:
	await _frames(4)
	race.set_physics_process(false)
	player.set_physics_process(false)
	player.course=null
	player.locked=false
	var origin := Vector3(1000, 1000, 1000)
	var t := player.tuning
	var scale_ := t.slope_gravity_scale
	var flat0 := await _skate(0,0,origin)
	var flat1 := await _skate(0,scale_,origin)
	var down0 := await _skate(-15,0,origin)
	var down1 := await _skate(-15,scale_,origin)
	var up1 := await _skate(15,scale_,origin)
	check("flat unchanged", absf(flat0.speed-flat1.speed)<0.1)
	check("downhill gains usable speed above base cap", down1.speed>t.top_speed+2)
	check("uphill loses speed", up1.speed<t.top_speed-2)
	check("all three slopes maintain road contact", down1.grounded>175 and up1.grounded>175 and flat1.grounded>175)
	var legacy := await _landing(-15,0,origin,-27)
	var matched := await _landing(-15,1,origin,-27)
	var hard := await _landing(0,1,origin,-40)
	check("matched slope retains tangent momentum without increasing total energy", matched.landed and matched.speed>=legacy.speed-0.01 and matched.speed<=matched.incoming+0.01 and matched.hard==0)
	check("flat hard landing still loses speed", hard.landed and hard.hard==1 and hard.speed<65)
	get_tree().quit(1 if fails else 0)
