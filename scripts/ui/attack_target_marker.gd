extends CanvasLayer
## Screen-space attack preview shared by actual races and the piloting lab.
## Projection follows the chosen rival; never chooses a target, modifies reach,
## holds a stale lock, or promises that the future animation will connect.

var player: RacerMech
var overlay: Control


func _ready() -> void:
	name = "AttackTargetMarker"
	layer = 6
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(_draw_marker)


func _process(_dt: float) -> void:
	overlay.queue_redraw()


## A bracket for visible rivals, or a small directional edge cue for a
## valid but off-screen rival (especially important for close side shoves).
func marker_layout() -> Dictionary:
	var target := player.ready_ranged_target() if Game.ranged_enabled else player.ready_attack_target()
	var camera := get_viewport().get_camera_3d()
	if target == null or camera == null:
		return {}
	var anchor := target.global_position + Vector3.UP * 2.8
	var viewport_rect := get_viewport().get_visible_rect()
	var safe := viewport_rect.grow(-48.0)
	if safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return {}
	var center := viewport_rect.get_center()
	var direction: Vector2
	if camera.is_position_behind(anchor):
		var local := camera.to_local(anchor)
		# Behind-camera projection inverts direction; deliberately use the
		# camera-space lateral side instead, without implying a rear attack.
		direction = Vector2.RIGHT if local.x >= 0.0 else Vector2.LEFT
	else:
		var pos := camera.unproject_position(anchor)
		if safe.has_point(pos):
			return {"position": pos, "direction": Vector2.ZERO}
		direction = (pos - center).normalized()
	var half := safe.size * 0.5
	var distance := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
	return {"position": center + direction * distance, "direction": direction}


func marker_position() -> Variant:
	return marker_layout().get("position")


func _draw_marker() -> void:
	if Game.ranged_enabled and Game.ranged_mode == "precision" and player.pack_contact and not player.locked and not Game.ui_open and player.is_physics_processing():
		_draw_ranged_reticle()
	var layout := marker_layout()
	if layout.is_empty():
		return
	var center: Vector2 = layout.position
	var direction: Vector2 = layout.direction
	var color := Color(0.35, 0.9, 1.0) if Game.ranged_enabled else Color(1.0, 0.83, 0.32)
	var outline := Color(0.07, 0.08, 0.1, 0.95)
	if direction != Vector2.ZERO:
		# Point toward the off-screen rival, rather than pretending a bracket
		# lies on the target. Both cues follow exactly the same readiness gate.
		var tangent := direction.orthogonal()
		var tip := center + direction * 11.0
		var base := center - direction * 5.0
		var left := base + tangent * 7.0
		var right := base - tangent * 7.0
		overlay.draw_colored_polygon(PackedVector2Array([tip, left, right]), color)
		for segment in [[tip, left], [left, right], [right, tip]]:
			overlay.draw_line(segment[0], segment[1], outline, 2.0, true)
	else:
		# Four short, high contrast corners leave the rider visible.
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var corner := center + Vector2(sx * 22.0, sy * 18.0)
				var side := corner - Vector2(sx * 11.0, 0)
				var vertical := corner - Vector2(0, sy * 9.0)
				overlay.draw_line(corner, side, outline, 5.0, true)
				overlay.draw_line(corner, vertical, outline, 5.0, true)
				overlay.draw_line(corner, side, color, 2.5, true)
				overlay.draw_line(corner, vertical, color, 2.5, true)
	var label := ("FIRE" if Game.ranged_mode == "precision" else "LOCK") if Game.ranged_enabled else ("BLADE" if player.attack_preview_move == "blade" else "SHOVE")
	var font := ThemeDB.fallback_font
	var size := 13
	var text_pos := center + Vector2(-font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, -25.0)
	overlay.draw_string_outline(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, outline)
	overlay.draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# Project the actual forward line, rather than the camera center (the two
# diverge precisely when the frame is drifting). Grey means no shot available.
func _draw_ranged_reticle() -> void:
	var camera := get_viewport().get_camera_3d()
	var aim := player.ranged_origin() + player.ranged_direction() * player.tuning.ranged_reach
	if camera == null or camera.is_position_behind(aim):
		return
	var center := camera.unproject_position(aim)
	if not get_viewport().get_visible_rect().has_point(center):
		return
	var color := Color(0.35, 0.9, 1.0, 0.85) if player.ranged_can_fire() else Color(0.65, 0.65, 0.65, 0.55)
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		overlay.draw_line(center + direction * 4.0, center + direction * 10.0, Color(0.06, 0.08, 0.1, 0.9), 3.5, true)
		overlay.draw_line(center + direction * 4.0, center + direction * 10.0, color, 1.5, true)
