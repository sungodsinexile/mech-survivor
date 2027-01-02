@tool
class_name TerrainStamp
extends Marker3D
## The marker's local Y is the height (relative to terrain), or the middle
## elevation of a slope. Rotate about Y to orient its rectangle.
@export_enum("Hill / valley", "Flat pad", "Slope") var operation := 0
@export_range(4.0, 1000.0, 1.0, "or_greater") var width := 100.0
@export_range(4.0, 1000.0, 1.0, "or_greater") var depth := 100.0
@export_range(1.0, 250.0, 1.0, "or_greater") var blend := 30.0
## For Slope, change in height from local +Z to local -Z.
@export var rise := 20.0

func signature() -> Array:
	return [transform, operation, width, depth, blend, rise]

func apply_height(xz: Vector2, current: float) -> float:
	var local := Basis(Vector3.UP, -rotation.y) * Vector3(xz.x-position.x, 0.0, xz.y-position.z)
	var half := Vector2(maxf(width, 1.0), maxf(depth, 1.0))*0.5
	if operation == 0:
		var r := Vector2(local.x/half.x, local.z/half.y).length()
		return current + position.y * (1.0-smoothstep(0.0,1.0,r))
	var edge := Vector2(maxf(absf(local.x)-half.x,0.0),maxf(absf(local.z)-half.y,0.0)).length()
	var weight := 1.0-smoothstep(0.0,maxf(blend,1.0),edge)
	var target := position.y
	if operation == 2: target -= clampf(local.z/maxf(depth,1.0),-0.5,0.5)*rise
	return lerpf(current,target,weight)

var _outline: MeshInstance3D
var _last := ""

func _ready() -> void:
	set_process(Engine.is_editor_hint())
	if Engine.is_editor_hint(): _draw_outline()

func _process(_dt: float) -> void:
	var key := str([operation,width,depth,blend,rise])
	if key != _last: _draw_outline()

func _draw_outline() -> void:
	_last = str([operation,width,depth,blend,rise])
	if is_instance_valid(_outline): _outline.queue_free()
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95,0.63,0.16) if operation==0 else Color(0.1,0.8,0.95)
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	var shape := PackedVector3Array()
	if operation==0:
		for i in 40:
			var angle := TAU*float(i)/40.0
			shape.append(Vector3(cos(angle)*width*0.5,0,sin(angle)*depth*0.5))
	else:
		shape=PackedVector3Array([Vector3(-width*0.5,0,-depth*0.5),Vector3(width*0.5,0,-depth*0.5),Vector3(width*0.5,0,depth*0.5),Vector3(-width*0.5,0,depth*0.5)])
		if operation==2:
			for i in shape.size(): shape[i].y=-shape[i].z/maxf(depth,1.0)*rise
	for i in shape.size():
		mesh.surface_add_vertex(shape[i])
		mesh.surface_add_vertex(shape[(i+1)%shape.size()])
	mesh.surface_end()
	_outline = MeshInstance3D.new()
	_outline.mesh=mesh
	add_child(_outline)
