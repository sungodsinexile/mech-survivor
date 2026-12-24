class_name RigPreview
extends Node3D
## A stand-in for the player's machine while the race is paused, so springs can be tuned while
## they move. It drives a RacerModel with made-up inputs. Nothing here touches the race.

const MODES := ["Paused race (no movement)", "Everything in turn", "Flick right and left", "Light boost", "Side thrust", "Brake and release", "Hop and land"]
const VIEWS := ["Chase camera", "Close behind", "Side", "Front"]
const PUPPET := preload("res://scripts/lab/rig_lab_mech.gd")
const SPEED := 75.0
## Seconds each test lasts before it repeats.
const LENGTHS := {"flick": 3.0, "boost": 2.6, "shunt": 2.4, "brake": 2.4, "hop": 2.4}
const ORDER: Array[String] = ["flick", "boost", "shunt", "brake", "hop"]

var player: Node3D
var model: RacerModel
var puppet: Node3D
var frame := ""
var mode := 0
var view := 0
var hold := ""            ## a pose to hold still in, instead of a test
var _t := 0.0
var _forward := 0.0       # speed fed to the rig, so it feels the push
var _side := 0.0
var _cam: Camera3D


func _ready() -> void:
	process_physics_priority = -1          # set the inputs before the model reads them


func active() -> bool:
	return model != null


func start(id: String) -> void:
	if player == null or player.get("model") == null:
		return
	if mode == 0 and hold == "":
		stop()
		return
	if model != null and frame == id:
		return
	stop()
	frame = id
	puppet = PUPPET.new()
	add_child(puppet)
	model = RacerModel.new()
	model.mech = puppet
	model.still = true
	model.setup(id)
	# Under the player so StyleDirector lights and outlines it like the player's own machine.
	player.add_child(model)
	model.top_level = true
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.model.visible = false
	_place(0.0)
	_t = 0.0
	_forward = SPEED
	_side = 0.0
	_apply_view()


func stop() -> void:
	if is_instance_valid(model):
		model.queue_free()
	if is_instance_valid(puppet):
		puppet.queue_free()
	model = null
	puppet = null
	if is_instance_valid(player) and is_instance_valid(player.get("model")):
		player.model.visible = true
	_apply_view()


func set_mode(index: int) -> void:
	mode = index
	_t = 0.0


func set_view(index: int) -> void:
	view = index
	_apply_view()


func _exit_tree() -> void:
	stop()


func _place(height: float) -> void:
	var at: Transform3D = player.model.global_transform
	model.global_transform = Transform3D(at.basis, at.origin + at.basis.y * height)


func _physics_process(dt: float) -> void:
	if model == null or not visible:
		return
	_t += dt
	var state := "skate"
	var steer := 0.0
	var thrust := 0.0
	var push := Vector2.ZERO          # sideways and forward acceleration, m/s2
	var height := 0.0
	var fall := 0.0
	if hold != "":
		state = hold
		height = 1.6 if hold in ["air", "jet"] else 0.0
	else:
		var test := ""
		var t := _t
		if mode == 1:
			var total := 0.0
			for k in ORDER:
				total += float(LENGTHS[k])
			t = fmod(_t, total)
			for k in ORDER:
				test = k
				if t < float(LENGTHS[k]):
					break
				t -= float(LENGTHS[k])
		else:
			test = ORDER[mode - 2]
			t = fmod(_t, LENGTHS[test])
		match test:
			"flick":
				if t < 0.8: steer = 1.0
				elif t < 1.6: steer = -1.0
				push.x = steer * 38.0
			"boost":
				if t < 1.4:
					state = "boost"
					push.y = 40.0 + 90.0 * maxf(0.0, 1.0 - t / 0.18)
			"shunt":
				var way := 1.0 if t < 1.2 else -1.0
				if fmod(t, 1.2) < 0.18:
					thrust = way
					push.x = way * 100.0
			"brake":
				if t < 1.1:
					state = "brake"
					push.y = -50.0
			"hop":
				# Up at 9 m/s under 30 m/s2, so it lands at 0.6 s.
				if t < 0.6:
					state = "air"
					height = 9.0 * t - 15.0 * t * t
					fall = 9.0 - 30.0 * t
	_forward += push.y * dt
	_side += push.x * dt
	# Ease back to cruising between tests. Slow enough that the rig does not feel it.
	if push == Vector2.ZERO:
		_forward = move_toward(_forward, SPEED, 6.0 * dt)
		_side = move_toward(_side, 0.0, 3.0 * dt)
	_forward = clampf(_forward, 15.0, 160.0)
	_place(maxf(height, 0.0))
	var b := model.global_basis.orthonormalized()
	puppet.call("set_state", "coast" if state == "spin" else state)
	puppet.set("spin_t", 1.0 if state == "spin" else 0.0)
	puppet.set("steer_in", steer)
	puppet.set("side_direction", b.x * thrust)
	puppet.set("velocity", -b.z * _forward + b.x * _side + b.y * fall)


# ------------------------------------------------------------------ looking at it
func _apply_view() -> void:
	if model == null or view == 0:
		if is_instance_valid(_cam):
			_cam.queue_free()
			_cam = null
			var chase: Variant = player.get("rig") if is_instance_valid(player) else null
			if chase != null and is_instance_valid(chase):
				chase.cam.current = true
		return
	if not is_instance_valid(_cam):
		_cam = Camera3D.new()
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_cam.top_level = true
		_cam.fov = 40.0
		_cam.near = 0.3
		_cam.far = 6000.0
		add_child(_cam)
	_cam.current = true
	var at: Transform3D = player.model.global_transform
	var from: Vector3 = [Vector3.ZERO, Vector3(0, 4.6, 12.5), Vector3(13.5, 3.2, 0.5), Vector3(0, 3.4, -13.0)][view]
	_cam.global_position = at * from
	_cam.look_at(at * Vector3(0, 2.4, 0), at.basis.y)
	_cam.h_offset = -2.4                   # keeps the machine clear of the menu on the left
