class_name RaceHud
extends CanvasLayer
## What the pilot needs mid-race and nothing else. See docs/HUD.md.
## Armor stands left of the machine and boost energy right of it, at fixed screen
## positions. Both rest see-through and turn solid when they change or run low.
## Sizes are fractions of screen height, because the camera's vertical view is what
## sets the size of the machine on screen.

const FONT_PATH := "res://fonts/BarlowCondensed-Bold.ttf"

const INK := Color("14161f")
const PAPER := Color("fff6e6")
const ENERGY := Color("35e0e6")
const LOST := Color("ff8a1f")
const LOW := Color("ff3b3b")
const AHEAD := Color("5cf08c")

const GAUGE_OFFSET := 0.14   # machine centre line to the inner edge of a gauge
const GAUGE_TOP := 0.445
const GAUGE_HEIGHT := 0.135
const LOST_HOLD := 0.35       # seconds the lost armor stays before draining
const LOST_DRAIN := 1.2       # bar lengths per second
const REST_FADE := 0.5        # seconds from solid back to resting
const LAP_SHOWN := 3.0
const MESSAGE_SHOWN := 4.0
const SPEED_REFRESH := 0.08   # seconds between speed readings, so the digits can be read
const BURN_WARNING := 1.0     # armor turns red with this many seconds of burn left


## One bar. `alert` runs 0 (resting, see-through) to 1 (solid).
class Gauge:
	var value := 1.0
	var trail := 1.0      # top of the part just lost
	var alert := 0.0
	var low := false
	var shows_loss := false
	var _hold := 0.0

	func _init(loss := false) -> void:
		shows_loss = loss

	func update(now: float, threshold: float, dt: float) -> void:
		low = now < threshold
		if now < value - 0.0001:
			_hold = LOST_HOLD
		value = now
		_hold = maxf(0.0, _hold - dt)
		if _hold <= 0.0:
			trail = move_toward(trail, value, LOST_DRAIN * dt)
		trail = maxf(trail, value) if shows_loss else value
		if low or _hold > 0.0 or trail > value + 0.002:
			alert = 1.0
		else:
			alert = move_toward(alert, 0.0, dt / REST_FADE)


var race: Race
var player: RacerMech
var draw: Control
var font: Font = ThemeDB.fallback_font
var armor := Gauge.new(true)   # energy is spent on purpose, so only armor shows its loss
var energy := Gauge.new()
var boss := Gauge.new(true)
var boss_segments := 0
var boss_title := ""
var _lap_seen := 1
var _lap_shown := 0.0
var _speed := 0
var _speed_t := 0.0
var _message := ""
var _message_color := PAPER
var _message_t := 0.0


func _ready() -> void:
	layer = 5
	add_to_group("race_hud")
	# Loaded here, not preloaded: a preload breaks scripts until the first import.
	if ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH)
	draw = Control.new()
	draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw.draw.connect(_on_draw)
	add_child(draw)
	Game.message.connect(_on_message)


## Only setup feedback and errors come through here ("tuning saved", a course that
## failed to load). Nothing in ordinary racing sends one.
func _on_message(text: String, color: Color) -> void:
	_message = text
	_message_color = color
	_message_t = MESSAGE_SHOWN


func _process(dt: float) -> void:
	if player == null or race == null:
		return
	_update_boss(dt)
	var cap := maxf(player.tuning.fuel_max, 0.01)
	energy.update(player.fuel / cap, _ignition_price() / cap, dt)
	var armor_cap := maxf(player.tuning.armor_max, 0.01)
	var warn := player.tuning.impact_charge_cost
	if player.armor_overboost:
		warn = maxf(warn, _burn_rate() * BURN_WARNING)
	armor.update(player.protection_charge() / armor_cap, warn / armor_cap, dt)
	if player.armor_overboost:
		armor.alert = 1.0
	if race.lap != _lap_seen:
		_lap_seen = race.lap
		_lap_shown = LAP_SHOWN
	_lap_shown = maxf(0.0, _lap_shown - dt)
	_message_t = maxf(0.0, _message_t - dt)
	_speed_t -= dt
	if _speed_t <= 0.0:
		_speed_t = SPEED_REFRESH
		_speed = roundi(player.kmh())
	draw.queue_redraw()


func show_clearance_failure(messages: PackedStringArray) -> void:
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.anchor_left=0.12
	panel.anchor_right=0.88
	panel.anchor_top=0.12
	panel.anchor_bottom=0.88
	panel.offset_left=0
	panel.offset_right=0
	panel.offset_top=0
	panel.offset_bottom=0
	var report := RichTextLabel.new()
	report.add_theme_font_size_override("normal_font_size",18)
	report.text="CANNOT DRIVE — blocked spawn/reset markers\n\n"+"\n\n".join(messages)+"\n\nStop the playtest (F8). In the layout root Inspector, use Select Next Blocked Marker and press F in the 3D viewport to locate it. Fix the marker or world collision and drive again."
	panel.add_child(report)
	draw.hide()

func _on_draw() -> void:
	if player == null or race == null:
		return
	var size := draw.size
	var unit := size.y / 900.0
	if race._fade > 0.0:
		draw.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, race._fade * 0.7))
	match race.state:
		"countdown":
			_text(Vector2(size.x * 0.5, size.y * 0.42), str(int(ceil(race.count_t))), 120 * unit, 0.5)
		"finished", "arrived":
			_draw_result(size, unit)
		_:
			_draw_gauges(size, unit)
			_draw_speed(size, unit)
			_draw_standing(size, unit)
			if boss_segments > 0: _draw_boss(size, unit)
			_draw_events(size, unit)
	if _message_t > 0.0:
		_text(Vector2(size.x * 0.5, size.y - 110 * unit), _message, 22 * unit, 0.5, _message_color)


## Armor spent per second while it feeds boost.
func _burn_rate() -> float:
	return player.tuning.hybrid_sustain_burn if Game.boost_input_mode == "hybrid" else player.tuning.sustain_burn


## Bottom centre, straight down from the machine. Right-aligned so the digits hold their place.
func _draw_speed(size: Vector2, unit: float) -> void:
	var at := Vector2(size.x * 0.5 + 34 * unit, size.y - 40 * unit)
	_text(at, str(_speed), 54 * unit, 1.0)
	_text(at + Vector2(6 * unit, 0), "km/h", 20 * unit)


func _ignition_price() -> float:
	return player.tuning.hybrid_ignition_cost if Game.boost_input_mode == "hybrid" else player.tuning.side_cost


func _draw_gauges(size: Vector2, unit: float) -> void:
	var bar := Vector2(9.0 * unit, GAUGE_HEIGHT * size.y)
	var top := GAUGE_TOP * size.y
	var reach := GAUGE_OFFSET * size.y
	_gauge(Rect2(Vector2(size.x * 0.5 - reach - bar.x, top), bar), armor, PAPER, unit)
	var right := Rect2(Vector2(size.x * 0.5 + reach, top), bar)
	_gauge(right, energy, ENERGY, unit)
	# The mark is the price of a ready dodge/ignition. Hybrid also requires neutral rearm.
	var ignition_ready := player.hybrid_ignition_ready() if Game.boost_input_mode == "hybrid" else player.side_cd <= 0.0
	if ignition_ready or (Game.armor_active_only and not player.propulsion_committed):
		var price := clampf(_ignition_price() / maxf(player.tuning.fuel_max, 0.01), 0.0, 1.0)
		var mark := PAPER if energy.low else INK
		mark.a = lerpf(Game.hud_opacity, 1.0, energy.alert)
		draw.draw_rect(Rect2(right.position.x, right.end.y - bar.y * price - unit, bar.x, 2.0 * unit), mark)


## No part overlaps another, so each blends with the world by itself and the line
## between full and empty stays readable when see-through.
func _gauge(r: Rect2, g: Gauge, color: Color, unit: float) -> void:
	var rest: float = Game.hud_opacity
	var solid := lerpf(rest, 1.0, g.alert)
	var e := 2.0 * unit
	var edge := Color(INK, solid)
	draw.draw_rect(Rect2(r.position.x - e, r.position.y - e, r.size.x + 2.0 * e, e), edge)
	draw.draw_rect(Rect2(r.position.x - e, r.end.y, r.size.x + 2.0 * e, e), edge)
	draw.draw_rect(Rect2(r.position.x - e, r.position.y, e, r.size.y), edge)
	draw.draw_rect(Rect2(r.end.x, r.position.y, e, r.size.y), edge)
	_segment(r, g.trail, 1.0, Color(INK, solid * 0.85))
	_segment(r, g.value, g.trail, LOST)
	_segment(r, 0.0, g.value, Color(LOW if g.low else color, solid))


func _segment(r: Rect2, from: float, to: float, color: Color) -> void:
	from = clampf(from, 0.0, 1.0)
	to = clampf(to, 0.0, 1.0)
	if to > from:
		draw.draw_rect(Rect2(r.position.x, r.end.y - r.size.y * to, r.size.x, r.size.y * (to - from)), color)


## Top corners: position (or the running lap time when alone), and the lap.
func _draw_standing(size: Vector2, unit: float) -> void:
	var margin := 44.0 * unit
	var line := 84.0 * unit
	if race.pack != null:
		var place := str(race.pack.position())
		var w := _text(Vector2(margin, line), place, 60 * unit)
		_text(Vector2(margin + w + 5 * unit, line), "/%d" % (race.pack.rivals.size() + 1), 26 * unit)
		if race.course.finish_s>=0.0:
			_text(Vector2(size.x-margin,line),"%.1f km" % (maxf(0.0,race.course.finish_s-player.progress_s)/1000.0),26*unit,1.0)
		else:
			_text(Vector2(size.x - margin, line), "LAP %d/%d" % [mini(race.lap, RacePack.LAPS), RacePack.LAPS], 26 * unit, 1.0)
		return
	if race.trial_targets.is_empty():
		_text(Vector2(margin, line), Race.fmt_time(race.lap_t), 44 * unit)
	else:
		_text(Vector2(margin, line), Race.fmt_time(race.run_t), 44 * unit)
		var goal := "FINISH"
		for i in 3:
			if race.run_t <= race.trial_targets[i]:
				goal = "%s  %.3f s" % [["GOLD","SILVER","BRONZE"][i],race.trial_targets[i]]
				break
		_text(Vector2(margin,line+30*unit),goal,24*unit,0.0,ENERGY)
	if race.course.finish_s >= 0.0:
		_text(Vector2(size.x - margin, line), "%.1f km" % (maxf(0.0, race.course.finish_s - player.progress_s) / 1000.0), 26 * unit, 1.0)
	elif not race.section_test:
		_text(Vector2(size.x - margin, line), "LAP %d" % race.lap + ("/%d" % RacePack.LAPS if not race.trial_targets.is_empty() else ""), 26 * unit, 1.0)


# The ram sequence owns the hit count. The HUD only animates the portion just lost.
func _update_boss(dt: float) -> void:
	var director := race.director
	var seq := director.rams
	if race.state != "run" or director.active < 0 or director.intro.playing or seq.beats.is_empty() or seq.phase == seq.Phase.DOWN:
		boss_segments = 0
		return
	var total := maxi(1,seq.config.hits_to_disable)
	if boss_segments == 0 or total != boss_segments or (seq.hits == 0 and boss.value < 1):
		boss = Gauge.new(true)
		boss_segments = total
		boss_title = seq.config.boss_name.strip_edges().to_upper()
		if boss_title.is_empty(): boss_title = "INTERLOPER"
	boss.update(clampf(1.0-float(seq.hits)/total,0,1),0,dt)


func _draw_boss(size: Vector2, unit: float) -> void:
	var width := minf(536.0*unit, size.x*0.46)
	var left := (size.x-width)*0.5
	var label := Vector2(left,51*unit)
	var px := 32.0*unit
	var available := maxf(1,width-102*unit)
	var needed := font.get_string_size(boss_title,HORIZONTAL_ALIGNMENT_LEFT,-1,maxi(1,roundi(px))).x
	_text(label,boss_title,px*minf(1,available/maxf(1,needed)))
	_text(label+Vector2(width,0),"HP  %d%%" % roundi(boss.value*100),23*unit,1.0)
	var bar := Rect2(left,60*unit,width,14*unit)
	draw.draw_rect(bar.grow(4*unit),INK)
	draw.draw_rect(bar,Color("492336"))
	draw.draw_rect(Rect2(bar.position,Vector2(width*boss.trail,bar.size.y)),LOST)
	draw.draw_rect(Rect2(bar.position,Vector2(width*boss.value,bar.size.y)),Color("f32748"))
	draw.draw_rect(Rect2(bar.position,Vector2(width*boss.value,3*unit)),Color("ff9977"))
	for i in range(1,boss_segments):
		var x := left+width*i/boss_segments
		draw.draw_line(Vector2(x,bar.position.y),Vector2(x,bar.end.y),INK,maxf(2,4*unit))


## Shown only while they matter: wrong way, the gap at a checkpoint, a finished lap.
func _draw_events(size: Vector2, unit: float) -> void:
	var at := Vector2(size.x * 0.5, (134 if boss_segments > 0 else 84) * unit)
	if player.wrong_way:
		_text(at, "WRONG WAY", 44 * unit, 0.5, LOW)
	elif _lap_shown > 0.0 and race.last_lap > 0.0 and race.pack == null:
		_text(at, Race.fmt_time(race.last_lap), 44 * unit, 0.5, AHEAD if race.last_lap <= race.best_lap else PAPER)
	elif race.delta_t > 0.0:
		_text(at, Race.fmt_delta(race.last_delta), 40 * unit, 0.5, AHEAD if race.last_delta < 0.0 else LOST)


func _draw_result(size: Vector2, unit: float) -> void:
	var at := Vector2(size.x * 0.5, size.y * 0.42)
	var again := "START / ENTER to race again"
	if race.pack != null:
		_text(at, "%d/%d" % [race.pack.player_place, race.pack.rivals.size() + 1], 110 * unit, 0.5)
	elif race.state == "arrived":
		_text(at, Race.fmt_time(race.last_lap), 90 * unit, 0.5)
		var note := "FIRST RUN" if race.arrival_first else ("NEW BEST  " if race.arrival_delta < 0.0 else "") + Race.fmt_delta(race.arrival_delta)
		_text(at + Vector2(0, 76 * unit), "%s   CRASHES %d   FALLS %d" % [note, player.crashes, player.falls], 24 * unit, 0.5)
	else:
		_text(at, "SECTION COMPLETE", 64 * unit, 0.5)
		_text(at + Vector2(0, 76 * unit), "EXIT %.0f km/h   CHARGE %.0f%%   SHUNTS %d   CRASHES %d" % [race.section_exit_speed, 100.0 * energy.value, player.side_count, player.crashes], 24 * unit, 0.5)
		again = "START / ENTER to repeat"
	if race.pack!=null and race.course.finish_s>=0.0:
		_text(at+Vector2(0,40*unit),Race.fmt_time(race.last_lap),34*unit,0.5)
		_text(at+Vector2(0,76*unit),again,26*unit,0.5)
	else:
		_text(at + Vector2(0, 40 * unit), again, 26 * unit, 0.5)


## Baseline text with an ink edge. `align` is 0 left, 0.5 centre, 1 right.
func _text(at: Vector2, s: String, font_size: float, align := 0.0, color := PAPER) -> float:
	var px := maxi(1, roundi(font_size))
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	at.x -= w * align
	draw.draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(4, roundi(px * 0.2)), INK)
	draw.draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	return w
