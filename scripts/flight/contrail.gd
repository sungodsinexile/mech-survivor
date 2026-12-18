class_name Contrail
extends MeshInstance3D
## A fading ribbon behind a moving point (wingtips at speed). Faces the camera.

var target: Node3D
var color := Color(0.6, 0.9, 1.0)
var width := 0.35
var life := 0.4
## 0..1, set each frame by whoever owns it; 0 stops emitting (the tail fades out).
var strength := 0.0

var _pts: Array = []   # [position, age]
var _im := ImmediateMesh.new()


func _ready() -> void:
	top_level = true
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	material_override = m
	global_transform = Transform3D.IDENTITY


func _process(dt: float) -> void:
	global_transform = Transform3D.IDENTITY
	for p in _pts:
		p[1] += dt
	while not _pts.is_empty() and _pts[0][1] > life:
		_pts.pop_front()
	if target != null and is_instance_valid(target) and strength > 0.02:
		var pos := target.global_position
		if _pts.is_empty() or (_pts[-1][0] as Vector3).distance_to(pos) > 0.3:
			_pts.append([pos, 0.0, strength])
		else:
			_pts[-1][0] = pos
	_im.clear_surfaces()
	if _pts.size() < 2:
		return
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _pts.size():
		var a: Vector3 = _pts[maxi(i - 1, 0)][0]
		var b: Vector3 = _pts[mini(i + 1, _pts.size() - 1)][0]
		var p: Vector3 = _pts[i][0]
		var seg := (b - a)
		var side := seg.cross(eye - p)
		side = side.normalized() if side.length() > 0.0001 else Vector3.UP
		var k: float = 1.0 - float(_pts[i][1]) / life
		var w := width * (0.3 + 0.7 * k)
		var c := color
		# Fade out near the camera: a ribbon streaming past your face is a wall, not a trail.
		var near := smoothstep(4.0, 14.0, p.distance_to(eye))
		c.a = k * k * float(_pts[i][2]) * near
		_im.surface_set_color(c)
		_im.surface_add_vertex(p + side * w)
		_im.surface_set_color(c)
		_im.surface_add_vertex(p - side * w)
	_im.surface_end()
