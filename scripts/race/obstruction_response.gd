extends RefCounted
## One per machine. Judge displacement in metres, independent of guide sampling and physics FPS.
var origin := Vector3.INF
var pinned_time := 0.0
var scan_wait := 0.0
var escape_side := 0.0
var window_start := -INF
var window_time := 0.0

func reset() -> void:
	origin = Vector3.INF
	pinned_time = 0.0
	scan_wait = 0.0
	escape_side = 0.0
	window_start = -INF
	window_time = 0.0

func trapped(m: RacerMech, dt: float) -> bool:
	var trying := m.is_rival or m.throttle_in > 0.25 or m.boost_held or m.vector_in.y < -0.25
	if not trying or m.locked or not m.is_alive() or m.grinding() or m.spin_t > 0.0 or (not m.is_rival and m.brake_in > 0.5):
		pinned_time = 0.0
		origin = m.global_position
		return false
	if m.is_rival and not m.course.data.closed:
		if m.progress_s > window_start + 16.0:
			window_start = m.progress_s
			window_time = 0.0
		window_time += dt
		if window_time >= 4.0: return true
	if origin.distance_squared_to(m.global_position) > 25.0:
		origin = m.global_position
		pinned_time = 0.0
	pinned_time += dt
	return pinned_time >= (2.4 if m.is_rival else 1.8)

## Supplement the guide planner with cheap, staggered probes for unmarked scenery.
## Keep the driver's own jump, steering and boost decisions when the line is clear.
func assist(m: RacerMech, dt: float) -> void:
	if m.locked or not m.grounded or m.grinding() or m.spin_t > 0.0: return
	scan_wait -= dt
	if scan_wait <= 0.0:
		scan_wait = 0.085 + 0.009 * (m.get_instance_id() % 5)
		var forward := m.heading.slide(m.floor_n).normalized()
		var right := forward.cross(m.floor_n).normalized()
		var reach := clampf(m.speed() * 0.68, 12.0, 85.0)
		var start := m.global_position + m.floor_n * 1.9
		var space := m.get_world_3d().direct_space_state
		var clear := _clearance(space, start, forward * reach)
		var blocked := clear < 1.0
		if blocked or pinned_time > 0.55:
			var spread := clampf(clear * reach * 0.42, 5.0, 18.0)
			var left_room := _clearance(space, start, forward * reach - right * spread)
			var right_room := _clearance(space, start, forward * reach + right * spread)
			if absf(left_room - right_room) > 0.08:
				escape_side = signf(right_room - left_room)
			elif escape_side == 0.0:
				escape_side = signf(m.steer_in) if absf(m.steer_in) > 0.1 else 1.0
		else:
			escape_side = 0.0
	if escape_side == 0.0: return
	m.steer_in = escape_side
	m.boost_held = false
	m.vector_in = Vector2.ZERO
	if pinned_time > 0.55:
		m.throttle_in = 1.0
		m.brake_in = 0.0
		if Game.boost_input_mode == "hybrid":
			m.vector_in = Vector2(escape_side, 0)
			m.boost_held = true
		if pinned_time <= 0.55 + dt and not m.jump_held:
			m.jump_pressed = true
			m.jump_held = true

func _clearance(space: PhysicsDirectSpaceState3D, start: Vector3, offset: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + offset, Game.LAYER_WORLD))
	if hit.is_empty() or hit.normal.y >= 0.67: return 1.0
	return start.distance_to(hit.position) / offset.length()
