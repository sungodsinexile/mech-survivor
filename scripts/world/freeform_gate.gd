@tool
class_name FreeformGate
extends Marker3D
## Forward is local -Z. The crossing plane spans local X and Y.
## A checkpoint has a child Reset Marker3D on safe ground beyond the gate.
@export_range(4.0, 1000.0, 1.0, "or_greater") var gate_width := 100.0
@export_range(3.0, 500.0, 1.0, "or_greater") var gate_height := 30.0
var _visual: MeshInstance3D
var _last := Vector2.ZERO

func _ready() -> void:
	_refresh()
	set_process(Engine.is_editor_hint())

func _process(_dt: float) -> void:
	if _last != Vector2(gate_width,gate_height): _refresh()

func _refresh() -> void:
	_last = Vector2(gate_width,gate_height)
	if is_instance_valid(_visual): _visual.queue_free()
	var lines := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.12,0.85,0.9)
	lines.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	var corners := [Vector3(-gate_width*0.5,0,0),Vector3(gate_width*0.5,0,0),Vector3(gate_width*0.5,gate_height,0),Vector3(-gate_width*0.5,gate_height,0)]
	for i in 4:
		lines.surface_add_vertex(corners[i])
		lines.surface_add_vertex(corners[(i+1)%4])
	lines.surface_add_vertex(Vector3(0,2,0))
	lines.surface_add_vertex(Vector3(0,2,-8))
	lines.surface_end()
	_visual = MeshInstance3D.new()
	_visual.mesh = lines
	add_child(_visual)

func crossed(from: Vector3, to: Vector3) -> bool:
	var a := to_local(from)
	var b := to_local(to)
	if a.z <= 0.0 or b.z > 0.0: return false
	var p := a.lerp(b,a.z/(a.z-b.z))
	return absf(p.x)<=gate_width*0.5 and p.y>=-0.5 and p.y<=gate_height
