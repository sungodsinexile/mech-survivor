extends Node3D
## Interloper bench. Open scenes/interloper_lab.tscn and press F6 (run this scene).
##   1-9 pose   Space: play them in order   R: the road moves or stops
##   Mouse drag: orbit   Wheel: zoom   Tab: slow motion   C: chase camera height
## The Light machine stands beside it for size. Poses are numbers in InterloperModel.POSES.

var boss := InterloperModel.new()
var pivot := Node3D.new()
var cam := Camera3D.new()
var label := Label.new()
var marks: Array[Node3D] = []
var rolling := true
var tour := false
var wait := 0.0


func _ready() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.9, 0.52, 0.34)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.6, 0.9)
	e.ambient_light_energy = 0.75
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 145, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220
	sun.light_energy = 1.4
	sun.light_color = Color(1, 0.86, 0.68)
	add_child(sun)
	_block(Vector3(90, 1, 500), Vector3(0, -0.5, 0), Color("57506f"))
	for i in 16:
		for x in [-24.0, 24.0]:
			marks.append(_block(Vector3(0.8, 0.04, 14), Vector3(x, 0.02, -240 + i * 30), Color("8d86a4")))
	add_child(boss)
	boss.snap("parked")
	var racer := RacerModel.new()
	racer.setup("light")
	racer.position = Vector3(27, 0, -6)
	add_child(racer)
	add_child(pivot)
	pivot.position.y = 9.0
	pivot.rotation = Vector3(-0.08, 2.6, 0)
	pivot.add_child(cam)
	cam.position.z = 62.0
	cam.fov = 38
	cam.far = 900
	label.position = Vector2(16, 12)
	label.add_theme_color_override("font_color", Color(0.12, 0.08, 0.16))
	add_child(label)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			var t: Node = load(arg.substr(7)).new()
			t.set("lab", self)
			add_child(t)


func _block(size: Vector3, at: Vector3, c: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.material_override = Game.standard_mat(c)
	add_child(mi)
	return mi


func _process(dt: float) -> void:
	var still := boss.pose in ["parked", "waking", "beaten"]
	if rolling and not still:
		for m in marks:
			m.position.z = wrapf(m.position.z + 125.0 * dt, -240.0, 240.0)
	if boss.pose == "crashed": boss.accident = true
	elif boss.pose == "parked": boss.accident = false
	if tour:
		wait -= dt
		if wait <= 0.0:
			var all := boss.POSES.keys()
			boss.go(all[(all.find(boss.pose) + 1) % all.size()])
			wait = float(boss.goal(boss.pose)["time"]) + 1.2
	label.text = "%s     [1-9] pose  [Space] play all  [R] road  [drag] orbit  [wheel] zoom  [C] chase view  [Tab] slow" % boss.pose.to_upper()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pivot.rotation.y -= ev.relative.x * 0.008
		pivot.rotation.x = clampf(pivot.rotation.x - ev.relative.y * 0.006, -1.2, 0.12)
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP: cam.position.z = maxf(20.0, cam.position.z - 3.0)
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: cam.position.z = minf(140.0, cam.position.z + 3.0)
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode >= KEY_1 and k.keycode <= KEY_9:
		tour = false
		boss.go(boss.POSES.keys()[k.keycode - KEY_1])
	match k.keycode:
		KEY_SPACE: tour = not tour
		KEY_R: rolling = not rolling
		KEY_C: pivot.rotation = Vector3(-0.1, 0.25, 0)
		KEY_TAB: Engine.time_scale = 0.25 if Engine.time_scale > 0.5 else 1.0
