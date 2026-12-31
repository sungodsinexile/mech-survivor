extends RefCounted
## Presentation only. The warning rider is a visual double, never an extra entrant.
const BRAKE := 0.9
const APPROACH := 3.1
const RELEASE := 5.3
var playing := false
var skip := false
var clock := 0.0
var camera: Camera3D
var rider: WarningRider
var overlay: CanvasLayer
var caption: Label
var hint: Label
var anchor: Vector3
var forward: Vector3
var right: Vector3
var hud_visible := true
var launch_time := 0.0

func _label(text: String, height: float, size: float) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",load(RaceHud.FONT_PATH))
	var pixels := overlay.get_viewport().get_visible_rect().size.y
	label.add_theme_font_size_override("font_size",roundi(pixels*size))
	label.add_theme_color_override("font_color",RaceHud.PAPER)
	label.add_theme_color_override("font_outline_color",RaceHud.INK)
	label.add_theme_constant_override("outline_size",maxi(3,roundi(pixels*size*0.15)))
	overlay.add_child(label)
	label.anchor_right = 1.0
	label.anchor_top = height-0.06
	label.anchor_bottom = height+0.06
	return label

func begin(race: Race) -> void:
	playing = true
	skip = false
	clock = 0.0
	var m := race.player
	anchor = m.global_position
	forward = race.course.forward(m.progress_s).slide(Vector3.UP).normalized()
	right = forward.cross(Vector3.UP)
	hud_visible = race.hud.visible
	race.hud.hide()
	m.stop_for_reveal(forward)
	if race.pack != null:
		for other in race.pack.rivals:
			if other.grounded and not other.locked and not other.grinding() and other.global_position.distance_to(anchor)<100.0:
				other.stop_for_reveal(race.course.forward(other.progress_s))
				other.bot.reset_plan()
	camera = Camera3D.new()
	camera.name = "PursuitCamera"
	camera.far = 10000
	race.add_child(camera)
	camera.make_current()
	rider = WarningRider.new()
	rider.name = "WarningRider"
	rider.setup("medium")
	race.add_child(rider)
	rider.hide()
	overlay = CanvasLayer.new()
	overlay.layer = 5
	race.add_child(overlay)
	caption = _label("",0.81,0.058)
	hint = _label("ENTER / START    SKIP",0.93,0.032)
	Sfx.play("scrape")

func _shot(at: Vector3, aim: Vector3, lens: float, cut: bool) -> void:
	camera.global_position = at
	camera.look_at(aim)
	camera.fov = lens
	if cut: camera.reset_physics_interpolation()

func advance(race: Race, actor: Node3D, dt: float) -> void:
	var previous := clock
	clock += dt
	if skip or clock >= RELEASE:
		_release(race)
		return
	var approach := clampf((clock-BRAKE)/(APPROACH-BRAKE),0.0,1.0)
	var distance := lerpf(320.0,48.0,approach*approach)
	var enemy := anchor - forward*distance - right*distance*0.32 + Vector3.UP*(12.0+distance*0.26)
	actor.global_transform = Transform3D(Basis.looking_at((anchor-enemy).normalized()),enemy)
	if previous == 0.0: actor.reset_physics_interpolation()
	if clock < BRAKE:
		var braking := smoothstep(0.0,BRAKE,clock)
		_shot(anchor-forward*lerpf(13.0,7.0,braking)+right*4.0+Vector3.UP*2.2,anchor+Vector3.UP*2.0,64,previous==0.0)
		MachineFx.of(race).sparks(anchor+Vector3.UP*0.2,forward,3,18.0,0.4,anchor.y)
	elif clock < APPROACH:
		_shot(anchor+Vector3.UP*5,enemy+Vector3.UP*5.5,17.0+approach*9.0,previous<BRAKE)
		if previous < BRAKE: Sfx.play("boost_kick")
	else:
		var slide := 1.0-pow(1.0-clampf((clock-APPROACH)/0.85,0.0,1.0),3.0)
		var spot := anchor+forward*8.0+right*lerpf(15.0,2.8,slide)
		rider.show()
		rider.slide_speed = 44.0 * (1.0-slide)
		rider.global_transform = Transform3D(Basis.looking_at(forward).rotated(Vector3.UP,slide*1.95),spot)
		if previous < APPROACH:
			rider.reset_physics_interpolation()
			Sfx.play("scrape")
		if slide < 0.99: MachineFx.of(race).sparks(spot+Vector3.UP*0.15,right,5,12.0,0.6,anchor.y)
		_shot(anchor-forward*3.0+right*2.5+Vector3.UP*3.6,anchor+forward*6.0+right*1.5+Vector3.UP*2.4,51,previous<APPROACH)
		if clock > APPROACH+0.4: caption.text = "What the hell is that doing here?"

func _release(race: Race) -> void:
	playing = false
	launch_time = 0.0
	var m := race.player
	m.brake_in = 0.0
	m.rig.pursuit_pull = Game.camera_settings.number("motion_amount")
	m.rig.reset_lab_camera()
	m.rig.cam.make_current()
	camera.queue_free()
	race.hud.visible = hud_visible
	hint.hide()
	caption.text = "RUN!"
	caption.add_theme_color_override("font_color",Color("ff582d"))
	caption.add_theme_font_size_override("font_size",roundi(overlay.get_viewport().get_visible_rect().size.y*0.102))
	Game.style_event.emit("RUN",0.0)
	Sfx.play("go")
	m.rig.add_shake(0.24)
	if skip: rider.hide()

func launch(dt: float) -> void:
	if not is_instance_valid(overlay): return
	launch_time += dt
	var t := launch_time
	if t >= 0.82:
		clear_launch()
		return
	caption.modulate.a = 1.0-smoothstep(0.52,0.82,t)
	if rider.visible:
		rider.launching = true
		rider.global_transform = Transform3D(Basis.looking_at(forward).rotated(Vector3.UP,1.95*(1.0-smoothstep(0,0.24,t))),
			anchor+forward*(8.0+125.0*t*t)+right*(2.8+8.0*t)+Vector3.UP*6.0*t*t)

func clear_launch() -> void:
	if is_instance_valid(overlay): overlay.queue_free()
	if is_instance_valid(rider): rider.queue_free()
	overlay = null
	rider = null

class WarningRider extends RacerModel:
	var slide_speed := 0.0
	var launching := false

	func _read_mech() -> Dictionary:
		var st := super._read_mech()
		if launching:
			st.name = "boost"
			st.boost = true
			st.speed = 100.0
			st.throttle = 1.0
			st.v = -global_basis.z*100.0
		elif slide_speed > 0.1:
			st.name = "drift"
			st.steer = -1.0
			st.speed = slide_speed
			st.v = -global_basis.x*slide_speed
		return st
