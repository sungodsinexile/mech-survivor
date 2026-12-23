@tool
class_name KitPiece
extends Node3D
## A reusable piece of scenery. Works in any scene: a Track Lab course, a branching level, a
## bare 3D space. It knows nothing about roads. Set up automatically when a .glb under
## res://art/kits/ is imported (kit_import.gd). See docs/SCRAPYARD_KIT.md.

## Rivals steer round this when it stands on a Track Lab road. Turn it on for anything solid
## in the driving line, off for tunnels, bridges and things beside the road.
@export var obstacle := false
## Paint on the parts made of the "hull" material. Muted on purpose: bright colours belong to
## racers, hazards and route marks.
@export_enum("Teal", "Red", "Ochre", "Bone") var hull_paint := 0:
	set(v):
		hull_paint = v
		_repaint()
## Size of the solid part, in the piece's own space. Measured on import.
@export var footprint := AABB()


const HULLS := ["res://materials/kit_hull.tres", "res://materials/kit_hull_red.tres", "res://materials/kit_hull_ochre.tres", "res://materials/kit_hull_bone.tres"]


func _ready() -> void:
	_repaint()


func _repaint() -> void:
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override
		if m != null and m.resource_path in HULLS and m.resource_path != HULLS[hull_paint]:
			mi.material_override = load(HULLS[hull_paint])


## Every piece under a node, including those inside assemblies.
static func all_under(root: Node) -> Array[KitPiece]:
	var out: Array[KitPiece] = []
	if root is KitPiece:
		out.append(root)
	for c in root.get_children():
		out.append_array(all_under(c))
	return out


## Transform relative to an ancestor. Works before the scene is in the tree.
func transform_from(ancestor: Node) -> Transform3D:
	var t := transform
	var p := get_parent()
	while p != null and p != ancestor:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


## The upright box rivals and the course checker use: {position, basis, size}, bottom centre.
func block_in(ancestor: Node) -> Dictionary:
	var t := transform_from(ancestor)
	var yaw := Basis(Vector3.UP, atan2(t.basis.z.x, t.basis.z.z))
	var local := AABB((Transform3D(yaw, t.origin).affine_inverse() * t) * footprint)
	return {"position": t.origin + yaw * Vector3(local.get_center().x, local.position.y, local.get_center().z), "basis": yaw, "size": local.size}
