@tool
class_name FreeformTerrain
extends Node3D
## A deterministic heightfield. Edit the terrain properties and child
## TerrainStamp markers in the ordinary Godot viewport. Generated mesh and
## collider are transient; the scene stores only the editable source.
@export var size := Vector2(400, 1600)
@export_range(2.0, 40.0, 1.0) var cell_size := 8.0
@export var base_height := 0.0
@export var seed_number := 21
@export_range(0.0, 80.0, 0.5) var relief := 0.0
@export_range(0.001, 0.05, 0.001) var noise_frequency := 0.009
@export var surface_material: Material
const MAX_CELLS := 256
var _preview: MeshInstance3D
var _body: StaticBody3D
var _signature := ""
var _timer := 0.0
var _noise := FastNoiseLite.new()

func _ready() -> void:
	rebuild()
	set_process(Engine.is_editor_hint())

func _process(delta: float) -> void:
	_timer += delta
	if _timer >= 0.25:
		_timer = 0.0
		if _source_signature() != _signature: rebuild()

func _source_signature() -> String:
	var data: Array = [size,cell_size,base_height,seed_number,relief,noise_frequency,surface_material]
	for child in get_children():
		if child is TerrainStamp: data.append(child.signature())
	return str(data)

func _base_at(xz: Vector2) -> float:
	_noise.seed = seed_number
	_noise.frequency = noise_frequency
	return base_height + relief*_noise.get_noise_2d(xz.x,xz.y)

func height_at(xz: Vector2) -> float:
	var y := _base_at(xz)
	for child in get_children():
		if child is TerrainStamp: y = child.apply_height(xz,y)
	return y

func _shape_grid(_vertices: PackedVector3Array, _nx: int, _nz: int, _extent: Vector2) -> void:
	pass

func rebuild() -> void:
	_signature = _source_signature()
	if is_instance_valid(_preview):
		remove_child(_preview)
		_preview.queue_free()
	if is_instance_valid(_body):
		remove_child(_body)
		_body.queue_free()
	var extent := Vector2(maxf(size.x,1.0),maxf(size.y,1.0))
	var nx := clampi(ceili(extent.x/maxf(cell_size,1.0)),1,MAX_CELLS)
	var nz := clampi(ceili(extent.y/maxf(cell_size,1.0)),1,MAX_CELLS)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	vertices.resize((nx+1)*(nz+1))
	uvs.resize(vertices.size())
	for z in range(nz+1):
		for x in range(nx+1):
			var uv := Vector2(float(x)/nx,float(z)/nz)
			var p := (uv-Vector2(0.5,0.5))*extent
			var i := z*(nx+1)+x
			vertices[i] = Vector3(p.x,height_at(p),p.y)
			uvs[i] = p/8.0
	_shape_grid(vertices,nx,nz,extent)
	for z in nz:
		for x in nx:
			var a := z*(nx+1)+x
			var b := a+1
			var c := a+nx+1
			var d := c+1
			# Godot uses clockwise triangle winding.
			indices.append_array(PackedInt32Array([a,b,c,b,d,c]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vertices.size():
		st.set_uv(uvs[i])
		st.add_vertex(vertices[i])
	for i in indices: st.add_index(i)
	st.generate_normals()
	var mesh := st.commit()
	_preview = MeshInstance3D.new()
	_preview.name = "_TerrainPreview"
	_preview.mesh = mesh
	_preview.material_override = surface_material if surface_material != null else preload("res://materials/sand.tres")
	add_child(_preview)
	if not Engine.is_editor_hint() or get_parent() is TrackLayout:
		_body = StaticBody3D.new()
		_body.name = "_TerrainCollision"
		_body.collision_layer = 1 | FreeformCourse.GROUND_LAYER
		_body.collision_mask = 0
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		_body.add_child(shape)
		add_child(_body)
