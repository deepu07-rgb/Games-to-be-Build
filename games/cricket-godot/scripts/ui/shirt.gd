class_name Shirt
extends Control
## Team badge: a small shirt drawn in the kit colours.

const BODY := [[15, 5], [24, 9], [33, 5], [45, 12], [40, 21], [35, 18], [35, 44], [13, 44], [13, 18], [8, 21], [3, 12]]
var kit: Dictionary
var number

static func make(team: Dictionary, px := 44, num = null) -> Shirt:
	var s := Shirt.new()
	s.kit = team.kit
	s.number = num
	s.custom_minimum_size = Vector2(px, px)
	s.size_flags_horizontal = SIZE_SHRINK_CENTER
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	s.mouse_filter = MOUSE_FILTER_IGNORE
	return s

func _poly(list: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for v in list:
		p.append(Vector2(v[0], v[1]))
	return p

func _draw() -> void:
	var k := minf(size.x, size.y) / 48.0
	draw_set_transform((size - Vector2.ONE * 48.0 * k) / 2.0, 0, Vector2(k, k))
	var body := _poly(BODY)
	var k2 := Color(kit.k2)
	draw_colored_polygon(body, Color(kit.shirt))
	var sleeves := [[[0, 0], [13, 0], [13, 22], [0, 22]], [[35, 0], [48, 0], [48, 22], [35, 22]]]
	var marks := []
	match int(kit.pat):
		1: marks = [[[12, 17], [17, 17], [17, 45], [12, 45]], [[31, 17], [36, 17], [36, 45], [31, 45]]]
		2: marks = [[[0, 0], [48, 0], [48, 20], [24, 24], [0, 20]]]
		3: marks = [[[10, 34], [38, 14], [38, 23], [10, 43]]] + sleeves
		4: marks = [[[10, 32], [38, 32], [38, 46], [10, 46]]]
		5:
			marks = sleeves
			for x in [16, 20, 24, 28, 32]:
				marks.append([[x - 0.5, 8], [x + 0.5, 8], [x + 0.5, 46], [x - 0.5, 46]])
		6: marks = [[[20, 6], [28, 6], [28, 46], [20, 46]]]
	for m in marks:
		for piece in Geometry2D.intersect_polygons(body, _poly(m)):
			draw_colored_polygon(piece, k2)
	draw_polyline(_poly([[18.5, 6.5], [24, 14], [29.5, 6.5]]), Color(kit.k3), 2.4, true)
	body.append(body[0])
	draw_polyline(body, Color(0, 0, 0, 0.4), 1.2, true)
	if number != null:
		var f := UI.num(800)
		draw_string(f, Vector2(9, 36), str(number), HORIZONTAL_ALIGNMENT_CENTER, 30, 16, Color(kit.ink))
