extends "res://tests/probe_base.gd"
## godot --headless --fixed-fps 60 -- --test=res://tests/wall_contact_probe.gd
const DT := 1.0/60.0
const ORIGIN := Vector3(1000,1000,1000)

func _box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	race.add_child(body)
	body.global_position = ORIGIN + center

func _move(v: Vector3) -> void:
	player.velocity = v + Vector3.DOWN*2
	var before := player.velocity
	player.move_and_slide()
	player._after_move(before,DT)

func _hit(angle: float, speed: float) -> void:
	player.reset_lab_state(Transform3D(Basis.IDENTITY,ORIGIN+Vector3(-1.36,-0.09,0)),0,true)
	player.heading = Vector3.FORWARD.rotated(Vector3.UP,-deg_to_rad(angle))
	player.drifting = true
	_move(player.heading*speed)
	print("[wall] ",angle," degrees at ",speed*3.6," km/h, exit ",-player.velocity.z*3.6," km/h, crashes ",player.crashes)

func _run() -> void:
	await _frames(4)
	race.set_physics_process(false)
	player.set_physics_process(false)
	player.course=null
	player.locked=false
	player.tuning.crash_speed=80
	_box(Vector3.DOWN, Vector3(100,2,500))
	_box(Vector3(1,5,0), Vector3(2,10,500))
	await _frames(2)
	player.tuning.crash_angle_deg=0
	_hit(36,500/3.6)
	check("zero angle preserves legacy crash",player.crashes==1)
	player.tuning.crash_angle_deg=45
	_hit(36,500/3.6)
	check("fast drift stays a scrape",player.scrapes==1 and player.crashes==0 and player.drifting)
	check("keep tangent with scrape cost", -player.velocity.z>95 and -player.velocity.z<113)
	_hit(8,100)
	check("shallow hit stays fast",player.scrapes==1 and -player.velocity.z>94)
	var start := -player.velocity.z
	var armor := player.armor_charge
	for i in 20:
		_move(Vector3(6,0,player.velocity.z))
		await _frames(1)
	check("sustained grinding costs speed and armor once per tick",player.scrapes==1 and player.armor_charge<armor and -player.velocity.z<start and -player.velocity.z>start-10)
	var x := player.global_position.x
	_move(Vector3(-18,0,player.velocity.z))
	check("steering away releases immediately",player.global_position.x<x-0.2 and not player._on_wall)
	_hit(8,100)
	player.velocity=Vector3.ZERO
	player._recover_scrape_tangent(Vector3(14,-2,-99),Vector3.LEFT)
	check("solver stall only recovers travel along wall",player.velocity.is_equal_approx(Vector3(0,0,-99)))
	_hit(60,110)
	check("steep impact crashes",player.crashes==1 and not player.drifting)
	_hit(90,110)
	check("head on stops",player.crashes==1 and player.speed()<10)
	_hit(60,65)
	check("speed threshold still applies",player.crashes==0 and player.scrapes==1)
	print("WALL CONTACT: ",fails," failures")
	get_tree().quit(int(fails!=0))
