extends Node3D
## The Interloper meeting a transport ship. Built for something that size: the racers' own crash
## effects are a few metres across and vanish next to a hull 30 m tall.
## Looks only. It frees itself, and puts time and the ship back exactly as they were.
const RATE := 1.0/60.0
const CHUNKS := 26
const LIFE := 5.0
var race: Race
var fx: MachineFx
var ahead := Vector3.FORWARD
var floor_y := 0.0
var age := 0.0                ## game seconds
var real := 0.0               ## real seconds, for the freeze and the slow motion
var punch := 1.0
var big := 1.0
var holds_time := false
var pulse := 0.0
var bits: Array[Dictionary] = []
var ring := MeshInstance3D.new()
var fire: Array[MeshInstance3D] = []
var lamp := OmniLight3D.new()
var veil := CanvasLayer.new()
var sheet := ColorRect.new()
var ship: MeshInstance3D
var rest := Transform3D.IDENTITY
var dice := RandomNumberGenerator.new()

## `carry` is the speed it came in at. `last` is the wreck that finishes it.
static func burst(host: Race, at: Vector3, carry: Vector3, hull: MeshInstance3D, body: InterloperModel, count: int, last: bool, strength: float) -> void:
	var node := new()
	node.race = host
	node.ship = hull
	node.ahead = carry.slide(Vector3.UP).normalized()
	node.punch = strength
	node.big = 1.5 if last else 1.0
	host.add_child(node)
	node.global_position = at
	node.floor_y = at.y-1.6
	node._light_up(body,count,carry)

func _light_up(body: InterloperModel, count: int, carry: Vector3) -> void:
	dice.seed = count*37+5
	fx = MachineFx.of(race)
	var hot := [Color("fff3cf"),Color("ffb338"),Color("ff5a1c")]
	for i in 3:
		var ball := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radial_segments = 14
		mesh.rings = 7
		ball.mesh = mesh
		ball.material_override = _paint(hot[i])
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.set_meta("no_style",true)
		add_child(ball)
		ball.position = Vector3.UP*(7.0+i*3.0)+ahead.cross(Vector3.UP)*(i-1)*7.0-ahead*5.0
		fire.append(ball)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 4
	ring.mesh = torus
	ring.material_override = _paint(Color("ffd9a0"))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_meta("no_style",true)
	add_child(ring)
	ring.global_position = Vector3(global_position.x,floor_y+1.0,global_position.z)
	lamp.light_color = Color("ff9a3c")
	lamp.omni_range = 190.0
	lamp.position = Vector3.UP*14.0-ahead*14.0
	add_child(lamp)
	# What came off the machine, then plates off both.
	if count-1 < InterloperModel.LOST.size():
		for id: String in InterloperModel.LOST[count-1]:
			var part := body.piece(id)
			if part and part.is_visible_in_tree(): _throw(_copy(part),part.global_transform,0.8)
	var steel := [Color("3b3f56"),Color("e6e9ea"),Color("757887"),Color("e5462a")]
	for i in int(CHUNKS*big):
		var plate := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(dice.randf_range(0.8,4.2),dice.randf_range(0.2,0.7),dice.randf_range(0.8,3.0))
		plate.mesh = box
		plate.material_override = Game.standard_mat(steel[i%4],0.2,0.6)
		_throw(plate,Transform3D(Basis.IDENTITY,global_position+Vector3(dice.randfn(0,4),dice.randf_range(1,14),dice.randfn(0,4))),1.0)
	fx.star(global_position+Vector3.UP*8.0,34.0*big,Color("ffd27a"),0.2)
	for i in 4: fx.sparks(global_position+Vector3.UP*(1.0+i*4.0),(-ahead+Vector3.UP*0.5).normalized(),90,95,0.75,floor_y,0.16)
	for i in int(64*big):
		var out := Vector3(dice.randfn(),absf(dice.randfn())*0.8,dice.randfn()).normalized()
		fx.puff(global_position+out*5.0+Vector3.UP*4.0,out*dice.randf_range(18,58),dice.randf_range(4.0,8.5),dice.randf_range(0.5,1.1),Color("ff8f35") if i%3 != 0 else Color("3a2b3c"),MachineFx.BURST)
	if is_instance_valid(ship): rest = ship.global_transform
	race.player.rig.add_shake(1.0,ahead*26.0)
	veil.layer = 3
	add_child(veil)
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/fx/impact_frame.gdshader")
	sheet.material = ink
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.visible = false
	veil.add_child(sheet)
	holds_time = punch > 0.0

func _paint(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## The part as it looked, without its scripts or animation.
func _copy(part: Node3D) -> Node3D:
	var out := Node3D.new()
	var meshes: Array[Node] = part.find_children("*","MeshInstance3D",true,false)
	if part is MeshInstance3D: meshes.append(part)
	for m: MeshInstance3D in meshes:
		if not m.is_visible_in_tree(): continue
		var twin := MeshInstance3D.new()
		twin.mesh = m.mesh
		twin.material_override = m.material_override
		out.add_child(twin)
		twin.transform = part.global_transform.affine_inverse()*m.global_transform
	return out

func _throw(node: Node3D, at: Transform3D, weight: float) -> void:
	add_child(node)
	node.global_transform = at
	var out := Vector3(dice.randfn(0,26),dice.randf_range(16,52),dice.randfn(0,26))-ahead*dice.randf_range(-45,30)
	bits.append({"node":node,"v":out*weight,"spin":Vector3(dice.randfn(),dice.randfn(),dice.randfn()).normalized()*dice.randf_range(3,11),"burns":bits.size()%3 == 0})

func _process(dt: float) -> void:
	# The freeze runs on the real clock, which slowed time does not touch.
	real += dt/maxf(Engine.time_scale,0.001)
	if holds_time:
		if real < 0.075*punch: Engine.time_scale = 0.03
		elif real < 0.62*punch: Engine.time_scale = lerpf(0.22,1.0,smoothstep(0.3*punch,0.62*punch,real))
		else: _let_go()
	var cam := get_viewport().get_camera_3d()
	var show := punch > 0.0 and real < 0.13 and cam != null and not cam.is_position_behind(global_position)
	sheet.visible = show
	if show:
		var size := get_viewport().get_visible_rect().size
		var ink: ShaderMaterial = sheet.material
		ink.set_shader_parameter("middle",cam.unproject_position(global_position+Vector3.UP*7.0)/size)
		ink.set_shader_parameter("amount",minf(1.0,punch)*(1.0-smoothstep(0.09,0.13,real)))
		ink.set_shader_parameter("flip",1.0 if real > 0.05 else 0.0)
		ink.set_shader_parameter("burst",smoothstep(0.0,0.1,real))
	age += dt
	for i in 3:
		var t := clampf((age-i*0.03)/0.3,0.0,1.0)
		fire[i].visible = t < 1.0
		fire[i].scale = Vector3.ONE*big*(4.0+(24.0-i*4.0)*(1.0-pow(1.0-t,3.0)))*(1.0-smoothstep(0.55,1.0,t))
	var r := clampf(age/0.6,0.0,1.0)
	ring.visible = r < 1.0
	var wide := 6.0+95.0*big*(1.0-pow(1.0-r,2.5))
	ring.scale = Vector3(wide,5.0,wide)
	ring.material_override.albedo_color.a = 1.0-r
	lamp.light_energy = 60.0*big*exp(-age*5.0)+3.0*exp(-age*0.7)
	pulse -= dt
	var puffing := pulse <= 0.0
	if puffing: pulse = 0.045
	for b in bits:
		var node: Node3D = b.node
		if not node.visible: continue
		b.v.y -= 42.0*dt
		node.global_position += b.v*dt
		if b.v.length_squared() > 4.0: node.rotate((b.spin as Vector3).normalized(),(b.spin as Vector3).length()*dt)
		if node.global_position.y < floor_y+0.6 and b.v.y < 0.0:
			node.global_position.y = floor_y+0.6
			if b.v.y < -12.0: fx.sparks(node.global_position,Vector3.UP,8,18,0.7,floor_y,0.08)
			b.v = Vector3(b.v.x*0.55,-b.v.y*0.34,b.v.z*0.55)
			b.spin *= 0.5
		if puffing and b.burns and age < 1.6: fx.puff(node.global_position,Vector3.UP*3.0,2.6,0.6,Color("ff8a30") if age < 0.5 else Color("3d2f40"),MachineFx.BURST)
	# The wreck goes on burning.
	if puffing and age < LIFE-1.0:
		fx.puff(global_position+Vector3(dice.randfn(0,5),8.0,dice.randfn(0,5)),Vector3.UP*dice.randf_range(12,24),dice.randf_range(4,7),1.3,Color("ff7d28") if dice.randf() < 0.35 else Color("2e2435"),MachineFx.BURST)
	# A hull that heavy only rocks.
	if is_instance_valid(ship):
		var sway := exp(-age*2.6)*sin(minf(age,2.5)*11.0)
		var shove := 3.5*exp(-age*1.8)*(1.0-exp(-age*30.0))
		var pivot := Vector3(rest.origin.x,floor_y,rest.origin.z)
		var turn := Transform3D(Basis(ahead,0.05*sway),Vector3.ZERO)
		ship.global_transform = Transform3D(Basis.IDENTITY,pivot+ahead*shove)*turn*Transform3D(Basis.IDENTITY,-pivot)*rest
	if age > LIFE: queue_free()

func _let_go() -> void:
	if holds_time: Engine.time_scale = 1.0
	holds_time = false

func _exit_tree() -> void:
	_let_go()
	if is_instance_valid(ship) and ship.is_inside_tree(): ship.global_transform = rest
