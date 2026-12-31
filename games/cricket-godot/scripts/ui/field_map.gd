class_name FieldMap
extends Control
## The field from above: a live radar that doubles as the aiming pad, and the field editor.

signal aimed(angle)                  ## degrees from straight, + to the right on screen, null for no aim
signal moved                         ## a fielder was dragged in the editor

var radius := 70.0
var live = null
var cx = null
var test := false
var flip := false                    ## seen from the bowler's end
var aim = null
var can_aim := false
var edit = null                      ## editor: array of { x, z, n, c }
var editor_play = null
var _finger := -99
var _drag := -1

func _k() -> float:
	return minf(size.x, size.y) / 2.0 / (radius + (4.0 if edit != null else 7.0))

func to_map(x: float, z: float) -> Vector2:
	return size / 2.0 + Vector2(x, z) * _k() * (-1.0 if flip else 1.0)

func _from_map(p: Vector2) -> Vector2:
	return (p - size / 2.0) / _k() * (-1.0 if flip else 1.0)

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or not (can_aim or edit != null):
		return
	var id := -99
	var at := Vector2.ZERO
	var kind := ""
	if e is InputEventScreenTouch:
		id = e.index
		at = e.position
		kind = "down" if e.pressed else "up"
	elif e is InputEventScreenDrag:
		id = e.index
		at = e.position
		kind = "move"
	elif e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		id = 100
		at = e.position
		kind = "down" if e.pressed else "up"
	elif e is InputEventMouseMotion:
		id = 100
		at = e.position
		kind = "move"
	if kind == "down" and get_global_rect().has_point(at):
		_finger = id
		_touch(at - global_position, true)
		get_viewport().set_input_as_handled()
	elif kind == "move" and id == _finger:
		_touch(at - global_position, false)
		get_viewport().set_input_as_handled()
	elif kind == "up" and id == _finger:
		_finger = -99
		_drag = -1

func _touch(p: Vector2, first: bool) -> void:
	if edit != null:
		if first:
			var best := 30.0
			_drag = -1
			for i in edit.size():
				var d := to_map(edit[i].x, edit[i].z).distance_to(p)
				if d < best:
					best = d
					_drag = i
		elif _drag >= 0:
			var q := _from_map(p).limit_length(radius - 3.0)
			edit[_drag] = { "x": q.x, "z": q.y, "n": _nearest(q), "c": true }
			moved.emit()
		queue_redraw()
		return
	var d := p - to_map(0, Tactics.BATZ)
	aimed.emit(null if d.length() < size.x * 0.05 else rad_to_deg(atan2(d.x, -d.y)))

func _nearest(q: Vector2) -> String:
	var best := 99.0
	var name := ""
	for k in Tactics.POS:
		var n = Tactics.resolve_pos(k, editor_play.h, radius)
		var d := Vector2(n.x, n.z).distance_to(q)
		if d < best:
			best = d
			name = n.n
	return name

func _draw() -> void:
	var k := _k()
	var c := size / 2.0
	var R := radius * k
	var solid := edit != null
	draw_circle(c, R, Color("2f7f3f") if solid else Color(0.09, 0.28, 0.19, 0.82), true, -1.0, true)
	draw_arc(c, R, 0, TAU, 72, Color(1, 1, 1, 0.9), 2.0, true)
	var r := 27.43 * k
	var z := Flight.STZ * k
	var ring := PackedVector2Array()
	for i in 25:
		ring.append(c + Vector2(0, -z) + Vector2.from_angle(PI + PI * i / 24.0) * r)
	for i in 25:
		ring.append(c + Vector2(0, z) + Vector2.from_angle(PI * i / 24.0) * r)
	ring.append(ring[0])
	draw_polyline(ring, Color(1, 1, 1, 0.5), 1.2, true)
	draw_rect(Rect2(c - Vector2(1.5 * k + 1.0, z), Vector2(3.0 * k + 2.0, 2.0 * z)), Color("dcc08c"))
	if edit != null:
		_draw_editor()
		return
	if live == null:
		return
	var m: float = size.x / 320.0
	if can_aim and aim != null and live.phase != "live":
		var o := to_map(live.S.x, live.S.z)
		var a := deg_to_rad(aim) - PI / 2
		var fan := PackedVector2Array([o])
		for i in 9:
			fan.append(o + Vector2.from_angle(a + lerpf(-0.13, 0.13, i / 8.0)) * R)
		draw_colored_polygon(fan, Color(UI.SUN, 0.28))
		draw_line(o, o + Vector2.from_angle(a) * R * 0.9, UI.SUN, 2.0, true)
	var kit: Dictionary = cx.side[live.I.bowl].kit
	for a in live.F:
		_dot(to_map(a.x, a.z), 7.5 * m, Color.WHITE if test else Color(kit.ui), Color("1b3a2a") if test else Color.WHITE)
	for a in [live.S, live.N]:
		_dot(to_map(a.x, a.z), 5.5 * m, UI.SUN, Color("1b2a20"))
	if live.phase != "ready":
		var b: Dictionary = live.ball
		var bp := Vector2(b.x, b.z).limit_length(radius)
		_dot(to_map(bp.x, bp.y), (4.6 + clampf(b.y * 0.25, 0.0, 7.0)) * m, Color("e23a3a") if test else Color.WHITE, Color.BLACK)

func _dot(p: Vector2, r: float, a: Color, b: Color) -> void:
	draw_circle(p, r + 1.5, b, true, -1.0, true)
	draw_circle(p, r, a, true, -1.0, true)

func _draw_editor() -> void:
	var f := UI.num(600)
	var p = editor_play
	_dot(to_map(p.S.x, p.S.z), 5.0, UI.SUN, Color("1b2a20"))
	draw_string(f, to_map(p.S.x, p.S.z) + Vector2(-60, -10), "Batter", HORIZONTAL_ALIGNMENT_CENTER, 120, 15, Color.WHITE)
	draw_arc(to_map(p.K.x, p.K.z), 6.0, 0, TAU, 20, Color.WHITE, 1.5, true)
	draw_arc(to_map(p.side, -20), 6.0, 0, TAU, 20, Color.WHITE, 1.5, true)
	for i in edit.size():
		var q := to_map(edit[i].x, edit[i].z)
		_dot(q, 11.0 if i == _drag else 8.5, Color(cx.side[p.I.bowl].kit.ui), Color.WHITE)
		draw_string_outline(f, q + Vector2(-70, 24), edit[i].n, HORIZONTAL_ALIGNMENT_CENTER, 140, 15, 4, Color(0, 0, 0, 0.55))
		draw_string(f, q + Vector2(-70, 24), edit[i].n, HORIZONTAL_ALIGNMENT_CENTER, 140, 15, Color.WHITE)
