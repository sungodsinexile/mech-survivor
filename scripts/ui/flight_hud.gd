class_name FlightHud
extends CanvasLayer
## Immediate-mode HUD, controller-first (PlayStation glyphs drawn as shapes so
## they render with any font): tempo rank + style feed, the four face-button
## moves (names change with tier), Overdrive meter, speed + speed lines,
## lock-on, run progress, damage numbers.

const RANK_COLORS := [Color(0.6, 0.65, 0.7), Color(0.45, 0.85, 1.0), Color(0.5, 1.0, 0.55), Color(1.0, 0.8, 0.3), Color(1.0, 0.35, 0.3)]
const GLYPH_COLORS := {
	"cross": Color(0.5, 0.65, 1.0), "circle": Color(1.0, 0.42, 0.42),
	"square": Color(1.0, 0.55, 0.85), "triangle": Color(0.35, 0.95, 0.7),
}

var player: FlightMech
var main: Node
var draw: Control
var feed: Array = []      # [label, gain, time_left, count]
var numbers: Array = []   # [pos, amount, color, time_left]
var messages: Array = []
var hit_t := 0.0
var dmg_t := 0.0
var rank_pop := 0.0
var _last_rank := 0
var show_help := true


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
	Game.message.connect(func(t: String, c: Color): messages.push_front([t, c, 4.0]); messages.resize(mini(messages.size(), 4)))
	player.damaged.connect(func(_a): dmg_t = 0.25)


func _on_style(label: String, gain: float) -> void:
	if feed.size() > 0 and str(feed[0][0]) == label:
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


## PlayStation face-button glyph: "cross", "circle", "square", "triangle".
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


## Shoulder / stick button label, e.g. "L2".
func _pill(pos: Vector2, label: String, col := Color(0.85, 0.9, 1.0)) -> float:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
	draw.draw_rect(Rect2(pos + Vector2(0, -13), Vector2(w, 17)), Color(0.05, 0.06, 0.08, 0.75))
	draw.draw_rect(Rect2(pos + Vector2(0, -13), Vector2(w, 17)), Color(col.r, col.g, col.b, 0.5), false, 1.0)
	draw.draw_string(font, pos + Vector2(5, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	return w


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
	var fast := clampf((spd - tun.cruise_speed * 1.3) / (tun.boost_speed * 1.5 - tun.cruise_speed * 1.3), 0.0, 1.0)
	if fast > 0.0:
		var rngl := RandomNumberGenerator.new()
		rngl.seed = int(t * 30.0)
		for i in int(10 + fast * 34):
			var ang := rngl.randf() * TAU
			var dir := Vector2(cos(ang), sin(ang))
			var r0 := (0.55 + rngl.randf() * 0.25) * sz.length() * 0.5
			var r1 := r0 + (40.0 + rngl.randf() * 140.0) * fast
			draw.draw_line(c + dir * r0, c + dir * r1, Color(1, 1, 1, 0.12 + 0.25 * fast), 1.5)

	if dmg_t > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 0.1, 0.05, dmg_t * 0.6))
	if Game.witch_t > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.45, 0.2, 0.85, 0.16))
		_text(Vector2(c.x, c.y - 120), "WITCH TIME", 26, Color(0.8, 0.6, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
		_bar(Rect2(c.x - 80, c.y - 110, 160, 5), Game.witch_t / maxf(tun.witch_time, 0.1), Color(0.8, 0.6, 1.0))
	_draw_threats(sz, c, t)
	_draw_missiles(sz, c, t)
	if Game.painted():
		var pa := 0.6 + 0.4 * sin(t * 12.0)
		draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.4, 1.0, 0.3, 0.06 * pa), false, 10.0)
		_text(Vector2(c.x, c.y - 150), "PAINTED", 20, Color(0.55, 1.0, 0.45, pa), HORIZONTAL_ALIGNMENT_CENTER)
	if player.held_by != null and is_instance_valid(player.held_by) and player.held_by.has_method("struggle_k"):
		var k: float = player.held_by.call("struggle_k")
		_text(Vector2(c.x, c.y + 70), "GRABBED — MASH", 26, Color(1.0, 0.65, 0.25), HORIZONTAL_ALIGNMENT_CENTER)
		_glyph(Vector2(c.x + 128, c.y + 82), "cross", 13.0, 0.6 + 0.4 * sin(t * 30.0))
		_bar(Rect2(c.x - 110, c.y + 102, 220, 8), k, Color(1.0, 0.65, 0.25))

	# Crosshair / lock-on
	var lt := player.lock_target
	if lt != null and is_instance_valid(lt) and not player.rig.cam.is_position_behind(lt.aim_center()):
		var sp := player.rig.cam.unproject_position(lt.aim_center())
		var dist := player.global_position.distance_to(lt.aim_center())
		var in_range := dist <= tun.dash_range + spd * 0.35
		var col := Color(1, 0.45, 0.2) if in_range else Color(1, 0.8, 0.5, 0.8)
		var r := 18.0 + sin(t * 8.0) * 2.0
		var pts := PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0), sp + Vector2(0, -r)])
		draw.draw_polyline(pts, col, 2.5)
		if "hp" in lt and "max_hp" in lt:
			_bar(Rect2(sp + Vector2(-34, -r - 14), Vector2(68, 6)), lt.hp / lt.max_hp, Color(1, 0.45, 0.2))
		var label := "%dm" % roundi(dist)
		if "armor" in lt and lt.armor > 0.0:
			label += "  ARMOR %d" % roundi(lt.armor)
		if lt.get("broken"):
			label += "  BROKEN"
		_text(sp + Vector2(r + 6, 5), label, 13, col)
		if in_range:
			_text(sp + Vector2(0, r + 20), "HIT ~%d" % roundi(player.strike_damage(maxf(spd + tun.dash_bonus, tun.dash_min_speed))), 14, col, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		draw.draw_arc(c, 10.0, 0, TAU, 24, hud, 1.5)
		draw.draw_circle(c, 1.5, hud)
	var st := player.soft_target
	if st != null and is_instance_valid(st) and st != lt and not player.rig.cam.is_position_behind(st.aim_center()):
		var sp2 := player.rig.cam.unproject_position(st.aim_center())
		var dist2 := player.global_position.distance_to(st.aim_center())
		var rr := clampf(900.0 / maxf(dist2, 1.0), 14.0, 46.0)
		var scol: Color = st.get("hud_color")
		if st.has_method("open") and not st.open():
			scol = Color(0.62, 0.66, 0.72, 0.75)   # shut weak point: grey, not a target
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var corner := sp2 + Vector2(rr * sx, rr * sy)
				draw.draw_line(corner, corner - Vector2(8.0 * sx, 0), scol, 2.0)
				draw.draw_line(corner, corner - Vector2(0, 8.0 * sy), scol, 2.0)
		if "hp" in st and "max_hp" in st:
			_bar(Rect2(sp2 + Vector2(-30, -rr - 12), Vector2(60, 5)), st.hp / st.max_hp, scol)
		var tag: String = st.get("kind_name")
		# Hints: which button's job this is.
		if st is ShieldBearer:
			var sb := st as ShieldBearer
			if sb.shattered_t > 0.0:
				tag += " · SHATTERED"
			else:
				tag += (" · BLOCKS FRONT (go around, or dive on it)" if sb.blocks(player.global_position) else " · OPEN")
		elif st is Brute:
			tag += " · ARMOR (come in fast, or dive)"
		elif st.has_method("hud_hint"):
			tag += " · " + st.hud_hint()
		elif not (st is Ace):
			var crowd := 0
			for e in get_tree().get_nodes_in_group("enemy"):
				if e.is_alive() and (e as Node3D).global_position.distance_to(st.global_position) < 14.0:
					crowd += 1
			if crowd >= 3:
				tag += " · CROWD (drift in: SPIN)"
		elif st is Lancer and (st as Lancer).state == Lancer.State.RECOVER:
			tag += " · PUNISH"
		elif st is Ace:
			tag += (" · STAGGERED" if (st as Ace).staggered() else (" · SPENT, PUNISH" if (st as Ace).spent() else " · pelt it, hit it fast, punish it spent: don't hug it"))
		_text(sp2 + Vector2(rr + 6, 4), "%s %dm" % [tag, roundi(dist2)], 12, scol)
	if hit_t > 0.0:
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw.draw_line(c + d * 8.0, c + d * 17.0, Color(1, 1, 1, hit_t / 0.12), 2.0)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_alive() and e.get("broken") and e != lt and not player.rig.cam.is_position_behind(e.aim_center()):
			var bp := player.rig.cam.unproject_position(e.aim_center())
			draw.draw_arc(bp, 12.0, 0, TAU, 16, Color(1, 0.9, 0.4, 0.8), 2.0)

	for n in numbers:
		if not player.rig.cam.is_position_behind(n[0]):
			var np := player.rig.cam.unproject_position(n[0])
			var ncol: Color = n[2]
			ncol.a = clampf(n[3] * 2.0, 0.0, 1.0)
			_text(np, "%d" % roundi(n[1]), 32 if n[1] >= 200.0 else (26 if n[1] >= 100.0 else 20), ncol, HORIZONTAL_ALIGNMENT_CENTER)

	# Combo counter
	var cb := player.combat
	if cb.combo_n > 0 and cb.combo_t > 0.0:
		_text(c + Vector2(90, -40), "%d HIT%s" % [cb.combo_n, "S" if cb.combo_n > 1 else ""], 26, Color(1, 0.85, 0.4))
		if cb.momentum > tun.melee_free_speed:
			_text(c + Vector2(90, -16), "momentum %d" % roundi(cb.momentum * 3.6), 13, Color(1, 0.85, 0.4, 0.8))

	# Speed
	var kmh := roundi(spd * 3.6)
	var scol := hud
	if player.braking:
		scol = Color(1, 0.5, 0.4)
	elif player.drifting:
		scol = Color(1, 0.8, 0.3)
	elif player.boosting:
		scol = Color(0.5, 0.9, 1.0)
	_text(Vector2(c.x, sz.y - 70), "%d" % kmh, 42, scol, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(c.x + 66, sz.y - 70), "km/h", 14, hud)
	var smax := tun.boost_speed * (1.0 + tun.tempo_speed_bonus) * 1.2
	var sbar := Rect2(c.x - 200, sz.y - 56, 400, 6)
	_bar(sbar, spd / smax, Color(0.5, 0.9, 1.0))
	for mark in [tun.cruise_speed, tun.boost_speed, tun.boost_speed * (1.0 + tun.tempo_speed_bonus)]:
		var mx: float = sbar.position.x + sbar.size.x * mark / smax
		draw.draw_line(Vector2(mx, sbar.position.y - 3), Vector2(mx, sbar.position.y + 9), Color(1, 1, 1, 0.6), 1.5)
	var state := ""
	if player.drifting:
		state = "DRIFT %.1f" % player.drift_t
	elif player.braking:
		state = "BRAKE"
	elif player.stun_t > 0.0:
		state = "CRASH"
	elif player.skimming and fmod(t, 0.3) < 0.2:
		state = "SKIMMING"
	if state != "":
		_text(Vector2(c.x, sz.y - 118), state, 18, Color(0.5, 1.0, 0.7) if state == "SKIMMING" else Color(1, 0.8, 0.4), HORIZONTAL_ALIGNMENT_CENTER)

	# AP
	_text(Vector2(c.x - 200, sz.y - 22), "AP", 13, hud)
	_bar(Rect2(c.x - 175, sz.y - 32, 375, 8), player.ap / tun.ap_max, Color(0.85, 0.9, 0.95) if player.ap > tun.ap_max * 0.3 else Color(1, 0.35, 0.3))

	# The attack (bottom right): one button, and the move it'll make right now, read
	# from how you're arriving. The last move you landed flashes underneath.
	var fc := Vector2(sz.x - 150, sz.y - 96)
	var nxt := cb.preview()
	var ncol: Color = cb.MOVE_COLORS.get(nxt, Color.WHITE)
	_glyph(fc, "cross", 16.0, 1.0)
	_text(fc + Vector2(0, -30), cb.MOVE_NAMES.get(nxt, nxt), 20, ncol, HORIZONTAL_ALIGNMENT_CENTER)
	var hint: String = {"punch": "mash · hold: HEAVY · sideways: HOOK", "ram": "fast + level", "slam": "dive onto it", "meteor": "fast dive", "uppercut": "rise into it", "spin": "out of a drift", "counter": "after a perfect dodge", "vanish": "it's launched: chase", "hook": "round its flank", "heavy": "release to hit (%d%%)" % roundi(cb.charge() * 100.0)}.get(nxt, "")
	if cb.route.size() > 0 and cb.combo_t > 0.0:
		var names := []
		for r in cb.route:
			names.append(cb.MOVE_NAMES.get(r, r))
		_text(fc + Vector2(0, -54), " › ".join(names), 12, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER)
	_text(fc + Vector2(0, 36), hint, 12, Color(0.8, 0.85, 0.9, 0.75), HORIZONTAL_ALIGNMENT_CENTER)

	# Overdrive meter (bottom left)
	var ux := 30.0
	var uy := sz.y - 60.0
	var ready := player.ult >= 100.0
	var ucol := Color(0.6, 0.95, 1.0) if not ready else (Color(1, 1, 1) if fmod(t, 0.4) < 0.2 else Color(0.6, 0.95, 1.0))
	_text(Vector2(ux, uy - 10), "OVERDRIVE", 14, ucol)
	var pw := 0.0
	if tun.banked_speed:
		_glyph(Vector2(ux + 102, uy - 15), "triangle", 8.0, 1.0)
		pw = 18.0
	else:
		pw = _pill(Vector2(ux + 92, uy - 10), "L3", ucol)
	if ready:
		_text(Vector2(ux + 100 + pw, uy - 10), "READY", 14, ucol)
	if tun.banked_speed:
		# SURGE: banked kill speed, spent on L3
		var sy := uy - 52.0
		var scl := Color(0.78, 1.0, 0.4) if not player.surging else Color(1, 1, 1)
		_text(Vector2(ux, sy - 10), "SURGE", 14, scl)
		_pill(Vector2(ux + 60, sy - 10), "L3 hold", scl)
		_bar(Rect2(ux, sy, 260, 10), player.surge / tun.surge_max, scl)
	_bar(Rect2(ux, uy, 260, 10), player.ult / 100.0, ucol)
	_text(Vector2(ux, uy + 30), "KILLS %d" % player.kills, 15, hud)

	# Tempo rank (right side)
	var ri := player.rank_index()
	var rcol: Color = RANK_COLORS[ri]
	var rx := sz.x - 150.0
	var ry := 150.0
	_text(Vector2(rx, ry), player.rank(), int(96 + rank_pop * 40), rcol, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(rx + 50, ry - 50), "TEMPO", 13, Color(rcol.r, rcol.g, rcol.b, 0.8))
	var tb := Rect2(rx - 70, ry + 14, 140, 8)
	_bar(tb, player.tempo / 100.0, rcol)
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

	# Arena status + results
	if main != null and main.has_method("arena_status"):
		var has_progress: bool = main.has_method("progress")
		var stxt: String = main.arena_status()
		if stxt != "":
			_text(Vector2(c.x, 72 if has_progress else 30), stxt, 18, Color(1.0, 0.85, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
		if not has_progress:
			var el2: float = main.elapsed
			_text(Vector2(c.x, 54), "%d:%05.2f" % [int(el2 / 60.0), fmod(el2, 60.0)], 16, hud, HORIZONTAL_ALIGNMENT_CENTER)
		var res: Dictionary = main.results
		if not res.is_empty():
			_draw_results(res, sz, c)
	# Run progress + time (top center)
	if main != null and main.has_method("progress"):
		var pr: float = main.progress()
		var pb := Rect2(c.x - 220, 18, 440, 6)
		_bar(pb, pr, Color(0.5, 1.0, 0.6))
		var el: float = main.elapsed
		_text(Vector2(c.x, 46), "%d:%05.2f" % [int(el / 60.0), fmod(el, 60.0)], 18, hud, HORIZONTAL_ALIGNMENT_CENTER)
		if Game.best_time > 0.0:
			_text(Vector2(c.x + 220, 46), "best %d:%05.2f" % [int(Game.best_time / 60.0), fmod(Game.best_time, 60.0)], 13, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_RIGHT)
		if not Game.enemies_enabled:
			_text(Vector2(c.x - 220, 46), "ENEMIES OFF", 13, Color(1, 0.8, 0.4), HORIZONTAL_ALIGNMENT_LEFT)
	var my := 100.0
	var max_msgs := 4
	for b in get_tree().get_nodes_in_group("boss"):
		if b.has_method("bar_info"):
			var bi: Dictionary = b.bar_info()
			_draw_boss_bar(bi, c)
			my = 186.0   # messages below the boss bar, not over it
			if bi.has("vuln"):
				max_msgs = 1   # (the banner is the message that matters now)
			continue
		if b is Ace and (b as Ace).is_alive():
			_draw_boss(b as Ace, c)
			my = 162.0
			break
	for mi in mini(messages.size(), max_msgs):
		var m: Array = messages[mi]
		var mc: Color = m[1]
		mc.a = clampf(m[2], 0.0, 1.0)
		_text(Vector2(c.x, my), m[0], 18, mc, HORIZONTAL_ALIGNMENT_CENTER)
		my += 24.0

	# Controls legend (top left)
	if show_help:
		var lx := 20.0
		var ly := 30.0
		var lines := [
			["L-stick", "fly (past halfway = boost)"],
			["R1 / L1", "climb / descend"],
			["L2", "tap dodge · hold+stick drift · hold brake"],
			["✕", "JAB (×3 = RUSH) · hold: HEAVY · stick sideways: HOOK · dive/rise into it: SPIKE/LAUNCHER"],
			["△", "GRAB: catch it, throw it where you push (spends tempo)"],
			["R2", "machine gun (wears down, can't kill)"],
			["R3", "hard lock (attacks soft-lock where you push the stick)"],
			["Select", "menu: tuning, sound mixer, levels (Esc on keyboard)   D-pad down  enemies on/off   D-pad up  next level"],
		]
		if player.tuning.banked_speed:
			lines.insert(3, ["L3", "hold: SURGE (kills bank speed)   △ OVERDRIVE"])
		else:
			lines.insert(3, ["L3", "OVERDRIVE"])
		for ln in lines:
			var w := _pill(Vector2(lx, ly), ln[0])
			_text(Vector2(lx + w + 8, ly), ln[1], 12, Color(1, 1, 1, 0.65))
			ly += 21.0
	if player.dead and (main == null or not main.has_method("arena_status")):
		_text(c + Vector2(0, -90), "MECH DOWN", 32, Color(1, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER)


## Boss bar: name, HP (phase marker at half), guard, and its current opening.
## A generic boss bar: name, status, integrity, and a line of what's left.
func _draw_boss_bar(info: Dictionary, c: Vector2) -> void:
	var w := 420.0
	var y := 96.0
	_text(Vector2(c.x - w * 0.5, y), info["name"], 16, Color(1.0, 0.55, 0.35), HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(c.x + w * 0.5, y), info["status"], 15, Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_RIGHT)
	_bar(Rect2(c.x - w * 0.5, y + 10, w, 12), float(info["frac"]), Color(1.0, 0.6, 0.25))
	_text(Vector2(c.x - w * 0.5, y + 38), info["sub"], 12, Color(1, 0.9, 0.7, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	if info.has("progress"):
		# how close it is to winning: the storehouse at the right end
		var pb := Rect2(c.x - w * 0.5, y + 48, w, 6)
		var pr := float(info["progress"])
		_bar(pb, pr, Color(1.0, 0.35, 0.3) if pr > 0.75 else Color(1.0, 0.75, 0.4))
		_text(Vector2(c.x + w * 0.5, y + 68), "STOREHOUSE %d%%" % roundi(pr * 100.0), 11, Color(1, 0.8, 0.7, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)
	if info.has("vuln"):
		_draw_vuln(info["vuln"], c)


## A boss is open to you RIGHT NOW: a big banner with the time left draining,
## and the target ringed on screen (or a big arrow at the edge pointing to it).
func _draw_vuln(v: Dictionary, c: Vector2) -> void:
	var sz := draw.size
	var t := Time.get_ticks_msec() / 1000.0
	var warn: bool = v["warn"]
	var col := Color(1.0, 0.25, 0.2) if warn else Color(1.0, 0.55, 0.85)
	var pulse := 0.65 + 0.35 * sin(t * (18.0 if warn else 7.0))
	var y := 250.0
	_text(Vector2(c.x, y), String(v["text"]), 34, Color(col.r, col.g, col.b, pulse), HORIZONTAL_ALIGNMENT_CENTER)
	var bw := 360.0
	_bar(Rect2(c.x - bw * 0.5, y + 14, bw, 8), float(v["frac"]), col)
	var cam := player.rig.cam
	var pos: Vector3 = v["pos"]
	var d := cam.global_position.distance_to(pos)
	var margin := 60.0
	if not cam.is_position_behind(pos):
		var sp := cam.unproject_position(pos)
		if sp.x > margin and sp.x < sz.x - margin and sp.y > margin and sp.y < sz.y - margin:
			var r := clampf(2600.0 / maxf(d, 1.0), 26.0, 95.0)
			draw.draw_arc(sp, r, 0.0, TAU, 40, Color(col.r, col.g, col.b, pulse), 4.0)
			for k in 4:
				var a := t * 2.0 + k * PI * 0.5
				var dd := Vector2(cos(a), sin(a))
				draw.draw_line(sp + dd * (r + 6.0), sp + dd * (r + 22.0), col, 4.0)
			_text(sp + Vector2(0, -r - 12.0), String(v["label"]), 18, col, HORIZONTAL_ALIGNMENT_CENTER)
			return
	var local := cam.global_basis.inverse() * (pos - cam.global_position)
	var dir2 := Vector2(local.x, -local.y)
	if dir2.length() < 0.001:
		dir2 = Vector2(0, 1)
	dir2 = dir2.normalized()
	var half := sz * 0.5 - Vector2(margin, margin)
	var k2 := minf(half.x / maxf(absf(dir2.x), 0.001), half.y / maxf(absf(dir2.y), 0.001))
	var ep := c + dir2 * k2
	var s := 34.0 + 6.0 * pulse
	var perp := Vector2(-dir2.y, dir2.x)
	draw.draw_colored_polygon(PackedVector2Array([ep + dir2 * s, ep - dir2 * s * 0.6 + perp * s * 0.75, ep - dir2 * s * 0.6 - perp * s * 0.75]), col)
	_text(ep - dir2 * (s + 18.0) + Vector2(0, 6), String(v["label"]), 18, col, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_boss(b: Ace, c: Vector2) -> void:
	var w := 420.0
	var y := 96.0
	_text(Vector2(c.x - w * 0.5, y), b.boss_name(), 16, Color(1.0, 0.4, 0.4), HORIZONTAL_ALIGNMENT_LEFT)
	var st := ""
	var stc := Color(1, 1, 1)
	if b.staggered():
		st = "STAGGERED — HIT IT"
		stc = Color(1.0, 0.85, 0.3)
	elif b.spent():
		st = "SPENT — PUNISH"
		stc = Color(1.0, 0.7, 0.4)
	elif b.phase == 2:
		st = "LIMIT BREAK"
		stc = Color(1.0, 0.35, 0.3)
	if st != "":
		_text(Vector2(c.x + w * 0.5, y), st, 15, stc, HORIZONTAL_ALIGNMENT_RIGHT)
	var hb := Rect2(c.x - w * 0.5, y + 10, w, 12)
	_bar(hb, b.hp / b.max_hp, Color(0.95, 0.2, 0.25))
	draw.draw_line(Vector2(c.x, hb.position.y - 2), Vector2(c.x, hb.end.y + 2), Color(1, 1, 1, 0.6), 2.0)
	var gb := Rect2(c.x - w * 0.5, y + 26, w * 0.6, 5)
	_bar(gb, b.guard / b.guard_max, Color(1.0, 0.85, 0.35) if not b.staggered() else Color(1, 1, 1, 0.3))
	_text(Vector2(gb.end.x + 8, y + 32), "FOCUS", 11, Color(1, 0.85, 0.4, 0.8), HORIZONTAL_ALIGNMENT_LEFT)


## "!" over enemies winding up an attack, and edge arrows for enemies off screen.
## Incoming missiles: a red diamond on each (or an arrow at the screen edge), and a count.
func _draw_missiles(sz: Vector2, c: Vector2, t: float) -> void:
	var cam := player.rig.cam
	var n := 0
	for m in get_tree().get_nodes_in_group("missile"):
		if not is_instance_valid(m) or m.get("lost") or not m.is_alive():
			continue
		var mp: Vector3 = (m as Node3D).global_position
		var d := mp.distance_to(player.global_position)
		if d > 160.0:
			continue
		n += 1
		var col := Color(1.0, 0.25, 0.2, 0.9 if d < Missile.SHAKE_RANGE else 0.6)
		if not cam.is_position_behind(mp):
			var sp := cam.unproject_position(mp)
			if Rect2(Vector2.ZERO, sz).has_point(sp):
				var r := 9.0 if d < Missile.SHAKE_RANGE else 6.0
				draw.draw_polyline(PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0), sp + Vector2(0, -r)]), col, 2.0)
				continue
		var local := cam.global_basis.inverse() * (mp - cam.global_position)
		var dir2 := Vector2(local.x, -local.y).normalized()
		if dir2.length() < 0.1:
			dir2 = Vector2.DOWN
		var e := c + dir2 * minf(sz.x, sz.y) * 0.42
		draw.draw_line(e, e - dir2.rotated(0.5) * 14.0, col, 3.0)
		draw.draw_line(e, e - dir2.rotated(-0.5) * 14.0, col, 3.0)
	if n > 0:
		var a := 0.65 + 0.35 * sin(t * 16.0)
		_text(Vector2(c.x, sz.y - 150), "MISSILE ×%d" % n if n > 1 else "MISSILE", 18, Color(1.0, 0.3, 0.25, a), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_threats(sz: Vector2, c: Vector2, t: float) -> void:
	var cam := player.rig.cam
	var margin := 40.0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_alive():
			continue
		var pos: Vector3 = e.aim_center()
		var d := player.global_position.distance_to(pos)
		if d > 260.0:
			continue
		var col: Color = e.get("hud_color")
		var thr: float = e.get("threat")
		var on_screen := false
		var sp := Vector2.ZERO
		if not cam.is_position_behind(pos):
			sp = cam.unproject_position(pos)
			on_screen = sp.x > margin and sp.x < sz.x - margin and sp.y > margin and sp.y < sz.y - margin
		if on_screen:
			if thr > 0.2:
				var pulse := 0.6 + 0.4 * sin(t * 30.0)
				_text(sp + Vector2(0, -28), "!", int(26 + thr * 12), Color(1, 0.25, 0.2, pulse), HORIZONTAL_ALIGNMENT_CENTER)
			continue
		# Direction on screen: project into camera space.
		var local := cam.global_basis.inverse() * (pos - cam.global_position)
		var dir2 := Vector2(local.x, -local.y)
		if dir2.length() < 0.001:
			dir2 = Vector2(0, 1)
		dir2 = dir2.normalized()
		var half := sz * 0.5 - Vector2(margin, margin)
		var k := minf(half.x / maxf(absf(dir2.x), 0.001), half.y / maxf(absf(dir2.y), 0.001))
		var ep := c + dir2 * k
		var size := clampf(22.0 - d * 0.05, 10.0, 20.0)
		var acol := col
		if thr > 0.2:
			acol = Color(1, 0.2, 0.15) if fmod(t, 0.16) < 0.09 else col
			size += 8.0 * thr
		var perp := Vector2(-dir2.y, dir2.x)
		var tri := PackedVector2Array([ep + dir2 * size, ep - dir2 * size * 0.6 + perp * size * 0.7, ep - dir2 * size * 0.6 - perp * size * 0.7])
		draw.draw_colored_polygon(tri, acol)


func _draw_results(res: Dictionary, sz: Vector2, c: Vector2) -> void:
	var w := 440.0
	var h := 354.0
	var rect := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	draw.draw_rect(rect, Color(0.02, 0.03, 0.05, 0.85))
	draw.draw_rect(rect, Color(1, 1, 1, 0.3), false, 1.5)
	var y := rect.position.y + 44.0
	var cleared: bool = res["cleared"]
	var title: String = res.get("title", "ARENA CLEAR") if cleared else (res["title"] if res.has("title") and res["title"] != "FINISH" else "DOWN ON WAVE %d" % res["wave"])
	_text(Vector2(c.x, y), title, 26, Color(0.5, 1.0, 0.6) if cleared else Color(1, 0.4, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
	y += 64.0
	if cleared:
		_text(Vector2(c.x, y), str(res["grade"]), 64, RANK_COLORS[clampi(["D", "C", "B", "A", "S", "SS", "SSS"].find(res["grade"]), 0, 4)], HORIZONTAL_ALIGNMENT_CENTER)
		y += 30.0
	var rows := [
		["Time", "%d:%05.2f" % [int(res["time"] / 60.0), fmod(res["time"], 60.0)]],
		["Damage taken", "%d  (%d hits)" % [roundi(res["damage"]), res["hits"]]],
		["Perfect dodges", str(res["perfect"])],
		["Deaths", str(res.get("deaths", 0))],
		["Kills", str(res["kills"])],
		["Average tempo", "%d" % roundi(res["avg_tempo"])],
		["Time at S", "%.1fs" % res["time_at_s"]],
	]
	for row in rows:
		_text(Vector2(rect.position.x + 40, y), row[0], 15, Color(1, 1, 1, 0.7))
		_text(Vector2(rect.end.x - 40, y), row[1], 15, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_RIGHT)
		y += 24.0
	_text(Vector2(c.x, rect.end.y - 16), "Start (or Esc → Restart) to go again", 13, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
