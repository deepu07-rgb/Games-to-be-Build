class_name Play
extends RefCounted
# One live delivery: run-up, flight, stroke, fielding, running, wickets and umpiring. Pure logic, so it can be played headless for balancing.
static var TC = 0.17
static var ACC = 5.6

static func cover(t, v):
	return 0 if t <= 0 else 0.5 * ACC * t * t if t < v / float(ACC) else v * v / float(2 * ACC) + v * (t - v / float(ACC))

static func time_for(d, v, a = ACC):
	var d0 = v * v / float(2 * a)
	return sqrt(2 * d / float(a)) if d < d0 else v / float(a) + (d - d0) / float(v)

static var DIFF = {
	"Easy": { "win": 2, "fk": 0.68, "s": 1.16, "a": -0.04, "acc": 1.35 },
	"Medium": { "win": 1.45, "fk": 0.78, "s": 1.03, "a": 0, "acc": 1.1 },
	"Hard": { "win": 1.1, "fk": 0.9, "s": 0.94, "a": 0.02, "acc": 0.95 },
	"Legend": { "win": 0.85, "fk": 1, "s": 0.85, "a": 0.04, "acc": 0.8 },
}
# window scale for a human batter, flight speed, computer skill when batting (timing spread) and bowling accuracy

var cx
var m
var I
var rand
var RB
var userBat
var userBowl
var dif
var autoRun
var wet
var t
var phase
var ev
var done
var res
var B
var W
var h
var spin
var spec
var clip
var bc
var lefty
var side
var fieldPos
var A
var rest
var K
var rz
var rs
var O
var S
var N
var U
var U2
var ball
var run
var bye
var wk
var F
var kph
var path
var over
var beamer
var gl
var cl
var w
var tx
var tz
var ft
var fk
var nb
var plan
var sw
var edged
var path2
var src
var ht
var runs0
var bound
var apex
var tried
var job
var chase
var E2
var holder
var holdT
var thrown
var th
var atEnd
var brk
var settle
var bails
var close
var nerve
var runCap
var endT
var lbw
var review
var bounced
var passed
var willBowl
var wide
var kp
var brk2
var lazy
var late
var want
var reviewed
var lenName = null                    ## set by the match screen for the commentary
var dropped = false

func _init(cx_, o):
	cx = cx_
	m = cx_.m
	I = Rules.innings(cx_.m)
	rand = o.get("rand") if o.get("rand") else cx_.get("rand")
	RB = o.get("R") if o.get("R") else 70
	userBat = true if o.get("userBat") else false
	userBowl = true if o.get("userBowl") else false
	dif = JS.at(DIFF, o.get("diff") if o.get("diff") else "Medium")
	autoRun = JS.nz(o.get("autoRun"), true)
	wet = o.get("wet") if o.get("wet") else 0
	t = 0
	phase = "ready"
	ev = []
	done = false
	res = null
	var I_ = I
	var P = cx_.P
	B = JS.at(P, I_.get("st"))
	W = JS.at(P, I_.get("bowler"))
	h = Tactics.hs(B)
	spin = Data.is_spin(W.bowl)
	spec = o.get("spec") if o.get("spec") else Tactics.plan_delivery(cx_, rand)
	clip = Tactics.bowl_clip(W)
	bc = JS.at(Tactics.BCLIP, clip)
	lefty = -1 if W.throwArm == "L" else 1
	side = Tactics.bowler_side(W, spec.round)
	fieldPos = o.field
	var xi = JS.at(m.xi, I_.bowl)
	var kp_ = cx_.keeper(I_.bowl)
	var rest_ = assign(xi.filter(func(p): return p != kp_ and p != I_.get("bowler")))
	A = []
	var A_ = A
	var mk = func(role, pid, x, z, o2 = {}):
		var p = JS.at(P, pid)
		var a = JS.merged([
			{
				"role": role, "pid": pid, "p": p, "x": x, "z": z, "hx": x, "hz": z, "yaw": atan2(-x, 8 - z), "v": 0,
				"tx": null, "tz": null, "act": "ready", "at": 0,
				"vm": 5.5 + 0.02 * p.fld + (0.5 if "Athlete" in p.skills else 0) if p else 2, "n": 0,
			},
			o2,
		])
		A_.append(a)
		return a
	rest = rest_
	for i in o.field.size():
		var q = o.field[i]
		mk.call(
			"field", rest_[i], q.get("x"), q.z,
			{ "pos": q.get("n"), "close": Vector2(q.get("x"), q.z - Flight.CRZ).length() < 17 },
		)
	var kz = Flight.STZ + 1 if spin or JS.rx("RM$", W.bowl) and W.get("pace") < 118 else Flight.STZ + Tactics.lerp_(9.5, 12.6, Tactics.cl((W.get("pace") - 120) / 25.0, 0, 1))
	K = mk.call("keeper", kp_, 0.22 * h, kz, { "act": "keepCrouch", "yaw": PI, "close": true, "up": kz < 12 })
	rz = -Flight.CRZ - 0.12 + (0.22 if spec.get("nb") else 0)
	rs = rz - bc.S - 1.75
	O = mk.call("bowler", I_.get("bowler"), side, rs - bc.len, { "yaw": 0, "act": "stand" })
	S = mk.call("striker", I_.get("st"), -Tactics.GUARD * h, Tactics.BATZ, { "yaw": PI, "act": "stance" })
	N = mk.call("nonstriker", I_.get("ns"), -sign(side) * 1.55, -Flight.CRZ - 0.1, { "yaw": 0, "act": "batLean" })
	for a in [S, N]:
		a.vm = 5.75 + 0.018 * a.get("p").run + (0.35 if "Sprinter" in a.get("p").skills else 0)
	U = mk.call("umpire", null, -sign(side) * 0.25, -Flight.STZ - 1.9, { "yaw": 0, "act": "umpStand" })
	U2 = mk.call("umpire2", null, -h * 21, 9.2, { "yaw": h * PI / 2.0, "act": "umpStand" })
	ball = { "x": 0, "y": 0, "z": 0, "vx": 0, "vy": 0, "vz": 0, "mode": "held", "by": O }
	run = { "on": false, "n": 0, "dir": 1, "next": false, "back": false }
	bye = null
	wk = null
	F = A_.filter(func(a): return a.role in ["field", "keeper", "bowler"])
# better fielders to the boundary, slip catchers to the cordon
func assign(ids):
	var P = cx.P
	var pts = JS.mapi(fieldPos, func(q, i):
		return {
			"i": i,
			"w": 2 if Vector2(q.get("x"), q.z).length() > 40 else 3 if JS.rx("slip|gully|short leg|silly", q.get("n")) else 1,
		})
	var pace = func(p): return JS.at(P, p).fld + (6 if "Athlete" in JS.at(P, p).skills else 0) + (6 if "Rocket Arm" in JS.at(P, p).skills else 0)
	var out = [null, null, null, null, null, null, null, null, null]
	var pool = Array(ids).duplicate()
	var bat = func(p): return 0 if JS.at(P, p).role == "BWL" else 8
	for w_ in [3, 1, 2]:
		for q in pts.filter(func(x): return x.w == w_):
			JS.sort(pool, func(a, b): return JS.at(P, b).fld + bat.call(b) - JS.at(P, a).fld - bat.call(a) if w_ == 3 else pace.call(b) - pace.call(a) if w_ == 2 else JS.at(P, b).fld - JS.at(P, a).fld)
			out[q.i] = pool.pop_front()
	return out

func emit(t_, o = {}):
	ev.append(JS.merged([{ "t": t_, "at": t }, o]))

func act(a, n):
	a.act = n
	a.at = 0
	a.n += 1

func go(a, x, z, v = null):
	a.tx = x
	a.tz = z
	a.gv = v if v else a.get("vm")
# ------------------------------------------------------------ bowling
func start():
	if phase != "ready":
		return
	phase = "runup"
	act(O, "run")
	O.v = 1.5
	emit("runup")

func time_to_release():
	var o = O
	if phase == "ready":
		return 9
	if phase != "runup":
		return 0
	return 0.62 * bc.get("k") - o.at if o.act == "bowl" else max(0, rs - o.z) / float(bc.run) + 0.62 * bc.get("k")

func build():
	# turn the plan into a real delivery
	var s = spec
	var d = s.d
	var W_ = W
	var r = rand
	var sf = Sim.surface(m)
	var mov = W_.mov / 100.0
	var h_ = h
	var has = func(k): return k in W_.skills
	var spin_ = spin
	var kph_ = W_.get("pace") * (d.get("pace") if d.get("pace") else 1) * (s.get("effort") if s.get("effort") else 1) * (1 + Tactics.gauss(r) * 0.006) * (0.985 + 0.015 * sf.get("pace"))
	kph = roundi(kph_)
	var w_ = {
		"e": (d.get("e") if d.get("e") else 0.63 if spin_ else 0.6) * sf.bounce,
		"mu": d.get("mu") if d.get("mu") else 0.8 if spin_ else 0.87,
	}
	var amt = JS.nz(s.get("amt"), 1)
	if spin_:
		w_.sw = (d.get("sw") if d.get("sw") else 0) * 0.9
		w_.dip = (d.get("dip") if d.get("dip") else 0) * amt
		w_.dev = d.get("dev") * (0.7 + 1 * mov) * pow(sf.turn, 0.62) * (1.18 if has.call("Big Turner") else 1) * amt * (0.85 + 0.3 * r.call()) if d.get("dev") else Tactics.gauss(r) * 0.12
	else:
		var k = Sim.swing_left(m)
		w_.sw = (d.get("sw") * h_ if d.get("rel") else 0) * (1.6 + 4.6 * mov * min(1.1, k + 0.15)) * (1.22 if has.call("Swing King") else 1) * amt + (0 if d.get("rel") else Tactics.gauss(r) * 0.4)
		w_.dip = d.get("dip") if d.get("dip") else 0
		w_.dev = (d.get("dev") * (0.45 + 0.8 * mov) * amt if d.get("dev") else 0) + Tactics.gauss(r) * (0.46 if d.get("seam") else 0.24) * pow(sf.get("seam"), 0.8) * (0.5 + 0.7 * mov)
	var p0 = [
		side + bc.get("rel")[0] * lefty,
		bc.get("rel")[1] * (JS.at(W_.get("look"), "h") if JS.at(W_.get("look"), "h") else 1), rz + 0.1,
	]
	var v = kph_ / 3.6
	var tz_ = Flight.STZ - s.L
	var tx_ = s.get("x") if s.get("x") != null else s.lx * h_
	if s.get("x") == null:
		for i in range(3):
			var v0 = Flight.aim_delivery(p0, v, tx_, tz_, w_)
			var q = Flight.at_z(
				Flight.flight(
					p0, v0,
					JS.merged([w_, { "dev": w_.get("dev") * 0.55 if spin_ else (d.get("dev") if d.get("dev") else 0) * 0.3 }]),
					11,
				),
				8.3,
			)
			tx_ += (s.lx * h_ - q.get("x")) * 0.8
	var v0 = Flight.aim_delivery(p0, v, tx_, tz_, w_)
	path = Flight.flight(p0, v0, w_, 40, 3)
	var c = Flight.at_z(path, Flight.CRZ)
	s.bouncer = c.y > 1.28 and c.get("n") > 0
	over = c.y > 1.72 and c.get("n") > 0
	beamer = c.y > 1.05 and c.get("n") == 0
	gl = exp(-pow((s.L - 4.3) / 1.2, 2)) if spin_ else exp(-pow((s.L - 6.8) / 1.5, 2))
	cl = c
	w = w_
	tx = tx_
	tz = tz_

func release():
	build()
	phase = "flight"
	ft = 0
	ball.mode = "fly"
	ball.by = null
	fk = dif.fk if userBat else 0.92 if userBowl else 1
	set_ball(path.at.call(0))
	emit("release", { "kph": kph, "nb": spec.get("nb"), "len": Tactics.length_name(tz, not spin) })
	if spec.get("nb"):
		nb = "front foot"
		emit("noball", { "why": "Front foot" })
	if not userBat:
		var p = Tactics.plan_shot(
			cx, path, spec, F.filter(func(f): return f != O and f != K), rand,
			{ "s": dif.get("s"), "a": dif.get("a") } if dif and userBowl else {},
		)
		plan = p
		if not p.get("leave"):
			var c = Tactics.choose_stroke(
				{ "path": path, "h": h, "spin": spin, "mode": p.mode, "aim": p.aim, "adv": p.get("adv") },
			)
			p.err *= 1 + 0.22 * gl
			if c:
				p.when = c.get("f").get("p").get("t") / float(fk) - TC + p.err * 0.042
			else:
				p.leave = true

func window():
	var b = B
	return 0.046 * (dif.get("win") if userBat else 1) * (0.8 + 0.28 * b.tim / 100) * (1 - 0.1 * gl) * (0.92 + 0.1 * Sim.duel(cx, I.get("st"), I.get("bowler")).get("set"))

func arrival(mode, aim, adv = 0):
	var c = Tactics.choose_stroke({ "path": path, "h": h, "spin": spin, "mode": mode, "aim": aim, "adv": adv })
	return { "t": c.get("f").get("p").get("t") / float(fk), "c": c } if c else null
# ------------------------------------------------------------ batting. mode: ground | loft | block, aim in degrees (0 straight, + off side)
func swing(_p14):
	var mode = _p14.get("mode")
	var aim = JS.or_default(_p14, "aim", 0)
	var adv = JS.or_default(_p14, "adv", 0)
	var err = _p14.get("err")
	var pw = JS.or_default(_p14, "pw", 1)
	if phase != "flight" or sw or passed:
		return null
	var a = arrival(mode, aim, adv)
	if not a:
		return null
	var c = a.c
	var t_arr = t - ft / float(fk) + a.get("t")
	var left = t_arr - t
	if left < -0.02:
		return null
	var W_ = window()
	var e = err if err != null else (t - (t_arr - TC)) / float(W_)
	sw = {
		"pw": pw, "k": c.get("k"), "s": c.get("s"), "mode": mode, "aim": aim, "dir": c.get("dir"),
		"fit": c.get("f").q, "e": e, "adv": adv, "p": c.get("f").get("p"), "tArr": t_arr, "t0": t, "W": W_,
	}
	var s = sw
	var S0 = S
	var h_ = h
	var cx_ = (S0.get("x") - c.get("f").get("p").get("x")) * h_
	var cy = c.get("f").get("p").y
	var cz = Tactics.BATZ - adv - c.get("f").get("p").z
	var r = cx_ - c.get("s").get("C")[0]
	var sh = Tactics.cl(r, -0.24, 0.24)
	s.shift = -sh * h_
	s.x0 = S0.get("x")
	s.off = [
		Tactics.cl(r - sh, -0.45, 0.45), Tactics.cl(cy - c.get("s").get("C")[1], -0.42, 0.45),
		Tactics.cl(cz - c.get("s").get("C")[2], -0.2, 0.2),
	]
	s.out = connect_ball(s)
	s.rate = 1 if s.get("out").get("kind") == "miss" else Tactics.cl(TC / float(max(0.05, left)), 0.55, 2.4)
	act(S0, "stroke")
	S0.clip = c.get("s").get("clip") if c.get("s").get("clip") else c.get("k")
	emit("swing", { "k": c.get("k"), "e": e, "fit": c.get("f").q })
	return s

func connect_ball(s):
	# what the bat does to the ball
	var r = rand
	var B_ = B
	var def = true if s.get("s").get("def") else false
	var ae = abs(s.get("e")) / float(1.5 if def else 1)
	var fit = s.fit * (1 - (0.04 if def else 0.24 if s.get("s").get("loft") else 0.1) * gl)
	var T20 = m.fmt.id != "TEST"
	var d15 = Sim.duel(cx, I.get("st"), I.get("bowler"))
	var b = d15.b
	var w_ = d15.w
	var set_ = d15.get("set")
	var edge_k = exp(-1 * (b - w_) / 100.0) * (0.72 if "Anchor" in B_.skills and not s.get("s").get("loft") else 1)
	var ss = func(a, b2, x):
		x = Tactics.cl((x - a) / float(b2 - a), 0, 1)
		return x * x * (3 - 2 * x)
	var sur = (abs(w.get("dev")) * max(0, s.get("p").get("t") - (path.get("bt") if path.get("bt") else 9)) * 0.9 + abs(w.get("sw")) * 0.024) * (0.55 if def else 1) * (0.7 if userBat else 1)
	var miss = ss.call(2.25, 4, ae) + max(0, 0.5 - fit) * (0.5 if def else 0.95) + sur * 0.1 * edge_k
	var edge = ((0.74 if m.fmt.id == "ODI" else 1) if T20 else 0.5) * (sur * 0.085 + ss.call(1.2, 3.1, ae) * 0.19 + (1 - fit) * (0.07 if def else 0.13) + (s.get("s").get("risk") if s.get("s").get("risk") else 0) * (0.3 if s.get("s").get("trick") and "360°" in B_.skills else 1) * 0.45 + 0.005) * edge_k
	var x = r.call()
	if x < miss:
		return { "kind": "miss" }
	var pw = (0.8 + 0.0026 * B_.pow + (0.03 if "Power Hitter" in B_.skills else 0)) * s.get("s").pow
	var q = exp(-ae * ae / 4.4) * (0.35 + 0.65 * fit) * (0.93 + 0.07 * set_)
	var inc = Vector2(s.get("p").vx, s.get("p").vz).length()
	var vec = func(v, phi, el):
		var f = phi * Tactics.D2R
		var e = el * Tactics.D2R
		return [v * cos(e) * sin(f) * h, v * sin(e), -v * cos(e) * cos(f)]
	if x < miss + edge:
		var top = s.get("s").get("loft") if s.get("s").get("loft") else JS.rx("pull|hook|sweep", s.get("k"))
		if top and r.call() < 0.55:
			var v = 17 + r.call() * 13
			var phi = s.get("dir") * 0.35 + Tactics.gauss(r) * 70 + (150 * sign(s.get("dir") if s.get("dir") else 1) if r.call() < 0.4 else 0)
			return { "kind": "edge", "type": "Top edge", "q": 0.2, "phi": phi, "v": vec.call(v, phi, 40 + r.call() * 30) }
		var inside = r.call() < (0.46 if s.get("e") < 0 else 0.26)
		if inside:
			if abs(s.get("p").get("x")) < 0.34 and r.call() < 0.26:
				return { "kind": "edge", "type": "Inside edge", "q": 0.1, "drag": true }
			var phi = -100 - r.call() * 62
			return {
				"kind": "edge", "type": "Inside edge", "q": 0.2, "phi": phi,
				"v": vec.call(inc * (0.35 + r.call() * 0.35), phi, -6 + r.call() * 12),
			}
		var thin = r.call() < 0.42
		var phi = 180 - r.call() * 15 if thin else 168 - r.call() * 52
		return {
			"kind": "edge", "type": "Thin edge" if thin else "Outside edge", "thin": thin, "q": 0.2, "phi": phi,
			"v": vec.call(
				inc * (0.86 if thin else 0.5 + r.call() * 0.3), phi,
				4.5 + Tactics.gauss(r) * 5.5 if thin else 4 + Tactics.gauss(r) * 10,
			),
		}
	if def:
		if spin and r.call() < 0.014 * edge_k * (1.6 - fit):
			return {
				"kind": "hit", "q": q, "phi": Tactics.gauss(r) * 60,
				"v": vec.call(4 + r.call() * 3, Tactics.gauss(r) * 60, 28), "pop": true,
			}
		var phi = s.get("dir") * 0.6 + Tactics.gauss(r) * 18 if s.get("k") == "dig" else Tactics.gauss(r) * 26 + (30 if r.call() < 0.3 else 0)
		var v = 9 + 11 * q if s.get("k") == "dig" else 2.5 + r.call() * 5
		return { "kind": "hit", "q": q, "phi": phi, "v": vec.call(v, phi, -20 - r.call() * 14), "def": true }
	var phi = s.get("dir") + Tactics.cl(s.get("e"), -3, 3) * 7 + Tactics.gauss(r) * (2.6 + (1 - q) * 13)
	var v
	var el
	var q0 = q
	if s.get("s").get("loft"):
		if not userBat:
			q0 = q * (1 - min(0.45, abs(Tactics.gauss(r)) * 0.15))
		v = (16.8 + 20.4 * q0) * pw * (1 + Tactics.gauss(r) * 0.045)
		el = (38 if JS.rx("upper|ramp", s.get("k")) else 30 if JS.rx("slash|pullUp|hook", s.get("k")) else 34) + Tactics.gauss(r) * (3 + (1 - q) * 13) + (6 if s.get("e") > 1 else 0)
		el = Tactics.cl(el, 9, 78)
		if s.get("k") == "ramp":
			v = max(v * 0.8, inc * 0.72)
	else:
		v = (11 + 18 * q) * Tactics.lerp_(1, pw, 0.7) * s.pw
		el = -4 + (1 - q) * 6 + Tactics.gauss(r) * (1.2 + (1 - q) * 3.6)
		if ae > 1.1 and r.call() < 0.32:
			el += (ae - 1) * 8 * r.call()
		el = Tactics.cl(el, -9, 30)
	return { "kind": "hit", "q": q, "phi": phi, "v": vec.call(v, phi, el), "el": el, "sp": v }

func contact():
	var s = sw
	var o = s.get("out")
	var p = s.get("p")
	s.hit = true
	emit(
		"contact",
		{
			"q": o.q, "kind": o.get("kind"), "type": o.get("type"), "e": s.get("e"), "k": s.get("k"), "sp": o.get("sp"),
			"def": o.get("def"),
		},
	)
	if o.get("drag"):
		edged = true
		wicket_bowled(p, "played on")
		return
	launch([p.get("x"), max(Flight.BR, p.y), p.z], o.v, "edge" if o.get("kind") == "edge" else "bat")

func launch(p, v, src_):
	path2 = Flight.batted(p, v, RB, wet)
	src = src_
	phase = "live"
	ht = t
	ball.mode = "hit"
	runs0 = 0
	if path2.get("end"):
		bound = { "t": t + path2.rope.call(RB), "type": path2.get("end") }
	apex = path2.apex.call()
	tried = []
	plan_field()
	emit("hit", { "src": src_, "end": path2.get("end"), "apex": apex })
# ------------------------------------------------------------ fielding
func plan_field():
	var P = path2
	var t0 = ht
	var now = t - t0
	var r = rand
	var best_c = null
	var best_f = null
	var first = P.count if P.first < 0 else P.first
	for f in F:
		if f in tried:
			continue
		if f.get("react") == null:
			f.react = (0.15 if f.get("close") else 0.45 if f == O else 0.28) + r.call() * 0.12
		var tired = 0.55 if f.act == "bowl" else 0
		var react = max(now, f.react + tired)
		var v0 = f.v
		var sc = P.scan.call(
			f, react, max(now, 0.2 if f.get("close") else f.react), v0, first, f == K, src == "edge",
			"Athlete" in f.get("p").skills,
		)
		var L = sc.L
		var E = sc.E
		var cc = sc.get("C") if sc.get("C") else sc.get("D")
		if cc:
			cc.score = (3 if cc.get("dive") else 2 if cc.get("jump") else 0) + cc.d * 0.05 + cc.get("t") * 0.2 - (0.5 if f == K and cc.get("t") < 1 else 0)
			if not best_c or cc.score < best_c.score:
				best_c = cc
		var gg = (E if E.get("t") + 0.5 < L.get("t") else L) if L and E else L if L else E
		if gg and (not best_f or gg.get("t") < best_f.get("t")):
			best_f = gg
		f.eta = JS.nz(JS.at(gg, "t"), 99)
	# go for the catch unless it is a long shot and the ball could race away
	var job_ = null
	if best_c and not (best_c.get("dive") and best_c.d > 12 and best_f and best_f.get("t") < best_c.get("t") + 0.6 and r.call() < 0.5):
		job_ = JS.merged([best_c, { "type": "catch" }])
	elif best_f:
		job_ = JS.merged([best_f, { "type": "stop" }])
	if job_ and bound and job_.get("t") + t0 > bound.get("t"):
		job_ = null
	job = job_
	for f in F:
		if f != JS.at(job_, "f") and f.get("tx") != null and f != O:
			f.tx = null
	if job_:
		job_.at = t0 + job_.get("t")
		var f = job_.get("f")
		var s = job_.get("s")
		var gx = s.get("x")
		var gz = s.z
		var d = JS.alt(Vector2(gx - f.get("x"), gz - f.z).length(), 1)
		var rch = 1.5 if job_.get("dive") else 0.36 if job_.get("type") == "catch" else 0.34
		var k = max(0, d - rch) / float(d)
		f.goAt = t0 + f.react
		f.gx = f.get("x") + (gx - f.get("x")) * k
		f.gz = f.z + (gz - f.z) * k
		go(f, f.gx, f.gz)
		f.wait = f.goAt
	else:
		var far = JS.sort(Array(F).duplicate().filter(func(f): return not f in tried).map(func(f):
			return [P.reach.call(f.get("x"), f.z, f.get("vm"), ACC), f]), func(a, b): return a[0] - b[0])[0]
		if far:
			var e = P.at.call(P.rope.call(RB - 1.5) * 60)
			go(far[1], e.get("x"), e.z)
			far[1].wait = t0 + far[1].react
			chase = far[1]
	# keeper to the stumps, someone to the other end, one backing up
	if K != JS.at(job_, "f") and not K.z < Flight.STZ + 2:
		go(K, 0, Flight.STZ + 0.75)
		K.wait = t0 + 0.35
	var oth = JS.sort(([O] + F.filter(func(f): return f.role == "field")).filter(func(f): return f != JS.at(job_, "f") and f != chase and not f in tried).map(func(f): return [Vector2(f.get("x"), f.z + Flight.STZ + 0.7).length() - (6 if f == O else 0), f]), func(a, b): return a[0] - b[0])[0]
	if oth:
		E2 = oth[1]
		go(oth[1], 0, -Flight.STZ - 0.75)
		oth[1].wait = max(t0 + 0.5, t + 0.2 if oth[1] == O else 0)
	var e = P.at.call((job_.get("t") + 1.2 if job_ else 2.5) * 60)
	var bk = JS.sort(F.filter(func(f): return f != JS.at(job_, "f") and f != K and f != E2 and f != chase).map(func(f): return [Vector2(f.get("x") - e.get("x"), f.z - e.z).length(), f]), func(a, b): return a[0] - b[0]).slice(0, 2)
	for i in bk.size():
		var d = bk[i][0]
		var f = bk[i][1]
		if d < 45 and d > 3:
			var u = 0.45 if i else 0.75
			go(f, f.get("x") + (e.get("x") - f.get("x")) * u, f.z + (e.z - f.z) * u, 5)
			f.wait = t0 + 0.5

func attempt():
	# the ball reaches the chosen fielder
	var j = job
	var f = j.get("f")
	var r = rand
	var p = f.get("p")
	var s = j.get("s")
	var sp = Vector3(s.vx, s.vy, s.vz).length()
	var has = func(k): return k in p.skills
	job = null
	if j.get("type") == "catch":
		var ok = 0.8 + p.fld * 0.0021 + (0.06 if has.call("Safe Hands") else 0)
		if j.get("dive"):
			ok *= 0.5 + (0.12 if has.call("Athlete") else 0)
		if j.get("jump"):
			ok *= 0.62
		if j.get("t") < 0.5:
			ok *= 0.93 if f == K else 0.8
		elif j.get("t") < 0.9:
			ok *= 0.9
		if sp > 27:
			ok *= 0.86
		if not j.get("dive") and j.gap > 0.2:
			ok *= 0.85
		if j.d > 14:
			ok *= 0.87
		ok = min(0.99, ok)
		var nm = "dive" if j.get("dive") else "jumpCatch" if j.get("jump") else "catchHigh" if j.y > 1.42 else "catchLow" if j.y < 0.85 else "catchChest"
		if r.call() < ok:
			hold(f, 0.6)
			emit("caught", { "pid": f.get("pid"), "dive": j.get("dive"), "jump": j.get("jump"), "d": j.d, "nm": nm })
			var live = src != "pad"
			if live:
				if f == K and src == "edge" and JS.at(JS.at(sw, "out"), "thin"):
					appeal_edge(true)
					return
				out({ "how": "caught", "by": f.get("pid") })
			return
		emit("drop", { "pid": f.get("pid"), "dive": j.get("dive") })
		deflect(s, sp * 0.18, 0.4)
		return
	var ok = (0.72 if j.get("dive") else 0.982) + (p.fld - 80) * 0.002 - (0.05 if sp > 26 else 0)
	if r.call() < ok:
		hold(f, 0.95 if j.get("dive") else 0.22 if j.y > 0.5 else 0.4)
		emit("stop", { "pid": f.get("pid"), "dive": j.get("dive") })
	else:
		emit("misfield", { "pid": f.get("pid") })
		tried.append(f)
		if j.get("dive"):
			f.stun = t + 1.1
		else:
			deflect(s, sp * 0.55, 0.3)
			return
		plan_field()

func deflect(s, v, up):
	var a = atan2(s.vx, s.vz) + Tactics.gauss(rand) * 0.7
	var t_ = tried
	path2 = Flight.batted([s.get("x"), max(0.1, s.y), s.z], [sin(a) * v, up * v * 0.6, cos(a) * v], RB, wet)
	ht = t
	bound = null
	if path2.get("end"):
		var rt = path2.rope.call(RB)
		path2.end = "four"
		bound = { "t": t + rt, "type": "four" }
	path2.grounded.call()
	for f in F:
		f.react = 0.25
	tried = t_
	plan_field()

func hold(f, d):
	ball.mode = "held"
	ball.by = f
	f.tx = null
	f.v = 0
	holder = f
	holdT = t + d
	thrown = false
# when would the ball reach each end? used for run calls and throws
func ball_eta(end):
	var z = Flight.STZ if end == "k" else -Flight.STZ
	if ball.mode == "throw":
		return th.t1 if th.get("end") == end else 99
	var j = job
	var f = holder if ball.mode == "held" else j.get("f") if j else null
	if not f:
		return 99 if bound else t + 6
	var at = max(t, holdT) if ball.mode == "held" else j.at + (0.95 if j.get("dive") else 0.42)
	var x = f.get("x") if ball.mode == "held" else j.get("s").get("x")
	var zz = f.z if ball.mode == "held" else j.get("s").z
	var d = Vector2(x, zz - z).length()
	if d < 2.2:
		return at + 0.25
	return at + (0.28 if d < 12 else 0.38) + d / float(arm(f)) * (1 + d * 0.0022) + 0.18

func arm(f):
	return 24 + 0.085 * f.get("p").fld + (4 if "Rocket Arm" in f.get("p").skills else 0)

func runner_for(end):
	# batter heading for this end, and time to make the ground
	var g = run
	if not g.get("on"):
		return null
	for a in [S, N]:
		var tgt = a.rz
		if tgt > 0 == (end == "k"):
			var d = max(0, abs(tgt - a.z) - 0.75)
			return { "a": a, "d": d, "t": 0 if d <= 0 else time_for2(d, a.v, a.get("vm")) }
	return null

func throw_ball():
	var f = holder
	var opts = ["k", "b"].map(func(e):
		var z = Flight.STZ if e == "k" else -Flight.STZ
		var d = Vector2(f.get("x"), f.z - z).length()
		var sp = arm(f)
		var eta = (0.15 if d < 2.2 else (0.28 if d < 12 else 0.38) + d / float(sp) * (1 + d * 0.0022)) + 0.18
		var r = runner_for(e)
		return { "e": e, "d": d, "eta": eta, "sl": r.get("t") - eta if r else -9, "r": r })
	var o = opts[0]
	if opts[1].sl > opts[0].sl and opts[1].sl > -0.5:
		o = opts[1]
	elif opts[0].sl < -0.5 and opts[1].d < opts[0].d * 0.6:
		o = opts[1]
	if want:
		o = JS.find(opts, func(x): return x.get("e") == want)
	if f == K and o.get("e") == "k" or o.d < 2.2:
		at_stumps(o.get("e"), f)
		return
	var under = o.d < 12
	var z = Flight.STZ if o.get("e") == "k" else -Flight.STZ
	act(f, "throwUnder" if under else "throwOver")
	f.yaw = atan2(-f.get("x"), z - f.z)
	th = {
		"end": o.get("e"), "f": f, "rel": t + (0.28 if under else 0.38), "sp": 15 if under else arm(f), "d": o.d,
		"close": o.sl > -0.45,
	}
	thrown = true
	emit("throw", { "end": o.get("e"), "d": o.d })

func at_stumps(end, f):
	# someone has the ball beside the stumps
	var r = runner_for(end)
	ball.mode = "held"
	ball.by = f
	holder = f
	holdT = t + 99
	atEnd = true
	thrown = false
	th = null
	f.tx = null
	if r and r.d > 0:
		act(f, "stump")
		brk = { "t": t + 0.16, "end": end, "f": f }
	else:
		settle = true

func break_stumps(end, f):
	var r = runner_for(end)
	var short = r.d if r else 0
	bails = end
	emit("bails", { "end": end })
	if short > 0.02:
		close = short / float(max(3, r.get("a").v)) < 0.16
		emit("runout", { "pid": r.get("a").get("pid"), "close": close, "short": short })
		out(
			{
				"how": "run out", "who": r.get("a").get("pid"),
				"by": JS.at(f, "pid") if JS.at(f, "pid") else JS.at(JS.at(th, "f"), "pid"),
				"end": "st" if end == "k" else "bw",
			},
		)
	else:
		if r:
			emit("safe", { "pid": r.get("a").get("pid") })
		settle = true
# ------------------------------------------------------------ running between the wickets
func can_run():
	return JS.alt(src != "pad", bye) if phase == "live" and not atEnd and not done and not wk and not JS.at(bound, "hit") else false

func call_run():
	var g = run
	if not can_run() or settle and not holder:
		return false
	if not g.get("on"):
		g.on = true
		g.back = false
		g.dir = -1 if g.get("n") % 2 else 1
		S.rz = Flight.CRZ if g.get("n") % 2 else -Flight.CRZ
		N.rz = -S.rz
		S.rx = -h * 1.15 * -1
		N.rx = -sign(side) * 1.5
		if sign(S.rx) == sign(N.rx):
			S.rx = -N.rx * 0.85
		settle = false
		emit("run", { "n": g.get("n") + 1 })
		return true
	if not g.get("next"):
		g.next = true
		emit("call", { "n": g.get("n") + 2 })
		return true
	return false

func send_back():
	var g = run
	if not g.get("on"):
		return false
	if g.get("next"):
		g.next = false
		return true
	var p = abs(S.z - -S.rz) / float(2 * Flight.CRZ)
	if p > 0.55 or g.get("back"):
		return false
	g.back = true
	S.rz *= -1
	N.rz *= -1
	for a in [S, N]:
		a.v *= -0.4
	emit("back")
	return true

func move_runners(dt):
	var g = run
	if not g.get("on"):
		return
	var all = true
	for a in [S, N]:
		var d = sign(a.rz - a.z)
		if abs(a.rz - a.z) > 0.06 and (a.z - a.rz) * sign(a.rz) < 0:
			a.v = min(a.get("vm"), a.v + 7.5 * dt)
			a.z += d * min(max(0, a.v) * dt, abs(a.rz - a.z))
			a.x += Tactics.cl(a.rx - a.get("x"), -2.2 * dt, 2.2 * dt)
			a.yaw = 0 if d > 0 else PI
			a.moving = true
			if a.act != "runBat":
				act(a, "runBat")
			all = false
		else:
			a.arr = true
	if all:
		if not g.get("back"):
			g.n += 1
		g.on = false
		var cont = not autoRun or safety() > JS.nz(nerve, 0.2) - 0.08 if g.get("next") and not wk else null
		g.back = false
		emit("ran", { "n": g.get("n") })
		for a in [S, N]:
			a.v = 0
			a.moving = false
			a.arr = false
			if not cont:
				act(a, "stand")
		g.next = false
		if cont:
			call_run()

func safety(extra = 0):
	# spare seconds if another run is started now (or after the current one)
	var g = run
	var base = t
	if g.get("on"):
		base += max(time_for2(abs(S.rz - S.z), S.v, S.get("vm")), time_for2(abs(N.rz - N.z), N.v, N.get("vm"))) + 0.12
	if src != "pad" and t < ht + 0.28:
		base = max(base, ht + 0.28)
	var full = 2 * Flight.CRZ - 0.75
	var e = min(ball_eta("k") - (0 if g.get("on") else 0), ball_eta("b"))
	var T = max(time_for2(full, 0, S.get("vm")), time_for2(full, 0, N.get("vm")))
	return e - (base + T) + extra

func ai_run():
	var g = run
	if not can_run() or g.get("next") or g.get("on") and abs(S.z - S.rz) > 9:
		return
	if bound and bound.get("t") - t < 2.4 and not job:
		return
	if JS.at(job, "type") == "catch" and (rand.call() < 0.9 if job.get("dive") else true):
		return
	if t - ht < 0.15:
		return
	if nerve == null:
		nerve = Tactics.gauss(rand) * 0.1 + (0.86 if m.fmt.id == "TEST" else 0.62) - 0.36 * Sim.intent(cx) - (0.35 if I.get("target") and I.get("maxB") - I.b < 7 else 0)
	if runCap == null:
		runCap = 3
	if g.get("n") + (1 if g.get("on") else 0) >= runCap:
		return
	if safety() > nerve + (0.55 - 0.5 * Sim.intent(cx) if JS.at(JS.at(sw, "out"), "def") else 0):
		call_run()
# ------------------------------------------------------------ wickets
func out(w_):
	if wk:
		return
	if (nb or I.get("fh")) and w_.how != "run out":
		emit("notout", { "why": "No ball" if nb else "Free hit" })
		settle = true
		return
	wk = w_
	emit("wicket", w_.duplicate())
	endT = t + (0.9 if w_.how == "run out" else 1.1)

func wicket_bowled(p, note):
	ball.mode = "loose"
	phase = "live"
	ht = t
	var v = ball
	v.merge({ "x": p.get("x"), "y": p.y, "z": p.z }, true)
	v.vx = (rand.call() - 0.5) * 5 + p.get("x") * 4
	v.vy = 2
	v.vz = 6
	bails = "k"
	emit("bowled", { "note": note, "x": p.get("x"), "y": p.y, "sp": kph })
	job = null
	if nb or I.get("fh"):
		emit("notout", { "why": "No ball" if nb else "Free hit" })
		endT = t + 1.4
		return
	wk = { "how": "bowled" }
	emit("wicket", { "how": "bowled" })
	endT = t + 1.3

func pads(p, shot):
	var r = rand
	var h_ = h
	var st = Flight.at_z(path, Flight.STZ)
	var bx = path.bx * h_
	var lx = p.get("x") * h_
	var half = 0.1143
	var ub = Flight.BR
	var pt = "Full" if path.bz > p.z else "Outside leg" if bx < -half else "Outside off" if bx > half else "In line"
	var im = "In line" if abs(lx) <= half else "Umpire’s call" if abs(lx) <= half + ub else "Outside off" if lx > 0 else "Outside leg"
	var mx = abs(st.get("x")) - half
	var my = st.y - 0.711
	var mg = max(mx, my)
	var wk_ = "Hitting" if mg < -0.012 else "Umpire’s call" if mg < ub else "Missing"
	var im_ok = im == "In line" or im == "Umpire’s call" or im == "Outside off" and not shot
	var pt_ok = pt != "Outside leg"
	var clear = not im == "Umpire’s call" if pt_ok and im_ok and wk_ == "Hitting" else null
	var maybe = not clear if pt_ok and im_ok and wk_ != "Missing" else null
	var given = r.call() < (0.9 if mg < -0.05 else 0.7) if clear else r.call() < 0.38 if maybe else r.call() < (0.1 if wk_ == "Missing" and mg < 0.16 and pt_ok and im_ok else 0.012)
	var out = clear if clear else given if maybe else null
	emit("pad", {})
	var near = JS.alt(wk_ != "Missing" if pt_ok else null, mg < 0.25)
	lbw = {
		"kind": "lbw", "given": given, "out": out, "near": near, "pitch": pt, "impact": im, "wickets": wk_,
		"at": p.duplicate(), "shot": shot,
	}
	var v = [Tactics.gauss(r) * 2 - h_ * 1.2, 0.5, 2.5 if r.call() < 0.3 else -2 - r.call() * 2.5]
	launch_pad([p.get("x"), max(0.1, p.y), p.z - 0.06], v, shot)
	if near:
		emit("appeal", { "kind": "lbw" })
		review = lbw
		if given and not nb and not I.get("fh"):
			wk = { "how": "lbw" }
		endT = t + 1.5
		run.on = false

func launch_pad(p, v, shot):
	src = "pad"
	phase = "live"
	ht = t
	ball.mode = "hit"
	path2 = Flight.batted(p, v, RB)
	tried = []
	bye = "lb" if shot else null
	for f in F:
		f.react = 0.3
	plan_field()
	runCap = 1

func appeal_edge(edged_):
	var r = rand
	var given = r.call() < 0.93 if edged_ else r.call() < 0.1
	review = {
		"kind": "edge", "given": given, "out": edged_, "near": true, "edged": edged_,
		"at": JS.at(sw, "p") if JS.at(sw, "p") else Flight.at_z(path, Tactics.BATZ - 0.4).duplicate(),
	}
	emit("appeal", { "kind": "edge" })
	if given and not nb and not I.get("fh"):
		wk = { "how": "caught", "by": K.get("pid") }
	endT = t + 1.3
	settle = true
# called once a review has been settled: result true = out
func settle_review(is_out):
	var v = review
	if is_out:
		wk = { "how": "lbw" } if v.get("kind") == "lbw" else { "how": "caught", "by": K.get("pid") }
	else:
		wk = null
	finish(true)
# ------------------------------------------------------------ clock
func set_ball(p):
	var b = ball
	b.x = p.get("x")
	b.y = p.y
	b.z = p.z
	b.vx = p.vx
	b.vy = p.vy
	b.vz = p.vz

func update(dt):
	if done:
		idle(dt)
		return
	t += dt
	var O_ = O
	var S0 = S
	for a in A:
		a.at += dt
	if phase == "runup":
		if O_.act == "run":
			O_.v = min(bc.run, O_.v + 4 * dt)
			O_.z += O_.v * dt
			if O_.z >= rs:
				var ex = (O_.z - rs) / float(O_.v)
				O_.x = side
				O_.z = rz
				act(O_, "bowl")
				O_.at = ex
				O_.clip = clip
				emit("delivery")
				act(U, "umpBend")
		var left = time_to_release()
		if left < 0.42 and S0.act == "stance":
			act(S0, "lift")
		if left < 0.25 and K.act == "keepCrouch":
			act(K, "keepRise")
		if left < 1.6 and left > 0.25:
			for f in F:
				if f.role == "field" and not f.get("close"):
					var d = Vector2(f.get("x"), f.z - Flight.CRZ).length()
					f.x -= f.get("x") / float(d) * 1 * dt
					f.z -= (f.z - Flight.CRZ) / float(d) * 1 * dt
					f.walk = true
		if left <= 0.25:
			for f in F:
				if f.get("walk"):
					f.walk = false
					act(f, "ready")
		if left < 0.8 and N.act == "batLean":
			act(N, "batWalk")
		if left < 0.7:
			N.z += 0.9 * dt
		if O_.act == "bowl" and O_.at >= 0.62 * bc.get("k"):
			release()
	elif phase == "flight":
		ft += dt * fk
		var p = Flight.at_time(path, ft)
		set_ball(p)
		if p.get("n") and not bounced:
			bounced = true
			emit("bounce", { "x": p.get("x"), "z": p.z })
		if not sw and JS.at(plan, "when") != null and t - (t - ft / float(fk)) >= plan.get("when"):
			swing(plan)
		var s = sw
		if s and s.get("shift") and not s.get("moved"):
			var k = Tactics.cl((t - s.t0) / float(max(0.06, s.tArr - s.t0)), 0, 1)
			S0.x = s.x0 + s.get("shift") * k
			S0.z = Tactics.BATZ - s.get("adv") * k
			if k >= 1:
				s.moved = true
		if s and not s.get("hit") and s.get("out").get("kind") != "miss" and t >= s.tArr:
			S0.x = s.x0 + s.get("shift")
			S0.z = Tactics.BATZ - s.get("adv")
			contact()
		elif not passed:
			var zp = Tactics.BATZ - (s.get("adv") + (0.05 if JS.rx("Defend|back|squareCut|pull|hook|upper|slash|lateCut", s.get("k")) and s.get("k") != "defend" else 0.62) if s else 0.25)
			if p.z >= zp and (not s or s.get("out").get("kind") == "miss"):
				passed = true
				pass_bat(p, s)
		if phase == "flight" and passed:
			behind(p)
	elif phase == "live":
		live(dt)
	if O_.act == "bowl" and O_.at >= 1.14 * bc.get("k"):
		O_.z = rz + 1.75
		O_.v = 3
		act(O_, "follow")
	if O_.act == "follow" and O_.get("tx") == null:
		O_.v = max(0, O_.v - 2.4 * dt)
		O_.z += O_.v * dt
		O_.x += sign(side) * 0.5 * dt
		if O_.v <= 0.2:
			act(O_, "ready")
	for a in F:
		move_agent(a, dt)

func pass_bat(p, s):
	# beaten, or no shot
	var h_ = h
	var lx = p.get("x") * h_
	var r = rand
	if not s:
		act(S, "leave" if abs(lx) > 0.3 or p.y > 1.1 else "stance")
	var cov = (0.74 if lx > -0.4 and lx < 0.15 else 0.34 if lx < 0.28 and lx > 0 else 0) if s else 0.75 if lx > -0.52 and lx < 0.02 else 0
	var low = 0.5 if p.y < 0.22 else 1
	if p.y < 0.8 and r.call() < cov * low:
		pads(p, s and s.fit > 0.1)
		return
	var st = Flight.at_z(path, Flight.STZ)
	willBowl = abs(st.get("x")) < Flight.SW2 and st.y < Flight.SH
	var c = cl
	var LO = m.fmt.id != "TEST"
	var cx_ = c.get("x") * h_
	wide = JS.alt(cx_ > (0.92 if LO else 1.25) or cx_ < (-0.4 - (0.1 if s else 0) if LO else -0.85), c.y > 2.05 if over else null) if not JS.at(s, "hit") and not willBowl else false
	if beamer and not nb:
		nb = "height"
		emit("noball", { "why": "Waist high" })
	emit("beaten", { "shot": true if s else false, "close": abs(lx) < 0.7 if s else null })

func behind(p):
	if willBowl and p.z >= Flight.STZ - 0.02:
		wicket_bowled(p, "")
		return
	var K_ = K
	var kz = K_.z - 0.38
	if not kp:
		var q = JS.alt(Flight.at_z(path, kz), path.at.call(99999))
		kp = JS.merged([q, { "t": t + (q.get("t") - ft) / float(fk) }])
		var far = abs(q.get("x") - K_.get("x"))
		var can = cover(kp.get("t") - t - 0.05, 5) + 1.9
		kp.ok = far < can and q.y < 2.6 and rand.call() < (0.93 if abs(q.get("x")) > 0.9 else 0.993)
		kp.dive = far > cover(kp.get("t") - t - 0.05, 5) + 0.55
		go(K_, q.get("x") - (sign(q.get("x") - K_.get("x")) * 1.5 if kp.get("dive") else 0), K_.z, 5)
	var k = kp
	if not k.get("set") and t >= k.get("t") - (0.34 if k.get("dive") else 0.16):
		k.set = true
		act(K_, "dive" if k.get("dive") else "keepTake")
		K_.side = JS.alt(sign(k.get("x") - K_.get("x")), 1)
	if t >= k.get("t"):
		if k.get("ok"):
			hold(K_, 0.3)
			phase = "live"
			ht = t
			src = "keeper"
			emit("take", {})
			var s = sw
			if s and K.get("up") and rand.call() < (0.82 if s.get("adv") else 0.035) and not wide:
				act(K_, "stump")
				brk2 = t + 0.16
				return
			if s and s.get("e") and abs(s.get("p").get("x") * h) < 0.6 and rand.call() < 0.035:
				appeal_edge(false)
				return
			settle = true
			holdT = t + 99
		else:
			bye = "wide" if wide else "b"
			src = "bye"
			path2 = Flight.batted([p.get("x"), max(0.05, p.y), p.z], [p.vx * 0.8, min(0, p.vy), p.vz * 0.75], RB, wet)
			var q = path2
			q.grounded.call()
			if q.get("end"):
				q.end = "four"
			phase = "live"
			ht = t
			ball.mode = "hit"
			tried = [K]
			if q.get("end"):
				bound = { "t": t + q.last_t.call(), "type": "four" }
			plan_field()
			emit("byes", {})

func live(dt):
	var b = ball
	var t_ = t
	if b.mode == "hit":
		var p = Flight.sample_at(path2, t_ - ht)
		set_ball(p)
		if job:
			var j = job
			if j.get("type") == "catch" and not j.get("anim") and t_ >= j.at - (0.34 if j.get("jump") or j.get("dive") else 0.32):
				j.anim = true
				var f = j.get("f")
				if not j.get("dive"):
					f.yaw = atan2(-p.vx, -p.vz)
				f.side = side_of(f, j.get("s"))
				act(
					f,
					"dive" if j.get("dive") else "jumpCatch" if j.get("jump") else "catchHigh" if j.y > 1.42 else "catchLow" if j.y < 0.85 else "catchChest",
				)
				if j.get("dive"):
					f.yaw = atan2(-p.vx, -p.vz)
					f.side = side_of(f, j.get("s"))
			if j.get("type") == "stop" and not j.get("anim") and t_ >= j.at - (0.34 if j.get("dive") else 0.2):
				j.anim = true
				var f = j.get("f")
				f.yaw = JS.alt(atan2(b.get("x") - f.get("x"), b.z - f.z), f.get("yaw"))
				if j.get("dive"):
					f.yaw = atan2(-p.vx, -p.vz)
					f.side = side_of(f, j.get("s"))
					act(f, "dive")
				else:
					act(f, "pickup")
			if t_ >= j.at:
				attempt()
		if bound and not bound.get("hit") and b.mode == "hit" and t_ >= bound.get("t"):
			bound.hit = true
			emit(bound.get("type"), { "d": Vector2(b.get("x"), b.z - Flight.CRZ).length() })
			endT = t_ + (1.6 if bound.get("type") == "six" else 0.7)
		if not bound and not job and path2 and t_ - ht > path2.last_t.call() + 1.5 and not settle:
			var f = chase if chase else F[0]
			f.x = b.get("x")
			f.z = b.z
			hold(f, 0.3)
			act(f, "pickup")
	elif b.mode == "loose":
		b.vy -= 9.81 * dt
		b.x += b.vx * dt
		b.y += b.vy * dt
		b.z += b.vz * dt
		if b.y < 0.036:
			b.y = 0.036
			b.vy *= -0.4
			b.vx *= 0.8
			b.vz *= 0.8
	elif b.mode == "held":
		if brk2 and t_ >= brk2:
			brk2 = 0
			bails = "k"
			emit("bails", { "end": "k" })
			if sw.get("adv") or rand.call() < 0.8:
				emit("stumped", {})
				out({ "how": "stumped", "by": K.get("pid") })
			settle = true
		if brk and t_ >= brk.get("t"):
			var k = brk
			brk = null
			break_stumps(k.get("end"), k.get("f"))
		if holder and not thrown and t_ >= holdT and not wk and not settle:
			if not run.get("on") and not want and src != "keeper":
				if lazy == null:
					lazy = t_
				if t_ - lazy > 0.25:
					settle = true
			else:
				throw_ball()
		if thrown and th and t_ >= th.get("rel"):
			var f = th.get("f")
			var z = Flight.STZ if th.get("end") == "k" else -Flight.STZ
			var p0 = [f.get("x") + sin(f.get("yaw")) * 0.3, 0.7 if th.sp < 16 else 1.8, f.z + cos(f.get("yaw")) * 0.3]
			var q = [Tactics.gauss(rand) * 0.12, 0.65, z + sign(z) * 0.25]
			var d16 = Flight.throw_to(p0, q, th.sp)
			var v = d16[0]
			var T = d16[1]
			th.merge({ "p0": p0, "v": v, "t0": t_, "t1": t_ + T, "T": T }, true)
			b.mode = "throw"
			thrown = false
			emit("thrown", {})
	elif b.mode == "throw":
		var h_ = th
		var u = t_ - h_.t0
		b.x = h_.p0[0] + h_.v[0] * u
		b.y = h_.p0[1] + h_.v[1] * u - 0.5 * 9.81 * u * u
		b.z = h_.p0[2] + h_.v[2] * u
		b.vx = h_.v[0]
		b.vz = h_.v[2]
		b.vy = h_.v[1] - 9.81 * u
		if t_ >= h_.t1:
			var z = Flight.STZ if h_.get("end") == "k" else -Flight.STZ
			var rc = K if h_.get("end") == "k" else E2
			var near = Vector2(rc.get("x"), rc.z - z).length() < 1.6 if rc else null
			var good = rand.call() < 0.72 + 0.0025 * h_.get("f").get("p").fld
			var rn = runner_for(h_.get("end"))
			var dir = rand.call() < 0.12 + 0.0022 * h_.get("f").get("p").fld + (0.16 if h_.d < 14 else 0)
			if rn and rn.d > 0 and dir:
				atEnd = true
				emit("direct", { "pid": h_.get("f").get("pid") })
				break_stumps(h_.get("end"), h_.get("f"))
				b.mode = "loose"
				b.vx *= 0.3
				b.vz *= 0.3
			elif near:
				if good:
					at_stumps(h_.get("end"), rc)
				else:
					hold(rc, 0.3)
					holder = rc
					thrown = true
					late = { "t": t_ + 0.32, "end": h_.get("end"), "f": rc }
			else:
				var f = rc if rc else h_.get("f")
				f.x = 0
				f.z = z + sign(z) * 0.9
				at_stumps(h_.get("end"), f)
	if late and t_ >= late.get("t"):
		var l = late
		late = null
		at_stumps(l.get("end"), l.get("f"))
	move_runners(dt)
	if autoRun and (bye or src in ["bat", "edge"]):
		ai_run()
	if wk and wk.how != "run out":
		run.next = false
	if endT and t_ >= endT:
		finish()
		return
	if settle and not run.get("on") and not endT:
		endT = t_ + 0.3
	if settle and run.get("on") and endT and not wk:
		endT = max(endT, t_ + 0.3)
	if t_ - ht > 16:
		finish()

func side_of(f, s):
	var dx = s.get("x") - f.get("x")
	var dz = s.z - f.z
	var c = cos(f.get("yaw"))
	var sn = sin(f.get("yaw"))
	return 1 if dx * c - dz * sn > 0 else -1
# +1: to the player's left
func move_agent(a, dt):
	if a.get("tx") == null or a.get("tx") == null:
		return
	if a.get("wait") and t < a.get("wait"):
		return
	if a.act in [
		"dive", "bowl", "catchHigh", "catchLow", "catchChest", "jumpCatch", "pickup", "keepTake", "stump",
		"throwOver", "throwUnder",
	] and a.at < 0.7:
		if not JS.rx("catch|pickup", a.act) or a.at > 0.3:
			return
	if a.get("stun") and t < a.get("stun"):
		return
	var dx = a.get("tx") - a.get("x")
	var dz = a.tz - a.z
	var d = Vector2(dx, dz).length()
	if d < 0.08:
		a.tx = null
		a.v = 0
		if a.act == "run":
			act(a, "ready")
		a.yaw = atan2(ball.get("x") - a.get("x"), ball.z - a.z)
		return
	var V = a.get("gv") if a.get("gv") else a.get("vm")
	a.v = min(V, a.v + ACC * dt)
	var st = min(d, a.v * dt)
	a.x += dx / float(d) * st
	a.z += dz / float(d) * st
	if a.act != "run" and not JS.rx("catch|pickup", a.act):
		act(a, "run")
	if not JS.rx("catch|pickup", a.act):
		var y = atan2(dx, dz)
		a.yaw = y

func idle(dt):
	t += dt
	for a in A:
		a.at += dt
	if ball.mode == "hit" and path2:
		var p = Flight.sample_at(path2, t - ht)
		set_ball(p)

func finish(final = null):
	# build the scorebook entry
	if review and not final and not reviewed and (not nb and not I.get("fh") if review.get("given") else review.get("near") and not nb and not I.get("fh")):
		reviewed = true
	done = true
	var g = run
	var s = sw
	var bat = src == "bat" or src == "edge"
	var w_ = wk
	var ev_ = { "kind": "nb" if nb else "ok", "m": {} }
	if bat and path2:
		var e = path2.at.call(90)
		var p = path2.at.call(0)
		ev_.m.ang = atan2((e.get("x") - p.get("x")) * h, p.z - e.z)
		ev_.m.dist = roundi(min(RB + 8, Vector2(e.get("x"), e.z - Flight.CRZ).length()))
	if spec.get("bouncer"):
		ev_.m.bouncer = true
	if JS.at(bound, "hit"):
		if bat:
			var n = 6 if bound.get("type") == "six" else 4
			ev_.bat = n
			ev_["six" if n == 6 else "four"] = true
			if n == 6:
				var l = path2.at.call(99999)
				var p0 = path2.at.call(0)
				ev_.m.six = roundi(Vector2(l.get("x") - p0.get("x"), l.z - p0.z).length())
		elif bye == "wide":
			ev_.kind = "wide"
			ev_.byes = 4
		else:
			ev_["lb" if bye == "lb" else "byes"] = 4
	else:
		var n = 0 if w_ and w_.how == "caught" else g.get("n")
		ev_.ran = n
		if n:
			if bat:
				ev_.bat = n
			elif bye == "wide":
				ev_.kind = "wide"
				ev_.byes = n
			else:
				ev_["lb" if bye == "lb" else "byes"] = n
	if wide and ev_.get("kind") == "ok" and not bat:
		ev_.kind = "wide"
	if w_:
		ev_.wkt = w_.duplicate()
		if w_.how != "run out":
			ev_.byes = 0
			ev_.lb = 0
			if w_.how != "stumped":
				ev_.ran = 0
				ev_.bat = 0
	ev_.kph = kph
	ev_.stroke = JS.at(s, "k")
	res = ev_
	emit("dead", { "res": ev_ })

static func time_for2(d, v0, vm):
	v0 = max(0, v0)
	var a = 7.5
	var d1 = (vm * vm - v0 * v0) / float(2 * a)
	if d <= d1:
		return (-v0 + sqrt(v0 * v0 + 2 * a * d)) / a
	return (vm - v0) / float(a) + (d - d1) / float(vm)

# headless delivery, used by the balance tests and by “skip”
static func play_out(cx, o):
	var p = Play.new(cx, o)
	p.start()
	for n in range(4000):
		if p.get("done"):
			break
		p.update(1 / 60.0)
	if p.get("review") and p.get("review").get("given") != p.get("review").get("out") and cx.get("rand").call() < 0.55:
		p.done = false
		p.settle_review(p.get("review").get("out"))
	return p

