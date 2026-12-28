class_name SpeedLines
extends CanvasLayer
## Drawn strokes at the edge of the view at speed. Sliders: Esc -> Visuals -> Speed lines.
## Sits under the HUD and keeps out of the middle of the screen, where the road is.

const PAPER := Color("fff6e6")
const REDRAWS := 24.0        # new strokes per second, like a drawn film
const FULL_AT := 1.1         # share of the machine's top speed where they are strongest

var player: RacerMech
var strength := 0.0          # 0 to 1, from speed plus boost
var extra := 0.0             # 0 to 1, more of the same beyond the old maximum
var _boost := 0.0
var _draw := Control.new()
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	layer = 4
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_paint)
	add_child(_draw)


func _process(dt: float) -> void:
	var fx := Game.fx_settings
	var from := fx.number("lines_start")
	var share := player.speed() / maxf(player.tuning.top_speed, 1.0)
	strength = clampf((share - from) / maxf(FULL_AT - from, 0.05), 0.0, 1.0)
	if not Game.ui_open and player.rig != null:
		_boost = move_toward(_boost, maxf(player.rig.boost_kick, 0.4 if player.boosting else 0.0), dt * 6.0)
	if fx.on("sense"):
		# Lines are speed. Boost lighting only stretches them for an instant (see _paint), so
		# letting go of it leaves them exactly as they were.
		extra = SpeedSense.extra(player.speed()) * fx.number("sense_lines")
	else:
		extra = 0.0
		strength = minf(strength + _boost * fx.number("lines_boost"), 1.0)
	_draw.visible = strength > 0.0 and fx.on("lines") and player.rig != null and player.rig.cam.current
	if _draw.visible:
		if not Game.ui_open:
			_clock = fposmod(_clock + dt * REDRAWS, 100000.0)
		_draw.queue_redraw()


func _paint() -> void:
	var fx := Game.fx_settings
	var size := _draw.size
	var unit := size.y / 900.0
	var color := Color(PAPER, fx.number("lines_opacity") * lerpf(0.35, 1.0, strength))
	var stretch := fx.number("lines_length") * (1.0 + 0.8 * extra)
	if fx.on("sense") and player.rig != null:
		stretch *= 1.0 + player.rig.boost_kick * fx.number("lines_boost")
	_rng.seed = int(_clock)
	for i in roundi((8.0 + 30.0 * strength + 26.0 * extra) * fx.number("lines_amount")):
		var angle := _rng.randf() * TAU
		var dir := Vector2(cos(angle), sin(angle) * 0.7)
		var side := dir.orthogonal().normalized() * unit * fx.number("lines_width") * _rng.randf_range(1.0, 2.2)
		var tip := size * 0.5 + dir * size.length() * _rng.randf_range(0.3, 0.42)
		var tail := tip + dir * unit * _rng.randf_range(60.0, 220.0) * lerpf(0.4, 1.0, strength) * stretch
		# A pen stroke: a point toward the road, widening toward the edge.
		_draw.draw_primitive(PackedVector2Array([tip, tail + side, tail - side]), PackedColorArray([color, color, color]), PackedVector2Array())
