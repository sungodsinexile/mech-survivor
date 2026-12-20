class_name HardSurfaceModel
extends FlightModel
## Look test (December 20): the canonical insectoid mech from the concept turnaround,
## built with hard-surface techniques instead of single primitives. Same rig as
## FlightModel, so every attack clip and flight pose plays on it unchanged.
##
## What makes it read as engineered rather than toy-like:
##  - Two layers: a dark inner frame (joints, pistons, waist) with armour plates over
##    it, and gaps where the frame shows.
##  - Every plate is chamfered. The chamfer faces carry edge wear in vertex color, so
##    the shader shows bare metal on the edges.
##  - Detail contrast: big quiet plates, clusters of small parts (ribs, pistons, vents).
##  - Scale cues: stencil markings and hazard chevrons.
##  - One shader (shaders/hard_surface.gdshader): panel seams, per-panel tint, wear,
##    grime in the frame, roughness variation, rim light. No UVs, no textures.
##  - Iridescent insect-wing blades (shaders/iridescent_wing.gdshader).
## It skips the StyleDirector (meta "no_style") and draws its own selective ink.

const HS_SHADER := preload("res://shaders/hard_surface.gdshader")
const WING_SHADER := preload("res://shaders/iridescent_wing.gdshader")

var hs_armor: ShaderMaterial
var hs_frame: ShaderMaterial
var hs_gold: ShaderMaterial
var hs_silver: ShaderMaterial
var hs_wing: ShaderMaterial
var ink: StandardMaterial3D
var _flash_mats: Array[ShaderMaterial] = []


func _init() -> void:
	palette = {
		"body": Color(0.05, 0.055, 0.065), "dark": Color(0.12, 0.125, 0.14),
		"accent": Color(0.78, 0.6, 0.28), "glow": Color(0.35, 0.9, 1.0), "flame": Color(0.5, 0.85, 1.0),
	}


# --- materials ---------------------------------------------------------------------
func _hs(albedo: Color, metal: float, rough: float, wear_col: Color, panel_m: float, rim_s: float, self_l := 0.12) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HS_SHADER
	m.set_shader_parameter("albedo", albedo)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("wear_color", wear_col)
	m.set_shader_parameter("panel", panel_m)
	m.set_shader_parameter("rim", rim_s)
	m.set_shader_parameter("self_light", self_l)
	m.next_pass = ink
	_flash_mats.append(m)
	return m


func _make_materials() -> void:
	ink = StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = 0.02
	ink.albedo_color = Color(0.03, 0.03, 0.05)
	ink.disable_receive_shadows = true
	hs_armor = _hs(palette["body"], 0.55, 0.36, Color(0.5, 0.52, 0.58), 0.38, 0.55)
	hs_frame = _hs(palette["dark"], 0.8, 0.5, Color(0.55, 0.55, 0.6), 0.22, 0.2, 0.06)
	hs_gold = _hs(Color(0.72, 0.54, 0.24), 0.95, 0.32, Color(0.95, 0.85, 0.6), 0.5, 0.12, 0.03)
	hs_silver = _hs(Color(0.62, 0.65, 0.72), 0.9, 0.25, Color(0.9, 0.92, 0.96), 0.3, 0.3, 0.12)
	hs_wing = ShaderMaterial.new()
	hs_wing.shader = WING_SHADER
	mat_glow.albedo_color = palette["glow"]
	mat_glow.emission = palette["glow"]


func _set_flash(v: float) -> void:
	for m in _flash_mats:
		m.set_shader_parameter("flash", v)
	hs_wing.set_shader_parameter("flash", v)


# --- geometry ----------------------------------------------------------------------
func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.set_meta("no_style", true)   # set before entering the tree: StyleDirector skips it
	parent.add_child(mi)
	return mi


## Quad perpendicular to `ax` centred at c: w along `side`, d across.
func _ring(c: Vector3, ax: Vector3, w: float, d: float, side := Vector3.RIGHT) -> PackedVector3Array:
	ax = ax.normalized()
	var u := side - ax * side.dot(ax)
	if u.length() < 1e-4:
		u = Vector3.BACK - ax * ax.z
	u = u.normalized()
	var v := ax.cross(u)
	return PackedVector3Array([c - u * w * 0.5 - v * d * 0.5, c + u * w * 0.5 - v * d * 0.5,
		c + u * w * 0.5 + v * d * 0.5, c - u * w * 0.5 + v * d * 0.5])


func _oct(q: PackedVector3Array, bev: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 4:
		var p := q[i]
		var e1 := q[(i + 3) % 4] - p
		var e2 := q[(i + 1) % 4] - p
		out.append(p + e1.normalized() * minf(bev, e1.length() * 0.35) if e1.length() > 1e-5 else p)
		out.append(p + e2.normalized() * minf(bev, e2.length() * 0.35) if e2.length() > 1e-5 else p)
	return out


func _shrink(r: PackedVector3Array, c: Vector3, bev: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in r:
		var d := c - p
		var L := d.length()
		out.append(p + d / L * minf(bev, L * 0.45) if L > 1e-5 else p)
	return out


func _tri(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, c: Vector3, col: Color) -> void:
	var n := (v1 - v0).cross(v2 - v0)
	if n.length() < 1e-8:
		return
	if n.dot((v0 + v1 + v2) / 3.0 - c) > 0.0:
		var t := v1
		v1 = v2
		v2 = t
	var nn := -(v1 - v0).cross(v2 - v0).normalized()
	for v in [v0, v1, v2]:
		st.set_color(col)
		st.set_normal(nn)
		st.add_vertex(v)


## A chamfered plate lofted between two quads (same corner order). The chamfers are
## flagged as edges (COLOR.r) for the wear shader; cav flags the inner frame.
func _plate(parent: Node3D, a: PackedVector3Array, b: PackedVector3Array, mat: Material, bev := 0.03,
		cav := 0.0, stripe := false) -> MeshInstance3D:
	var ca := (a[0] + a[1] + a[2] + a[3]) * 0.25
	var cb := (b[0] + b[1] + b[2] + b[3]) * 0.25
	var length := ca.distance_to(cb)
	bev = minf(bev, length * 0.3)
	var ax := (cb - ca).normalized() if length > 1e-5 else Vector3.UP
	var oa := _oct(a, bev)
	var ob := _oct(b, bev)
	var r1 := PackedVector3Array()
	var r2 := PackedVector3Array()
	for p in oa:
		r1.append(p + ax * bev)
	for p in ob:
		r2.append(p - ax * bev)
	var r0 := _shrink(oa, ca, bev)
	var r3 := _shrink(ob, cb, bev)
	var c := (ca + cb) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := Color(1, cav, 0, 1)
	var flat := Color(0, cav, 1.0 if stripe else 0.0, 1)
	var capc := Color(0, cav, 0, 1)
	for i in range(1, 7):
		_tri(st, r0[0], r0[i], r0[i + 1], c, capc)
		_tri(st, r3[0], r3[i], r3[i + 1], c, capc)
	for i in 8:
		var j := (i + 1) % 8
		_tri(st, r0[i], r0[j], r1[j], c, e)
		_tri(st, r0[i], r1[j], r1[i], c, e)
		var side_c := e if i % 2 == 0 else flat
		_tri(st, r1[i], r1[j], r2[j], c, side_c)
		_tri(st, r1[i], r2[j], r2[i], c, side_c)
		_tri(st, r2[i], r2[j], r3[j], c, e)
		_tri(st, r2[i], r3[j], r3[i], c, e)
	return _add_mesh(parent, st.commit(), mat)


func _seg(parent: Node3D, a: Vector3, b: Vector3, wa: float, da: float, wb: float, db: float, mat: Material,
		bev := 0.03, cav := 0.0, stripe := false) -> MeshInstance3D:
	return _plate(parent, _ring(a, b - a, wa, da), _ring(b, b - a, wb, db), mat, bev, cav, stripe)


func _spike(parent: Node3D, base: Vector3, tip: Vector3, r: float, mat: Material) -> MeshInstance3D:
	return _seg(parent, base, tip, r * 2.0, r * 1.3, r * 0.12, r * 0.1, mat, r * 0.25)


## Hydraulic piston: frame sleeve plus a polished rod.
func _piston(parent: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var m := a.lerp(b, 0.55)
	_seg(parent, a, m, r * 2.0, r * 2.0, r * 2.0, r * 2.0, hs_frame, r * 0.6, 1.0)
	_seg(parent, m - (b - a).normalized() * 0.02, b, r * 1.1, r * 1.1, r * 1.1, r * 1.1, hs_silver, r * 0.3)


## Vent: a recessed frame box with slats across it.
func _vent(parent: Node3D, c: Vector3, normal: Vector3, w: float, h: float, slats := 4) -> void:
	var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.9 else Vector3.BACK
	var u := normal.cross(up).normalized()
	var v := u.cross(normal).normalized()
	_seg(parent, c - normal * 0.03, c + normal * 0.01, w, h, w, h, hs_frame, 0.008, 1.0)
	for k in slats:
		var y := (float(k) + 0.5) / float(slats) - 0.5
		var p := c + v * y * h * 0.85 + normal * 0.012
		_plate(parent, _ring(p - u * w * 0.45, u, h * 0.12, 0.02, v), _ring(p + u * w * 0.45, u, h * 0.12, 0.02, v),
			hs_armor, 0.006)


func _glow(parent: Node3D, a: Vector3, b: Vector3, w: float, d: float) -> MeshInstance3D:
	var mi := _seg(parent, a, b, w, d, w, d, mat_glow, 0.005)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Stencilled marking, a scale cue: tiny text means a big machine.
func _decal(parent: Node3D, text: String, pos: Vector3, yaw: float, px := 0.0035, size := 48) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = Color(0.82, 0.84, 0.88, 0.85)
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.position = pos
	l.rotation.y = yaw
	l.set_meta("no_style", true)
	parent.add_child(l)


## Insect-wing blade with UVs (x root->tip, y across) for the wing shader.
func _blade(parent: Node3D, root: Vector3, dir: Vector3, length: float, width: float, twist: float) -> void:
	# Built for the right side, then mirrored, so both wings are true mirror images.
	var mx := -1.0 if dir.x < 0.0 else 1.0
	dir = Vector3(absf(dir.x), dir.y, dir.z).normalized()
	var t := Vector3(-dir.y, dir.x, 0.0).normalized()
	t = (t * cos(twist) + Vector3.BACK * sin(twist))
	t = (t - dir * t.dot(dir)).normalized()
	dir.x *= mx
	t.x *= mx
	# (s along, t across) outline: pointed tip, widest past the middle
	var pts := [Vector2(0, -0.1), Vector2(0.38, -0.5), Vector2(0.8, -0.38), Vector2(1, 0),
		Vector2(0.82, 0.3), Vector2(0.42, 0.42), Vector2(0, 0.1)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := dir.cross(t).normalized()
	var spine_root := Vector2(0, 0)
	for i in pts.size() - 1:
		var p0: Vector2 = spine_root
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		for p in [p0, p1, p2]:
			st.set_normal(n)
			st.set_uv(Vector2(p.x, p.y + 0.5))
			st.add_vertex(root + dir * p.x * length + t * p.y * width)
	var mi := _add_mesh(parent, st.commit(), hs_wing)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED


func _thruster(parent: Node3D, pos: Vector3) -> void:
	var nozzle := _node(parent, pos)
	var ring := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(0.16, 0.16, 0.04)
	ring.mesh = rm
	ring.material_override = mat_glow
	ring.set_meta("no_style", true)
	nozzle.add_child(ring)
	var flame := _node(nozzle, Vector3.ZERO)
	var fm := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.01
	cyl.height = 1.0
	cyl.radial_segments = 8
	fm.mesh = cyl
	fm.position = Vector3(0, -0.5, 0)
	fm.material_override = mat_flame
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.add_child(fm)
	nozzles.append(nozzle)
	flames.append(flame)


# --- the mech -----------------------------------------------------------------------
func _build() -> void:
	_make_materials()
	body = _node(self, Vector3.ZERO)
	torso = _node(body, Vector3(0, 0.2, 0))
	_build_torso(torso)
	_build_head(_node(torso, Vector3(0, 1.4, -0.06)))
	_build_wings(torso)
	for side in ["L", "R"]:
		_build_arm(side)
		_build_leg(side)
	for tip in wingtips:
		var c := Contrail.new()
		c.target = tip
		c.color = Color(palette["glow"].r, palette["glow"].g, palette["glow"].b)
		add_child(c)
		trails.append(c)


func _build_torso(T: Node3D) -> void:
	# Inner frame: wasp waist, chest core, hip block. Cavity-flagged (grimy, shadowed).
	_seg(T, Vector3(0, -0.45, 0.02), Vector3(0, 0.25, 0), 0.24, 0.22, 0.3, 0.26, hs_frame, 0.04, 1.0)
	_plate(T, _qy(0.15, 0.5, 0.4), _qy(1.1, 0.82, 0.5), hs_frame, 0.03, 1.0)
	_plate(T, _qy(-0.66, 0.86, 0.34), _qy(-0.5, 0.86, 0.34), hs_frame, 0.03, 1.0)
	for sx in [-1.0, 1.0]:
		_piston(T, Vector3(0.15 * sx, -0.42, 0.07), Vector3(0.2 * sx, 0.2, 0.09), 0.032)
		_piston(T, Vector3(0.12 * sx, -0.42, -0.08), Vector3(0.16 * sx, 0.2, -0.1), 0.026)
	# Pelvis armour and a V crotch plate with a gold gem.
	_plate(T, _qy(-0.8, 0.5, 0.42), _qy(-0.44, 0.8, 0.52), hs_armor, 0.045)
	_seg(T, Vector3(0, -0.76, -0.2), Vector3(0, -1.08, -0.26), 0.28, 0.12, 0.04, 0.04, hs_armor, 0.03)
	_seg(T, Vector3(0, -0.6, -0.27), Vector3(0, -0.74, -0.28), 0.06, 0.03, 0.05, 0.03, hs_gold, 0.01)
	# Chest armour: two V plates over the core, gap down the middle with the light strip.
	for sx in [-1.0, 1.0]:
		var a := PackedVector3Array([Vector3(0.05 * sx, 0.26, -0.3), Vector3(0.4 * sx, 0.3, -0.25),
			Vector3(0.4 * sx, 0.3, -0.13), Vector3(0.05 * sx, 0.26, -0.18)])
		var b := PackedVector3Array([Vector3(0.07 * sx, 1.04, -0.42), Vector3(0.64 * sx, 0.97, -0.32),
			Vector3(0.64 * sx, 0.97, -0.17), Vector3(0.07 * sx, 1.04, -0.27)])
		_plate(T, a, b, hs_armor, 0.035)
		# Insect ribs down the flanks: small repeated plates (detail cluster).
		for k in 3:
			var y := 0.38 + k * 0.19
			_plate(T, _qz(-0.14, 0.12, 0.07, Vector3(0.45 * sx, y, 0)), _qz(0.2, 0.08, 0.055, Vector3(0.43 * sx, y - 0.04, 0)),
				hs_armor, 0.015)
		_vent(T, Vector3(0.3 * sx, 0.55, 0.3), Vector3(0, 0, 1), 0.2, 0.16, 4)
	_glow(T, Vector3(0, 0.42, -0.31), Vector3(0, 0.95, -0.4), 0.06, 0.03)
	_spike(T, Vector3(0, 0.32, -0.31), Vector3(0, 0.05, -0.4), 0.06, hs_gold)
	# Collar and upper chest.
	_plate(T, _qy(0.98, 1.22, 0.62, Vector3(0, 0, 0.02)), _qy(1.17, 0.78, 0.46, Vector3(0, 0, 0.06)), hs_armor, 0.04)
	# Back plate, spine light, pylons, thrusters.
	_plate(T, _qz(0.22, 0.72, 0.8, Vector3(0, 0.7, 0)), _qz(0.36, 0.5, 0.6, Vector3(0, 0.72, 0)), hs_armor, 0.04)
	_glow(T, Vector3(0, 0.48, 0.37), Vector3(0, 0.94, 0.37), 0.05, 0.03)
	for sx in [-1.0, 1.0]:
		_seg(T, Vector3(0.2 * sx, 0.95, 0.28), Vector3(0.36 * sx, 0.95, 0.46), 0.16, 0.28, 0.12, 0.22, hs_frame, 0.03, 1.0)
		_seg(T, Vector3(0.3 * sx, 0.8, 0.32), Vector3(0.31 * sx, 0.6, 0.58), 0.2, 0.18, 0.18, 0.2, hs_armor, 0.03)
		_thruster(T, Vector3(0.31 * sx, 0.58, 0.62))
	# Stowed rifle on the right of the back, muzzle down.
	_seg(T, Vector3(0.56, 1.25, 0.56), Vector3(0.56, 0.05, 0.6), 0.12, 0.16, 0.12, 0.16, hs_armor, 0.02)
	_seg(T, Vector3(0.56, 0.75, 0.58), Vector3(0.56, 0.52, 0.58), 0.15, 0.19, 0.15, 0.19, hs_gold, 0.015)
	_seg(T, Vector3(0.56, 0.1, 0.6), Vector3(0.56, -0.15, 0.6), 0.16, 0.21, 0.16, 0.21, hs_armor, 0.02)
	_glow(T, Vector3(0.56, -0.15, 0.6), Vector3(0.56, -0.16, 0.6), 0.1, 0.14)
	# Neck.
	_seg(T, Vector3(0, 1.1, 0.0), Vector3(0, 1.36, -0.04), 0.18, 0.18, 0.15, 0.15, hs_frame, 0.03, 1.0)
	_decal(T, "TMP-07", Vector3(0, 0.82, 0.371), PI, 0.0025, 40)


func _build_head(H: Node3D) -> void:
	_plate(H, _qz(0.2, 0.34, 0.3, Vector3(0, 0.02, 0)), _qz(-0.28, 0.2, 0.16, Vector3(0, -0.05, 0)), hs_armor, 0.025)
	_plate(H, _qz(-0.1, 0.2, 0.12, Vector3(0, -0.12, 0)), _qz(-0.42, 0.04, 0.05, Vector3(0, -0.2, 0)), hs_silver, 0.015)
	for sx in [-1.0, 1.0]:
		_glow(H, Vector3(0.03 * sx, 0.0, -0.28), Vector3(0.17 * sx, 0.05, -0.12), 0.05, 0.03)
		_spike(H, Vector3(0.1 * sx, 0.1, -0.1), Vector3(0.3 * sx, 0.44, 0.16), 0.03, hs_gold)
		_seg(H, Vector3(0.16 * sx, -0.04, 0.06), Vector3(0.13 * sx, -0.12, -0.14), 0.05, 0.1, 0.04, 0.06, hs_frame, 0.01, 1.0)
	_spike(H, Vector3(0, 0.12, -0.14), Vector3(0, 0.58, 0.06), 0.04, hs_silver)


func _build_wings(T: Node3D) -> void:
	# Four blades per side on one pylon hub: two long forewings, two short hindwings.
	var blades := [[30.0, 2.8, 0.5], [8.0, 2.6, 0.46], [-20.0, 2.05, 0.42], [-46.0, 1.7, 0.36]]
	for sx in [-1.0, 1.0]:
		var w := _node(T, Vector3(0.38 * sx, 0.95, 0.42))
		_seg(w, Vector3(0, 0.0, -0.06), Vector3(0, 0.0, 0.22), 0.2, 0.26, 0.16, 0.2, hs_frame, 0.03, 1.0)
		_spike(w, Vector3(0.04 * sx, 0.1, 0.1), Vector3(0.14 * sx, 0.75, 0.38), 0.05, hs_gold)
		_spike(w, Vector3(0.02 * sx, -0.1, 0.16), Vector3(0.04 * sx, -0.65, 0.42), 0.04, hs_frame)
		var root := Vector3(0.1 * sx, 0.0, 0.12)
		var tip_pos := Vector3.ZERO
		for bi in blades.size():
			var bd: Array = blades[bi]
			var a := deg_to_rad(bd[0])
			var dir := Vector3(sx * cos(a), sin(a), 0.22)
			_blade(w, root + Vector3(0, -0.04 * bi, 0.02 * bi), dir, bd[1], bd[2], 0.45)
			if bi == 0:
				tip_pos = root + dir.normalized() * float(bd[1])
		var tip := _node(w, tip_pos)
		wings.append(w)
		wingtips.append(tip)


func _build_arm(side: String) -> void:
	var sx := -1.0 if side == "L" else 1.0
	var sh := _node(torso, Vector3(0.84 * sx, 0.92, 0.02))
	# Shoulder joint (frame), pauldron (armour), gold trim and horn.
	_seg(sh, Vector3(-0.12 * sx, 0, 0), Vector3(0.12 * sx, 0, 0), 0.26, 0.26, 0.26, 0.26, hs_frame, 0.07, 1.0)
	_plate(sh, _qy(-0.17, 0.48, 0.52, Vector3(0.13 * sx, 0, 0)), _qy(0.18, 0.38, 0.46, Vector3(0.07 * sx, 0, 0)), hs_armor, 0.04)
	_plate(sh, _qy(0.18, 0.38, 0.46, Vector3(0.07 * sx, 0, 0)), _qy(0.27, 0.2, 0.3, Vector3(0.02 * sx, 0, 0)), hs_armor, 0.03)
	_plate(sh, _qy(-0.22, 0.5, 0.54, Vector3(0.14 * sx, 0, 0)), _qy(-0.16, 0.5, 0.54, Vector3(0.14 * sx, 0, 0)), hs_gold, 0.012)
	_spike(sh, Vector3(0.1 * sx, 0.2, 0.05), Vector3(0.45 * sx, 0.95, 0.16), 0.08, hs_gold)
	_decal(sh, "07", Vector3(0.381 * sx, 0.0, 0.0), sx * PI * 0.5, 0.004, 48)
	# Upper arm: frame bone with an armour shell on the outside only, piston in front.
	_seg(sh, Vector3(0, -0.12, 0), Vector3(0, -0.8, 0), 0.16, 0.17, 0.15, 0.16, hs_frame, 0.03, 1.0)
	_seg(sh, Vector3(0.08 * sx, -0.18, 0), Vector3(0.09 * sx, -0.72, 0.02), 0.1, 0.3, 0.09, 0.25, hs_armor, 0.025)
	_piston(sh, Vector3(0, -0.2, -0.11), Vector3(0, -0.72, -0.12), 0.028)
	var elbow := _node(sh, Vector3(0, -0.85, 0))
	_seg(elbow, Vector3(-0.1 * sx, 0, 0), Vector3(0.1 * sx, 0, 0), 0.22, 0.22, 0.22, 0.22, hs_frame, 0.06, 1.0)
	_spike(elbow, Vector3(0, -0.02, 0.12), Vector3(0, 0.03, 0.46), 0.06, hs_gold)
	# Forearm: the big armoured block, light strip on the outside, swept blade behind.
	_seg(elbow, Vector3(0, -0.08, 0), Vector3(0, -0.7, -0.02), 0.32, 0.34, 0.24, 0.26, hs_armor, 0.04)
	_glow(elbow, Vector3(0.166 * sx, -0.16, 0.0), Vector3(0.136 * sx, -0.56, -0.01), 0.02, 0.07)
	_plate(elbow, _qy(-0.1, 0.04, 0.14, Vector3(0.17 * sx, 0, 0.2)), _qy(-0.66, 0.03, 0.5, Vector3(0.19 * sx, 0, 0.42)), hs_silver, 0.01)
	# Fist: frame block, knuckle plate, claws.
	_seg(elbow, Vector3(0, -0.7, 0), Vector3(0, -0.95, 0), 0.24, 0.26, 0.2, 0.22, hs_frame, 0.03, 1.0)
	_seg(elbow, Vector3(0, -0.74, -0.12), Vector3(0, -0.92, -0.13), 0.24, 0.05, 0.22, 0.05, hs_armor, 0.015)
	for dx in [-0.07, 0.0, 0.07]:
		_spike(elbow, Vector3(dx, -0.93, -0.08), Vector3(dx * 1.3, -1.1, -0.15), 0.022, hs_frame)
	arm[side] = {"shoulder": sh, "elbow": elbow}
	if side == "L":
		# Rifle in the left hand, on the same line as the old gun (same muzzle point).
		_seg(elbow, Vector3(-0.22, -0.58, 0.28), Vector3(-0.22, -0.58, -0.82), 0.14, 0.18, 0.14, 0.18, hs_armor, 0.02)
		_seg(elbow, Vector3(-0.22, -0.58, -0.05), Vector3(-0.22, -0.58, -0.32), 0.17, 0.21, 0.17, 0.21, hs_gold, 0.015)
		_seg(elbow, Vector3(-0.22, -0.48, 0.1), Vector3(-0.22, -0.48, -0.5), 0.05, 0.04, 0.05, 0.04, hs_frame, 0.01, 1.0)
		_seg(elbow, Vector3(-0.22, -0.58, -0.8), Vector3(-0.22, -0.58, -1.0), 0.19, 0.24, 0.19, 0.24, hs_armor, 0.02)
		_glow(elbow, Vector3(-0.22, -0.58, -1.0), Vector3(-0.22, -0.58, -1.01), 0.12, 0.16)
		_seg(elbow, Vector3(-0.14, -0.62, 0.0), Vector3(-0.04, -0.8, 0.0), 0.06, 0.08, 0.06, 0.08, hs_frame, 0.01, 1.0)
		_gun_muzzle = _node(elbow, Vector3(-0.22, -0.58, -1.02))


func _build_leg(side: String) -> void:
	var sx := -1.0 if side == "L" else 1.0
	var hip := _node(body, Vector3(0.3 * sx, -0.55, 0.02))
	_seg(hip, Vector3(-0.12 * sx, 0, 0), Vector3(0.12 * sx, 0, 0), 0.28, 0.28, 0.28, 0.28, hs_frame, 0.07, 1.0)
	_seg(hip, Vector3(0, -0.05, 0), Vector3(0, -0.9, 0), 0.2, 0.22, 0.17, 0.18, hs_frame, 0.03, 1.0)
	_plate(hip, _qy(-0.1, 0.36, 0.3, Vector3(0.02 * sx, 0, -0.06)), _qy(-0.76, 0.26, 0.24, Vector3(0.02 * sx, 0, -0.06)), hs_armor, 0.04)
	_piston(hip, Vector3(0, -0.15, 0.14), Vector3(0, -0.8, 0.12), 0.03)
	_decal(hip, "▲ 07-%s" % side, Vector3(0.171 * sx, -0.42, -0.06), sx * PI * 0.5, 0.0022, 40)
	var knee := _node(hip, Vector3(0, -0.95, 0))
	_seg(knee, Vector3(-0.12, 0, 0), Vector3(0.12, 0, 0), 0.24, 0.24, 0.24, 0.24, hs_frame, 0.06, 1.0)
	_plate(knee, _qz(-0.12, 0.27, 0.3, Vector3(0, 0.02, 0)), _qz(-0.22, 0.18, 0.2), hs_armor, 0.03)
	_spike(knee, Vector3(0, 0.05, -0.2), Vector3(0, 0.36, -0.5), 0.07, hs_gold)
	# Shin: armoured, hazard chevrons on the front plate, calf frame and glow behind.
	_seg(knee, Vector3(0, -0.1, -0.02), Vector3(0, -0.95, 0.02), 0.3, 0.36, 0.2, 0.26, hs_armor, 0.04)
	_seg(knee, Vector3(0, -0.16, -0.21), Vector3(0, -0.5, -0.17), 0.2, 0.05, 0.18, 0.05, hs_armor, 0.012, 0.0, true)
	_seg(knee, Vector3(0, -0.2, 0.15), Vector3(0, -0.78, 0.17), 0.16, 0.12, 0.13, 0.1, hs_frame, 0.02, 1.0)
	_spike(knee, Vector3(0, -0.35, 0.2), Vector3(0, -0.1, 0.46), 0.04, hs_gold)
	var cg := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.1, 0.26, 0.04)
	cg.mesh = cb
	cg.position = Vector3(0, -0.55, 0.235)
	cg.material_override = mat_glow
	cg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cg.set_meta("no_style", true)
	knee.add_child(cg)
	calf_glows.append(cg)
	# Ankle and an insect foot: gold toe claw, heel spur.
	_seg(knee, Vector3(0, -0.93, 0), Vector3(0, -1.08, 0.02), 0.16, 0.16, 0.15, 0.15, hs_frame, 0.03, 1.0)
	_plate(knee, _qy(-1.05, 0.2, 0.4, Vector3(0, 0, 0.02)), _qy(-1.25, 0.16, 0.7, Vector3(0, 0, -0.12)), hs_armor, 0.03)
	_spike(knee, Vector3(0, -1.2, -0.45), Vector3(0, -1.28, -0.76), 0.05, hs_gold)
	_spike(knee, Vector3(0, -1.15, 0.2), Vector3(0, -1.25, 0.46), 0.04, hs_armor)
	leg[side] = {"hip": hip, "knee": knee}


func _process(dt: float) -> void:
	super._process(dt)
	_set_flash(1.6 if hit_t > 0.0 else 0.0)
	# Selective ink in the palette's colour, like the rest of HAZE INK.
	var inked := Game.style == 5 and Game.ink_mode < 2
	ink.grow_amount = 0.02 if inked else 0.0
	ink.albedo_color = StyleDirector.PALETTES[Game.palette]["ink"] if inked else Color(0.03, 0.03, 0.05)
