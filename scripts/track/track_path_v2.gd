@tool
class_name TrackPathV2
extends RefCounted
## Horizontal alignment and the elevation/cross-section profiles are calculated
## independently. Dense reference samples are resampled by true 3D arc length.
const REFERENCE_STEP := 0.75
const MAX_SAMPLES := 60000 # operational memory bound, not a design guideline

static func flat(p: Vector3) -> Vector3:
	return Vector3(p.x, 0, p.z)

static func horizontal(points: Array[TrackPoint], i: int, t: float, closed: bool) -> Vector3:
	var m := points.size()
	var p := points[i]
	var q := points[(i+1)%m]
	var a := flat(p.position)
	var b := flat(q.position)
	match p.segment_mode:
		1, 4: return a.lerp(b,t)
		2:
			var angle := deg_to_rad(p.arc_angle_deg)
			if absf(angle) < 0.0001: return a.lerp(b,t)
			var center := (a+b)*0.5 + Vector3.UP.cross(b-a)*0.5/tan(angle*0.5)
			return center+(a-center).rotated(Vector3.UP,angle*t)
		3:
			return a.bezier_interpolate(a+Vector3(p.outgoing_handle.x,0,p.outgoing_handle.y),b+Vector3(q.incoming_handle.x,0,q.incoming_handle.y),b,t)
	var before := flat(points[posmod(i-1,m)].position) if closed or i>0 else a*2-b
	var after := flat(points[(i+2)%m].position) if closed or i+2<m else b*2-a
	return TrackGeometry._curve(before,a,b,after,t)

static func stations(points: Array[TrackPoint], closed: bool) -> Array:
	var count := points.size() if closed else points.size()-1
	var result := []
	var budget := 0
	for i in count:
		var p := points[i]
		var q := points[(i+1)%points.size()]
		var approx := flat(p.position).distance_to(flat(q.position))
		if p.segment_mode==2 and absf(p.arc_angle_deg)>0.01:
			var angle := absf(deg_to_rad(p.arc_angle_deg))
			approx *= angle/(2.0*sin(angle*0.5))
		elif p.segment_mode==3:
			approx += 2.0*(p.outgoing_handle.length()+q.incoming_handle.length())
		if not is_finite(approx) or approx > MAX_SAMPLES*0.5: return []
		var steps := maxi(16,ceili(approx/0.5))
		budget += steps
		if budget > MAX_SAMPLES: return []
		var samples := PackedVector3Array()
		var distance := PackedFloat64Array([0.0])
		for j in range(steps+1):
			var v := horizontal(points,i,float(j)/steps,closed)
			if j>0: distance.append(distance[-1]+v.distance_to(samples[-1]))
			samples.append(v)
		result.append({"points":samples,"s":distance,"length":distance[-1]})
	return result

## Replaces the road either side of a kinked join with a curve, so moving a point never folds the
## road. The road then passes slightly inside that point. Joins that already line up are untouched.
static func _round_joins(points: Array[TrackPoint], segments: Array, closed: bool) -> void:
	var count := segments.size()
	var heads := {}   # segment -> [samples dropped at its start, replacement samples]
	var tails := {}   # segment -> [samples kept up to, replacement samples]
	for i in range(0 if closed else 1,count):
		var before := posmod(i-1,count)
		if points[i].segment_mode==TrackPoint.SHAPE_GAP or points[before].segment_mode==TrackPoint.SHAPE_GAP: continue
		var incoming: PackedVector3Array = segments[before].points
		var outgoing: PackedVector3Array = segments[i].points
		var kink := (incoming[-1]-incoming[-2]).angle_to(outgoing[1]-outgoing[0])
		if kink<deg_to_rad(1.0): continue
		var radius := maxf(60.0,points[i].road_width)
		var room := 0.45*minf(segments[before].length,segments[i].length)
		var cut := minf(radius*tan(minf(kink,deg_to_rad(150.0))*0.5),room)
		var a := incoming.size()-1
		while a>1 and segments[before].length-segments[before].s[a]<cut: a-=1
		var b := 0
		while b<outgoing.size()-2 and segments[i].s[b]<cut: b+=1
		var start := incoming[a]
		var finish := outgoing[b]
		var leaving := (incoming[a]-incoming[a-1]).normalized()
		var arriving := (outgoing[b+1]-outgoing[b]).normalized()
		var angle := clampf(leaving.angle_to(arriving),0.01,3.0)
		# Handle length that makes a cubic follow a circular arc of this angle and chord.
		var reach := start.distance_to(finish)*2.0/3.0*tan(angle*0.25)/sin(angle*0.5)
		var steps := maxi(8,ceili(cut/0.5))
		var first_half := PackedVector3Array()
		var second_half := PackedVector3Array()
		for j in range(1,2*steps):
			var p := start.bezier_interpolate(start+leaving*reach,finish-arriving*reach,finish,float(j)/(2*steps))
			if j<=steps: first_half.append(p)
			if j>=steps: second_half.append(p)
		tails[before]=[a,first_half]
		heads[i]=[b,second_half]
	for i in count:
		if not heads.has(i) and not tails.has(i): continue
		var original: PackedVector3Array = segments[i].points
		var first: int = heads[i][0] if heads.has(i) else 0
		var last: int = tails[i][0] if tails.has(i) else original.size()-1
		var samples := PackedVector3Array()
		if heads.has(i): samples.append_array(heads[i][1])
		samples.append_array(original.slice(first,last+1))
		if tails.has(i): samples.append_array(tails[i][1])
		var distance := PackedFloat64Array([0.0])
		for j in range(1,samples.size()): distance.append(distance[-1]+samples[j].distance_to(samples[j-1]))
		segments[i]={"points":samples,"s":distance,"length":distance[-1]}

static func grade(points: Array[TrackPoint], segments: Array, i: int, closed: bool) -> float:
	if points[i].custom_grade: return points[i].grade_percent/100.0
	var m := points.size()
	# A lip or a landing only follows the road on its own side of the gap.
	var before := posmod(i-1,m)
	var gap_after := (closed or i<m-1) and points[i].segment_mode==TrackPoint.SHAPE_GAP
	var gap_before := (closed or i>0) and points[before].segment_mode==TrackPoint.SHAPE_GAP
	if gap_after and (gap_before or (not closed and i==0)) or gap_before and not closed and i==m-1: return 0.0
	if gap_after: return (points[i].position.y-points[before].position.y)/maxf(0.001,segments[before].length)
	if gap_before: return (points[(i+1)%m].position.y-points[i].position.y)/maxf(0.001,segments[i].length)
	if not closed and i==0: return (points[1].position.y-points[0].position.y)/maxf(0.001,segments[0].length)
	if not closed and i==m-1: return (points[i].position.y-points[i-1].position.y)/maxf(0.001,segments[i-1].length)
	var prev := (i+m-1)%m
	var a := (points[i].position.y-points[prev].position.y)/maxf(0.001,segments[prev].length)
	var b := (points[(i+1)%m].position.y-points[i].position.y)/maxf(0.001,segments[i].length)
	# Harmonic mean prevents unrequested overshoot at crests/valleys.
	return 2.0*a*b/(a+b) if a*b>0.0 else 0.0

static func compile(points: Array[TrackPoint], g: TrackGeometry) -> void:
	var segments := stations(points,g.closed)
	if segments.is_empty():
		g.errors.append("V2 alignment exceeds compiler sample budget; split this experiment.")
		return
	if g.round_sharp_joins: _round_joins(points,segments,g.closed)
	# Warn about deliberately sharp joins rather than silently changing an
	# exact arc/straight to make the current movement controller comfortable.
	for i in range(0 if g.closed else 1,segments.size()):
		if points[i].segment_mode==TrackPoint.SHAPE_GAP or points[posmod(i-1,segments.size())].segment_mode==TrackPoint.SHAPE_GAP: continue
		var incoming:PackedVector3Array=segments[posmod(i-1,segments.size())].points
		var outgoing:PackedVector3Array=segments[i].points
		var turn:float=(incoming[-1]-incoming[-2]).angle_to(outgoing[1]-outgoing[0])
		if turn>deg_to_rad(5.0):
			g.report("Sharp horizontal join %.1f° at %s. Match tangents for a smooth transition." % [rad_to_deg(turn),points[i].name],false,[str(points[i].name)])
	var dense := PackedVector3Array()
	var props: Array[Vector4] = []
	var source := PackedInt32Array()
	var acc := PackedFloat64Array([0.0])
	for i in segments.size():
		var seg: Dictionary = segments[i]
		var p := points[i]
		var q := points[(i+1)%points.size()]
		var span: float = seg.length
		if span < 0.01:
			g.report("Horizontal segment collapses.",true,[str(p.name),str(q.name)])
			return
		if p.is_open() and p.position.y-q.position.y>span*LaneFloor.STEEPEST:
			g.report("%s → %s drops %.0f m in %.0f m horizontally. Too steep for scanned driving. For a jump, mark the lip and actual landing using Gap. For a ramp, follow the deck with more horizontal run." % [p.name,q.name,p.position.y-q.position.y,span],false,[str(p.name),str(q.name)])
		var ga := grade(points,segments,i,g.closed)
		var gb := grade(points,segments,(i+1)%points.size(),g.closed)
		var samples: PackedVector3Array = seg.points
		var is_gap := p.segment_mode==TrackPoint.SHAPE_GAP
		if is_gap: g.gaps.append({"point":i,"s0":acc[-1]+(dense[-1].distance_to(Vector3(samples[0].x,p.position.y,samples[0].z)) if not dense.is_empty() else 0.0),"lip_y":p.position.y,"landing_y":q.position.y,"slope":ga})
		for j in range(samples.size() if not g.closed and i==segments.size()-1 else samples.size()-1):
			var t: float = seg.s[j]/span
			var t2 := t*t
			var t3 := t2*t
			var v := samples[j]
			v.y = (2*t3-3*t2+1)*p.position.y+(t3-2*t2+t)*span*ga+(-2*t3+3*t2)*q.position.y+(t3-t2)*span*gb
			# Over a hole, the "road" is the landing's level, as on the descent. That is what counts as
			# ground for progress, the camera and having fallen in.
			if is_gap and j>0: v.y=q.position.y
			if not v.is_finite():
				g.errors.append("Invalid vertical profile.")
				return
			if not dense.is_empty():
				# Distance over a hole is measured level, or a cliff would add its height to the lap.
				var over_hole := is_gap and j>0
				acc.append(acc[-1]+(flat(v-dense[-1]).length() if over_hole else v.distance_to(dense[-1])))
			dense.append(v)
			var blend := t2*(3-2*t) # continuous rate at profile keys
			props.append(Vector4(p.road_width,p.bank_deg,p.left_wall,p.right_wall).lerp(Vector4(q.road_width,q.bank_deg,q.left_wall,q.right_wall),blend))
			source.append(i)
	for gap in g.gaps: gap["s1"]=gap.s0+segments[gap.point].length
	var open_from := PackedFloat64Array()
	open_from.resize(segments.size())
	open_from.fill(-1.0)
	for k in source.size():
		if open_from[source[k]]<0.0: open_from[source[k]]=acc[k]
	if g.closed: acc.append(acc[-1]+dense[-1].distance_to(dense[0]))
	g.length=acc[-1]
	if not is_finite(g.length) or g.length < 2.0 or g.length/REFERENCE_STEP>MAX_SAMPLES:
		g.errors.append("Road is degenerate or exceeds compiler sample budget.")
		return
	var intervals := ceili(g.length/REFERENCE_STEP)
	g.n=intervals if g.closed else intervals+1
	for i in segments.size():
		if not points[i].is_open(): continue
		var from: float = open_from[i]
		var to: float = open_from[i+1] if i+1<segments.size() else g.length
		if not g.open_stretches.is_empty() and is_equal_approx(g.open_stretches[-1].s1,from): g.open_stretches[-1].s1=to
		else: g.open_stretches.append({"s0":from,"s1":to})
	var banks := PackedFloat32Array()
	var j := 0
	g.over_gap.resize(g.n if not g.gaps.is_empty() else 0)
	g.over_open.resize(g.n if not g.open_stretches.is_empty() else 0)
	for i in g.n:
		var s := float(i)*g.length/intervals
		for gap in g.gaps:
			if s>gap.s0+0.001 and s<gap.s1-0.001: g.over_gap[i]=1
		for open in g.open_stretches:
			if s>open.s0+0.001 and s<open.s1-0.001: g.over_open[i]=1
		while j<dense.size()-1 and j+1<acc.size()-1 and acc[j+1]<s: j+=1
		var k := (j+1)%dense.size()
		var f := clampf((s-acc[j])/maxf(0.00001,acc[j+1]-acc[j]),0,1)
		var v := props[j].lerp(props[k],f)
		g.pos.append(dense[j].lerp(dense[k],f))
		g.distances.append(s)
		g.source_segments.append(source[j])
		g.widths.append(v.x)
		banks.append(v.y)
		g.left_walls.append(v.z)
		g.right_walls.append(v.w)
	for i in g.n:
		var prev := posmod(i-1,g.n) if g.closed else maxi(0,i-1)
		var next := (i+1)%g.n if g.closed else mini(g.n-1,i+1)
		# Never measure direction across the edge of a hole: the lip keeps its own angle.
		if g.is_gap_sample(prev)!=g.is_gap_sample(i): prev=i
		if g.is_gap_sample(next)!=g.is_gap_sample(i): next=i
		var forward := (g.pos[next]-g.pos[prev]).normalized()
		if g.is_gap_sample(i):
			var from := points[g.source_segments[i]].position
			forward=flat(points[(g.source_segments[i]+1)%points.size()].position-from).normalized()
			banks[i]=0.0
		var r := forward.cross(Vector3.UP).normalized().rotated(forward,deg_to_rad(banks[i]))
		g.tangents.append(forward)
		g.right.append(r)
		g.up.append(r.cross(forward).normalized())
