class_name OverboostEdge
extends CanvasLayer
## Burning armor for boost: a flat red edge closes in as the armor runs out, with a light
## spray of sparks. The edge itself never shakes or flashes. Sits under the HUD.
## Sliders: Esc -> Visuals -> Burning armor.

const RED := Color("d8232f")
const SPARK := Color("ffb347")
const SPARKS := 14
const TEETH := 26            # ragged steps along each side

var player: RacerMech
var level := 0.0             # 0 to 1, eased on and off
var spent := 0.0             # 0 full armor, 1 none left
var _draw := Control.new()
var _clock := 0.0
var pulse := 0.0             # 1 the moment armor starts paying, gone in under half a second
var _burning := false


func _ready() -> void:
	layer = 4
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_paint)
	add_child(_draw)


func _process(dt: float) -> void:
	if not Game.ui_open:
		level = move_toward(level, 1.0 if player.armor_overboost else 0.0, dt * (8.0 if player.armor_overboost else 3.0))
		_clock = fposmod(_clock + dt, 10000.0)
		pulse = maxf(0.0, pulse - dt / 0.45)
		var now := SpeedSense.burning(player)
		if now and not _burning:
			pulse = 1.0
		_burning = now
	if player.armor_overboost:
		spent = 1.0 - clampf(player.armor_charge / maxf(player.tuning.armor_max, 0.01), 0.0, 1.0)
	_draw.visible = level > 0.0 and Game.fx_settings.on("overboost") and player.rig != null and player.rig.cam.current
	if _draw.visible:
		_draw.queue_redraw()


func _paint() -> void:
	var fx := Game.fx_settings
	var size := _draw.size
	var depth := size.y * 0.05 * (lerpf(0.3, 1.0, spent) + pulse * pulse * 1.4 * fx.amount("burn_jolt", "burn")) * level * fx.number("over_edge")
	if depth > 0.5:
		var color := Color(RED, fx.number("over_opacity"))
		_side(Vector2.ZERO, Vector2(size.x, 0), Vector2.DOWN, depth, color, 1)
		_side(Vector2(0, size.y), size, Vector2.UP, depth, color, 2)
		_side(Vector2.ZERO, Vector2(0, size.y), Vector2.RIGHT, depth, color, 3)
		_side(Vector2(size.x, 0), size, Vector2.LEFT, depth, color, 4)
	_sparks(size, fx.number("over_sparks"))


## A strip along one side with a fixed ragged inner line.
func _side(from: Vector2, to: Vector2, inward: Vector2, depth: float, color: Color, salt: int) -> void:
	for i in TEETH:
		var a := from.lerp(to, float(i) / TEETH)
		var b := from.lerp(to, float(i + 1) / TEETH)
		_draw.draw_primitive(PackedVector2Array([a, b, _inner(i + 1, from, to, inward, depth, salt), _inner(i, from, to, inward, depth, salt)]), PackedColorArray([color, color, color, color]), PackedVector2Array())


## Neighbouring sides share their corner point, so they never overlap.
func _inner(i: int, from: Vector2, to: Vector2, inward: Vector2, depth: float, salt: int) -> Vector2:
	var along := (to - from).normalized()
	if i == 0:
		return from + (along + inward) * depth * 0.8
	if i == TEETH:
		return to + (inward - along) * depth * 0.8
	return from.lerp(to, float(i) / TEETH) + inward * depth * (0.55 + 0.45 * _noise(i, salt))


## Each spark is a function of time, so nothing is stored and a pause holds them still.
func _sparks(size: Vector2, amount: float) -> void:
	var unit := size.y / 900.0
	for i in roundi(SPARKS * amount * lerpf(0.5, 1.0, spent)):
		var life := 0.3 + 0.25 * _noise(i, 11)
		var turn := _clock / life + _noise(i, 12)
		var age := fposmod(turn, 1.0)
		var n := int(turn) % 997
		var left := i % 2 == 0
		var speed := Vector2(520.0 + 420.0 * _noise(i + n, 14), -260.0 + 200.0 * _noise(i + n, 15)) * unit
		if not left:
			speed.x = -speed.x
		var t := age * life
		var at := Vector2(0.0 if left else size.x, size.y * (0.45 + 0.5 * _noise(i + n, 13))) + speed * t + Vector2(0, 900.0 * unit) * t * t
		var dir := (speed + Vector2(0, 1800.0 * unit) * t).normalized()
		_draw.draw_line(at, at - dir * unit * 34.0 * (1.0 - age), Color(SPARK, level), 2.5 * unit)


func _noise(i: int, salt: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + float(salt) * 78.233) * 43758.5453, 1.0)
