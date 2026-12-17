class_name Hud
extends CanvasLayer
## Everything on screen, drawn immediate-mode in one Control for easy tweaking.

var player: PlayerMech
var main: Node
var draw: Control
var messages: Array = []   # [text, color, time_left]
var hit_t := 0.0
var dmg_t := 0.0
var numbers: Array = []   # [world_pos, amount, color, time_left]


func _ready() -> void:
	layer = 5
	draw = Control.new()
	draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_on_draw)
	add_child(draw)
	Game.message.connect(func(t: String, c: Color): messages.push_front([t, c, 4.0]); messages.resize(mini(messages.size(), 6)))
	Game.hit_confirmed.connect(func(): hit_t = 0.12)
	player.damaged.connect(func(_a): dmg_t = 0.25)
	Game.damage_number.connect(func(pos: Vector3, amt: float, col: Color): numbers.append([pos, amt, col, 0.9]))


func _process(dt: float) -> void:
	hit_t = maxf(0.0, hit_t - dt)
	dmg_t = maxf(0.0, dmg_t - dt)
	for m in messages:
		m[2] -= dt
	messages = messages.filter(func(m): return m[2] > 0.0)
	for n in numbers:
		n[3] -= dt
		n[0] += Vector3.UP * dt * 3.0
	numbers = numbers.filter(func(n): return n[3] > 0.0)
	draw.queue_redraw()


func _text(pos: Vector2, s: String, size := 16, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		p.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		p.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw.draw_string(font, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, col.a * 0.7))
	draw.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _bar(rect: Rect2, frac: float, col: Color, back := Color(0, 0, 0, 0.45)) -> void:
	draw.draw_rect(rect, back)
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
	var hud_col := Color(0.75, 0.95, 1.0, 0.85)
	var warn := Color(1.0, 0.35, 0.28)

	if dmg_t > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 0.1, 0.05, dmg_t * 0.6))

	# --- Crosshair: AC-style bracket box ---------------------------------
	var bw := 46.0
	var bh := 30.0
	var bl := 12.0
	var cc := Color(1.0, 0.6, 0.2, 0.95) if player.aim_target != null else hud_col
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := c + Vector2(bw * sx, bh * sy)
			draw.draw_line(corner, corner - Vector2(bl * sx, 0), cc, 2.0)
			draw.draw_line(corner, corner - Vector2(0, bl * sy), cc, 2.0)
	draw.draw_circle(c, 2.0, cc)
	if hit_t > 0.0:
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw.draw_line(c + d * 7.0, c + d * 15.0, Color(1, 1, 1, hit_t / 0.12), 2.0)
	if player.aim_target != null and player.rig.cam != null:
		var tp: Vector3 = player.aim_target.aim_center()
		if not player.rig.cam.is_position_behind(tp):
			var sp := player.rig.cam.unproject_position(tp)
			var r := 14.0
			var pts := PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0), sp + Vector2(0, -r)])
			draw.draw_polyline(pts, Color(1, 0.55, 0.15), 2.0)
			var e = player.aim_target
			if "hp" in e and "max_hp" in e:
				_bar(Rect2(sp + Vector2(-30, -r - 12), Vector2(60, 5)), e.hp / e.max_hp, Color(1, 0.45, 0.2))
			var dist := player.global_position.distance_to(tp)
			_text(sp + Vector2(r + 4, 5), "%.0fm" % dist, 13, Color(1, 0.7, 0.4))

	if player.missile_lock != null and player.rig.cam != null:
		var mp: Vector3 = player.missile_lock.aim_center()
		if not player.rig.cam.is_position_behind(mp):
			var sp2 := player.rig.cam.unproject_position(mp)
			draw.draw_rect(Rect2(sp2 - Vector2(20, 20), Vector2(40, 40)), Color(1, 0.85, 0.5, 0.9), false, 1.5)
			_text(sp2 + Vector2(-20, 34), "MSL LOCK", 11, Color(1, 0.85, 0.5))
	for n in numbers:
		if not player.rig.cam.is_position_behind(n[0]):
			var np := player.rig.cam.unproject_position(n[0])
			var ncol: Color = n[2]
			ncol.a = clampf(n[3] * 2.0, 0.0, 1.0)
			_text(np, "%d" % roundi(n[1]), 26 if n[1] >= 150.0 else 20, ncol, HORIZONTAL_ALIGNMENT_CENTER)
	if player.leap_charge >= 0.0:
		var lf := clampf(player.leap_charge / PlayerMech.LEAP_MAX, 0.0, 1.0)
		_bar(Rect2(c + Vector2(-40, bh + 12), Vector2(80, 5)), lf, Color(1, 0.85, 0.4) if lf < 1.0 else Color(0.5, 1, 0.5))

	# Speed / altitude beside the brackets
	_text(c + Vector2(-bw - 16, 5), "%d km/h" % roundi(player.horizontal_speed() * 3.6), 15, hud_col, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(c + Vector2(bw + 16, 5), "ALT %.0f" % player.global_position.y, 15, hud_col)
	if player.overheated and fmod(t, 0.5) < 0.3:
		_text(c + Vector2(0, bh + 30), "EN DEPLETED", 18, warn, HORIZONTAL_ALIGNMENT_CENTER)
	elif player.stun > 0.0:
		_text(c + Vector2(0, bh + 30), "HARD LANDING", 16, Color(1, 0.8, 0.4), HORIZONTAL_ALIGNMENT_CENTER)
	elif player.load_mult < 0.999:
		_text(c + Vector2(0, bh + 30), "OVERWEIGHT  -%d%% speed" % roundi((1.0 - player.load_mult) * 100.0), 14, Color(1, 0.7, 0.3), HORIZONTAL_ALIGNMENT_CENTER)

	# --- AP / EN / lift --------------------------------------------------
	var bx := c.x - 200.0
	var by := sz.y - 96.0
	_text(Vector2(bx, by - 6), "AP", 14, hud_col)
	_text(Vector2(bx + 400, by - 6), "%d / %d" % [roundi(player.ap), roundi(player.ap_max)], 14, hud_col, HORIZONTAL_ALIGNMENT_RIGHT)
	var ap_frac := player.ap / player.ap_max
	_bar(Rect2(bx, by, 400, 10), ap_frac, Color(0.85, 0.9, 0.95) if ap_frac > 0.3 else warn)
	by += 30.0
	var en_col := Color(0.35, 0.8, 1.0)
	if player.overheated:
		en_col = warn if fmod(t, 0.3) < 0.18 else Color(0.6, 0.15, 0.1)
	_text(Vector2(bx, by - 6), "EN", 14, hud_col)
	_bar(Rect2(bx, by, 400, 12), player.en / player.en_max, en_col)
	var redline_x := bx + 400.0 * player.tuning.overheat_recover_frac
	if player.overheated:
		draw.draw_line(Vector2(redline_x, by - 3), Vector2(redline_x, by + 15), warn, 2.0)
	by += 20.0
	var lift_max := player.s("jump_boost_max_time")
	var lift_frac := 1.0 - player.jump_boost_used / lift_max
	_text(Vector2(bx, by + 9), "LIFT", 11, Color(1, 0.85, 0.45, 0.8))
	_bar(Rect2(bx + 36, by, 364, 5), lift_frac, Color(1, 0.8, 0.35, 0.85))

	# --- Arms --------------------------------------------------------------
	var ax := 24.0
	var ay := sz.y - 150.0
	for arm in ["R", "L"]:
		var w: WeaponData = player.arms[arm]
		var key := "LMB/RT" if arm == "R" else "RMB/LT"
		_text(Vector2(ax, ay), "%s-ARM  [%s]" % [arm, key], 13, Color(0.7, 0.8, 0.85))
		if w == null:
			ay += 60
			continue
		var qcol: Color = Loot.QUALITY_COLORS[w.quality]
		_text(Vector2(ax, ay + 20), w.display_name + ("  · " + w.quirk if w.quirk != "" else ""), 16, qcol)
		var st: Dictionary = player.arm_state[arm]
		match w.category():
			"melee":
				var cd: float = st["cd"]
				if cd > 0.0:
					_bar(Rect2(ax, ay + 30, 220, 6), 1.0 - cd / w.cooldown, w.color)
				elif w.kind == "pile":
					var vel_now := player.velocity.length()
					_text(Vector2(ax, ay + 44), "IMPACT %d" % roundi(w.damage + w.speed_bonus * vel_now), 20, Color(1, 0.65, 0.3))
					_text(Vector2(ax + 130, ay + 44), "(speed = damage)", 12, Color(1, 0.75, 0.5, 0.7))
				else:
					_text(Vector2(ax, ay + 42), "READY  (EN %d)" % roundi(w.en_cost), 14, Color(0.5, 0.9, 1.0))
			"grapple":
				if player.grapple_arm == arm:
					_text(Vector2(ax, ay + 44), "TETHERED  %d m" % roundi(player.aim_center().distance_to(player.anchor)), 18, w.color)
				elif st["cd"] > 0.0:
					_bar(Rect2(ax, ay + 30, 220, 6), 1.0 - st["cd"] / w.cooldown, w.color)
				else:
					_text(Vector2(ax, ay + 44), "READY  (%d m)" % roundi(w.max_range), 16, w.color)
			_:
				if st["reload"] > 0.0:
					_bar(Rect2(ax, ay + 30, 220, 6), 1.0 - st["reload"] / w.reload_time, Color(1, 0.7, 0.3))
					_text(Vector2(ax + 230, ay + 38), "RELOADING", 13, Color(1, 0.7, 0.3))
				else:
					_text(Vector2(ax, ay + 44), "%d / %d" % [st["ammo"], w.mag_size], 20, hud_col)
					if w.category() == "charge" and st["charge"] > 0.0:
						var cf: float = st["charge"]
						_bar(Rect2(ax + 70, ay + 34, 150, 8), cf, w.color if cf < 1.0 else Color(1, 1, 1))
						_text(Vector2(ax + 228, ay + 44), "%d" % roundi(w.damage * lerpf(0.2, 1.0, cf * cf)), 15, w.color)
		ay += 66.0

	# --- Loadout (top left) -----------------------------------------------
	var ly := 30.0
	_text(Vector2(24, ly), "SECTOR %02d" % Game.sector, 18, hud_col)
	ly += 26.0
	for slot in ["BOOSTER", "GENERATOR", "FRAME"]:
		var p: PartData = player.parts[slot]
		_text(Vector2(24, ly), Loot.SLOT_NAMES[slot].to_upper(), 12, Color(0.6, 0.7, 0.75))
		if p:
			_text(Vector2(110, ly), p.display_name, 14, Loot.QUALITY_COLORS[p.quality])
		ly += 20.0
	var over := player.load_weight > player.load_cap
	_text(Vector2(24, ly + 4), "LOAD  %.1f / %.1f" % [player.load_weight, player.load_cap], 14, warn if over else hud_col)

	# --- Timer / help (top right) ------------------------------------------
	if main != null and "elapsed" in main:
		var el: float = main.elapsed
		_text(Vector2(sz.x - 24, 30), "%02d:%05.2f" % [int(el / 60.0), fmod(el, 60.0)], 18, hud_col, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(sz.x - 24, 52), "Reach the green beacon", 13, Color(0.5, 1.0, 0.6, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(sz.x - 24, sz.y - 20), "F1 tuning · F5 restart sector · F6 stock loadout · Esc free mouse", 12, Color(1, 1, 1, 0.45), HORIZONTAL_ALIGNMENT_RIGHT)

	# --- Messages (top center) ---------------------------------------------
	var my := 40.0
	for m in messages:
		var col: Color = m[1]
		col.a = clampf(m[2], 0.0, 1.0)
		_text(Vector2(c.x, my), m[0], 17, col, HORIZONTAL_ALIGNMENT_CENTER)
		my += 22.0

	# --- Pickup comparison panel -------------------------------------------
	if player.current_pickup != null:
		_draw_pickup(sz)

	if player.dead:
		_text(c + Vector2(0, -80), "MECH DOWN — REBOOTING", 28, warn, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_pickup(sz: Vector2) -> void:
	var item: Resource = player.current_pickup.item
	var px := sz.x - 400.0
	var py := sz.y * 0.3
	var lines := []   # [text, color, size]
	var qcol: Color = Loot.QUALITY_COLORS[int(item.get("quality"))]
	if item is WeaponData:
		var w := item as WeaponData
		lines.append([w.display_name, qcol, 18])
		lines.append(["WEAPON · %s%s" % [w.kind_label().to_upper(), ("  · " + w.quirk) if w.quirk != "" else ""], Color(0.7, 0.8, 0.85), 13])
		# Compare against the arm it would replace by default: same type of arm (melee vs ranged).
		var cmp_arm := "R"
		var r: WeaponData = player.arms["R"]
		var l: WeaponData = player.arms["L"]
		if l != null and (r == null or (l.category() == w.category() and r.category() != w.category())):
			cmp_arm = "L"
		var cur: WeaponData = player.arms[cmp_arm]
		var cur_rows := cur.stat_rows() if cur != null and cur.kind == w.kind else []
		lines.append(["vs %s-ARM: %s" % [cmp_arm, cur.display_name if cur else "empty"], Color(0.6, 0.65, 0.7), 12])
		_rows_to_lines(lines, w.stat_rows(), cur_rows)
		var how := {
			"railgun": "Hold fire to charge, release to fire a piercing beam",
			"missiles": "Seeks the target in the MSL LOCK box",
			"pile": "No homing. Damage grows with your speed: boost in, then strike",
			"grapple": "Fire at a wall: hold to reel in, release to fling, jump to hop off. Fire at a drone: yank it to you",
			"blade": "Homing lunge and slash",
		}
		if how.has(w.kind):
			for sentence in (how[w.kind] as String).split(". "):
				lines.append([sentence, Color(1, 0.85, 0.45), 13])
		lines.append(["[E] equip R-ARM      [Q] equip L-ARM", Color(1, 1, 1), 15])
	elif item is PartData:
		var p := item as PartData
		lines.append([p.display_name, qcol, 18])
		lines.append(["PART · %s (replaces %s)" % [Loot.SLOT_NAMES[p.slot].to_upper(), (player.parts[p.slot] as PartData).display_name], Color(0.7, 0.8, 0.85), 13])
		if p.leg_type == "reverse":
			lines.append(["REVERSE-JOINT: hold jump to crouch, release to leap", Color(1, 0.85, 0.45), 13])
		for row in p.stat_rows():
			var label: String = row[0]
			var v: float = row[1]
			var lower: bool = row[2]
			if row[3] == "mult":
				var pct := (v - 1.0) * 100.0
				var good := (pct > 0.0) != lower
				lines.append(["  %s  %+d%%" % [label, roundi(pct)], Color(0.5, 1, 0.55) if good else Color(1, 0.45, 0.35), 15])
			else:
				var cur_w: float = (player.parts[p.slot] as PartData).weight
				lines.append(["  %s  %.1f  (%+.1f)" % [label, v, v - cur_w], Color(0.85, 0.9, 0.95), 15])
		lines.append(["[E] or [Q] install", Color(1, 1, 1), 15])
	var h := 16.0
	for ln in lines:
		h += float(ln[2]) + 8.0
	draw.draw_rect(Rect2(px - 12, py - 22, 388, h), Color(0.02, 0.03, 0.04, 0.72))
	draw.draw_rect(Rect2(px - 12, py - 22, 3, h), qcol)
	var y := py
	for ln in lines:
		_text(Vector2(px, y), ln[0], ln[2], ln[1])
		y += float(ln[2]) + 8.0


func _rows_to_lines(lines: Array, rows: Array, cur_rows: Array) -> void:
	var cur := {}
	for r in cur_rows:
		cur[r[0]] = r[1]
	for row in rows:
		var label: String = row[0]
		var v: float = row[1]
		var lower: bool = row[2]
		var fmt: String = row[3]
		var txt := "  %s  %s" % [label, fmt % v]
		var col := Color(0.85, 0.9, 0.95)
		if cur.has(label):
			var d: float = v - float(cur[label])
			if absf(d) > 0.0001 * maxf(1.0, absf(v)):
				var good := (d > 0.0) != lower
				col = Color(0.5, 1, 0.55) if good else Color(1, 0.45, 0.35)
				txt += "  (%s%s)" % ["+" if d > 0 else "", ("%.2f" if absf(d) < 10 else "%.0f") % d]
		lines.append([txt, col, 15])
