extends RefCounted
## Presentation only. The warning rider is a visual double, never an extra entrant.
const Lighting = preload("res://cinematics/lighting.gd")
var lighting: Lighting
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
# The boss's part in it
var rig: Node3D
var weapons: Node3D
var enemy: Node3D
var enemy_shown := false
var orbit_cam: Camera3D
var skid_from: Vector3
var acting := ""
var event := ""
var card: Label
var thrown: Array[Dictionary] = []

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
	skid_from = anchor
	if stage.skid > 0.0 and m.velocity.slide(Vector3.UP).length() > 5.0: forward = m.velocity.slide(Vector3.UP).normalized()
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
	if stage.skid > 0.0: anchor = _skid_end(race,anchor,forward,stage.skid)
	if moment.silence_music: Sfx.hold_playlist(race, true)
	timeline.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	timeline.autoplay = ""
	race.add_child(stage)
	stage.global_transform = Transform3D(Basis.looking_at(forward),anchor)
	var data := (race.course as AuthoredCourse).data
	for pivot in stage.anchors:
		var target: String = stage.anchors[pivot]
		var node := stage.get_node_or_null(pivot) as Node3D
		if node != null and target == "@wall":
			node.global_transform = _by_wall(race)
			continue
		var station: float = data.finish_s if target == "@finish" else data.moment_stations.get(target,-1.0)
		if node == null or station < 0:
			push_warning("Missing cinematic anchor %s at %s" % [pivot,target])
			continue
		node.global_transform = Transform3D(Basis.looking_at(race.course.forward(station)),race.course.center(station))
	enemy = stage.find_child("Enemy",true,false)
	enemy_shown = false
	acting = ""
	event = ""
	thrown.clear()
	orbit_cam = stage.get_node_or_null("Orbit") as Camera3D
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
	card = _label(moment.boss_name.to_upper() if chase else "",0.84,0.095)
	card.hide()
	if rig and "model" in rig: rig.model.shade = 0.0
	lighting = null
	if moment.animate_lighting:
		lighting = Lighting.new()
		lighting.capture(race.course)
	timeline.play("play")
	timeline.advance(0)
	if lighting: lighting.sample(stage,timeline.get_animation("play"),0.0)
	return true

func advance(race: Race, actor: Node3D, dt: float) -> void:
	clock += dt
	if stage.skid > 0.0: _slide(race)
	if skip or clock >= timeline.get_animation("play").length:
		_release(race)
		return
	timeline.advance(dt)
	if lighting: lighting.sample(stage,timeline.get_animation("play"),timeline.current_animation_position)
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
	card.visible = stage.title
	if pursuit and actor and enemy and enemy.get_parent() != stage:
		# Placed in the scene, and given a part to play.
		actor.global_transform = enemy.global_transform.orthonormalized()
		if not enemy_shown: actor.reset_physics_interpolation()
		_perform(race,actor,dt)
		enemy_shown = true
	elif pursuit and actor and enemy:
		if rig: rig.act("waking" if clock > 0.95 else "parked",clock <= dt)
		var pos: Vector3 = enemy.global_position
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

	if orbit_cam and shot == "Orbit": _orbit(race)

## Height of whatever is solid just above or below a point. INF if nothing is.
func _ground(race: Race, at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at+Vector3.UP*6.0,at-Vector3.UP*8.0)
	ray.exclude = [race.player.get_rid()]
	var hit := race.get_world_3d().direct_space_state.intersect_ray(ray)
	return INF if hit.is_empty() else hit.position.y

## Flat ground straight ahead, stopping short of anything solid.
func _skid_end(race: Race, from: Vector3, along: Vector3, reach: float) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(from+Vector3.UP*2.0,from+Vector3.UP*2.0+along*(reach+6.0))
	ray.exclude = [race.player.get_rid()]
	var wall := race.get_world_3d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty(): reach = maxf(0.0,from.distance_to(wall.position)-8.0)
	var stand := from.y-_ground(race,from)
	while reach > 1.0 and is_finite(stand):
		var to := from+along*reach
		var road := _ground(race,to)
		if is_finite(road): return Vector3(to.x,road+stand,to.z)
		reach -= 6.0
	return from

## The racer skids from where it landed to the root of the scene.
func _slide(race: Race) -> void:
	var m := race.player
	var t := clampf(clock/stage.skid_seconds,0.0,1.0)
	var to := skid_from.lerp(anchor,1.0-pow(1.0-t,2.2))
	m.model.global_position += to-m.global_position
	m.global_position = to
	m.velocity = forward*(skid_from.distance_to(anchor)*2.2*pow(1.0-t,1.2)/stage.skid_seconds) if t < 1.0 else Vector3.ZERO
	m.heading = forward

## Beside the nearest tall wall. The player has just passed it, and it faces them.
func _by_wall(race: Race) -> Transform3D:
	var space := race.get_world_3d().direct_space_state
	var best := INF
	var out := Vector3.ZERO
	for i in 24:
		var d := forward.rotated(Vector3.UP,TAU*i/24.0)
		var hits := []
		for up: float in [12.0,40.0]:
			var ray := PhysicsRayQueryParameters3D.create(anchor+Vector3.UP*up,anchor+Vector3.UP*up+d*260.0)
			ray.exclude = [race.player.get_rid()]
			hits.append(space.intersect_ray(ray))
		if hits[0].is_empty() or hits[1].is_empty() or hits[0].position.distance_to(hits[1].position) > 45.0: continue
		var face: Vector3 = (hits[0].normal as Vector3).slide(Vector3.UP).normalized()
		if face.dot(d) > 0.0: face = -face
		var away: float = (hits[0].position-anchor).dot(-face)
		if away < best and away > 30.0:
			best = away
			out = face
	var at := anchor-forward*70.0+right*45.0
	if best < INF:
		# Square to the wall from the player, then back the way they came.
		var along := Vector3.UP.cross(out)
		if along.dot(forward) > 0.0: along = -along
		at = anchor-out*(best-26.0)
		for back: float in [60.0,45.0,30.0,15.0,0.0]:
			var flat := true
			for side: float in [-20.0,0.0,20.0]:
				if absf(_ground(race,at+along*(back+side))-anchor.y+1.0) > 4.0: flat = false
			if flat:
				at += along*back
				break
	var road := _ground(race,at)
	if is_finite(road): at.y = road
	return Transform3D(Basis.looking_at((anchor-at).slide(Vector3.UP).normalized()),at)

func _perform(race: Race, actor: Node3D, dt: float) -> void:
	if rig and stage.boss_pose != acting:
		rig.act(stage.boss_pose,acting == "")
		if stage.boss_pose == "waking": Sfx.play("interloper_arrival")
		if stage.boss_pose == "rearing": Sfx.play("interloper_charge")
		acting = stage.boss_pose
	if rig and not is_equal_approx(rig.model.shade,stage.boss_shade): rig.model.shade = stage.boss_shade
	var fx := MachineFx.of(race)
	if stage.boss_event != event:
		event = stage.boss_event
		if event == "missiles" and weapons:
			var tubes: Array[Vector3] = []
			var marks: Array[Vector3] = []
			for i in 5:
				var turn := TAU*(i+0.35)/5.0
				tubes.append(rig.model.part("crate_L" if i%2 else "crate_R").global_position+Vector3.UP*3.0)
				marks.append(anchor+Vector3(cos(turn),0,sin(turn))*(17.0+4.0*(i%3))-Vector3.UP)
			weapons.show_volley(tubes,marks)
		if event == "slam":
			Sfx.play("interloper_counter")
			for side: String in ["L","R"]:
				var tip: Vector3 = rig.model.part("blade_"+side).global_position
				tip.y = actor.global_position.y+0.3
				fx.land(tip,Vector3.UP,-actor.global_basis.z*20.0,1.8,"concrete")
				fx.sparks(tip,-actor.global_basis.z,24,48,1.6,tip.y)
			var props := stage.find_child("Props",true,false)
			if props:
				for p: Node3D in props.get_children():
					var out := (p.global_position-actor.global_position).slide(Vector3.UP).normalized()
					thrown.append({"node":p,"v":out*randf_range(22,44)+Vector3.UP*randf_range(9,20),"spin":Vector3(randf_range(-9,9),randf_range(-5,5),randf_range(-9,9)),"floor":p.global_position.y})
	for bit in thrown:
		var n: Node3D = bit.node
		bit.v += Vector3.DOWN*38.0*dt
		n.global_position += bit.v*dt
		n.rotation += bit.spin*dt
		if n.global_position.y < bit.floor and bit.v.y < 0.0:
			n.global_position.y = bit.floor
			bit.v = Vector3(bit.v.x*0.55,-bit.v.y*0.3,bit.v.z*0.55)
			bit.spin *= 0.5
	if weapons:
		if stage.gunfire:
			var eye: Vector3 = anchor+Vector3.UP*26.0
			var jitter := right*sin(clock*23.0)*9.0+Vector3.UP*sin(clock*37.0)*6.0
			var mouth: Vector3 = rig.muzzle.global_position
			weapons.show_fire(race,mouth,mouth+(eye+jitter-mouth)*1.6,dt)
		elif weapons.gun.playing or weapons.trace.visible:
			weapons.gun.stop()
			weapons.trace.hide()
		weapons.show_tick(race,dt)

## Swings round the player between the live chase camera and a view over their shoulder.
func _orbit(race: Race) -> void:
	var m := race.player
	if clock > timeline.get_animation("play").length*0.5: m.rig.pursuit_pull = Game.camera_settings.number("motion_amount")
	var chase := m.rig.cam.global_transform
	var middle := m.global_position
	var face: Vector3 = enemy.global_position if enemy else anchor-forward*50.0
	var d := (face-middle).slide(Vector3.UP).normalized()
	var over := middle-d*17.0+d.cross(Vector3.UP)*-5.5+Vector3.UP*4.6
	var seen := Basis.looking_at(face+Vector3.UP*11.0-over)
	var t: float = smoothstep(0.0,1.0,stage.orbit)
	var a := chase.origin-middle
	var b := over-middle
	var turn := lerp_angle(atan2(a.x,a.z),atan2(b.x,b.z),t)
	var wide := lerpf(Vector2(a.x,a.z).length(),Vector2(b.x,b.z).length(),t)
	var at := middle+Vector3(sin(turn)*wide,lerpf(a.y,b.y,t),cos(turn)*wide)
	orbit_cam.global_transform = Transform3D(Basis(chase.basis.get_rotation_quaternion().slerp(seen.get_rotation_quaternion(),t)),at)
	orbit_cam.fov = lerpf(m.rig.cam.fov,26.0,t)
	orbit_cam.reset_physics_interpolation()

func _release(race: Race) -> void:
	playing = false
	# Skipping early must not leave the racer halfway through the skid.
	if stage.skid > 0.0:
		race.player.model.global_position += anchor-race.player.global_position
		race.player.global_position = anchor
		race.player.velocity = Vector3.ZERO
	card.hide()
	if rig and "model" in rig: rig.model.shade = 0.0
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
	if lighting:
		var clip := timeline.get_animation("play")
		lighting.sample(stage,clip,clip.length)
		lighting = null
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
	card = null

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
