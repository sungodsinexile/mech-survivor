class_name SpeedRefs
extends Node3D
## Things on and beside the road that go past: joints, repair patches, lane dashes and edge posts.
## Built from any course's centre line, so every track gets them without decorating by hand.
## Looks only: no collision, nothing in the way, nothing the rivals or the race can see.
## Sliders: Esc -> Visuals -> Track speed markers. Guide: docs/SPEED_FEEL.md.
##
##   flat marks   thin quads just above the road, blended, fading out before they get too fine
##   posts        ribs on walls, short markers just outside open edges. Never on the road
##
## One mesh per CHUNK metres of road (two surfaces, two shared materials), hidden by distance.
## The same track and settings always give the same marks.

const CHUNK := 160.0
const LIFT := 0.05             # above the road, below the painted edge lines and gates
const QUIET := 10.0            # nothing this close to a hole or the end of the road
const JOINT := 0.5             # width of a joint along the road
const DASH_LEN := 7.0
const DASH_WIDTH := 0.32
const LANE := 14.0             # aimed-for lane width
const RIB_HEIGHT := 3.2
const OPEN_EVERY := 2          # open edges get every second post, so they stay open
const TIGHT := 350.0           # corner radius (m) where the outside gets twice the posts
const BUDGET_USEC := 3000      # building time per physics tick, so changing a slider never freezes
const FLAT := preload("res://shaders/fx/speed_marks.gdshader")
const POST := preload("res://shaders/fx/speed_posts.gdshader")
## Settings that change the shapes. The rest only change what the shaders draw.
const SHAPE_KEYS := ["refs_seam_gap", "refs_lane_gap", "refs_posts", "refs_post_gap", "refs_post_offset"]

var course: Course
var ready_to_race := false     ## all chunks built
var stats := {"joints": 0, "patches": 0, "dashes": 0, "posts": 0, "skipped": 0, "triangles": 0, "chunks": 0, "usec": 0}
var post_feet := PackedVector3Array()      # for tests
var mark_points := PackedVector3Array()    # one per flat mark, for tests
var post_s := PackedFloat32Array()         # and how far along the course each one is
var mark_s := PackedFloat32Array()
var digest := 0

var _flat := ShaderMaterial.new()
var _post := ShaderMaterial.new()
var _seen_from := Vector3.INF
var _rushing := 0.0
var _next := -1                # chunk to build next, -1 = none
var _wait := 2                 # physics ticks until the course's collision can be asked about
var _shape := []
var _look := Vector2i(-1, -1)
var _step := 4.0               # metres between course samples
var _closed := true
var _checks := false           # does this course have scenery to keep clear of?
var _rails := PackedVector3Array()

# The mesh being built.
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _c := PackedColorArray()
var _pv := PackedVector3Array()
var _pn := PackedVector3Array()
var _pc := PackedColorArray()


func _init(on: Course = null) -> void:
	course = on


func _ready() -> void:
	name = "SpeedRefs"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_flat.shader = FLAT
	_flat.render_priority = -100     # after the ink, before dust and flames
	_post.shader = POST
	# A freeform world has a guide lane but no road under it, so there is nothing to mark.
	if course == null or course is FreeformCourse or course.n < 8:
		set_physics_process(false)
		set_process(false)
		ready_to_race = true
		return
	var authored := course as AuthoredCourse
	_closed = authored.data.closed if authored != null else course.finish_s < 0.0
	_step = course.length / (course.n if _closed else course.n - 1)
	_checks = authored != null or course.gap1 > course.gap0     # the proving ground has rocks and a mesa
	for rail in course.grind_rails:
		var along := 0.0
		while along <= rail.length_m():
			_rails.append(rail.point_at(along))
			along += 6.0
	Game.fx_settings.changed.connect(_settings_changed)
	_settings_changed()


func _settings_changed() -> void:
	var fx := Game.fx_settings
	visible = fx.on("refs")
	_flat.set_shader_parameter("joint_strength", fx.number("refs_seams"))
	_flat.set_shader_parameter("patch_strength", fx.number("refs_patches"))
	_flat.set_shader_parameter("dash_strength", fx.number("refs_lanes"))
	var draw := fx.number("refs_draw")
	_flat.set_shader_parameter("far", draw)
	for child in get_children():
		(child as MeshInstance3D).visibility_range_end = draw + CHUNK * 0.5
	var shape := SHAPE_KEYS.map(func(k: String): return fx.number(k))
	if shape != _shape:
		_shape = shape
		_wait = maxi(_wait, 12) if ready_to_race else _wait     # let a dragged slider settle
		_next = 0
		ready_to_race = false


func _process(dt: float) -> void:
	_rush(dt)
	var look := Vector2i(Game.style, Game.palette)
	if look != _look:
		_look = look
		_recolor()


## Tells the worn surfaces how fast the ground is passing, so fine contrast can fade before it flickers.
func _rush(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or dt <= 0.0:
		return
	var moved := cam.global_position.distance_to(_seen_from)
	_seen_from = cam.global_position
	if moved < 40.0:     # further than that is a restart or a cut, not driving
		_rushing = lerpf(_rushing, smoothstep(35.0, 111.0, moved / dt), 1.0 - exp(-4.0 * dt))
	RenderingServer.global_shader_parameter_set("road_rush", _rushing)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("road_rush", 0.0)


## Colours come from the palette, so marks belong to the road in every one of them.
func _recolor() -> void:
	var dark := Color(0.2, 0.17, 0.16)
	var paint := Color(0.95, 0.92, 0.84)
	var body := Color(0.3, 0.31, 0.34)
	var cap := Color(1.0, 0.75, 0.3)
	var glare := 0.0
	if Game.style == Game.STYLE_HAZE_INK:
		var p: Dictionary = StyleDirector.PALETTES[Game.palette]
		dark = (p["ink"] as Color).lerp(p["dark_low"], 0.25)
		body = p["steel"]
		cap = p["light"]
		paint = p["paint"]
		var road: Color = (p["sand"] as Color).lerp(p["rock_low"], 0.3) * 0.86
		# The palest roads render close to white: paint vanishes on them, and dark marks wash out.
		glare = smoothstep(0.62, 0.74, road.get_luminance())
		if road.get_luminance() > 0.66:
			paint = dark
	_flat.set_shader_parameter("dark", dark)
	_flat.set_shader_parameter("lift", 1.0 + glare)
	_flat.set_shader_parameter("paint", paint)
	_post.set_shader_parameter("body", body)
	_post.set_shader_parameter("cap", cap)


func _physics_process(_dt: float) -> void:
	if _next < 0 or not visible:
		return
	if _wait > 0:
		_wait -= 1
		return
	var began := Time.get_ticks_usec()
	if _next == 0:
		for child in get_children():
			child.queue_free()
			remove_child(child)
		stats = {"joints": 0, "patches": 0, "dashes": 0, "posts": 0, "skipped": 0, "triangles": 0, "chunks": 0, "usec": 0}
		post_feet.clear()
		mark_points.clear()
		post_s.clear()
		mark_s.clear()
		digest = 0
	var last := ceili(course.length / CHUNK)
	while _next < last and Time.get_ticks_usec() - began < BUDGET_USEC:
		_build(_next)
		_next += 1
	stats["usec"] += Time.get_ticks_usec() - began
	if _next >= last:
		_next = -1
		ready_to_race = true
		print("[speed markers] %s" % stats)


# ------------------------------------------------------------------ reading the course
func _wrap(i: int) -> int:
	return posmod(i, course.n) if _closed else clampi(i, 0, course.n - 1)


## A point on the road, `lat` metres right of the middle. The drawn road is straight between samples.
func _at(s: float, lat: float) -> Vector3:
	var f := s / _step
	var i := floori(f)
	var a := _wrap(i)
	var b := _wrap(i + 1)
	return (course.pos[a] + course.right[a] * lat).lerp(course.pos[b] + course.right[b] * lat, f - i)


func _i(s: float) -> int:
	return _wrap(floori(s / _step))


## Is there plain road at this sample?
func _road(i: int) -> bool:
	if course is AuthoredCourse:
		return not (course as AuthoredCourse).data.has_no_road(i)
	if course is DescentCourse:
		var d := course as DescentCourse
		return d.piece[i] != -1 and not DescentCourse.SECTIONS[d.section_of[i]].has("moguls")
	return not course.in_gap(course.s_of[i])


## Has the road here got a surface of its own? Those draw their own joints and markings.
func _dressed(s: float) -> bool:
	return course is AuthoredCourse and (course as AuthoredCourse).data.surface_of(_i(s)) != null


func _clear_road(from: float, to: float) -> bool:
	if not _closed and (from < QUIET or to > course.length - QUIET):
		return false
	var i := floori((from - QUIET) / _step)
	while i <= ceili((to + QUIET) / _step):
		if not _road(_wrap(i)):
			return false
		i += 1
	return true


## Signed bend, 1/m. Positive turns right.
func _bend(s: float) -> float:
	var a := course.tangents[_i(s - 12.0)]
	var b := course.tangents[_i(s + 12.0)]
	return Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) / 24.0


func _wall(i: int, side: float) -> float:
	return course.top_l[i] if side < 0.0 else course.top_r[i]


## Is the bare road what you would see here, or has something been placed on it?
func _bare(at: Vector3, up: Vector3) -> bool:
	if not _checks:
		return true
	var q := PhysicsRayQueryParameters3D.create(at + up * 2.5, at - up * 0.6, Game.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and (hit["position"] as Vector3).distance_to(at) < 0.12


# ------------------------------------------------------------------ building
func _build(chunk: int) -> void:
	var s0 := chunk * CHUNK
	var s1 := minf(s0 + CHUNK, course.length)
	_joints(s0, s1)
	_patches(s0, s1, chunk)
	_dashes(s0, s1)
	_posts(s0, s1)
	if _v.is_empty() and _pv.is_empty():
		return
	# Around the chunk's own middle: big tracks run out of decimals far from the origin.
	var origin := _at((s0 + s1) * 0.5, 0.0)
	var mesh := ArrayMesh.new()
	digest = hash([digest, _v, _pv])
	if not _v.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _moved(_v, origin)
		arr[Mesh.ARRAY_NORMAL] = _n
		arr[Mesh.ARRAY_TEX_UV] = _uv
		arr[Mesh.ARRAY_COLOR] = _c
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _flat)
	if not _pv.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _moved(_pv, origin)
		arr[Mesh.ARRAY_NORMAL] = _pn
		arr[Mesh.ARRAY_COLOR] = _pc
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _post)
	var mi := MeshInstance3D.new()
	mi.name = "Chunk%d" % chunk
	mi.set_meta("no_style", true)
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = Game.fx_settings.number("refs_draw") + CHUNK * 0.5
	mi.position = origin
	add_child(mi)
	stats["triangles"] += floori((_v.size() + _pv.size()) / 3.0)
	stats["chunks"] += 1
	for a in [_v, _n, _uv, _c, _pv, _pn, _pc]:
		a.clear()


func _moved(points: PackedVector3Array, origin: Vector3) -> PackedVector3Array:
	return Transform3D(Basis.IDENTITY, -origin) * points


## Stations of a repeating mark inside [s0, s1). On a circuit the spacing is nudged to fit the lap.
func _stations(s0: float, s1: float, gap: float, shift := 0.0) -> PackedFloat32Array:
	if _closed:
		gap = course.length / maxf(1.0, roundf(course.length / gap))
	var out := PackedFloat32Array()
	var k := ceili((s0 - shift) / gap - 0.0001)
	while k * gap + shift < s1 - 0.001:
		out.append(k * gap + shift)
		k += 1
	return out


## A quad lying on the road. uv runs past 1 by `grow`: the shader keeps the mark itself inside 1 and
## uses the rest to soften it, so thin marks melt away in the distance and don't crawl.
func _mark(a0: Vector3, a1: Vector3, b1: Vector3, b0: Vector3, up: Vector3, uv0: Vector2, uv1: Vector2, color: Color) -> void:
	var lift := up * LIFT
	for corner: Array in [[a0, uv0.x, uv0.y], [b0, uv0.x, uv1.y], [b1, uv1.x, uv1.y], [a0, uv0.x, uv0.y], [b1, uv1.x, uv1.y], [a1, uv1.x, uv0.y]]:
		_v.append((corner[0] as Vector3) + lift)
		_n.append(up)
		_uv.append(Vector2(corner[1], corner[2]))
		_c.append(color)


## Expansion joints: straight across, from edge line to edge line.
func _joints(s0: float, s1: float) -> void:
	const GROW := 3.0
	var half := JOINT * 0.5 * GROW
	for s in _stations(s0, s1, Game.fx_settings.number("refs_seam_gap")):
		if _dressed(s) or not _clear_road(s - half, s + half):
			stats["skipped"] += 1
			continue
		var up := course.upv[_i(s)]
		var reach := course.width[_i(s)] * 0.5 - 2.9
		# In one piece on a bare road. In slabs where scenery may cover part of it.
		var pieces := ceili(reach / 3.0) if _checks else 1
		var laid := false
		for k in pieces:
			var l0 := lerpf(-reach, reach, float(k) / pieces)
			var l1 := lerpf(-reach, reach, float(k + 1) / pieces)
			var mid := _at(s, (l0 + l1) * 0.5)
			if not _bare(mid, up):
				continue
			_mark(_at(s - half, l0), _at(s - half, l1), _at(s + half, l1), _at(s + half, l0), up, Vector2(0, -GROW), Vector2(0, GROW), Color(0.0, 0, 0))
			mark_points.append(mid)
			mark_s.append(s)
			laid = true
		stats["joints"] += int(laid)


## Tar and new concrete, scattered. An even beat alone turns into a pulse; these break it.
func _patches(s0: float, s1: float, chunk: int) -> void:
	const GROW := 1.3
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([roundi(course.length * 10.0), chunk])
	for k in 5:
		var s := lerpf(s0, s1, (k + rng.randf()) / 5.0)
		var along := rng.randf_range(1.5, 4.5)
		var across := rng.randf_range(0.8, 2.4)
		var lat := rng.randf_range(-1.0, 1.0) * (course.width[_i(s)] * 0.5 - 5.5)
		var shade := rng.randf_range(0.5, 1.0)
		if _dressed(s) or not _clear_road(s - along, s + along) or not _bare(_at(s, lat), course.upv[_i(s)]):
			stats["skipped"] += 1
			continue
		_strip(s - along * GROW, s + along * GROW, lat, across * GROW, Vector2(GROW, GROW), Color(0.5, shade, 0))
		mark_points.append(_at(s, lat))
		mark_s.append(s)
		stats["patches"] += 1


func _dashes(s0: float, s1: float) -> void:
	const GROW := 2.5
	for s in _stations(s0, s1, Game.fx_settings.number("refs_lane_gap"), 5.0):
		if _dressed(s) or not _clear_road(s, s + DASH_LEN):
			stats["skipped"] += 1
			continue
		var width := course.width[_i(s)]
		var lanes := maxi(2, roundi(width / LANE))
		for k in range(1, lanes):
			var lat := (float(k) / lanes - 0.5) * width
			var mid := _at(s + DASH_LEN * 0.5, lat)
			if not _bare(mid, course.upv[_i(s)]):
				continue
			_strip(s, s + DASH_LEN, lat, DASH_WIDTH * 0.5 * GROW, Vector2(GROW, 1.05), Color(1.0, 0, 0))
			mark_points.append(mid)
			mark_s.append(s)
			stats["dashes"] += 1


## A mark running along the road, in short lengths so it follows dips and crests.
func _strip(from: float, to: float, lat: float, half: float, grow: Vector2, color: Color) -> void:
	var pieces := maxi(1, ceili((to - from) / 2.4))
	for k in pieces:
		var a := float(k) / pieces
		var b := float(k + 1) / pieces
		var sa := lerpf(from, to, a)
		var sb := lerpf(from, to, b)
		_mark(_at(sa, lat - half), _at(sa, lat + half), _at(sb, lat + half), _at(sb, lat - half), course.upv[_i((sa + sb) * 0.5)],
			Vector2(-grow.x, lerpf(-grow.y, grow.y, a)), Vector2(grow.x, lerpf(-grow.y, grow.y, b)), color)


## Left and right are half a step apart: two sides level with each other read as a row of gates.
func _posts(s0: float, s1: float) -> void:
	var fx := Game.fx_settings
	var size := fx.number("refs_posts")
	if size <= 0.0:
		return
	var gap := fx.number("refs_post_gap")
	var half_gap := gap * 0.5
	for side: float in [-1.0, 1.0]:
		var shift := 0.0 if side < 0.0 else half_gap * 0.5
		var stations := _stations(s0, s1, half_gap, shift)
		for s in stations:
			var i := _i(s)
			var step := roundi((s - shift) / half_gap)
			var outside := -_bend(s) * side * TIGHT > 1.0
			var open := _wall(i, side) <= 0.01
			if not outside and step % (2 * OPEN_EVERY if open else 2) != 0:
				continue
			if open:
				_marker(s, i, side, size, fx.number("refs_post_offset"))
			else:
				_rib(s, i, side, size)


func _rib(s: float, i: int, side: float, size: float) -> void:
	var foot := _at(s, side * course.width[i] * 0.5)
	var out := Vector3(course.right[i].x, 0, course.right[i].z).normalized() * side
	var tall := minf(_wall(i, side), RIB_HEIGHT * size)
	if tall < 0.6 or not _clear_road(s - 0.5, s + 0.5) or _taken(foot - out * 0.9 + Vector3.UP * 1.2) or _by_rail(foot):
		stats["skipped"] += 1
		return
	var marker_basis := Basis(out, Vector3.UP, out.cross(Vector3.UP))
	# Reaches back into the wall, so a leaning rock face doesn't leave it hanging.
	_box(foot + out * 0.2 + Vector3.UP * tall * 0.5, Vector3(0.7, tall, 0.45 * size), marker_basis, 0.0)
	_box(foot + out * 0.17 + Vector3.UP * (tall - 0.3), Vector3(0.7, 0.34, 0.5 * size), marker_basis, 1.0)
	post_feet.append(foot)
	post_s.append(s)
	stats["posts"] += 1


func _marker(s: float, i: int, side: float, size: float, offset: float) -> void:
	var out := Vector3(course.right[i].x, 0, course.right[i].z).normalized() * side
	var edge := _at(s, side * course.width[i] * 0.5)
	var foot := edge + course.right[i] * side * offset
	if not _clear_road(s - 0.5, s + 0.5) or _taken(foot + Vector3.UP * 1.2) or _by_rail(foot) or _ground_beyond(foot + out * 1.5):
		stats["skipped"] += 1
		return
	var marker_basis := Basis(out, Vector3.UP, out.cross(Vector3.UP))
	# An arm from the slab's edge holds it up, since there may be nothing below.
	_box(edge + (foot - edge) * 0.5 - Vector3.UP * 0.12, Vector3(offset + 0.24, 0.16, 0.24), marker_basis, 0.0)
	_box(foot + Vector3.UP * 0.6 * size, Vector3(0.2, 1.2 * size, 0.26), marker_basis, 0.0)
	_box(foot + Vector3.UP * 1.05 * size, Vector3(0.24, 0.26 * size, 0.3), marker_basis, 1.0)
	post_feet.append(foot)
	post_s.append(s)
	stats["posts"] += 1


## Something solid here already? Then leave it to whoever placed it.
func _taken(at: Vector3) -> bool:
	if not _checks:
		return false
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.4, 0.8)
	q.shape = box
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = Game.LAYER_WORLD
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Ground level with the road past an open edge is another way to go. A post would fence it off.
func _ground_beyond(at: Vector3) -> bool:
	if not _checks:
		return false
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 3.0, Game.LAYER_WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _by_rail(at: Vector3) -> bool:
	for p in _rails:
		if p.distance_squared_to(at) < 5.0 * 5.0:
			return true
	return false


## Five faces: nobody sees the bottom. `kind` 0 = body, 1 = reflector.
func _box(center: Vector3, size: Vector3, box_basis: Basis, kind: float) -> void:
	var x := box_basis.x * size.x * 0.5
	var y := box_basis.y * size.y * 0.5
	var z := box_basis.z * size.z * 0.5
	for f: Array in [[x, y, z], [-x, z, y], [z, x, y], [-z, y, x], [y, z, x]]:
		var o: Vector3 = center + f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var normal := (f[0] as Vector3).normalized()
		if u.cross(w).dot(normal) > 0.0:       # front faces wind clockwise
			var t := u
			u = w
			w = t
		for p: Vector3 in [o - u - w, o + u - w, o + u + w, o - u - w, o + u + w, o - u + w]:
			_pv.append(p)
			_pn.append(normal)
			_pc.append(Color(kind, 0, 0))
