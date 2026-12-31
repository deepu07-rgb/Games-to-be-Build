class_name Menus
extends RefCounted
## Every screen outside a match: home, quick match, toss, tournaments, results, the team and player editor, settings and help.

const CELEB := { "aeroplane": "Aeroplane", "fistPump": "Fist pump", "leap": "Big leap", "kneeSlide": "Knee slide", "hush": "Hush the crowd", "armsWide": "Arms wide", "archer": "Archer", "cupEar": "Cupped ear", "skyPoint": "Point to the sky", "chestThump": "Chest thump" }
const TON := { "hundredArms": "Arms wide, helmet off", "hundredLeap": "Leap and punch", "hundredSword": "Sword twirl", "hundredBow": "Bow to the crowd", "hundredKneel": "Kneel and look up" }
const FORMATS := [["T20", "T20"], ["ODI", "ODI"], ["TEST", "Test"]]
const OVERS := {
	"T20": [[2, "2"], [5, "5"], [10, "10"], [20, "20, full"]], "ODI": [[10, "10"], [20, "20"], [50, "50, full"]],
	"TEST": [[15, "15 a day"], [30, "30 a day"], [90, "90 a day, full"]],
}
const LEVELS := ["Easy", "Medium", "Hard", "Legend"]
const PATTERNS := [[0, "Plain"], [1, "Panels"], [2, "Yoke"], [3, "Sash"], [4, "Band"], [5, "Pinstripe"], [6, "Centre"]]

var app: App
var _scr: Control = null
var _back := Callable()
var _quick := {}
var _tc := {}
var _last := {}                      ## last quick match, for "Play again"
var _bg = null
var _shown := 0

func _init(a: App) -> void:
	app = a

func close() -> void:
	if _scr:
		_scr.queue_free()
		_scr = null
	_shown += 1

func go_back() -> void:
	if _back.is_valid():
		_back.call()

func _show(c: Control, back := Callable()) -> void:
	close()
	_scr = Control.new()
	_scr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scr.add_child(c)
	app.root.add_child(_scr)
	_back = back

## A paper panel with a title, a scrolling body and buttons along the bottom.
func _panel(title: String, back: Callable, body: Control, foot := [], o := {}) -> void:
	var b := UI.btn("", back, "FlatButton")
	b.icon = UI._tinted(UI.icon("back", "<path d='M13 3L6 10l7 7'/>", 26), UI.INK)
	b.tooltip_text = "Back"
	var name := UI.label(title, 34, UI.INK, UI.title_font())
	name.clip_text = true
	UI.grow(name)
	var parts := [UI.pad(UI.line([b, name, o.get("extra")], 8), 12, 10, 20, 4), UI.scroll(UI.pad(body, 24, 6, 24, 20))]
	if foot:
		var f := UI.line(foot, 10)
		f.alignment = BoxContainer.ALIGNMENT_END
		parts.append(UI.panel(f, UI.box(Color("efeee3"), 0, 22, 11)))
	var st := UI.box(UI.PAPER, 0)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 20
	var p := UI.panel(UI.col(parts, 0), st)
	var w: float = o.get("width", 860.0)
	_show(p, back)
	p.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE if o.get("left") else Control.PRESET_VCENTER_WIDE)
	if o.get("left"):
		p.offset_right = w
	else:
		p.anchor_left = 0.5
		p.anchor_right = 0.5
		p.anchor_top = 0.0
		p.anchor_bottom = 1.0
		p.offset_left = -w / 2.0
		p.offset_right = w / 2.0
		p.offset_top = 0
		p.offset_bottom = 0

# ------------------------------------------------------------ 3D behind the menus
func _find(t: Dictionary, id):
	return JS.find(t.players, func(p): return p.id == id)

func backdrop() -> void:
	var t := app.team(app.fav)
	var g := app.view
	if _bg == null:
		var L: Array = Data.VENUES.filter(func(v): return v.tiers > 1)
		_bg = L[int(Time.get_unix_time_from_system() / 86400) % L.size()]
	g.venue(_bg, "dusk", _bg.pitch)
	var xi: Array = t.xi.filter(func(i): return _find(t, i) != null)
	var bat = xi[0]
	var bowl = JS.nz(JS.find(xi, func(i): return _find(t, i).role == "BWL"), xi[-1])
	var cap = JS.nz(JS.find(xi, func(i): return _find(t, i).cap), xi[2])
	var ids := []
	for i in [bowl, cap, bat]:
		if not i in ids:
			ids.append(i)
	g.scenes.lineup(t, ids, false, 0.0, 0.92, ids.map(func(i): return "bat" if i == bat else "bowl" if i == bowl else "field"))
	g.excite(0.3, INF)
	g.stadium.board({ "t": "PAVILION END", "big": t.code, "l": [] })
	g.cut("fixed", { "p": Vector3(-1.55, 1.32, 6.3), "l": Vector3(-1.38, 1.13, 0), "f": 30.0, "k": 8.0 })

# ------------------------------------------------------------ home
func home() -> void:
	backdrop()
	var sv = Store.fetch("match")
	var t = app.tour
	var going: bool = t != null and not t.done
	var act := func(name: String, sub: String, fn: Callable, kind := "GreenButton"):
		var l := UI.label(sub, 16, Color(1, 1, 1, 0.82), null, true)
		return UI.press(UI.col([UI.label(name, 26, Color.WHITE, UI.num(700)), l if sub else null], 0), fn, kind)
	var list := []
	if sv:
		var I = Rules.innings(sv.m)
		list.append(act.call("Continue match", "%s v %s: %s %d/%d (%s)" % [app.team(sv.m.ids[0]).name, app.team(sv.m.ids[1]).name, app.team(sv.m.ids[I.bat]).code, I.r, I.w, Rules.overs_str(I.b)], app.resume_match.bind(sv), "MainButton"))
	list.append(act.call("Play a match", "Any two sides, any format", quick, "GreenButton" if sv else "MainButton"))
	list.append(act.call("Continue " + t.name if going else "Tournaments and series", tour_line(t) if going else "World Cups, Champions Trophy, Test Championship", hub if going else tours))
	list.append(act.call("Teams and players", "Rename and rate anyone, set skills", squad_list))
	var duo := [UI.grow(UI.btn("Settings", settings, "GreenButton")), UI.grow(UI.btn("How to play", help, "GreenButton"))]
	if not OS.has_feature("mobile"):
		duo.append(UI.btn("Quit", app.quit, "GreenButton"))
	list.append(UI.line(duo, 8))
	var title := UI.label("Pavilion\nEnd", 88, Color.WHITE, UI.title_font())
	title.add_theme_constant_override("line_spacing", -26)
	var sub := UI.label("T20, one-day and Test cricket", 23, Color.WHITE, UI.txt(600))
	for l in [title, sub]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
		l.add_theme_constant_override("shadow_offset_y", 3)
		l.add_theme_constant_override("shadow_outline_size", 6)
	var box := UI.col([title, sub, UI.pad(UI.col(list, 9), 0, 14, 0, 0)], 2)
	box.custom_minimum_size.x = 400
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_show(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	box.offset_left = 52
	box.offset_right = 452
	list[0].grab_focus.call_deferred()

func tour_line(t: Dictionary) -> String:
	var f = Comp.next_user(t)
	return "Next: %s, v %s" % [f.stage, app.team(f.b if f.a == t.user else f.a).name] if f else "Your side is out. See how it ends"

# ------------------------------------------------------------ quick match
func _team_pick(val: String, fn: Callable) -> Control:
	var kids := []
	for t in app.teams:
		var name := UI.label(t.name, 17, UI.INK, UI.num(700))
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.clip_text = true
		var c := UI.col([Shirt.make(t, 42), name], 2)
		kids.append(UI.press(c, fn.bind(t.id), "RowButton", t.id == val))
	return UI.grid(kids, 5, 7)

func _other(id: String) -> String:
	return JS.find(app.teams, func(t): return t.id != id).id

func _redraw(box: Control, build: Callable) -> void:
	UI.clear(box)
	for c in build.call():
		box.add_child(c)

func _difficulty() -> Control:
	return UI.row("Difficulty", UI.seg(LEVELS, app.cfg.diff, func(v): app.cfg.diff = v; app.save_settings()))

func quick() -> void:
	var q := _quick
	if q.is_empty():
		q.merge({ "a": app.fav, "b": _other(app.fav), "fmt": "T20", "ov": { "T20": 5, "ODI": 10, "TEST": 30 }, "venue": "river", "time": "night", "pitch": "" })
	var box := UI.col([], 16)
	var again := [Callable()]
	var set_ := func(v, k: String):
		q[k] = v
		if k == "a" and q.a == q.b:
			q.b = _other(v)
		elif k == "b" and q.a == q.b:
			q.a = _other(v)
		elif k == "venue":
			q.pitch = ""
		elif k == "fmt" and v == "TEST":
			q.time = "day"
		again[0].call()
	again[0] = _redraw.bind(box, func():
		var V = JS.find(Data.VENUES, func(x): return x.id == q.venue)
		var pitch: String = q.pitch if q.pitch else V.pitch
		return [
			UI.head3("Your team"), _team_pick(q.a, set_.bind("a")), UI.head3("Opponents"), _team_pick(q.b, set_.bind("b")),
			UI.row("Format", UI.seg(FORMATS, q.fmt, set_.bind("fmt"))),
			UI.row("Overs, over five days" if q.fmt == "TEST" else "Overs", UI.seg(OVERS[q.fmt], q.ov[q.fmt], func(v): q.ov[q.fmt] = v)),
			UI.row("Ground", UI.select(Data.VENUES.map(func(v): return [v.id, "%s, %s" % [v.name, v.city]]), q.venue, set_.bind("venue"))),
			UI.row("Pitch", UI.select(Data.PITCHES.keys().map(func(p): return [p, p]), pitch, set_.bind("pitch")), Data.PITCHES[pitch].note),
			UI.row("Time", UI.seg([["day", "Day"], ["dusk", "Evening"], ["night", "Night"]], q.time, func(v): q.time = v)),
			UI.row("You play", UI.seg([["both", "Bat and bowl"], ["bat", "Bat only"], ["bowl", "Bowl only"], ["watch", "Watch"]], app.cfg.control, func(v): app.cfg.control = v; app.save_settings())),
			_difficulty(),
		])
	again[0].call()
	_panel("Play a match", home, box, [UI.btn("Pick your eleven", func():
		app.fav = q.a
		Store.put("fav", q.a)
		pick_xi(app.team(q.a), quick, func(): toss(q.duplicate(true)), "Go to the toss")
	, "MainButton")])

# ------------------------------------------------------------ choosing the side: pick two names to swap them
func _swapper(ids: Array, bench: Array, P: Callable, changed := Callable()) -> Control:
	var box := UI.line([], 20)
	var sel := [null]
	var again := [Callable()]
	var tap := func(id):
		if sel[0] == null:
			sel[0] = id
		else:
			if sel[0] != id:
				var A := ids if sel[0] in ids else bench
				var B := ids if id in ids else bench
				var x := A.find(sel[0])
				var y := B.find(id)
				A[x] = id
				B[y] = sel[0]
				if changed.is_valid():
					changed.call()
			sel[0] = null
		again[0].call_deferred()
	var side := func(title: String, L: Array):
		var rows := [UI.head3(title)]
		for i in L.size():
			var p: Dictionary = P.call(L[i])
			var no := UI.label(str(i + 1) if is_same(L, ids) else "", 18, UI.MUT, UI.num(700))
			no.custom_minimum_size.x = 22
			var rate: String = "Bowl %d" % p.bw if p.role == "BWL" else "Bat %d, bowl %d" % [p.bat, p.bw] if p.role == "AR" else "Bat %d" % p.bat
			var name := UI.label(p.name + (" (c)" if p.cap else "") + (" †" if p.role == "WK" else ""), 20, UI.INK, UI.num(700))
			var st := UI.label(Cards.style_name(p), 14, UI.MUT)
			for l in [name, st]:
				l.clip_text = true
			rows.append(UI.press(UI.line([no, UI.col([name, st], -2), UI.label(rate, 18, UI.INK, UI.num(600))], 8), tap.bind(L[i]), "RowButton", sel[0] == L[i]))
		return UI.col(rows, 5)
	again[0] = _redraw.bind(box, func(): return [side.call("Batting order", ids)] + ([side.call("On the bench", bench)] if bench else []))
	again[0].call()
	return box

func pick_xi(t: Dictionary, back: Callable, next: Callable, label: String) -> void:
	_tidy(t)
	var ids: Array = t.xi.duplicate()
	var bench: Array = t.players.map(func(p): return p.id).filter(func(i): return not i in ids)
	var P := func(i): return _find(t, i)
	var warn := UI.lead("")
	var go := UI.btn(label, func(): t.xi = ids.duplicate(); app.save_teams(); next.call(), "MainButton")
	var check := func():
		var n := ids.filter(func(i): return P.call(i).bowl != "-").size()
		var k := ids.any(func(i): return P.call(i).role == "WK")
		warn.text = "Only %d bowlers. You need at least five to bowl every over." % n if n < 5 else "No specialist wicketkeeper in the side." if not k else "Pick two players to swap them."
		go.disabled = n < 5
	check.call()
	_panel(t.name + " eleven", back, UI.col([warn, _swapper(ids, bench, P, check)], 10), [go], { "width": 980.0 })

## Eleven players who are still in the squad.
func _tidy(t: Dictionary) -> void:
	t.xi = t.xi.filter(func(i): return _find(t, i) != null)
	for p in t.players:
		if t.xi.size() < 11 and not p.id in t.xi:
			t.xi.append(p.id)

func order_dialog(f: MatchFlow, order: Array, cx: Ctx, pool) -> Array:
	var ids := order.duplicate()
	var bench: Array = pool.filter(func(p): return not p in ids) if pool else []
	return await f.ask("Choose three batters" if pool else "Batting order", UI.col([UI.note("Pick two players to swap them."), _swapper(ids, bench, func(i): return cx.P[i])]), [["Done", ids, "MainButton"]], true)

# ------------------------------------------------------------ toss
func toss(q: Dictionary, f = null) -> void:
	var A := app.team(q.a)
	var B := app.team(q.b)
	var U := app.team(app.tour.user) if f else A
	var O := B if U.id == A.id else A
	var V = JS.find(Data.VENUES, func(v): return v.id == q.venue)
	var pitch: String = q.pitch if q.pitch else V.pitch
	var msg := UI.label(U.name + " to call", 26, UI.INK, UI.txt(600), true)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var act := UI.line([], 12)
	act.alignment = BoxContainer.ALIGNMENT_CENTER
	var go := func(win: Dictionary, bat: bool):
		var wi := 0 if win.id == A.id else 1
		var first := wi if bat else 1 - wi
		var ts := { "win": wi, "bat": bat }
		var m = Comp.match_for(app.tour, f, app.teams, ts, first) if f else Rules.create_match({ "fmt": Data.make_format(q.fmt, q.ov[q.fmt]), "teams": [A, B], "venue": q.venue, "pitch": pitch, "time": q.time, "toss": ts, "first": first, "title": "" })
		if not f:
			_last = q
		app.start_match(m, { "user": [U.id == A.id, U.id == B.id], "tour": app.tour if f else null, "fix": f })
	var big := func(s: String, fn: Callable, kind := ""):
		var b := UI.btn(s, fn, kind)
		b.custom_minimum_size = Vector2(190, 54)
		return b
	var coin := Coin.new()
	var flip := func(call_: String):
		UI.clear(act)
		app.sound.play("coin")
		var heads := randf() < 0.5
		await coin.flip(heads)
		if not is_instance_valid(act) or not act.is_inside_tree():
			return
		var r := "Heads" if heads else "Tails"
		if call_ == r:
			msg.text = "%s. %s win the toss" % [r, U.name]
			act.add_child(big.call("Bat first", go.bind(U, true), "MainButton"))
			act.add_child(big.call("Bowl first", go.bind(U, false)))
		else:
			var bowl: bool = pitch == "Green" if q.fmt == "TEST" else randf() < (0.68 if pitch == "Green" or q.time == "night" else 0.4)
			msg.text = "%s. %s win the toss and choose to %s" % [r, O.name, "bowl" if bowl else "bat"]
			act.add_child(big.call("Take the field", go.bind(O, not bowl), "MainButton"))
		act.get_child(0).grab_focus()
	act.add_child(big.call("Heads", flip.bind("Heads")))
	act.add_child(big.call("Tails", flip.bind("Tails")))
	var badge := func(t: Dictionary):
		var l := UI.label(t.name, 26, UI.INK, UI.num(800))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return UI.col([Shirt.make(t, 92), l], 4)
	var where := UI.note("%s, %s. %s pitch. %s" % [V.name, V.city, pitch, Data.PITCHES[pitch].note])
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel("The toss", hub if f else quick, UI.col([UI.line([badge.call(A), UI.label("v", 28, UI.MUT, UI.title_font()), badge.call(B)], 10), where, coin, msg, act], 20), [], { "width": 640.0 })

# ------------------------------------------------------------ tournaments
func tours() -> void:
	var c := _tc
	if c.is_empty():
		c.merge({ "user": app.fav, "kind": "wct20", "overs": { "T20": 5, "ODI": 10, "TEST": 15 }, "sf": "T20", "n": 3, "opp": _other(app.fav) })
	var box := UI.col([], 16)
	var again := [Callable()]
	var set_ := func(v, k: String):
		if k == "opp" and v == c.user:
			return
		c[k] = v
		if c.opp == c.user:
			c.opp = _other(c.user)
		again[0].call()
	again[0] = _redraw.bind(box, func():
		var ser: bool = c.kind == "series"
		var f: String = c.sf if ser else Comp.COMPS[c.kind].fmt
		var kinds := []
		for k in Comp.COMPS:
			var x: Dictionary = Comp.COMPS[k]
			kinds.append(UI.press(UI.col([UI.label(x.name, 23, UI.INK, UI.num(700)), UI.note(x.desc)], 0), set_.bind(k, "kind"), "RowButton", k == c.kind))
		var L := [UI.head3("Competition"), UI.grid(kinds, 2), UI.head3("Your team"), _team_pick(c.user, set_.bind("user"))]
		if ser:
			L += [UI.head3("Opponents"), _team_pick(c.opp, set_.bind("opp")), UI.row("Format", UI.seg(FORMATS, c.sf, set_.bind("sf"))), UI.row("Matches", UI.seg([1, 3, 5], c.n, func(v): c.n = v))]
		return L + [UI.row("Overs, over five days" if f == "TEST" else "Overs", UI.seg(OVERS[f].filter(func(o): return o[0] > 2), c.overs[f], func(v): c.overs[f] = v)), _difficulty()])
	again[0].call()
	var foot := []
	if app.tour:
		foot.append(UI.btn("Last tournament" if app.tour.done else "Back to " + app.tour.name, hub))
	foot.append(UI.btn("Start", func():
		app.fav = c.user
		Store.put("fav", c.user)
		app.tour = Comp.create(c.kind, app.teams, { "user": c.user, "fmt": c.sf, "overs": c.overs[c.sf if c.kind == "series" else Comp.COMPS[c.kind].fmt], "n": c.n, "opp": c.opp })
		await _busy("Playing the opening matches", func(): await _catch_up())
		hub()
	, "MainButton"))
	_panel("Tournaments and series", home, box, foot)

## Other teams' matches, one each frame so the screen stays alive.
func _catch_up() -> void:
	var t: Dictionary = app.tour
	while not t.done:
		var f = Comp.next(t)
		if not f or f.a == t.user or f.b == t.user:
			break
		Comp.sim_fixture(t, f, app.teams)
		await app.get_tree().process_frame
	app.save_tour()

var working := false
func _busy(text: String, job: Callable) -> void:
	working = true
	app.get_viewport().gui_release_focus() # so Enter cannot press the same button again
	var w := UI.sheet(app.root, text, UI.note("One moment…"))
	await app.get_tree().process_frame
	await app.get_tree().process_frame
	await job.call()
	w.queue_free()
	working = false

func _score(x: Dictionary, id: String) -> String:
	var L := []
	for q in x.res.sc:
		if q.t == id:
			L.append("%d%s%s" % [q.r, "" if q.ao else "/%d" % q.w, "d" if q.d else ""])
	return " & ".join(L)

func _fixtures(t: Dictionary, nxt) -> Control:
	var rows := []
	for x in t.fixtures:
		var sides := []
		for id in [x.a, x.b]:
			var won: bool = x.res != null and x.res.win == id
			sides.append(UI.line([Shirt.make(app.team(id), 24), UI.grow(UI.label(app.team(id).name, 20, UI.INK, UI.num(800 if won else 600))), UI.label(_score(x, id) if x.res else "", 20, UI.INK, UI.num(800 if won else 600))], 8))
		var stage := UI.label(x.stage, 17, UI.MUT, UI.num(600))
		stage.custom_minimum_size.x = 100
		var txt: String = x.res.text + (". %s was man of the match" % app.player(x.res.mom).name if x.res.mom else "") if x.res else JS.find(Data.VENUES, func(v): return v.id == x.venue).name
		var mine: bool = t.user in [x.a, x.b]
		var note := UI.note(txt)
		note.size_flags_stretch_ratio = 1.1
		rows.append(UI.panel(UI.line([stage, UI.col(sides, 1), note], 16), UI.box(Color("fff3c4") if is_same(x, nxt) else Color("e2efe6") if mine else Color.WHITE, 4, 12, 7, Color.TRANSPARENT, UI.LINE)))
	return UI.col(rows, 6)

func _table(t: Dictionary) -> Control:
	var out := []
	var test: bool = t.fmt == "TEST"
	var groups: Array = t.groups if t.groups else [t.teams]
	for g in groups.size():
		if groups.size() > 1:
			out.append(UI.head3("Group " + "AB"[g]))
		var rows := []
		for r in Comp.table(t, g):
			var cells := [UI.line([Shirt.make(app.team(r.id), 24), UI.label(app.team(r.id).name, 20, UI.INK, UI.num(700))], 8), int(r.p), int(r.w), int(r.l), int(r.d), int(r.pts)]
			if not test:
				cells.append("%+.2f" % r.nrr)
			rows.append({ "cells": cells, "on": r.id == t.user, "cut": t.kind != "series" and rows.size() == (1 if groups.size() == 2 or t.kind == "wtc" else 3) })
		out.append(Cards.table(["Team", "P", "W", "L", "D" if test else "T", "Pts"] + ([] if test else ["NRR"]), [0, 44, 44, 44, 44, 54, 70], rows))
	if t.kind != "series":
		out.append(UI.note("Sides above the red line go through."))
	return UI.col(out, 12)

func _leaders(t: Dictionary) -> Control:
	var out := []
	for q in [["runs", "Most runs", func(s): return s.r], ["wkts", "Most wickets", func(s): return s.w], ["sixes", "Most sixes", func(s): return s.s], ["pts", "Best impact", func(s): return roundi(s.pts)]]:
		var rows := [UI.head3(q[1])]
		for x in Comp.leaders(t, q[0], 8):
			var n := UI.label(app.player(x.pid).name, 18)
			n.clip_text = true
			rows.append(UI.line([UI.grow(n), UI.label(app.team_of(x.pid).code, 15, UI.MUT), UI.label(int(q[2].call(x.s)), 21, UI.INK, UI.num(800))], 8))
		if rows.size() == 1:
			rows.append(UI.note("No matches yet."))
		out.append(UI.col(rows, 5))
	return UI.grid(out, 2, 28)

func hub() -> void:
	var t = app.tour
	if t == null:
		tours()
		return
	var f = Comp.next_user(t)
	var ser: bool = t.kind == "series"
	var lead: String
	var sub := ""
	if t.done:
		var sc: Array = t.score.duplicate() if ser else []
		sc.sort()
		lead = "The series is drawn" if not t.champion else "%s win the series %d–%d" % [app.team(t.champion).name, sc[1], sc[0]] if ser else app.team(t.champion).name + " are champions"
		if t.award:
			sub = "%s: %s" % [Comp.COMPS[t.kind].award, app.player(t.award).name]
	elif f:
		lead = "%s: %s v %s" % [f.stage, app.team(f.a).name, app.team(f.b).name]
		sub = "%s. %s pitch." % [JS.find(Data.VENUES, func(v): return v.id == f.venue).name, f.pitch]
		if ser:
			sub += " Series %d–%d" % Comp.series_score(t)
	else:
		lead = "Your side is out"
	var foot := []
	if t.done:
		if t.champion:
			foot.append(UI.btn("Watch the presentation", present))
		foot.append(UI.btn("New tournament", tours, "MainButton"))
	elif f:
		foot.append(UI.btn("Skip this match", func():
			await _busy("Playing the match", func(): Comp.sim_fixture(t, f, app.teams); await _catch_up())
			hub()
		))
		foot.append(UI.btn("Play match", func(): pick_xi(app.team(t.user), hub, func(): toss({ "a": f.a, "b": f.b, "venue": f.venue, "pitch": f.pitch, "time": f.time, "fmt": t.fmt }, f), "Go to the toss"), "MainButton"))
	else:
		foot.append(UI.btn("Play out the rest", func():
			await _busy("Playing the remaining matches", func():
				while not t.done:
					Comp.sim_fixture(t, Comp.next(t), app.teams)
					await app.get_tree().process_frame
				app.save_tour()
			)
			hub()
		, "MainButton"))
	_panel(t.name, home, UI.col([UI.lead(lead), UI.note(sub) if sub else null, UI.tabs([["Matches" if ser else "Fixtures", _fixtures.bind(t, f)], ["Table", _table.bind(t)], ["Leaders", _leaders.bind(t)]], 2 if t.done else 0)], 10), foot, { "width": 980.0 })

func _hub_again() -> void:
	backdrop()
	hub()

# ------------------------------------------------------------ results and presentations
func _low(kids: Array, back: Callable) -> void:
	var c := UI.col(kids, 12)
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	var p := UI.panel(c, UI.box(Color(UI.GREEN, 0.95), 8, 30, 20))
	_show(p, back)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_bottom = -26
	p.offset_top = -26

func _winner(what: String, t: Dictionary, p: Dictionary, line: String) -> Control:
	var l := UI.line([Shirt.make(t, 66, p.num), UI.col([UI.label(what, 18, UI.SUN, UI.txt(600)), UI.label(p.name, 32, Color.WHITE, UI.num(800)), UI.label(line, 18, Color("d7e4dc"))], -2)], 14)
	l.alignment = BoxContainer.ALIGNMENT_CENTER
	return l

func _mid(kids: Array) -> Control:
	var l := UI.line(kids, 10)
	l.alignment = BoxContainer.ALIGNMENT_CENTER
	return l

func result(cx: Ctx, V: Dictionary, t) -> void:
	var m = cx.m
	var g := app.view
	var white: bool = m.fmt.id == "TEST"
	var text: String = Rules.result_text(m, app.teams)
	var mom = m.awards.mom
	var star: Dictionary = cx.P[mom]
	var T: Dictionary = cx.side[0 if mom in m.xi[0] else 1]
	var final: bool = t != null and t.done and t.champion != null
	g.venue(V, m.time, m.pitch, not white)
	g.excite(1.0, 8.0)
	if m.result.type == "win":
		var w: Dictionary = cx.side[m.result.win]
		g.scenes.trophy_lift(w, m.xi[m.result.win], cx.captain(m.result.win), white, final)
		g.stadium.board({ "t": "RESULT", "big": w.code, "l": [] })
		if not final:
			g.scenes.no_trophy(w.kit)
	else:
		g.scenes.lineup(T, [mom], white, 0.0)
		g.cut("orbit")
		g.stadium.board({ "t": "RESULT", "big": "TIE" if m.result.type == "tie" else "DRAW", "l": [] })
	app.sound.say("%s. %s is the man of the match" % [text, star.name], true)
	var award := func(): g.scenes.star(T, mom, white)
	var scores := []
	for I in m.inns:
		if not I.so:
			var b := UI.box(UI.GREEN2, 4, 12, 3)
			b.border_width_bottom = 4
			b.border_color = Color(cx.side[I.bat].kit.ui)
			scores.append(UI.panel(UI.line([UI.label(cx.side[I.bat].code, 20, Color.WHITE, UI.num(700)), UI.label("%d%s" % [I.r, "/%d" % I.w if I.w < 10 else ""], 28, Color.WHITE, UI.num(800)), UI.label(Rules.overs_str(I.b), 17, Color("b8cec2"))], 8), b))
	var done := func():
		if final:
			present()
		elif t:
			_hub_again()
		else:
			home()
	var title := UI.label(text, 42, Color.WHITE, UI.title_font())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var buttons := [UI.btn("Scorecard", func():
		var w := [null]
		w[0] = UI.sheet(app.root, "Scorecard", Cards.full(cx, app.player_card), { "wide": true, "close": func(): w[0].queue_free() })
	), UI.btn("See the award", award)]
	if t == null and _last:
		buttons.append(UI.btn("Play again", func(): backdrop(); toss(_last)))
	buttons.append(UI.btn("Presentation" if final else "Continue", done, "MainButton"))
	_low([title, _mid(scores), _winner("Man of the match", T, star, Rules.player_line(m, mom)), _mid(buttons)], done)
	var n := _shown
	await app.get_tree().create_timer(6.5).timeout
	if n == _shown and g.scenes.active():
		award.call()

func present() -> void:
	var t: Dictionary = app.tour
	var T := app.team(t.champion)
	var cap = JS.nz(JS.find(T.players, func(p): return p.cap and p.id in T.xi), T.players[0])
	var g := app.view
	var white: bool = t.fmt == "TEST"
	g.venue(JS.find(Data.VENUES, func(v): return v.id == t.fixtures[-1].venue), "night", "Balanced", not white)
	g.scenes.trophy_lift(T, T.xi, cap.id, white)
	g.stadium.board({ "t": "CHAMPIONS", "big": T.code, "l": [] })
	g.stadium.flash("CHAMPIONS", Color(T.kit.ui), Color.WHITE)
	app.sound.big()
	var title := UI.label(T.name + (" win the series" if t.kind == "series" else " win the " + t.name), 42, Color.WHITE, UI.title_font())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var kids := [title]
	var buttons := []
	if t.award:
		var st: Dictionary = t.book[t.award]
		var A := app.player(t.award)
		var bits := []
		for q in [[st.r, "runs"], [st.w, "wickets"], [st.c, "catches"]]:
			if q[0]:
				bits.append("%d %s" % q)
		kids.append(_winner(Comp.COMPS[t.kind].award, app.team_of(t.award), A, ", ".join(bits)))
		buttons.append(UI.btn("See " + A.name.split(" ")[-1], func(): g.scenes.star(app.team_of(t.award), t.award, white)))
	buttons.append(UI.btn("Continue", _hub_again, "MainButton"))
	kids.append(_mid(buttons))
	_low(kids, _hub_again)

# ------------------------------------------------------------ teams and players
func squads(cx: Ctx) -> Control:
	var L := []
	for i in 2:
		L.append([cx.side[i].name, func():
			var rows := []
			for id in cx.m.xi[i]:
				var p: Dictionary = cx.P[id]
				rows.append(UI.press(UI.line([UI.label(p.name, 20, UI.INK, UI.num(700)), UI.note(Cards.style_name(p)), UI.label(", ".join(p.skills), 16, UI.GREEN3, UI.txt(600))], 12), app.player_card.bind(id)))
			return UI.col(rows, 5)
		])
	return UI.tabs(L)

func _average(t: Dictionary, k: String) -> int:
	var L: Array = t.xi.map(func(i): return _find(t, i)).filter(func(p): return p != null).map(func(p): return p[k])
	L.sort()
	L = L.slice(-7 if k == "bat" else -5)
	var s := 0.0
	for v in L:
		s += v
	return roundi(s / maxi(1, L.size()))

func _confirm(title: String, body: String, yes: String, fn: Callable) -> void:
	var w := [null]
	w[0] = UI.sheet(app.root, title, UI.note(body), { "close": func(): w[0].queue_free(), "foot": [UI.btn("Cancel", func(): w[0].queue_free()), UI.btn(yes, func(): w[0].queue_free(); fn.call(), "MainButton")] })

func squad_list() -> void:
	var cards := []
	for t in app.teams:
		var c := UI.line([Shirt.make(t, 62), UI.col([UI.label(t.name, 24, UI.INK, UI.num(800)), UI.label("Batting %d, bowling %d" % [_average(t, "bat"), _average(t, "bw")], 16, UI.MUT)], 0)], 12)
		cards.append(UI.press(c, team_page.bind(t)))
	_panel("Teams and players", home, UI.col([UI.note("All players are fictional. Change any name, number, rating, skill or look, and it is saved on this device."), UI.grid(cards, 2, 10)], 14), [UI.btn("Reset all teams", _confirm.bind("Reset every team?", "All your names, ratings and line-ups go back to the originals.", "Reset", func():
		app.teams = Data.build_teams()
		app.save_teams()
		squad_list()
	))])

## Shirts are painted once and kept, so a change needs a new revision number.
func _repaint(t: Dictionary) -> void:
	for p in t.players:
		p.rev = p.get("rev", 0) + 1

func team_page(t: Dictionary) -> void:
	var kit := func(k: String, s: String):
		return UI.named(s, UI.colour(t.kit[k], func(v):
			t.kit[k] = v
			if k == "shirt":
				t.kit.ui = v
				t.kit.ink = "#14231c" if Color(v).get_luminance() > 0.55 else "#ffffff"
			_repaint(t)
			app.save_teams()
			team_page(t)
		))
	var rows := []
	for p in t.players:
		var no := UI.label(int(p.num), 21, UI.MUT, UI.num(700))
		no.custom_minimum_size.x = 34
		var best: int = p.bw if p.role == "BWL" else roundi((p.bat + p.bw) / 2.0 + 5) if p.role == "AR" else p.bat
		var where := UI.label("In the side" if p.id in t.xi else "Bench", 15, UI.MUT)
		where.custom_minimum_size.x = 76
		rows.append(UI.press(UI.line([no, UI.label(p.name + (" (c)" if p.cap else "") + (" †" if p.role == "WK" else ""), 21, UI.INK, UI.num(700)), UI.note("%s, %s" % [Cards.role_name(p), Cards.style_name(p).to_lower()]), where, UI.label(best, 24, UI.INK, UI.num(800))], 12), edit.bind(t, p)))
	var foot := [UI.btn("Rename everyone", _bulk.bind(t))]
	if t.players.size() < 20:
		foot.append(UI.btn("Add a player", func():
			var p: Dictionary = t.players[-1].duplicate(true)
			p.merge({ "id": "%sx%d" % [t.id, Time.get_ticks_usec()], "name": "New Player", "num": randi_range(1, 98), "cap": false }, true)
			t.players.append(p)
			app.save_teams()
			edit(t, p)
		))
	foot.append(UI.btn("Pick the eleven", pick_xi.bind(t, team_page.bind(t), team_page.bind(t), "Save eleven"), "MainButton"))
	_panel(t.name, squad_list, UI.col([
		UI.line([UI.named("Team name", UI.field(t.name, 22, func(v): t.name = v if v else t.name; app.save_teams())), kit.call("shirt", "Shirt"), kit.call("k2", "Second"), kit.call("k3", "Trim"), kit.call("trouser", "Trousers"), kit.call("cap", "Cap")], 12),
		UI.row("Shirt design", UI.seg(PATTERNS, int(t.kit.pat), func(v): t.kit.pat = v; _repaint(t); app.save_teams(); team_page(t))),
		UI.col(rows, 5),
	], 16), foot, { "extra": Shirt.make(t, 46), "width": 980.0 })

func _bulk(t: Dictionary) -> void:
	var a := TextEdit.new()
	a.text = "\n".join(t.players.map(func(p): return p.name))
	a.custom_minimum_size.y = 380
	var w := [null]
	var end := func(): w[0].queue_free()
	w[0] = UI.sheet(app.root, "Rename everyone", UI.col([UI.note("One name on each line, in squad order. Paste a list if you have one."), a]), { "close": end, "foot": [UI.btn("Save names", func():
		var L := a.text.split("\n")
		for i in mini(L.size(), t.players.size()):
			var n := L[i].strip_edges().left(28)
			if n and n != t.players[i].name:
				t.players[i].name = n
				t.players[i].rev = t.players[i].get("rev", 0) + 1
		app.save_teams()
		end.call()
		team_page(t)
	, "MainButton")] })

## A slider has been let go.
func _keep(end: bool, then := Callable()) -> void:
	if end:
		app.save_teams()
		if then.is_valid():
			then.call()

func edit(t: Dictionary, p: Dictionary) -> void:
	var g := app.view
	var look: Dictionary = p.look
	var show := func(act := ""):
		p.rev = p.get("rev", 0) + 1
		var A: Actor = g.scenes.lineup(t, [p.id], false, 0.0, 1.0, ["bat" if act == "ton" else "keep" if p.role == "WK" else "bowl"])[0]
		g.cut("fixed", { "p": Vector3(-1.15, 1.35, 4.4), "l": Vector3(-0.86, 1.02, 0), "f": 30.0, "k": 5.0 })
		if act == "wkt":
			var c: String = Anims.WICKET_CELEBS[int(look.celeb) % 10]
			A.play("armsWide" if c == "aeroplane" else c, { "blend": 0.2, "next": "stand" })
		elif act == "ton":
			A.play(Anims.HUNDRED_CELEBS[int(look.ton) % 5], { "blend": 0.2, "next": "batLean" })
	var set_ := func(v, d: Dictionary, k: String, act = null):
		d[k] = v
		app.save_teams()
		if act != null:
			show.call(act)
	var rate := func(k: String, s: String, lo := 5, hi := 99):
		return UI.row(s, UI.slider(lo, hi, p[k], func(v, end): p[k] = v; _keep(end)))
	var rename := func(v):
		p.name = v if v else p.name
		app.save_teams()
		edit(t, p)
	var bowling := func(v):
		p.bowl = v
		p.throwArm = "L" if v in ["LF", "LFM", "SLA", "LWS"] else "R"
		if v != "-":
			p.pace = Data.BOWL[v][1]
			if p.bw < 30:
				p.merge({ "bw": 60, "acc": 60, "mov": 60, "stam": 70 }, true)
		app.save_teams()
		show.call()
	var captain := func(v):
		for q in t.players:
			q.cap = q.cap and not v
		p.cap = v
		app.save_teams()
	var remove := func():
		t.players.erase(p)
		_edited(t)
	var who := func():
		var bowls := [["-", "Does not bowl"]]
		for k in Data.BOWL:
			if k != "-":
				bowls.append([k, Data.BOWL[k][0]])
		return UI.col([
			UI.named("Name", UI.field(p.name, 28, rename)),
			UI.named("Shirt number", UI.field(str(int(p.num)), 3, func(v): set_.call(clampi(int(v), 0, 999), p, "num", ""))),
			UI.named("Role", UI.select([["BAT", "Batter"], ["WK", "Wicketkeeper"], ["AR", "All-rounder"], ["BWL", "Bowler"]], p.role, set_.bind(p, "role", ""))),
			UI.named("Bats", UI.select([["R", "Right-hand"], ["L", "Left-hand"]], p.hand, set_.bind(p, "hand", ""))),
			UI.named("Bowls", UI.select(bowls, p.bowl, bowling)),
			UI.row("Captain", UI.toggle(p.cap, captain)),
			UI.btn("Remove from the squad", remove) if t.players.size() > 11 and not p.id in t.xi else null,
		], 12)
	var ratings := func():
		var spin = Data.is_spin(p.bowl)
		var L := [UI.head3("Batting"), rate.call("bat", "Batting"), rate.call("tim", "Timing"), rate.call("pow", "Power"), rate.call("vsPace", "Against pace"), rate.call("vsSpin", "Against spin"), rate.call("run", "Running")]
		if p.bowl != "-":
			L += [UI.head3("Bowling"), rate.call("bw", "Bowling"), rate.call("acc", "Accuracy"), rate.call("mov", "Turn" if spin else "Movement"), rate.call("stam", "Stamina"), rate.call("pace", "Speed, km/h", 70 if spin else 105, 105 if spin else 158)]
		return UI.col(L + [UI.head3("Fielding"), rate.call("fld", "Fielding")], 4)
	var skills := func():
		var box := UI.col([], 8)
		var note := UI.note("Choose up to four.")
		var kids := []
		for k in Data.SKILLS:
			if Data.SKILLS[k][0] == "bowl" and p.bowl == "-":
				continue
			var b := UI.btn(k, Callable(), "SegButton")
			b.toggle_mode = true
			b.button_pressed = k in p.skills
			b.pressed.connect(func():
				if k in p.skills:
					p.skills.erase(k)
				elif p.skills.size() < 4:
					p.skills.append(k)
				b.set_pressed_no_signal(k in p.skills)
				note.text = Data.SKILLS[k][1] if k in p.skills or p.skills.size() < 4 else "Four is the most. Take one off first."
				app.save_teams()
			)
			kids.append(b)
		box.add_child(note)
		box.add_child(UI.flow(kids, 7))
		return box
	var looks := func():
		var g2 := ButtonGroup.new()
		var skin := []
		for i in Data.SKIN.size():
			var b := UI.btn("", set_.bind(i, look, "tone", ""), "")
			b.custom_minimum_size = Vector2(46, 46)
			b.toggle_mode = true
			b.button_group = g2
			b.tooltip_text = "Skin tone %d" % (i + 1)
			for s in ["normal", "hover", "pressed", "hover_pressed"]:
				var st := UI.box(Color(Data.SKIN[i]), 23)
				if s.ends_with("pressed"):
					st.set_border_width_all(4)
					st.border_color = UI.GREEN
				b.add_theme_stylebox_override(s, st)
			b.button_pressed = int(look.tone) == i
			skin.append(b)
		var beard := 0.0
		for v in [0.35, 0.65, 1.0]:
			if absf(v - look.beard) < absf(beard - look.beard):
				beard = v
		var opts := func(names: Array, map: Dictionary): return JS.mapi(names, func(c, i): return [i, map.get(c, c)])
		return UI.col([
			UI.named("Skin", UI.line(skin, 8)),
			UI.line([UI.named("Hair colour", UI.colour(look.hair, set_.bind(look, "hair", ""))), UI.named("Hair", UI.select([[0, "Short"], [1, "Full"]], int(look.style), set_.bind(look, "style", "")))], 12),
			UI.named("Beard", UI.select([[0.0, "Clean shaven"], [0.35, "Stubble"], [0.65, "Short beard"], [1.0, "Full beard"]], beard, set_.bind(look, "beard", ""))),
			UI.named("Build", UI.select([[0, "Slim"], [2, "Athletic"], [1, "Strong"]], int(look.build), set_.bind(look, "build", ""))),
			UI.row("Height, cm", UI.slider(165, 205, roundf(look.h * 182.0), func(v, end): look.h = v / 182.0; _keep(end, show))),
			UI.named("Wicket celebration", UI.select(opts.call(Anims.WICKET_CELEBS, CELEB), int(look.celeb) % 10, set_.bind(look, "celeb", "wkt"))),
			UI.named("Century celebration", UI.select(opts.call(Anims.HUNDRED_CELEBS, TON), int(look.ton) % 5, set_.bind(look, "ton", "ton"))),
		], 12)
	_panel(p.name, _edited.bind(t), UI.tabs([["Player", who], ["Ratings", ratings], ["Skills", skills], ["Look", looks]]), [UI.btn("Done", _edited.bind(t), "MainButton")], { "left": true, "width": 560.0 })
	show.call()

func _edited(t: Dictionary) -> void:
	_tidy(t)
	app.save_teams()
	backdrop()
	team_page(t)

# ------------------------------------------------------------ settings and help
func settings_body() -> Control:
	var q := app.cfg
	var set_ := func(v, k: String):
		q[k] = v
		app.save_settings()
	var seg := func(s: String, k: String, opts: Array, small := ""): return UI.row(s, UI.seg(opts, q[k], set_.bind(k)), small)
	var tog := func(s: String, k: String, small := ""): return UI.row(s, UI.toggle(q[k], set_.bind(k)), small)
	var vol := func(s: String, k: String): return UI.row(s, UI.slider(0, 100, q[k], func(v, end): q[k] = v; app.apply_settings(); _keep(end, app.save_settings)))
	return UI.col([
		UI.head3("Playing"),
		seg.call("Difficulty", "diff", LEVELS, "Easier levels slow the ball and widen the timing window."),
		tog.call("Timing ring", "assist", "Shows when to play the shot and where the ball will pitch."),
		tog.call("Automatic running", "autoRun", "Your batters take safe runs. You can still call or send back."),
		seg.call("You play", "control", [["both", "Both"], ["bat", "Bat"], ["bowl", "Bowl"], ["watch", "Watch"]]),
		seg.call("Time between balls", "pace", [["quick", "Quick"], ["normal", "Normal"], ["relaxed", "Relaxed"]]),
		seg.call("Batting camera", "cam", [["std", "Close"], ["high", "High"]]),
		UI.head3("Picture"),
		seg.call("Graphics", "quality", [["auto", "Auto"], ["low", "Low"], ["medium", "Medium"], ["high", "High"]], "Auto lowers the detail if the game starts to stutter."),
		null if OS.has_feature("mobile") else UI.row("Full screen", UI.toggle(app.get_window().mode >= Window.MODE_FULLSCREEN, func(v): app.get_window().mode = Window.MODE_FULLSCREEN if v else Window.MODE_WINDOWED)),
		tog.call("Celebrations and signals", "scenes"), tog.call("Replays", "replays"),
		UI.head3("Sound"),
		tog.call("Sound", "sound"), vol.call("Bat and ball", "sfx"), vol.call("Crowd", "crowd"),
		tog.call("Spoken commentary", "voice", "Uses your device’s own voice."),
	], 14)

func settings() -> void:
	_panel("Settings", home, settings_body())

func help() -> void:
	var keys := func(L: Array):
		var rows := []
		for q in L:
			var k := UI.label(q[0], 20, UI.GREEN3, UI.num(700))
			k.custom_minimum_size.x = 120
			rows.append(UI.line([k, UI.label(q[1], 18, UI.INK, null, true)], 14))
		return UI.col(rows, 8)
	var P := func(s: String): return UI.label(s, 18, UI.INK, null, true)
	_panel("How to play", home, UI.tabs([
		["Batting", func(): return UI.col([
			P.call("Aim where you want the ball to go, then play the shot as the white ring closes on the green ring. Look at the field map and hit into the gaps."),
			keys.call([["Mouse", "Point to aim. Left click: along the ground. Right click: over the top. Middle click: block"], ["Touch", "Drag on the field map to aim, then tap Ground, Loft or Block"], ["Arrow keys", "Aim. J ground, K loft, L block"], ["E", "Step out to a spinner"], ["R and C", "Run, and send your partner back"]]),
			P.call("Leave the aim alone and your batter picks the natural shot for the ball. Shots that suit the ball come off far more often: drive the full ones, pull and cut the short ones."),
		], 16)],
		["Bowling", func(): return UI.col([
			P.call("Choose the delivery, drag the yellow marker to where it should pitch, and set the movement. Then run in and release on the green mark."),
			keys.call([["Space", "Start the run-up, then again to release"], ["1 to 6", "Choose the delivery"], ["F", "Edit the field"], ["Q and W", "Choose the throwing end when they run"]]),
			P.call("Release late and you overstep for a no-ball. New balls swing, worn pitches turn, and tired bowlers lose their edge in Tests."),
		], 16)],
		["Rules", func(): return UI.col([
			keys.call([["T20", "20 overs, four per bowler, powerplay in the first six with two fielders out, one bouncer an over, free hit after a no-ball, Super Over if tied."], ["ODI", "50 overs, ten per bowler, three powerplays allowing two, four and five fielders out, two bouncers an over."], ["Test", "Five days, two innings each, new ball after 80 overs, follow-on at 200 behind, declarations and draws. Shorter matches scale these limits down."]]),
			P.call("Reviews: two an innings in limited overs, three in Tests. Umpire’s call keeps the review."),
		], 16)],
	]))
