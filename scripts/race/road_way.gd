extends RefCounted
## The road as seen by something driving along it in one direction. Distances always grow the way it
## is going, and right is always its right, so nothing that uses this has to know which way that is.
var course: Course
var dir := 1.0                ## 1 with the course, -1 against it

func _init(c: Course, way := 1.0) -> void:
	course = c
	dir = way

## Course station to distance this way. The same call turns it back.
func turn(s: float) -> float: return s if dir > 0.0 else course.length-s
func center(q: float) -> Vector3: return course.center(turn(q))
func forward(q: float) -> Vector3: return course.forward(turn(q))*dir
func lateral_dir(q: float) -> Vector3: return course.lateral_dir(turn(q))*dir
func road_width(q: float) -> float: return course.road_width(turn(q))
## Height of the road's own line, holes or not.
func line(q: float) -> float: return course.pos[course.idx(turn(q))].y

## How far `at` is from the middle, seen from distance `q`.
func side(at: Vector3, q: float) -> float: return (at-center(q)).dot(lateral_dir(q))

## Height of the road under one lane. NAN where the road is broken away and there is only the drop.
func floor_at(q: float, offset: float) -> float:
	var road := course as AuthoredCourse
	if road == null or road.data.version == 1 or road.ground == null: return center(q).y
	var lowest := line(q)-40.0
	for near: float in [0.0,-6.0,6.0]:
		var y := road._floor_y(turn(q),(offset+near)*dir)
		if not is_nan(y) and y > lowest: return y
	return NAN

## A point on that lane. Over a hole it carries on level with the road's own line.
func footing(q: float, offset: float) -> Vector3:
	var at := center(q)+lateral_dir(q)*offset
	var y := floor_at(q,offset)
	at.y = line(q)-6.0 if is_nan(y) else y
	return at

## Standing on the road, turned and leaning.
func place(q: float, offset: float, yaw := 0.0, roll := 0.0) -> Transform3D:
	return Transform3D(Basis.looking_at(forward(q))*Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,roll),footing(q,offset))

## True if the road hardly turns over the next stretch. Also false where swapped handles make
## the centre line double back on itself, which a racer never sees but the boss would follow.
func straight(q: float, reach: float) -> bool:
	var ahead := forward(maxf(0,q)).slide(Vector3.UP).normalized()
	for i in ceili(reach/25.0):
		if forward(maxf(0,q+25.0*(i+1))).slide(Vector3.UP).normalized().dot(ahead) < 0.985: return false
	return true
