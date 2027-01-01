class_name MatchFlow
extends Node
## Runs a match: input to deliveries and strokes, the over, reviews, replays, celebrations, breaks and the score display.

const UC := "Umpire’s call"
const SIGN := { "bowled": "Bowled", "caught": "Caught", "stumped": "Stumped", "run out": "Run out" }

var app                              ## App
var g: MatchView
var snd: Sound
var cfg: Dictionary                  ## settings
var m: Dictionary
var cx: Ctx
var V: Dictionary
var user: Array
var tour = null
var fix = null
var fset: Dictionary
var plan: Dictionary
var hud: Hud
var play: Play = null
var ub := false                      ## user is batting
var uw := false                      ## user is bowling
var paused := false
var busy := false
var frozen := false                  ## the delivery stands still during a review
var over := false
var test := false
var aim = null
var advance := false
var balls := 0
var _waits: Array[Wait] = []
var _ball: Wait = null
var _dlg: Control = null
var _nat = null
var _ring = null
var _ring_t := 0
var _bw := { "d": 0, "L": 6.8, "x": 0.0, "amt": 1.0, "round": false, "pid": null, "h": 0 }
var _tapped := false
var _drag := false
var _first := true
var _sim = null
var _mk := {}                        ## when things happened, for replays
var _close_runout := false
var _scene: Wait = null
var _fx := Callable()
var _key_aim := false
var _wet := 0.0
var _started := false

func _init(a, match_: Dictionary, o: Dictionary) -> void:
	app = a
	m = match_
	g = a.view
	snd = a.sound
	cfg = a.cfg
	user = o.user
	tour = o.get("tour")
	fix = o.get("fix")
	fset = o.get("fset", { "pace": { "k": "auto" }, "spin": { "k": "auto" } })
	plan = o.get("plan", {})
	_first = not o.get("resumed", false)
	cx = Ctx.new(a.teams, m, randf)
	V = JS.find(Data.VENUES, func(v): return v.id == m.venue)
	test = m.fmt.id == "TEST"

# ------------------------------------------------------------ waiting on the match clock
func sleep(t: float, can_skip := true):
	var w := Wait.new()
	w.left = t
	w.skippable = can_skip
	_waits.append(w)
	return await w.result()

func skip() -> bool:
	if g.rep:
		g.stop_replay()
		return true
	if g.scenes.active() and _scene:
		g.scenes.end()
		return true
	var any := false
	for w in _waits:
		if w.skippable:
			w.left = 0.0
			any = true
	return any

func leave() -> void:
	over = true
	g.rep = null
	g.scenes.clear()
	unmount()
	queue_free()

func _run_scene(start: Callable) -> void:
	_scene = Wait.new()
	start.call(_scene.finish)
	await _scene.result()
	_scene = null

## A dialog with buttons [text, value, kind]. body may be a function that is given a way to close with a value.
func ask(title: String, body, buttons: Array, wide := false):
	var w := Wait.new()
	var foot := []
	for b in buttons:
		foot.append(UI.btn(b[0], func(): w.finish(b[1].call() if b[1] is Callable else b[1]), b[2] if b.size() > 2 else ""))
	_dlg = UI.sheet(app.root, title, body.call(w.finish) if body is Callable else body, { "foot": foot, "wide": wide })
	var d := _dlg
	if foot:
		foot[0].grab_focus.call_deferred()
	var v = await w.result()
	d.queue_free()
	_dlg = null
	return v

func modal(title: String, build: Callable, wide := false, done := Callable()) -> void:
	if _dlg:
		return
	paused = true
	var close := func():
		if _dlg:
			_dlg.queue_free()
		_dlg = null
		paused = false
		if done.is_valid():
			done.call()
	_dlg = UI.sheet(app.root, title, build.call(close), { "close": close, "wide": wide })

# ------------------------------------------------------------ screen
func mount() -> void:
	hud = Hud.new(self)
	app.root.add_child(hud)
	hud.radar.radius = V.size
	hud.radar.cx = cx
	hud.radar.test = test
	hud.radar.aimed.connect(func(a): aim = a)
	update_score()
	_show()

func unmount() -> void:
	if g.event.is_connected(_on_event):
		g.event.disconnect(_on_event)
	if hud:
		hud.queue_free()
		hud = null
	if _dlg:
		_dlg.queue_free()
		_dlg = null
	g.fx.hide_marks()
	g.clear_guide()

func _show() -> void:
	var p := play
	var live: bool = p != null and p.phase == "live" and not p.done
	var idle: bool = p == null or p.done or g.scenes.active() or g.rep != null or busy
	hud.bat_row.visible = ub and not live and not idle
	hud.step_out.visible = hud.bat_row.visible and p.spin
	hud.run_row.visible = ub and live and not idle and p.src in ["bat", "edge", "bye", "pad"]
	hud.throw_row.visible = uw and live and not idle and p.run.on and not p.wk
	hud.panel.visible = uw and not idle and p.phase == "ready"
	hud.bowl_btn.visible = uw and not idle and p.phase in ["ready", "runup"]
	hud.meter.visible = uw and not idle and p.phase == "runup"
	hud.radar.visible = p != null and not g.scenes.active() and g.rep == null
	hud.radar.can_aim = ub
	hud.radar.aim = aim
	hud.radar.live = p
	hud.radar.flip = uw and g.mode != "bat"
	hud.replay_tag.visible = g.rep != null
	hud.bar.visible = g.rep == null

func update_score() -> void:
	var I = Rules.innings(m)
	var t: Dictionary = cx.side[I.bat]
	var f: Dictionary = cx.side[I.bowl]
	var n = Rules.need(I)
	var rs = Rules.restriction(m)
	var st = I.bats.get(I.st)
	var ns = I.bats.get(I.ns)
	var w = I.bowls.get(I.bowler)
	var info: String
	if n:
		info = "Need %d from %d" % [n.r, n.b] if n.b != null else "Need %d to win" % n.r
	elif test and m.inns.size() > 1:
		var l = Rules.lead(m)
		info = "Lead by %d" % l if l > 0 else "Trail by %d" % -l if l < 0 else "Scores level"
	else:
		info = "Run rate %.2f" % Rules.rr(I.r, I.b)
	var sub: String = "Required %.2f" % Rules.rr(n.r, n.b) if n and n.b else "Day %d" % m.day if test else str(rs.name)
	var bats := []
	for q in [[st, true], [ns, false]]:
		if q[0]:
			bats.append([cx.last(q[0].pid), str(int(q[0].r)), str(int(q[0].b)), q[1]])
	if hud:
		hud.score({
			"code": t.code, "col": t.kit.ui, "total": "%d/%d" % [I.r, I.w],
			"overs": Rules.overs_str(I.b) + ("/%d" % m.fmt.overs if I.maxB and not I.so else ""), "info": info, "sub": sub,
			"free": I.fh, "bats": bats, "over": I.over.slice(-8),
			"bowler": [cx.last(w.pid), "%d/%d" % [w.w, w.r], Rules.overs_str(w.b)] if w else [f.name, "", ""],
		})
	var l := []
	for q in [st, ns]:
		if q:
			l.append([cx.last(q.pid), "%d (%d)" % [q.r, q.b]])
	l.append([info, ""])
	g.stadium.board({ "t": "%s v %s" % [cx.side[0].code, cx.side[1].code], "s": "%s %d/%d" % [t.code, I.r, I.w], "l": l })

func say(t: String, voice := 0) -> void:
	if hud:
		hud.say(t)
	if voice:
		snd.say(t, voice == 2)

func _timing(e: float, fit: float) -> void:
	var a := absf(e)
	var t := "Perfect" if a < 0.45 else "Good" if a < 1.0 else ("Far too early" if a > 2.0 else "Early") if e < 0.0 else ("Far too late" if a > 2.0 else "Late")
	hud.timing(t, 0 if a < 0.45 else 1 if a < 1.0 else 2, e, "Wrong shot for that ball" if a < 1.2 and fit < 0.45 else "")
	if a < 0.45:
		snd.play("good")

# ------------------------------------------------------------ input
func _unhandled_input(e: InputEvent) -> void:
	if not _started or _dlg or paused or over:
		return
	if e is InputEventMouseMotion:
		if ub and e.device != InputEvent.DEVICE_ID_EMULATION:
			_aim_at(e.position)
		if _drag:
			_place(e.position)
	elif e is InputEventMouseButton:
		if not e.pressed:
			_drag = false
			return
		if e.button_index > MOUSE_BUTTON_MIDDLE:
			return
		if skip():
			return
		if uw and play and play.phase == "ready":
			_drag = true
			_place(e.position)
		elif uw and play and play.phase == "runup":
			_release()
		elif ub and e.device != InputEvent.DEVICE_ID_EMULATION:
			_aim_at(e.position)
			shot({ MOUSE_BUTTON_LEFT: "ground", MOUSE_BUTTON_RIGHT: "loft", MOUSE_BUTTON_MIDDLE: "block" }[e.button_index])
	elif e is InputEventKey:
		_key(e)

func _key(e: InputEventKey) -> void:
	if not e.pressed or e.echo:
		return
	var k := e.physical_keycode
	if k == KEY_ESCAPE or k == KEY_P:
		pause()
		get_viewport().set_input_as_handled()
		return
	if k in [KEY_SPACE, KEY_ENTER] and skip():
		return
	if ub:
		var live: bool = play != null and play.phase == "live"
		if k == KEY_R or live and k == KEY_SPACE:
			run()
		elif k == KEY_C:
			back()
		elif k == KEY_J or k == KEY_SPACE:
			shot("ground")
		elif k == KEY_K:
			shot("loft")
		elif k == KEY_L:
			shot("block")
		elif k == KEY_E:
			toggle_advance()
	elif uw:
		if k in [KEY_SPACE, KEY_ENTER]:
			bowl_press()
		elif k >= KEY_1 and k <= KEY_6:
			pick_ball(k - KEY_1)
		elif k == KEY_F:
			field_editor()
		elif k == KEY_Q:
			want("b")
		elif k == KEY_W and play and play.phase == "live":
			want("k")

static func _axis() -> Vector2:
	var d := func(a, b): return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0
	return Vector2(d.call(KEY_RIGHT, KEY_D) - d.call(KEY_LEFT, KEY_A), d.call(KEY_UP, KEY_W) - d.call(KEY_DOWN, KEY_S))

func _aim_at(at: Vector2) -> void:
	if not play or play.phase == "live":
		return
	var d := at - g.cam.unproject_position(Vector3(play.S.x, 0.9, play.S.z))
	if d.length() > 20.0:
		aim = rad_to_deg(atan2(d.x, -d.y))

func toggle_advance() -> void:
	if ub and play and play.spin:
		advance = not advance
		hud.step_out.held = advance
		hud.step_out.queue_redraw()
		snd.ui()

## The shot this batter would naturally play to the ball.
func _natural(mode: String) -> float:
	var best := -1.0
	var out := 0.0
	for a in [10, 45, 85, -15, -45, -85]:
		var q = play.arrival(mode, a, 0)
		if q and q.c.f.q > best + 0.02:
			best = q.c.f.q
			out = a
	return out

func shot(mode: String) -> void:
	if skip() or not ub or not play or play.phase != "flight" or play.sw or paused:
		return
	var phi: float = _natural(mode) if aim == null else aim * play.h
	var s = play.swing({ "mode": mode, "aim": phi, "adv": Anims.ADVANCE if advance and play.spin else 0 })
	if not s and mode != "block":
		s = play.swing({ "mode": "block", "aim": 0 })
	if s:
		_timing(s.e, s.fit)

func run() -> void:
	if play and play.phase == "live" and not paused and play.call_run():
		snd.ui()

func back() -> void:
	if play and not paused and play.send_back():
		say("No! Sent back")

func want(e: String) -> void:
	if play:
		play.want = e
		snd.ui()

# ------------------------------------------------------------ frame
func frame(dt: float) -> void:
	if not _started:
		g.step(dt)
		return
	if paused or over:
		return
	for w in _waits.duplicate():
		w.left -= dt
		if w.left <= 0.0:
			_waits.erase(w)
			w.finish()
	if over:
		return
	if play and not g.rep and not g.scenes.active() and not frozen:
		if uw and play.phase == "runup" and not _tapped and play.time_to_release() < 0.03:
			_tapped = true
			_accuracy(null)
		var n := 2 if dt > 0.025 else 1
		for i in n:
			play.update(dt / n)
	g.step(dt)
	if over or hud == null:
		return
	_guides(dt)
	_show()
	hud.radar.queue_redraw()
	if _fx.is_valid():
		_fx.call(dt)

func _guides(dt: float) -> void:
	var p := play
	var fx := g.fx
	fx.hide_marks()
	if p == null or p.done or g.rep or g.scenes.active() or busy:
		return
	var a := _axis()
	if ub:
		if a != Vector2.ZERO:
			aim = rad_to_deg(atan2(a.x, a.y))
			_key_aim = true
		elif _key_aim:
			_key_aim = false
		if p.phase != "live" and aim != null:
			fx.arrow.visible = true
			fx.arrow.position = Vector3(p.S.x, 0.016, p.S.z)
			fx.arrow.rotation.y = -deg_to_rad(aim)
		if p.phase == "flight" and not p.sw and not p.passed and cfg.assist:
			_timing_ring(p)
			if not p.bounced and p.path.bz != null:
				for n in [fx.mark, fx.mark_c]:
					n.visible = true
					n.scale = Vector3.ONE * 1.15
					n.position = Vector3(p.path.bx, 0.014, p.path.bz)
		if p.phase == "live" and cfg.diff != "Legend":
			var v: float = p.safety() if p.can_run() and not p.run.next else -9.0
			hud.run_btn.light = Color("4fe07d") if v > 0.45 else UI.SUN if v > 0.02 else Color("ff6b5c")
			hud.run_btn.queue_redraw()
	if uw and p.phase in ["ready", "runup"]:
		if p.phase == "ready" and a != Vector2.ZERO:
			_bw.x += a.x * dt * 0.83 * -1.0
			_bw.L -= a.y * dt * 4.5
			_clamp_mark()
		for n in [fx.mark, fx.mark_c]:
			n.visible = true
			n.scale = Vector3.ONE * 2.1
			n.position = Vector3(_bw.x, 0.014, Flight.STZ - _bw.L)
		if p.phase == "runup":
			hud.meter_at = clampf(1.0 - (p.time_to_release() - 0.17) / 1.25, 0.0, 1.14) / 1.14

## The white ring closes on the green one as the right moment to swing arrives.
func _timing_ring(p: Play) -> void:
	_ring_t += 1
	if _ring_t % 3 == 1 or _ring == null:
		if aim == null and _nat == null:
			_nat = _natural("ground")
		_ring = p.arrival("ground", _nat if aim == null else aim * p.h, Anims.ADVANCE if advance and p.spin else 0)
	if not _ring:
		return
	var left: float = _ring.t - Play.TC - p.ft / float(p.fk)
	var w: float = p.window()
	if left < -w * 1.5:
		return
	var q = _ring.c.f.p
	var fx := g.fx
	fx.timing.visible = true
	fx.sweet.visible = true
	fx.timing.scale = Vector3.ONE * (0.185 + maxf(0.0, left) * 1.7)
	fx.timing.position = Vector3(q.x, 0.02, q.z)
	fx.sweet.position = Vector3(q.x, 0.021, q.z)
	Fx.tint(fx.timing, Color("7dff9a") if absf(left) < w else Color.WHITE, 0.85)

# ------------------------------------------------------------ bowling controls
func _place(at: Vector2) -> void:
	var q = g.ground_at(at)
	if q == null:
		return
	_bw.x = q.x
	_bw.L = Flight.STZ - q.z
	_clamp_mark()

func _clamp_mark() -> void:
	_bw.x = clampf(_bw.x, -1.25, 1.25)
	_bw.L = clampf(_bw.L, 0.35, 12.4)
	var l: float = _bw.x * play.h
	var where := "wide outside off" if l > 0.75 else "outside off" if l > 0.2 else "at the stumps" if l > -0.12 else "leg stump line" if l > -0.4 else "down the leg side"
	hud.length_label.text = "%s, %s" % [Tactics.length_name(Flight.STZ - _bw.L, not play.spin), where]
	play.spec.L = _bw.L
	play.spec.x = _bw.x

func pick_ball(i: int) -> void:
	if not play or not uw or play.phase != "ready":
		return
	var L = Tactics.deliveries(play.W)
	if i < L.size():
		_bw.d = i
		play.spec.d = L[i]
		_panel()

func switch_side() -> void:
	_bw.round = not _bw.round
	_setup()

func _field_key() -> String:
	return "spin" if Data.is_spin(cx.P[Rules.innings(m).bowler].bowl) else "pace"

func _panel() -> void:
	var p := play
	var L = Tactics.deliveries(p.W)
	if _bw.d >= L.size():
		_bw.d = 0
	var key := _field_key()
	var f: Dictionary = fset[key]
	var F: Dictionary = Tactics.FIELDS[key]
	var opts := [["auto", "Captain’s choice"]]
	for k in F:
		var bad: bool = not Tactics.field_legal(Tactics.field_for(Array(F[k][1].split(" ")), p.h, V.size), p.h, m).is_empty()
		opts.append([k, F[k][0] + (" (not allowed now)" if bad else ""), bad])
	var mine: Dictionary = Store.fetch("fields", {})
	for k in mine:
		opts.append(["c:" + k, k])
	if f.k == "cur":
		opts.append(["cur", "Custom"])
	opts.append(["edit", "Edit field…"])
	hud.bowling(p, _bw, L, opts, f.k)
	_clamp_mark()

func pick_field(v: String) -> void:
	if v == "edit":
		_panel.call_deferred()
		field_editor()
		return
	fset[_field_key()] = { "k": v, "list": Store.fetch("fields", {})[v.substr(2)] } if v.begins_with("c:") else { "k": v }
	_setup.call_deferred()

## Positions for this ball. The user's own field is used when it is legal.
func _field_now(mine: bool) -> Array:
	var I = Rules.innings(m)
	var h = Tactics.hs(cx.P[I.st])
	if mine:
		var key := _field_key()
		var f: Dictionary = fset[key]
		var list = f.get("list")
		if not list and f.k != "auto" and Tactics.FIELDS[key].has(f.k):
			list = Array(Tactics.FIELDS[key][f.k][1].split(" "))
		if list:
			var pts = Tactics.field_for(list, h, V.size)
			var bad = Tactics.field_legal(pts, h, m)
			if bad.is_empty():
				return pts
			say(bad[0] + ". Your captain has moved the field.")
	return Tactics.field_for(Tactics.auto_field(cx).L, h, V.size)

func bowl_press() -> void:
	if not play or not uw or paused:
		return
	if play.phase == "ready" and not busy:
		_tapped = false
		play.start()
	elif play.phase == "runup":
		_release()

func _release() -> void:
	var left: float = play.time_to_release()
	if _tapped or left > 1.1:
		return
	_tapped = true
	_accuracy((left - 0.17) / 0.17)

## How well the release was timed decides how close the ball lands to the marker. e is null if there was no tap.
func _accuracy(e) -> void:
	var p := play
	var a: float = 9.0 if e == null else absf(e)
	var er: float = (1.55 - p.W.acc / 100.0 * 1.15) * (0.85 if "Miser" in p.W.skills else 1.0)
	var k: float = (0.22 if a < 0.25 else 0.62 if a < 0.7 else 1.15 if a < 1.6 else 1.0 if e == null else 1.9) / p.dif.acc
	var s: Dictionary = p.spec
	s.L = maxf(0.2, _bw.L + randfn(0.0, 1.0) * er * k * 1.05)
	s.x = _bw.x + randfn(0.0, 1.0) * (0.05 + er * 0.13) * k
	s.effort = 1.015 if a < 0.25 else 1.0 if a < 0.7 else 0.975
	if e != null and e < -0.80 and randf() < 0.8:
		s.nb = true
	hud.timing("Perfect release" if a < 0.25 else "Good release" if a < 0.7 else "No effort" if e == null else "Overstepped" if s.get("nb") else "Released early" if e > 0.0 else "Released late", 0 if a < 0.25 else 1 if a < 0.7 else 2)
	if a < 0.25:
		snd.play("good")

# ------------------------------------------------------------ one delivery
func _setup() -> void:
	var I = Rules.innings(m)
	var ctl: String = cfg.control
	ub = user[I.bat] and not ctl in ["bowl", "watch"]
	uw = user[I.bowl] and not ctl in ["bat", "watch"]
	var W: Dictionary = cx.P[I.bowler]
	var h = Tactics.hs(cx.P[I.st])
	var spec = null
	if uw:
		var b := _bw
		var L = Tactics.deliveries(W)
		if b.pid != I.bowler:
			b.merge({ "pid": I.bowler, "d": 0, "round": false, "amt": 1.0, "L": 4.4 if Data.is_spin(W.bowl) else 6.8, "x": 0.16 * h, "h": h }, true)
		if b.h and b.h != h:
			b.x = -b.x
		b.h = h
		spec = { "d": L[b.d] if b.d < L.size() else L[0], "L": b.L, "x": b.x, "lx": 0, "round": b.round, "nb": false, "effort": 1, "amt": b.amt }
	play = Play.new(cx, { "field": _field_now(uw), "R": V.size, "userBat": ub, "userBowl": uw, "diff": cfg.diff, "autoRun": cfg.autoRun or not ub, "wet": _wet, "spec": spec })
	g.bind(play, cx)
	_nat = null
	_ring = null
	advance = false
	hud.step_out.held = false
	_mk = {}
	_tapped = false
	g.cut("bowl" if uw else "bat", { "high": cfg.cam == "high" })
	var n = Rules.need(I)
	g.excite((0.34 if n and n.b and n.b < 18 else 0.10 if test else 0.16) + (0.05 if Rules.restriction(m).name == "Powerplay" else 0.0), 1.5)
	if uw:
		_panel()

func _deliver():
	_setup()
	_ball = Wait.new()
	busy = false
	_coach()
	var gap: float = { "quick": 0.55, "normal": 1.15, "relaxed": 2.2 }[cfg.pace] + (1.4 if _first else 0.0)
	_first = false
	if not uw:
		var p := play
		_after_gap(gap, p)
	var res = await _ball.result()
	if not res:
		return null
	balls += 1
	if play.review and not play.nb and not play.I.fh:
		return await _review()
	return play.res

func _after_gap(t: float, p: Play) -> void:
	await sleep(t, false)
	if play == p and p.phase == "ready" and not _sim:
		p.start()

func _coach() -> void:
	var n: Dictionary = Store.fetch("coach", { "b": 0, "w": 0 })
	var touch := DisplayServer.is_touchscreen_available()
	var t := ""
	if ub and n.b < 5:
		t = "Drag on the field map to aim. Tap Ground, Loft or Block when the white ring closes on the green one." if touch else "Point the mouse where you want to hit. Left click plays along the ground, right click lofts. Click when the white ring closes on the green one."
		n.b += 1
	elif uw and n.w < 5:
		t = "Drag the yellow marker to choose where the ball pitches. Tap Bowl, then tap again when the bar reaches green." if touch else "Drag the yellow marker or use the arrow keys. Press Space to run in, then Space again when the bar reaches green."
		n.w += 1
	if t:
		Store.put("coach", n)
	hud.show_coach(t)

func _on_event(e: Dictionary) -> void:
	var p := play
	if p == null or over:
		return
	if not _mk.has(e.t):
		_mk[e.t] = g.now()
	match e.t:
		"release":
			p.lenName = e.len
			hud.show_speed(e.kph)
			hud.hide_coach()
		"bounce": snd.play("bounce")
		"swing": snd.play("swish")
		"contact":
			if e.kind == "edge":
				snd.edge()
			else:
				snd.hit(JS.nz(e.get("q"), 0.5), true if e.get("def") else false)
		"hit":
			if e.src in ["bat", "edge"] and not (p.sw and p.sw.out.get("def")):
				g.to("follow", { "from": "bowl" if uw else "bat" })
				g.excite(0.62 if e.apex > 7 else 0.3, 2.5)
				if e.apex > 9 and e.end != "six":
					snd.gasp()
		"take", "stop", "caught": snd.play("glove")
		"beaten":
			if e.close:
				g.excite(0.4, 1.0)
				snd.gasp()
		"pad": snd.play("pad")
		"four":
			hud.flash("Four", "four", _stroke_name(p) if p.src == "bat" else "")
			snd.four()
			g.excite(0.8, 3.5)
			g.stadium.flash("FOUR", Color("0f5b46"), UI.SUN)
		"six":
			hud.flash("Six", "six", _stroke_name(p))
			snd.six()
			g.excite(1.0, 5.0)
			g.stadium.flash("SIX", Color("a3202c"), Color("fff4dd"))
			g.scenes.firework()
			g.scenes.firework()
		"bowled", "bails": snd.stumps()
		"drop":
			p.dropped = true
			hud.flash("Dropped", "warn")
			snd.gasp()
			g.excite(0.5, 2.0)
		"misfield":
			say("Misfield!")
			g.excite(0.4, 1.5)
		"appeal":
			snd.play("appeal")
			g.excite(0.75, 2.0)
			say("How’s that?")
		"noball": hud.flash("No-ball", "warn", "Free hit next" if m.fmt.freeHit else e.why)
		"notout": say(e.why + ". Not out")
		"wicket":
			if not p.review:
				hud.flash("Out", "out", SIGN.get(e.how, ""))
				snd.wicket(user[p.I.bowl])
				g.excite(1.0, 6.0)
				g.stadium.flash("WICKET", Color("1b1c1f"), Color.WHITE)
		"runout": _close_runout = e.close
		"call":
			if ub:
				say("Yes! Coming back for another")
		"run":
			if ub and e.n == 1:
				say("Yes!")
		"direct": say("Direct hit!")
		"firework": snd.play("bang", 0.8, randf_range(0.85, 1.15), "Crowd")
		"dead":
			if _ball:
				_ball.finish.call_deferred(p.res)

static func _stroke_name(p: Play) -> String:
	return str(Tactics.STROKE_NAME.get(p.sw.k, "")) if p.sw else ""

func _umpire() -> Actor:
	for q in g.linked:
		if is_same(q.agent, play.U):
			return q
	return g.umpires[0]

## Close on the umpire, with nobody standing in the way.
func _see_umpire() -> void:
	var u := _umpire()
	g.show_actors()
	g.hide_actors(func(a): return a != u and Vector2(a.x - u.x, a.z - u.z).length() < 6.0)
	g.cut("close", { "a": u, "ang": 0.1, "r": 3.4, "y": 1.6, "f": 32.0, "dn": 0.25 })

func _signal(act: String, t := 1.05) -> void:
	if not cfg.scenes:
		return
	_see_umpire()
	play.U.act = act
	play.U.n += 1
	await sleep(t)
	g.show_actors()

# ------------------------------------------------------------ decision reviews
func _review():
	var p := play
	var v: Dictionary = p.review
	var given: bool = p.wk != null
	var lbw: bool = v.kind == "lbw"
	busy = true
	_see_umpire()
	await sleep(0.45)
	if given:
		p.U.act = "uOut"
		p.U.n += 1
		say("Given out leg before" if lbw else "Given out caught behind", 2)
		g.excite(1.0, 3.0)
		snd.wicket(user[p.I.bowl])
	else:
		say("Not out, says the umpire", 1)
	await sleep(1.25)
	var side: int = p.I.bat if given else p.I.bowl
	var left: int = m.reviews[side]
	var go := false
	if left > 0 and (v.near or given):
		if user[side] and cfg.control != "watch":
			go = await _ask_review(given, lbw, left)
		else:
			go = randf() < (0.72 if v.out != given else 0.16 if lbw else 0.10)
	if not go:
		g.show_actors()
		busy = false
		return p.res
	say("%s review" % cx.side[side].name, 2)
	await _third_umpire(p, v, given, lbw, side)
	busy = false
	return p.res

func _ask_review(given: bool, lbw: bool, left: int) -> bool:
	var count := UI.label("12", 44, UI.RED, UI.num(800))
	var body := UI.line([UI.lead("%s: %s. %d review%s left." % ["Leg before" if lbw else "Caught behind", "given out" if given else "given not out", left, "s" if left > 1 else ""]), count], 16)
	var t := [12.0]
	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	body.add_child(tick)
	var answer := Wait.new()
	tick.timeout.connect(func():
		t[0] -= 1.0
		count.text = str(int(t[0]))
		if t[0] <= 0.0:
			answer.finish(false)
	)
	_dlg = UI.sheet(app.root, "Review the decision?" if given else "Ask for a review?", body, { "foot": [UI.btn("Review", answer.finish.bind(true), "MainButton"), UI.btn("Accept it" if given else "Play on", answer.finish.bind(false))] })
	var d := _dlg
	var v = await answer.result()
	d.queue_free()
	_dlg = null
	return v

func _third_umpire(p: Play, v: Dictionary, given: bool, lbw: bool, side: int) -> void:
	var list := UI.col([UI.label("Decision review", 27, Color.WHITE, UI.title_font())], 7)
	list.custom_minimum_size.x = 316
	var box := UI.panel(list, UI.box(Color(UI.GREEN, 0.95), 6, 16, 12))
	hud.add_child(box)
	box.position = Vector2(16, 128)
	var tint := { "r": Color("ff6b63"), "g": Color("6fe39a"), "a": UI.SUN }
	var add := func(a: String, b: String, c: String, big := false):
		list.add_child(UI.line([UI.label(a, 19, Color("d7e4dc")), UI.space(), UI.label(b, 34 if big else 22, tint[c], UI.num(800))]))
	p.U.act = "uReview"
	p.U.n += 1
	await sleep(1.0)
	# ultra-edge: slow replay with a sound trace
	var tr: float = _mk.get("release", g.now() - 3.0)
	var wave := Control.new()
	wave.custom_minimum_size = Vector2(316, 76)
	list.add_child(UI.label("Checking for bat", 17, Color("d7e4dc")))
	list.add_child(wave)
	var k := [0.0]
	wave.draw.connect(func(): _draw_wave(wave, k[0], true if v.get("edged") else false, lbw))
	_fx = func(dt):
		k[0] += dt / 3.6
		wave.queue_redraw()
	g.show_actors()
	var at: float = tr + JS.nz(v.at.get("t"), 0.5) / float(p.fk)
	await _replay_at(at - 0.32, at + 0.22, 0.14, { "p": Vector3(p.h * -2.6, 1.1, 6.9), "l": Vector3(v.at.x, 0.75, 8.6), "f": 26.0 })
	_fx = Callable()
	add.call("Bat", "Edge" if v.get("edged") else "No edge", "r" if v.get("edged") else "g")
	if lbw:
		g.track(p)
		g.hide_actors(func(_a): return true)
		g.no_ball = true
		frozen = true
		g.wk.reset()
		g.cut("fixed", { "p": Vector3(0, 2.5, -13.5), "l": Vector3(0, 0.5, 9), "f": 17.0, "k": 2.0 })
		var u := [0.0]
		var ended := Wait.new()
		_fx = func(dt):
			var was: float = u[0]
			u[0] += dt * 0.75
			g.track_at(u[0])
			if was < 0.75 and u[0] >= 0.75:
				g._co = { "p": Vector3(v.at.x * 2 + 1.1, 1.5, 2.2), "l": Vector3(0, 0.5, 9.6), "f": 30.0, "k": 1.8 }
			if u[0] > 2.4:
				ended.finish()
		await ended.result()
		_fx = Callable()
		var c := func(t: String): return "r" if t.contains("In line") or t.contains("Hitting") else "a" if t == UC else "g"
		add.call("Pitching", v.pitch, "g" if v.pitch.contains("leg") else "a" if v.pitch == "Outside off" else "r")
		await sleep(0.8)
		add.call("Impact", v.impact, c.call(v.impact))
		await sleep(0.8)
		add.call("Wickets", v.wickets, c.call(v.wickets))
		await sleep(1.1)
	var out: bool = true if v.out else false
	var same := out == given
	var uc: bool = lbw and same and (v.wickets == UC or v.impact == UC)
	if same and not uc:
		m.reviews[side] -= 1
	add.call("Decision", "Out" if out else "Not out", "r" if out else "g", true)
	g.clear_guide()
	g.show_actors()
	frozen = false
	g.no_ball = false
	_see_umpire()
	p.U.act = "uOut" if out else "umpStand"
	p.U.n += 1
	say("The decision is out" if out else "Umpire’s call. Not out, and the review is kept" if uc else "The decision is not out", 2)
	if out:
		g.excite(1.0, 4.0)
		snd.wicket(user[p.I.bowl])
	await sleep(1.9)
	p.done = false
	g.show_actors()
	p.settle_review(out)
	box.queue_free()

func _draw_wave(c: Control, k: float, edged: bool, pad_hit: bool) -> void:
	c.draw_rect(Rect2(0, 0, 316, 76), Color("0a1a14"))
	var pts := PackedVector2Array()
	for i in int(minf(1.0, k) * 316):
		var d := (i - 188) / 9.0
		var a := 30.0 * exp(-d * d) if edged else 0.0
		var q := 14.0 * exp(-pow((i - 216) / 14.0, 2)) if pad_hit else 0.0
		pts.append(Vector2(i, 38 + sin(i * 2.7) * (1.2 + a) * (0.6 + 0.4 * sin(i * 7.1)) + sin(i * 0.9) * q))
	if pts.size() > 1:
		c.draw_polyline(pts, Color("7dffb0"), 1.6, true)

# ------------------------------------------------------------ what follows a delivery
func _after(res: Dictionary) -> void:
	var p := play
	var I = Rules.innings(m)
	busy = true
	var text: String = Talk.ball_line(p, res, cx)
	var st = p.S.pid
	var E: Array = Rules.apply_ball(m, JS.merged([res, { "text": "%s to %s: %s" % [cx.short(p.O.pid), cx.short(st), text] }]))
	update_score()
	save()
	var has := func(t): return JS.find(E, func(e): return e.t == t)
	say(text, 2 if res.get("wkt") or res.get("six") or res.get("four") else 1)
	if res.get("wkt"):
		await _wicket(res, E)
	elif res.get("six"):
		await sleep(0.25)
		hud.flash("Six", "six", "%d metres" % JS.nz(res.m.get("six"), 80))
		await _signal("uSix", 1.3)
		if cfg.replays and randf() < 0.55:
			await _replay("six")
	elif res.get("four"):
		await _signal("uFour", 1.1)
		if cfg.replays and randf() < 0.22:
			await _replay("six")
	elif res.kind == "wide":
		hud.flash("Wide", "warn")
		await _signal("uWide", 0.9)
	elif res.kind == "nb":
		await _signal("uFreeHit" if m.fmt.freeHit else "uNoBall", 1.1)
	elif res.get("byes"):
		await _signal("uBye", 0.8)
	elif res.get("lb"):
		await _signal("uLegBye", 0.8)
	else:
		await sleep({ "quick": 0.1, "normal": 0.45, "relaxed": 1.0 }[cfg.pace])
	var a = has.call("bat")
	if a:
		await _milestone(a, p.N.pid if a.pid == st else st)
	var hk = JS.alt(has.call("hattrick"), JS.alt(has.call("ten"), has.call("five")))
	if hk and cfg.scenes:
		var B := g.actor(hk.pid)
		hud.flash({ "hattrick": "Hat-trick", "ten": "Ten wickets", "five": "Five wickets" }[hk.t], "mile", cx.name_(hk.pid))
		say(Talk.say[{ "hattrick": "hat", "ten": "ten", "five": "five" }[hk.t]].call(cx.last(hk.pid)), 2)
		snd.big()
		g.excite(1.0, 7.0)
		if B:
			await _run_scene(func(d): g.scenes.bowler(B, hk.t == "hattrick", d))
	var sd = has.call("stand")
	if sd and not res.get("wkt"):
		say("%d partnership from %d balls" % [sd.n, sd.b])
	update_score()
	if has.call("over") and m.status != "done":
		var o: Dictionary = I.overs[-1]
		say("End of over %d: %d run%s%s. %s %d/%d" % [I.overs.size(), o.r, "" if o.r == 1 else "s", ", %d wicket%s" % [o.w, "s" if o.w > 1 else ""] if o.w else "", cx.side[I.bat].code, I.r, I.w], 1)
		await sleep(0.8)
	var brk = "Lunch" if has.call("lunch") else "Tea" if has.call("tea") else "Stumps, day %d" % has.call("stumps").day if has.call("stumps") else null
	if brk and m.status != "done":
		await _interval(brk)
	var nb = has.call("newbat")
	if nb and user[I.bat] and not I.end and not _sim and cfg.control != "watch":
		await _next_batter(nb.pid)
	busy = false

func _milestone(a: Dictionary, other) -> void:
	var ton: bool = int(a.n) % 100 == 0
	var line: String = Talk.say["hundred" if ton else "fifty"].call(cx.last(a.pid), a.n, a.balls)
	say(line, 2)
	if not cfg.scenes:
		return
	hud.flash({ 50: "Fifty", 100: "Century", 200: "Double century", 300: "Triple century", 400: "Quadruple century" }.get(int(a.n), str(int(a.n))), "mile", "%s, %d balls" % [cx.name_(a.pid), a.balls])
	g.excite(1.0, 7.0)
	if ton:
		snd.big()
	else:
		snd.four()
	g.stadium.flash("CENTURY" if ton else "FIFTY", Color("a3202c"), Color.WHITE)
	g.stadium.board({ "t": cx.name_(a.pid), "big": str(int(a.n)), "l": [] })
	var A := g.actor(a.pid)
	if A:
		await _run_scene(func(d): g.scenes.milestone(A, g.actor(other), int(a.n), d))

func _wicket(res: Dictionary, E: Array) -> void:
	var p := play
	var I = p.I
	var w: Dictionary = res.wkt
	var who = w.get("who") if w.get("who") else p.S.pid
	var b: Dictionary = I.bats[who]
	var A := g.actor(who)
	if _close_runout and w.how == "run out" and cfg.scenes:
		say("Going upstairs for this one")
		var z := 1.0 if w.get("end") == "st" else -1.0
		var t: float = _mk.get("bails", g.now())
		await _replay_at(t - 1.0, t + 0.35, 0.25, { "p": Vector3(7.5, 1.3, z * 8.9), "l": Vector3(0, 0.55, z * 9.1), "f": 24.0 })
		hud.flash("Out", "out", "Run out")
		await sleep(0.7)
	_close_runout = false
	hud.dismissal({
		"col": cx.side[I.bat].kit.ui, "name": cx.name_(who), "how": Rules.how_out(b, cx.short), "runs": str(int(b.r)), "balls": "(%d)" % b.b,
		"note": ("Golden duck" if b.b <= 1 else "Duck") if b.r == 0 else "%d fours, %d sixes, strike rate %d" % [b.f, b.s, roundi(b.r * 100.0 / maxi(1, b.b))],
	})
	if cfg.scenes:
		var by = w.get("by")
		var hero = p.O.pid
		if w.how == "run out" and by or w.how == "caught" and by and by != p.K.pid and randf() < 0.35:
			hero = by
		var S0 := g.actor(hero)
		if S0 == null:
			S0 = g.actor(p.O.pid)
		var last := E.any(func(e): return e.t in ["match", "innings"])
		await _run_scene(func(d): g.scenes.wicket(S0, A, last, d))
	else:
		await sleep(1.4)
	if cfg.replays and w.how != "run out":
		await _replay(w.how)
	hud.end_dismissal()

func _replay_at(a: float, b: float, rate: float, shot_: Dictionary) -> void:
	var w := Wait.new()
	g.replay(a, b, rate, shot_, w.finish)
	await w.result()

func _replay(kind: String) -> void:
	var p := play
	if not _mk.has("release"):
		return
	var c: float = _mk.get("contact", _mk.get("bowled", _mk.get("bounce", _mk.release + 0.5)))
	match kind:
		"six":
			await _replay_at(c - 0.5, c + 0.85, 0.34, { "p": Vector3(p.h * 4.2, 1.15, 4.6), "l": Vector3(0, 1.0, 8.6), "f": 34.0 })
		"bowled":
			var t: float = _mk.get("bowled", c)
			await _replay_at(t - 0.42, t + 0.75, 0.22, { "p": Vector3(p.h * -1.5, 0.75, 13.6), "l": Vector3(0, 0.55, 9.2), "f": 36.0 })
		"caught":
			if _mk.has("caught") and p.holder:
				var at := Vector3(p.holder.x, 0, p.holder.z)
				var d := Vector3(at.x, 0, at.z - 9.0).normalized()
				await _replay_at(maxf(_mk.get("contact", 0.0), _mk.caught - 1.1), _mk.caught + 0.7, 0.4, { "p": at - d * 7.0 + Vector3(0, 1.8, 0), "l": at + Vector3(0, 1.2, 0), "f": 34.0 })
		"lbw", "stumped":
			var t: float = _mk.get("pad", _mk.get("bails", c))
			await _replay_at(t - 0.5, t + 0.4, 0.25, { "p": Vector3(p.h * 6, 1.1, 7.8), "l": Vector3(0, 0.7, 8.9), "f": 24.0 })

# ------------------------------------------------------------ decisions between balls
func _player_row(q: Dictionary, mid: String, right: String, fn: Callable, on := false) -> Button:
	var l := UI.label(mid, 16, UI.MUT, null, true)
	return UI.press(UI.line([UI.label(q.name, 21, UI.INK, UI.num(700)), l, UI.label(right, 19, UI.INK, UI.num(700))], 12), fn, "RowButton", on)

func _next_batter(pid) -> void:
	var I = Rules.innings(m)
	var rest: Array = I.lineup.slice(I.next)
	if rest.is_empty():
		return
	var pick = await ask("Next batter", func(end):
		var rows := []
		for q in [pid] + rest:
			var p: Dictionary = cx.P[q]
			rows.append(_player_row(p, Cards.style_name(p), "Bat %d  Pow %d" % [p.bat, p.pow], end.bind(q), q == pid))
		return UI.col(rows, 6)
	, [["Send in " + cx.last(pid), pid, "MainButton"]])
	if pick != pid:
		var i: int = I.lineup.find(pid)
		var j: int = I.lineup.find(pick)
		I.lineup[i] = pick
		I.lineup[j] = pid
		var o: Dictionary = I.bats[pid]
		I.bats.erase(pid)
		o.pid = pick
		I.bats[pick] = o
		I.order[I.order.find(pid)] = pick
		if I.st == pid:
			I.st = pick
		elif I.ns == pid:
			I.ns = pick
	update_score()
	save()

func _new_over() -> void:
	var I = Rules.innings(m)
	if not user[I.bat] and Sim.should_declare(cx):
		Rules.declare(m)
		say("%s declare at %d/%d" % [cx.side[I.bat].name, I.r, I.w], 2)
		save()
		return
	var sug
	if I.so:
		var xi: Array = m.xi[I.bowl].duplicate()
		xi.sort_custom(func(x, y): return cx.P[x].bw > cx.P[y].bw)
		sug = xi[0]
	else:
		sug = Sim.pick_bowler(cx)
	if not user[I.bowl] or cfg.control == "watch" or plan.get("autoBowl"):
		if Rules.new_ball_due(m):
			Rules.take_new_ball(m)
			say("The new ball is taken")
		Rules.set_bowler(m, sug)
		return
	var nb := [Rules.new_ball_due(m)]
	var L: Array = Rules.legal_bowlers(m).map(func(q): return cx.P[q]).filter(func(q): return q.bowl != "-")
	L.sort_custom(func(a, b): return a.id == sug if (a.id == sug) != (b.id == sug) else a.bw > b.bw)
	var pid = await ask("Super Over: pick your bowler" if I.so else "Over %d: who bowls?" % Rules.cur_over(I), func(end):
		var rows := []
		if nb[0]:
			rows.append(UI.row("Take the new ball", UI.toggle(true, func(v): nb[0] = v)))
		for q in L:
			var w = I.bowls.get(q.id)
			var skills: Array = q.skills.filter(func(k): return Data.SKILLS[k][0] == "bowl")
			var figures: String = "%s-%d-%d-%d" % [Rules.overs_str(w.b), w.m, w.r, w.w] if w else "Rating %d" % q.bw
			if m.fmt.get("per") and not I.so:
				figures += "   %d left" % (m.fmt.per - ceili((w.b if w else 0) / 6.0))
			rows.append(_player_row(q, Data.BOWL[q.bowl][0] + (" · " + ", ".join(skills) if skills else ""), figures, end.bind(q.id), q.id == sug))
		return UI.col(rows, 6)
	, [["Bowl " + cx.last(sug), sug, "MainButton"], ["Always let the captain choose", func(): plan.autoBowl = true; return sug]], true)
	if nb[0] and Rules.new_ball_due(m):
		Rules.take_new_ball(m)
	Rules.set_bowler(m, pid)

func _interval(t: String) -> void:
	var I = Rules.innings(m)
	await ask(t, UI.col([UI.lead("%s %d/%d from %s overs" % [cx.side[I.bat].name, I.r, I.w, Rules.overs_str(I.b)]), UI.note(_state_text() if m.inns.size() > 1 else "Run rate %.2f" % Rules.rr(I.r, I.b))]), [["Play on", 1, "MainButton"]])

func _state_text() -> String:
	var I = Rules.innings(m)
	var n = Rules.need(I)
	var l = Rules.lead(m)
	var t: String = cx.side[I.bat].name
	return "%s need %d more to win" % [t, n.r] if n else "%s lead by %d" % [t, l] if l > 0 else "%s trail by %d" % [t, -l] if l < 0 else "Scores level"

func _innings_break() -> void:
	var P: Dictionary = m.pending
	var I = Rules.innings(m)
	g.excite(0.5, 4.0)
	var top: Array = I.bats.values()
	top.sort_custom(func(a, b): return a.r > b.r)
	var bw: Array = I.bowls.values()
	bw.sort_custom(func(a, b): return a.w > b.w if a.w != b.w else a.r < b.r)
	var bat: int = JS.nz(P.get("bat"), 0)
	var nxt: String = cx.side[bat].name
	var so: bool = P.t.begins_with("so")
	var me: bool = user[bat]
	var msg := ""
	var bt := []
	var follow := false
	if P.t == "followOn":
		msg = "%s trail by %d. %s can enforce the follow-on." % [nxt, P.lead, cx.side[P.by].name]
		if user[P.by]:
			bt = [["Enforce follow-on", "fo", "MainButton"], ["Bat again", "bat"]]
		else:
			follow = Sim.enforce_follow_on(cx)
			msg += " They have enforced it." if follow else " They will bat again."
	elif P.t == "so1":
		msg = "The scores are tied. The Super Over decides it: one over each, two wickets."
	elif P.t == "so2":
		msg = "%s need %d to win the Super Over." % [nxt, I.r + 1]
	elif m.fmt.inns == 2:
		msg = "%s need %d to win from %d overs." % [nxt, I.r + 1, m.fmt.overs]
	else:
		var a = Rules.total(m, bat)
		var b = Rules.total(m, 1 - bat)
		msg = "%s lead by %d." % [nxt, a - b] if a > b else "%s need %d to win." % [nxt, b - a + 1] if m.inns.size() == 3 else "%s trail by %d." % [nxt, b - a]
	if bt.is_empty():
		bt = [["Continue", "go", "MainButton"]]
	if me:
		bt.append(["Choose batters" if so else "Change batting order", "order"])
	bt.append(["Full scorecard", "card"])
	var order: Array = Sim.lineup_so(cx, bat) if so else m.xi[bat].duplicate()
	var title: String = "Super Over" if I.so else "%s %d%s%s" % [cx.side[I.bat].name, I.r, "/%d" % I.w if I.w < 10 else " all out", " declared" if I.dec else ""]
	while true:
		var best := func(L: Array, f: Callable):
			var rows := []
			for q in L.slice(0, 3):
				rows.append(UI.line([UI.grow(UI.label(cx.name_(q.pid), 19)), UI.label(f.call(q)[0], 24, UI.INK, UI.num(800)), UI.label(f.call(q)[1], 16, UI.MUT)], 8))
			return UI.col(rows, 6)
		var body := UI.col([UI.lead(msg), UI.line([
			best.call(top, func(q): return ["%d%s" % [q.r, "" if q.out else "*"], "(%d)" % q.b]),
			best.call(bw, func(q): return ["%d/%d" % [q.w, q.r], "(%s)" % Rules.overs_str(q.b)]),
		], 36), UI.note(Data.PITCHES[m.pitch].note) if P.t == "next" and not test else null], 14)
		var v = await ask(title, body, bt)
		if v == "card":
			await ask("Scorecard", Cards.full(cx, app.player_card), [["Back", 1, "MainButton"]], true)
			continue
		if v == "order":
			order = await app.menus.order_dialog(self, order, cx, m.xi[bat] if so else null)
			continue
		if v == "fo":
			follow = true
		break
	if P.t == "followOn":
		Rules.proceed(m, { "enforce": follow, "order": order if follow else null })
	else:
		Rules.proceed(m, { "order": order })
	_fresh()
	save()

func _fresh() -> void:
	g.ball_colour(("red" if m.time == "day" else "pink") if test else "white")
	_wet = 0.35 if m.time == "night" and not test and m.inns.size() > 1 else 0.0
	_first = true
	_bw.pid = null
	aim = null
	update_score()

# ------------------------------------------------------------ skipping ahead
func skip_menu() -> void:
	if g.rep or m.status == "done":
		return
	var o := [["This over", "over"], ["To the next wicket", "wicket"]]
	if test:
		o.append(["To the end of the day", "day"])
	o += [["To the end of the innings", "innings"], ["To the end of the match", "match"]]
	modal("Skip ahead", func(close):
		var rows := [UI.note("The match plays on with both captains making sensible choices.")]
		for q in o:
			rows.append(UI.btn(q[0], func(): close.call(); request_sim(q[1])))
		return UI.col(rows, 8)
	)

func request_sim(v: String) -> void:
	_sim = v
	if play and not play.done and play.phase in ["ready", "runup"] and _ball:
		play = null
		_ball.finish(null) # the match carries on from here at once, so nothing may be changed after it
		return
	skip()

func _simulate() -> void:
	await get_tree().process_frame
	if over or _sim == null:
		return
	var k: String = _sim
	_sim = null
	var inn: int = m.cur
	var I = m.inns[inn]
	var w0 = I.w
	var r0 = I.r
	var d0 = m.day
	var n := 0
	while m.status != "done" and n < 9000:
		n += 1
		if k != "match" and (m.pending or m.cur != inn):
			break
		var E: Array = Sim.step(cx)
		var kinds := E.map(func(e): return e.t)
		if k == "over" and "over" in kinds or k == "wicket" and "wicket" in kinds or k == "day" and m.day != d0 or k == "innings" and "innings" in kinds or "match" in kinds:
			break
		if n % 240 == 0:
			await get_tree().process_frame
	update_score()
	save()
	var r: int = I.r - r0
	var w: int = I.w - w0
	say("%d run%s and %d wicket%s since you skipped. %s %d/%d" % [r, "" if r == 1 else "s", w, "" if w == 1 else "s", cx.side[I.bat].code, I.r, I.w])

# ------------------------------------------------------------ pause, scorecard, field editor
func show_card() -> void:
	if g.rep:
		g.stop_replay()
	modal("Scorecard", func(_c): return Cards.full(cx, app.player_card), true)

func pause() -> void:
	if _dlg or not _started or over:
		return
	var I = Rules.innings(m)
	modal("Paused", func(close):
		return UI.col([
			UI.btn("Back to the match", close, "MainButton"),
			UI.btn("Scorecard and charts", func(): close.call(); show_card()),
			UI.btn("Players", func(): close.call(); modal("Players", func(_c): return app.menus.squads(cx), true)),
			UI.btn("Declare the innings", func(): close.call(); request_sim("declare")) if test and user[I.bat] and not I.target and not m.pending else null,
			UI.btn("Choose bowlers myself", func(): plan.autoBowl = false; close.call()) if plan.get("autoBowl") else null,
			UI.btn("Settings", func(): close.call(); modal("Settings", func(_c): return app.menus.settings_body())),
			UI.btn("Save and leave", func(): close.call(); save(); app.leave_match()),
		], 8)
	)

func field_editor() -> void:
	if not play or not uw or play.phase != "ready" or _dlg:
		return
	var p := play
	var key := _field_key()
	modal("Set your field", func(close):
		var map := FieldMap.new()
		map.radius = V.size
		map.cx = cx
		map.flip = true
		map.editor_play = p
		map.edit = p.fieldPos.map(func(q): return q.duplicate())
		map.custom_minimum_size = Vector2(500, 500)
		var state := UI.note("")
		var list := func(): return map.edit.map(func(q): return { "x": q.x * p.h, "z": q.z, "n": q.n })
		var ok := UI.btn("Use this field", func():
			fset[key] = { "list": list.call(), "k": "cur" }
			close.call()
			_setup()
		, "MainButton")
		var check := func():
			var bad = Tactics.field_legal(map.edit, p.h, m)
			var out: int = map.edit.filter(func(q): return Tactics.outside(q.x, q.z)).size()
			state.text = ". ".join(PackedStringArray(bad)) if bad else "Legal field. %d outside the circle, %d allowed." % [out, Rules.restriction(m).out]
			state.add_theme_color_override("font_color", UI.RED if bad else UI.GREEN3)
			ok.disabled = not bad.is_empty()
		map.moved.connect(check)
		var F: Dictionary = Tactics.FIELDS[key]
		var picks := []
		for k in F:
			picks.append(UI.btn(F[k][0], func():
				map.edit = Tactics.field_for(Array(F[k][1].split(" ")), p.h, V.size)
				check.call()
				map.queue_redraw()
			, "SegButton"))
		var name := LineEdit.new()
		name.placeholder_text = "Name to save it"
		name.max_length = 18
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var keep := UI.btn("Save", func():
			var n := name.text.strip_edges()
			if n == "":
				name.grab_focus()
				return
			var c: Dictionary = Store.fetch("fields", {})
			c[n] = list.call()
			Store.put("fields", c)
			fset[key] = { "list": c[n], "k": "c:" + n }
			close.call()
			_setup()
		)
		check.call()
		return UI.line([map, UI.col([UI.flow(picks, 5), state, UI.note("Drag a fielder to move them. The bowler runs in from the bottom."), ok, UI.line([name, keep], 8)], 14)], 22)
	, true)

# ------------------------------------------------------------ the whole match
func save() -> void:
	if over:
		return
	Store.put("match", null if m.status == "done" else { "m": m, "user": user, "tour": tour != null, "fix": fix.n if fix else null, "fset": fset, "plan": plan })

func start() -> void:
	g.scenes.clear()
	g.live = null
	for a in g.actors:
		a.vis = false
	g.cut("orbit")
	g.venue(V, m.time, m.pitch, not test)
	await app.wait_for_ground("Preparing the ground")
	if over:
		return
	mount()
	g.event.connect(_on_event)
	_started = true
	_fresh()
	save()
	while not over:
		if m.status == "done":
			play = null
			busy = true
			Store.put("match", null)
			over = true
			app.match_over(self)
			return
		if _sim == "declare":
			_sim = null
			var I = Rules.innings(m)
			if not m.pending and not I.end:
				Rules.declare(m)
				say("%s declare" % cx.side[I.bat].name, 2)
				save()
				continue
		if _sim and not (m.pending and _sim != "match"):
			await _simulate()
			continue
		_sim = null
		if m.pending:
			await _innings_break()
			continue
		if not Rules.innings(m).bowler:
			await _new_over()
			update_score()
			continue
		if g.stadium.pitch_mat:
			g.stadium.pitch_mat.set_shader_parameter("wear", Sim.surface(m).wear)
		var res = await _deliver()
		if over:
			return
		if res:
			await _after(res)
