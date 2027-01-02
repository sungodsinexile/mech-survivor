class_name SpeedwayCourse
extends TechnicalCourse
## High-speed comparator: 900 m straights, constant-radius 260 m sweepers,
## 48 m road; no hazards, jumps or mandatory braking zones.
func _sample() -> void:
	var dense := PackedVector3Array([Vector3.ZERO])
	_line(dense, Vector2(0, -900))
	_arc(dense, Vector2(260, -900), 260.0, 180, 360)
	_line(dense, Vector2(520, 0))
	_arc(dense, Vector2(260, 0), 260.0, 0, 180)
	_resample_dense(dense, 48.0)

func _features() -> void:
	start_s = 35.0
	var s := start_s + 125.0
	while s < start_s + length - 80.0:
		checkpoints.append(fposmod(s, length))
		s += 125.0
