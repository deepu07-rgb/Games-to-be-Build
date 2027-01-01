class_name Tap
extends Control
## A match control that reacts the moment a finger or the mouse goes down, and works with several fingers at once.

signal hit
var text := ""
var key := ""
var base := UI.GREEN
var ink := Color.WHITE
var held := false
var light := Color.TRANSPARENT       ## strip along the top, used as a traffic light for runs
var _down := 0.0

static func make(t: String, k: String, bg: Color, fn: Callable, size := Vector2(120, 74)) -> Tap:
	var b := Tap.new()
	b.text = t
	b.key = k
	b.base = bg
	b.ink = UI.INK if bg.get_luminance() > 0.5 else Color.WHITE
	b.custom_minimum_size = size
	b.hit.connect(fn)
	return b

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var at: Vector2
	if e is InputEventScreenTouch and e.pressed:
		at = e.position
	elif e is InputEventMouseButton and e.pressed and e.device != InputEvent.DEVICE_ID_EMULATION and e.button_index == MOUSE_BUTTON_LEFT:
		at = e.position
	else:
		return
	if get_global_rect().has_point(at):
		_down = 1.0
		get_viewport().set_input_as_handled()
		hit.emit()
		queue_redraw()

func _process(dt: float) -> void:
	if _down > 0.0:
		_down = maxf(0.0, _down - dt * 5.0)
		queue_redraw()

func _draw() -> void:
	var c := base.lightened(0.18 * _down) if not held else UI.SUN
	var i := UI.INK if held else ink
	draw_style_box(UI.box(Color(c, 0.93), 8, 0, 0, Color(0, 0, 0, 0.22)), Rect2(Vector2(0, 2.0 * _down), size))
	if light.a > 0.0:
		draw_style_box(UI.box(light, 3), Rect2(10, 7, size.x - 20, 6))
	var f := UI.num(700)
	var fs := 25 if size.y > 60 else 20
	var y := size.y / 2.0 + f.get_ascent(fs) * 0.36 + (4.0 if light.a > 0.0 else 0.0)
	var show_key := key != "" and not DisplayServer.is_touchscreen_available()
	draw_string(f, Vector2(4, y - (8.0 if show_key else 0.0)), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8, fs, i)
	if show_key:
		draw_string(UI.num(600), Vector2(0, y + 15), key, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(i, 0.65))
