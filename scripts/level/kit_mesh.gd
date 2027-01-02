@tool
class_name KitMesh
extends RefCounted
## Accumulates flat-shaded triangles for one material. `xf` transforms everything
## added (so props can be built in their own box's local space). tri() orients a
## face away from a reference point, so callers don't fuss over winding.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var xf := Transform3D.IDENTITY


func tri(a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	center = xf * center
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-8:
		return
	if n.dot((a + b + c) / 3.0 - center) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	_push(a, b, c, n.normalized())


## Fixed winding (normal = (b-a)x(c-a)), for grids whose orientation is known.
func tri_raw(a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-8:
		return
	_push(xf * a, xf * b, xf * c, (xf.basis * n).normalized())


func _push(a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# Godot's front faces wind clockwise: emit a, c, b for a counter-clockwise
	# (right-hand-rule) triangle so it faces along n.
	verts.append(a)
	verts.append(c)
	verts.append(b)
	norms.append(n)
	norms.append(n)
	norms.append(n)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, center: Vector3) -> void:
	tri(a, b, c, center)
	tri(a, c, d, center)


## Side walls between two rings of equal size (+ optional end caps).
func prism(r0: PackedVector3Array, r1: PackedVector3Array, cap0 := false, cap1 := false) -> void:
	var c0 := Vector3.ZERO
	var c1 := Vector3.ZERO
	for v in r0:
		c0 += v
	for v in r1:
		c1 += v
	c0 /= r0.size()
	c1 /= r1.size()
	var c := (c0 + c1) * 0.5
	var n := r0.size()
	for i in n:
		var j := (i + 1) % n
		quad(r0[i], r0[j], r1[j], r1[i], c)
	# Caps face away from the other ring (the reference point is inside the solid).
	if cap0:
		for i in n:
			tri(c0, r0[i], r0[(i + 1) % n], c1)
	if cap1:
		for i in n:
			tri(c1, r1[i], r1[(i + 1) % n], c0)


func box(center: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var h := size * 0.5
	var p: Array[Vector3] = []
	for z in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for x in [-1.0, 1.0]:
				p.append(center + basis * Vector3(h.x * x, h.y * y, h.z * z))
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		quad(p[f[0]], p[f[1]], p[f[2]], p[f[3]], center)


## A square-section bar between two points (beams, struts, cables).
func beam(a: Vector3, b: Vector3, thick: float) -> void:
	var d := b - a
	var span_length := d.length()
	if span_length < 0.01:
		return
	var z := d / span_length
	var up := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	box((a + b) * 0.5, Vector3(thick, thick, span_length), Basis(x, y, z))


## A lumpy faceted rock (subdivided icosahedron), radius r.
func blob(center: Vector3, r: float, rng: RandomNumberGenerator, squash := Vector3.ONE) -> void:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = []
	for p in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		v.append(Vector3(p[0], p[1], p[2]).normalized())
	var faces := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var mid := {}
	var jit := {}
	var _m := func(a: int, b: int) -> int:
		var k := Vector2i(mini(a, b), maxi(a, b))
		if not mid.has(k):
			v.append(((v[a] + v[b]) * 0.5).normalized())
			mid[k] = v.size() - 1
		return mid[k]
	var f2 := []
	for f in faces:
		var ab: int = _m.call(f[0], f[1])
		var bc: int = _m.call(f[1], f[2])
		var ca: int = _m.call(f[2], f[0])
		f2.append_array([[f[0], ab, ca], [f[1], bc, ab], [f[2], ca, bc], [ab, bc, ca]])
	for i in v.size():
		jit[i] = rng.randf_range(0.78, 1.12)
	for f in f2:
		var p: Array[Vector3] = []
		for i in f:
			p.append(center + v[i] * r * jit[i] * squash)
		tri(p[0], p[1], p[2], center)


## Octagonal section (chamfered rectangle) in the local XY plane at depth z.
static func oct(w: float, h: float, ch: float, z: float, off := Vector2.ZERO) -> PackedVector3Array:
	var x := w * 0.5
	var y := h * 0.5
	var c := minf(ch, minf(x, y) * 0.9)
	var out := PackedVector3Array()
	for p in [Vector2(-x + c, -y), Vector2(x - c, -y), Vector2(x, -y + c), Vector2(x, y - c), Vector2(x - c, y), Vector2(-x + c, y), Vector2(-x, y - c), Vector2(-x, -y + c)]:
		out.append(Vector3(p.x + off.x, p.y + off.y, z))
	return out


## A box with every edge bevelled: the sci-fi plate. Local z is the long axis.
func cbox(center: Vector3, size: Vector3, ch: float, basis := Basis.IDENTITY) -> void:
	var hz := size.z * 0.5
	var c := minf(ch, hz * 0.45)
	var zs := [-hz, -hz + c, hz - c, hz]
	var rings := []
	for i in 4:
		var inset := c if (i == 0 or i == 3) else 0.0
		var r := oct(size.x - inset * 2.0, size.y - inset * 2.0, ch, zs[i])
		for j in r.size():
			r[j] = center + basis * r[j]
		rings.append(r)
	for i in 3:
		prism(rings[i], rings[i + 1], i == 0, i == 2)


## A round-ish tube between two points (n sides), with optional end caps.
func tube(a: Vector3, b: Vector3, r: float, n := 8, caps := true) -> void:
	var d := b - a
	if d.length() < 0.01:
		return
	var z := d.normalized()
	var up := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	var r0 := PackedVector3Array()
	var r1 := PackedVector3Array()
	for i in n:
		var t := TAU * i / n + PI / n
		var o := (x * cos(t) + y * sin(t)) * r
		r0.append(a + o)
		r1.append(b + o)
	prism(r0, r1, caps, caps)


static func ring(center: Vector3, r: float, n: int, rot := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		var a := rot + TAU * i / n
		out.append(center + Vector3(cos(a) * r, 0.0, sin(a) * r))
	return out


func commit() -> ArrayMesh:
	if verts.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
