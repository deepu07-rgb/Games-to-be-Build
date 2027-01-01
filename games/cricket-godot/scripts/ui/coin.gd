class_name Coin
extends Control
## The toss: a coin seen edge-on as it spins.

var turn := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(150, 150)
	size_flags_horizontal = SIZE_SHRINK_CENTER

func flip(heads: bool) -> void:
	turn = fmod(turn, TAU)
	var t := create_tween()
	t.tween_property(self, "turn", TAU * 7.0 + (0.0 if heads else PI), 1.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	await t.finished

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var k := cos(turn)
	var up := absf(sin(clampf(turn / (TAU * 7.0), 0.0, 1.0) * PI)) * 26.0
	draw_set_transform(size / 2.0 - Vector2(0, up), 0, Vector2(1, maxf(0.06, absf(k))))
	draw_circle(Vector2(0, 3), 62, Color("9a7418"), true, -1.0, true)
	draw_circle(Vector2.ZERO, 62, Color("e3b23c"), true, -1.0, true)
	draw_arc(Vector2.ZERO, 53, 0, TAU, 48, Color("9a7418"), 2.5, true)
	var ink := Color("7a5a10")
	if k >= 0.0: # heads: crossed bats and a ball
		draw_line(Vector2(-22, 32), Vector2(14, -30), ink, 9, true)
		draw_line(Vector2(22, 32), Vector2(-14, -30), ink, 9, true)
		draw_circle(Vector2(0, -36), 7, ink, true, -1.0, true)
	else: # tails: stumps
		for x in [-17, 0, 17]:
			draw_line(Vector2(x, -26), Vector2(x, 34), ink, 7, true)
		draw_line(Vector2(-22, -31), Vector2(22, -31), ink, 6, true)
