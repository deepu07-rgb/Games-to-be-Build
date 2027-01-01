class_name Tactics
extends RefCounted
# Strokes, deliveries, field settings and the computer's plans for batting and bowling.
static func cl(v, a = null, b = null):
	return a if v < a else b if v > b else v

static func lerp_(a, b, t = null):
	return a + (b - a) * t

static var D2R = PI / 180.0

static func gauss(r):
	return sqrt(-2 * log(1 - r.call() + 0.000000001)) * cos(2 * PI * r.call())

static func wrap_(a):
	while a > 180:
		a -= 360
	while a < -180:
		a += 360
	return a

static func hs(p):
	return -1 if p.hand == "L" else 1

# +1: off side is +x
# ================================================================= strokes
# C: where bat meets ball in the batter's own space (matches the animation). lo..hi: natural direction range, 0 = back past the bowler, + = off side, 180 = behind
static var GUARD = 0.22
static var BATZ = 8.95

static func ST(C, lo, hi, o = {}):
	return JS.merged([{ "C": C, "lo": lo, "hi": hi, "pow": 1 }, o])

static var STROKES = {
	"coverDrive": ST([-0.46, 0.34, 0.84], 14, 80), "straightDrive": ST([-0.28, 0.36, 0.88], -13, 20),
	"onDrive": ST([-0.12, 0.36, 0.86], -50, -8),
	"flick": ST([-0.08, 0.46, 0.56], -142, -36, { "pow": 0.92, "name": "Flick" }),
	"squareCut": ST([-0.8, 0.92, 0.1], 62, 128),
	"lateCut": ST([-0.62, 0.52, -0.32], 116, 162, { "pow": 0.72, "risk": 0.1 }),
	"pull": ST([-0.22, 1.1, 0.62], -138, -50, { "pow": 1.04, "risk": 0.03 }),
	"backPunch": ST([-0.42, 0.86, 0.26], -12, 82, { "pow": 0.86 }),
	"sweep": ST([-0.22, 0.3, 0.92], -146, -62, { "spin": 1, "pow": 0.88, "risk": 0.06 }),
	"reverseSweep": ST([-0.55, 0.32, 0.72], 84, 155, { "spin": 1, "pow": 0.8, "risk": 0.12, "trick": 1 }),
	"loftStraight": ST([-0.26, 0.5, 0.9], -24, 26, { "loft": 1 }),
	"loftOff": ST([-0.46, 0.52, 0.84], 22, 86, { "loft": 1 }),
	"slog": ST([-0.2, 0.55, 0.84], -125, -18, { "loft": 1, "pow": 1.05, "risk": 0.05 }),
	"pullUp": ST([-0.22, 1.1, 0.62], -138, -52, { "loft": 1, "clip": "pull", "pow": 1.03, "risk": 0.04 }),
	"hook": ST([-0.1, 1.55, 0.5], -170, -72, { "loft": 1, "risk": 0.08 }),
	"upperCut": ST([-0.52, 1.52, 0.16], 92, 174, { "loft": 1, "pow": 0.86, "risk": 0.05 }),
	"slash": ST([-0.8, 0.92, 0.1], 64, 130, { "loft": 1, "clip": "squareCut", "risk": 0.04 }),
	"slogSweep": ST([-0.22, 0.3, 0.92], -135, -52, { "loft": 1, "clip": "sweep", "spin": 1, "risk": 0.06 }),
	"ramp": ST([-0.16, 0.92, 0.66], 148, 212, { "loft": 1, "pow": 0.74, "risk": 0.14, "trick": 1 }),
	"defend": ST([-0.22, 0.46, 0.64], -30, 40, { "def": 1 }),
	"backDefend": ST([-0.22, 0.84, 0.2], -40, 60, { "def": 1 }),
	"dig": ST([-0.18, 0.16, 0.52], -38, 40, { "def": 1, "pow": 0.62 }),
}
static var STROKE_NAME = {
	"coverDrive": "Cover drive", "straightDrive": "Straight drive", "onDrive": "On drive", "flick": "Flick",
	"squareCut": "Square cut", "lateCut": "Late cut", "pull": "Pull", "backPunch": "Back-foot punch",
	"sweep": "Sweep", "reverseSweep": "Reverse sweep", "loftStraight": "Lofted drive",
	"loftOff": "Inside-out drive", "slog": "Slog", "pullUp": "Pull", "hook": "Hook", "upperCut": "Upper cut",
	"slash": "Slash", "slogSweep": "Slog sweep", "ramp": "Ramp", "defend": "Forward defence",
	"backDefend": "Back-foot defence", "dig": "Dug out",
}

static func in_range(s, a):
	var lo = s.lo
	var hi = s.hi
	var x = a
	if hi > 180 and x < lo - 90:
		x += 360
	return lo - x if x < lo else x - hi if x > hi else 0

static func fit(s, a):
	var x = a
	if s.hi > 180 and x < s.lo - 90:
		x += 360
	return wrap_(cl(x, s.lo, s.hi))

static func stroke_fit(s, path, h, spin, adv = 0):
	# how well a stroke suits this ball: 0..1, plus where and when contact happens
	var p = Flight.at_z(path, BATZ - adv - s.get("C")[2])
	if not p:
		return null
	var lx = p.get("x") * h
	var nx = -GUARD - s.get("C")[0]
	var dx = lx - nx
	var dy = p.y - s.get("C")[1]
	var ex = max(0, abs(dx) - 0.24)
	var ey = max(0, abs(dy) - 0.16)
	var q = exp(-(ex * ex) / 0.06) * exp(-(ey * ey) / float(0.06 if dy > 0 else 0.1))
	if s.get("spin") and not spin:
		q *= 0.62
	if p.get("n") == 0 and p.y < 0.9:
		q = min(1, q * 1.15)
	return { "q": q, "p": p, "dx": dx, "dy": dy, "lx": lx }

static func choose_stroke(_p11):
	var path = _p11.get("path")
	var h = _p11.get("h")
	var spin = _p11.get("spin")
	var mode = _p11.get("mode")
	var aim = _p11.get("aim")
	var adv = JS.or_default(_p11, "adv", 0)
	# mode: ground | loft | block
	var best = null
	for k in STROKES:
		var s = STROKES[k]
		if not s.get("def") if mode == "block" else s.get("def") and not (k == "dig" and mode == "ground") or (true if s.get("loft") else false) != (mode == "loft"):
			continue
		var f = stroke_fit(s, path, h, spin, adv)
		if not f:
			continue
		var off = 0 if mode == "block" else in_range(s, aim)
		var v = (f.q + 0.04) * exp(-off * off / 900.0)
		if k == "dig":
			v *= 0.95 if f.get("p").y < 0.24 else 0.12
		if k == "ramp" and mode == "loft":
			v *= 0.9
		if not best or v > best.v:
			best = { "k": k, "s": s, "v": v, "f": f, "dir": 0 if mode == "block" else fit(s, aim) }
	return best

# ================================================================= deliveries
# side: +1 moves away from a right-hander (towards +x). keyed by bowler type
static func spin_set(stock, sgn, o):
	return [{ "id": "stock", "name": stock, "dev": sgn, "dip": 1.4, "sw": -0.6 * sgn }] + o + [{ "id": "top", "name": "Top spinner", "dev": 0, "dip": 3, "e": 0.68 }, { "id": "slow", "name": "Flighted", "dev": sgn * 1.12, "dip": 2.2, "sw": -1 * sgn, "pace": 0.88 }]

static func deliveries(b):
	if Data.is_pace(b.bowl):
		return [
			{ "id": "away", "name": "Outswing", "sw": 1, "rel": 1 },
			{ "id": "in", "name": "Inswing", "sw": -1, "rel": 1 }, { "id": "seam", "name": "Seam up", "seam": 1 },
			{ "id": "offc", "name": "Off cutter", "dev": 0.75 if b.throwArm == "L" else -0.75, "pace": 0.92 },
			{ "id": "legc", "name": "Leg cutter", "dev": -0.75 if b.throwArm == "L" else 0.75, "pace": 0.92 },
			{ "id": "slow", "name": "Slower ball", "pace": 0.78, "dip": 1.6 },
		]
	if b.bowl == "OB":
		return spin_set(
			"Off break", -1,
			[{ "id": "arm", "name": "Arm ball", "dev": 0, "sw": 1.8, "pace": 1.06 }] + ([{ "id": "other", "name": "Doosra", "dev": 0.85, "dip": 1.2 }] if "Mystery" in b.skills else []),
		)
	if b.bowl == "SLA":
		return spin_set(
			"Orthodox", 1,
			[{ "id": "arm", "name": "Arm ball", "dev": 0, "sw": -2, "pace": 1.07 }] + ([{ "id": "other", "name": "Carrom ball", "dev": -0.85, "dip": 1 }] if "Mystery" in b.skills else []),
		)
	if b.bowl == "LB":
		return spin_set(
			"Leg break", 1.12,
			[
				{ "id": "other", "name": "Googly", "dev": -1, "dip": 1.4 },
				{ "id": "arm", "name": "Flipper", "dev": 0.05, "dip": -0.8, "e": 0.44, "mu": 0.92, "pace": 1.12 },
			],
		)
	if b.bowl == "LWS":
		return spin_set(
			"Wrist spin", -1.12,
			[
				{ "id": "other", "name": "Wrong ’un", "dev": 1, "dip": 1.4 },
				{ "id": "arm", "name": "Flipper", "dev": -0.05, "dip": -0.8, "e": 0.44, "mu": 0.92, "pace": 1.12 },
			],
		)
	return [{ "id": "stock", "name": "Straight ball" }]

static func LENGTHS(p):
	return [
		["Yorker", 0.3, 2.1], ["Full", 2.1, 5.2], ["Good length", 5.2, 8], ["Short of a length", 8, 9.9],
		["Bouncer", 9.9, 14],
	] if p else [["Yorker", 0.3, 1.7], ["Full", 1.7, 3.3], ["Good length", 3.3, 5.6], ["Short", 5.6, 14]]

static func length_name(z, pace):
	var L = Flight.STZ - z
	if L < 0.3:
		return "Full toss"
	for it12 in LENGTHS(pace):
		var n = it12[0]
		var a = it12[1]
		var b = it12[2]
		if L < b:
			return n
	return "Short"

static func bowler_side(b, round_):
	var l = -1 if b.throwArm == "L" else 1
	return -l * 0.95 if round_ else l * 0.7

# body position either side of the stumps
static func bowl_clip(b):
	return "bowlOff" if b.bowl == "OB" else ("bowlOff" if b.bowl == "SLA" else "bowlLeg") if Data.is_spin(b.bowl) else "bowlMed" if b.bowl == "RM" else "bowlSling" if "Mystery" in b.skills or b.num % 7 == 3 else "bowlMed" if JS.rx("RFM|LFM", b.bowl) and b.num % 2 else "bowlFast"

static var BCLIP = {
	"bowlFast": { "k": 1, "S": 1.42, "rel": [-0.3, 2.06], "run": 5.3, "len": 17 },
	"bowlSling": { "k": 1, "S": 1.4, "rel": [-0.52, 1.86], "run": 5.2, "len": 16 },
	"bowlMed": { "k": 1.12, "S": 1.25, "rel": [-0.33, 2.03], "run": 4.7, "len": 13 },
	"bowlOff": { "k": 1.32, "S": 1.02, "rel": [-0.3, 1.98], "run": 3.4, "len": 5.5 },
	"bowlLeg": { "k": 1.36, "S": 1, "rel": [-0.42, 1.92], "run": 3.3, "len": 5.5 },
}
# ================================================================= field settings. a: angle from straight (+ off side), d: metres from the striker, deep: on the rope
static func P(n, a = null, d = null):
	return { "n": n, "a": a, "d": d }

static func DP(n, a):
	return { "n": n, "a": a, "deep": 1 }

static var POS = {
	"slip1": P("First slip", 171, 14), "slip2": P("Second slip", 164.5, 13.7),
	"slip3": P("Third slip", 158, 13.3), "gully": P("Gully", 143, 12.5), "slip": P("Slip", 158, 3.7),
	"shortThird": P("Short third", 146, 25), "third": DP("Third", 151),
	"backPoint": P("Backward point", 104, 25), "point": P("Point", 88, 26), "dPoint": DP("Deep point", 92),
	"coverPt": P("Cover point", 72, 27), "cover": P("Cover", 56, 27), "xCover": P("Extra cover", 40, 28),
	"sweeper": DP("Sweeper cover", 66), "dxCover": DP("Deep extra cover", 44), "midOff": P("Mid-off", 17, 31),
	"longOff": DP("Long-off", 19), "midOn": P("Mid-on", -17, 31), "longOn": DP("Long-on", -19),
	"midWkt": P("Midwicket", -48, 27), "dMidWkt": DP("Deep midwicket", -57),
	"cowCorner": DP("Cow corner", -38), "squareLeg": P("Square leg", -84, 25),
	"dSquare": DP("Deep square leg", -90), "bSquare": DP("Deep backward square", -116),
	"shortFine": P("Short fine leg", -140, 24), "fineLeg": DP("Fine leg", -147),
	"shortLeg": P("Short leg", -62, 2.5), "sillyPoint": P("Silly point", 62, 2.5),
	"legSlip": P("Leg slip", -160, 4.2), "sillyMidOff": P("Silly mid-off", 24, 6),
	"shortMidWkt": P("Short midwicket", -42, 15), "shortCover": P("Short cover", 50, 15),
}
static var FIELDS = {
	"pace": {
		"attack": ["Attack", "slip1 slip2 slip3 gully point cover midOff midOn midWkt"],
		"new": ["New ball", "slip1 slip2 backPoint cover midOff midOn midWkt third fineLeg"],
		"ring": ["Ring", "slip1 backPoint cover xCover midOff midOn midWkt squareLeg shortFine"],
		"normal": ["Balanced", "slip1 backPoint cover midOff midOn midWkt squareLeg third fineLeg"],
		"spread": ["Spread", "backPoint cover midOff midOn midWkt third sweeper dSquare fineLeg"],
		"deep": ["Boundary riders", "backPoint cover midWkt shortFine third dxCover longOff longOn dMidWkt"],
		"yorker": ["Yorkers", "backPoint shortThird midWkt squareLeg dPoint longOff longOn dMidWkt fineLeg"],
		"bouncer": ["Short ball", "backPoint cover midOff midOn third dPoint dMidWkt dSquare fineLeg"],
	},
	"spin": {
		"attack": ["Attack", "slip sillyPoint shortLeg cover midOff midOn midWkt squareLeg point"],
		"new": ["Tight ring", "slip shortThird backPoint cover midOff midOn midWkt squareLeg shortFine"],
		"ring": ["Ring", "slip backPoint cover xCover midOff midOn midWkt squareLeg shortFine"],
		"normal": ["Balanced", "slip backPoint cover midOff midOn midWkt shortFine longOn dSquare"],
		"spread": ["Spread", "shortThird backPoint cover midWkt midOff longOn dMidWkt dSquare sweeper"],
		"deep": ["Boundary riders", "shortThird backPoint cover shortFine longOff longOn dMidWkt dSquare sweeper"],
		"yorker": ["Straight", "shortThird point xCover squareLeg longOff longOn cowCorner dMidWkt dxCover"],
		"bouncer": ["Leg side", "backPoint cover midOff shortFine longOn dMidWkt dSquare bSquare sweeper"],
	},
}

static func resolve_pos(p, h, R0):
	# world position of a named or custom position
	if p is Dictionary and p.get("x") != null:
		return { "x": p.get("x") * h, "z": p.z, "n": p.get("n") if p.get("n") else "Custom" }
	var q = JS.at(POS, p) if p is String else p
	var a = q.get("a") * D2R
	var ux = sin(a)
	var uz = -cos(a)
	var d = q.get("d")
	if q.get("deep"):
		var r = R0 - 4.5
		var b = uz * Flight.CRZ
		d = -b + sqrt(b * b - Flight.CRZ * Flight.CRZ + r * r)
	return { "x": ux * d * h, "z": Flight.CRZ + uz * d, "n": q.get("n"), "k": p if p is String else null }

static func outside(x, z):
	var zz = 0 if abs(z) < Flight.STZ else abs(z) - Flight.STZ
	return Vector2(x, zz).length() > 27.43

static func field_legal(pts, h, m):
	# pts: nine world positions. returns a list of problems
	var out = pts.filter(func(p): return outside(p.get("x"), p.z)).size()
	var lim = Rules.restriction(m).get("out")
	var bad = []
	if out > lim:
		bad.append(str(out, " fielders outside the circle, ", lim, " allowed"))
	var bs = pts.filter(func(p): return p.get("x") * h < 0 and p.z > Flight.CRZ).size()
	if bs > 2:
		bad.append("More than two behind square on the leg side")
	if m.fmt.id != "TEST" and pts.filter(func(p): return p.get("x") * h < 0).size() > 5:
		bad.append("More than five on the leg side")
	if pts.any(func(p): return abs(p.get("x")) < 1.6 and abs(p.z) < 11):
		bad.append("A fielder is on the pitch")
	return bad

static func field_for(list, h, R0):
	return list.map(func(k): return resolve_pos(k, h, R0))

static func auto_field(cx):
	# the computer captain's field
	var m = cx.m
	var I = Rules.innings(m)
	var b = JS.at(cx.P, I.get("bowler"))
	var spin = Data.is_spin(b.bowl)
	var F = JS.at(FIELDS, "spin" if spin else "pace")
	var lim = Rules.restriction(m).get("out")
	var a = Sim.intent(cx)
	var k
	var rec = I.get("overs").slice(-3)
	var hot = rec.reduce(func(q, o): return q + o.r, 0) / float(rec.size()) if rec.size() else 0
	if m.fmt.id == "TEST" and hot > 6.5:
		return { "k": "deep" if hot > 9 else "spread", "L": Array(JS.at(F, "deep" if hot > 9 else "spread")[1].split(" ")) }
	if m.fmt.id == "TEST":
		var set_ = JS.at(JS.at(I.bats, I.get("st")), "b") > 60
		var col = I.w > 7
		k = "attack" if I.ballAge < 90 or col else "spread" if a > 0.4 else "normal" if set_ else "normal" if I.ps.r > 80 else "attack" if spin else "new"
	elif I.get("so"):
		k = "ring"
	elif lim <= 2:
		k = "new" if spin else "new"
	elif lim == 4:
		k = "spread" if a > 0.55 else "normal"
	else:
		var left = I.get("maxB") - I.b
		k = ("yorker" if "Death Expert" in b.skills and not spin else "deep") if left < I.get("maxB") * 0.2 else "deep" if a > 0.5 else "spread"
	var L = Array(F[k][1].split(" "))
	var h = hs(JS.at(cx.P, I.get("st")))
	if field_legal(field_for(L, h, 70), h, m).size():
		k = "ring"
		L = Array(F.ring[1].split(" "))
	return { "k": k, "L": L }

# ================================================================= the computer bowls
static func plan_delivery(cx, rand):
	var m = cx.m
	var I = Rules.innings(m)
	var b = JS.at(cx.P, I.get("bowler"))
	var bt = JS.at(cx.P, I.get("st"))
	var h = hs(bt)
	var pace = Data.is_pace(b.bowl)
	var D = deliveries(b)
	var a = Sim.intent(cx)
	var sf = Sim.surface(m)
	var T = m.fmt.id == "TEST"
	var has = func(k): return k in b.skills
	var g = func(): return gauss(rand)
	var left = (I.get("maxB") - I.b) / float(I.get("maxB")) if I.get("maxB") else 1
	var death = left < 0.2 if I.get("maxB") else null
	var L
	var lx
	var d = D[0]
	var pick = func(id): return JS.alt(JS.find(D, func(x): return x.id == id), D[0])
	var r = rand.call()
	if pace:
		var swing = Sim.swing_left(m)
		d = pick.call("away") if r < 0.3 * (0.4 + swing) + 0.12 else pick.call("in") if r < 0.5 * (0.4 + swing) + 0.18 else pick.call("seam") if r < 0.84 else pick.call("offc" if rand.call() < 0.5 else "legc")
		if not T and a > 0.5 and rand.call() < (0.34 if death else 0.2):
			d = pick.call("slow")
		var y = rand.call()
		var yk = (0.56 if has.call("Death Expert") else 0.36) if death else 0.03 if T else 0.06
		var bo = (0.1 if T else 0.1 if death else 0.11) + (0.06 if sf.bounce > 1.1 else 0) if I.bn < m.fmt.bouncers else 0
		if y < yk:
			L = 1.3
			lx = 0.02 if rand.call() < 0.7 else 0.38
		elif y < yk + bo:
			L = 11.2
			lx = 0.02
		else:
			L = lerp_(6.9, 7.6, rand.call()) - (0.8 if d.get("sw") else 0) + (0.8 if death else 0)
			lx = 0.2 if T else 0.14 + rand.call() * 0.14
			if rand.call() < 0.16:
				L += 1.5
			if rand.call() < 0.12:
				L -= 2.4
	else:
		d = D[0] if r < 0.58 else D[1 + floori(rand.call() * (D.size() - 1))]
		L = 4.4 + (0.5 if a > 0.55 else 0)
		lx = 0.02 if d.get("dev") * h > 0 else 0.3
		if rand.call() < 0.14:
			L += 1.3
		if rand.call() < 0.1:
			L -= 1.6
	var err = (1.55 - b.acc / 100.0 * 1.15) * (0.85 if has.call("Miser") else 1)
	return {
		"d": d, "L": L + g.call() * err * (0.75 if L < 2.2 else 1),
		"lx": lx + g.call() * (0.07 + err * 0.11) * (4.2 if rand.call() < 0.075 else 1),
		"round": not pace and b.throwArm == bt.hand and rand.call() < 0.4,
		"nb": rand.call() < 0.004 * (1 if pace else 0.3), "effort": 1 - abs(g.call()) * 0.025,
	}

# ================================================================= the computer bats
static func plan_shot(cx, path, spec, field, rand, dif = {}):
	var m = cx.m
	var I = Rules.innings(m)
	var B = JS.at(cx.P, I.get("st"))
	var W = JS.at(cx.P, I.get("bowler"))
	var h = hs(B)
	var spin = Data.is_spin(W.bowl)
	var a = cl(Sim.intent(cx) + (dif.get("a") if dif.get("a") else 0), 0, 1)
	var T = m.fmt.id == "TEST"
	var d13 = Sim.duel(cx, I.get("st"), I.get("bowler"))
	var b = d13.b
	var w = d13.w
	var set_ = d13.get("set")
	var fh = I.get("fh")
	var at = Flight.at_z(path, Flight.STZ - 1.9)
	var lx = at.get("x") * h
	var y = at.y
	var st = Flight.at_z(path, Flight.STZ)
	var hit = st.y < 0.8 if st and abs(st.get("x")) < 0.17 else null
	var wide_off = lx > 0.95
	var wide_leg = lx < -0.42
	if (wide_off or wide_leg) and rand.call() < 0.92:
		return { "leave": true }
	var chances = []
	var free_ = func(f):
		var mn = 99
		for p in field:
			var x = p.get("x") * h
			var z = Flight.CRZ - p.z
			var an = atan2(x, z) / D2R
			var dd = Vector2(x, z).length()
			var df = abs(wrap_(an - f))
			if dd > 3:
				mn = min(mn, df * (1.5 if dd > 45 else 1))
		return mn
	var deep_near = func(f):
		var mn = 99
		for p in field:
			var x = p.get("x") * h
			var z = Flight.CRZ - p.z
			if Vector2(x, z).length() > 45:
				mn = min(mn, abs(wrap_(atan2(x, z) / D2R - f)))
		return mn
	var trick = "360°" in B.skills
	for mode in ["ground", "loft"]:
		for f in range(-180, 180, 15):
			var c = choose_stroke({ "path": path, "h": h, "spin": spin, "mode": mode, "aim": f + rand.call() * 10 - 5 })
			if not c or c.get("f").q < 0.22:
				continue
			if c.get("s").get("trick") and not trick and rand.call() < 0.8:
				continue
			var q = c.get("f").q
			var v
			if mode == "ground":
				v = q * (0.42 + 0.036 * min(24, free_.call(c.get("dir")))) * (1 - (c.get("s").get("risk") if c.get("s").get("risk") else 0) * 2) * lerp_(1.15, 0.75, a)
			else:
				var dn = min(28, deep_near.call(c.get("dir")))
				v = pow(q, 1.6) * (0.85 + 0.008 * dn) * (1 - (c.get("s").get("risk") if c.get("s").get("risk") else 0) * 1.5)
			chances.append({ "mode": mode, "dir": c.get("dir"), "k": c.get("k"), "q": q, "v": v * (0.8 + rand.call() * 0.4) })
	JS.sort(chances, func(x, y2): return y2.v - x.v)
	var pick = func(md): return JS.find(chances, func(c): return c.mode == md)
	var lf = pick.call("loft")
	var pl = cl(
		(0.012 + 0.45 * pow(a, 1.9)) * (0.25 + 1.05 * lf.q) * (B.pow / 80.0) * (2.4 if fh else 1) * (0.6 if T else 1),
		0, 0.92,
	) if lf else 0
	var best = lf if lf and rand.call() < pl else JS.alt(pick.call("ground"), lf)
	var outside_off = lx > 0.34
	var good = best.q if best else 0
	var sel = null
	var atk = lerp_(0.1 if T else 0.3, 1, pow(a, 0.7)) * (0.35 + 0.9 * good) * (0.86 + 0.25 * set_)
	var threat = hit if hit else abs(lx) < 0.25
	var soft = lerp_(0.4, 1, pow(rand.call(), lerp_(2.4, 0.95, a)))
	if best and (rand.call() < atk or fh or not threat and good > 0.75 and rand.call() < (0.22 if T else 0.5)):
		sel = {
			"mode": best.mode,
			"aim": best.get("dir") + (gauss(rand) * 38 * (1.25 - B.get("bat") / 100.0) if best.mode == "loft" else 0),
			"pw": soft if best.mode == "ground" else 1,
		}
	elif not hit and outside_off and rand.call() < (0.88 if T else 0.35) * (1.1 - a):
		return { "leave": true }
	else:
		sel = { "mode": "block", "aim": 0 }
	var adv = 1.05 if spin and sel.mode == "loft" and rand.call() < 0.22 and y < 0.8 else 0
	# timing error in units of the perfect window; the better side of the duel narrows it
	var edge = (b - w + 2) / 100.0
	var sg = (1.1 if sel.mode == "loft" else 0.92 if sel.mode == "block" else 1.04) * exp(-1.15 * edge) * (0.98 if T else 1.08 if m.fmt.id == "ODI" else 0.95) * (dif.get("s") if dif.get("s") else 1) * (1.12 if spec.get("bouncer") else 1) * (1.1 if spec.d.id == "slow" or spec.d.id == "other" else 1) * (1.05 if "Mystery" in W.skills else 1)
	return JS.merged([sel, { "adv": adv, "err": gauss(rand) * sg + (-0.35 * rand.call() if spec.d.id == "slow" else 0) }])

