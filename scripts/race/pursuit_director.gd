extends RefCounted
## Authored intervals, not countdowns. Seeking into a test section and rewinding after
## a reset both derive the active encounter from the current road station.
var active := -1
var elapsed := 0.0
var pressure := 0.0
var actor: Node3D

func tick(race: Race, dt: float) -> void:
	var m := race.player
	var index := -1
	var course := race.course as AuthoredCourse
	if race.state == "run" and m.is_alive() and not m.race_recovering:
		for i in course.data.pursuits.size():
			var span := course.data.pursuits[i]
			if m.progress_s >= span.x and m.progress_s < span.y:
				index = i
				break
	if index != active:
		if active >= 0:
			actor.hide()
			m.rig.pursuit_pull = 0.0
			_note(race,"pursuit_end")
		active = index
		elapsed = 0.0
		pressure = 0.0
		if active >= 0:
			if actor == null:
				actor = _build()
				race.add_child(actor)
			actor.show()
			_note(race,"pursuit_start")
			Game.style_event.emit("RUN",0.0)
			m.rig.add_shake(0.24)
	if race.pack != null:
		for rival in race.pack.rivals:
			# Encourage a chase only once the rival reaches the same authored straight.
			rival.pursuit_catchup = active >= 0 and rival.progress_s >= course.data.pursuits[active].x and m.progress_s - rival.progress_s > 80.0
	if active < 0: return
	elapsed += dt
	# The pursuit is a staging experiment. A slow machine gets crowded, never shot or locked on.
	var fwd := course.forward(m.progress_s).normalized()
	var pace := maxf(0.0,m.velocity.dot(fwd)) / maxf(1.0,m.tuning.top_speed)
	pressure = move_toward(pressure,1.0-smoothstep(0.85,1.35,pace),dt*0.55)
	var reveal := smoothstep(0.0,1.1,elapsed)
	var framing := reveal * maxf(1.0-smoothstep(2.2,4.6,elapsed),0.56*pressure)
	m.rig.pursuit_pull = framing * Game.camera_settings.number("motion_amount")
	var right := fwd.cross(Vector3.UP).normalized()
	var gap := lerpf(19.0,7.0,pressure) + (1.0-reveal)*12.0
	actor.global_transform = Transform3D(Basis.looking_at(fwd,Vector3.UP),
		m.global_position - fwd*gap - right*10.0 + Vector3.UP*(1.8+0.45*sin(elapsed*3.0)))
	if elapsed <= dt: actor.reset_physics_interpolation()

func _note(race: Race, kind: String) -> void:
	if race.telemetry.started() and not race.telemetry.truncated:
		race.telemetry.events.append({"type":kind,"time_s":race.run_t,"station_m":race.player.progress_s,"cue":active,"racer":"P1"})

## Original sealed heavy silhouette. No collision, racer group, pilot or targeting component.
func _build() -> Node3D:
	var body := Node3D.new()
	body.name = "Interloper"
	var armor := KitMesh.new()
	var joints := KitMesh.new()
	var hot := KitMesh.new()
	joints.cbox(Vector3(0,6,0),Vector3(3.5,4,2.8),0.6)
	armor.cbox(Vector3(0,8,-1),Vector3(5,3.8,4),0.8,Basis(Vector3.RIGHT,-0.32))
	armor.cbox(Vector3(0,10,-2),Vector3(2.5,2.1,2.8),0.55)
	hot.box(Vector3(0,10,-3.42),Vector3(1.7,0.28,0.1))
	for sign_x: float in [-1.0,1.0]:
		var side := Vector3.RIGHT*sign_x
		armor.cbox(side*3.7+Vector3.UP*8.8,Vector3(3.2,3.1,4.5),0.7,Basis(Vector3.FORWARD,sign_x*0.25))
		joints.beam(side*3.6+Vector3.UP*8,side*4.5+Vector3.UP*5,1.6)
		armor.cbox(side*4.5+Vector3(0,4.9,-1),Vector3(2.1,2.5,4),0.55)
		armor.beam(side*1.1+Vector3.UP*5,side*1.7+Vector3(0,3.1,-1.1),1.9)
		joints.beam(side*1.7+Vector3(0,3.1,-1.1),side*1.7+Vector3(0,0,2.4),1.35)
		armor.cbox(side*1.7+Vector3(0,1.3,1),Vector3(2,2.2,4.4),0.45,Basis(Vector3.RIGHT,0.7))
		armor.cbox(side*1.7+Vector3(0,8,2.1),Vector3(2.4,5.3,3),0.6)
		hot.tube(side*1.7+Vector3(0,8,3.5),side*1.7+Vector3(0,8,4.1),0.85)
		hot.box(side*3.7+Vector3(0,9,2.27),Vector3(2.1,0.18,0.1))
	for kit in [armor,joints,hot]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = kit.commit()
		mesh.material_override = Game.glow_mat(Color("ff431e"),4.0) if kit == hot else Game.standard_mat(Color("343244") if kit == armor else Color("100e19"))
		body.add_child(mesh)
	return body
