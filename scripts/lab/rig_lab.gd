extends Node3D
## Rig bench. Open scenes/rig_lab.tscn and press F6 (run this scene).
##   1-7 stance   J shove  K kick  L spin (hold Shift for the left side)
##   Arrows: up/down tilts the road, left/right steers   B kerb   H drop and land
##   Mouse drag: orbit   Wheel: zoom   Tab: slow motion
## F swaps Light and Heavy
## Edit the numbers in RigFrames or RigMoves, press F6 again.

const NAMES := ["coast", "skate", "boost", "brake", "drift", "air", "jet"]
var mech := preload("res://scripts/lab/rig_lab_mech.gd").new()
var rig: RacerModel
var frame := "light"
var road := StaticBody3D.new()
var kerb: Node3D
var rivals := {}
var pivot := Node3D.new()
var cam := Camera3D.new()
var label := Label.new()
var state := "coast"
var fall_v := 0.0


func _ready() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.86, 0.76, 0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.7, 0.85)
	e.ambient_light_energy = 0.75
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.3
	add_child(sun)
	add_child(road)
	_block(road, Vector3(16, 1, 24), Vector3(0, -0.5, 0), Color(0.62, 0.52, 0.5))
	for i in 13:
		_block(road, Vector3(16, 0.004, 0.06), Vector3(0, 0.002, -12 + i * 2), Color(0.45, 0.35, 0.38), false)
	kerb = _block(road, Vector3(1.4, 0.5, 5), Vector3(1.0, -0.6, 0), Color(0.9, 0.35, 0.35))
	add_child(mech)
	wear(frame)
	for s: String in ["L", "R"]:
		var d := Node3D.new()
		d.position = Vector3(3.0 if s == "R" else -3.0, 0, -0.3)
		add_child(d)
		rivals[s] = d
		var post := _mesh(d, Vector3(0.7, 3.6, 0.7), Vector3(0, 1.8, 0), Color(0.55, 0.42, 0.62))
		post.transparency = 0.35
	add_child(pivot)
	pivot.position.y = 2.3
	pivot.rotation = Vector3(-0.15, 0.75, 0)
	pivot.add_child(cam)
	cam.position.z = 10.5
	cam.fov = 42
	label.position = Vector2(16, 12)
	label.add_theme_color_override("font_color", Color(0.2, 0.1, 0.2))
	add_child(label)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test="):
			var t: Node = load(arg.substr(7)).new()
			t.set("lab", self)
			add_child(t)


func _mesh(parent: Node, size: Vector3, at: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.material_override = Game.standard_mat(c)
	parent.add_child(mi)
	return mi


func _block(parent: Node, size: Vector3, at: Vector3, c: Color, solid := true) -> Node3D:
	var n := _mesh(parent, size, at, c)
	if solid:
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = size
		cs.shape = b
		cs.position = at
		parent.add_child(cs)
		n.set_meta("shape", cs)
	return n


func wear(id: String) -> void:
	frame = id
	if rig != null:
		rig.queue_free()
	rig = RacerModel.new()
	rig.mech = mech
	rig.setup(id)
	mech.add_child(rig)


func set_kerb(on: bool) -> void:
	kerb.position.y = -0.0 if on else -0.6
	(kerb.get_meta("shape") as Node3D).position = kerb.position


func set_state(n: String) -> void:
	state = n
	mech.set_state(n)
	if n not in ["air", "jet"]:
		mech.position.y = 0.0


func drop() -> void:
	set_state("air")
	mech.position.y = 5.0
	fall_v = 0.001


func _physics_process(dt: float) -> void:
	if fall_v > 0.0:
		fall_v += 30.0 * dt
		mech.velocity = Vector3(0, -fall_v, 0)
		mech.position.y -= fall_v * dt
		if mech.position.y <= 0.0:
			fall_v = 0.0
			mech.velocity = Vector3.ZERO
			set_state("coast")
	label.text = "%s    %s    move: %s    [F] frame  [1-7] stance  [J K L] shove kick spin  [Shift] left  [arrows] tilt/steer  [B] kerb  [H] drop  [Tab] slow" % [frame.to_upper(), state, rig.moves.current]


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pivot.rotation.y -= ev.relative.x * 0.008
		pivot.rotation.x = clampf(pivot.rotation.x - ev.relative.y * 0.006, -1.2, 0.3)
	if ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP: cam.position.z = maxf(4.0, cam.position.z - 0.6)
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN: cam.position.z = minf(20.0, cam.position.z + 0.6)
	var k := ev as InputEventKey
	if k == null or not k.pressed:
		return
	var s := "L" if k.shift_pressed else "R"
	match k.keycode:
		KEY_J: rig.do_move("shove", rivals[s], s)
		KEY_K: rig.do_move("kick", rivals[s], s)
		KEY_L: rig.do_move("spin", null, s)
		KEY_F: wear("heavy" if frame == "light" else "light")
		KEY_B: set_kerb(kerb.position.y < -0.3)
		KEY_H: drop()
		KEY_TAB: Engine.time_scale = 0.25 if Engine.time_scale > 0.5 else 1.0
		KEY_UP: road.rotation.z = minf(road.rotation.z + 0.05, 0.35)
		KEY_DOWN: road.rotation.z = maxf(road.rotation.z - 0.05, -0.35)
		KEY_LEFT: mech.steer_in = maxf(mech.steer_in - 0.5, -1.0)
		KEY_RIGHT: mech.steer_in = minf(mech.steer_in + 0.5, 1.0)
	var i := k.keycode - KEY_1
	if i >= 0 and i < NAMES.size():
		set_state(NAMES[i])
