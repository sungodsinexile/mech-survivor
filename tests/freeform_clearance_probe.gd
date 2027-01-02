extends "res://tests/probe_base.gd"
## Isolated collision-only variants inside the existing test scene. The
## cache is invalidated before each static geometry change (not a runtime feature).
const Corridor := preload("res://scripts/race/pilot_corridor.gd")
const Line := preload("res://scripts/race/racing_line.gd")

func _box(c: FreeformCourse,at: Vector3,size: Vector3,terrain := false,pitch := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer=5 if terrain else 1
	var shape := BoxShape3D.new()
	shape.size=size
	var collision := CollisionShape3D.new()
	collision.shape=shape
	body.add_child(collision)
	c.add_child(body)
	body.position=at
	body.rotation.x=pitch
	return body

func _run() -> void:
	await _frames(4)
	var c := race.course as FreeformCourse
	if c==null:
		get_tree().quit(1)
		return
	check("original grid and resets pass",c.validate_spawn_clearance(8).is_empty(),str(c.validate_spawn_clearance(8)))
	var blocked_reset := _box(c,c.resets[0].origin+Vector3.UP,Vector3(3,3,3))
	blocked_reset.name="DiagnosticObstacle"
	await _frames(2)
	var diagnostics := c.spawn_clearance_diagnostics(1)
	check("blocked reset identifies its exact authored marker",diagnostics.size()==1 and diagnostics[0].marker=="Checkpoints/Gate0/Reset",str(diagnostics))
	check("collision diagnostic names physical obstacle and location",diagnostics.size()==1 and "DiagnosticObstacle" in diagnostics[0].message and "-133.0" in diagnostics[0].message,str(diagnostics))
	race._freeform_checked=false
	await _frames(2)
	check("blocked race stops and displays persistent report",race.state=="finished" and not race.hud.draw.visible)
	var cfg := ConfigFile.new()
	check("editor clearance report round trips",cfg.load(FreeformLayout.REPORT_FILE)==OK and cfg.get_value(Game.course_id,"diagnostics",[])==diagnostics)
	blocked_reset.queue_free()
	await _frames(2)
	var reset := c.gates[0].get_node("Reset") as Marker3D
	reset.position.y+=10.0
	diagnostics=c.spawn_clearance_diagnostics(1)
	check("height-only failure explains sampled ground and marker height",diagnostics.size()==1 and "11.0 m above" in diagnostics[0].message,str(diagnostics))
	reset.position.y-=10.0
	check("fixed marker clears report",c.spawn_clearance_diagnostics(1).is_empty())
	# Close-fitting passage: 12m clear between actual static collision.
	_box(c,Vector3(-28,3,-565),Vector3(44,6,20))
	_box(c,Vector3(28,3,-565),Vector3(44,6,20))
	await _frames(2)
	check("narrow physical gap is passable",c.link_blocked(Vector3(0,0,-550),Vector3(0,0,-580),2.3).is_empty())
	check("narrow gap sides are blocked",not c.link_blocked(Vector3(8,0,-550),Vector3(8,0,-580),2.3).is_empty())
	var roof := _box(c,Vector3(0,6.5,-565),Vector3(12,1,20))
	c._clear_cache.clear()
	await _frames(2)
	check("adequate headroom remains passable",c.link_blocked(Vector3(0,0,-550),Vector3(0,0,-580),2.3).is_empty())
	roof.queue_free()
	await _frames(2)
	# Add a roof to block the entire passage, with real collision but no flag.
	_box(c,Vector3(0,3.5,-565),Vector3(12,1,20))
	c._clear_cache.clear()
	await _frames(2)
	check("low headroom rejects grounded route",not c.link_blocked(Vector3(0,0,-550),Vector3(0,0,-580),2.3).is_empty())
	var corridor := Corridor.new(c,Line.new(c))
	var plan := corridor.plan(c.nearest_s(Vector3(0,0,-510)),0.0,0.0,100.0,0.0)
	check("fully blocked route is incomplete",not plan.complete,str(plan.offsets))
	var driver := preload("res://scripts/race/predictive_driver.gd").new(c)
	driver.configure()
	plan["speeds"]=driver._envelope(plan,player)
	check("blocked route ends in a zero speed envelope",plan.speeds[-1]==0.0)
	# Single slope with a semantic terrain collision layer.
	_box(c,Vector3(0,6,-700),Vector3(30,2,40),true,deg_to_rad(10.0))
	c._ground_cache.clear()
	c._clear_cache.clear()
	await _frames(2)
	var hit := c.surface_sample(Vector3(0,0,-700))
	check("surface height and normal come from authored sloping collision",not hit.is_empty() and hit.position.y>6.0 and absf(hit.normal.z)>0.1)
	check("continuous grade accepted",c.link_blocked(Vector3(0,7,-705),Vector3(0,7,-695),2.3).is_empty())
	check("large discontinuity rejected",not c.link_blocked(Vector3(0,0,-675),Vector3(0,7,-700),2.3).is_empty())
	print("[freeform clearance] ",fails," failures")
	get_tree().quit(1 if fails else 0)
