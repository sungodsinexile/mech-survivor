class_name TechnicalCourse
extends Course
## Closed training circuit made of tangent straights and circular arcs.
## Coordinates are metres. Reuse Course's road, wall, start gate and race queries.
const TURN_RADIUS := 40.0
const HAIRPIN_RADIUS := 55.0
const ROAD_WIDTH := 28.0
var brake_zones: Array[float] = []
var brake_names: Array[String] = []


func _line(points: PackedVector3Array, end: Vector2, hump := false) -> void:
	var a := points[-1]
	var target := Vector3(end.x, 0.0, end.y)
	var steps := maxi(1, int(ceil(a.distance_to(target) / 2.0)))
	for i in range(1, steps + 1):
		var k := float(i) / steps
		var p := a.lerp(target, k)
		if hump:
			p.y += 12.0 * pow(sin(PI * k), 2)
		points.append(p)


func _arc(points: PackedVector3Array, origin: Vector2, radius: float, start_deg: float, end_deg: float) -> void:
	var steps := maxi(1, int(ceil(absf(deg_to_rad(end_deg - start_deg)) * radius / 2.0)))
	for i in range(1, steps + 1):
		var a := deg_to_rad(lerpf(start_deg, end_deg, float(i) / steps))
		points.append(Vector3(origin.x + radius * cos(a), 0.0, origin.y + radius * sin(a)))


func _sample() -> void:
	var dense := PackedVector3Array([Vector3.ZERO])
	_line(dense, Vector2(0, -460))
	_arc(dense, Vector2(40, -460), TURN_RADIUS, 180, 270)
	_line(dense, Vector2(400, -500))
	_arc(dense, Vector2(400, -445), HAIRPIN_RADIUS, -90, 90)
	_line(dense, Vector2(170, -390))
	_arc(dense, Vector2(170, -340), 50, -90, -180)
	_line(dense, Vector2(120, 100), true)
	_arc(dense, Vector2(70, 100), 50, 0, 90)
	_line(dense, Vector2(40, 150))
	_arc(dense, Vector2(40, 110), 40, 90, 180)
	_line(dense, Vector2.ZERO)
	_resample_dense(dense, ROAD_WIDTH)


func _resample_dense(dense: PackedVector3Array, road_w: float) -> void:
	var distances := PackedFloat32Array([0.0])
	for i in range(1, dense.size()):
		distances.append(distances[-1] + dense[i - 1].distance_to(dense[i]))
	length = distances[-1]
	n = int(length / STEP)
	var j := 0
	for i in n:
		var s := float(i) * length / n
		while j < dense.size() - 2 and distances[j + 1] < s:
			j += 1
		var k := (s - distances[j]) / maxf(0.001, distances[j + 1] - distances[j])
		pos.append(dense[j].lerp(dense[j + 1], k))
		s_of.append(s)
		width.append(road_w)
	_build_frames()


func _features() -> void:
	start_s = 30.0
	# No chasm/mesa/overpass in this focused cornering circuit.
	for entry in [[Vector3(0, 0, -460), "90 RIGHT"], [Vector3(400, 0, -500), "HAIRPIN RIGHT"], [Vector3(170, 0, -390), "LEFT"], [Vector3(120, 0, 100), "RIGHT"], [Vector3(40, 0, 150), "RIGHT"]]:
		brake_zones.append(nearest_s(entry[0]))
		brake_names.append(entry[1])
	var s := start_s + 85.0
	while s < start_s + length - 60.0:
		checkpoints.append(fposmod(s, length))
		s += 85.0


func _overpass() -> void:
	pass


func _build_extras() -> void:
	# Distance boards before each corner; no collision, no artificial speed limit.
	var marks := KitMesh.new()
	for i in brake_zones.size():
		for dist in [100.0, 50.0]:
			var s: float = brake_zones[i] - dist
			var q := idx(s)
			var marker_basis := Basis.looking_at(tangents[q], upv[q])
			marks.box(pos[q] + upv[q] * 0.1, Vector3(width[q] - 4.0, 0.1, 0.8), marker_basis)
			var board := Label3D.new()
			board.text = "%s  %dm" % [brake_names[i], int(dist)]
			board.font_size = 72
			board.pixel_size = 0.025
			board.outline_size = 10
			board.modulate = Color(1.0, 0.82, 0.37)
			add_child(board)
			board.global_position = pos[q] + right[q] * (width[q] * 0.5 - 2.0) + Vector3.UP * 7.0
			# Label front (+Z) faces the approaching pilot.
			board.global_basis = marker_basis
	_chunk_body([[marks.commit(), mat_strip, false]], "BrakeMarkers")
