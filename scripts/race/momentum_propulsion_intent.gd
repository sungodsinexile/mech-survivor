extends RefCounted
## A forward hybrid gesture should be worth its ignition. Keep already paid
## forward intent on a clear straight near the ceiling; do not hold through
## a corner-speed restriction, braking, recovery, or a changing lateral intent.
## The mech remains responsible for actual thrust, resource payment and cooldown.
static func forward_intent(request: Vector2, held: bool, previous: Vector2, charged: bool, mode: String, speed: float, goal: float, ceiling: float, angle: float, demand: float, kick_dv: float) -> Vector2:
	if not charged: return Vector2.ZERO
	if mode!="attack": return request
	if request!=Vector2.ZERO and request!=Vector2.UP: return request
	if held and previous==Vector2.UP:
		if goal>=ceiling-1.0 and speed<=goal+1.0 and absf(angle)<0.22 and absf(demand)<0.17:
			return Vector2.UP
		return request
	# A switch from another active direction is not a fresh ignition.
	if held: return request
	var useful_room := clampf(kick_dv*0.8,5.0,14.0)
	if request==Vector2.UP and goal-speed<useful_room:
		return Vector2.ZERO
	return request
