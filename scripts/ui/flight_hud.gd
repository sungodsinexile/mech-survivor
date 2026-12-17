class_name FlightHud
extends CanvasLayer
## Immediate-mode HUD: tempo rank and style feed, speed and speed lines,
## lock-on, combo counter, damage numbers.

const RANK_COLORS := [Color(0.6, 0.65, 0.7), Color(0.45, 0.85, 1.0), Color(0.5, 1.0, 0.55), Color(1.0, 0.8, 0.3), Color(1.0, 0.35, 0.3)]

var player: FlightMech
var main: Node
var draw: Control
var feed: Array = []      # [label, gain, time_left]
var numbers: Array = []   # [pos, amount, color, time_left]
var messages: Array = []
var hit_t := 0.0
var dmg_t := 0.0
var rank_pop := 0.0
var _last_rank := 0


func _ready() -> void:
	layer = 5
	draw = Control.new()
	draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_on_draw)
	add_child(draw)
	Game.style_event.connect(_on_style)
	Game.damage_number.connect(func(pos: Vector3, amt: float, col: Color): numbers.append([pos, amt, col, 0.9]))
	Game.hit_confirmed.connect(func(): hit_t = 0.12)
	Game.message.connect(func(t: String, c: Color): messages.push_front([t, c, 3.0]); messages.resize(mini(messages.size(), 4)))
	player.damaged.connect(func(_a): dmg_t = 0.25)


func _on_style(label: String, gain: float) -> void:
	# Merge repeats so a streak reads "CLOSE CALL x3".
	if feed.size() > 0 and str(feed[0][0]).begins_with(label):
		feed[0][3] += 1
		feed[0][1] += gain
		feed[0][2] = 2.2
		return
	feed.push_front([label, gain, 2.2, 1])
	feed.resize(mini(feed.size(), 7))


func _process(dt: float) -> void:
	hit_t = maxf(0.0, hit_t - dt)
	dmg_t = maxf(0.0, dmg_t - dt)
	rank_pop = maxf(0.0, rank_pop - dt * 3.0)
	if player.rank_index() > _last_rank:
		rank_pop = 1.0
	_last_rank = player.rank_index()
	for f in feed:
		f[2] -= dt
	feed = feed.filter(func(f): return f[2] > 0.0)
	for n in numbers:
		n[3] -= dt
		n[0] += Vector3.UP * dt * 3.0
	numbers = numbers.filter(func(n): return n[3] > 0.0)
	for m in messages:
		m[2] -= dt
	messages = messages.filter(func(m): return m[2] > 0.0)
	draw.queue_redraw()


func _text(pos: Vector2, s: String, size := 16, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	var p := pos
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		p.x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		p.x -= w
	draw.draw_string(font, p + Vector2(2, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, col.a * 0.6))
	draw.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _bar(rect: Rect2, frac: float, col: Color) -> void:
	draw.draw_rect(rect, Color(0, 0, 0, 0.45))
	var r := rect
	r.size.x *= clampf(frac, 0.0, 1.0)
	draw.draw_rect(r, col)
	draw.draw_rect(rect, Color(1, 1, 1, 0.25), false, 1.0)


func _on_draw() -> void:
	if player == null:
		return
	var sz := draw.size
	var c := sz * 0.5
	var t := Time.get_ticks_msec() * 0.001
	var tun := player.tuning
	var hud := Color(0.8, 0.95, 1.0, 0.9)
	var spd := player.speed()

	# Speed lines
	var fast := clampf((spd - tun.cruise_speed * 1.3) / (tun.boost_speed * 1.4 - tun.cruise_speed * 1.3), 0.0, 1.0)
	if fast > 0.0:
		var rngl := RandomNumberGenerator.new()
		rngl.seed = int(t * 30.0)
		for i in int(10 + fast * 30):
			var ang := rngl.randf() * TAU
			var dir := Vector2(cos(ang), sin(ang))
			var r0 := (0.55 + rngl.randf() * 0.25) * sz.length() * 0.5
			var r1 := r0 + (40.0 + rngl.randf() * 120.0) * fast
			draw.draw_line(c + dir * r0, c + dir * r1, Color(1, 1, 1, 0.12 + 0.25 * fast), 1.5)

	if dmg_t > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 0.1, 0.05, dmg_t * 0.6))

	# Crosshair / lock-on
	var lt := player.lock_target
	if lt != null and is_instance_valid(lt) and not player.rig.cam.is_position_behind(lt.aim_center()):
		var sp := player.rig.cam.unproject_position(lt.aim_center())
		var dist := player.global_position.distance_to(lt.aim_center())
		var in_range := dist <= tun.dash_range + spd * 0.3
		var col := Color(1, 0.45, 0.2) if in_range else Color(1, 0.8, 0.5, 0.8)
		var r := 18.0 + sin(t * 8.0) * 2.0
		var pts := PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0), sp + Vector2(0, -r)])
		draw.draw_polyline(pts, col, 2.5)
		if "hp" in lt and "max_hp" in lt:
			_bar(Rect2(sp + Vector2(-34, -r - 14), Vector2(68, 6)), lt.hp / lt.max_hp, Color(1, 0.45, 0.2))
		var label := "%dm" % roundi(dist)
		if "armor" in lt and lt.armor > 0.0:
			label += "  ARMOR %d" % roundi(lt.armor)
		_text(sp + Vector2(r + 6, 5), label, 13, col)
		if in_range:
			_text(sp + Vector2(0, r + 20), "STRIKE %d" % roundi(player.strike_damage(spd + tun.dash_bonus)), 14, col, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		draw.draw_arc(c, 10.0, 0, TAU, 24, hud, 1.5)
		draw.draw_circle(c, 1.5, hud)
	if hit_t > 0.0:
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw.draw_line(c + d * 8.0, c + d * 17.0, Color(1, 1, 1, hit_t / 0.12), 2.0)

	for n in numbers:
		if not player.rig.cam.is_position_behind(n[0]):
			var np := player.rig.cam.unproject_position(n[0])
			var ncol: Color = n[2]
			ncol.a = clampf(n[3] * 2.0, 0.0, 1.0)
			_text(np, "%d" % roundi(n[1]), 30 if n[1] >= 150.0 else 22, ncol, HORIZONTAL_ALIGNMENT_CENTER)

	# Combo counter
	if player.combo_n > 0 and player.combo_t > 0.0:
		_text(c + Vector2(90, -40), "%d HIT%s" % [player.combo_n, "S" if player.combo_n > 1 else ""], 24, Color(1, 0.85, 0.4))

	# Speed
	var kmh := roundi(spd * 3.6)
	_text(Vector2(c.x, sz.y - 70), "%d" % kmh, 40, hud if not player.boosting else Color(0.5, 0.9, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(c.x + 60, sz.y - 70), "km/h", 14, hud)
	var smax := tun.boost_speed * (1.0 + tun.tempo_speed_bonus)
	var sbar := Rect2(c.x - 180, sz.y - 58, 360, 6)
	_bar(sbar, spd / smax, Color(0.5, 0.9, 1.0))
	for mark in [tun.cruise_speed, tun.boost_speed]:
		var mx: float = sbar.position.x + sbar.size.x * mark / smax
		draw.draw_line(Vector2(mx, sbar.position.y - 3), Vector2(mx, sbar.position.y + 9), Color(1, 1, 1, 0.6), 1.5)
	if player.skimming and fmod(t, 0.3) < 0.2:
		_text(Vector2(c.x, sz.y - 120), "SKIMMING", 18, Color(0.5, 1.0, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	if player.vanish_ready():
		_text(Vector2(c.x, c.y + 70), "VANISH READY  [RMB]", 16, Color(0.6, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	# AP
	_text(Vector2(c.x - 180, sz.y - 22), "AP", 13, hud)
	_bar(Rect2(c.x - 155, sz.y - 32, 335, 8), player.ap / tun.ap_max, Color(0.85, 0.9, 0.95) if player.ap > tun.ap_max * 0.3 else Color(1, 0.35, 0.3))

	# Tempo rank (right side)
	var ri := player.rank_index()
	var rcol: Color = RANK_COLORS[ri]
	var rx := sz.x - 150.0
	var ry := 150.0
	var size := int(96 + rank_pop * 40)
	_text(Vector2(rx, ry), player.rank(), size, rcol, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(rx + 50, ry - 50), "TEMPO", 13, Color(rcol.r, rcol.g, rcol.b, 0.8))
	var tb := Rect2(rx - 70, ry + 14, 140, 8)
	_bar(tb, player.tempo / 100.0, rcol)
	for k in range(1, 5):
		var tx := tb.position.x + tb.size.x * k * 0.2
		draw.draw_line(Vector2(tx, tb.position.y), Vector2(tx, tb.position.y + 8), Color(0, 0, 0, 0.6), 1.0)
	_text(Vector2(rx, ry + 42), "x%.1f DMG   +%d%% SPD" % [player.tempo_mult(), roundi(player.tempo_frac() * tun.tempo_speed_bonus * 100.0)], 13, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER)
	var fy := ry + 76.0
	for f in feed:
		var a := clampf(f[2] * 1.5, 0.0, 1.0)
		var gain: float = f[1]
		var lc := Color(1, 0.4, 0.35, a) if gain < 0.0 else (Color(1, 1, 1, a) if gain > 0.0 else Color(1, 0.85, 0.5, a))
		var txt: String = f[0]
		if int(f[3]) > 1:
			txt += " x%d" % int(f[3])
		if absf(gain) >= 0.5:
			txt += "  %+d" % roundi(gain)
		_text(Vector2(sz.x - 24, fy), txt, 17, lc, HORIZONTAL_ALIGNMENT_RIGHT)
		fy += 24.0

	# Top-left stats + messages
	_text(Vector2(24, 34), "KILLS %d" % player.kills, 18, hud)
	_text(Vector2(24, 56), "Time at S: %.1fs" % player.time_at_s, 13, Color(1, 0.6, 0.5, 0.8))
	var my := 40.0
	for m in messages:
		var mc: Color = m[1]
		mc.a = clampf(m[2], 0.0, 1.0)
		_text(Vector2(c.x, my), m[0], 18, mc, HORIZONTAL_ALIGNMENT_CENTER)
		my += 24.0
	_text(Vector2(24, 78), "WASD fly · Space/Ctrl up/down · Shift boost · F dodge · LMB strike · RMB vanish · Tab lock · F1 tuning · F5 restart", 12, Color(1, 1, 1, 0.45))
	if player.dead:
		_text(c + Vector2(0, -90), "MECH DOWN", 32, Color(1, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
