class_name Cards
extends RefCounted
## Scorecards, charts and player cards.

const RUN_COLOURS := { 1: "e9efe9", 2: "7fc8f8", 3: "c9a3ff", 4: "ffd34d", 6: "ff5c4d" }
const RUN_NAMES := { 1: "Ones", 2: "Twos", 3: "Threes", 4: "Fours", 6: "Sixes" }

static func role_name(p: Dictionary) -> String:
	return { "BAT": "Batter", "BWL": "Bowler", "AR": "All-rounder", "WK": "Wicketkeeper" }.get(p.role, "Player")

static func style_name(p: Dictionary) -> String:
	return "%s-hand bat" % ("Left" if p.hand == "L" else "Right") + (" · " + Data.BOWL[p.bowl][0] if p.bowl != "-" else "")

static func meters(p: Dictionary) -> Control:
	var L := [["Batting", p.bat], ["Power", p.pow], ["Timing", p.tim], ["Against pace", p.vsPace], ["Against spin", p.vsSpin], ["Running", p.run]]
	if p.bowl != "-":
		L += [["Bowling", p.bw], ["Accuracy", p.acc], ["Turn" if Data.is_spin(p.bowl) else "Movement", p.mov], ["Stamina", p.stam]]
	L.append(["Fielding", p.fld])
	return UI.col(L.map(func(q): return UI.meter(q[0], q[1])), 5)

static func player(p: Dictionary, t: Dictionary) -> Control:
	var skills := []
	for k in p.skills:
		skills.append(UI.line([UI.label(k, 20, UI.GREEN3, UI.num(700)), UI.note(Data.SKILLS[k][1])], 10))
	return UI.col([
		UI.line([Shirt.make(t, 88, p.num), UI.col([UI.lead("%s, %s" % [role_name(p), t.name]), UI.note(style_name(p)), UI.note("Usual speed %d km/h" % p.pace) if p.bowl != "-" and p.pace else null], 2)], 16),
		meters(p), UI.col(skills, 6),
	], 16)

## Columns with a width of 0 share the space that is left. Rows: { cells, on, cut }
static func table(head: Array, widths: Array, rows: Array) -> Control:
	var out := UI.col([], 0)
	var add := func(cells: Array, bg: Color, col: Color, px: int, cut: bool):
		var h := UI.line([], 6)
		for i in cells.size():
			var c = cells[i]
			if not c is Control:
				c = UI.label(c, px, col, UI.num(600) if i else UI.num(700))
				c.clip_text = widths[i] == 0
				c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if widths[i] == 0 else TextServer.OVERRUN_NO_TRIMMING
				if widths[i]:
					c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			if widths[i]:
				c.custom_minimum_size.x = widths[i]
			else:
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(c)
		var b := UI.box(bg, 0, 8, 4)
		b.border_width_bottom = 2 if cut else 1
		b.border_color = UI.RED if cut else UI.LINE
		out.add_child(UI.panel(h, b))
	add.call(head, Color.TRANSPARENT, UI.MUT, 16, false)
	for r in rows:
		add.call(r.cells, Color("e2efe6") if r.get("on") else Color.TRANSPARENT, UI.INK, 19, true if r.get("cut") else false)
	return out

static func _name(s: String, fn: Callable) -> Button:
	var b := UI.btn(s, fn, "FlatButton")
	b.custom_minimum_size.y = 32
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", 19)
	return b

## One innings.
static func card(cx: Ctx, k: int, on_player: Callable) -> Control:
	var I: Dictionary = cx.m.inns[k]
	var T: Dictionary = cx.side[I.bat]
	var dark := UI.box(UI.GREEN, 4, 14, 6)
	dark.border_width_left = 7
	dark.border_color = Color(T.kit.ui)
	var w := Color.WHITE
	var top := UI.panel(UI.line([
		Shirt.make(T, 38), UI.label(T.name, 26, w, UI.num(800)), UI.label("Super Over" if I.so else "following on" if I.fo else "", 17, Color("b8cec2")), UI.space(),
		UI.label("%d%s%s" % [I.r, "/%d" % I.w if I.w < I.maxW else "", " dec" if I.dec else ""], 32, w, UI.num(800)),
		UI.label("%s ov · %.2f" % [Rules.overs_str(I.b), Rules.rr(I.r, I.b)], 18, Color("b8cec2")),
	], 12), dark)
	var bats := []
	for p in I.order:
		var b: Dictionary = I.bats[p]
		bats.append({ "on": b.in and not I.end, "cells": [
			_name(cx.name_(p) + (" (c)" if p == cx.captain(I.bat) else "") + (" †" if p == cx.keeper(I.bat) else ""), on_player.bind(p)),
			UI.label(Rules.how_out(b, cx.short), 16, UI.MUT, null), int(b.r), int(b.b), int(b.f), int(b.s), "%.1f" % (b.r * 100.0 / b.b) if b.b else "–"] })
		var how: Label = bats[-1].cells[1]
		how.clip_text = true
		how.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var bowls := []
	for q in I.bowls.values():
		bowls.append({ "on": q.pid == I.bowler and not I.end, "cells": [_name(cx.name_(q.pid), on_player.bind(q.pid)), Rules.overs_str(q.b), int(q.m), int(q.r), int(q.w), "%.2f" % Rules.rr(q.r, q.b), int(q.dots)] })
	var x: Dictionary = I.x
	var yet: Array = I.lineup.filter(func(p): return not I.bats.has(p))
	var fow: Array = I.fow.map(func(f): return "%d-%d (%s, %s)" % [f.w, f.r, cx.last(f.pid), Rules.overs_str(f.b)])
	return UI.col([
		top, table(["Batter", "", "R", "B", "4s", "6s", "SR"], [0, 0, 44, 44, 36, 36, 62], bats),
		UI.note("Extras %d (w %d, nb %d, b %d, lb %d)" % [x.w + x.nb + x.b + x.lb + x.p, x.w, x.nb, x.b, x.lb]),
		UI.note("Yet to bat: " + ", ".join(yet.map(cx.name_))) if yet else null,
		table(["Bowler", "O", "M", "R", "W", "Econ", "Dots"], [0, 54, 40, 48, 40, 60, 50], bowls),
		UI.note("Fall of wickets: " + ", ".join(fow)) if fow else null,
	], 12)

# ------------------------------------------------------------ charts
static func _chart(h: float, paint: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(500, h)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): paint.call(c, c.size.x, h))
	return c

static func _tick(c: Control, at: Vector2, s, align := HORIZONTAL_ALIGNMENT_CENTER, col := UI.MUT, px := 15) -> void:
	var x := at.x - 60.0 if align == HORIZONTAL_ALIGNMENT_CENTER else at.x - 120.0 if align == HORIZONTAL_ALIGNMENT_RIGHT else at.x
	c.draw_string(UI.num(600), Vector2(x, at.y), str(s), align, 120, px, col)

static func _plays(cx: Ctx) -> Array:
	return cx.m.inns.filter(func(I): return not I.so and I.overs.size())

## Runs in each over with the wickets above.
static func overs(cx: Ctx) -> Control:
	var out := []
	for I in _plays(cx):
		var T: Dictionary = cx.side[I.bat]
		var n: int = maxi(maxi(int(JS.nz(cx.m.fmt.get("overs"), 0)), I.overs.size()), 5)
		var mx := 12.0
		for o in I.overs:
			mx = maxf(mx, o.r)
		out.append(UI.col([UI.note("%s: runs in each over. Dots are wickets." % T.name), _chart(180, func(c, W, H):
			var bw: float = (W - 34.0) / n
			var y := func(v): return H - 22.0 - v / mx * (H - 48.0)
			for v in [0, 6, 12, 18, 24]:
				if v <= mx:
					c.draw_line(Vector2(28, y.call(v)), Vector2(W, y.call(v)), UI.LINE, 1.0)
					_tick(c, Vector2(22, y.call(v) + 5), v, HORIZONTAL_ALIGNMENT_RIGHT)
			for i in I.overs.size():
				var o: Dictionary = I.overs[i]
				c.draw_rect(Rect2(30 + i * bw + bw * 0.12, y.call(o.r), maxf(1.0, bw * 0.76), H - 22.0 - y.call(o.r)), Color(T.kit.ui))
				for k in int(o.w):
					c.draw_circle(Vector2(30 + (i + 0.5) * bw, y.call(o.r) - 7.0 - k * 10.0), minf(4.5, bw * 0.4), UI.RED, true, -1.0, true)
			var gap := 10 if n > 25 else 5
			for o in range(gap, n + 1, gap):
				_tick(c, Vector2(30 + (o - 0.5) * bw, H - 5.0), o)
		)], 4))
	return UI.col(out, 18) if out else UI.note("The chart appears after the first over.")

## Total after each over.
static func worm(cx: Ctx) -> Control:
	var L := _plays(cx)
	if L.is_empty():
		return UI.note("The chart appears after the first over.")
	var n: int = JS.nz(cx.m.fmt.get("overs"), 0)
	var top := 60.0
	for I in L:
		n = maxi(n, I.overs.size())
		top = maxf(top, I.r)
	top *= 1.08
	return UI.col([UI.note("Total after each over. Dots are wickets. A side’s second innings is thinner."), _chart(300, func(c, W, H):
		var X := func(o): return 40.0 + o / float(n) * (W - 110.0)
		var Y := func(v): return H - 26.0 - v / top * (H - 44.0)
		var st := 100 if top > 400 else 50 if top > 160 else 25
		for v in range(0, int(top) + 1, st):
			c.draw_line(Vector2(40, Y.call(v)), Vector2(W, Y.call(v)), UI.LINE, 1.0)
			_tick(c, Vector2(34, Y.call(v) + 5), v, HORIZONTAL_ALIGNMENT_RIGHT)
		var seen := {}
		for I in L:
			var T: Dictionary = cx.side[I.bat]
			var col := Color(T.kit.ui)
			var pts := PackedVector2Array([Vector2(X.call(0), Y.call(0))])
			for i in I.overs.size():
				pts.append(Vector2(X.call(i + 1), Y.call(I.overs[i].tot)))
			c.draw_polyline(pts, col, 1.8 if seen.has(I.bat) else 3.5, true)
			seen[I.bat] = true
			for f in I.fow:
				c.draw_circle(Vector2(X.call(f.b / 6.0), Y.call(f.r)), 6.0, UI.PAPER, true, -1.0, true)
				c.draw_circle(Vector2(X.call(f.b / 6.0), Y.call(f.r)), 4.2, col, true, -1.0, true)
			_tick(c, pts[-1] + Vector2(7, 4), "%s %d" % [T.code, I.r], HORIZONTAL_ALIGNMENT_LEFT, UI.INK, 17)
		var gap := 10 if n > 25 else 5
		for o in range(gap, n + 1, gap):
			_tick(c, Vector2(X.call(o), H - 6.0), o)
	)], 4)

static func wagon(cx: Ctx) -> Control:
	var state := { "k": cx.m.cur, "pid": "" }
	var out := UI.col([], 12)
	var again := [Callable()]
	var draw := func():
		UI.clear(out)
		var I: Dictionary = cx.m.inns[state.k]
		var inns := []
		for i in cx.m.inns.size():
			inns.append([i, cx.side[cx.m.inns[i].bat].name + (" Super Over" if cx.m.inns[i].so else "")])
		var who := [["", "Everyone"]]
		for p in I.order:
			who.append([p, cx.name_(p)])
		out.add_child(UI.line([UI.named("Innings", UI.select(inns, state.k, func(v): state.k = v; state.pid = ""; again[0].call())), UI.named("Batter", UI.select(who, state.pid, func(v): state.pid = v; again[0].call()))], 14))
		var L: Array = I.wagon.filter(func(w): return state.pid == "" or w.p == state.pid)
		if L.is_empty():
			out.add_child(UI.note("No scoring shots recorded yet."))
			return
		var c := Control.new()
		c.custom_minimum_size = Vector2(360, 360)
		c.draw.connect(func():
			var o := Vector2(180, 180)
			c.draw_circle(o, 172, Color("2d7a3b"), true, -1.0, true)
			c.draw_arc(o, 172, 0, TAU, 72, Color.WHITE, 2.0, true)
			c.draw_rect(Rect2(o.x - 5, o.y - 24, 10, 48), Color("d9bd8a"))
			for w in L:
				var d: float = minf(1.0, (w.d if w.d else 30.0) / 70.0) * 163.0
				c.draw_line(o + Vector2(0, 21), o + Vector2(sin(w.a) * d, 21 - cos(w.a) * d), Color(RUN_COLOURS.get(int(w.r), "ffffff")), 3.0 if w.r > 3 else 1.7, true)
			_tick(c, Vector2(330, 24), "Off", HORIZONTAL_ALIGNMENT_CENTER, UI.INK, 17)
			_tick(c, Vector2(28, 24), "Leg", HORIZONTAL_ALIGNMENT_CENTER, UI.INK, 17)
		)
		var key := []
		for r in RUN_COLOURS:
			var sw := UI.panel(null, UI.box(Color(RUN_COLOURS[r]), 3, 0, 0, Color.TRANSPARENT, UI.LINE))
			sw.custom_minimum_size = Vector2(22, 14)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			key.append(UI.line([sw, UI.label(RUN_NAMES[r], 18), UI.label(L.filter(func(w): return int(w.r) == r).size(), 22, UI.INK, UI.num(800))], 10))
		out.add_child(UI.line([c, UI.col(key, 10)], 28))
	again[0] = draw
	draw.call()
	return out

static func stands(cx: Ctx) -> Control:
	var out := []
	for I in cx.m.inns:
		if I.so:
			continue
		var T: Dictionary = cx.side[I.bat]
		var L: Array = (I.pss + ([] if I.end else [I.ps])).filter(func(p): return p.w <= 10)
		var mx := 40.0
		for p in L:
			mx = maxf(mx, p.r)
		var rows := [UI.head3(T.name + " partnerships")]
		for p in L:
			var bar := _chart(12, func(c, W, H): c.draw_rect(Rect2(0, 1, maxf(2.0, p.r / mx * W), H - 2), Color(T.kit.ui)))
			bar.custom_minimum_size.x = 160
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var by: Dictionary = JS.nz(p.get("by"), {})
			var nth := UI.label(Comp.ordinal(int(p.w)), 18, UI.INK, UI.num(700))
			nth.custom_minimum_size.x = 44
			var tot := UI.label("%d (%d)" % [p.r, p.b], 19, UI.INK, UI.num(700))
			tot.custom_minimum_size.x = 84
			var names := UI.note(", ".join(by.keys().map(func(q): return "%s %d" % [cx.last(q), by[q]])))
			rows.append(UI.line([nth, bar, tot, names], 12))
		out.append(UI.col(rows, 6))
	return UI.col(out, 18)

static func ball_by_ball(cx: Ctx) -> Control:
	var rows := []
	var log_: Array = cx.m.log.slice(-90)
	log_.reverse()
	for b in log_:
		var o := UI.label("%d.%d" % [b.o, b.b], 18, UI.MUT, UI.num(700))
		o.custom_minimum_size.x = 46
		rows.append(UI.line([o, Hud.pip(b), UI.label(b.t if b.get("t") else "%s to %s" % [cx.short(b.bowl), cx.short(b.bat)], 17, UI.INK, null, true)], 10))
	return UI.col(rows, 6) if rows else UI.note("No balls bowled yet.")

static func full(cx: Ctx, on_player: Callable) -> Control:
	var L := []
	var seen := {}
	for i in cx.m.inns.size():
		var I: Dictionary = cx.m.inns[i]
		seen[I.bat] = seen.get(I.bat, 0) + 1
		var s: String = cx.side[I.bat].code + (" Super Over" if I.so else " " + Comp.ordinal(seen[I.bat]) if cx.m.fmt.inns == 4 else "")
		L.append([s, card.bind(cx, i, on_player)])
	L += [["Overs", overs.bind(cx)], ["Worm", worm.bind(cx)], ["Wagon wheel", wagon.bind(cx)], ["Stands", stands.bind(cx)], ["Ball by ball", ball_by_ball.bind(cx)]]
	return UI.tabs(L, cx.m.inns.size() - 1)
