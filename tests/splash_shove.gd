extends Race
## Open splash_shove.tscn and press F6. No changes to the campaign or tuning.
const STEP := 1.0/60.0
var basis_at: Transform3D
var light: RacerMech
var camera: Camera3D
var fx: MachineFx

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		get_window().content_scale_size = Vector2i(2560,1440)
	Game.frame_id = "heavy"
	Game.course_id = TrackCatalog.id_for("res://courses/Shipyard (1st level).tscn")
	Game.race_mode = "pack"
	Game.racer_count = 2
	Game.set_rival_frame_preset("light")
	Game.race_startup_applied = true
	super._ready()
	for i in 8: await get_tree().physics_frame
	if pack==null or pack.rivals.size()!=1 or player.model.frame_id!="heavy":
		push_error("Shipyard needs a valid two-racer grid.")
		get_tree().quit(1)
		return
	light = pack.rivals[0]
	set_physics_process(false)
	set_process(false)
	hud.hide()
	for n in find_children("*","CanvasLayer",true,false): n.hide()
	Game.contact_mode = "reflexive"
	fx = MachineFx.of(self)
	fx._rng.seed = 219
	fx.set_process(false)
	camera = Camera3D.new()
	add_child(camera)
	camera.current = true
	camera.far = 4500
	var station := course.start_s+1800.0
	basis_at = course.respawn_xform(station)
	basis_at.origin = course.center(station)
	for m in [player,light]:
		var xf := basis_at
		xf.origin += basis_at.basis * (Vector3(1.7,0.6,0) if m==player else Vector3(-1.7,0.6,0.45))
		m.place_at(xf,95)
		m.locked = false
		m.grounded = true
		m.floor_n = basis_at.basis.y
		m.throttle_in = 1.0
		m.boosting = true
		m.set_physics_process(true)
		m.model.set_physics_process(false)
		m.steer_in = -0.45 if m==player else 0.65
		m.heading = (-basis_at.basis.z).rotated(Vector3.UP,0.40 if m==player else -0.75)
	for tick in 40:
		fx._process(STEP)
		for m in [player,light]:
			m._orient_model(STEP)
			m.model._physics_process(STEP)
	if not player._try_reflex_shove():
		push_error("Shove failed")
		get_tree().quit(1)
		return
	light.drifting = true
	light.steer_in = 1.0
	light.slip = -0.65
	for tick in 12:
		fx._process(STEP)
		for m in [player,light]:
			m._orient_model(STEP)
			m.model._physics_process(STEP)
	for m in [player,light]:
		m.set_physics_process(false)
		m.model.reset_physics_interpolation()
	var claw: Vector3 = player.model._part["claw_L"].global_position
	var point := claw-basis_at.basis.z*0.38
	var up := basis_at.basis.y
	var normal := -basis_at.basis.x
	fx.hit(point,normal,1.0,Color(1,0.52,0.16),basis_at.origin.y)
	fx.sparks(point,normal+up*0.6,74,42,1.1,basis_at.origin.y,0.031)
	fx.sparks(point,-normal-up*0.4,46,38,0.95,basis_at.origin.y,0.022)
	for m in [player,light]:
		for side in ["L","R"]:
			var foot: Vector3 = m.model._part["skate_"+side].global_position
			fx.sparks(foot-up*0.22,basis_at.basis.z+up*0.15,23,65,0.22,basis_at.origin.y,0.020)
	fx._process(0.044)
	print("Shove ",player.reflex_hits,"   ",fx.born,"   claw ",basis_at.affine_inverse()*claw)
	if DisplayServer.get_name()=="headless":
		get_tree().quit()
		return
	var stamp := Time.get_datetime_string_from_system().replace(":","-")
	for angle in [[4.8,0.95,-6.95,43.0,-11.0,-0.25,2.08],[2.4,1.25,-7.75,42.0,-9.0,-0.4,2.25],[-3.1,1.9,-7.5,42.0,8.0,-0.5,2.25]]:
		camera.global_position = basis_at * Vector3(angle[0],angle[1],angle[2])
		camera.look_at(basis_at*Vector3(angle[5],angle[6],0),up)
		camera.rotate_object_local(Vector3.BACK,deg_to_rad(angle[4]))
		camera.fov = angle[3]
		camera.reset_physics_interpolation()
		for i in 3: await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("user://FRAMECROSS_shove_%s_%d.png"%[stamp,int(angle[4])])
		var err := get_viewport().get_texture().get_image().save_png(path)
		if err != OK:
			push_error(error_string(err))
			get_tree().quit(1)
			return
		print("Saved ",path)
	get_tree().quit()
