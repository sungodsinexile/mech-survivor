extends Node3D
## The parent is the gameplay transform. Body lag never changes a committed lane.
const Sequence = preload("res://scripts/race/ram_sequence.gd")
var arms: Array[Node3D] = []
var legs: Array[Node3D] = []
var engines: Array[MeshInstance3D] = []
var lifts: Array[MeshInstance3D] = []
var jets: Array[MeshInstance3D] = []
var muzzle := Marker3D.new()
var plate: MeshInstance3D
var heat: StandardMaterial3D
var last_pace := 0.0
var last_side := 0.0
var bank := 0.0
var pitch := 0.0
var sink := 0.0
var rise := 0.0
var thrust := 0.0
var fx_time := 0.0

func _part(parent: Node3D, kit: KitMesh, mat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = kit.commit()
	piece.material_override = mat
	parent.add_child(piece)
	return piece

func _jet(at: Vector3, direction: Vector3, radius: float) -> MeshInstance3D:
	var plume := MeshInstance3D.new()
	plume.mesh = MachineFx.flame_mesh()
	plume.material_override = MachineFx.exhaust_material()
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.extra_cull_margin = 18
	plume.transform = Transform3D(Basis(Quaternion(Vector3.BACK,direction)),at)
	add_child(plume)
	plume.set_instance_shader_parameter("tint",Color("ff5729"))
	plume.set_instance_shader_parameter("fat",radius)
	plume.set_instance_shader_parameter("seed",float(get_child_count())*0.13)
	return plume

func _ready() -> void:
	var shell := Game.standard_mat(Color("343244"))
	var dark := Game.standard_mat(Color("100e19"))
	heat = Game.glow_mat(Color("ff431e"),4.0)
	var armor := KitMesh.new()
	var joints := KitMesh.new()
	var hot := KitMesh.new()
	joints.cbox(Vector3(0,6,0),Vector3(3.5,4,2.8),0.6)
	armor.cbox(Vector3(0,8,-1),Vector3(5,3.8,4),0.8,Basis(Vector3.RIGHT,-0.32))
	armor.cbox(Vector3(0,10,-2),Vector3(2.5,2.1,2.8),0.55)
	hot.box(Vector3(0,10,-3.42),Vector3(1.7,0.28,0.1))
	for sign_x: float in [-1.0,1.0]:
		var side := Vector3.RIGHT*sign_x
		var arm := Node3D.new()
		add_child(arm)
		arms.append(arm)
		arm.position = side*3.7+Vector3.UP*8.8
		var shoulder := KitMesh.new()
		shoulder.cbox(Vector3.ZERO,Vector3(3.2,3.1,4.5),0.7,Basis(Vector3.FORWARD,sign_x*0.25))
		var cover := _part(arm,shoulder,shell)
		if sign_x < 0: plate = cover
		var gun := KitMesh.new()
		gun.beam(Vector3.ZERO,side*0.8-Vector3.UP*3.8,1.6)
		gun.cbox(side*0.8-Vector3.UP*3.9,Vector3(2.1,2.5,4),0.55)
		if sign_x > 0:
			gun.tube(Vector3(0.8,-3.9,-1),Vector3(0.8,-3.9,-4),0.48)
			arm.add_child(muzzle)
			muzzle.position = Vector3(0.8,-3.9,-4.1)
		_part(arm,gun,dark)
		var leg := Node3D.new()
		leg.position = side*1.1+Vector3.UP*5
		add_child(leg)
		legs.append(leg)
		var shin := KitMesh.new()
		shin.beam(Vector3.ZERO,side*0.6+Vector3(0,-1.9,-1.1),1.9)
		shin.beam(side*0.6+Vector3(0,-1.9,-1.1),side*0.6+Vector3(0,-5,2.4),1.35)
		shin.cbox(side*0.6+Vector3(0,-3.7,1),Vector3(2,2.2,4.4),0.45,Basis(Vector3.RIGHT,0.7))
		_part(leg,shin,shell)
		armor.cbox(side*1.7+Vector3(0,8,2.1),Vector3(2.4,5.3,3),0.6)
		hot.tube(side*1.7+Vector3(0,8,3.5),side*1.7+Vector3(0,8,4.1),0.85)
		engines.append(_jet(side*1.7+Vector3(0,8,4.1),Vector3.BACK,1.15))
		lifts.append(_jet(side*1.7+Vector3(0,5.4,2),Vector3.DOWN,0.91))
		jets.append(_jet(side*2.9+Vector3(0,8,2),side,0.56))
	_part(self,armor,shell)
	_part(self,joints,dark)
	_part(self,hot,heat)
	reset()

func reset() -> void:
	transform = Transform3D.IDENTITY
	last_pace = 0
	last_side = 0
	sink = 0
	rise = 0
	thrust = 0
	bank = 0
	pitch = 0
	plate.show()
	heat.emission = Color("ff431e")
	for limb in arms+legs: limb.rotation = Vector3.ZERO
	for jet in jets+lifts: jet.hide()
	for engine in engines:
		engine.set_instance_shader_parameter("reach",7.0)
		engine.set_instance_shader_parameter("drive",0.7)

func drive(race: Race, sequence: Sequence, pace: float, side: float, firing: bool, dt: float) -> void:
	var phase := sequence.phase
	var winding := phase == Sequence.Phase.TRACK or phase == Sequence.Phase.LOCK
	var diving := phase == Sequence.Phase.CHARGE
	var damaged := sequence.hits > 0
	var flying := phase == Sequence.Phase.FLANK
	var step := minf(dt,0.05)
	var accel := clampf((pace-last_pace)/maxf(dt,0.001),-50,50)
	var slide := clampf((side-last_side)/maxf(dt,0.001),-35,35)
	last_pace = pace
	last_side = side
	var blend := 1.0-exp(-7*step)
	bank = lerpf(bank,(-slide*0.01 + (0.15 if damaged else 0.0)) if flying else 0.0,blend)
	pitch = lerpf(pitch,(-0.09-accel*0.004) if flying else 0.0,blend)
	# Gravity wins until a short lift burn catches the falling chassis.
	if flying:
		if sink < -0.75 and rise < 0: thrust = 0.2
		rise += (48.0 if thrust>0 else -12.0)*step
		rise = clampf(rise,-5,4)
		sink = clampf(sink+rise*step,-1.12,0.8)
	else:
		sink = lerpf(sink,0,blend)
		rise = 0
	thrust = maxf(0,thrust-step)
	rotation = Vector3(pitch,0,bank)
	position = (Vector3.UP-basis.y)*6.0 + Vector3.UP*sink
	plate.visible = not damaged
	heat.emission = Color("ff0011") if winding or diving else Color("ff6122")
	for i in 2:
		var sign_x := float(i*2-1)
		var drive_level := 1.0 if diving else (0.16 if winding else clampf(0.5+pace*0.002+accel*0.006,0.2,1))
		if damaged and i==0: drive_level *= 0.4
		engines[i].set_instance_shader_parameter("reach",drive_level*14)
		engines[i].set_instance_shader_parameter("drive",drive_level)
		lifts[i].visible = flying
		lifts[i].set_instance_shader_parameter("reach",8.5 if thrust>0 else 4.2)
		jets[i].visible = flying and slide*sign_x < -3
		jets[i].set_instance_shader_parameter("reach",absf(slide)*0.19)
		arms[i].rotation.x = lerpf(arms[i].rotation.x,0.32 if firing and i==1 else (-0.65 if winding or diving else -0.12),blend)
		legs[i].rotation.x = lerpf(legs[i].rotation.x,-0.62 if winding or diving else pitch*1.5,blend)
	fx_time -= dt
	if fx_time <= 0 and flying:
		fx_time = 0.045
		var fx := MachineFx.of(race)
		if damaged: fx.puff(engines[0].global_position,Vector3.UP*4,2,0.55,Color("443946"),MachineFx.SOOT)
		var floor_y := race.course.center(maxf(0,race.player.progress_s-12)).y
		if thrust>0 and global_position.y-floor_y < 2:
			fx.land(Vector3(global_position.x,floor_y,global_position.z),Vector3.UP,race.player.velocity,0.45,"concrete")
