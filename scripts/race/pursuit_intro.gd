extends RefCounted
## Presentation only. The warning rider is a visual double, never an extra entrant.
var moment: RaceMoment
var stage: Node3D
var timeline: AnimationPlayer
var pursuit := false
var shot := ""
var launch_from: Transform3D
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

func begin(race: Race, resource: RaceMoment, chase := false) -> bool:
	clear_launch()
	if resource == null or resource.cinematic == null: return false
	var instance := resource.cinematic.instantiate()
	if not instance is Node3D or instance.get_script() != preload("res://cinematics/stage.gd"):
		instance.free()
		push_warning("Moment needs a cinematic stage root.")
		return false
	stage = instance
	timeline = stage.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if timeline == null or not timeline.has_animation("play") or not stage.get_node_or_null(stage.shot) is Camera3D:
		stage.free()
		push_warning("Moment needs a play animation and a valid initial camera.")
		return false
	moment = resource
	pursuit = chase
	playing = true
	skip = false
	shot = ""
	clock = 0.0
	var m := race.player
	anchor = m.global_position
	forward = race.course.forward(m.progress_s).slide(Vector3.UP).normalized()
	right = forward.cross(Vector3.UP)
	hud_visible = race.hud.visible
	race.hud.hide()
	if race.state == "run" and (chase or moment.emergency_brake):
		m.stop_for_reveal(forward)
		if race.pack != null:
			for other in race.pack.rivals:
				if other.grounded and not other.locked and not other.grinding() and other.global_position.distance_to(anchor)<100.0:
					other.stop_for_reveal(race.course.forward(other.progress_s))
					other.bot.reset_plan()
		Sfx.play("interloper_brake" if chase else "scrape")
	if moment.silence_music: Sfx.hold_playlist(race, true)
	timeline.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	timeline.autoplay = ""
	race.add_child(stage)
	stage.global_transform = Transform3D(Basis.looking_at(forward),anchor)
	var data := (race.course as AuthoredCourse).data
	for pivot in stage.anchors:
		var target: String = stage.anchors[pivot]
		var node := stage.get_node_or_null(pivot) as Node3D
		var station: float = data.finish_s if target == "@finish" else data.moment_stations.get(target,-1.0)
		if node == null or station < 0:
			push_warning("Missing cinematic anchor %s at %s" % [pivot,target])
			continue
		node.global_transform = Transform3D(Basis.looking_at(race.course.forward(station)),race.course.center(station))
	if stage.has_node("Speaker"):
		rider = WarningRider.new()
		rider.name = "WarningRider"
		rider.setup(stage.speaker_frame)
		race.add_child(rider)
		rider.hide()
	overlay = CanvasLayer.new()
	overlay.layer = 5
	race.add_child(overlay)
	caption = _label("",0.81,0.058)
	hint = _label("ENTER / START    SKIP",0.93,0.032)
	hint.visible = moment.skippable
	timeline.play("play")
	timeline.advance(0)
	return true

func advance(race: Race, actor: Node3D, dt: float) -> void:
	clock += dt
	if skip or clock >= timeline.get_animation("play").length:
		_release(race)
		return
	timeline.advance(dt)
	if shot != stage.shot:
		shot = stage.shot
		var next := stage.get_node_or_null(shot) as Camera3D
		if not next:
			push_warning("Missing shot: " + shot)
			_release(race)
			return
		camera = next
		camera.make_current()
		camera.reset_physics_interpolation()
		if pursuit and shot == "Horizon": Sfx.play("interloper_arrival")
	caption.text = stage.dialogue
	if stage.braking_sparks:
		MachineFx.of(race).sparks(anchor+Vector3.UP*0.2,forward,3,18.0,0.4,anchor.y)
	if pursuit and actor and stage.has_node("Enemy"):
		var pos: Vector3 = stage.get_node("Enemy").global_position
		if not pos.is_equal_approx(anchor):
			actor.global_transform = Transform3D(Basis.looking_at((anchor-pos).normalized()),pos)
			if clock <= dt: actor.reset_physics_interpolation()
	if rider:
		var speaker := stage.get_node("Speaker") as Node3D
		rider.global_transform = speaker.global_transform
		if speaker.visible and not rider.visible:
			rider.reset_physics_interpolation()
			Sfx.play("scrape")
		rider.visible = speaker.visible
		rider.slide_speed = stage.slide_speed
		if rider.visible and rider.slide_speed > 0.5:
			MachineFx.of(race).sparks(rider.global_position+Vector3.UP*0.15,right,5,12.0,0.6,anchor.y)

func _release(race: Race) -> void:
	playing = false
	launch_time = 0.0
	var m := race.player
	if pursuit:
		m.brake_in = 0.0
		m.rig.pursuit_pull = Game.camera_settings.number("motion_amount")
		m.rig.reset_lab_camera()
		Game.style_event.emit("RUN",0.0)
		Sfx.play("interloper_run")
		m.rig.add_shake(0.24)
	elif moment.emergency_brake:
		m.brake_in = 0.0
	if moment.silence_music: Sfx.hold_playlist(race,false)
	m.rig.cam.make_current()
	stage.queue_free()
	race.hud.visible = hud_visible
	hint.hide()
	caption.text = moment.release_caption
	caption.add_theme_color_override("font_color",Color("ff582d"))
	caption.add_theme_font_size_override("font_size",roundi(overlay.get_viewport().get_visible_rect().size.y*0.102))
	if rider:
		launch_from = rider.global_transform
		if skip: rider.hide()
	if not rider and caption.text.is_empty(): clear_launch()

func launch(dt: float) -> void:
	if not is_instance_valid(overlay): return
	launch_time += dt
	var t := launch_time
	if t >= 0.82:
		clear_launch()
		return
	caption.modulate.a = 1.0-smoothstep(0.52,0.82,t)
	if rider and rider.visible:
		rider.launching = true
		rider.global_transform = Transform3D(launch_from.basis.slerp(Basis.looking_at(forward),smoothstep(0,0.24,t)),
			launch_from.origin+forward*125.0*t*t+right*8.0*t+Vector3.UP*6.0*t*t)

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
