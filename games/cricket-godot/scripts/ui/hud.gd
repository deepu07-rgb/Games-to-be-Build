class_name Hud
extends Control
## Everything drawn over a match: score, captions, field map and the batting, running and bowling controls.

const PIPS := { "W": "b01f2e", "4": "7fd1a0", "6": "ff8a5c", "x": "ffd447" }

var flow                             ## MatchFlow
var bug := PanelContainer.new()
var caption := Label.new()
var coach := Label.new()
var flash_box := VBoxContainer.new()
var timing_box := VBoxContainer.new()
var speed := Label.new()
var replay_tag: Button
var bar: HBoxContainer
var radar := FieldMap.new()
var bat_row: HBoxContainer
var step_out: Tap
var run_row: HBoxContainer
var run_btn: Tap
var throw_row: HBoxContainer
var bowl_btn: Tap
var meter := Control.new()
var meter_at := 0.0
var panel := PanelContainer.new()
var length_label := Label.new()
var third: Control = null            ## dismissal card
var _tw := {}

func _init(f) -> void:
	flow = f
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _ready() -> void:
	_put(bug, PRESET_TOP_LEFT, Vector2(14, 12))
	bug.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	bar = UI.line([UI.btn("Scorecard", flow.show_card, "GreenButton"), UI.btn("Skip ahead", flow.skip_menu, "GreenButton"), UI.btn("Menu", flow.pause, "GreenButton")], 6)
	for b in bar.get_children():
		b.focus_mode = FOCUS_NONE
	_put(bar, PRESET_TOP_RIGHT, Vector2(-14, 12))
	replay_tag = UI.btn("Replay. Tap to skip", flow.skip, "MainButton")
	replay_tag.focus_mode = FOCUS_NONE
	_put(replay_tag, PRESET_TOP_RIGHT, Vector2(-14, 12))
	_text(caption, 23, UI.num(700))
	_put(caption, PRESET_CENTER_BOTTOM, Vector2(0, -26))
	_text(coach, 18, UI.txt(500))
	coach.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coach.custom_minimum_size.x = 520
	_put(coach, PRESET_CENTER_TOP, Vector2(0, 112))
	_text(speed, 24, UI.num(700))
	_put(speed, PRESET_TOP_RIGHT, Vector2(-14, 66))
	flash_box.add_theme_constant_override("separation", -8)
	flash_box.mouse_filter = MOUSE_FILTER_IGNORE
	_put(flash_box, PRESET_CENTER, Vector2(0, -205))
	timing_box.mouse_filter = MOUSE_FILTER_IGNORE
	_put(timing_box, PRESET_CENTER_BOTTOM, Vector2(0, -84))
	radar.custom_minimum_size = Vector2(212, 212)
	_put(radar, PRESET_BOTTOM_LEFT, Vector2(14, -14))
	radar.mouse_filter = MOUSE_FILTER_IGNORE
	bat_row = UI.line([Tap.make("Block", "L", UI.CHALK, flow.shot.bind("block"), Vector2(104, 80)), Tap.make("Ground", "J", UI.GREEN2, flow.shot.bind("ground"), Vector2(130, 96)), Tap.make("Loft", "K", UI.RED, flow.shot.bind("loft"), Vector2(130, 96))], 10)
	for t in bat_row.get_children():
		t.size_flags_vertical = SIZE_SHRINK_END
	_put(bat_row, PRESET_BOTTOM_RIGHT, Vector2(-16, -16))
	step_out = Tap.make("Step out", "E", UI.GREEN, flow.toggle_advance, Vector2(130, 58))
	_put(step_out, PRESET_BOTTOM_RIGHT, Vector2(-16, -124))
	run_btn = Tap.make("Run", "R", UI.GREEN2, flow.run, Vector2(150, 100))
	run_row = UI.line([Tap.make("Send back", "C", UI.CHALK, flow.back, Vector2(130, 80)), run_btn], 10)
	run_row.get_child(0).size_flags_vertical = SIZE_SHRINK_END
	_put(run_row, PRESET_BOTTOM_RIGHT, Vector2(-16, -16))
	throw_row = UI.line([Tap.make("Bowler’s end", "Q", UI.GREEN2, flow.want.bind("b"), Vector2(160, 84)), Tap.make("Keeper’s end", "W", UI.RED, flow.want.bind("k"), Vector2(160, 84))], 10)
	_put(throw_row, PRESET_BOTTOM_RIGHT, Vector2(-16, -16))
	bowl_btn = Tap.make("Bowl", "Space", UI.RED, flow.bowl_press, Vector2(150, 104))
	_put(bowl_btn, PRESET_BOTTOM_RIGHT, Vector2(-16, -16))
	meter.custom_minimum_size = Vector2(420, 34)
	meter.draw.connect(_draw_meter)
	_put(meter, PRESET_CENTER_BOTTOM, Vector2(0, -80))
	panel.add_theme_stylebox_override("panel", UI.box(Color(UI.GREEN, 0.93), 6, 12, 10))
	_put(panel, PRESET_CENTER_BOTTOM, Vector2(-10, -14))
	for c in [caption, coach, flash_box, timing_box, speed]:
		c.modulate.a = 0.0

const SPOT := {
	PRESET_TOP_LEFT: Vector2(0, 0), PRESET_TOP_RIGHT: Vector2(1, 0), PRESET_BOTTOM_LEFT: Vector2(0, 1), PRESET_BOTTOM_RIGHT: Vector2(1, 1),
	PRESET_CENTER_TOP: Vector2(0.5, 0), PRESET_CENTER_BOTTOM: Vector2(0.5, 1), PRESET_CENTER: Vector2(0.5, 0.5),
}
var _spots := {}

## Things here change size all the time, so each keeps its spot (a corner or an edge) and an offset, applied every frame.
func _put(c: Control, preset: int, at: Vector2) -> void:
	add_child(c)
	_spots[c] = [SPOT[preset], at]

func _place(c: Control) -> void:
	var q: Array = _spots[c]
	c.size = Vector2.ZERO # shrinks to what it holds
	c.position = ((size - c.size) * q[0] + q[1]).round()

func _text(l: Label, px: int, f: Font) -> void:
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_stylebox_override("normal", UI.box(Color(UI.GREEN, 0.90), 4, 14, 6))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = MOUSE_FILTER_IGNORE

## Fade something in, hold it, fade it out.
func _pop(c: Control, hold: float, from := 1.0) -> void:
	if _tw.has(c):
		_tw[c].kill()
	var t := create_tween()
	_tw[c] = t
	_place(c)
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2.ONE * from
	c.modulate.a = 0.0
	t.tween_property(c, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(hold)
	t.tween_property(c, "modulate:a", 0.0, 0.35)

func say(t: String) -> void:
	caption.text = t
	_pop(caption, 2.6)

func show_speed(kph) -> void:
	speed.text = "%d km/h" % kph
	_pop(speed, 2.2)

func show_coach(t: String) -> void:
	coach.text = t
	create_tween().tween_property(coach, "modulate:a", 1.0 if t else 0.0, 0.2)

func hide_coach() -> void:
	if coach.modulate.a > 0.0:
		create_tween().tween_property(coach, "modulate:a", 0.0, 0.3)

func flash(t: String, kind := "", sub := "") -> void:
	UI.clear(flash_box)
	var col: Color = { "six": Color("ff8a5c"), "four": UI.SUN, "out": Color("ff6b63"), "warn": Color("ffe2a0"), "mile": UI.SUN }.get(kind, Color.WHITE)
	for q in [[t, 124 if t.length() < 10 else 92, col, UI.num(900)], [sub, 32, Color.WHITE, UI.num(700)]]:
		if q[0]:
			var l := UI.label(q[0], q[1], q[2], q[3])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_constant_override("outline_size", 14 if q[1] > 40 else 8)
			l.add_theme_color_override("font_outline_color", Color(0.04, 0.12, 0.09, 0.92))
			flash_box.add_child(l)
	_pop(flash_box, 1.35, 1.5)

func timing(t: String, good: int, e = null, extra := "") -> void:
	UI.clear(timing_box)
	var col: Color = [Color("7dff9a"), UI.SUN, Color("ff8a7a")][good]
	var l := UI.label(t, 27, col, UI.num(800))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var parts := [l]
	if e != null:
		var c := Control.new()
		c.custom_minimum_size = Vector2(210, 14)
		c.draw.connect(func():
			c.draw_style_box(UI.box(Color(1, 1, 1, 0.25), 4), Rect2(0, 4, 210, 6))
			c.draw_style_box(UI.box(Color("7dff9a"), 3), Rect2(97, 2, 16, 10))
			c.draw_circle(Vector2(clampf(105.0 + e * 36.0, 5.0, 205.0), 7), 6.0, Color.WHITE, true, -1.0, true)
		)
		parts.append(c)
	if extra:
		parts.append(UI.label(extra, 17, Color.WHITE))
	timing_box.add_child(UI.panel(UI.col(parts, 2), UI.box(Color(UI.GREEN, 0.92), 5, 14, 7)))
	_pop(timing_box, 1.1)

func _draw_meter() -> void:
	var w := meter.size.x
	meter.draw_style_box(UI.box(Color(UI.GREEN, 0.93), 6), Rect2(0, 0, w, 34))
	var g := 1.0 / 1.14 # where a perfect release falls
	for z in [[0.38, Color("c9962e")], [0.167, Color("8fbf52")], [0.06, Color("4fe07d")]]:
		var a := clampf(g - z[0] * 0.5, 0.0, 1.0)
		var b := clampf(g + z[0] * 0.5, 0.0, 1.0)
		meter.draw_rect(Rect2(8 + a * (w - 16), 9, (b - a) * (w - 16), 16), z[1])
	meter.draw_rect(Rect2(6 + meter_at * (w - 16), 4, 5, 26), Color.WHITE)

# ------------------------------------------------------------ score
static func pip(b: Dictionary, px := 25) -> Control:
	var s: String = b.c
	var plain := ""
	for ch in s:
		if ch in "0123456789W":
			plain += ch
	var extra := plain != s
	var bg := Color(PIPS.get("x" if extra and plain != "W" else plain, "ffffff"))
	var l := UI.label("•" if s == "0" else s, int(px * (0.66 if s.length() < 3 else 0.5)), Color.WHITE if plain == "W" else UI.INK, UI.num(800))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(px, px)
	l.add_theme_stylebox_override("normal", UI.box(bg, px))
	return l

func score(o: Dictionary) -> void:
	UI.clear(bug)
	var N := UI.num(700)
	var dark := UI.box(Color(UI.GREEN, 0.96), 0, 12, 3)
	dark.corner_radius_top_left = 5
	dark.border_width_left = 6
	dark.border_color = Color(o.col)
	var mid := UI.box(Color(UI.GREEN2, 0.96), 0, 12, 3)
	mid.corner_radius_top_right = 5
	var top := UI.line([
		UI.panel(UI.line([UI.label(o.code, 24, Color.WHITE, N), UI.label(o.total, 38, Color.WHITE, UI.num(800)), UI.label(o.overs, 22, Color("cfe0d6"), N)], 9), dark),
		UI.grow(UI.panel(UI.line([UI.label(o.info, 21, Color.WHITE, N), UI.label(o.sub, 17, Color("b8cec2")), UI.label("Free hit", 18, UI.SUN, N) if o.free else null], 10), mid)),
	], 0)
	var bats := []
	for b in o.bats:
		bats.append(UI.line([UI.label("▸ " + b[0] if b[3] else b[0], 20, UI.INK, N), UI.label(b[1], 23, UI.INK, UI.num(800)), UI.label(b[2], 16, UI.MUT)], 5))
	var white := UI.box(UI.PAPER, 0, 12, 3)
	white.corner_radius_bottom_left = 5
	white.border_width_left = 6
	white.border_color = Color(o.col)
	var chalk := UI.box(UI.CHALK, 0, 12, 3)
	chalk.corner_radius_bottom_right = 5
	var over := []
	for b in o.over:
		over.append(pip(b))
	var low := UI.line([
		UI.panel(UI.line(bats, 14), white),
		UI.grow(UI.panel(UI.line([UI.label(o.bowler[0], 20, UI.INK, N), UI.label(o.bowler[1], 22, UI.INK, UI.num(800)), UI.label(o.bowler[2], 16, UI.MUT), UI.line(over, 3)], 6), chalk)),
	], 0)
	var all := UI.col([top, low], 0)
	UI._quiet(all)
	bug.add_child(all)

func dismissal(o: Dictionary) -> void:
	end_dismissal()
	var b := UI.box(Color(UI.GREEN, 0.95), 5, 18, 10)
	b.border_width_left = 7
	b.border_color = Color(o.col)
	third = UI.panel(UI.line([UI.col([UI.label(o.name, 34, Color.WHITE, UI.num(800)), UI.label(o.how, 19, Color("d7e4dc")), UI.label(o.note, 18, UI.SUN, UI.txt(600))], 0), UI.line([UI.label(o.runs, 56, Color.WHITE, UI.num(800)), UI.label(o.balls, 26, Color("b8cec2"), UI.num(700))], 6)], 26), b)
	_put(third, PRESET_BOTTOM_LEFT, Vector2(16, -90))
	third.modulate.a = 0.0
	create_tween().tween_property(third, "modulate:a", 1.0, 0.25).set_delay(0.8)

func end_dismissal() -> void:
	if third:
		_spots.erase(third)
		third.queue_free()
		third = null

# ------------------------------------------------------------ bowling panel
func bowling(p, b: Dictionary, L: Array, fields: Array, field_now) -> void:
	UI.clear(panel)
	var kind: Array = Data.BOWL.get(p.W.bowl, ["Part-time"])
	var group := ButtonGroup.new()
	var picks := []
	for i in L.size():
		var c := UI.btn(L[i].name, flow.pick_ball.bind(i), "SegButton")
		c.toggle_mode = true
		c.button_group = group
		c.button_pressed = i == b.d
		c.focus_mode = FOCUS_NONE
		for st in ["pressed", "hover_pressed"]: # green on green would be lost here
			c.add_theme_stylebox_override(st, UI.box(UI.SUN, 3, 14, 8))
		for st in ["font_pressed_color", "font_hover_pressed_color"]:
			c.add_theme_color_override(st, UI.INK)
		picks.append(c)
	var round_btn := UI.btn("Round the wicket" if b.round else "Over the wicket", flow.switch_side, "SegButton")
	round_btn.focus_mode = FOCUS_NONE
	var amt := UI.slider(30, 130, b.amt * 100.0, func(v, _d): b.amt = v / 100.0; p.spec.amt = b.amt, false)
	amt.custom_minimum_size.x = 130
	amt.get_child(0).focus_mode = FOCUS_NONE
	var sel := UI.select(fields, field_now, flow.pick_field)
	sel.focus_mode = FOCUS_NONE
	length_label.add_theme_color_override("font_color", UI.SUN)
	length_label.add_theme_font_override("font", UI.num(700))
	length_label.add_theme_font_size_override("font_size", 20)
	if length_label.get_parent():
		length_label.get_parent().remove_child(length_label)
	var w := Color.WHITE
	var row2 := UI.line([UI.label("Turn" if p.spin else "Movement", 17, w), amt, round_btn, UI.label("Field", 17, w), sel], 10)
	var chips := UI.flow(picks, 4)
	chips.custom_minimum_size.x = 640
	panel.add_child(UI.col([UI.line([UI.label(p.W.name, 23, w, UI.num(800)), UI.label(kind[0], 17, Color("b8cec2")), UI.space(), length_label], 10), chips, row2], 8))

func _process(_dt: float) -> void:
	for c in _spots:
		if c.visible:
			_place(c)
	# the bowling panel sits between the map and the bowl button
	if panel.visible:
		var left := radar.position.x + radar.size.x + 12.0
		var right := bowl_btn.position.x - 12.0
		panel.position.x = maxf(left, (left + right - panel.size.x) / 2.0)
		caption.position.y = panel.position.y - caption.size.y - 10.0
	if meter.visible:
		meter_at = clampf(meter_at, 0.0, 1.0)
		meter.queue_redraw()
