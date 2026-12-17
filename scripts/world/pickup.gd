class_name Pickup
extends Node3D
## A salvage crate holding one WeaponData or PartData. A light beam in its
## quality color makes it visible from across the sector.

var item: Resource
var _icon: Node3D
var _t := 0.0


static func spawn(parent: Node, pos: Vector3, it: Resource, snap_to_ground := true) -> Pickup:
	var p := Pickup.new()
	p.item = it
	parent.add_child(p)
	p.global_position = pos
	if snap_to_ground:
		p._snap_down()
	return p


func quality() -> int:
	return int(item.get("quality")) if item else 0


func _ready() -> void:
	add_to_group("pickup")
	var qcol: Color = Loot.QUALITY_COLORS[quality()]
	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.8, 0.9, 1.3)
	crate.mesh = bm
	crate.position.y = 0.45
	crate.material_override = Game.standard_mat(Color(0.22, 0.23, 0.22), 0.3, 0.7)
	add_child(crate)
	var strip := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(1.84, 0.12, 1.34)
	strip.mesh = sbm
	strip.position.y = 0.7
	strip.material_override = Game.glow_mat(qcol, 3.0)
	add_child(strip)
	_icon = Node3D.new()
	_icon.position.y = 2.0
	add_child(_icon)
	var icon_mesh := MeshInstance3D.new()
	var ibm := BoxMesh.new()
	ibm.size = Vector3(0.3, 0.3, 1.3) if item is WeaponData else Vector3(0.6, 0.6, 0.6)
	icon_mesh.mesh = ibm
	icon_mesh.material_override = Game.glow_mat(qcol, 2.0)
	_icon.add_child(icon_mesh)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.3
	cyl.height = 40.0
	cyl.radial_segments = 8
	beam.mesh = cyl
	beam.position.y = 20.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_color = Color(qcol.r, qcol.g, qcol.b, 0.25)
	beam.material_override = bmat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	var light := OmniLight3D.new()
	light.light_color = qcol
	light.omni_range = 7.0
	light.light_energy = 1.5
	light.position.y = 1.5
	add_child(light)


func _snap_down() -> void:
	var from := global_position + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit.position


func _process(dt: float) -> void:
	_t += dt
	_icon.rotation.y += dt * 1.5
	_icon.position.y = 2.0 + sin(_t * 2.0) * 0.2
