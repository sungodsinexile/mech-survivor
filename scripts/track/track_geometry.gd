@tool
class_name TrackGeometry
extends RefCounted
## Pure authoring compiler: identical samples, mesh and blocker transforms for editor and race.
const STEP := 4.0
const VERSION := 1
var pos := PackedVector3Array()
var tan := PackedVector3Array()
var right := PackedVector3Array()
var up := PackedVector3Array()
var widths := PackedFloat32Array()
var left_walls := PackedFloat32Array()
var right_walls := PackedFloat32Array()
var distances := PackedFloat32Array()
var length := 0.0
var n := 0
var start_s := 0.0
var checkpoints := PackedFloat32Array()
var section_start := -1.0
var section_end := -1.0
var blockers: Array[Dictionary] = []
var errors: Array[String] = []
var warnings: Array[String] = []
var fingerprint := ""

static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	# Centripetal Catmull-Rom, including the closing segment.
	var t1 := maxf(sqrt(a.distance_to(b)), 0.001)
	var t2 := t1 + maxf(sqrt(b.distance_to(c)), 0.001)
	var t3 := t2 + maxf(sqrt(c.distance_to(d)), 0.001)
	var u := lerpf(t1, t2, t)
	var a1 := a.lerp(b, u / t1)
	var a2 := b.lerp(c, (u-t1)/(t2-t1))
	var a3 := c.lerp(d, (u-t2)/(t3-t2))
	return a1.lerp(a2, u/t2).lerp(a2.lerp(a3,(u-t1)/(t3-t1)),t)

func compile(layout: Node) -> void:
	var points: Array[TrackPoint] = []
	var marks: Array[TrackMarker] = []
	var bs: Array[TrackBlocker] = []
	var source := [VERSION, layout.get("checkpoint_spacing")]
	for child in layout.get_children():
		if child is TrackPoint:
			points.append(child)
			source.append([child.position, child.road_width, child.bank_deg, child.left_wall, child.right_wall])
		elif child is TrackBlocker:
			bs.append(child)
			source.append([child.transform, child.shape, child.size])
		elif child is TrackMarker:
			marks.append(child)
			source.append([child.position, child.kind])
	fingerprint = var_to_str(source).sha256_text().substr(0, 20)
	if points.size() < 4 or points.size() > 160:
		errors.append("Use 4–160 ordered road points.")
		return
	for i in points.size():
		var p := points[i]
		if not p.position.is_finite() or p.position.distance_to(points[(i+1)%points.size()].position) < 12.0:
			errors.append("Road point %s: adjacent points must be at least 12 m apart." % p.name)
		if not is_finite(p.road_width) or p.road_width < 18.0 or p.road_width > 160.0 or not is_finite(p.bank_deg) or absf(p.bank_deg) > 15.0 or not is_finite(p.left_wall) or not is_finite(p.right_wall) or minf(p.left_wall,p.right_wall) < 0.0 or maxf(p.left_wall,p.right_wall) > 40.0:
			errors.append("Invalid width/bank/wall at %s." % p.name)
	if not errors.is_empty():
		return
	var dense := PackedVector3Array()
	var props: Array[Vector4] = []
	var acc := PackedFloat32Array([0.0])
	var m := points.size()
	for i in m:
		var p := points[i]
		var q := points[(i+1)%m]
		var steps := clampi(ceili(p.position.distance_to(q.position)/2.0), 12, 2000)
		for j in steps:
			var t := float(j)/steps
			dense.append(_curve(points[posmod(i-1,m)].position,p.position,q.position,points[(i+2)%m].position,t))
			props.append(Vector4(p.road_width,p.bank_deg,p.left_wall,p.right_wall).lerp(Vector4(q.road_width,q.bank_deg,q.left_wall,q.right_wall),t))
	for i in dense.size():
		acc.append(acc[-1]+dense[i].distance_to(dense[(i+1)%dense.size()]))
	length = acc[-1]
	if length < 300.0 or length > 12000.0:
		errors.append("Loop length must be 300–12000 m.")
		return
	n = ceili(length/STEP)
	var j := 0
	var banks := PackedFloat32Array()
	for i in n:
		var s := float(i)*length/n
		while j < dense.size()-1 and acc[j+1] < s:
			j += 1
		var f := (s-acc[j])/maxf(0.001,acc[j+1]-acc[j])
		var v := props[j].lerp(props[(j+1)%dense.size()],f)
		pos.append(dense[j].lerp(dense[(j+1)%dense.size()],f))
		distances.append(s)
		widths.append(v.x)
		banks.append(v.y)
		left_walls.append(v.z)
		right_walls.append(v.w)
	for i in n:
		var f := (pos[(i+1)%n]-pos[posmod(i-1,n)]).normalized()
		var r := f.cross(Vector3.UP).normalized().rotated(f,deg_to_rad(banks[i]))
		tan.append(f)
		right.append(r)
		up.append(r.cross(f).normalized())
	_validate_road()
	if not errors.is_empty():
		return
	# Single start marker; otherwise start at the first point. Explicit checkpoints
	# replace automatic spacing, and are ordered by forward distance from start.
	var starts := 0
	for mark in marks:
		var s := nearest(mark.position)
		if mark.position.distance_to(pos[idx(s)]) > widths[idx(s)]*0.5+5.0 or absf((mark.position-pos[idx(s)]).dot(up[idx(s)]))>8.0:
			errors.append("%s is not on/near the road." % mark.name)
		match mark.kind:
			0:
				start_s = s
				starts += 1
			1: checkpoints.append(s)
			2:
				if section_start >= 0.0: errors.append("Use one section start.")
				section_start = s
			3:
				if section_end >= 0.0: errors.append("Use one section end.")
				section_end = s
	if starts > 1: errors.append("Use only one start/finish marker.")
	var automatic := checkpoints.is_empty()
	if automatic:
		var spacing := float(layout.get("checkpoint_spacing"))
		if not is_finite(spacing) or spacing < 60.0 or spacing > 250.0:
			errors.append("Checkpoint spacing must be 60–250 m.")
			return
		var count := maxi(2, ceili(length/spacing))
		for i in range(1,count):
			checkpoints.append(distances[idx(start_s+length*i/count)])
	else:
		var ordered := Array(checkpoints)
		ordered.sort_custom(func(a,b): return fposmod(a-start_s,length)<fposmod(b-start_s,length))
		checkpoints = PackedFloat32Array(ordered)
	var prev := 0.0
	for s in checkpoints:
		var d := fposmod(s-start_s,length)
		if d-prev < 40.0 or length-d < 40.0:
			errors.append("Checkpoints must be ≥40 m apart and away from start.")
			break
		if d-prev > 300.0: warnings.append("Checkpoint gap exceeds 300 m.")
		prev = d
	if length-prev > 300.0: warnings.append("Final checkpoint gap exceeds 300 m.")
	if section_start >= 0.0 and section_end < 0.0: section_end = fposmod(section_start+minf(250.0,length*0.5),length)
	if section_start < 0.0 and section_end >= 0.0: errors.append("Section end needs a section start.")
	if section_start >= 0.0 and fposmod(section_end-section_start,length)<40.0: errors.append("Section needs at least 40 m.")
	for b in bs:
		if not b.position.is_finite() or not b.size.is_finite() or b.size.x < 1.0 or b.size.y < 1.0 or b.size.z < 1.0 or b.size.length() > 80.0 or not b.scale.is_equal_approx(Vector3.ONE) or absf(b.rotation.x)>0.001 or absf(b.rotation.z)>0.001 or b.shape not in [0,1]:
			errors.append("%s: use finite positive Size (1–80 m overall), yaw only, no scale." % b.name)
			continue
		var s := nearest(b.position)
		var q := idx(s)
		var lateral := (b.position-pos[q]).dot(right[q])
		var radius := maxf(b.size.x,b.size.z)*0.5 if b.shape == 1 else Vector2(b.size.x,b.size.z).length()*0.5
		if absf(lateral) > widths[q]*0.5+radius or absf((b.position-pos[q]).dot(up[q])) > 4.0:
			errors.append("%s: bottom centre must be near road surface." % b.name)
		blockers.append({"position":b.position,"basis":b.basis,"size":b.size,"shape":b.shape,"s":s,"lat":lateral,"r":radius})
		if widths[q]*0.5+absf(lateral)-radius < 9.0:
			errors.append("%s leaves no conservative 9 m passing lane." % b.name)
	if automatic:
		# Automatic suggestions move away from blockers/too-narrow reset sites.
		# Explicit checkpoint markers never move silently.
		for i in checkpoints.size():
			var nominal := checkpoints[i]
			var before := start_s if i==0 else checkpoints[i-1]
			var after := start_s if i==checkpoints.size()-1 else checkpoints[i+1]
			var found := false
			for d in range(0,41,4):
				for sign_i in [1.0,-1.0]:
					var candidate := distances[idx(nominal+d*sign_i)]
					if fposmod(candidate-before,length)<40.0 or fposmod(after-candidate,length)<40.0 or absf(delta(nominal,candidate))>44.0: continue
					if widths[idx(candidate)]>=24.0 and clear_spawn(candidate,10.0):
						checkpoints[i]=candidate
						found=true
						break
				if found: break
	for b in blockers:
		var s: float=b.s
		if not offset_clear(s,safe_offset(s,0.0)):
			errors.append("Blockers obstruct all conservative AI lanes around %.0f m." % s)
	# Validate standard full grid + every reset lane (rivals reset at +/-6 m).
	for s in [start_s+6.0,start_s+16.0,start_s+26.0]+Array(checkpoints)+[start_s]:
		if widths[idx(s)] < 24.0:
			errors.append("Start/grid and checkpoint reset zones need ≥24 m width.")
			break
		if not clear_spawn(s, 10.0):
			errors.append("Blocker too close to grid/checkpoint reset at %.0f m. Move the marker or blocker." % fposmod(s,length))
			break
	# Grid rows are staggered +/-6 m at 6,16,26 m. Tight bends or crests
	# can put rows into each other despite a locally sufficient width.
	var grid: Array[Vector3]=[]
	for placement in [[6.0,-6.0],[6.0,6.0],[16.0,0.0],[26.0,-6.0],[26.0,6.0]]:
		var q := idx(start_s+float(placement[0]))
		grid.append(pos[q]+right[q]*float(placement[1]))
	for i in grid.size():
		for other in range(i+1,grid.size()):
			if grid[i].distance_to(grid[other])<7.0:
				errors.append("Start grid rows overlap. Move start to a straighter section.")
				break
	if section_start >= 0.0 and not clear_spawn(section_start,4.0):
		errors.append("Section start intersects a blocker.")

func _validate_road() -> void:
	var buckets := {}
	for i in n:
		var q := (i+1)%n
		if absf(tan[i].y) > 0.36 or right[i].length_squared()<0.9:
			errors.append("Grade too steep around %.0f m (maximum ~39%%)." % distances[i])
			return
		for side in [-1.0,1.0]:
			if (edge(q,side)-edge(i,side)).dot(tan[i]) <= 0.05:
				errors.append("Road folds at %.0f m: widen turn radius or narrow road." % distances[i])
				return
		var key := Vector2i(floori(pos[i].x/64.0),floori(pos[i].z/64.0))
		for x in range(-3,4):
			for y in range(-3,4):
				for k in buckets.get(key+Vector2i(x,y),[]):
					var ds := absf(delta(distances[k],distances[i]))
					var margin := (widths[k]+widths[i])*0.5
					if ds > margin*1.7+16.0 and Vector2(pos[k].x-pos[i].x,pos[k].z-pos[i].z).length() < margin+3.0:
						errors.append("Road approaches/overlaps itself at %.0f and %.0f m. Branches/overpasses are not supported." % [distances[k],distances[i]])
						return
		if not buckets.has(key): buckets[key]=[]
		buckets[key].append(i)

func idx(s: float) -> int:
	return posmod(roundi(fposmod(s,length)/length*n),n)

func nearest(p: Vector3) -> float:
	var q := 0
	var best := INF
	for i in n:
		var d := p.distance_squared_to(pos[i])
		if d < best:
			best = d
			q = i
	return distances[q]

func delta(a: float,b: float) -> float:
	return fposmod(b-a+length*0.5,length)-length*0.5

func edge(i: int, side: float) -> Vector3:
	return pos[i]+right[i]*widths[i]*0.5*side

func clear_spawn(s: float, lateral_margin: float) -> bool:
	for b in blockers:
		if absf(delta(s,b.s)) < b.r+9.0 and absf(b.lat)<b.r+lateral_margin:
			return false
	return true

func safe_offset(s: float, desired: float, margin := 4.0) -> float:
	var cap := maxf(0.0,widths[idx(s)]*0.5-margin)
	var best := clampf(desired,-cap,cap)
	var best_cost := INF
	if offset_clear(s,best,margin): return best
	# Search the whole width; common obstacle data for all drivers.
	for k in range(ceili(2*cap/1.0)+1):
		var x := clampf(-cap+k,-cap,cap)
		if offset_clear(s,x,margin):
			var cost := absf(x-desired)
			if cost < best_cost:
				best=x
				best_cost=cost
	return best

func offset_clear(s: float, lateral: float, margin := 4.0) -> bool:
	for b in blockers:
		if absf(delta(s,b.s)) < b.r+8.0 and absf(lateral-b.lat)<b.r+margin:
			return false
	return true

func mesh_chunks() -> Array:
	var result := []
	for c in range(0,n,50):
		var road := KitMesh.new()
		var walls := KitMesh.new()
		var strip := KitMesh.new()
		for i in range(c,mini(c+50,n)):
			var j := (i+1)%n
			var a := edge(i,-1)
			var b := edge(i,1)
			var d := edge(j,-1)
			var e := edge(j,1)
			road.quad(a,d,e,b,pos[i]-up[i]*10)
			for side in [-1.0,1.0]:
				var ei := edge(i,side)
				var ej := edge(j,side)
				var hi := left_walls[i] if side<0 else right_walls[i]
				var hj := left_walls[j] if side<0 else right_walls[j]
				if hi>0.01 or hj>0.01:
					walls.quad(ei,ej,ej+Vector3.UP*hj,ei+Vector3.UP*hi,pos[i]-right[i]*side*10)
					walls.quad(ei,ej,ej+Vector3.UP*hj,ei+Vector3.UP*hi,pos[i]+right[i]*side*100)
				var ri: Vector3 = right[i]*side
				var rj: Vector3 = right[j]*side
				strip.quad(ei-ri*0.5+up[i]*0.06,ej-rj*0.5+up[j]*0.06,ej-rj*1.1+up[j]*0.06,ei-ri*1.1+up[i]*0.06,pos[i]-up[i]*5)
		result.append([road.commit(),walls.commit(),strip.commit()])
	return result

static func blocker_mesh(b: Dictionary) -> PrimitiveMesh:
	if b.shape == 1:
		var m := CylinderMesh.new()
		m.top_radius=maxf(b.size.x,b.size.z)*0.5
		m.bottom_radius=m.top_radius
		m.height=b.size.y
		return m
	var m := BoxMesh.new()
	m.size=b.size
	return m

static func blocker_shape(b: Dictionary) -> Shape3D:
	if b.shape == 1:
		var s := CylinderShape3D.new()
		s.radius=maxf(b.size.x,b.size.z)*0.5
		s.height=b.size.y
		return s
	var s := BoxShape3D.new()
	s.size=b.size
	return s
