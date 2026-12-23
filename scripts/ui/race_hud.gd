class_name RaceHud
extends CanvasLayer
## Immediate-mode HUD, controller-first (PlayStation glyphs drawn as shapes, ported
## from Tempo). Lap timer and splits up top, speed and the booster tank bottom right,
## the style feed on the left, controls bottom left, the countdown in the middle.

const GLYPH_COLORS := {
	"cross": Color(0.5, 0.65, 1.0), "circle": Color(1.0, 0.42, 0.42),
	"square": Color(1.0, 0.55, 0.85), "triangle": Color(0.35, 0.95, 0.7),
}

var race: Race
var player: RacerMech
var draw: Control
var feed: Array = []      # [label, time_left, count]
var messages: Array = []
var show_help := true
var course_title := ""


func _ready() -> void:
	course_title = Race.course_name(Game.course_id)
	layer = 5
	add_to_group("race_hud")
	draw = Control.new()
	draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_on_draw)
	add_child(draw)
	Game.style_event.connect(_on_style)
	Game.message.connect(func(t: String, c: Color): messages.push_front([t, c, 5.0]); messages.resize(mini(messages.size(), 3)))


func _on_style(label: String, _gain: float) -> void:
	if feed.size() > 0 and str(feed[0][0]) == label:
		feed[0][2] += 1
		feed[0][1] = 2.4
		return
	feed.push_front([label, 2.4, 1])
	feed.resize(mini(feed.size(), 6))


func _process(dt: float) -> void:
	for f in feed:
		f[1] -= dt
	feed = feed.filter(func(f): return f[1] > 0.0)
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


func _glyph(c: Vector2, kind: String, r: float, lit := 1.0) -> void:
	var col: Color = GLYPH_COLORS[kind]
	col.a = lit
	draw.draw_circle(c, r * 1.35, Color(0.05, 0.06, 0.08, 0.75 * lit))
	draw.draw_arc(c, r * 1.35, 0, TAU, 24, Color(1, 1, 1, 0.3 * lit), 1.5)
	match kind:
		"cross":
			draw.draw_line(c + Vector2(-r, -r) * 0.6, c + Vector2(r, r) * 0.6, col, 2.5)
			draw.draw_line(c + Vector2(r, -r) * 0.6, c + Vector2(-r, r) * 0.6, col, 2.5)
		"circle":
			draw.draw_arc(c, r * 0.62, 0, TAU, 20, col, 2.5)
		"square":
			draw.draw_rect(Rect2(c - Vector2(r, r) * 0.55, Vector2(r, r) * 1.1), col, false, 2.5)
		"triangle":
			var pts := PackedVector2Array([c + Vector2(0, -r * 0.7), c + Vector2(r * 0.65, r * 0.45), c + Vector2(-r * 0.65, r * 0.45), c + Vector2(0, -r * 0.7)])
			draw.draw_polyline(pts, col, 2.5)


func _pill(pos: Vector2, label: String, col := Color(0.85, 0.9, 1.0)) -> float:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
	draw.draw_rect(Rect2(pos + Vector2(0, -13), Vector2(w, 17)), Color(0.05, 0.06, 0.08, 0.75))
	draw.draw_rect(Rect2(pos + Vector2(0, -13), Vector2(w, 17)), Color(col.r, col.g, col.b, 0.5), false, 1.0)
	draw.draw_string(font, pos + Vector2(5, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	return w


func _on_draw() -> void:
	if player == null or race == null:
		return
	var sz := draw.size
	var c := sz * 0.5
	var t := Time.get_ticks_msec() * 0.001
	var tun := player.tuning
	var spd := player.speed()
	var hud := Color(0.85, 0.95, 1.0, 0.92)

	# Speed lines past ~234 km/h; independently adjustable for motion comfort.
	var line_strength: float = Game.camera_settings.number("speed_lines")
	var fast := clampf((spd - 65.0) / 45.0, 0.0, 1.0)
	if fast > 0.0 and line_strength > 0.0:
		var rl := RandomNumberGenerator.new()
		rl.seed = int(t * 30.0)
		for i in int(8 + fast * 30):
			var ang := rl.randf() * TAU
			var dir := Vector2(cos(ang), sin(ang) * 0.7)
			var r0 := (0.6 + rl.randf() * 0.25) * sz.length() * 0.5
			var r1 := r0 + (40.0 + rl.randf() * 120.0) * fast
			draw.draw_line(c + dir * r0, c + dir * r1, Color(1, 1, 1, (0.1 + 0.22 * fast) * line_strength), 1.5)

	# Fade after a fall.
	if race._fade > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(0, 0, 0, race._fade * 0.7))

	# Lap timer.
	_text(Vector2(c.x, 23), course_title, 14, hud, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(c.x, 52), Race.fmt_time(race.run_t if race.pack != null else race.lap_t) if race.state != "countdown" else "0:00.00", 34, hud, HORIZONTAL_ALIGNMENT_CENTER)
	var lap_label := "LAP %d     LAST %s     BEST %s" % [race.lap, Race.fmt_time(race.last_lap), Race.fmt_time(race.best_lap)]
	if race.section_test:
		lap_label = "SECTION TEST • NO GHOST OR LAP RECORD"
	if race.pack != null:
		lap_label = "LAP %d/%d     POSITION %d/%d   |   %s" % [mini(race.lap, RacePack.LAPS), RacePack.LAPS, race.pack.position(), race.pack.rivals.size() + 1, Game.ai_skill.to_upper()]
	_text(Vector2(c.x, 78), lap_label, 15, Color(0.75, 0.85, 0.95, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	if race.section_test and race.state == "finished":
		_text(Vector2(c.x,c.y-40),"SECTION COMPLETE",42,hud,HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(c.x,c.y+10),"START / ENTER to repeat",20,hud,HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(c.x,c.y+39),"EXIT %.0f km/h  |  CHARGE %.0f%%  |  SHUNTS %d  |  CRASHES %d" % [race.section_exit_speed,100.0*player.fuel/tun.fuel_max,player.side_count,player.crashes],14,hud,HORIZONTAL_ALIGNMENT_CENTER)
	if race.state == "finished" and race.pack != null:
		_text(Vector2(c.x, c.y - 40), "FINISH  %d/%d" % [race.pack.player_place, race.pack.rivals.size() + 1], 52, hud, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(c.x, c.y + 10), "START / ENTER to race again", 20, hud, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(c.x, c.y + 39), "CONTACTS %d   |   THRUST %.1f TANKS   |   IMPACT %.1f TANKS" % [player.contact_hits, player.boost_spent / tun.fuel_max, player.impact_spent / tun.fuel_max], 14, hud, HORIZONTAL_ALIGNMENT_CENTER)
	if race.delta_t > 0.0:
		var d := race.last_delta
		var col := Color(0.45, 1.0, 0.55) if d < 0.0 else Color(1.0, 0.45, 0.4)
		col.a = clampf(race.delta_t, 0.0, 1.0)
		_text(Vector2(c.x, 112), Race.fmt_delta(d), 26, col, HORIZONTAL_ALIGNMENT_CENTER)
	# Checkpoint ticks.
	var ncp := 0 if race.section_test else race.course.checkpoints.size()
	var w := 360.0
	for i in ncp:
		var x := c.x - w * 0.5 + w * (i + 0.5) / ncp
		var done := i < race.next_cp
		draw.draw_rect(Rect2(x - 3, 88, 6, 6), Color(0.6, 1.0, 0.9, 0.9) if done else Color(1, 1, 1, 0.18))

	# Countdown.
	if race.state == "countdown":
		var n := int(ceil(race.count_t))
		_text(Vector2(c.x, c.y - 40), str(n), 96, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(c.x, c.y + 10), "%s FRAME" % tun.frame_id.to_upper(), 20, Color(0.8, 0.9, 1.0, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	if player.wrong_way and race.state == "run":
		_text(Vector2(c.x, c.y - 120), "WRONG WAY", 34, Color(1, 0.4, 0.35, 0.6 + 0.4 * sin(t * 10.0)), HORIZONTAL_ALIGNMENT_CENTER)

	if Game.contact_mode in ["melee", "blade"] and race.state == "run":
		var melee_text := player.melee_event if player.melee_event_t > 0.0 and not (player.blade_ready and player.melee_event == "NO MELEE TARGET") else ("MELEE %.1fs" % player.melee_cd if player.melee_cd > 0.0 else ("MELEE ENERGY LOW" if player.fuel < (tun.blade_cost if player.blade_ready else tun.melee_cost) else ("INTERCEPT READY" if player.blade_ready else "MELEE CHARGED")))
		_text(Vector2(c.x, 140), melee_text, 13, hud, HORIZONTAL_ALIGNMENT_CENTER)
		if Game.contact_mode == "blade" and show_help:
			_text(Vector2(c.x, 159), "Blade %d/%d | windows %d | presses %d" % [player.blade_hits, player.blade_attempts, player.blade_opportunities, player.melee_presses], 12, hud, HORIZONTAL_ALIGNMENT_CENTER)
	# Speed + booster tank, bottom right.
	var br := Vector2(sz.x - 40, sz.y - 92)
	_text(br, "%d" % int(player.kmh()), 64, hud, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(br + Vector2(0, 24), "km/h", 15, Color(0.75, 0.85, 0.95, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	_bar(Rect2(br.x - 260, br.y + 34, 260, 8), spd / (tun.top_speed * 1.2), Color(0.6, 0.9, 1.0, 0.85))
	if Game.charge_hud == "corner":
		var fk := player.fuel / maxf(tun.fuel_max, 0.01)
		var fcol := Color(0.4, 1.0, 0.9) if fk > 0.3 else Color(1.0, 0.5, 0.35, 0.6 + 0.4 * sin(t * 14.0))
		if player.jetting or player.boosting or player.side_remaining > 0.0:
			fcol = Color(1.0, 0.95, 0.6)
		var tank_label := "CAPACITOR" if player.resource_mode == "shared" else "BOOSTER"
		_text(Vector2(br.x - 208, br.y + 51), "%s  %d%%" % [tank_label, roundi(fk * 100)], 13, hud)
		if player.resource_mode in ["separate", "decoupled"]:
			var ak := player.protection_charge() / maxf(tun.fuel_max, 0.01)
			_text(Vector2(br.x - 208, br.y - 98), "ARMOR  %d%%" % roundi(ak * 100), 13, hud)
			_bar(Rect2(br.x - 200, br.y - 90, 200, 10), ak, Color(1.0, 0.65, 0.35))
		if player.resource_mode != "legacy" and player.resource_event_t > 0.0:
			_text(Vector2(br.x - 208, br.y + 86), player.resource_event, 13, Color(1.0, 0.55, 0.35))
		if player.resource_mode != "legacy" and player.boost_event_t > 0.0:
			_text(Vector2(br.x, br.y + 86), player.boost_event, 13, Color(0.45, 1.0, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(Rect2(br.x - 200, br.y + 56, 200, 12), fk, fcol)
		# qb cost tick
		var qk := tun.qb_cost / maxf(tun.fuel_max, 0.01)
		if Game.handling_mode == "momentum":
			var side_ready := player.side_cd <= 0.0 and player.fuel >= tun.side_cost
			_text(Vector2(br.x, br.y - (128 if player.resource_mode in ["separate", "decoupled"] else 110)), "L1 / R1 READY" if side_ready else "SHUNT %.1fs" % player.side_cd if player.side_cd > 0.0 else "SHUNT CHARGE LOW", 12, hud if side_ready else Color(1.0, 0.65, 0.35), HORIZONTAL_ALIGNMENT_RIGHT)
			var sk := clampf(tun.side_cost / maxf(tun.fuel_max, 0.01), 0.0, 1.0)
			draw.draw_line(Vector2(br.x - 200 + 200 * sk, br.y + 54), Vector2(br.x - 200 + 200 * sk, br.y + 70), Color(0.9, 0.8, 0.4), 1.5)
		if player.boost_mode == "pulse":
			draw.draw_line(Vector2(br.x - 200 + 200 * qk, br.y + 54), Vector2(br.x - 200 + 200 * qk, br.y + 70), Color(1, 1, 1, 0.5), 1.5)
	elif race.state == "run":
		_draw_center_charge(sz, hud)
	_text(Vector2(br.x, br.y - 70), "%s / %s / %s" % [tun.frame_id.to_upper(), player.resource_mode.to_upper(), Game.handling_mode.to_upper()], 15, Color(0.8, 0.9, 1.0, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)

	if Game.handling_mode == "momentum" and player.grounded and player.speed() > 20.0 and not player.drifting and player.slip > deg_to_rad(12.0):
		_text(Vector2(c.x, sz.y - 100), "SLIP — ease steering / thrust", 13, Color(1.0, 0.72, 0.4), HORIZONTAL_ALIGNMENT_CENTER)

	# Style feed, left.
	var y := 190.0
	for f in feed:
		var a := clampf(f[1], 0.0, 1.0)
		var label: String = f[0] + ("  x%d" % f[2] if f[2] > 1 else "")
		var col := Color(1, 0.45, 0.4, a) if label.begins_with("CRASH") else (Color(0.5, 1.0, 0.6, a) if label.begins_with("NEW BEST") or label.begins_with("DRIFT") else Color(0.9, 0.95, 1.0, a))
		_text(Vector2(40, y), label, 20, col)
		y += 28.0
	# Messages, top left.
	var my := 40.0
	for m in messages:
		var col: Color = m[1]
		col.a = clampf(m[2], 0.0, 1.0)
		_text(Vector2(40, my), m[0], 15, col)
		my += 22.0

	# Controls, bottom left.
	if show_help:
		var x := 40.0
		var yy := sz.y - (174.0 if Game.handling_mode == "momentum" else 150.0) - (21.0 if Game.contact_mode in ["melee", "blade"] else 0.0)
		var rows := [
			["R2", "throttle"], ["L2", "brake   ·   steer hard, THEN press: DRIFT (release: normal grip)"],
			["cross", "tap: hop   ·   hold in the air: JUMP JETS (booster)"], ["square", "HOLD: FORWARD BOOST" if player.boost_mode == "sustained" else "QUICK BOOST (with the stick: sidestep)"],
			["triangle", "hold: back to the track"], ["D◀▶", "switch frame     START restart     SELECT menu"],
		]
		if Game.handling_mode == "momentum":
			rows.insert(4, ["L1/R1", "lateral thrust left / right (Z / C on keyboard)"])
		if Game.contact_mode in ["melee", "blade"]:
			rows.insert(4, ["circle", "contextual attack (F)"])
		for row in rows:
			var key: String = row[0]
			if key in GLYPH_COLORS:
				_glyph(Vector2(x + 9, yy - 5), key, 8.0)
				_text(Vector2(x + 26, yy), row[1], 13, Color(0.85, 0.9, 1.0, 0.75))
			else:
				var pw := _pill(Vector2(x, yy), key)
				_text(Vector2(x + pw + 8, yy), row[1], 13, Color(0.85, 0.9, 1.0, 0.75))
			yy += 21.0


## Stable screen-space strip below the racing focal point, not attached to a
## shaking or off-screen chassis. No flashing or duplicated corner charge.
func _draw_center_charge(sz: Vector2, hud: Color) -> void:
	var tun := player.tuning
	var cap := maxf(tun.fuel_max, 0.01)
	var frac := player.fuel / cap
	var width := clampf(sz.x * 0.26, 180.0, 340.0)
	var center := Vector2(sz.x * 0.5, minf(sz.y * 0.66, sz.y - ((263.0 if Game.contact_mode in ["melee", "blade"] else 242.0) if show_help else 120.0)))
	var bar := Rect2(center.x - width * 0.5, center.y, width, 12)
	var col := Color(0.4, 1.0, 0.9) if frac > 0.3 else Color(1.0, 0.58, 0.3)
	if player.boosting or player.jetting or player.side_remaining > 0.0:
		col = Color(1.0, 0.95, 0.6)
	_text(center - Vector2(0, 7), "ENERGY  %d%%" % roundi(frac * 100.0), 14, hud, HORIZONTAL_ALIGNMENT_CENTER)
	_bar(bar, frac, col)
	var readiness: Array[String] = []
	if Game.handling_mode == "momentum":
		var ready := player.side_cd <= 0.0 and player.fuel >= tun.side_cost and player.side_remaining <= 0.0 and tun.side_delta_v > 0.0 and player.spin_t <= 0.0
		readiness.append("SHUNT READY" if ready else ("SHUNT %.1fs" % player.side_cd if player.side_cd > 0.0 else ("SHUNT LOW" if player.fuel < tun.side_cost else "SHUNT UNAVAILABLE")))
		var x := bar.position.x + width * clampf(tun.side_cost / cap, 0.0, 1.0)
		draw.draw_line(Vector2(x, bar.position.y - 2), Vector2(x, bar.end.y + 2), Color(1.0, 0.8, 0.35), 2.0)
	if player.boost_mode == "pulse":
		var x := bar.position.x + width * clampf(tun.qb_cost / cap, 0.0, 1.0)
		draw.draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color.WHITE, 1.5)
		readiness.append("BOOST READY" if player.fuel >= tun.qb_cost and player.qb_cd <= 0.0 and player.spin_t <= 0.0 else "BOOST UNAVAILABLE")
	else:
		readiness.append("BOOST LOW" if frac <= 0.05 else "BOOST CHARGED")
	_text(center + Vector2(0, 29), "  |  ".join(readiness), 12, hud, HORIZONTAL_ALIGNMENT_CENTER)
	if player.resource_mode in ["separate", "decoupled"]:
		var armor := player.protection_charge() / cap
		_bar(Rect2(bar.position.x, center.y + 38, width, 5), armor, Color(1.0, 0.65, 0.35))
		_text(center + Vector2(0, 57), "ARMOR  %d%%" % roundi(armor * 100.0), 12, hud, HORIZONTAL_ALIGNMENT_CENTER)
	elif player.resource_mode == "shared" and player.resource_event_t > 0.0:
		_text(center + Vector2(0, 48), "IMPACT / SHARED ENERGY", 12, Color(1.0, 0.65, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
