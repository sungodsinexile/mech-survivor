class_name Checkpoint
extends Node3D
## The sector exit. Reach the pad to finish the sector.

signal reached

var done := false
var _ring: Node3D


func _ready() -> void:
	var col := Color(0.35, 1.0, 0.55)
	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 5.0
	cyl.bottom_radius = 5.2
	cyl.height = 0.3
	pad.mesh = cyl
	pad.position.y = 0.15
	pad.material_override = Game.standard_mat(Color(0.2, 0.25, 0.22), 0.4, 0.6)
	add_child(pad)
	_ring = Node3D.new()
	_ring.position.y = 4.0
	add_child(_ring)
	var tm := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 4.2
	torus.outer_radius = 4.6
	tm.mesh = torus
	tm.material_override = Game.glow_mat(col, 3.0)
	_ring.add_child(tm)
	var beam := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.8
	bc.bottom_radius = 1.2
	bc.height = 120.0
	beam.mesh = bc
	beam.position.y = 60.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_color = Color(col.r, col.g, col.b, 0.2)
	beam.material_override = bmat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)


func _process(dt: float) -> void:
	_ring.rotation.x = sin(Time.get_ticks_msec() * 0.001) * 0.3
	_ring.rotation.y += dt * 0.8
	if done:
		return
	var p := Game.player() as Node3D
	if p == null:
		return
	var d := p.global_position - global_position
	if Vector2(d.x, d.z).length() < 5.5 and absf(d.y) < 6.0:
		done = true
		reached.emit()
