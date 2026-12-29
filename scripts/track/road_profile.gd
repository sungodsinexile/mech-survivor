@tool
extends RefCounted
## Original cross-sections in fractions of thickness and height. The first
## coordinate runs outward from the carriageway. No imported geometry.
const BARRIER := [Vector2(0,0),Vector2(1,0),Vector2(0.82,0.32),
	Vector2(0.78,0.94),Vector2(0.69,1),Vector2(0.31,1),
	Vector2(0.22,0.94),Vector2(0.18,0.32)]
const BEVEL := [Vector2(0,0.12),Vector2(0.12,0),Vector2(0.88,0),Vector2(1,0.12),
	Vector2(1,0.88),Vector2(0.88,1),Vector2(0.12,1),Vector2(0,0.88)]


static func ring(t: Transform3D, shape: Array, w: float, h: float, y: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for p: Vector2 in shape:
		points.append(t * Vector3(p.x*w,y+p.y*h,0))
	return points


static func sweep(mesh: KitMesh, frames: Array, shape: Array, w: float, h: float, y: float) -> void:
	var last := ring(frames[0],shape,w,h,y)
	for i in range(1,frames.size()):
		var next := ring(frames[i],shape,w,h,y)
		mesh.prism(last,next,i==1,i==frames.size()-1)
		last=next


static func build(frames: Array, recipe: Dictionary) -> ArrayMesh:
	var mesh := KitMesh.new()
	var w := float(recipe.thickness)
	var h := float(recipe.height)
	if recipe.profile == 1:
		sweep(mesh,frames,BARRIER,w,h*0.90,0)
		sweep(mesh,frames,BEVEL,w,h*0.10,h*0.90)
	else:
		var gauge := minf(h*0.09,w*0.55)
		for band: float in [0.17,0.56,1.0]:
			sweep(mesh,frames,BEVEL,w,gauge,h*band-gauge)
		# Place posts at regular distances, independent of curve tessellation.
		var distance := 0.0
		var target := 0.0
		for i in range(1,frames.size()):
			var a: Transform3D = frames[i-1]
			var b: Transform3D = frames[i]
			var span := a.origin.distance_to(b.origin)
			while target < distance+span:
				var t := a.interpolate_with(b,(target-distance)/span)
				mesh.box(t*Vector3(w*0.75,h*0.5,0),Vector3(w*0.55,h,gauge*1.6),t.basis)
				target+=recipe.pitch
			distance+=span
		var end: Transform3D = frames.back()
		mesh.box(end*Vector3(w*0.75,h*0.5,0),Vector3(w*0.55,h,gauge*1.6),end.basis)
	return mesh.commit()
