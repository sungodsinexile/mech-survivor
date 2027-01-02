class_name RidgelineCourse
extends TechnicalCourse
## A mixed circuit: long rolling straight, broad banked sweeper, tightening
## return, short climb and 180-degree turn. All geometry is traversable road.
func _sample() -> void:
	var dense := PackedVector3Array([Vector3.ZERO])
	_line(dense, Vector2(0, -750), true)
	_arc(dense, Vector2(160, -750), 160.0, 180, 270)
	_line(dense, Vector2(550, -910))
	_arc(dense, Vector2(550, -770), 140.0, -90, 90)
	_line(dense, Vector2(300, -630))
	_arc(dense, Vector2(300, -550), 80.0, -90, -180)
	_line(dense, Vector2(220, 120), true)
	_arc(dense, Vector2(110, 120), 110.0, 0, 180)
	_line(dense, Vector2.ZERO)
	_resample_dense(dense, 38.0)
	# A sharper rolling crest on the return: smooth 24 m vertical variation.
	for i in n:
		var z := pos[i].z
		if absf(pos[i].x - 220.0) < 1.0 and z > -450.0 and z < -80.0:
			var phase := (z + 450.0) / 370.0
			pos[i].y += 24.0 * pow(sin(PI * phase), 2)
	_build_frames()

func _features() -> void:
	start_s = 35.0
	for entry in [[Vector3(0, 0, -750), "SWEEPER"], [Vector3(550, 0, -910), "LONG RIGHT"], [Vector3(300, 0, -630), "LEFT"], [Vector3(220, 0, 120), "HAIRPIN"]]:
		brake_zones.append(nearest_s(entry[0]))
		brake_names.append(entry[1])
	var s := start_s + 100.0
	while s < start_s + length - 80.0:
		checkpoints.append(fposmod(s, length))
		s += 100.0
