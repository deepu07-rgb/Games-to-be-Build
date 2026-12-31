class_name UI
extends RefCounted
## Colours, theme and small builders shared by every screen.

const GREEN := Color("0f2f25")
const GREEN2 := Color("1a4536")
const GREEN3 := Color("2a5d49")
const PAPER := Color("fbfaf4")
const CHALK := Color("e6e5d9")
const LINE := Color("d9d8cc")
const INK := Color("14231c")
const MUT := Color("5b6a62")
const RED := Color("b01f2e")
const SUN := Color("ffd447")

static var _theme: Theme
static var click := Callable()       ## played on every button press
static var _svg := {}
static var _fonts := {}

static func _font(path: String) -> Font: # kept, because a font that is dropped takes its drawn letters with it
	if not _fonts.has(path):
		_fonts[path] = load("res://assets/fonts/%s.woff2" % path)
	return _fonts[path]

static func num(w := 700) -> Font:
	return _font("BarlowCondensed-%d" % w)

static func txt(w := 500) -> Font:
	return _font("Barlow-%d" % w)

static func title_font(w := 800) -> Font:
	return _font("Rokkitt-%d" % w)

static func box(bg: Color, radius := 4, px := 0, py := 0, bottom := Color.TRANSPARENT, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.set_corner_radius_all(radius)
	b.content_margin_left = px
	b.content_margin_right = px
	b.content_margin_top = py
	b.content_margin_bottom = py
	b.anti_aliasing_size = 0.7
	if bottom.a > 0.0:
		b.border_color = bottom
		b.border_width_bottom = 3
	elif border.a > 0.0:
		b.border_color = border
		b.set_border_width_all(2)
	return b

static func icon(name: String, body: String, size := 24) -> Texture2D:
	if not _svg.has(name):
		var img := Image.new()
		img.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 20 20' fill='none' stroke='white' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'>%s</svg>" % [size, size, body], 2.0)
		_svg[name] = ImageTexture.create_from_image(img)
	return _svg[name]

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	_theme = t
	t.default_font = txt()
	t.default_font_size = 18
	t.set_color("font_color", "Label", INK)
	var focus := box(Color.TRANSPARENT, 5, 0, 0, Color.TRANSPARENT, SUN)
	focus.set_expand_margin_all(3)
	var kinds := { # normal, hover, pressed, text, text when on
		"Button": [CHALK, Color("f0efe5"), Color("cfcec1"), INK, 18, 8],
		"MainButton": [RED, Color("c42a3a"), Color("8d1521"), Color.WHITE, 22, 9],
		"GreenButton": [Color(GREEN, 0.94), GREEN2, Color("0a211a"), Color.WHITE, 14, 7],
		"RowButton": [Color.WHITE, Color("f3f2e8"), Color("e2efe6"), INK, 12, 7],
		"FlatButton": [Color.TRANSPARENT, Color(0, 0, 0, 0.06), Color(0, 0, 0, 0.12), INK, 8, 4],
	}
	for k in kinds:
		var q: Array = kinds[k]
		if k != "Button":
			t.set_type_variation(k, "Button")
		var edge: Color = Color(0, 0, 0, 0.16) if k in ["Button", "MainButton"] else Color.TRANSPARENT
		var line: Color = LINE if k == "RowButton" else Color.TRANSPARENT
		for s in [["normal", q[0]], ["hover", q[1]], ["pressed", q[2]], ["hover_pressed", q[2]]]:
			var b := box(s[1], 4, q[4], q[5], edge, line)
			if k == "RowButton":
				b.set_border_width_all(1)
				if s[0].ends_with("pressed"):
					b.border_color = GREEN3
					b.set_border_width_all(2)
			t.set_stylebox(s[0], k, b)
		t.set_stylebox("disabled", k, box(Color(q[0], q[0].a * 0.5), 4, q[4], q[5]))
		t.set_stylebox("focus", k, focus)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, k, q[3])
		t.set_color("font_disabled_color", k, Color(q[3], 0.45))
		t.set_font("font", k, num())
		t.set_font_size("font_size", k, 21)
	# one choice out of several
	t.set_type_variation("SegButton", "Button")
	for s in [["normal", CHALK], ["hover", Color("f0efe5")], ["pressed", GREEN2], ["hover_pressed", GREEN2], ["disabled", Color(CHALK, 0.4)]]:
		t.set_stylebox(s[0], "SegButton", box(s[1], 3, 14, 8))
	for c in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "SegButton", Color.WHITE)
	t.set_font_size("font_size", "SegButton", 19)
	for k in ["OptionButton", "LineEdit", "TextEdit", "SpinBox"]:
		var b := box(Color.WHITE, 4, 12, 7, Color.TRANSPARENT, LINE)
		b.set_border_width_all(1)
		for s in ["normal", "hover", "pressed", "hover_pressed", "read_only"]:
			t.set_stylebox(s, k, b)
		t.set_stylebox("disabled", k, box(CHALK, 4, 12, 7))
		t.set_stylebox("focus", k, focus)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, k, INK)
		t.set_color("caret_color", k, INK)
		t.set_color("font_placeholder_color", k, Color(MUT, 0.8))
		t.set_color("selection_color", k, Color(GREEN3, 0.35))
		t.set_color("font_selected_color", k, INK)
		t.set_font_size("font_size", k, 18)
	t.set_icon("arrow", "OptionButton", _tinted(icon("down", "<path d='M5 8l5 5 5-5'/>", 18), MUT))
	t.set_constant("arrow_margin", "OptionButton", 10)
	var pop := box(PAPER, 4, 6, 6, Color.TRANSPARENT, LINE)
	pop.shadow_color = Color(0, 0, 0, 0.3)
	pop.shadow_size = 10
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_stylebox("hover", "PopupMenu", box(Color("e2efe6"), 3))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_color("font_disabled_color", "PopupMenu", Color(MUT, 0.6))
	t.set_constant("v_separation", "PopupMenu", 14)
	t.set_font_size("font_size", "PopupMenu", 18)
	t.set_stylebox("slider", "HSlider", box(LINE, 4, 0, 4))
	t.set_stylebox("grabber_area", "HSlider", box(GREEN3, 4, 0, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GREEN3, 4, 0, 4))
	var knob := _tinted(icon("knob", "<circle cx='10' cy='10' r='8' fill='white'/>", 26), GREEN)
	for k in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(k, "HSlider", knob)
	for k in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", k, box(Color(0, 0, 0, 0.05), 4, 4, 4))
		for s in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(s, k, box(Color(MUT, 0.5 if s == "grabber" else 0.8), 4, 4, 4))
	t.set_stylebox("panel", "PanelContainer", box(PAPER, 6))
	t.set_stylebox("panel", "TooltipPanel", box(GREEN, 4, 10, 6))
	t.set_color("font_color", "TooltipLabel", Color.WHITE)
	return t

static func _tinted(t: Texture2D, c: Color) -> Texture2D:
	var img := t.get_image()
	if img.is_empty(): # no pictures when run without a screen
		return t
	for y in img.get_height():
		for x in img.get_width():
			img.set_pixel(x, y, Color(c, img.get_pixel(x, y).a))
	img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------ builders
static func label(s, size := 18, col := INK, font: Font = null, wrap := false) -> Label:
	var l := Label.new()
	l.text = str(s)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font:
		l.add_theme_font_override("font", font)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func note(s, col := MUT) -> Label:
	return label(s, 16, col, null, true)

static func lead(s, col := INK) -> Label:
	return label(s, 20, col, txt(600), true)

static func head3(s) -> Label:
	return label(s, 22, INK, num(700))

static func _fill(c: Container, kids: Array) -> Container:
	for k in kids:
		if k is Array:
			_fill(c, k)
		elif k != null:
			c.add_child(k)
	return c

static func col(kids: Array, gap := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return _fill(v, kids)

static func line(kids: Array, gap := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return _fill(h, kids)

static func flow(kids: Array, gap := 8) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", gap)
	h.add_theme_constant_override("v_separation", gap)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return _fill(h, kids)

static func grid(kids: Array, columns: int, gap := 8) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return _fill(g, kids)

static func pad(c: Control, l := 16, t := -1, r := -1, b := -1) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", l if t < 0 else t)
	m.add_theme_constant_override("margin_right", l if r < 0 else r)
	m.add_theme_constant_override("margin_bottom", l if b < 0 else b)
	m.add_child(c)
	return m

static func panel(c: Control, style: StyleBox) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style)
	if c:
		p.add_child(c)
	return p

static func grow(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func space() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func clear(c: Node) -> void:
	for k in c.get_children():
		c.remove_child(k)
		k.queue_free()

static func _press(b: BaseButton, fn: Callable) -> void:
	b.mouse_filter = Control.MOUSE_FILTER_PASS # so a list can still be dragged by its buttons
	b.pressed.connect(func():
		if click.is_valid():
			click.call()
		if fn.is_valid():
			fn.call()
	)

static func btn(s: String, fn: Callable, kind := "") -> Button:
	var b := Button.new()
	b.text = s
	b.custom_minimum_size.y = 44
	if kind:
		b.theme_type_variation = kind
	_press(b, fn)
	return b

## A pressable row holding any layout.
static func press(inner: Control, fn: Callable, kind := "RowButton", on := false) -> Button:
	var b := Button.new()
	b.theme_type_variation = kind
	if on:
		b.toggle_mode = true
		b.button_pressed = true
	_quiet(inner)
	b.add_child(inner)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fit := func(): b.custom_minimum_size = inner.get_combined_minimum_size() + Vector2(24, 16)
	fit.call()
	inner.minimum_size_changed.connect(fit)
	_press(b, fn)
	return b

static func _quiet(c: Node) -> void:
	if c is Control:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		_quiet(k)

static func seg(opts: Array, val, fn: Callable) -> Control:
	var g := ButtonGroup.new()
	var kids := []
	for o in opts:
		var b := Button.new()
		b.theme_type_variation = "SegButton"
		b.toggle_mode = true
		b.button_group = g
		b.text = str(o[1]) if o is Array else str(o)
		var v = o[0] if o is Array else o
		b.button_pressed = typeof(v) == typeof(val) and v == val
		b.custom_minimum_size.y = 40
		_press(b, fn.bind(v))
		kids.append(b)
	return flow(kids, 4)

static func toggle(val: bool, fn: Callable) -> Control:
	return seg([[true, "On"], [false, "Off"]], val, fn)

static func select(opts: Array, val, fn: Callable) -> OptionButton:
	var o := OptionButton.new()
	for i in opts.size():
		o.add_item(str(opts[i][1]), i)
		if opts[i].size() > 2 and opts[i][2]:
			o.set_item_disabled(i, true)
		if str(opts[i][0]) == str(val):
			o.select(i)
	o.custom_minimum_size = Vector2(180, 42)
	o.fit_to_longest_item = false
	o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	o.mouse_filter = Control.MOUSE_FILTER_PASS
	o.item_selected.connect(func(i): fn.call(opts[i][0]))
	return o

## fn(value, finished)
static func slider(lo: float, hi: float, val: float, fn: Callable, show := true) -> HBoxContainer:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.value = val
	s.custom_minimum_size = Vector2(150, 34)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var out := label(int(val), 20, INK, num(700))
	out.custom_minimum_size.x = 38
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v): out.text = str(int(v)); fn.call(v, false))
	s.drag_ended.connect(func(_c): fn.call(s.value, true))
	return line([s, out] if show else [s])

static func field(val: String, longest: int, fn: Callable, hint := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = val
	e.max_length = longest
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(180, 42)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var last := [val]
	var send := func():
		if e.text != last[0]:
			last[0] = e.text
			fn.call(e.text.strip_edges())
	e.text_submitted.connect(func(_t): e.release_focus())
	e.focus_exited.connect(send)
	return e

static func colour(val: String, fn: Callable) -> ColorPickerButton:
	var c := ColorPickerButton.new()
	c.color = Color(val)
	c.edit_alpha = false
	c.custom_minimum_size = Vector2(64, 42)
	c.popup_closed.connect(func(): fn.call("#" + c.color.to_html(false)))
	return c

## Name on the left, control on the right.
static func row(s: String, ctl: Control, small := "") -> Control:
	var left := col([label(s, 19, INK, txt(600)), label(small, 15, MUT, null, true) if small else null], 0)
	left.size_flags_stretch_ratio = 0.8
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line([left, ctl], 16)

static func named(s: String, ctl: Control) -> Control:
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return col([label(s, 15, MUT, txt(600)), ctl], 3)

static func scroll(c: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.follow_focus = true
	s.scroll_deadzone = 8
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(c)
	return s

## list: [[name, function returning a control]]
static func tabs(list: Array, start := 0) -> Control:
	var pane := VBoxContainer.new()
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var names := []
	for i in list.size():
		names.append([i, list[i][0]])
	var go := func(i):
		clear(pane)
		pane.add_child(list[i][1].call())
	start = clampi(start, 0, list.size() - 1)
	go.call(start)
	return col([seg(names, start, go), pane], 14)

static func meter(s: String, v: float) -> Control:
	var bar := ProgressBar.new()
	bar.value = v
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(120, 9)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", box(LINE, 4))
	bar.add_theme_stylebox_override("fill", box(GREEN3, 4))
	var l := label(s, 17)
	l.custom_minimum_size.x = 130
	return line([l, bar, label(int(v), 19, INK, num(700))])

## A dialog over everything. opt: close (Callable), wide (bool), foot (Array of controls)
static func sheet(root: Control, title: String, body: Control, opt := {}) -> Control:
	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.09, 0.07, 0.62)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var head := line([label(title, 34, INK, title_font()), space()])
	if opt.has("close"):
		var x := btn("", opt.close, "FlatButton")
		x.icon = _tinted(icon("x", "<path d='M4 4l12 12M16 4L4 16'/>"), INK)
		x.tooltip_text = "Close"
		head.add_child(x)
	var inner := pad(body, 22, 6, 22, 14)
	var sc := scroll(inner)
	var parts := [pad(head, 22, 14, 14, 4), sc]
	if opt.get("foot"):
		var f := flow(opt.foot, 10)
		parts.append(panel(f, box(Color("efeee3"), 0, 22, 12)))
	var b := box(PAPER, 8)
	b.shadow_color = Color(0, 0, 0, 0.35)
	b.shadow_size = 24
	var p := panel(col(parts, 0), b)
	p.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	veil.add_child(p)
	var fit := func():
		var room := veil.size - Vector2(40, 32)
		var w := minf(1040.0 if opt.get("wide") else 620.0, room.x)
		sc.custom_minimum_size.y = 0
		p.size = Vector2(w, 0)
		var extra := p.get_combined_minimum_size().y
		sc.custom_minimum_size.y = minf(inner.get_combined_minimum_size().y, room.y - extra)
		p.size = Vector2(w, 0)
		p.position = ((veil.size - p.size) / 2.0).round()
	veil.resized.connect(fit)
	inner.minimum_size_changed.connect(func(): fit.call_deferred())
	p.resized.connect(func(): p.position = ((veil.size - p.size) / 2.0).round())
	root.add_child(veil)
	fit.call()
	fit.call_deferred()
	return veil
